import Base
import ./hex.bend as Hex
import ./policy.bend as Policy

# ============================================================================
# 50-Feature Multi-Source BFS Fixed-Point (Q10: 1.0 = 1024) Extractor
#
# Turn-level multi-source BFS (3 fast BFSs per turn over persistent WorldMem):
#   1. distHive:     exact obstacle-aware distance to nearest friendly hive
#   2. distField:    exact obstacle-aware distance to nearest harvestable field
#                    (falling back to unexplored frontier cells if none known)
#   3. distHiveSite: exact obstacle-aware distance to nearest uncovered 2+ field
#                    cluster hex (valid hive expansion site)
#
# Layout (50 elements):
#   [0]      hasFlower (0 or 1024)
#   [1]      myResources normalized: min(1024, myResources * 32)
#   [2]      turnProgress: min(1024, turn * 1024 / max(1, maxTurns))
#   [3]      adjacentToOwnHive (0 or 1024)
#   [4..33]  6 neighbors (E, NE, NW, W, SW, SE) x 5:
#              +0 isWalkable (0 or 1024)
#              +1 neighborFlowersNorm: min(1024, flowers * 128)
#              +2 isStepTowardField (1024 if walkable & distField[nb] < distField[cur])
#              +3 isStepTowardHive  (1024 if walkable & distHive[nb]  < distHive[cur])
#              +4 enemyFlag (1024 if enemy bee carrying flower, 512 if enemy bee, else 0)
#   [34..39] 6 neighbors x 1:
#              isStepTowardHiveSite (1024 if walkable & distHiveSite[nb] < distHiveSite[cur])
#   [40]     canAffordWall (1024 if myResources >= wallCost else 0)
#   [41]     canAffordHive (1024 if myResources >= hiveCost else 0)
#   [42]     curCellFlowersNorm: min(1024, curFlowers * 128)
#   [43]     curCellIsLastFlower (1024 if curFlowers == 1 else 0)
#   [44]     isCashoutMode (1024 if maxTurns > 0 && turn + 40 >= maxTurns else 0)
#   [45]     regrowPhase: ((turn % 40) * 1024) / 40
#   [46]     adjActiveFieldsNorm: count(adj active fields) * 170
#   [47]     adjUncoveredFieldsNorm: count(adj uncovered active fields) * 170
#   [48]     numHivesNorm: min(1024, numHives * 170)
#   [49]     minDistToOwnHiveNorm: min(1024, distHive[cur] * 128)
# ============================================================================

def allDirs() -> List<&2, Hex.Direction>:
  [Hex.DirE{}, Hex.DirNE{}, Hex.DirNW{}, Hex.DirW{}, Hex.DirSW{}, Hex.DirSE{}]

def boolToQ10(b: Bool) -> Policy.I32:
  match b:
    case True{}:
      Policy.i32One()
    case False{}:
      Policy.i32Zero()

def normResources(res: U32) -> Policy.I32:
  Policy.i32Pos(U32.min(U32.mul(res, 32), 1024))

def normTurnDiv(isZero: Bool, turn: U32, maxTurns: U32) -> Policy.I32:
  match isZero:
    case True{}:
      Policy.i32Zero()
    case False{}:
      Policy.i32Pos(U32.min(U32.div(U32.mul(turn, 1024), maxTurns), 1024))

def normTurn(turn: U32, +maxTurns: U32) -> Policy.I32:
  normTurnDiv(U32.is_zero(maxTurns), turn, maxTurns)

