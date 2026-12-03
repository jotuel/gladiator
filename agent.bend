import Base
import ./hex.bend as Hex
import ./protocol.bend as Proto
import ./policy.bend as Policy
import ./features.bend as Features
import ./budget.bend as Budget
import ./weights.bend as Weights
import bend-kit-http@0.45.1.0/http.bend as Http
import bend-kit-http@0.45.1.0/pure.bend as Pure
import bend-kit-bytes@0.3.3.3/bytes.bend as Bytes
import bend-kit-dns@0.8.1.0/dns.bend as Dns
import bend-kit-websocket@0.5.0.0/websocket.bend as WS

type LoopState is Type:
  LoopState{conn: WS.Conn, lastPlayed: Maybe<&2, U32>, fmem: Features.FieldMem, net: Policy.Network, done: Bool}

type BeePrep is Data:
  BeePrep{coordStr: String, feats: List<&2, Policy.I32>, mask: List<&2, Bool>}

# ============================================================================
# Configuration (CLI args or environment variables)
# ============================================================================

def envOrEmpty(r: Result<&1, &1, U32 & String, String>) -> String:
  match r:
    case Done{v}:
      v
    case Fail{e}:
      ""

def getEnv(name: String) -> IO(String):
  do IO<String>:
    r : Result<&1, &1, U32 & String, String> <- IO.get_env(name)
    return envOrEmpty(r)

def readEnvConfig() -> IO(Proto.RawConfig):
  do IO<Proto.RawConfig>:
    h : String <- getEnv("ARENA_HOST")
    g : String <- getEnv("ARENA_GAME_ID")
    n : String <- getEnv("ARENA_NAME")
    return Proto.RawConfig{h, g, n}

def configFromArgs(args: List<String>) -> IO(Proto.RawConfig):
  match args:
    case Nil{}:
      readEnvConfig()
    case Con{prog, r1}:
      match r1:
        case Nil{}:
          readEnvConfig()
        case Con{h, r2}:
          match r2:
            case Nil{}:
              readEnvConfig()
            case Con{g, r3}:
              match r3:
                case Nil{}:
                  readEnvConfig()
                case Con{n, r4}:
                  IO.pure(Proto.RawConfig, Proto.RawConfig{h, g, n})

def makeConfig(hp: String & U32, host: String, gameId: String, name: String) -> Proto.Config:
  (hostname, port) = hp
  Proto.Config{host, hostname, port, gameId, name}

def validateConfig(missing: Bool, +host: String, gameId: String, name: String) -> IO(Proto.Config):
  match missing:
    case True{}:
      do IO<Proto.Config>:
        IO.print("Usage: bend agent.bend <host> <gameid> <name>")
        IO.print("or set the ARENA_HOST, ARENA_GAME_ID and ARENA_NAME environment variables")
        IO.die(Proto.Config, 1, "missing arguments")
    case False{}:
      IO.pure(Proto.Config, makeConfig(Proto.splitHostPort(host), host, gameId, name))

def checkRawConfig(raw: Proto.RawConfig) -> IO(Proto.Config):
  match raw:
    case Proto.RawConfig{+host, +gameId, +name}:
      missing : Bool = Bool.or(String.is_empty(host), Bool.or(String.is_empty(gameId), String.is_empty(name)))
      validateConfig(missing, host, gameId, name)

def loadConfig() -> IO(Proto.Config):
  do IO<Proto.Config>:
    args : List<String> <- IO.args()
    raw : Proto.RawConfig <- configFromArgs(args)
    checkRawConfig(raw)

# ============================================================================
# HTTP Helpers
# ============================================================================

def checkStatus(ok: Bool, status: U32, body: String) -> IO(String):
  match ok:
    case True{}:
      IO.pure(String, body)
    case False{}:
      IO.die(String, 1, "HTTP " ++ U32.show(status) ++ ": " ++ body)

