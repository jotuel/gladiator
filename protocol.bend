import Base
import ./hex.bend as Hex
import bend-kit-json@0.7.3.0/json.bend as Json
import bend-kit-bytes@0.3.3.1/bytes.bend as Bytes

# ============================================================================
# Connection & Message Types
# ============================================================================

type RawConfig is Data:
  RawConfig{host: String, gameId: String, name: String}

type Config is Data:
  Config{host: String, hostname: String, port: U32, gameId: String, name: String}

type JoinInfo is Data:
  JoinInfo{player: U32, token: String}

type JoinFields is Data:
  JoinFields{player: Maybe<&2, U32>, token: Maybe<&2, String>}

type WsMsg is Data:
  WsMsg{over: Bool, turn: Maybe<&2, U32>}

type RulesInfo is Data:
  RulesInfo{maxTurns: U32, beeCost: U32, hiveCost: U32, wallCost: U32}

type ParsedEntity is Data:
  ParsedEntity{kind: Hex.EntityKind, player: U32, hasFlower: Bool}

type ParsedHex is Data:
  ParsedHex{terrain: Hex.Terrain, flowers: U32, entity: ParsedEntity}

type HexAccum is Data:
  HexAccum{
    hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
    cells: List<&2, Hex.HexCell>,
    myBees: List<&2, Hex.BeeInfo>,
    myHives: List<&2, Hex.HiveInfo>
  }

# ============================================================================
# URL / Host Helpers
# ============================================================================

def hexChar(n: Nat) -> Char:
  match n:
    case 0n:
      '0'
    case 1n:
      '1'
    case 2n:
      '2'
    case 3n:
      '3'
    case 4n:
      '4'
    case 5n:
      '5'
    case 6n:
      '6'
    case 7n:
      '7'
    case 8n:
      '8'
    case 9n:
      '9'
    case 10n:
      'A'
    case 11n:
      'B'
    case 12n:
      'C'
    case 13n:
      'D'
    case 14n:
      'E'
    case 15n+p:
      'F'

def isUnreserved(+c: Char) -> Bool:
  Bool.or(Char.is_alpha(c),
    Bool.or(Char.is_digit(c),
      Bool.or(Char.is_eq(c, '-'),
        Bool.or(Char.is_eq(c, '_'),
          Bool.or(Char.is_eq(c, '.'), Char.is_eq(c, '~'))))))

def urlEncodeChar(keep: Bool, +c: Char, rest: String) -> String:
  match keep:
    case True{}:
      SCon{c, rest}
    case False{}:
      +u : U32 = Char.to_u32(c)
      hi : Char = hexChar(U32.to_nat(U32.mod(U32.div(u, 16), 16)))
      lo : Char = hexChar(U32.to_nat(U32.mod(u, 16)))
      SCon{'%', SCon{hi, SCon{lo, rest}}}

def urlEncode(s: String) -> String:
  match s:
    case SNil{}:
      SNil{}
    case SCon{+c, rest}:
      urlEncodeChar(isUnreserved(c), c, urlEncode(rest))

def parsePortStep(ok: Bool, c: Char, acc: U32) -> U32:
  match ok:
    case True{}:
      ((acc * 10) + (Char.to_u32(c) - 48) : U32)
    case False{}:
      acc

def parsePortGo(s: String, acc: U32) -> U32:
  match s:
    case SNil{}:
      acc
    case SCon{+c, rest}:
      parsePortGo(rest, parsePortStep(Char.is_digit(c), c, acc))

def portOr80(z: Bool, p: U32) -> U32:
  match z:
    case True{}:
      80
    case False{}:
      p

def parsePort(s: String) -> U32:
  +p : U32 = parsePortGo(s, 0)
  portOr80(U32.is_zero(p), p)

def splitHostParts(parts: List<&2, String>) -> String & U32:
  match parts:
    case Nil{}:
      ("", 80)
    case Con{h, rest}:
      match rest:
        case Nil{}:
          (h, 80)
        case Con{p, tail}:
          (h, parsePort(p))