def cellFlowersVal(cell: Maybe<&2, Hex.HexCell>) -> U32:
  match cell:
    case None{}:
      0
    case Some{Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match terrain:
        case Hex.TerrainField{}:
          flowers
        case _:
          0

def normFlowers(f: U32) -> Policy.I32:
  Policy.i32Pos(U32.min(U32.mul(f, 128), 1024))

def isCashoutMode(turn: U32, +maxTurns: U32) -> Bool:
  Bool.and(U32.is_gt(maxTurns, 0), U32.is_ge(U32.add(turn, 40), maxTurns))

def minKeepFlowers(turn: U32, maxTurns: U32) -> U32:
  Bool.pick(U32, isCashoutMode(turn, maxTurns), 0, 1)

def isHarvestableFlowers(flowers: U32, turn: U32, maxTurns: U32) -> Bool:
  U32.is_gt(flowers, minKeepFlowers(turn, maxTurns))

def enemyFlagQ10(cell: Maybe<&2, Hex.HexCell>, myPlayer: U32) -> Policy.I32:
  match cell:
    case None{}:
      Policy.i32Zero()
    case Some{Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match entKind:
        case Hex.EntBee{}:
          Bool.pick(
            Policy.I32,
            U32.is_ne(entPlayer, myPlayer),
            Bool.pick(Policy.I32, hasFlower, Policy.i32One(), Policy.i32Pos(512)),
            Policy.i32Zero())
        case _:
          Policy.i32Zero()

def isFriendlyBeeCell(cell: Maybe<&2, Hex.HexCell>, myPlayer: U32) -> Bool:
  match cell:
    case None{}:
      False{}
    case Some{Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match entKind:
        case Hex.EntBee{}:
          U32.is_eq(entPlayer, myPlayer)
        case _:
          False{}

# ============================================================================
# Persistent World Memory (Walkable Terrain + Flower Fields + Seen Frontier)
# ============================================================================

type MemCell is Data:
  MemCell{
    coords: Hex.Coords,
    terrain: Hex.Terrain,
    lastFlowers: U32,
    lastSeenTurn: U32,
    hasEnemyHive: Bool
  }

type FieldMem is Data:
  FieldMem{
    cells: Map<&2, Maybe<&2, MemCell>>,
    walkables: List<&2, Hex.Coords>,
    fields: List<&2, Hex.Coords>
  }

def emptyFieldMem() -> FieldMem:
  FieldMem{Map.new(&2, Maybe<&2, MemCell>), Nil{}, Nil{}}

def lookupMemUnwrap(pair: Map<&2, Maybe<&2, MemCell>> & Maybe<&2, MemCell>) -> Maybe<&2, MemCell>:
  (m2, v) = pair
  v

def lookupMem(m: Map<&2, Maybe<&2, MemCell>>, k: String) -> Maybe<&2, MemCell>:
  lookupMemUnwrap(Map.get(Maybe<&2, MemCell>, None{}, m, k))

def isMemNone(m: Maybe<&2, MemCell>) -> Bool:
  match m:
    case None{}:
      True{}
    case Some{x}:
      False{}

def prevEnemyHive(m: Maybe<&2, MemCell>) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{MemCell{c, t, lf, lst, eh}}:
      eh

def isEnemyHiveEnt(k: Hex.EntityKind, entPlayer: U32, myPlayer: U32) -> Bool:
  match k:
    case Hex.EntHive{}:
      U32.is_ne(entPlayer, myPlayer)
    case _:
      False{}

def isFieldTerrain(t: Hex.Terrain) -> Bool:
  match t:
    case Hex.TerrainField{}:
      True{}
    case _:
      False{}

def updateOneMemCell(mem: FieldMem, cell: Hex.HexCell, turn: U32, myPlayer: U32) -> FieldMem:
  match mem cell:
    case FieldMem{+cm, +ws, +fs} Hex.HexCell{+c, +cs, +terrain, flowers, entKind, entPlayer, hasFlower}:
      +prev : Maybe<&2, MemCell> = lookupMem(cm, cs)
      +isNew : Bool = isMemNone(prev)
      eh : Bool = Bool.or(prevEnemyHive(prev), isEnemyHiveEnt(entKind, entPlayer, myPlayer))
      cm2 : Map<&2, Maybe<&2, MemCell>> = Map.set(&2, Maybe<&2, MemCell>, cm, cs, Some{MemCell{c, terrain, flowers, turn, eh}})
      ws2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, Bool.and(isNew, Hex.isTerrainWalkable(terrain)), Con{c, ws}, ws)
      fs2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, Bool.and(isNew, isFieldTerrain(terrain)), Con{c, fs}, fs)
      FieldMem{cm2, ws2, fs2}

def updateFieldMemGo(cells: List<&2, Hex.HexCell>, mem: FieldMem, +turn: U32, +myPlayer: U32) -> FieldMem:
  match cells:
    case Nil{}:
      mem
    case Con{cell, rest}:
      updateFieldMemGo(rest, updateOneMemCell(mem, cell, turn, myPlayer), turn, myPlayer)

def updateFieldMem(mem: FieldMem, state: Hex.FullGameState) -> FieldMem:
  match state:
    case Hex.FullGameState{turn, maxTurns, beeCost, hiveCost, wallCost, myPlayer, myResources, hexMap, cells, myBees, myHives}:
      updateFieldMemGo(cells, mem, turn, myPlayer)

def regrowEst(+lastFlowers: U32, lastSeenTurn: U32, curTurn: U32) -> U32:
  +t0 : U32 = U32.div(lastSeenTurn, 40)
  +t1 : U32 = U32.div(curTurn, 40)
  ticks : U32 = Bool.pick(U32, U32.is_ge(t1, t0), U32.sub(t1, t0), 0)
  Bool.pick(U32, U32.is_zero(lastFlowers), 0, U32.min(8, U32.add(lastFlowers, ticks)))

def memEstFlowers(m: Maybe<&2, MemCell>, curTurn: U32) -> U32:
  match m:
    case None{}:
      0
    case Some{MemCell{c, t, lf, lst, eh}}:
      match t:
        case Hex.TerrainField{}:
          regrowEst(lf, lst, curTurn)
        case _:
          0

def isMemPassable(m: Maybe<&2, MemCell>) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{MemCell{c, t, lf, lst, eh}}:
      Bool.and(Hex.isTerrainWalkable(t), Bool.not(eh))

def isCellPassable(mcell: Maybe<&2, Hex.HexCell>, mmem: Maybe<&2, MemCell>) -> Bool:
  match mcell:
    case Some{Hex.HexCell{c, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match entKind:
        case Hex.EntHive{}:
          False{}
        case Hex.EntWall{}:
          False{}
        case _:
          Hex.isTerrainWalkable(terrain)
    case None{}:
      isMemPassable(mmem)

# ============================================================================
# Shared Turn-Level Multi-Source BFS (Exact Full-Map Obstacle-Aware Distances)
# ============================================================================

type DistMap is Data:
  DistMap{dists: Map<&2, U32>}

type MultiBfsState is Data:
  MultiBfsState{dists: Map<&2, U32>, nextQ: List<&2, Hex.Coords>}

type TurnMaps is Data:
  TurnMaps{
    distHive: Map<&2, U32>,
    distField: Map<&2, U32>,
    distHiveSite: Map<&2, U32>
  }

def lookupDistUnwrap(pair: Map<&2, U32> & U32) -> U32:
  (m2, v) = pair
  v

def lookupDist(m: Map<&2, U32>, k: String) -> U32:
  lookupDistUnwrap(Map.get(U32, 999, m, k))

def bfsExpandPassable(
  passable: Bool,
  dists: Map<&2, U32>,
  key: String,
  nxt: Hex.Coords,
  nextDepth: U32,
  nextQ: List<&2, Hex.Coords>
) -> MultiBfsState:
  match passable:
    case False{}:
      MultiBfsState{dists, nextQ}
    case True{}:
      dists2 : Map<&2, U32> = Map.set(&2, U32, dists, key, nextDepth)
      MultiBfsState{dists2, Con{nxt, nextQ}}

def bfsExpandOne(
  already: Bool,
  dists: Map<&2, U32>,
  +key: String,
  nxt: Hex.Coords,
  nextDepth: U32,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  memCells: Map<&2, Maybe<&2, MemCell>>,
  nextQ: List<&2, Hex.Coords>
) -> MultiBfsState:
  match already:
    case True{}:
      MultiBfsState{dists, nextQ}
    case False{}:
      passable : Bool = isCellPassable(Hex.lookupCell(hexMap, key), lookupMem(memCells, key))
      bfsExpandPassable(passable, dists, key, nxt, nextDepth, nextQ)

def bfsExpandWithGet(
  pair: Map<&2, U32> & U32,
  key: String,
  nxt: Hex.Coords,
  nextDepth: U32,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  memCells: Map<&2, Maybe<&2, MemCell>>,
  nextQ: List<&2, Hex.Coords>
) -> MultiBfsState:
  (dists2, prev) = pair
  bfsExpandOne(U32.is_lt(prev, 999), dists2, key, nxt, nextDepth, hexMap, memCells, nextQ)

def bfsStepOneDir(
  st: MultiBfsState,
  +key: String,
  +nxt: Hex.Coords,
  +nextDepth: U32,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, MemCell>>
) -> MultiBfsState:
  match st:
    case MultiBfsState{dists, nq}:
      bfsExpandWithGet(Map.get(U32, 999, dists, key), key, nxt, nextDepth, hexMap, memCells, nq)

def bfsStepDirs(
  dirs: List<&2, Hex.Direction>,
  +cur: Hex.Coords,
  +nextDepth: U32,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  st: MultiBfsState
) -> MultiBfsState:
  match dirs:
    case Nil{}:
      st
    case Con{d, rest}:
      +nxt : Hex.Coords = Hex.step(cur, d)
      +key : String = Hex.coordsShow(nxt)
      st2 : MultiBfsState = bfsStepOneDir(st, key, nxt, nextDepth, hexMap, memCells)
      bfsStepDirs(rest, cur, nextDepth, hexMap, memCells, st2)

def bfsLayer(
  q: List<&2, Hex.Coords>,
  +nextDepth: U32,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  st: MultiBfsState
) -> MultiBfsState:
  match q:
    case Nil{}:
      st
    case Con{c, rest}:
      st2 : MultiBfsState = bfsStepDirs(allDirs(), c, nextDepth, hexMap, memCells, st)
      bfsLayer(rest, nextDepth, hexMap, memCells, st2)

def mbfsDists(st: MultiBfsState) -> Map<&2, U32>:
  match st:
    case MultiBfsState{d, q}:
      d

def mbfsNextQ(st: MultiBfsState) -> List<&2, Hex.Coords>:
  match st:
    case MultiBfsState{d, q}:
      q

def multiBfsRun(
  fuel: Nat,
  q: List<&2, Hex.Coords>,
  +depth: U32,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  dists: Map<&2, U32>
) -> Map<&2, U32>:
  match fuel q:
    case 0n _:
      dists
    case _ Nil{}:
      dists
    case 1n+p Con{h, t}:
      +st2 : MultiBfsState = bfsLayer(Con{h, t}, U32.add(depth, 1), hexMap, memCells, MultiBfsState{dists, Nil{}})
      multiBfsRun(p, mbfsNextQ(st2), U32.add(depth, 1), hexMap, memCells, mbfsDists(st2))

def seedDistsGo(
  srcs: List<&2, Hex.Coords>,
  dists: Map<&2, U32>
) -> Map<&2, U32>:
  match srcs:
    case Nil{}:
      dists
    case Con{c, rest}:
      seedDistsGo(rest, Map.set(&2, U32, dists, Hex.coordsShow(c), 0))

def runMultiBfs(
  +srcs: List<&2, Hex.Coords>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  memCells: Map<&2, Maybe<&2, MemCell>>
) -> Map<&2, U32>:
  d0 : Map<&2, U32> = seedDistsGo(srcs, Map.new(&2, U32))
  multiBfsRun(22n, srcs, 0, hexMap, memCells, d0)

# ============================================================================
# Source Builders for the 3 Turn-Level Multi-Source BFS Maps
# ============================================================================

def hiveCoordsOf(hives: List<&2, Hex.HiveInfo>) -> List<&2, Hex.Coords>:
  match hives:
    case Nil{}:
      Nil{}
    case Con{Hex.HiveInfo{c, cs}, rest}:
      Con{c, hiveCoordsOf(rest)}

def isFarFromHives(hives: List<&2, Hex.HiveInfo>, +c: Hex.Coords, +minD: Nat) -> Bool:
  match hives:
    case Nil{}:
      True{}
    case Con{Hex.HiveInfo{hc, hcs}, rest}:
      Bool.and(Nat.is_ge(Hex.hexDistance(c, hc), minD), isFarFromHives(rest, c, minD))

def harvestableFieldSrcsGo(
  fields: List<&2, Hex.Coords>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  +myPlayer: U32,
  +turn: U32,
  +maxTurns: U32,
  +acc: List<&2, Hex.Coords>
) -> List<&2, Hex.Coords>:
  match fields:
    case Nil{}:
      acc
    case Con{+f, rest}:
      +fk : String = Hex.coordsShow(f)
      +est : U32 = memEstFlowers(lookupMem(memCells, fk), turn)
      +harv : Bool = isHarvestableFlowers(est, turn, maxTurns)
      +occ : Bool = isFriendlyBeeCell(Hex.lookupCell(hexMap, fk), myPlayer)
      ok : Bool = Bool.and(harv, Bool.not(occ))
      acc2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, ok, Con{f, acc}, acc)
      harvestableFieldSrcsGo(rest, hexMap, memCells, myPlayer, turn, maxTurns, acc2)

def hasUnseenMemNeighbor(+memCells: Map<&2, Maybe<&2, MemCell>>, +c: Hex.Coords) -> Bool:
  Bool.or(isMemNone(lookupMem(memCells, Hex.coordsShow(Hex.step(c, Hex.DirE{})))),
    Bool.or(isMemNone(lookupMem(memCells, Hex.coordsShow(Hex.step(c, Hex.DirNE{})))),
      Bool.or(isMemNone(lookupMem(memCells, Hex.coordsShow(Hex.step(c, Hex.DirNW{})))),
        Bool.or(isMemNone(lookupMem(memCells, Hex.coordsShow(Hex.step(c, Hex.DirW{})))),
          Bool.or(isMemNone(lookupMem(memCells, Hex.coordsShow(Hex.step(c, Hex.DirSW{})))),
            isMemNone(lookupMem(memCells, Hex.coordsShow(Hex.step(c, Hex.DirSE{})))))))))

def frontierSrcsGo(
  ws: List<&2, Hex.Coords>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  +acc: List<&2, Hex.Coords>
) -> List<&2, Hex.Coords>:
  match ws:
    case Nil{}:
      acc
    case Con{+c, rest}:
      acc2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, hasUnseenMemNeighbor(memCells, c), Con{c, acc}, acc)
      frontierSrcsGo(rest, memCells, acc2)

def isListEmptyCoords(xs: List<&2, Hex.Coords>) -> Bool:
  match xs:
    case Nil{}:
      True{}
    case Con{h, t}:
      False{}

def countMemUncoveredAdjGo(
  dirs: List<&2, Hex.Direction>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  +myHives: List<&2, Hex.HiveInfo>,
  +c: Hex.Coords,
  +turn: U32,
  +acc: U32
) -> U32:
  match dirs:
    case Nil{}:
      acc
    case Con{d, rest}:
      +nb : Hex.Coords = Hex.step(c, d)
      +est : U32 = memEstFlowers(lookupMem(memCells, Hex.coordsShow(nb)), turn)
      ok : Bool = Bool.and(U32.is_gt(est, 0), isFarFromHives(myHives, nb, 2n))
      countMemUncoveredAdjGo(rest, memCells, myHives, c, turn, Bool.pick(U32, ok, U32.add(acc, 1), acc))

def hiveSiteSrcsGo(
  ws: List<&2, Hex.Coords>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  +myHives: List<&2, Hex.HiveInfo>,
  +turn: U32,
  +acc: List<&2, Hex.Coords>
) -> List<&2, Hex.Coords>:
  match ws:
    case Nil{}:
      acc
    case Con{+c, rest}:
      +far : Bool = isFarFromHives(myHives, c, 2n)
      +adj : U32 = countMemUncoveredAdjGo(allDirs(), memCells, myHives, c, turn, 0)
      +selfFl : U32 = memEstFlowers(lookupMem(memCells, Hex.coordsShow(c)), turn)
      +selfPen : U32 = Bool.pick(U32, U32.is_gt(selfFl, 0), 1, 0)
      +netAdj : U32 = Bool.pick(U32, U32.is_ge(adj, selfPen), U32.sub(adj, selfPen), 0)
      ok : Bool = Bool.and(far, U32.is_ge(netAdj, 2))
      acc2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, ok, Con{c, acc}, acc)
      hiveSiteSrcsGo(rest, memCells, myHives, turn, acc2)