def checkHttpRes(got: Result<&1, &1, Pure.Err, Pure.Res>, errMsg: String) -> IO(String):
  match got:
    case Fail{err}:
      IO.die(String, 1, errMsg)
    case Done{res}:
      match res:
        case Pure.Res{+status, headers, body}:
          checkStatus(U32.is_eq(status, 200), status, Bytes.to_string(body))

def httpGet(url: String) -> IO(String):
  do IO<String>:
    got : Result<&1, &1, Pure.Err, Pure.Res> <- Http.get(url)
    checkHttpRes(got, "HTTP GET failed")

def httpPostJson(url: String, payload: String) -> IO(String):
  do IO<String>:
    headers : Map<&2, List<&2, String>> = Pure.empty()
    headers2 : Map<&2, List<&2, String>> = Pure.set(headers, "content-type", "application/json")
    body : Bytes.Bytes = Pure.from_string(payload)
    got : Result<&1, &1, Pure.Err, Pure.Res> <- Http.fetch("POST", url, headers2, body)
    checkHttpRes(got, "HTTP POST failed")

def unwrapJoin(info: Maybe<&2, Proto.JoinInfo>, gameId: String) -> IO(Proto.JoinInfo):
  match info:
    case None{}:
      IO.die(Proto.JoinInfo, 1, "invalid /join response")
    case Some{ji}:
      match ji:
        case Proto.JoinInfo{+player, token}:
          do IO<Proto.JoinInfo>:
            IO.print("Joined game " ++ gameId ++ " as player " ++ U32.show(player))
            return Proto.JoinInfo{player, token}

def joinGame(cfg: Proto.Config) -> IO(Proto.JoinInfo):
  match cfg:
    case Proto.Config{host, hostname, port, +gameId, name}:
      do IO<Proto.JoinInfo>:
        url : String = "http://" ++ host ++ "/join?id=" ++ Proto.urlEncode(gameId) ++ "&name=" ++ Proto.urlEncode(name)
        body : String <- httpGet(url)
        unwrapJoin(Proto.parseJoinJson(body), gameId)

# ============================================================================
# Parallel Per-Bee Policy-Network Inference + Budget Reconciliation
# ============================================================================

def actionFromChoice(choice: Maybe<&2, Nat>) -> Maybe<&2, Hex.Action>:
  match choice:
    case None{}:
      None{}
    case Some{idx}:
      Hex.actionOfIndex(idx)

def consMaybeAction(ma: Maybe<&2, Hex.Action>, rest: List<&2, Hex.Action>) -> List<&2, Hex.Action>:
  match ma:
    case None{}:
      rest
    case Some{act}:
      Con{act, rest}

def actionsFromIndices(idxs: List<&2, Nat>) -> List<&2, Hex.Action>:
  match idxs:
    case Nil{}:
      Nil{}
    case Con{idx, rest}:
      consMaybeAction(Hex.actionOfIndex(idx), actionsFromIndices(rest))

def prepBeePure(+state: Hex.FullGameState, tmaps: Features.TurnMaps, +bee: Hex.BeeInfo) -> BeePrep:
  match bee:
    case Hex.BeeInfo{coords, coordStr, hasFlower}:
      feats : List<&2, Policy.I32> = Features.extractWithMaps(state, tmaps, bee)
      mask : List<&2, Bool> = Hex.legalActions(state, bee)
      BeePrep{coordStr, feats, mask}

def prepBee(state: Hex.FullGameState, tmaps: Features.TurnMaps, bee: Hex.BeeInfo) -> IO(BeePrep):
  IO.pure(BeePrep, prepBeePure(state, tmaps, bee))

def forkBees(
  bees: List<&2, Hex.BeeInfo>,
  +state: Hex.FullGameState,
  +tmaps: Features.TurnMaps
) -> IO(List<&1, Chan(BeePrep)>):
  match bees:
    case Nil{}:
      IO.pure(List<&1, Chan(BeePrep)>, Nil{})
    case Con{bee, rest}:
      do IO<List<&1, Chan(BeePrep)>>:
        ch : Chan(BeePrep) <- IO.fork(BeePrep, prepBee(state, tmaps, bee))
        chs : List<&1, Chan(BeePrep)> <- forkBees(rest, state, tmaps)
        return (Con{ch, chs} : List<&1, Chan(BeePrep)>)