def splitHostPort(host: String) -> String & U32:
  splitHostParts(String.split(host, ':'))

# ============================================================================
# JSON Helpers
# ============================================================================

def jsonStrOfVal(v: Json.Val) -> Maybe<&2, String>:
  match v:
    case Json.Str{s}:
      Some{Bytes.to_string(s)}
    case _:
      None{}

def jsonBoolOfVal(v: Json.Val) -> Bool:
  match v:
    case Json.Flag{on}:
      on
    case _:
      False{}

def u32Or(m: Maybe<&2, U32>, fallback: U32) -> U32:
  match m:
    case None{}:
      fallback
    case Some{n}:
      n

# ============================================================================
# /join Parser
# ============================================================================

def joinFieldStep(acc: JoinFields, isId: Bool, isTok: Bool, v: Json.Val) -> JoinFields:
  match acc:
    case JoinFields{player, token}:
      match isId:
        case True{}:
          JoinFields{Json.u32(v), token}
        case False{}:
          match isTok:
            case True{}:
              JoinFields{player, jsonStrOfVal(v)}
            case False{}:
              JoinFields{player, token}

def joinFieldsOfKvs(kvs: List<&1, Bytes.Bytes & Json.Val>, acc: JoinFields) -> JoinFields:
  match kvs:
    case Nil{}:
      acc
    case Con{(k, v), rest}:
      +ks : String = Bytes.to_string(k)
      acc2 : JoinFields = joinFieldStep(acc, String.eq(ks, "id"), String.eq(ks, "token"), v)
      joinFieldsOfKvs(rest, acc2)

def joinInfoOfFields(f: JoinFields) -> Maybe<&2, JoinInfo>:
  match f:
    case JoinFields{player, token}:
      match player:
        case None{}:
          None{}
        case Some{p}:
          match token:
            case None{}:
              None{}
            case Some{t}:
              Some{JoinInfo{p, t}}

def parseJoinVal(g: Maybe<&1, Json.Val>) -> Maybe<&2, JoinInfo>:
  match g:
    case None{}:
      None{}
    case Some{val}:
      match val:
        case Json.Obj{kvs}:
          joinInfoOfFields(joinFieldsOfKvs(kvs, JoinFields{None{}, None{}}))
        case _:
          None{}

def parseJoinJson(body: String) -> Maybe<&2, JoinInfo>:
  parseJoinVal(Json.parse.bytes(Bytes.from_string(body)))

# ============================================================================
# /ws Parser & Turn Gating
# ============================================================================

def wsMsgStep(acc: WsMsg, isOver: Bool, isTurn: Bool, v: Json.Val) -> WsMsg:
  match acc:
    case WsMsg{over, turn}:
      match isOver:
        case True{}:
          WsMsg{jsonBoolOfVal(v), turn}
        case False{}:
          match isTurn:
            case True{}:
              WsMsg{over, Json.u32(v)}
            case False{}:
              WsMsg{over, turn}

def wsMsgOfKvs(kvs: List<&1, Bytes.Bytes & Json.Val>, acc: WsMsg) -> WsMsg:
  match kvs:
    case Nil{}:
      acc
    case Con{(k, v), rest}:
      +ks : String = Bytes.to_string(k)
      acc2 : WsMsg = wsMsgStep(acc, String.eq(ks, "gameOver"), String.eq(ks, "turn"), v)
      wsMsgOfKvs(rest, acc2)

def parseWsMsg(v: Maybe<&1, Json.Val>) -> WsMsg:
  match v:
    case None{}:
      WsMsg{False{}, None{}}
    case Some{val}:
      match val:
        case Json.Obj{kvs}:
          wsMsgOfKvs(kvs, WsMsg{False{}, None{}})
        case _:
          WsMsg{False{}, None{}}

def parseWsMsgJson(body: String) -> WsMsg:
  parseWsMsg(Json.parse.bytes(Bytes.from_string(body)))

