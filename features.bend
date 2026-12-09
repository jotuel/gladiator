import Base
import ./hex.bend as Hex
import ./policy.bend as Policy

# ============================================================================
# PairNet (24-dim Q10) + MacroNet (10-dim Q10) Feature Extractor & FieldMem
# Mirrors train-go/pairwise/features.go
# ============================================================================

type TargetKind is Data:
  TargetField{}
  TargetHiveSite{}
  TargetEnemyCarry{}
  TargetEnemyEmpty{}
  TargetFrontier{}
  TargetDeliverOrStay{}

type Candidate is Data:
  Candidate{
    kind: TargetKind,
    coords: Hex.Coords,
    coordStr: String,
    feats: List<&2, Policy.I32>,
    capacity: Nat
  }

type EnemyBeeInfo is Data:
  EnemyBeeInfo{coords: Hex.Coords, coordStr: String, hasFlower: Bool}

type HiveSiteInfo is Data:
  HiveSiteInfo{coords: Hex.Coords, coordStr: String, adjLiv: U32, distH: U32}

type MemCell is Data:
  MemCell{
    coords: Hex.Coords,
    coordStr: String,
    terrain: Hex.Terrain,
    lastFlowers: U32,
    lastSeenTurn: U32,
    staticBlock: Bool,
    offMap: Bool
  }

type FieldMem is Data:
  FieldMem{
    cells: Map<&2, Maybe<&2, MemCell>>,
    knownFields: List<&2, Hex.Coords>,
    knownWalkable: List<&2, Hex.Coords>
  }

type TurnData is Data:
  TurnData{
    fmem: FieldMem,
    dHive: Map<&2, U32>,
    livingFields: List<&2, Hex.Coords>,
    frontierHexes: List<&2, Hex.Coords>,
    hiveSites: List<&2, HiveSiteInfo>,
    enemyBees: List<&2, EnemyBeeInfo>,
    ownHiveMap: Map<&2, Bool>,
    ownBeeMap: Map<&2, Bool>,
    enemyBeeMap: Map<&2, Bool>,
    enemyAdjMap: Map<&2, Bool>,
    estFlowersMap: Map<&2, U32>,
    adjLivMap: Map<&2, U32>,
    numLivingFields: U32,
    numHiveSites: U32
  }

type EntityScan is Data:
  EntityScan{
    ownHiveMap: Map<&2, Bool>,
    ownBeeMap: Map<&2, Bool>,
    enemyBeeMap: Map<&2, Bool>,
    enemyAdjMap: Map<&2, Bool>,
    enemyBees: List<&2, EnemyBeeInfo>
  }

type FieldScan is Data:
  FieldScan{
    estFlowersMap: Map<&2, U32>,
    adjLivMap: Map<&2, U32>,
    livingFields: List<&2, Hex.Coords>,
    numLivingFields: U32
  }

type BfsState is Data:
  BfsState{dists: Map<&2, U32>, nextQ: List<&2, Hex.Coords>}

type ScoredCoord is Data:
  ScoredCoord{coords: Hex.Coords, coordStr: String, dist: U32, prio: U32}

# ============================================================================
# Basic Helpers & Map Lookups
# ============================================================================

def allDirs() -> List<&2, Hex.Direction>:
  [Hex.DirE{}, Hex.DirNE{}, Hex.DirNW{}, Hex.DirW{}, Hex.DirSW{}, Hex.DirSE{}]

def targetKindTag(k: TargetKind) -> String:
  match k:
    case TargetField{}:
      "F"
    case TargetHiveSite{}:
      "H"
    case TargetEnemyCarry{}:
      "C"
    case TargetEnemyEmpty{}:
      "E"
    case TargetFrontier{}:
      "X"
    case TargetDeliverOrStay{}:
      "D"

def targetKey(k: TargetKind, coordStr: String) -> String:
  targetKindTag(k) ++ ":" ++ coordStr

def boolToQ10(b: Bool) -> Policy.I32:
  match b:
    case True{}:
      Policy.i32One()
    case False{}:
      Policy.i32Zero()

def emptyMemMap() -> Map<&2, Maybe<&2, MemCell>>:
  Map.new(&2, Maybe<&2, MemCell>)

def emptyBoolMap() -> Map<&2, Bool>:
  Map.new(&2, Bool)

def emptyU32Map() -> Map<&2, U32>:
  Map.new(&2, U32)

def emptyFieldMem() -> FieldMem:
  FieldMem{emptyMemMap(), Nil{}, Nil{}}

def lookupMemUnwrap(p: Map<&2, Maybe<&2, MemCell>> & Maybe<&2, MemCell>) -> Maybe<&2, MemCell>:
  (m2, v) = p
  v

def lookupMem(m: Map<&2, Maybe<&2, MemCell>>, k: String) -> Maybe<&2, MemCell>:
  lookupMemUnwrap(Map.get(Maybe<&2, MemCell>, None{}, m, k))

def lookupBoolUnwrap(p: Map<&2, Bool> & Bool) -> Bool:
  (m2, v) = p
  v

def lookupBool(m: Map<&2, Bool>, k: String) -> Bool:
  lookupBoolUnwrap(Map.get(Bool, False{}, m, k))

def lookupU32Unwrap(p: Map<&2, U32> & U32) -> U32:
  (m2, v) = p
  v

def lookupU32(m: Map<&2, U32>, k: String, defVal: U32) -> U32:
  lookupU32Unwrap(Map.get(U32, defVal, m, k))

def isMemNone(m: Maybe<&2, MemCell>) -> Bool:
  match m:
    case None{}:
      True{}
    case Some{x}:
      False{}

def isHexCellNone(m: Maybe<&2, Hex.HexCell>) -> Bool:
  match m:
    case None{}:
      True{}
    case Some{x}:
      False{}

def isFieldTerrain(t: Hex.Terrain) -> Bool:
  match t:
    case Hex.TerrainField{}:
      True{}
    case _:
      False{}

def isEmptyTerrain(t: Hex.Terrain) -> Bool:
  match t:
    case Hex.TerrainEmpty{}:
      True{}
    case _:
      False{}

def isStaticBlockEnt(k: Hex.EntityKind) -> Bool:
  match k:
    case Hex.EntWall{}:
      True{}
    case Hex.EntHive{}:
      True{}
    case _:
      False{}

def isMemCellBlocked(mc: MemCell) -> Bool:
  match mc:
    case MemCell{c, cs, terrain, lf, lst, staticBlock, offMap}:
      Bool.or(offMap, Bool.or(staticBlock, Bool.not(Hex.isTerrainWalkable(terrain))))

def isBlockedMemOpt(m: Maybe<&2, MemCell>) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{mc}:
      isMemCellBlocked(mc)

def isBlockedKey(m: Map<&2, Maybe<&2, MemCell>>, k: String) -> Bool:
  isBlockedMemOpt(lookupMem(m, k))

# ============================================================================
# Persistent FieldMem Update + FOV=4 Off-Map Detection
# ============================================================================

def updateOneMemCell(mem: FieldMem, cell: Hex.HexCell, turn: U32) -> FieldMem:
  match mem cell:
    case FieldMem{+cm, +kf, +kw} Hex.HexCell{+c, +cs, +terrain, flowers, entKind, entPlayer, hasFlower}:
      +isNew : Bool = isMemNone(lookupMem(cm, cs))
      sb : Bool = isStaticBlockEnt(entKind)
      mc : MemCell = MemCell{c, cs, terrain, flowers, turn, sb, False{}}
      cm2 : Map<&2, Maybe<&2, MemCell>> = Map.set(&2, Maybe<&2, MemCell>, cm, cs, Some{mc})
      kf2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, Bool.and(isNew, isFieldTerrain(terrain)), Con{c, kf}, kf)
      kw2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, Bool.and(isNew, Hex.isTerrainWalkable(terrain)), Con{c, kw}, kw)
      FieldMem{cm2, kf2, kw2}