def fieldOrFrontierSrcs(
  fSrcs: List<&2, Hex.Coords>,
  ws: List<&2, Hex.Coords>,
  memCells: Map<&2, Maybe<&2, MemCell>>
) -> List<&2, Hex.Coords>:
  match fSrcs:
    case Con{h, t}:
      Con{h, t}
    case Nil{}:
      frontierSrcsGo(ws, memCells, Nil{})

def buildTurnMaps(state: Hex.FullGameState, mem: FieldMem) -> TurnMaps:
  match state mem:
    case Hex.FullGameState{+turn, +maxTurns, beeCost, hiveCost, wallCost, +myPlayer, myResources, +hexMap, cells, myBees, +myHives} FieldMem{+memCells, +ws, fs}:
      hiveSrcs : List<&2, Hex.Coords> = hiveCoordsOf(myHives)
      dHive : Map<&2, U32> = runMultiBfs(hiveSrcs, hexMap, memCells)
      fSrcs0 : List<&2, Hex.Coords> = harvestableFieldSrcsGo(fs, hexMap, memCells, myPlayer, turn, maxTurns, Nil{})
      fSrcs : List<&2, Hex.Coords> = fieldOrFrontierSrcs(fSrcs0, ws, memCells)
      dField : Map<&2, U32> = runMultiBfs(fSrcs, hexMap, memCells)
      hSiteSrcs : List<&2, Hex.Coords> = hiveSiteSrcsGo(ws, memCells, myHives, turn, Nil{})
      dHiveSite : Map<&2, U32> = runMultiBfs(hSiteSrcs, hexMap, memCells)
      TurnMaps{dHive, dField, dHiveSite}