def shouldPlay(turn: U32, lastPlayed: Maybe<&2, U32>) -> Bool:
  match lastPlayed:
    case None{}:
      True{}
    case Some{prev}:
      U32.is_gt(turn, prev)

# ============================================================================
# /game Full State Parser
# ============================================================================

def pickTerrain(isRock: Bool, isField: Bool) -> Hex.Terrain:
  match isRock:
    case True{}:
      Hex.TerrainRock{}
    case False{}:
      match isField:
        case True{}:
          Hex.TerrainField{}
        case False{}:
          Hex.TerrainEmpty{}

def parseTerrainStr(m: Maybe<&2, String>) -> Hex.Terrain:
  match m:
    case None{}:
      Hex.TerrainEmpty{}
    case Some{+s}:
      pickTerrain(String.eq(s, "ROCK"), String.eq(s, "FIELD"))

def pickEntityKind(isBee: Bool, isHive: Bool, isWall: Bool) -> Hex.EntityKind:
  match isBee:
    case True{}:
      Hex.EntBee{}
    case False{}:
      match isHive:
        case True{}:
          Hex.EntHive{}
        case False{}:
          match isWall:
            case True{}:
              Hex.EntWall{}
            case False{}:
              Hex.EntNone{}

def parseEntityKindStr(m: Maybe<&2, String>) -> Hex.EntityKind:
  match m:
    case None{}:
      Hex.EntNone{}
    case Some{+s}:
      pickEntityKind(String.eq(s, "BEE"), String.eq(s, "HIVE"), String.eq(s, "WALL"))

def entityFieldStep(acc: ParsedEntity, isType: Bool, isPlayer: Bool, isHasFlower: Bool, v: Json.Val) -> ParsedEntity:
  match acc:
    case ParsedEntity{kind, player, hasFlower}:
      match isType:
        case True{}:
          ParsedEntity{parseEntityKindStr(jsonStrOfVal(v)), player, hasFlower}
        case False{}:
          match isPlayer:
            case True{}:
              ParsedEntity{kind, u32Or(Json.u32(v), player), hasFlower}
            case False{}:
              match isHasFlower:
                case True{}:
                  ParsedEntity{kind, player, jsonBoolOfVal(v)}
                case False{}:
                  ParsedEntity{kind, player, hasFlower}

def entityOfKvs(kvs: List<&1, Bytes.Bytes & Json.Val>, acc: ParsedEntity) -> ParsedEntity:
  match kvs:
    case Nil{}:
      acc
    case Con{(k, v), rest}:
      +ks : String = Bytes.to_string(k)
      acc2 : ParsedEntity = entityFieldStep(
        acc,
        String.eq(ks, "type"),
        String.eq(ks, "player"),
        String.eq(ks, "hasFlower"),
        v)
      entityOfKvs(rest, acc2)

def parseEntityVal(v: Json.Val) -> ParsedEntity:
  match v:
    case Json.Obj{kvs}:
      entityOfKvs(kvs, ParsedEntity{Hex.EntNone{}, 0, False{}})
    case _:
      ParsedEntity{Hex.EntNone{}, 0, False{}}

def hexFieldStep(acc: ParsedHex, isTerrain: Bool, isRes: Bool, isEnt: Bool, v: Json.Val) -> ParsedHex:
  match acc:
    case ParsedHex{terrain, flowers, entity}:
      match isTerrain:
        case True{}:
          ParsedHex{parseTerrainStr(jsonStrOfVal(v)), flowers, entity}
        case False{}:
          match isRes:
            case True{}:
              ParsedHex{terrain, u32Or(Json.u32(v), flowers), entity}
            case False{}:
              match isEnt:
                case True{}:
                  ParsedHex{terrain, flowers, parseEntityVal(v)}
                case False{}:
                  ParsedHex{terrain, flowers, entity}