def updateMemCellsGo(cells: List<&2, Hex.HexCell>, mem: FieldMem, +turn: U32) -> FieldMem:
  match cells:
    case Nil{}:
      mem
    case Con{cell, rest}:
      updateMemCellsGo(rest, updateOneMemCell(mem, cell, turn), turn)

def isNearOwnBees(bees: List<&2, Hex.BeeInfo>, +c: Hex.Coords) -> Bool:
  match bees:
    case Nil{}:
      False{}
    case Con{Hex.BeeInfo{bc, bcs, hf}, rest}:
      Bool.or(Nat.is_le(Hex.hexDistance(c, bc), 3n), isNearOwnBees(rest, c))

def isNearOwnHives(hives: List<&2, Hex.HiveInfo>, +c: Hex.Coords) -> Bool:
  match hives:
    case Nil{}:
      False{}
    case Con{Hex.HiveInfo{hc, hcs}, rest}:
      Bool.or(Nat.is_le(Hex.hexDistance(c, hc), 3n), isNearOwnHives(rest, c))

def markOffMapDirs(
  dirs: List<&2, Hex.Direction>,
  +c: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +turn: U32,
  +cm: Map<&2, Maybe<&2, MemCell>>
) -> Map<&2, Maybe<&2, MemCell>>:
  match dirs:
    case Nil{}:
      cm
    case Con{d, rest}:
      +nb : Hex.Coords = Hex.step(c, d)
      +nbStr : String = Hex.coordsShow(nb)
      missing : Bool = isHexCellNone(Hex.lookupCell(hexMap, nbStr))
      cm2 : Map<&2, Maybe<&2, MemCell>> = Bool.pick(
        Map<&2, Maybe<&2, MemCell>>,
        missing,
        Map.set(&2, Maybe<&2, MemCell>, cm, nbStr, Some{MemCell{nb, nbStr, Hex.TerrainRock{}, 0, turn, True{}, True{}}}),
        cm)
      markOffMapDirs(rest, c, hexMap, turn, cm2)

def markOffMapCells(
  cells: List<&2, Hex.HexCell>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +myBees: List<&2, Hex.BeeInfo>,
  +myHives: List<&2, Hex.HiveInfo>,
  +turn: U32,
  +cm: Map<&2, Maybe<&2, MemCell>>
) -> Map<&2, Maybe<&2, MemCell>>:
  match cells:
    case Nil{}:
      cm
    case Con{Hex.HexCell{+c, cs, t, fl, ek, ep, hf}, rest}:
      near : Bool = Bool.or(isNearOwnBees(myBees, c), isNearOwnHives(myHives, c))
      cm2 : Map<&2, Maybe<&2, MemCell>> = Bool.pick(
        Map<&2, Maybe<&2, MemCell>>,
        near,
        markOffMapDirs(allDirs(), c, hexMap, turn, cm),
        cm)
      markOffMapCells(rest, hexMap, myBees, myHives, turn, cm2)

def markOffMapFieldMem(
  mem1: FieldMem,
  cells: List<&2, Hex.HexCell>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  myBees: List<&2, Hex.BeeInfo>,
  myHives: List<&2, Hex.HiveInfo>,
  turn: U32
) -> FieldMem:
  match mem1:
    case FieldMem{cm, kf, kw}:
      cm2 : Map<&2, Maybe<&2, MemCell>> = markOffMapCells(cells, hexMap, myBees, myHives, turn, cm)
      FieldMem{cm2, kf, kw}

def updateFieldMem(mem: FieldMem, state: Hex.FullGameState) -> FieldMem:
  match state:
    case Hex.FullGameState{+turn, maxTurns, beeCost, hiveCost, wallCost, numPlayers, myPlayer, myResources, hexMap, +cells, myBees, myHives}:
      markOffMapFieldMem(updateMemCellsGo(cells, mem, turn), cells, hexMap, myBees, myHives, turn)

# ============================================================================
# Per-Turn Entity Scan, Field Regrowth, Frontier & Hive Sites
# ============================================================================

def markEnemyAdjDirs(
  dirs: List<&2, Hex.Direction>,
  +c: Hex.Coords,
  m: Map<&2, Bool>
) -> Map<&2, Bool>:
  match dirs:
    case Nil{}:
      m
    case Con{d, rest}:
      nbStr : String = Hex.coordsShow(Hex.step(c, d))
      markEnemyAdjDirs(rest, c, Map.set(&2, Bool, m, nbStr, True{}))

def scanBeeEntity(
  mine: Bool,
  +c: Hex.Coords,
  +cs: String,
  hasFlower: Bool,
  oh: Map<&2, Bool>,
  ob: Map<&2, Bool>,
  eb: Map<&2, Bool>,
  ea: Map<&2, Bool>,
  eList: List<&2, EnemyBeeInfo>
) -> EntityScan:
  match mine:
    case True{}:
      EntityScan{oh, Map.set(&2, Bool, ob, cs, True{}), eb, ea, eList}
    case False{}:
      eb2 : Map<&2, Bool> = Map.set(&2, Bool, eb, cs, True{})
      ea2 : Map<&2, Bool> = markEnemyAdjDirs(allDirs(), c, ea)
      eList2 : List<&2, EnemyBeeInfo> = Con{EnemyBeeInfo{c, cs, hasFlower}, eList}
      EntityScan{oh, ob, eb2, ea2, eList2}

def scanOneCellKind(
  entKind: Hex.EntityKind,
  mine: Bool,
  c: Hex.Coords,
  cs: String,
  hasFlower: Bool,
  +oh: Map<&2, Bool>,
  ob: Map<&2, Bool>,
  eb: Map<&2, Bool>,
  ea: Map<&2, Bool>,
  eList: List<&2, EnemyBeeInfo>
) -> EntityScan:
  match entKind:
    case Hex.EntHive{}:
      oh2 : Map<&2, Bool> = Bool.pick(Map<&2, Bool>, mine, Map.set(&2, Bool, oh, cs, True{}), oh)
      EntityScan{oh2, ob, eb, ea, eList}
    case Hex.EntBee{}:
      scanBeeEntity(mine, c, cs, hasFlower, oh, ob, eb, ea, eList)
    case _:
      EntityScan{oh, ob, eb, ea, eList}

def scanOneCell(cell: Hex.HexCell, myPlayer: U32, acc: EntityScan) -> EntityScan:
  match cell acc:
    case Hex.HexCell{c, cs, t, fl, entKind, entPlayer, hasFlower} EntityScan{oh, ob, eb, ea, eList}:
      scanOneCellKind(entKind, U32.is_eq(entPlayer, myPlayer), c, cs, hasFlower, oh, ob, eb, ea, eList)

def scanEntitiesGo(cells: List<&2, Hex.HexCell>, +myPlayer: U32, acc: EntityScan) -> EntityScan:
  match cells:
    case Nil{}:
      acc
    case Con{cell, rest}:
      scanEntitiesGo(rest, myPlayer, scanOneCell(cell, myPlayer, acc))

def regrowEst(+lastFlowers: U32, lastSeenTurn: U32, curTurn: U32) -> U32:
  +t0 : U32 = U32.div(lastSeenTurn, 40)
  +t1 : U32 = U32.div(curTurn, 40)
  ticks : U32 = Bool.pick(U32, U32.is_ge(t1, t0), U32.sub(t1, t0), 0)
  Bool.pick(U32, U32.is_zero(lastFlowers), 0, U32.min(8, U32.add(lastFlowers, ticks)))