def joinBees(chans: List<&1, Chan(BeePrep)>) -> IO(List<&2, BeePrep>):
  match chans:
    case Nil{}:
      IO.pure(List<&2, BeePrep>, Nil{})
    case Con{ch, rest}:
      do IO<List<&2, BeePrep>>:
        prep : BeePrep <- IO.join(BeePrep, ch)
        preps : List<&2, BeePrep> <- joinBees(rest)
        return (Con{prep, preps} : List<&2, BeePrep>)

def revDecisions(xs: List<&2, Budget.BeeDecision>, acc: List<&2, Budget.BeeDecision>) -> List<&2, Budget.BeeDecision>:
  match xs:
    case Nil{}:
      acc
    case Con{h, t}:
      revDecisions(t, Con{h, acc})

def finishBeeDecision(
  coordStr: String,
  +mask: List<&2, Bool>,
  res: Policy.Network & List<&2, F32>
) -> Policy.Network & Budget.BeeDecision:
  (net2, +logits) = res
  primary : Maybe<&2, Hex.Action> = actionFromChoice(Policy.maskedArgmax(logits, mask))
  fallbacks : List<&2, Hex.Action> = actionsFromIndices(Policy.rankedMaskedActions(logits, Budget.noSpendMask(mask)))
  (net2, Budget.BeeDecision{coordStr, primary, fallbacks})

def decidePrepsLoop(
  preps: List<&2, BeePrep>,
  prev: Policy.Network & Budget.BeeDecision,
  acc: List<&2, Budget.BeeDecision>
) -> Policy.Network & List<&2, Budget.BeeDecision>:
  match preps:
    case Nil{}:
      (net, dec) = prev
      (net, revDecisions(Con{dec, acc}, Nil{}))
    case Con{BeePrep{coordStr, feats, mask}, rest}:
      (net, dec) = prev
      decidePrepsLoop(rest, finishBeeDecision(coordStr, mask, Policy.forward(feats, net)), Con{dec, acc})

def decidePreps(preps: List<&2, BeePrep>, net: Policy.Network) -> Policy.Network & List<&2, Budget.BeeDecision>:
  match preps:
    case Nil{}:
      (net, Nil{})
    case Con{BeePrep{coordStr, feats, mask}, rest}:
      decidePrepsLoop(rest, finishBeeDecision(coordStr, mask, Policy.forward(feats, net)), Nil{})

def isHighPrioAct(ma: Maybe<&2, Hex.Action>) -> Bool:
  match ma:
    case Some{Hex.ActAttack{d}}:
      True{}
    case Some{Hex.ActForage{}}:
      True{}
    case Some{Hex.ActBuildHive{}}:
      True{}
    case _:
      False{}

def appendDecisions(xs: List<&2, Budget.BeeDecision>, ys: List<&2, Budget.BeeDecision>) -> List<&2, Budget.BeeDecision>:
  match xs:
    case Nil{}:
      ys
    case Con{h, t}:
      Con{h, appendDecisions(t, ys)}

def splitPrioGo(
  xs: List<&2, Budget.BeeDecision>,
  +hi: List<&2, Budget.BeeDecision>,
  +lo: List<&2, Budget.BeeDecision>
) -> List<&2, Budget.BeeDecision>:
  match xs:
    case Nil{}:
      appendDecisions(revDecisions(hi, Nil{}), revDecisions(lo, Nil{}))
    case Con{Budget.BeeDecision{+cs, +pri, +fb}, rest}:
      +isHi : Bool = isHighPrioAct(pri)
      hi2 : List<&2, Budget.BeeDecision> = Bool.pick(List<&2, Budget.BeeDecision>, isHi, Con{Budget.BeeDecision{cs, pri, fb}, hi}, hi)
      lo2 : List<&2, Budget.BeeDecision> = Bool.pick(List<&2, Budget.BeeDecision>, isHi, lo, Con{Budget.BeeDecision{cs, pri, fb}, lo})
      splitPrioGo(rest, hi2, lo2)

