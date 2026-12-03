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
  LoopState{conn: WS.Conn, lastPlayed: Maybe<&2, U32>, done: Bool}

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

def decideBeePure(+state: Hex.FullGameState, +bee: Hex.BeeInfo, net: Policy.Network) -> Budget.BeeDecision:
  match bee:
    case Hex.BeeInfo{coords, coordStr, hasFlower}:
      feats : List<&2, Policy.I32> = Features.extract(state, bee)
      +mask : List<&2, Bool> = Hex.legalActions(state, bee)
      +logits : List<&2, Policy.I32> = Policy.forward(feats, net)
      primary : Maybe<&2, Hex.Action> = actionFromChoice(Policy.maskedArgmax(logits, mask))
      fallbacks : List<&2, Hex.Action> = actionsFromIndices(Policy.rankedMaskedActions(logits, Budget.noSpendMask(mask)))
      Budget.BeeDecision{coordStr, primary, fallbacks}

def decideBee(state: Hex.FullGameState, bee: Hex.BeeInfo, net: Policy.Network) -> IO(Budget.BeeDecision):
  IO.pure(Budget.BeeDecision, decideBeePure(state, bee, net))

def forkBees(
  bees: List<&2, Hex.BeeInfo>,
  +state: Hex.FullGameState,
  +net: Policy.Network
) -> IO(List<&1, Chan(Budget.BeeDecision)>):
  match bees:
    case Nil{}:
      IO.pure(List<&1, Chan(Budget.BeeDecision)>, Nil{})
    case Con{bee, rest}:
      do IO<List<&1, Chan(Budget.BeeDecision)>>:
        ch : Chan(Budget.BeeDecision) <- IO.fork(Budget.BeeDecision, decideBee(state, bee, net))
        chs : List<&1, Chan(Budget.BeeDecision)> <- forkBees(rest, state, net)
        return (Con{ch, chs} : List<&1, Chan(Budget.BeeDecision)>)

def joinBees(chans: List<&1, Chan(Budget.BeeDecision)>) -> IO(List<&2, Budget.BeeDecision>):
  match chans:
    case Nil{}:
      IO.pure(List<&2, Budget.BeeDecision>, Nil{})
    case Con{ch, rest}:
      do IO<List<&2, Budget.BeeDecision>>:
        dec : Budget.BeeDecision <- IO.join(Budget.BeeDecision, ch)
        decs : List<&2, Budget.BeeDecision> <- joinBees(rest)
        return (Con{dec, decs} : List<&2, Budget.BeeDecision>)

def think(+state: Hex.FullGameState, net: Policy.Network) -> IO(List<&2, Hex.Order>):
  match state:
    case Hex.FullGameState{turn, maxTurns, beeCost, hiveCost, wallCost, myPlayer, myResources, hexMap, cells, +myBees, +myHives}:
      do IO<List<&2, Hex.Order>>:
        chans : List<&1, Chan(Budget.BeeDecision)> <- forkBees(myBees, state, net)
        decisions : List<&2, Budget.BeeDecision> <- joinBees(chans)
        return Budget.reconcileBudgets(
          decisions,
          myHives,
          hexMap,
          U32.to_nat(myResources),
          U32.to_nat(wallCost),
          U32.to_nat(hiveCost),
          U32.to_nat(beeCost),
          turn,
          maxTurns,
          List.length(&2, Hex.BeeInfo, myBees),
          List.length(&2, Hex.HiveInfo, myHives))

# ============================================================================
# Turn Execution & WebSocket Loop
# ============================================================================

def sendTurnOrders(+st: Hex.FullGameState, net: Policy.Network, host: String, gameId: String, token: String) -> IO(U32):
  match st:
    case Hex.FullGameState{+turn, maxTurns, beeCost, hiveCost, wallCost, myPlayer, myResources, hexMap, cells, myBees, myHives}:
      do IO<U32>:
        orders : List<&2, Hex.Order> <- think(st, net)
        numBees : Nat = List.length(&2, Hex.BeeInfo, myBees)
        numHives : Nat = List.length(&2, Hex.HiveInfo, myHives)
        oUrl : String = "http://" ++ host ++ "/orders?id=" ++ Proto.urlEncode(gameId) ++ "&token=" ++ Proto.urlEncode(token) ++ "&turn=" ++ U32.show(turn)
        res : String <- httpPostJson(oUrl, Proto.cappedOrdersJson(orders, numBees, numHives))
        return turn