def estFlowersFor(
  mvis: Maybe<&2, Hex.HexCell>,
  mmem: Maybe<&2, MemCell>,
  curTurn: U32
) -> U32:
  match mvis:
    case Some{Hex.HexCell{c, cs, t, flowers, ek, ep, hf}}:
      Bool.pick(U32, isFieldTerrain(t), flowers, 0)
    case None{}:
      match mmem:
        case None{}:
          0
        case Some{MemCell{c, cs, t, lf, lst, sb, om}}:
          Bool.pick(U32, isFieldTerrain(t), regrowEst(lf, lst, curTurn), 0)

def incAdjLivDirs(
  dirs: List<&2, Hex.Direction>,
  +c: Hex.Coords,
  +m: Map<&2, U32>
) -> Map<&2, U32>:
  match dirs:
    case Nil{}:
      m
    case Con{d, rest}:
      +nbStr : String = Hex.coordsShow(Hex.step(c, d))
      prev : U32 = lookupU32(m, nbStr, 0)
      incAdjLivDirs(rest, c, Map.set(&2, U32, m, nbStr, U32.add(prev, 1)))

def scanFieldsGo(
  knownFields: List<&2, Hex.Coords>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  +turn: U32,
  acc: FieldScan
) -> FieldScan:
  match knownFields acc:
    case Nil{} a:
      a
    case Con{+c, rest} FieldScan{efMap, +alMap, +liv, +numLiv}:
      +cs : String = Hex.coordsShow(c)
      +fl : U32 = estFlowersFor(Hex.lookupCell(hexMap, cs), lookupMem(memCells, cs), turn)
      efMap2 : Map<&2, U32> = Map.set(&2, U32, efMap, cs, fl)
      +isLiv : Bool = U32.is_gt(fl, 0)
      alMap2 : Map<&2, U32> = Bool.pick(Map<&2, U32>, isLiv, incAdjLivDirs(allDirs(), c, alMap), alMap)
      liv2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, isLiv, Con{c, liv}, liv)
      numLiv2 : U32 = Bool.pick(U32, isLiv, U32.add(numLiv, 1), numLiv)
      scanFieldsGo(rest, hexMap, memCells, turn, FieldScan{efMap2, alMap2, liv2, numLiv2})

def hasUnknownNeighbor(
  dirs: List<&2, Hex.Direction>,
  +c: Hex.Coords,
  +memCells: Map<&2, Maybe<&2, MemCell>>
) -> Bool:
  match dirs:
    case Nil{}:
      False{}
    case Con{d, rest}:
      nbStr : String = Hex.coordsShow(Hex.step(c, d))
      Bool.or(isMemNone(lookupMem(memCells, nbStr)), hasUnknownNeighbor(rest, c, memCells))

def isMemWalkableNotBlocked(m: Maybe<&2, MemCell>) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{mc}:
      Bool.not(isMemCellBlocked(mc))

def collectFrontiersGo(
  knownWalkable: List<&2, Hex.Coords>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  +acc: List<&2, Hex.Coords>
) -> List<&2, Hex.Coords>:
  match knownWalkable:
    case Nil{}:
      acc
    case Con{+c, rest}:
      +cs : String = Hex.coordsShow(c)
      ok : Bool = Bool.and(
        isMemWalkableNotBlocked(lookupMem(memCells, cs)),
        hasUnknownNeighbor(allDirs(), c, memCells))
      acc2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, ok, Con{c, acc}, acc)
      collectFrontiersGo(rest, memCells, acc2)

# ============================================================================
# BFS Engine (never blocks bees; records dist to blocked cells like own hives)
# ============================================================================

def bfsExpandNeighbor(
  already: Bool,
  mmem: Maybe<&2, MemCell>,
  dists: Map<&2, U32>,
  key: String,
  nxt: Hex.Coords,
  nextDepth: U32,
  +nextQ: List<&2, Hex.Coords>
) -> BfsState:
  match already:
    case True{}:
      BfsState{dists, nextQ}
    case False{}:
      match mmem:
        case None{}:
          BfsState{dists, nextQ}
        case Some{mc}:
          dists2 : Map<&2, U32> = Map.set(&2, U32, dists, key, nextDepth)
          nextQ2 : List<&2, Hex.Coords> = Bool.pick(
            List<&2, Hex.Coords>,
            isMemCellBlocked(mc),
            nextQ,
            Con{nxt, nextQ})
          BfsState{dists2, nextQ2}

def bfsExpandGet(
  pair: Map<&2, U32> & U32,
  +key: String,
  nxt: Hex.Coords,
  nextDepth: U32,
  memCells: Map<&2, Maybe<&2, MemCell>>,
  nextQ: List<&2, Hex.Coords>
) -> BfsState:
  (dists2, prev) = pair
  bfsExpandNeighbor(U32.is_lt(prev, 999), lookupMem(memCells, key), dists2, key, nxt, nextDepth, nextQ)

def bfsStepDirs(
  dirs: List<&2, Hex.Direction>,
  +cur: Hex.Coords,
  +nextDepth: U32,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  st: BfsState
) -> BfsState:
  match dirs st:
    case Nil{} s:
      s
    case Con{d, rest} BfsState{dists, nq}:
      +nxt : Hex.Coords = Hex.step(cur, d)
      +key : String = Hex.coordsShow(nxt)
      st2 : BfsState = bfsExpandGet(Map.get(U32, 999, dists, key), key, nxt, nextDepth, memCells, nq)
      bfsStepDirs(rest, cur, nextDepth, memCells, st2)

def bfsLayer(
  q: List<&2, Hex.Coords>,
  +nextDepth: U32,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  st: BfsState
) -> BfsState:
  match q:
    case Nil{}:
      st
    case Con{cur, rest}:
      bfsLayer(rest, nextDepth, memCells, bfsStepDirs(allDirs(), cur, nextDepth, memCells, st))

def bfsLoop(
  fuel: Nat,
  st: BfsState,
  +depth: U32,
  +memCells: Map<&2, Maybe<&2, MemCell>>
) -> Map<&2, U32>:
  match fuel st:
    case 0n BfsState{dists, q}:
      dists
    case 1n+p BfsState{dists, Nil{}}:
      dists
    case 1n+p BfsState{dists, Con{h, t}}:
      +nd : U32 = U32.add(depth, 1)
      bfsLoop(p, bfsLayer(Con{h, t}, nd, memCells, BfsState{dists, Nil{}}), nd, memCells)

def seedHiveBfs(
  hives: List<&2, Hex.HiveInfo>,
  dists: Map<&2, U32>,
  q: List<&2, Hex.Coords>
) -> BfsState:
  match hives:
    case Nil{}:
      BfsState{dists, q}
    case Con{Hex.HiveInfo{c, cs}, rest}:
      seedHiveBfs(rest, Map.set(&2, U32, dists, cs, 0), Con{c, q})

def computeDHive(hives: List<&2, Hex.HiveInfo>, memCells: Map<&2, Maybe<&2, MemCell>>) -> Map<&2, U32>:
  bfsLoop(20n, seedHiveBfs(hives, emptyU32Map(), Nil{}), 0, memCells)

def bfsFrom(memCells: Map<&2, Maybe<&2, MemCell>>, +start: Hex.Coords, maxDepth: Nat) -> Map<&2, U32>:
  startStr : String = Hex.coordsShow(start)
  dists0 : Map<&2, U32> = Map.set(&2, U32, emptyU32Map(), startStr, 0)
  bfsLoop(maxDepth, BfsState{dists0, Con{start, Nil{}}}, 0, memCells)