def reconcileThinkResult(
  fmem2: Features.FieldMem,
  res: Policy.Network & List<&2, Budget.BeeDecision>,
  myHives: List<&2, Hex.HiveInfo>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  myResources: U32,
  wallCost: U32,
  hiveCost: U32,
  beeCost: U32,
  turn: U32,
  maxTurns: U32,
  numBees: Nat,
  numHives: Nat
) -> Features.FieldMem & Policy.Network & List<&2, Hex.Order>:
  (net2, decisions) = res
  ordered : List<&2, Budget.BeeDecision> = splitPrioGo(decisions, Nil{}, Nil{})
  orders : List<&2, Hex.Order> = Budget.reconcileBudgets(
    ordered,
    myHives,
    hexMap,
    U32.to_nat(myResources),
    U32.to_nat(wallCost),
    U32.to_nat(hiveCost),
    U32.to_nat(beeCost),
    turn,
    maxTurns,
    numBees,
    numHives)
  (fmem2, net2, orders)

def think(+state: Hex.FullGameState, fmem: Features.FieldMem, net: Policy.Network) -> IO(Features.FieldMem & Policy.Network & List<&2, Hex.Order>):
  match state:
    case Hex.FullGameState{turn, maxTurns, beeCost, hiveCost, wallCost, myPlayer, myResources, hexMap, cells, +myBees, +myHives}:
      +fmem2 : Features.FieldMem = Features.updateFieldMem(fmem, state)
      tmaps : Features.TurnMaps = Features.buildTurnMaps(state, fmem2)
      do IO<Features.FieldMem & Policy.Network & List<&2, Hex.Order>>:
        chans : List<&1, Chan(BeePrep)> <- forkBees(myBees, state, tmaps)
        preps : List<&2, BeePrep> <- joinBees(chans)
        return reconcileThinkResult(
          fmem2,
          decidePreps(preps, net),
          myHives,
          hexMap,
          myResources,
          wallCost,
          hiveCost,
          beeCost,
          turn,
          maxTurns,
          List.length(&2, Hex.BeeInfo, myBees),
          List.length(&2, Hex.HiveInfo, myHives))

# ============================================================================
# Turn Execution & WebSocket Loop
# ============================================================================

def postTurnOrders(
  res: Features.FieldMem & Policy.Network & List<&2, Hex.Order>,
  +turn: U32,
  numBees: Nat,
  numHives: Nat,
  host: String,
  gameId: String,
  token: String
) -> IO(Features.FieldMem & Policy.Network & U32):
  (fmem2, net2, orders) = res
  do IO<Features.FieldMem & Policy.Network & U32>:
    oUrl : String = "http://" ++ host ++ "/orders?id=" ++ Proto.urlEncode(gameId) ++ "&token=" ++ Proto.urlEncode(token) ++ "&turn=" ++ U32.show(turn)
    postRes : String <- httpPostJson(oUrl, Proto.cappedOrdersJson(orders, numBees, numHives))
    return (fmem2, net2, turn)

def sendTurnOrders(+st: Hex.FullGameState, fmem: Features.FieldMem, net: Policy.Network, host: String, gameId: String, token: String) -> IO(Features.FieldMem & Policy.Network & U32):
  match st:
    case Hex.FullGameState{+turn, maxTurns, beeCost, hiveCost, wallCost, myPlayer, myResources, hexMap, cells, myBees, myHives}:
      do IO<Features.FieldMem & Policy.Network & U32>:
        res : Features.FieldMem & Policy.Network & List<&2, Hex.Order> <- think(st, fmem, net)
        numBees : Nat = List.length(&2, Hex.BeeInfo, myBees)
        numHives : Nat = List.length(&2, Hex.HiveInfo, myHives)
        postTurnOrders(res, turn, numBees, numHives, host, gameId, token)