def hexOfKvs(kvs: List<&1, Bytes.Bytes & Json.Val>, acc: ParsedHex) -> ParsedHex:
  match kvs:
    case Nil{}:
      acc
    case Con{(k, v), rest}:
      +ks : String = Bytes.to_string(k)
      acc2 : ParsedHex = hexFieldStep(
        acc,
        String.eq(ks, "terrain"),
        String.eq(ks, "resources"),
        String.eq(ks, "entity"),
        v)
      hexOfKvs(rest, acc2)

def parseHexVal(v: Json.Val) -> ParsedHex:
  match v:
    case Json.Obj{kvs}:
      hexOfKvs(kvs, ParsedHex{Hex.TerrainEmpty{}, 0, ParsedEntity{Hex.EntNone{}, 0, False{}}})
    case _:
      ParsedHex{Hex.TerrainEmpty{}, 0, ParsedEntity{Hex.EntNone{}, 0, False{}}}

def addMyBeeIf(cond: Bool, bee: Hex.BeeInfo, bees: List<&2, Hex.BeeInfo>) -> List<&2, Hex.BeeInfo>:
  match cond:
    case True{}:
      Con{bee, bees}
    case False{}:
      bees

def addMyHiveIf(cond: Bool, hive: Hex.HiveInfo, hives: List<&2, Hex.HiveInfo>) -> List<&2, Hex.HiveInfo>:
  match cond:
    case True{}:
      Con{hive, hives}
    case False{}:
      hives

def isKindBee(k: Hex.EntityKind) -> Bool:
  match k:
    case Hex.EntBee{}:
      True{}
    case _:
      False{}

def isKindHive(k: Hex.EntityKind) -> Bool:
  match k:
    case Hex.EntHive{}:
      True{}
    case _:
      False{}

def recordParsedHex(
  mc: Maybe<&2, Hex.Coords>,
  +coordStr: String,
  ph: ParsedHex,
  acc: HexAccum,
  myPlayer: U32
) -> HexAccum:
  match mc:
    case None{}:
      acc
    case Some{+coords}:
      match ph:
        case ParsedHex{terrain, flowers, ParsedEntity{+entKind, +entPlayer, +hasFlower}}:
          match acc:
            case HexAccum{hexMap, cells, myBees, myHives}:
              +cell : Hex.HexCell = Hex.HexCell{coords, coordStr, terrain, flowers, entKind, entPlayer, hasFlower}
              +mine : Bool = U32.is_eq(entPlayer, myPlayer)
              hexMap2 : Map<&2, Maybe<&2, Hex.HexCell>> = Hex.setHexCell(hexMap, coordStr, cell)
              cells2 : List<&2, Hex.HexCell> = Con{cell, cells}
              myBees2 : List<&2, Hex.BeeInfo> = addMyBeeIf(Bool.and(mine, isKindBee(entKind)), Hex.BeeInfo{coords, coordStr, hasFlower}, myBees)
              myHives2 : List<&2, Hex.HiveInfo> = addMyHiveIf(Bool.and(mine, isKindHive(entKind)), Hex.HiveInfo{coords, coordStr}, myHives)
              HexAccum{hexMap2, cells2, myBees2, myHives2}

def hexesOfKvs(kvs: List<&1, Bytes.Bytes & Json.Val>, acc: HexAccum, +myPlayer: U32) -> HexAccum:
  match kvs:
    case Nil{}:
      acc
    case Con{(k, v), rest}:
      +coordStr : String = Bytes.to_string(k)
      acc2 : HexAccum = recordParsedHex(Hex.coordsParse(coordStr), coordStr, parseHexVal(v), acc, myPlayer)
      hexesOfKvs(rest, acc2, myPlayer)

def parseHexesVal(v: Json.Val, myPlayer: U32) -> HexAccum:
  match v:
    case Json.Obj{kvs}:
      hexesOfKvs(kvs, HexAccum{Hex.emptyHexMap(), Nil{}, Nil{}, Nil{}}, myPlayer)
    case _:
      HexAccum{Hex.emptyHexMap(), Nil{}, Nil{}, Nil{}}