# ============================================================================
# Hive Site Discovery & Sorting
# ============================================================================

def isEligibleHiveSiteMem(m: Maybe<&2, MemCell>, estFl: U32) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{MemCell{c, cs, +terrain, lf, lst, staticBlock, offMap}}:
      validTerr : Bool = Bool.or(
        isEmptyTerrain(terrain),
        Bool.and(isFieldTerrain(terrain), U32.is_zero(estFl)))
      Bool.and(validTerr, Bool.and(Bool.not(staticBlock), Bool.not(offMap)))

def hiveSiteBetter(a: HiveSiteInfo, b: HiveSiteInfo) -> Bool:
  match a b:
    case HiveSiteInfo{c1, s1, +a1, d1} HiveSiteInfo{c2, s2, +a2, d2}:
      Bool.or(
        U32.is_gt(a1, a2),
        Bool.and(U32.is_eq(a1, a2), U32.is_lt(d1, d2)))

def insertHiveSite(item: HiveSiteInfo, xs: List<&2, HiveSiteInfo>) -> List<&2, HiveSiteInfo>:
  match xs:
    case Nil{}:
      Con{item, Nil{}}
    case Con{+h, +t}:
      +it : HiveSiteInfo = item
      Bool.pick(
        List<&2, HiveSiteInfo>,
        hiveSiteBetter(it, h),
        Con{it, Con{h, t}},
        Con{h, insertHiveSite(it, t)})

def takeHiveSites(n: Nat, xs: List<&2, HiveSiteInfo>) -> List<&2, HiveSiteInfo>:
  match n xs:
    case 0n _:
      Nil{}
    case 1n+p Nil{}:
      Nil{}
    case 1n+p Con{h, t}:
      Con{h, takeHiveSites(p, t)}

def countDist2Liv(+c: Hex.Coords, liv: List<&2, Hex.Coords>) -> U32:
  match liv:
    case Nil{}:
      0
    case Con{fc, rest}:
      add : U32 = Bool.pick(U32, Nat.is_eq(Hex.hexDistance(c, fc), 2n), 1, 0)
      U32.add(add, countDist2Liv(c, rest))

def collectHiveSiteStep(
  ok: Bool,
  +c: Hex.Coords,
  cs: String,
  al: U32,
  dh: U32,
  liv: List<&2, Hex.Coords>,
  acc: List<&2, HiveSiteInfo>,
  cnt: U32
) -> List<&2, HiveSiteInfo> & U32:
  match ok:
    case False{}:
      (acc, cnt)
    case True{}:
      cluster : U32 = U32.add(U32.mul(al, 2), countDist2Liv(c, liv))
      (insertHiveSite(HiveSiteInfo{c, cs, cluster, dh}, acc), U32.add(cnt, 1))

def collectHiveSitesNext(
  step: List<&2, HiveSiteInfo> & U32,
  k: List<&2, HiveSiteInfo> -> U32 -> List<&2, HiveSiteInfo> & U32
) -> List<&2, HiveSiteInfo> & U32:
  (acc2, cnt2) = step
  k(acc2, cnt2)

def collectHiveSitesGo(
  knownWalkable: List<&2, Hex.Coords>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  +adjLivMap: Map<&2, U32>,
  +estFlowersMap: Map<&2, U32>,
  +dHive: Map<&2, U32>,
  +enemyAdjMap: Map<&2, Bool>,
  +liv: List<&2, Hex.Coords>,
  acc: List<&2, HiveSiteInfo>,
  cnt: U32
) -> List<&2, HiveSiteInfo> & U32:
  match knownWalkable:
    case Nil{}:
      (takeHiveSites(24n, acc), cnt)
    case Con{+c, rest}:
      +cs : String = Hex.coordsShow(c)
      +al : U32 = lookupU32(adjLivMap, cs, 0)
      +dh : U32 = lookupU32(dHive, cs, 999)
      +ef : U32 = lookupU32(estFlowersMap, cs, 0)
      ok : Bool = Bool.and(
        U32.is_gt(al, 0),
        Bool.and(
          U32.is_ge(dh, 3),
          Bool.and(
            Bool.not(lookupBool(enemyAdjMap, cs)),
            isEligibleHiveSiteMem(lookupMem(memCells, cs), ef))))
      collectHiveSitesNext(
        collectHiveSiteStep(ok, c, cs, al, dh, liv, acc, cnt),
        a2 => c2 => collectHiveSitesGo(rest, memCells, adjLivMap, estFlowersMap, dHive, enemyAdjMap, liv, a2, c2))

def finishTurnData(
  fmem2: FieldMem,
  dHive: Map<&2, U32>,
  frontierHexes: List<&2, Hex.Coords>,
  es: EntityScan,
  fs: FieldScan,
  hsPair: List<&2, HiveSiteInfo> & U32
) -> TurnData:
  match es fs:
    case EntityScan{oh, ob, eb, ea, eBees} FieldScan{efMap, alMap, liv, numLiv}:
      (hiveSites, numHiveSites) = hsPair
      TurnData{fmem2, dHive, liv, frontierHexes, hiveSites, eBees, oh, ob, eb, ea, efMap, alMap, numLiv, numHiveSites}

def buildTurnDataWithFields(
  fmem2: FieldMem,
  kw: List<&2, Hex.Coords>,
  cm: Map<&2, Maybe<&2, MemCell>>,
  +dHive: Map<&2, U32>,
  frontierHexes: List<&2, Hex.Coords>,
  es: EntityScan,
  fs: FieldScan
) -> TurnData:
  match es fs:
    case EntityScan{oh, ob, eb, +ea, eBees} FieldScan{+efMap, +alMap, +liv, numLiv}:
      hsPair : List<&2, HiveSiteInfo> & U32 = collectHiveSitesGo(kw, cm, alMap, efMap, dHive, ea, liv, Nil{}, 0)
      finishTurnData(fmem2, dHive, frontierHexes, EntityScan{oh, ob, eb, ea, eBees}, FieldScan{efMap, alMap, liv, numLiv}, hsPair)

def buildTurnDataWithMem(state: Hex.FullGameState, +fmem2: FieldMem) -> TurnData:
  match state fmem2:
    case Hex.FullGameState{+turn, maxTurns, beeCost, hiveCost, wallCost, numPlayers, +myPlayer, myResources, +hexMap, +cells, myBees, +myHives} FieldMem{+cm, +kf, +kw}:
      es : EntityScan = scanEntitiesGo(cells, myPlayer, EntityScan{emptyBoolMap(), emptyBoolMap(), emptyBoolMap(), emptyBoolMap(), Nil{}})
      fs : FieldScan = scanFieldsGo(kf, hexMap, cm, turn, FieldScan{emptyU32Map(), emptyU32Map(), Nil{}, 0})
      frontierHexes : List<&2, Hex.Coords> = collectFrontiersGo(kw, cm, Nil{})
      dHive : Map<&2, U32> = computeDHive(myHives, cm)
      buildTurnDataWithFields(fmem2, kw, cm, dHive, frontierHexes, es, fs)

def buildTurnData(mem: FieldMem, +state: Hex.FullGameState) -> TurnData:
  buildTurnDataWithMem(state, updateFieldMem(mem, state))

# ============================================================================
# 24-Dim Q10 Pair Feature Vector (matches train-go/pairwise/features.go)
# ============================================================================