def playTurn(cfg: Proto.Config, join: Proto.JoinInfo, fmem: Features.FieldMem, net: Policy.Network) -> IO(Features.FieldMem & Policy.Network & U32):
  match cfg:
    case Proto.Config{+host, hostname, port, +gameId, name}:
      match join:
        case Proto.JoinInfo{+player, +token}:
          do IO<Features.FieldMem & Policy.Network & U32>:
            gUrl : String = "http://" ++ host ++ "/game?id=" ++ Proto.urlEncode(gameId) ++ "&token=" ++ Proto.urlEncode(token)
            body : String <- httpGet(gUrl)
            st : Hex.FullGameState = Proto.parseFullGameStateJson(body, player)
            sendTurnOrders(st, fmem, net, host, gameId, token)

def finishPlayedTurn(c: WS.Conn, res: Features.FieldMem & Policy.Network & U32) -> LoopState:
  (fmem2, net2, played) = res
  LoopState{c, Some{played}, fmem2, net2, False{}}

def maybePlayTurn(
  go: Bool,
  turn: U32,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  fmem: Features.FieldMem,
  net: Policy.Network,
  c: WS.Conn,
  lastPlayed: Maybe<&2, U32>
) -> IO(LoopState):
  match go:
    case True{}:
      do IO<LoopState>:
        IO.print("Starting turn " ++ U32.show(turn))
        res : Features.FieldMem & Policy.Network & U32 <- playTurn(cfg, join, fmem, net)
        return finishPlayedTurn(c, res)
    case False{}:
      IO.pure(LoopState, LoopState{c, lastPlayed, fmem, net, False{}})

def handleWsTurn(
  t: Maybe<&2, U32>,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  fmem: Features.FieldMem,
  net: Policy.Network,
  c: WS.Conn,
  +lastPlayed: Maybe<&2, U32>
) -> IO(LoopState):
  match t:
    case None{}:
      IO.pure(LoopState, LoopState{c, lastPlayed, fmem, net, False{}})
    case Some{+turn}:
      maybePlayTurn(Proto.shouldPlay(turn, lastPlayed), turn, cfg, join, fmem, net, c, lastPlayed)

def handleWsMsg(
  msg: Proto.WsMsg,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  fmem: Features.FieldMem,
  net: Policy.Network,
  c: WS.Conn,
  lastPlayed: Maybe<&2, U32>
) -> IO(LoopState):
  match msg:
    case Proto.WsMsg{over, turn}:
      match over:
        case True{}:
          do IO<LoopState>:
            IO.print("Game over")
            return LoopState{c, lastPlayed, fmem, net, True{}}
        case False{}:
          handleWsTurn(turn, cfg, join, fmem, net, c, lastPlayed)

def handleIncoming(
  ev: WS.Incoming,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  fmem: Features.FieldMem,
  net: Policy.Network,
  c: WS.Conn,
  lastPlayed: Maybe<&2, U32>
) -> IO(LoopState):
  match ev:
    case WS.TextMessage{data}:
      text : String = Bytes.to_string(data)
      handleWsMsg(Proto.parseWsMsgJson(text), cfg, join, fmem, net, c, lastPlayed)
    case WS.Closed{code, reason}:
      IO.pure(LoopState, LoopState{c, lastPlayed, fmem, net, True{}})
    case WS.Binary{data}:
      IO.pure(LoopState, LoopState{c, lastPlayed, fmem, net, False{}})
    case WS.Pong{data}:
      IO.pure(LoopState, LoopState{c, lastPlayed, fmem, net, False{}})

def stepRecvResult(
  res: Result<&1, &1, U32 & String, WS.Incoming>,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  fmem: Features.FieldMem,
  net: Policy.Network,
  c: WS.Conn,
  lastPlayed: Maybe<&2, U32>
) -> IO(LoopState):
  match res:
    case Fail{(code, msg)}:
      IO.die(LoopState, 1, "websocket read failed (" ++ U32.show(code) ++ "): " ++ msg)
    case Done{ev}:
      handleIncoming(ev, cfg, join, fmem, net, c, lastPlayed)