def rulesStep(
  acc: RulesInfo,
  isMax: Bool,
  isBeeCost: Bool,
  isHiveCost: Bool,
  isWallCost: Bool,
  v: Json.Val
) -> RulesInfo:
  match acc:
    case RulesInfo{maxTurns, beeCost, hiveCost, wallCost}:
      match isMax:
        case True{}:
          RulesInfo{u32Or(Json.u32(v), maxTurns), beeCost, hiveCost, wallCost}
        case False{}:
          match isBeeCost:
            case True{}:
              RulesInfo{maxTurns, u32Or(Json.u32(v), beeCost), hiveCost, wallCost}
            case False{}:
              match isHiveCost:
                case True{}:
                  RulesInfo{maxTurns, beeCost, u32Or(Json.u32(v), hiveCost), wallCost}
                case False{}:
                  match isWallCost:
                    case True{}:
                      RulesInfo{maxTurns, beeCost, hiveCost, u32Or(Json.u32(v), wallCost)}
                    case False{}:
                      RulesInfo{maxTurns, beeCost, hiveCost, wallCost}

def rulesOfKvs(kvs: List<&1, Bytes.Bytes & Json.Val>, acc: RulesInfo) -> RulesInfo:
  match kvs:
    case Nil{}:
      acc
    case Con{(k, v), rest}:
      +ks : String = Bytes.to_string(k)
      acc2 : RulesInfo = rulesStep(
        acc,
        String.eq(ks, "maxTurns"),
        String.eq(ks, "beeCost"),
        String.eq(ks, "hiveCost"),
        String.eq(ks, "wallCost"),
        v)
      rulesOfKvs(rest, acc2)

def parseRulesVal(v: Json.Val) -> RulesInfo:
  match v:
    case Json.Obj{kvs}:
      rulesOfKvs(kvs, RulesInfo{1000, 6, 16, 1})
    case _:
      RulesInfo{1000, 6, 16, 1}

def nthU32Json(xs: List<&1, Json.Val>, idx: Nat) -> U32:
  match xs idx:
    case Nil{} _:
      0
    case Con{v, rest} 0n:
      u32Or(Json.u32(v), 0)
    case Con{v, rest} 1n+p:
      nthU32Json(rest, p)

def parseMyResourcesVal(v: Json.Val, myPlayer: U32) -> U32:
  match v:
    case Json.Arr{xs}:
      nthU32Json(xs, U32.to_nat(myPlayer))
    case _:
      0

def applyRulesToState(st: Hex.FullGameState, r: RulesInfo) -> Hex.FullGameState:
  match st r:
    case Hex.FullGameState{turn, mt, bc, hc, wc, np, mp, mr, hm, cells, bees, hives} RulesInfo{maxTurns, beeCost, hiveCost, wallCost}:
      Hex.FullGameState{turn, maxTurns, beeCost, hiveCost, wallCost, np, mp, mr, hm, cells, bees, hives}

def applyHexesToState(st: Hex.FullGameState, ha: HexAccum) -> Hex.FullGameState:
  match st ha:
    case Hex.FullGameState{turn, mt, bc, hc, wc, np, mp, mr, hm, cells, bees, hives} HexAccum{hm2, cells2, bees2, hives2}:
      Hex.FullGameState{turn, mt, bc, hc, wc, np, mp, mr, hm2, cells2, bees2, hives2}

def setTurn(st: Hex.FullGameState, turn2: U32) -> Hex.FullGameState:
  match st:
    case Hex.FullGameState{turn, mt, bc, hc, wc, np, mp, mr, hm, cells, bees, hives}:
      Hex.FullGameState{turn2, mt, bc, hc, wc, np, mp, mr, hm, cells, bees, hives}

def setNumPlayers(st: Hex.FullGameState, np2: U32) -> Hex.FullGameState:
  match st:
    case Hex.FullGameState{turn, mt, bc, hc, wc, np, mp, mr, hm, cells, bees, hives}:
      Hex.FullGameState{turn, mt, bc, hc, wc, np2, mp, mr, hm, cells, bees, hives}