def adjFriendlyBeesCount(
  dirs: List<&2, Hex.Direction>,
  +c: Hex.Coords,
  +ownBeeMap: Map<&2, Bool>
) -> U32:
  match dirs:
    case Nil{}:
      0
    case Con{d, rest}:
      nbStr : String = Hex.coordsShow(Hex.step(c, d))
      inc : U32 = Bool.pick(U32, lookupBool(ownBeeMap, nbStr), 1, 0)
      U32.add(inc, adjFriendlyBeesCount(rest, c, ownBeeMap))

def isCashoutTurn(+turn: U32, +maxTurns: U32) -> Bool:
  +mt : U32 = Bool.pick(U32, U32.is_zero(maxTurns), 1000, maxTurns)
  Bool.or(
    U32.is_ge(U32.add(turn, 40), mt),
    U32.is_gt(U32.mul(turn, 100), U32.mul(mt, 88)))

def q10Div(+num: U32, +den: U32) -> Policy.I32:
  Policy.i32Pos(Bool.pick(U32, U32.is_zero(den), 0, U32.div(U32.mul(num, 1024), den)))

def decIfPos(+x: U32) -> U32:
  Bool.pick(U32, U32.is_gt(x, 0), U32.sub(x, 1), 0)

def kindFlag(k: TargetKind, want: Nat) -> Policy.I32:
  match k want:
    case TargetField{} 0n:
      Policy.i32One()
    case TargetHiveSite{} 1n:
      Policy.i32One()
    case TargetEnemyCarry{} 2n:
      Policy.i32One()
    case TargetEnemyEmpty{} 3n:
      Policy.i32One()
    case TargetFrontier{} 4n:
      Policy.i32One()
    case _ _:
      Policy.i32Zero()

def deliverStayFlag(k: TargetKind, hasFlower: Bool) -> Policy.I32:
  match k:
    case TargetDeliverOrStay{}:
      Bool.pick(Policy.I32, hasFlower, Policy.i32One(), Policy.i32Neg(1024))
    case _:
      Policy.i32Zero()

def isEnemyTargetKind(k: TargetKind) -> Bool:
  match k:
    case TargetEnemyCarry{}:
      True{}
    case TargetEnemyEmpty{}:
      True{}
    case _:
      False{}

def isDeliverTargetKind(k: TargetKind) -> Bool:
  match k:
    case TargetDeliverOrStay{}:
      True{}
    case _:
      False{}

def computeIsOnTarget(
  kind: TargetKind,
  hasFlower: Bool,
  targetIsOwnHive: Bool,
  hexD: U32,
  sameCell: Bool
) -> Bool:
  match kind:
    case TargetDeliverOrStay{}:
      Bool.pick(Bool, Bool.and(hasFlower, targetIsOwnHive), U32.is_eq(hexD, 1), sameCell)
    case TargetEnemyCarry{}:
      U32.is_eq(hexD, 1)
    case TargetEnemyEmpty{}:
      U32.is_eq(hexD, 1)
    case _:
      sameCell

def buildPairFeatures(
  state: Hex.FullGameState,
  td: TurnData,
  bee: Hex.BeeInfo,
  +kind: TargetKind,
  target: Hex.Coords,
  +targetStr: String,
  beeBFS: Map<&2, U32>
) -> List<&2, Policy.I32>:
  match state td bee:
    case Hex.FullGameState{+turn, +maxTurns, beeCost, +hiveCost, wallCost, +numPlayers, myPlayer, +myResources, hexMap, cells, myBees, myHives} TurnData{fmem, +dHive, liv, front, hs, eb, +ownHiveMap, +ownBeeMap, ebm, +enemyAdjMap, +estFlowersMap, +adjLivMap, numLiv, numHs} Hex.BeeInfo{+bc, +bcs, +hasFlower}:
      +rawHexD : U32 = U32.from_nat(Hex.hexDistance(bc, target))
      +isOwnHive : Bool = lookupBool(ownHiveMap, targetStr)
      +isDelivHive : Bool = Bool.and(isDeliverTargetKind(kind), Bool.and(hasFlower, isOwnHive))
      +rawBfsD0 : U32 = lookupU32(beeBFS, targetStr, 999)
      +rawBfsD : U32 = Bool.pick(
        U32,
        Bool.and(hasFlower, U32.is_ge(rawBfsD0, 999)),
        Bool.pick(
          U32,
          isDelivHive,
          U32.max(lookupU32(dHive, bcs, 999), rawHexD),
          rawHexD),
        rawBfsD0)
      +isEnAdj : Bool = Bool.and(isEnemyTargetKind(kind), Bool.and(U32.is_gt(rawBfsD, 0), U32.is_lt(rawBfsD, 999)))
      +adjStepBfs : Bool = Bool.or(Bool.and(isDelivHive, Bool.and(U32.is_gt(rawBfsD, 0), U32.is_lt(rawBfsD, 999))), isEnAdj)
      +adjStepHex : Bool = Bool.or(isDelivHive, isEnAdj)
      +bfsD1 : U32 = Bool.pick(U32, adjStepBfs, decIfPos(rawBfsD), rawBfsD)
      +bfsD : U32 = Bool.pick(U32, U32.is_ge(bfsD1, 999), 32, U32.min(bfsD1, 32))
      +hexD : U32 = U32.min(Bool.pick(U32, adjStepHex, decIfPos(rawHexD), rawHexD), 32)
      +rawTHive : U32 = lookupU32(dHive, targetStr, 999)
      +tHiveD : U32 = Bool.pick(U32, U32.is_ge(rawTHive, 999), 32, U32.min(rawTHive, 32))
      +rawBHive : U32 = lookupU32(dHive, bcs, 999)
      +bHiveD : U32 = Bool.pick(U32, U32.is_ge(rawBHive, 999), 32, U32.min(rawBHive, 32))
      +estFl : U32 = lookupU32(estFlowersMap, targetStr, 0)
      +remRegrow : U32 = U32.mod(turn, 40)
      +turnsToRegrow : U32 = Bool.pick(U32, U32.is_zero(remRegrow), 0, U32.sub(40, remRegrow))
      +mt : U32 = Bool.pick(U32, U32.is_zero(maxTurns), 1000, maxTurns)
      +hc : U32 = Bool.pick(U32, U32.is_zero(hiveCost), 16, hiveCost)
      +numHives : U32 = U32.from_nat(List.length(&2, Hex.HiveInfo, myHives))
      +numBees : U32 = U32.from_nat(List.length(&2, Hex.BeeInfo, myBees))
      +isOn : Bool = computeIsOnTarget(kind, hasFlower, isOwnHive, rawHexD, String.eq(bcs, targetStr))
      f0 : Policy.I32 = kindFlag(kind, 0n)
      f1 : Policy.I32 = kindFlag(kind, 1n)
      f2 : Policy.I32 = kindFlag(kind, 2n)
      f3 : Policy.I32 = kindFlag(kind, 3n)
      f4 : Policy.I32 = kindFlag(kind, 4n)
      f5 : Policy.I32 = deliverStayFlag(kind, hasFlower)
      f6 : Policy.I32 = Policy.i32Pos(U32.mul(bfsD, 64))
      f7 : Policy.I32 = Policy.i32Pos(U32.mul(hexD, 64))
      f8 : Policy.I32 = Policy.i32Pos(U32.mul(tHiveD, 64))
      f9 : Policy.I32 = Policy.i32Pos(U32.mul(bHiveD, 64))
      f10 : Policy.I32 = Policy.i32Pos(U32.mul(estFl, 128))
      f11 : Policy.I32 = boolToQ10(U32.is_eq(estFl, 1))
      f12 : Policy.I32 = q10Div(turnsToRegrow, 40)
      f13 : Policy.I32 = boolToQ10(isCashoutTurn(turn, mt))
      f14 : Policy.I32 = q10Div(lookupU32(adjLivMap, targetStr, 0), 6)
      f15 : Policy.I32 = boolToQ10(U32.is_ge(myResources, hc))
      f16 : Policy.I32 = Policy.i32Pos(U32.mul(numHives, 128))
      f17 : Policy.I32 = q10Div(turn, mt)
      f18 : Policy.I32 = q10Div(numPlayers, 6)
      f19 : Policy.I32 = Policy.i32Pos(U32.mul(numBees, 32))
      f20 : Policy.I32 = Policy.i32Pos(U32.mul(U32.min(myResources, 64), 32))
      f21 : Policy.I32 = boolToQ10(isOn)
      f22 : Policy.I32 = q10Div(adjFriendlyBeesCount(allDirs(), bc, ownBeeMap), 6)
      f23 : Policy.I32 = boolToQ10(lookupBool(enemyAdjMap, targetStr))
      [f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23]

