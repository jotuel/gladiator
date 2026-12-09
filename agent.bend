import Base
import ./hex.bend as Hex
import ./protocol.bend as Proto
import ./policy.bend as Policy
import ./features.bend as Features
import ./budget.bend as Assign
import ./weights.bend as Weights
import bend-kit-http@0.45.1.0/http.bend as Http
import bend-kit-http@0.45.1.0/pure.bend as Pure
import bend-kit-bytes@0.3.3.3/bytes.bend as Bytes
import bend-kit-dns@0.8.1.0/dns.bend as Dns
import bend-kit-websocket@0.5.0.0/websocket.bend as WS

type LoopState is Type:
  LoopState{
    conn: WS.Conn,
    lastPlayed: Maybe<&2, U32>,
    fmem: Features.FieldMem,
    net: Policy.Network,
    done: Bool
  }

type PreCand is Data:
  PreCand{
    baseSc: F32,
    cand: Features.Candidate
  }

type BeeCands is Data:
  BeeCands{
    beeIdx: Nat,
    beeCoords: Hex.Coords,
    beeCoordStr: String,
    beeHasFlower: Bool,
    cands: List<&2, PreCand>
  }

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
# Parallel Per-Bee Candidate Generation + Sequential PairNet/MacroNet Scoring
# ============================================================================

def beeBfsFor(hf: Bool, cm: Map<&2, Maybe<&2, Features.MemCell>>, bc: Hex.Coords) -> Map<&2, U32>:
  match hf:
    case True{}:
      Features.emptyU32Map()
    case False{}:
      Features.bfsFrom(cm, bc, 22n)

def countOwnR3(bees: List<&2, Hex.BeeInfo>, +tc: Hex.Coords) -> U32:
  match bees:
    case Nil{}:
      0
    case Con{Hex.BeeInfo{bc, bcs, hf}, rest}:
      U32.add(Bool.pick(U32, Nat.is_le(Hex.hexDistance(tc, bc), 3n), 1, 0), countOwnR3(rest, tc))

def countEnemyR3(enemies: List<&2, Features.EnemyBeeInfo>, +tc: Hex.Coords) -> U32:
  match enemies:
    case Nil{}:
      0
    case Con{Features.EnemyBeeInfo{ec, ecs, hf}, rest}:
      U32.add(Bool.pick(U32, Nat.is_le(Hex.hexDistance(tc, ec), 3n), 1, 0), countEnemyR3(rest, tc))

def outnumberedPenCheck(
  check: Bool,
  +tc: Hex.Coords,
  myBees: List<&2, Hex.BeeInfo>,
  eBees: List<&2, Features.EnemyBeeInfo>
) -> F32:
  match check:
    case False{}:
      0.0
    case True{}:
      Bool.pick(F32, U32.is_lt(countOwnR3(myBees, tc), countEnemyR3(eBees, tc)), 4.0, 0.0)

def outnumberedFarPen(
  kind: Features.TargetKind,
  +tc: Hex.Coords,
  numPlayers: U32,
  dHive: Map<&2, U32>,
  myBees: List<&2, Hex.BeeInfo>,
  eBees: List<&2, Features.EnemyBeeInfo>
) -> F32:
  match kind:
    case Features.TargetField{}:
      outnumberedPenCheck(
        Bool.and(U32.is_ge(numPlayers, 4), U32.is_gt(Features.lookupU32(dHive, Hex.coordsKey(tc), 999), 4)),
        tc,
        myBees,
        eBees)
    case _:
      0.0

def insertPreCandBranch(
  better: Bool,
  item: PreCand,
  h: PreCand,
  t: List<&2, PreCand>,
  tail: Nat -> List<&2, PreCand>
) -> List<&2, PreCand>:
  match better:
    case True{}:
      Con{item, Con{h, t}}
    case False{}:
      Con{h, tail(0n)}

def insertPreCand(xs: List<&2, PreCand>, item: PreCand) -> List<&2, PreCand>:
  match xs item:
    case Nil{} it:
      Con{it, Nil{}}
    case Con{PreCand{+hs, hc}, +t} PreCand{+isc, +ic}:
      insertPreCandBranch(Policy.f32Better(isc, hs), PreCand{isc, ic}, PreCand{hs, hc}, t, u => insertPreCand(t, PreCand{isc, ic}))

def takePreCands(n: Nat, xs: List<&2, PreCand>) -> List<&2, PreCand>:
  match n xs:
    case 0n _:
      Nil{}
    case 1n+p Nil{}:
      Nil{}
    case 1n+p Con{h, t}:
      Con{h, takePreCands(p, t)}