def setMyResources(st: Hex.FullGameState, mr2: U32) -> Hex.FullGameState:
  match st:
    case Hex.FullGameState{turn, mt, bc, hc, wc, np, mp, mr, hm, cells, bees, hives}:
      Hex.FullGameState{turn, mt, bc, hc, wc, np, mp, mr2, hm, cells, bees, hives}

def gameStateStep(
  isTurn: Bool,
  isRules: Bool,
  isNumPlayers: Bool,
  isRes: Bool,
  isHexes: Bool,
  acc: Hex.FullGameState,
  v: Json.Val,
  myPlayer: U32
) -> Hex.FullGameState:
  match isTurn:
    case True{}:
      setTurn(acc, u32Or(Json.u32(v), 0))
    case False{}:
      match isRules:
        case True{}:
          applyRulesToState(acc, parseRulesVal(v))
        case False{}:
          match isNumPlayers:
            case True{}:
              setNumPlayers(acc, u32Or(Json.u32(v), 2))
            case False{}:
              match isRes:
                case True{}:
                  setMyResources(acc, parseMyResourcesVal(v, myPlayer))
                case False{}:
                  match isHexes:
                    case True{}:
                      applyHexesToState(acc, parseHexesVal(v, myPlayer))
                    case False{}:
                      acc

def gameStateOfKvs(kvs: List<&1, Bytes.Bytes & Json.Val>, acc: Hex.FullGameState, +myPlayer: U32) -> Hex.FullGameState:
  match kvs:
    case Nil{}:
      acc
    case Con{(k, v), rest}:
      +ks : String = Bytes.to_string(k)
      acc2 : Hex.FullGameState = gameStateStep(
        String.eq(ks, "turn"),
        String.eq(ks, "rules"),
        String.eq(ks, "numPlayers"),
        String.eq(ks, "playerResources"),
        String.eq(ks, "hexes"),
        acc,
        v,
        myPlayer)
      gameStateOfKvs(rest, acc2, myPlayer)

def emptyFullGameState(myPlayer: U32) -> Hex.FullGameState:
  Hex.FullGameState{0, 1000, 6, 16, 1, 2, myPlayer, 0, Hex.emptyHexMap(), Nil{}, Nil{}, Nil{}}

def parseGameStateVal(g: Maybe<&1, Json.Val>, +myPlayer: U32) -> Hex.FullGameState:
  match g:
    case None{}:
      emptyFullGameState(myPlayer)
    case Some{val}:
      match val:
        case Json.Obj{kvs}:
          gameStateOfKvs(kvs, emptyFullGameState(myPlayer), myPlayer)
        case _:
          emptyFullGameState(myPlayer)

def parseFullGameStateJson(body: String, myPlayer: U32) -> Hex.FullGameState:
  parseGameStateVal(Json.parse.bytes(Bytes.from_string(body)), myPlayer)

# ============================================================================
# Order JSON Serialization
# ============================================================================

def jsonSuffix() -> String:
  "\"" ++ "}"

def orderJson(o: Hex.Order) -> String:
  match o:
    case Hex.Order{kind, coords, hasDir, direction}:
      match hasDir:
        case True{}:
          "{\"type\":\"" ++ kind ++ "\",\"coords\":\"" ++ coords ++ "\",\"direction\":\"" ++ Hex.directionText(direction) ++ jsonSuffix()
        case False{}:
          "{\"type\":\"" ++ kind ++ "\",\"coords\":\"" ++ coords ++ jsonSuffix()

def ordersJsonList(xs: List<&2, Hex.Order>) -> List<&2, String>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{o, rest}:
      Con{orderJson(o), ordersJsonList(rest)}

def ordersJson(orders: List<&2, Hex.Order>) -> String:
  "[" ++ String.join(ordersJsonList(orders), ",") ++ "]"

def cappedOrdersJson(orders: List<&2, Hex.Order>, numBees: Nat, numHives: Nat) -> String:
  ordersJson(Hex.takeOrders(Hex.maxOrdersFor(numBees, numHives), orders))