# ============================================================================
# 10-Dim Q10 Macro Feature Vector (matches train-go/pairwise/features.go)
# ============================================================================

def buildMacroFeatures(
  state: Hex.FullGameState,
  td: TurnData,
  +remRes: U32,
  +curBees: U32
) -> List<&2, Policy.I32>:
  match state td:
    case Hex.FullGameState{+turn, +maxTurns, +beeCost, +hiveCost, wallCost, +numPlayers, myPlayer, myResources, hexMap, cells, myBees, myHives} TurnData{fmem, dHive, liv, front, hs, eb, oh, ob, ebm, ea, ef, al, +numLiv, +numHs}:
      +mt : U32 = Bool.pick(U32, U32.is_zero(maxTurns), 1000, maxTurns)
      +bc : U32 = Bool.pick(U32, U32.is_zero(beeCost), 6, beeCost)
      +hc : U32 = Bool.pick(U32, U32.is_zero(hiveCost), 16, hiveCost)
      +nHives : U32 = U32.from_nat(List.length(&2, Hex.HiveInfo, myHives))
      +hDenom : U32 = Bool.pick(U32, U32.is_zero(nHives), 1, nHives)
      m0 : Policy.I32 = q10Div(turn, mt)
      m1 : Policy.I32 = q10Div(numPlayers, 6)
      m2 : Policy.I32 = Policy.i32Pos(U32.mul(curBees, 32))
      m3 : Policy.I32 = Policy.i32Pos(U32.mul(nHives, 128))
      m4 : Policy.I32 = Policy.i32Pos(U32.mul(U32.min(remRes, 64), 32))
      m5 : Policy.I32 = boolToQ10(U32.is_ge(remRes, bc))
      m6 : Policy.I32 = boolToQ10(U32.is_ge(remRes, hc))
      m7 : Policy.I32 = Policy.i32Pos(U32.div(U32.mul(curBees, 128), hDenom))
      m8 : Policy.I32 = q10Div(U32.min(numLiv, 60), 40)
      m9 : Policy.I32 = q10Div(U32.min(numHs, 6), 6)
      [m0, m1, m2, m3, m4, m5, m6, m7, m8, m9]

# ============================================================================
# Candidate Generation (with Provable Gating for HiveSite and STAY)
# ============================================================================

def scoredCoordBetterDist(a: ScoredCoord, b: ScoredCoord) -> Bool:
  match a b:
    case ScoredCoord{c1, s1, d1, p1} ScoredCoord{c2, s2, d2, p2}:
      U32.is_lt(d1, d2)

def insertByDist(item: ScoredCoord, xs: List<&2, ScoredCoord>) -> List<&2, ScoredCoord>:
  match xs:
    case Nil{}:
      Con{item, Nil{}}
    case Con{+h, +t}:
      +it : ScoredCoord = item
      Bool.pick(
        List<&2, ScoredCoord>,
        scoredCoordBetterDist(it, h),
        Con{it, Con{h, t}},
        Con{h, insertByDist(it, t)})

def scoredCoordBetterEnemy(a: ScoredCoord, b: ScoredCoord) -> Bool:
  match a b:
    case ScoredCoord{c1, s1, d1, +p1} ScoredCoord{c2, s2, d2, +p2}:
      Bool.or(
        U32.is_gt(p1, p2),
        Bool.and(U32.is_eq(p1, p2), U32.is_lt(d1, d2)))

def insertByEnemy(item: ScoredCoord, xs: List<&2, ScoredCoord>) -> List<&2, ScoredCoord>:
  match xs:
    case Nil{}:
      Con{item, Nil{}}
    case Con{+h, +t}:
      +it : ScoredCoord = item
      Bool.pick(
        List<&2, ScoredCoord>,
        scoredCoordBetterEnemy(it, h),
        Con{it, Con{h, t}},
        Con{h, insertByEnemy(it, t)})

def hiveSiteScoreHigher(a: ScoredCoord, b: ScoredCoord) -> Bool:
  match a b:
    case ScoredCoord{c1, s1, d1, p1} ScoredCoord{c2, s2, d2, p2}:
      # Compare p1*4 - d1 > p2*4 - d2 <=> p1*4 + d2 > p2*4 + d1 (overflow-free U32)
      U32.is_gt(U32.add(U32.mul(p1, 4), d2), U32.add(U32.mul(p2, 4), d1))

def insertByHiveSite(item: ScoredCoord, xs: List<&2, ScoredCoord>) -> List<&2, ScoredCoord>:
  match xs:
    case Nil{}:
      Con{item, Nil{}}
    case Con{+h, +t}:
      +it : ScoredCoord = item
      Bool.pick(
        List<&2, ScoredCoord>,
        hiveSiteScoreHigher(it, h),
        Con{it, Con{h, t}},
        Con{h, insertByHiveSite(it, t)})

def takeScored(n: Nat, xs: List<&2, ScoredCoord>) -> List<&2, ScoredCoord>:
  match n xs:
    case 0n _:
      Nil{}
    case 1n+p Nil{}:
      Nil{}
    case 1n+p Con{h, t}:
      Con{h, takeScored(p, t)}

def appendCands(xs: List<&2, Candidate>, ys: List<&2, Candidate>) -> List<&2, Candidate>:
  match xs:
    case Nil{}:
      ys
    case Con{h, t}:
      Con{h, appendCands(t, ys)}

def countHarvestableFields(
  fields: List<&2, Hex.Coords>,
  +estFlowersMap: Map<&2, U32>,
  +drainMode: Bool
) -> U32:
  match fields:
    case Nil{}:
      0
    case Con{fc, rest}:
      est : U32 = lookupU32(estFlowersMap, Hex.coordsShow(fc), 0)
      add : U32 = Bool.pick(U32, Bool.or(drainMode, U32.is_ge(est, 2)), 1, 0)
      U32.add(add, countHarvestableFields(rest, estFlowersMap, drainMode))

def scoredFieldStep(
  skip: Bool,
  +fc: Hex.Coords,
  +fstr: String,
  est: U32,
  beeCoords: Hex.Coords,
  beeBFS: Map<&2, U32>,
  acc: List<&2, ScoredCoord>
) -> List<&2, ScoredCoord>:
  match skip:
    case True{}:
      acc
    case False{}:
      +rawD : U32 = lookupU32(beeBFS, fstr, 999)
      d : U32 = Bool.pick(U32, U32.is_ge(rawD, 999), U32.add(64, U32.from_nat(Hex.hexDistance(beeCoords, fc))), rawD)
      insertByDist(ScoredCoord{fc, fstr, d, est}, acc)