def stepRecv(
  got: WS.Conn & Result<&1, &1, U32 & String, WS.Incoming>,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  fmem: Features.FieldMem,
  net: Policy.Network,
  lastPlayed: Maybe<&2, U32>
) -> IO(LoopState):
  (c2, res) = got
  stepRecvResult(res, cfg, join, fmem, net, c2, lastPlayed)

def turnLoop(
  fuel: Nat,
  +cfg: Proto.Config,
  +join: Proto.JoinInfo,
  +ms: U32,
  state: LoopState
) -> IO(Unit):
  match fuel:
    case 0n:
      IO.die(Unit, 1, "ws turn loop exhausted its fuel")
    case 1n+p:
      match state:
        case LoopState{c, lastPlayed, fmem, net, done}:
          match done:
            case True{}:
              IO.pure(Unit, Unit{})
            case False{}:
              do IO<Unit>:
                got : WS.Conn & Result<&1, &1, U32 & String, WS.Incoming> <- WS.recv(c, ms)
                next : LoopState <- stepRecv(got, cfg, join, fmem, net, lastPlayed)
                turnLoop(p, cfg, join, ms, next)

def connectTurnLoop(
  got: Result<&1, &1, U32 & String, WS.Conn>,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  net: Policy.Network
) -> IO(Unit):
  match got:
    case Fail{(code, msg)}:
      IO.die(Unit, 1, "ws connect failed (" ++ U32.show(code) ++ "): " ++ msg)
    case Done{conn}:
      turnLoop(U32.to_nat(2048), cfg, join, 0, LoopState{conn, None{}, Features.emptyFieldMem(), net, False{}})

def orElseWs(
  got: Result<&1, &1, U32 & String, WS.Conn>,
  fallback: IO(Result<&1, &1, U32 & String, WS.Conn>)
) -> IO(Result<&1, &1, U32 & String, WS.Conn>):
  match got:
    case Done{conn}:
      IO.pure(Result<&1, &1, U32 & String, WS.Conn>, Done{conn})
    case Fail{err}:
      fallback

def connectWsAll(
  ips: List<&2, String>,
  +port: U32,
  +hostname: String,
  +wsPath: String
) -> IO(Result<&1, &1, U32 & String, WS.Conn>):
  match ips:
    case Nil{}:
      IO.pure(Result<&1, &1, U32 & String, WS.Conn>, Fail{(0, "dns resolve failed for " ++ hostname)})
    case Con{ip, rest}:
      match rest:
        case Nil{}:
          WS.connect(ip, port, hostname, wsPath, False{}, 65536, 30000)
        case Con{nextIp, tail}:
          do IO<Result<&1, &1, U32 & String, WS.Conn>>:
            got : Result<&1, &1, U32 & String, WS.Conn> <- WS.connect(ip, port, hostname, wsPath, False{}, 65536, 30000)
            orElseWs(got, connectWsAll(Con{nextIp, tail}, port, hostname, wsPath))

def runAgent(cfg: Proto.Config) -> IO(Unit):
  match cfg:
    case Proto.Config{+host, +hostname, +port, +gameId, +name}:
      do IO<Unit>:
        join : Proto.JoinInfo <- joinGame(Proto.Config{host, hostname, port, gameId, name})
        net : Policy.Network = Weights.network()
        wsPath : String = "/ws?id=" ++ Proto.urlEncode(gameId)
        ips : List<&2, String> <- Dns.resolve.all(hostname)
        got : Result<&1, &1, U32 & String, WS.Conn> <- connectWsAll(ips, port, hostname, wsPath)
        connectTurnLoop(got, Proto.Config{host, hostname, port, gameId, name}, join, net)

def main() -> IO(Unit):
  do IO<Unit>:
    cfg : Proto.Config <- loadConfig()
    runAgent(cfg)