# ============================================================================
# Per-Bee 50-Feature Extraction (O(1) per Bee Using Shared TurnMaps!)
# ============================================================================

def isStepCloser(
  walkable: Bool,
  nbKey: String,
  +curDist: U32,
  dmap: Map<&2, U32>
) -> Bool:
  +nbDist : U32 = lookupDist(dmap, nbKey)
  Bool.and(walkable, Bool.and(U32.is_lt(nbDist, 999), U32.is_lt(nbDist, curDist)))

def neighborFeats(
  +c: Hex.Coords,
  d: Hex.Direction,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +dField: Map<&2, U32>,
  +dHive: Map<&2, U32>,
  +curFieldDist: U32,
  +curHiveDist: U32,
  +myPlayer: U32,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  +nbKey : String = Hex.coordsShow(Hex.step(c, d))
  +nb : Maybe<&2, Hex.HexCell> = Hex.lookupCell(hexMap, nbKey)
  +walk : Bool = Hex.isWalkableCell(nb)
  f0 : Policy.I32 = boolToQ10(walk)
  f1 : Policy.I32 = normFlowers(cellFlowersVal(nb))
  f2 : Policy.I32 = boolToQ10(isStepCloser(walk, nbKey, curFieldDist, dField))
  f3 : Policy.I32 = boolToQ10(isStepCloser(walk, nbKey, curHiveDist, dHive))
  f4 : Policy.I32 = enemyFlagQ10(nb, myPlayer)
  Con{f0, Con{f1, Con{f2, Con{f3, Con{f4, tail}}}}}

def hiveSiteStepFeats(
  +c: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +dHiveSite: Map<&2, U32>,
  +curSiteDist: U32,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  +kSE : String = Hex.coordsShow(Hex.step(c, Hex.DirSE{}))
  +kSW : String = Hex.coordsShow(Hex.step(c, Hex.DirSW{}))
  +kW  : String = Hex.coordsShow(Hex.step(c, Hex.DirW{}))
  +kNW : String = Hex.coordsShow(Hex.step(c, Hex.DirNW{}))
  +kNE : String = Hex.coordsShow(Hex.step(c, Hex.DirNE{}))
  +kE  : String = Hex.coordsShow(Hex.step(c, Hex.DirE{}))
  sSE : Policy.I32 = boolToQ10(isStepCloser(Hex.isWalkableCell(Hex.lookupCell(hexMap, kSE)), kSE, curSiteDist, dHiveSite))
  sSW : Policy.I32 = boolToQ10(isStepCloser(Hex.isWalkableCell(Hex.lookupCell(hexMap, kSW)), kSW, curSiteDist, dHiveSite))
  sW  : Policy.I32 = boolToQ10(isStepCloser(Hex.isWalkableCell(Hex.lookupCell(hexMap, kW)),  kW,  curSiteDist, dHiveSite))
  sNW : Policy.I32 = boolToQ10(isStepCloser(Hex.isWalkableCell(Hex.lookupCell(hexMap, kNW)), kNW, curSiteDist, dHiveSite))
  sNE : Policy.I32 = boolToQ10(isStepCloser(Hex.isWalkableCell(Hex.lookupCell(hexMap, kNE)), kNE, curSiteDist, dHiveSite))
  sE  : Policy.I32 = boolToQ10(isStepCloser(Hex.isWalkableCell(Hex.lookupCell(hexMap, kE)),  kE,  curSiteDist, dHiveSite))
  Con{sE, Con{sNE, Con{sNW, Con{sW, Con{sSW, Con{sSE, tail}}}}}}

def countAdjActiveFieldsGo(
  dirs: List<&2, Hex.Direction>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +c: Hex.Coords,
  +acc: U32
) -> U32:
  match dirs:
    case Nil{}:
      acc
    case Con{d, rest}:
      ok : Bool = Hex.cellHasFlowers(Hex.lookupNeighbor(hexMap, c, d))
      countAdjActiveFieldsGo(rest, hexMap, c, Bool.pick(U32, ok, U32.add(acc, 1), acc))

def countAdjUncoveredFieldsGo(
  dirs: List<&2, Hex.Direction>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +myHives: List<&2, Hex.HiveInfo>,
  +c: Hex.Coords,
  +acc: U32
) -> U32:
  match dirs:
    case Nil{}:
      acc
    case Con{d, rest}:
      +nb : Hex.Coords = Hex.step(c, d)
      ok : Bool = Bool.and(Hex.cellHasFlowers(Hex.lookupCell(hexMap, Hex.coordsShow(nb))), isFarFromHives(myHives, nb, 2n))
      countAdjUncoveredFieldsGo(rest, hexMap, myHives, c, Bool.pick(U32, ok, U32.add(acc, 1), acc))

def extractWithMaps(state: Hex.FullGameState, tmaps: TurnMaps, bee: Hex.BeeInfo) -> List<&2, Policy.I32>:
  match state tmaps:
    case Hex.FullGameState{+turn, +maxTurns, beeCost, hiveCost, wallCost, +myPlayer, +myResources, +hexMap, cells, myBees, +myHives} TurnMaps{+dHive, +dField, +dHiveSite}:
      match bee:
        case Hex.BeeInfo{+c, +coordStr, hasFlower}:
          +curCell : Maybe<&2, Hex.HexCell> = Hex.lookupCell(hexMap, coordStr)
          +curFl : U32 = cellFlowersVal(curCell)
          +curHiveDist : U32 = lookupDist(dHive, coordStr)
          +curFieldDist : U32 = lookupDist(dField, coordStr)
          +curSiteDist : U32 = lookupDist(dHiveSite, coordStr)
          +hDistClamped : U32 = U32.min(curHiveDist, 8)
          f49 : Policy.I32 = Policy.i32Pos(U32.min(U32.mul(hDistClamped, 128), 1024))
          f48 : Policy.I32 = Policy.i32Pos(U32.min(U32.mul(U32.from_nat(List.length(&2, Hex.HiveInfo, myHives)), 170), 1024))
          f47 : Policy.I32 = Policy.i32Pos(U32.mul(countAdjUncoveredFieldsGo(allDirs(), hexMap, myHives, c, 0), 170))
          f46 : Policy.I32 = Policy.i32Pos(U32.mul(countAdjActiveFieldsGo(allDirs(), hexMap, c, 0), 170))
          f45 : Policy.I32 = Policy.i32Pos(U32.div(U32.mul(U32.mod(turn, 40), 1024), 40))
          f44 : Policy.I32 = boolToQ10(isCashoutMode(turn, maxTurns))
          f43 : Policy.I32 = boolToQ10(U32.is_eq(curFl, 1))
          f42 : Policy.I32 = normFlowers(curFl)
          extra : List<&2, Policy.I32> = Con{f42, Con{f43, Con{f44, Con{f45, Con{f46, Con{f47, Con{f48, Con{f49, Nil{}}}}}}}}}
          f40 : Policy.I32 = boolToQ10(U32.is_ge(myResources, wallCost))
          f41 : Policy.I32 = boolToQ10(U32.is_ge(myResources, hiveCost))
          afford : List<&2, Policy.I32> = Con{f40, Con{f41, extra}}
          siteFeats : List<&2, Policy.I32> = hiveSiteStepFeats(c, hexMap, dHiveSite, curSiteDist, afford)
          nSE : List<&2, Policy.I32> = neighborFeats(c, Hex.DirSE{}, hexMap, dField, dHive, curFieldDist, curHiveDist, myPlayer, siteFeats)
          nSW : List<&2, Policy.I32> = neighborFeats(c, Hex.DirSW{}, hexMap, dField, dHive, curFieldDist, curHiveDist, myPlayer, nSE)
          nW  : List<&2, Policy.I32> = neighborFeats(c, Hex.DirW{},  hexMap, dField, dHive, curFieldDist, curHiveDist, myPlayer, nSW)
          nNW : List<&2, Policy.I32> = neighborFeats(c, Hex.DirNW{}, hexMap, dField, dHive, curFieldDist, curHiveDist, myPlayer, nW)
          nNE : List<&2, Policy.I32> = neighborFeats(c, Hex.DirNE{}, hexMap, dField, dHive, curFieldDist, curHiveDist, myPlayer, nNW)
          nE  : List<&2, Policy.I32> = neighborFeats(c, Hex.DirE{},  hexMap, dField, dHive, curFieldDist, curHiveDist, myPlayer, nNE)
          f3 : Policy.I32 = boolToQ10(Hex.hasAdjacentFriendlyHive(hexMap, c, myPlayer))
          f2 : Policy.I32 = normTurn(turn, maxTurns)
          f1 : Policy.I32 = normResources(myResources)
          f0 : Policy.I32 = boolToQ10(hasFlower)
          Con{f0, Con{f1, Con{f2, Con{f3, nE}}}}

def extract(+state: Hex.FullGameState, bee: Hex.BeeInfo) -> List<&2, Policy.I32>:
  mem : FieldMem = updateFieldMem(emptyFieldMem(), state)
  tmaps : TurnMaps = buildTurnMaps(state, mem)
  extractWithMaps(state, tmaps, bee)