def sortPreCands(
  xs: List<&2, Features.Candidate>,
  +numPlayers: U32,
  +dHive: Map<&2, U32>,
  +myBees: List<&2, Hex.BeeInfo>,
  +eBees: List<&2, Features.EnemyBeeInfo>,
  acc: List<&2, PreCand>
) -> List<&2, PreCand>:
  match xs:
    case Nil{}:
      acc
    case Con{Features.Candidate{+k, +tc, ts, +feats, cap}, rest}:
      pen : F32 = outnumberedFarPen(k, tc, numPlayers, dHive, myBees, eBees)
      sc : F32 = F32.sub(Policy.baseMacroScore(feats), pen)
      sortPreCands(rest, numPlayers, dHive, myBees, eBees, insertPreCand(acc, PreCand{sc, Features.Candidate{k, tc, ts, feats, cap}}))

def prepBeePure(
  beeIdx: Nat,
  +state: Hex.FullGameState,
  +td: Features.TurnData,
  +bee: Hex.BeeInfo
) -> BeeCands:
  match state td bee:
    case Hex.FullGameState{turn, mt, bc0, hc0, wc0, numPlayers, mp, mr, hm, cells, myBees, myHives} Features.TurnData{Features.FieldMem{cm, kf, kw}, dHive, liv, front, hs, eb, oh, ob, ebm, ea, ef, al, nl, nh} Hex.BeeInfo{+bc, bcs, +hf}:
      beeBFS : Map<&2, U32> = beeBfsFor(hf, cm, bc)
      rawCands : List<&2, Features.Candidate> = Features.generateCandidates(state, td, bee, beeBFS)
      cands : List<&2, PreCand> = takePreCands(5n, sortPreCands(rawCands, numPlayers, dHive, myBees, eb, Nil{}))
      BeeCands{beeIdx, bc, bcs, hf, cands}

def prepBee(beeIdx: Nat, state: Hex.FullGameState, td: Features.TurnData, bee: Hex.BeeInfo) -> IO(BeeCands):
  IO.pure(BeeCands, prepBeePure(beeIdx, state, td, bee))

def forkBeesGo(
  bees: List<&2, Hex.BeeInfo>,
  +beeIdx: Nat,
  +state: Hex.FullGameState,
  +td: Features.TurnData
) -> IO(List<&1, Chan(BeeCands)>):
  match bees:
    case Nil{}:
      IO.pure(List<&1, Chan(BeeCands)>, Nil{})
    case Con{bee, rest}:
      do IO<List<&1, Chan(BeeCands)>>:
        ch : Chan(BeeCands) <- IO.fork(BeeCands, prepBee(beeIdx, state, td, bee))
        chs : List<&1, Chan(BeeCands)> <- forkBeesGo(rest, 1n+beeIdx, state, td)
        return (Con{ch, chs} : List<&1, Chan(BeeCands)>)

def joinBees(chans: List<&1, Chan(BeeCands)>) -> IO(List<&2, BeeCands>):
  match chans:
    case Nil{}:
      IO.pure(List<&2, BeeCands>, Nil{})
    case Con{ch, rest}:
      do IO<List<&2, BeeCands>>:
        bc : BeeCands <- IO.join(BeeCands, ch)
        bcs : List<&2, BeeCands> <- joinBees(rest)
        return (Con{bc, bcs} : List<&2, BeeCands>)

def scoreCandStep(
  res: Policy.Network & F32,
  beeIdx: Nat,
  beeCoords: Hex.Coords,
  beeCoordStr: String,
  beeHasFlower: Bool,
  cand: Features.Candidate,
  acc: List<&2, Assign.ScoredPair>,
  tail: Policy.Network -> List<&2, Assign.ScoredPair> -> Policy.Network & List<&2, Assign.ScoredPair>
) -> Policy.Network & List<&2, Assign.ScoredPair>:
  (net2, sc) = res
  tail(net2, Con{Assign.ScoredPair{beeIdx, beeCoords, beeCoordStr, beeHasFlower, cand, sc}, acc})

def scoreCandsBaseOnly(
  cands: List<&2, PreCand>,
  +beeIdx: Nat,
  +beeCoords: Hex.Coords,
  +beeCoordStr: String,
  +beeHasFlower: Bool,
  net: Policy.Network,
  acc: List<&2, Assign.ScoredPair>
) -> Policy.Network & List<&2, Assign.ScoredPair>:
  match cands:
    case Nil{}:
      (net, acc)
    case Con{PreCand{sc, cand}, rest}:
      scoreCandsBaseOnly(rest, beeIdx, beeCoords, beeCoordStr, beeHasFlower, net, Con{Assign.ScoredPair{beeIdx, beeCoords, beeCoordStr, beeHasFlower, cand, sc}, acc})

def scoreCandsWithNet(
  cands: List<&2, PreCand>,
  +beeIdx: Nat,
  +beeCoords: Hex.Coords,
  +beeCoordStr: String,
  net: Policy.Network,
  acc: List<&2, Assign.ScoredPair>
) -> Policy.Network & List<&2, Assign.ScoredPair>:
  match cands:
    case Nil{}:
      (net, acc)
    case Con{PreCand{baseSc, +cand}, rest}:
      match cand:
        case Features.Candidate{kind, tc, tstr, feats, cap}:
          scoreCandStep(
            Policy.forwardPairScoreAdd(baseSc, Policy.forward(feats, net)),
            beeIdx,
            beeCoords,
            beeCoordStr,
            False{},
            cand,
            acc,
            net2 => acc2 => scoreCandsWithNet(rest, beeIdx, beeCoords, beeCoordStr, net2, acc2))