def scoredFieldsGo(
  fields: List<&2, Hex.Coords>,
  +beeCoords: Hex.Coords,
  +beeBFS: Map<&2, U32>,
  +estFlowersMap: Map<&2, U32>,
  +skipOneFlower: Bool,
  acc: List<&2, ScoredCoord>
) -> List<&2, ScoredCoord>:
  match fields:
    case Nil{}:
      takeScored(10n, acc)
    case Con{+fc, rest}:
      +fstr : String = Hex.coordsShow(fc)
      +est : U32 = lookupU32(estFlowersMap, fstr, 0)
      skip : Bool = Bool.and(skipOneFlower, U32.is_le(est, 1))
      acc2 : List<&2, ScoredCoord> = scoredFieldStep(skip, fc, fstr, est, beeCoords, beeBFS, acc)
      scoredFieldsGo(rest, beeCoords, beeBFS, estFlowersMap, skipOneFlower, acc2)

def candsFromFields(
  xs: List<&2, ScoredCoord>,
  +allowCap2: Bool,
  +state: Hex.FullGameState,
  +td: TurnData,
  +bee: Hex.BeeInfo,
  +beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{ScoredCoord{+c, +cs, d, p}, rest}:
      cap : Nat = Bool.pick(Nat, Bool.and(allowCap2, U32.is_ge(p, 4)), 2n, 1n)
      feats : List<&2, Policy.I32> = buildPairFeatures(state, td, bee, TargetField{}, c, cs, beeBFS)
      Con{Candidate{TargetField{}, c, cs, feats, cap}, candsFromFields(rest, allowCap2, state, td, bee, beeBFS)}

def candsFromScored(
  xs: List<&2, ScoredCoord>,
  +kind: TargetKind,
  +cap: Nat,
  +state: Hex.FullGameState,
  +td: TurnData,
  +bee: Hex.BeeInfo,
  +beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{ScoredCoord{+c, +cs, d, p}, rest}:
      feats : List<&2, Policy.I32> = buildPairFeatures(state, td, bee, kind, c, cs, beeBFS)
      Con{Candidate{kind, c, cs, feats, cap}, candsFromScored(rest, kind, cap, state, td, bee, beeBFS)}

# Provable HiveSite Gating: ONLY offered when myResources >= hiveCost && numHives < 8
def canOfferHiveSites(myRes: U32, hiveCost: U32, numHives: Nat) -> Bool:
  Bool.and(U32.is_ge(myRes, hiveCost), Nat.is_lt(numHives, 8n))

def scoredHiveSitesGo(
  sites: List<&2, HiveSiteInfo>,
  +beeBFS: Map<&2, U32>,
  +acc: List<&2, ScoredCoord>
) -> List<&2, ScoredCoord>:
  match sites:
    case Nil{}:
      takeScored(4n, acc)
    case Con{HiveSiteInfo{c, +cs, al, dh}, rest}:
      +d : U32 = lookupU32(beeBFS, cs, 999)
      acc2 : List<&2, ScoredCoord> = Bool.pick(
        List<&2, ScoredCoord>,
        U32.is_lt(d, 999),
        insertByHiveSite(ScoredCoord{c, cs, d, al}, acc),
        acc)
      scoredHiveSitesGo(rest, beeBFS, acc2)

def hiveSiteCandidatesWhen(
  allow: Bool,
  sites: List<&2, HiveSiteInfo>,
  state: Hex.FullGameState,
  td: TurnData,
  bee: Hex.BeeInfo,
  +beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  match allow:
    case False{}:
      Nil{}
    case True{}:
      candsFromScored(scoredHiveSitesGo(sites, beeBFS, Nil{}), TargetHiveSite{}, 1n, state, td, bee, beeBFS)

def hiveSiteCandidates(
  myRes: U32,
  hiveCost: U32,
  numHives: Nat,
  sites: List<&2, HiveSiteInfo>,
  state: Hex.FullGameState,
  td: TurnData,
  bee: Hex.BeeInfo,
  beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  hiveSiteCandidatesWhen(canOfferHiveSites(myRes, hiveCost, numHives), sites, state, td, bee, beeBFS)

def scoredEnemiesGo(
  enemies: List<&2, EnemyBeeInfo>,
  +beeCoords: Hex.Coords,
  +beeBFS: Map<&2, U32>,
  +estFlowersMap: Map<&2, U32>,
  +dHive: Map<&2, U32>,
  +acc: List<&2, ScoredCoord>
) -> List<&2, ScoredCoord>:
  match enemies:
    case Nil{}:
      takeScored(4n, acc)
    case Con{EnemyBeeInfo{+ec, +ecs, +hf}, rest}:
      keep : Bool = Bool.or(
        hf,
        Bool.or(
          U32.is_gt(lookupU32(estFlowersMap, ecs, 0), 0),
          U32.is_le(lookupU32(dHive, ecs, 999), 1)))
      +rawD : U32 = lookupU32(beeBFS, ecs, 999)
      d : U32 = Bool.pick(U32, U32.is_ge(rawD, 999), U32.add(64, U32.from_nat(Hex.hexDistance(beeCoords, ec))), rawD)
      pr : U32 = Bool.pick(U32, hf, 1, 0)
      acc2 : List<&2, ScoredCoord> = Bool.pick(
        List<&2, ScoredCoord>,
        keep,
        insertByEnemy(ScoredCoord{ec, ecs, d, pr}, acc),
        acc)
      scoredEnemiesGo(rest, beeCoords, beeBFS, estFlowersMap, dHive, acc2)

def candsFromEnemies(
  xs: List<&2, ScoredCoord>,
  +state: Hex.FullGameState,
  +td: TurnData,
  +bee: Hex.BeeInfo,
  +beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{ScoredCoord{+c, +cs, d, p}, rest}:
      +kind : TargetKind = Bool.pick(TargetKind, U32.is_gt(p, 0), TargetEnemyCarry{}, TargetEnemyEmpty{})
      feats : List<&2, Policy.I32> = buildPairFeatures(state, td, bee, kind, c, cs, beeBFS)
      Con{Candidate{kind, c, cs, feats, 1n}, candsFromEnemies(rest, state, td, bee, beeBFS)}

def scoredFrontiersGo(
  fronts: List<&2, Hex.Coords>,
  +beeBFS: Map<&2, U32>,
  +acc: List<&2, ScoredCoord>
) -> List<&2, ScoredCoord>:
  match fronts:
    case Nil{}:
      takeScored(3n, acc)
    case Con{+fc, rest}:
      +fstr : String = Hex.coordsShow(fc)
      +d : U32 = lookupU32(beeBFS, fstr, 999)
      acc2 : List<&2, ScoredCoord> = Bool.pick(
        List<&2, ScoredCoord>,
        U32.is_lt(d, 999),
        insertByDist(ScoredCoord{fc, fstr, d, 0}, acc),
        acc)
      scoredFrontiersGo(rest, beeBFS, acc2)

# Provable STAY Gating: ONLY offered when on a 1-flower living field before cashout, OR 0 other candidates exist.
def canCampStay(isField: Bool, estFlowers: U32, isCashout: Bool) -> Bool:
  Bool.and(isField, Bool.and(U32.is_eq(estFlowers, 1), Bool.not(isCashout)))

def stayCandidatesWhen(
  allow: Bool,
  state: Hex.FullGameState,
  td: TurnData,
  +bee: Hex.BeeInfo,
  beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  match allow:
    case False{}:
      Nil{}
    case True{}:
      match bee:
        case Hex.BeeInfo{+bc, +bcs, hf}:
          feats : List<&2, Policy.I32> = buildPairFeatures(state, td, bee, TargetDeliverOrStay{}, bc, bcs, beeBFS)
          Con{Candidate{TargetDeliverOrStay{}, bc, bcs, feats, 99n}, Nil{}}

def stayCandidates(
  isField: Bool,
  estFlowers: U32,
  isCashout: Bool,
  hasOtherCands: Bool,
  state: Hex.FullGameState,
  td: TurnData,
  bee: Hex.BeeInfo,
  beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  stayCandidatesWhen(
    Bool.or(canCampStay(isField, estFlowers, isCashout), Bool.not(hasOtherCands)),
    state,
    td,
    bee,
    beeBFS)

def isMemField(m: Maybe<&2, MemCell>) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{MemCell{c, cs, t, lf, lst, sb, om}}:
      isFieldTerrain(t)

def isNonEmptyCands(xs: List<&2, Candidate>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{h, t}:
      True{}

def carryHiveCands(
  hives: List<&2, Hex.HiveInfo>,
  +state: Hex.FullGameState,
  +td: TurnData,
  +bee: Hex.BeeInfo,
  +beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  match hives:
    case Nil{}:
      Nil{}
    case Con{Hex.HiveInfo{+hc, +hcs}, rest}:
      feats : List<&2, Policy.I32> = buildPairFeatures(state, td, bee, TargetDeliverOrStay{}, hc, hcs, beeBFS)
      Con{Candidate{TargetDeliverOrStay{}, hc, hcs, feats, 99n}, carryHiveCands(rest, state, td, bee, beeBFS)}

def carryAdjEnemyStep(
  isAdj: Bool,
  hf: Bool,
  +ec: Hex.Coords,
  +ecs: String,
  state: Hex.FullGameState,
  td: TurnData,
  bee: Hex.BeeInfo,
  beeBFS: Map<&2, U32>,
  restC: List<&2, Candidate>
) -> List<&2, Candidate>:
  match isAdj:
    case False{}:
      restC
    case True{}:
      +kind : TargetKind = Bool.pick(TargetKind, hf, TargetEnemyCarry{}, TargetEnemyEmpty{})
      feats : List<&2, Policy.I32> = buildPairFeatures(state, td, bee, kind, ec, ecs, beeBFS)
      Con{Candidate{kind, ec, ecs, feats, 1n}, restC}

def carryAdjEnemyCands(
  enemies: List<&2, EnemyBeeInfo>,
  +state: Hex.FullGameState,
  +td: TurnData,
  +bee: Hex.BeeInfo,
  +beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  match enemies:
    case Nil{}:
      Nil{}
    case Con{EnemyBeeInfo{+ec, +ecs, +hf}, rest}:
      match bee:
        case Hex.BeeInfo{+bc, bcs, bhf}:
          restC : List<&2, Candidate> = carryAdjEnemyCands(rest, state, td, bee, beeBFS)
          carryAdjEnemyStep(Bool.and(Nat.is_eq(Hex.hexDistance(bc, ec), 1n), hf), hf, ec, ecs, state, td, bee, beeBFS, restC)

def carryFallbackOrBase(
  nonEmpty: Bool,
  base: List<&2, Candidate>,
  state: Hex.FullGameState,
  td: TurnData,
  +bee: Hex.BeeInfo,
  beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  match nonEmpty:
    case True{}:
      base
    case False{}:
      match bee:
        case Hex.BeeInfo{+bcoords, +bcs, hf}:
          feats : List<&2, Policy.I32> = buildPairFeatures(state, td, bee, TargetDeliverOrStay{}, bcoords, bcs, beeBFS)
          Con{Candidate{TargetDeliverOrStay{}, bcoords, bcs, feats, 99n}, Nil{}}

def generateCarryCandidates(
  +state: Hex.FullGameState,
  +td: TurnData,
  +bee: Hex.BeeInfo,
  +beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  match state td:
    case Hex.FullGameState{turn, mt, bc, hc, wc, np, mp, mr, hm, cells, myBees, myHives} TurnData{fmem, dHive, liv, front, hs, eb, oh, ob, ebm, ea, ef, al, nl, nh}:
      cHives : List<&2, Candidate> = carryHiveCands(myHives, state, td, bee, beeBFS)
      cEn : List<&2, Candidate> = carryAdjEnemyCands(eb, state, td, bee, beeBFS)
      +base : List<&2, Candidate> = appendCands(cHives, cEn)
      carryFallbackOrBase(isNonEmptyCands(base), base, state, td, bee, beeBFS)

def generateEmptyCandidates(
  +state: Hex.FullGameState,
  +td: TurnData,
  +bee: Hex.BeeInfo,
  +beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  match state td bee:
    case Hex.FullGameState{+turn, +mt, bc, +hc, wc, np, mp, +mr, hm, cells, myBees, myHives} TurnData{FieldMem{cm, kf, kw}, dHive, +liv, front, hs, eb, oh, ob, ebm, ea, efMap, al, nl, nh} Hex.BeeInfo{+bcoords, +bcs, hf}:
      mtEff : U32 = Bool.pick(U32, U32.is_zero(mt), 1000, mt)
      +drainMode : Bool = U32.is_ge(U32.add(turn, 40), mtEff)
      +remRegrow : U32 = U32.mod(turn, 40)
      turnsToRegrow : U32 = Bool.pick(U32, U32.is_zero(remRegrow), 0, U32.sub(40, remRegrow))
      harvCnt : U32 = countHarvestableFields(liv, efMap, drainMode)
      nBees : U32 = U32.from_nat(List.length(&2, Hex.BeeInfo, myBees))
      skip1Fl : Bool = Bool.and(Bool.not(drainMode), Bool.and(U32.is_ge(harvCnt, nBees), U32.is_gt(turnsToRegrow, 6)))
      cFields : List<&2, Candidate> = candsFromFields(scoredFieldsGo(liv, bcoords, beeBFS, efMap, skip1Fl, Nil{}), U32.is_le(np, 3), state, td, bee, beeBFS)
      cSites : List<&2, Candidate> = hiveSiteCandidates(mr, Bool.pick(U32, U32.is_zero(hc), 16, hc), List.length(&2, Hex.HiveInfo, myHives), hs, state, td, bee, beeBFS)
      cEnemies : List<&2, Candidate> = candsFromEnemies(scoredEnemiesGo(eb, bcoords, beeBFS, efMap, dHive, Nil{}), state, td, bee, beeBFS)
      cFronts : List<&2, Candidate> = candsFromScored(scoredFrontiersGo(front, beeBFS, Nil{}), TargetFrontier{}, 1n, state, td, bee, beeBFS)
      +other : List<&2, Candidate> = appendCands(cFields, appendCands(cSites, appendCands(cEnemies, cFronts)))
      cStay : List<&2, Candidate> = stayCandidates(
        isMemField(lookupMem(cm, bcs)),
        lookupU32(efMap, bcs, 0),
        isCashoutTurn(turn, mt),
        isNonEmptyCands(other),
        state,
        td,
        bee,
        beeBFS)
      appendCands(other, cStay)

def generateCandidates(
  state: Hex.FullGameState,
  td: TurnData,
  +bee: Hex.BeeInfo,
  beeBFS: Map<&2, U32>
) -> List<&2, Candidate>:
  match bee:
    case Hex.BeeInfo{bc, bcs, hasFlower}:
      match hasFlower:
        case True{}:
          generateCarryCandidates(state, td, bee, beeBFS)
        case False{}:
          generateEmptyCandidates(state, td, bee, beeBFS)