def playTurn(cfg: Proto.Config, join: Proto.JoinInfo, net: Policy.Network) -> IO(U32):
  match cfg:
    case Proto.Config{+host, hostname, port, +gameId, name}:
      match join:
        case Proto.JoinInfo{+player, +token}:
          do IO<U32>:
            gUrl : String = "http://" ++ host ++ "/game?id=" ++ Proto.urlEncode(gameId) ++ "&token=" ++ Proto.urlEncode(token)
            body : String <- httpGet(gUrl)
            st : Hex.FullGameState = Proto.parseFullGameStateJson(body, player)
            sendTurnOrders(st, net, host, gameId, token)

def maybePlayTurn(
  go: Bool,
  turn: U32,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  net: Policy.Network,
  c: WS.Conn,
  lastPlayed: Maybe<&2, U32>
) -> IO(LoopState):
  match go:
    case True{}:
      do IO<LoopState>:
        IO.print("Starting turn " ++ U32.show(turn))
        played : U32 <- playTurn(cfg, join, net)
        return LoopState{c, Some{played}, False{}}
    case False{}:
      IO.pure(LoopState, LoopState{c, lastPlayed, False{}})

def handleWsTurn(
  t: Maybe<&2, U32>,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  net: Policy.Network,
  c: WS.Conn,
  +lastPlayed: Maybe<&2, U32>
) -> IO(LoopState):
  match t:
    case None{}:
      IO.pure(LoopState, LoopState{c, lastPlayed, False{}})
    case Some{+turn}:
      maybePlayTurn(Proto.shouldPlay(turn, lastPlayed), turn, cfg, join, net, c, lastPlayed)

def handleWsMsg(
  msg: Proto.WsMsg,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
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
            return LoopState{c, lastPlayed, True{}}
        case False{}:
          handleWsTurn(turn, cfg, join, net, c, lastPlayed)

def handleIncoming(
  ev: WS.Incoming,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  net: Policy.Network,
  c: WS.Conn,
  lastPlayed: Maybe<&2, U32>
) -> IO(LoopState):
  match ev:
    case WS.TextMessage{data}:
      text : String = Bytes.to_string(data)
      handleWsMsg(Proto.parseWsMsgJson(text), cfg, join, net, c, lastPlayed)
    case WS.Closed{code, reason}:
      IO.pure(LoopState, LoopState{c, lastPlayed, True{}})
    case WS.Binary{data}:
      IO.pure(LoopState, LoopState{c, lastPlayed, False{}})
    case WS.Pong{data}:
      IO.pure(LoopState, LoopState{c, lastPlayed, False{}})

def stepRecvResult(
  res: Result<&1, &1, U32 & String, WS.Incoming>,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  net: Policy.Network,
  c: WS.Conn,
  lastPlayed: Maybe<&2, U32>
) -> IO(LoopState):
  match res:
    case Fail{(code, msg)}:
      IO.die(LoopState, 1, "websocket read failed (" ++ U32.show(code) ++ "): " ++ msg)
    case Done{ev}:
      handleIncoming(ev, cfg, join, net, c, lastPlayed)

def stepRecv(
  got: WS.Conn & Result<&1, &1, U32 & String, WS.Incoming>,
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  net: Policy.Network,
  lastPlayed: Maybe<&2, U32>
) -> IO(LoopState):
  (c2, res) = got
  stepRecvResult(res, cfg, join, net, c2, lastPlayed)

def turnLoop(
  fuel: Nat,
  +cfg: Proto.Config,
  +join: Proto.JoinInfo,
  +net: Policy.Network,
  +ms: U32,
  state: LoopState
) -> IO(Unit):
  match fuel:
    case 0n:
      IO.die(Unit, 1, "ws turn loop exhausted its fuel")
    case 1n+p:
      match state:
        case LoopState{c, lastPlayed, done}:
          match done:
            case True{}:
              IO.pure(Unit, Unit{})
            case False{}:
              do IO<Unit>:
                got : WS.Conn & Result<&1, &1, U32 & String, WS.Incoming> <- WS.recv(c, ms)
                next : LoopState <- stepRecv(got, cfg, join, net, lastPlayed)
                turnLoop(p, cfg, join, net, ms, next)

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
      turnLoop(U32.to_nat(2048), cfg, join, net, 0, LoopState{conn, None{}, False{}})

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