def scoreCandsForBee(
  cands: List<&2, PreCand>,
  +beeIdx: Nat,
  +beeCoords: Hex.Coords,
  +beeCoordStr: String,
  +beeHasFlower: Bool,
  net: Policy.Network,
  acc: List<&2, Assign.ScoredPair>
) -> Policy.Network & List<&2, Assign.ScoredPair>:
  match beeHasFlower:
    case True{}:
      scoreCandsBaseOnly(cands, beeIdx, beeCoords, beeCoordStr, True{}, net, acc)
    case False{}:
      scoreCandsWithNet(cands, beeIdx, beeCoords, beeCoordStr, net, acc)

def scoreAllBeesStep(
  res: Policy.Network & List<&2, Assign.ScoredPair>,
  tail: Policy.Network -> List<&2, Assign.ScoredPair> -> Policy.Network & List<&2, Assign.ScoredPair>
) -> Policy.Network & List<&2, Assign.ScoredPair>:
  (net2, acc2) = res
  tail(net2, acc2)

def scoreAllBees(
  beeCands: List<&2, BeeCands>,
  net: Policy.Network,
  acc: List<&2, Assign.ScoredPair>
) -> Policy.Network & List<&2, Assign.ScoredPair>:
  match beeCands:
    case Nil{}:
      (net, acc)
    case Con{BeeCands{bi, bc, bs, hf, cands}, rest}:
      scoreAllBeesStep(
        scoreCandsForBee(cands, bi, bc, bs, hf, net, acc),
        net2 => acc2 => scoreAllBees(rest, net2, acc2))

def finishThinkScored(
  fmem2: Features.FieldMem,
  state: Hex.FullGameState,
  td: Features.TurnData,
  scoredRes: Policy.Network & List<&2, Assign.ScoredPair>
) -> Features.FieldMem & Policy.Network & List<&2, Hex.Order>:
  (net2, pairs) = scoredRes
  (fmem2, net2, Assign.decideOrders(state, td, pairs))

def thinkWithTurnData(
  +state: Hex.FullGameState,
  +td: Features.TurnData,
  net: Policy.Network
) -> IO(Features.FieldMem & Policy.Network & List<&2, Hex.Order>):
  match state td:
    case Hex.FullGameState{turn, mt, bc, hc, wc, np, mp, mr, hm, cells, myBees, myHives} Features.TurnData{fmem2, dHive, liv, front, hs, eb, oh, ob, ebm, ea, ef, al, nl, nh}:
      do IO<Features.FieldMem & Policy.Network & List<&2, Hex.Order>>:
        chans : List<&1, Chan(BeeCands)> <- forkBeesGo(myBees, 0n, state, td)
        beeCands : List<&2, BeeCands> <- joinBees(chans)
        return finishThinkScored(fmem2, state, td, scoreAllBees(beeCands, net, Nil{}))

def think(
  +state: Hex.FullGameState,
  fmem: Features.FieldMem,
  net: Policy.Network
) -> IO(Features.FieldMem & Policy.Network & List<&2, Hex.Order>):
  thinkWithTurnData(state, Features.buildTurnData(fmem, state), net)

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

def sendTurnOrders(
  +st: Hex.FullGameState,
  fmem: Features.FieldMem,
  net: Policy.Network,
  host: String,
  gameId: String,
  token: String
) -> IO(Features.FieldMem & Policy.Network & U32):
  match st:
    case Hex.FullGameState{+turn, mt, bc, hc, wc, np, mp, mr, hm, cells, myBees, myHives}:
      do IO<Features.FieldMem & Policy.Network & U32>:
        res : Features.FieldMem & Policy.Network & List<&2, Hex.Order> <- think(st, fmem, net)
        numBees : Nat = List.length(&2, Hex.BeeInfo, myBees)
        numHives : Nat = List.length(&2, Hex.HiveInfo, myHives)
        postTurnOrders(res, turn, numBees, numHives, host, gameId, token)

def playTurn(
  cfg: Proto.Config,
  join: Proto.JoinInfo,
  fmem: Features.FieldMem,
  net: Policy.Network
) -> IO(Features.FieldMem & Policy.Network & U32):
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
        net : Policy.Network = Weights.pairNetwork()
        wsPath : String = "/ws?id=" ++ Proto.urlEncode(gameId)
        ips : List<&2, String> <- Dns.resolve.all(hostname)
        got : Result<&1, &1, U32 & String, WS.Conn> <- connectWsAll(ips, port, hostname, wsPath)
        connectTurnLoop(got, Proto.Config{host, hostname, port, gameId, name}, join, net)

def main() -> IO(Unit):
  do IO<Unit>:
    cfg : Proto.Config <- loadConfig()
    runAgent(cfg)
