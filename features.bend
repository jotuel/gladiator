import Base
import ./hex.bend as Hex
import ./policy.bend as Policy

# ============================================================================
# Compact 42-Feature Fixed-Point (Q10: 1.0 = 1024) Per-Bee Feature Extractor
#
# Layout (42 elements):
#   [0]      hasFlower (0 or 1024)
#   [1]      myResources normalized: min(1024, myResources * 32)
#   [2]      turnProgress: min(1024, turn * 1024 / max(1, maxTurns))
#   [3]      adjacentToOwnHive (0 or 1024)
#   [4..33]  6 neighbors (E, NE, NW, W, SW, SE) x 5:
#              +0 isWalkable
#              +1 hasFlowerField
#              +2 isEnemyBee
#              +3 isEnemyHiveOrWall
#              +4 isFriendlyHive
#   [34..35] BFS shortest-path first-step hint (dRow, dCol) to nearest visible flower field
#            (or outward radial scouting hint away from nearest global friendly hive if none visible)
#   [36..37] BFS shortest-path first-step hint (dRow, dCol) to nearest visible friendly hive
#            (or straight-line hint to nearest global friendly hive if outside FoV)
#   [38..39] BFS shortest-path first-step hint (dRow, dCol) to nearest visible enemy bee
#   [40]     canAffordWall (1024 if myResources >= wallCost else 0)
#   [41]     canAffordHive (1024 if myResources >= hiveCost else 0)
# ============================================================================

def boolToQ10(b: Bool) -> Policy.I32:
  match b:
    case True{}:
      Policy.i32One()
    case False{}:
      Policy.i32Zero()

def clampQ10(neg: Bool, mag: U32) -> Policy.I32:
  Policy.i32Make(neg, U32.min(mag, 1024))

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

def isEnemyBeeCell(cell: Maybe<&2, Hex.HexCell>, myPlayer: U32) -> Bool:
  match cell:
    case None{}:
      False{}
    case Some{Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match entKind:
        case Hex.EntBee{}:
          U32.is_ne(entPlayer, myPlayer)
        case _:
          False{}

def isEnemyCarryingBeeCell(cell: Maybe<&2, Hex.HexCell>, myPlayer: U32) -> Bool:
  match cell:
    case None{}:
      False{}
    case Some{Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match entKind:
        case Hex.EntBee{}:
          Bool.and(U32.is_ne(entPlayer, myPlayer), hasFlower)
        case _:
          False{}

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

def neighborFeats(+nb: Maybe<&2, Hex.HexCell>, +myPlayer: U32, tail: List<&2, Policy.I32>) -> List<&2, Policy.I32>:
  f0 : Policy.I32 = boolToQ10(Hex.isWalkableCell(nb))
  f1 : Policy.I32 = normFlowers(cellFlowersVal(nb))
  f2 : Policy.I32 = boolToQ10(isEnemyBeeCell(nb, myPlayer))
  f3 : Policy.I32 = boolToQ10(isEnemyCarryingBeeCell(nb, myPlayer))
  f4 : Policy.I32 = boolToQ10(Hex.isFriendlyHiveCell(nb, myPlayer))
  Con{f0, Con{f1, Con{f2, Con{f3, Con{f4, tail}}}}}

# ============================================================================
# Lightweight Persistent Flower-Field Memory (Across Turns in LoopState)
# ============================================================================

type SeenField is Data:
  SeenField{coords: Hex.Coords, lastFlowers: U32, lastSeenTurn: U32}

type FieldMem is Data:
  FieldMem{fields: Map<&2, Maybe<&2, SeenField>>, coords: List<&2, Hex.Coords>}

def emptyFieldMem() -> FieldMem:
  FieldMem{Map.new(&2, Maybe<&2, SeenField>), Nil{}}

def lookupSeenUnwrap(pair: Map<&2, Maybe<&2, SeenField>> & Maybe<&2, SeenField>) -> Maybe<&2, SeenField>:
  (m2, v) = pair
  v

def lookupSeen(m: Map<&2, Maybe<&2, SeenField>>, k: String) -> Maybe<&2, SeenField>:
  lookupSeenUnwrap(Map.get(Maybe<&2, SeenField>, None{}, m, k))

def isSeenNone(m: Maybe<&2, SeenField>) -> Bool:
  match m:
    case None{}:
      True{}
    case Some{x}:
      False{}

def updateOneSeenField(mem: FieldMem, cell: Hex.HexCell, turn: U32) -> FieldMem:
  match mem cell:
    case FieldMem{+fm, +fcs} Hex.HexCell{+c, +cs, terrain, flowers, entKind, entPlayer, hasFlower}:
      match terrain:
        case Hex.TerrainField{}:
          isNew : Bool = isSeenNone(lookupSeen(fm, cs))
          fm2 : Map<&2, Maybe<&2, SeenField>> = Map.set(&2, Maybe<&2, SeenField>, fm, cs, Some{SeenField{c, flowers, turn}})
          fcs2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, isNew, Con{c, fcs}, fcs)
          FieldMem{fm2, fcs2}
        case _:
          FieldMem{fm, fcs}

def updateFieldMemGo(cells: List<&2, Hex.HexCell>, mem: FieldMem, +turn: U32) -> FieldMem:
  match cells:
    case Nil{}:
      mem
    case Con{cell, rest}:
      updateFieldMemGo(rest, updateOneSeenField(mem, cell, turn), turn)

def updateFieldMem(mem: FieldMem, state: Hex.FullGameState) -> FieldMem:
  match state:
    case Hex.FullGameState{turn, maxTurns, beeCost, hiveCost, wallCost, myPlayer, myResources, hexMap, cells, myBees, myHives}:
      updateFieldMemGo(cells, mem, turn)

def regrowEst(+lastFlowers: U32, lastSeenTurn: U32, curTurn: U32) -> U32:
  +t0 : U32 = U32.div(lastSeenTurn, 40)
  +t1 : U32 = U32.div(curTurn, 40)
  ticks : U32 = Bool.pick(U32, U32.is_ge(t1, t0), U32.sub(t1, t0), 0)
  Bool.pick(U32, U32.is_zero(lastFlowers), 0, U32.min(8, U32.add(lastFlowers, ticks)))

def seenEstFlowers(ms: Maybe<&2, SeenField>, curTurn: U32) -> U32:
  match ms:
    case None{}:
      0
    case Some{SeenField{c, lf, lst}}:
      regrowEst(lf, lst, curTurn)

# ============================================================================
# Straight-Line Nearest Target Search (fallback when BFS target unreachable)
# ============================================================================

type Nearest is Data:
  NoTarget{}
  FoundTarget{dist: Nat, coords: Hex.Coords}

def betterNearest(cand: Hex.Coords, +dist: Nat, cur: Nearest) -> Nearest:
  match cur:
    case NoTarget{}:
      FoundTarget{dist, cand}
    case FoundTarget{+bestDist, bestCoords}:
      Bool.pick(Nearest, Nat.is_lt(dist, bestDist), FoundTarget{dist, cand}, FoundTarget{bestDist, bestCoords})

def updateNearestIf(matches: Bool, cand: Hex.Coords, dist: Nat, cur: Nearest) -> Nearest:
  match matches:
    case True{}:
      betterNearest(cand, dist, cur)
    case False{}:
      cur

def isFieldTarget(cell: Hex.HexCell, turn: U32, maxTurns: U32) -> Bool:
  match cell:
    case Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}:
      match terrain:
        case Hex.TerrainField{}:
          isHarvestableFlowers(flowers, turn, maxTurns)
        case _:
          False{}

def isFriendlyHiveTarget(cell: Hex.HexCell, myPlayer: U32) -> Bool:
  match cell:
    case Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}:
      match entKind:
        case Hex.EntHive{}:
          U32.is_eq(entPlayer, myPlayer)
        case _:
          False{}

def isEnemyBeeTarget(cell: Hex.HexCell, myPlayer: U32) -> Bool:
  match cell:
    case Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}:
      match entKind:
        case Hex.EntBee{}:
          U32.is_ne(entPlayer, myPlayer)
        case _:
          False{}

type NearestAll is Data:
  NearestAll{field: Nearest, hive: Nearest, enemy: Nearest}

def updateNearestAll(
  acc: NearestAll,
  +cell: Hex.HexCell,
  +c: Hex.Coords,
  +d: Nat,
  +myPlayer: U32,
  +turn: U32,
  +maxTurns: U32
) -> NearestAll:
  match acc:
    case NearestAll{nf, nh, ne}:
      nf2 : Nearest = updateNearestIf(Bool.and(Nat.is_le(d, 5n), isFieldTarget(cell, turn, maxTurns)), c, d, nf)
      nh2 : Nearest = updateNearestIf(isFriendlyHiveTarget(cell, myPlayer), c, d, nh)
      ne2 : Nearest = updateNearestIf(isEnemyBeeTarget(cell, myPlayer), c, d, ne)
      NearestAll{nf2, nh2, ne2}

def scanNearestGo(
  cells: List<&2, Hex.HexCell>,
  +beeCoords: Hex.Coords,
  +myPlayer: U32,
  +turn: U32,
  +maxTurns: U32,
  acc: NearestAll
) -> NearestAll:
  match cells:
    case Nil{}:
      acc
    case Con{+cell, rest}:
      match cell:
        case Hex.HexCell{+c, cs, terrain, flowers, entKind, entPlayer, hasFlower}:
          d : Nat = Hex.hexDistance(beeCoords, c)
          acc2 : NearestAll = updateNearestAll(acc, cell, c, d, myPlayer, turn, maxTurns)
          scanNearestGo(rest, beeCoords, myPlayer, turn, maxTurns, acc2)

def nearestMemFieldGo(
  fcs: List<&2, Hex.Coords>,
  +fm: Map<&2, Maybe<&2, SeenField>>,
  +beeCoords: Hex.Coords,
  +turn: U32,
  +maxTurns: U32,
  acc: Nearest
) -> Nearest:
  match fcs:
    case Nil{}:
      acc
    case Con{+fc, rest}:
      est : U32 = seenEstFlowers(lookupSeen(fm, Hex.coordsShow(fc)), turn)
      d : Nat = Hex.hexDistance(beeCoords, fc)
      acc2 : Nearest = updateNearestIf(isHarvestableFlowers(est, turn, maxTurns), fc, d, acc)
      nearestMemFieldGo(rest, fm, beeCoords, turn, maxTurns, acc2)

def nearestMemField(fmem: FieldMem, beeCoords: Hex.Coords, turn: U32, maxTurns: U32) -> Nearest:
  match fmem:
    case FieldMem{fm, fcs}:
      nearestMemFieldGo(fcs, fm, beeCoords, turn, maxTurns, NoTarget{})

def nearestHiveInListGo(
  hives: List<&2, Hex.HiveInfo>,
  +beeCoords: Hex.Coords,
  acc: Nearest
) -> Nearest:
  match hives:
    case Nil{}:
      acc
    case Con{Hex.HiveInfo{+hc, hcs}, rest}:
      d : Nat = Hex.hexDistance(beeCoords, hc)
      acc2 : Nearest = betterNearest(hc, d, acc)
      nearestHiveInListGo(rest, beeCoords, acc2)

def nearestHiveInList(hives: List<&2, Hex.HiveInfo>, beeCoords: Hex.Coords) -> Nearest:
  nearestHiveInListGo(hives, beeCoords, NoTarget{})

# ============================================================================
# Obstacle-Aware Bounded BFS Shortest-Path First-Step Hints (depth <= 10)
# ============================================================================

type BfsNode is Data:
  BfsNode{coords: Hex.Coords, firstDir: Hex.Direction}

type BfsFound is Data:
  BfsFound{
    field: Maybe<&2, Hex.Direction>,
    hive: Maybe<&2, Hex.Direction>,
    enemy: Maybe<&2, Hex.Direction>
  }

type BfsState is Data:
  BfsState{
    visited: Map<&2, Bool>,
    nextQueue: List<&2, BfsNode>,
    found: BfsFound
  }

def bfsAllDirs() -> List<&2, Hex.Direction>:
  [Hex.DirE{}, Hex.DirNE{}, Hex.DirNW{}, Hex.DirW{}, Hex.DirSW{}, Hex.DirSE{}]

def isBfsPassableEnt(k: Hex.EntityKind) -> Bool:
  match k:
    case Hex.EntNone{}:
      True{}
    case Hex.EntBee{}:
      True{}
    case _:
      False{}

def isBfsPassableCell(mcell: Maybe<&2, Hex.HexCell>) -> Bool:
  match mcell:
    case None{}:
      False{}
    case Some{Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      Bool.and(Hex.isTerrainWalkable(terrain), isBfsPassableEnt(entKind))

def setDirIfNone(cur: Maybe<&2, Hex.Direction>, cond: Bool, d: Hex.Direction) -> Maybe<&2, Hex.Direction>:
  match cur:
    case Some{x}:
      Some{x}
    case None{}:
      Bool.pick(Maybe<&2, Hex.Direction>, cond, Some{d}, None{})

def updateBfsFound(
  found: BfsFound,
  mcell: Maybe<&2, Hex.HexCell>,
  +effDir: Hex.Direction,
  +myPlayer: U32,
  +turn: U32,
  +maxTurns: U32
) -> BfsFound:
  match found mcell:
    case _ None{}:
      found
    case BfsFound{ff, fh, fe} Some{+cell}:
      ff2 : Maybe<&2, Hex.Direction> = setDirIfNone(ff, isFieldTarget(cell, turn, maxTurns), effDir)
      fh2 : Maybe<&2, Hex.Direction> = setDirIfNone(fh, isFriendlyHiveTarget(cell, myPlayer), effDir)
      fe2 : Maybe<&2, Hex.Direction> = setDirIfNone(fe, isEnemyBeeTarget(cell, myPlayer), effDir)
      BfsFound{ff2, fh2, fe2}

def bfsExpandNeighbor(
  already: Bool,
  +visited: Map<&2, Bool>,
  +key: String,
  +nxt: Hex.Coords,
  +effDir: Hex.Direction,
  isFirstLayer: Bool,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  myPlayer: U32,
  turn: U32,
  maxTurns: U32,
  +nextQueue: List<&2, BfsNode>,
  found: BfsFound
) -> BfsState:
  match already:
    case True{}:
      BfsState{visited, nextQueue, found}
    case False{}:
      visited2 : Map<&2, Bool> = Map.set(&2, Bool, visited, key, True{})
      +mcell : Maybe<&2, Hex.HexCell> = Hex.lookupCell(hexMap, key)
      found2 : BfsFound = updateBfsFound(found, mcell, effDir, myPlayer, turn, maxTurns)
      passable : Bool = Bool.pick(Bool, isFirstLayer, Hex.isWalkableCell(mcell), isBfsPassableCell(mcell))
      nextQueue2 : List<&2, BfsNode> = Bool.pick(
        List<&2, BfsNode>,
        passable,
        Con{BfsNode{nxt, effDir}, nextQueue},
        nextQueue)
      BfsState{visited2, nextQueue2, found2}

def bfsExpandWithGet(
  pair: Map<&2, Bool> & Bool,
  key: String,
  nxt: Hex.Coords,
  effDir: Hex.Direction,
  isFirstLayer: Bool,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  myPlayer: U32,
  turn: U32,
  maxTurns: U32,
  nq: List<&2, BfsNode>,
  fnd: BfsFound
) -> BfsState:
  (vis2, seen) = pair
  bfsExpandNeighbor(seen, vis2, key, nxt, effDir, isFirstLayer, hexMap, myPlayer, turn, maxTurns, nq, fnd)

def bfsStepOneDir(
  st: BfsState,
  +key: String,
  +nxt: Hex.Coords,
  +effDir: Hex.Direction,
  isFirstLayer: Bool,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  myPlayer: U32,
  turn: U32,
  maxTurns: U32
) -> BfsState:
  match st:
    case BfsState{vis, nq, fnd}:
      bfsExpandWithGet(Map.get(Bool, False{}, vis, key), key, nxt, effDir, isFirstLayer, hexMap, myPlayer, turn, maxTurns, nq, fnd)

def bfsStepDirs(
  dirs: List<&2, Hex.Direction>,
  +curCoords: Hex.Coords,
  +firstDir: Hex.Direction,
  +isFirstLayer: Bool,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +myPlayer: U32,
  +turn: U32,
  +maxTurns: U32,
  st: BfsState
) -> BfsState:
  match dirs:
    case Nil{}:
      st
    case Con{+d, rest}:
      +nxt : Hex.Coords = Hex.step(curCoords, d)
      +key : String = Hex.coordsShow(nxt)
      effDir : Hex.Direction = Bool.pick(Hex.Direction, isFirstLayer, d, firstDir)
      st2 : BfsState = bfsStepOneDir(st, key, nxt, effDir, isFirstLayer, hexMap, myPlayer, turn, maxTurns)
      bfsStepDirs(rest, curCoords, firstDir, isFirstLayer, hexMap, myPlayer, turn, maxTurns, st2)

def bfsLayer(
  queue: List<&2, BfsNode>,
  +isFirstLayer: Bool,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +myPlayer: U32,
  +turn: U32,
  +maxTurns: U32,
  st: BfsState
) -> BfsState:
  match queue:
    case Nil{}:
      st
    case Con{BfsNode{c, fd}, rest}:
      st2 : BfsState = bfsStepDirs(bfsAllDirs(), c, fd, isFirstLayer, hexMap, myPlayer, turn, maxTurns, st)
      bfsLayer(rest, isFirstLayer, hexMap, myPlayer, turn, maxTurns, st2)

def listReverseGo(xs: List<&2, BfsNode>, acc: List<&2, BfsNode>) -> List<&2, BfsNode>:
  match xs:
    case Nil{}:
      acc
    case Con{h, t}:
      listReverseGo(t, Con{h, acc})

def listReverse(xs: List<&2, BfsNode>) -> List<&2, BfsNode>:
  listReverseGo(xs, Nil{})

def isSomeDir(m: Maybe<&2, Hex.Direction>) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{x}:
      True{}

def bfsAllFound(f: BfsFound) -> Bool:
  match f:
    case BfsFound{ff, fh, fe}:
      Bool.and(isSomeDir(ff), Bool.and(isSomeDir(fh), isSomeDir(fe)))

def bfsNextLayerQueue(st: BfsState) -> List<&2, BfsNode>:
  match st:
    case BfsState{vis2, nqRev, fnd2}:
      listReverse(nqRev)

def bfsNextLayerVisited(st: BfsState) -> Map<&2, Bool>:
  match st:
    case BfsState{vis2, nqRev, fnd2}:
      vis2

def bfsNextLayerFound(st: BfsState) -> BfsFound:
  match st:
    case BfsState{vis2, nqRev, fnd2}:
      fnd2

def bfsRunLayers(
  fuel: Nat,
  queue: List<&2, BfsNode>,
  isFirstLayer: Bool,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +myPlayer: U32,
  +turn: U32,
  +maxTurns: U32,
  visited: Map<&2, Bool>,
  +found: BfsFound
) -> BfsFound:
  match fuel queue:
    case 0n _:
      found
    case _ Nil{}:
      found
    case 1n+p Con{h, t}:
      +st2 : BfsState = bfsLayer(Con{h, t}, isFirstLayer, hexMap, myPlayer, turn, maxTurns, BfsState{visited, Nil{}, found})
      Bool.pick(
        BfsFound,
        bfsAllFound(found),
        found,
        bfsRunLayers(p, bfsNextLayerQueue(st2), False{}, hexMap, myPlayer, turn, maxTurns, bfsNextLayerVisited(st2), bfsNextLayerFound(st2)))

def bfsHints(
  +beeCoords: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +myPlayer: U32,
  +turn: U32,
  +maxTurns: U32
) -> BfsFound:
  vis0 : Map<&2, Bool> = Map.set(&2, Bool, Map.new(&2, Bool), Hex.coordsShow(beeCoords), True{})
  bfsRunLayers(6n, [BfsNode{beeCoords, Hex.DirE{}}], True{}, hexMap, myPlayer, turn, maxTurns, vis0, BfsFound{None{}, None{}, None{}})

# ============================================================================
# Direction Hint Q10 Encoding (BFS first-step with straight-line fallback)
# ============================================================================

def dirHintComponent(sm: Bool & Nat, denom: U32) -> Policy.I32:
  (isNeg, mag) = sm
  clampQ10(isNeg, U32.div(U32.mul(U32.from_nat(mag), 1024), denom))

def dirHintPair(isZero: Bool, bRow: Hex.Int, bCol: Hex.Int, tRow: Hex.Int, tCol: Hex.Int, +distU: U32, tail: List<&2, Policy.I32>) -> List<&2, Policy.I32>:
  match isZero:
    case True{}:
      Con{Policy.i32Zero(), Con{Policy.i32Zero(), tail}}
    case False{}:
      hRow : Policy.I32 = dirHintComponent(Hex.intDiffSignMag(tRow, bRow), distU)
      hCol : Policy.I32 = dirHintComponent(Hex.intDiffSignMag(tCol, bCol), U32.mul(2, distU))
      Con{hRow, Con{hCol, tail}}

def dirHintCoords(dist: Nat, beeCoords: Hex.Coords, tCoords: Hex.Coords, tail: List<&2, Policy.I32>) -> List<&2, Policy.I32>:
  match beeCoords tCoords:
    case Hex.Coords{bRow, bCol} Hex.Coords{tRow, tCol}:
      +distU : U32 = U32.from_nat(dist)
      dirHintPair(U32.is_zero(distU), bRow, bCol, tRow, tCol, distU, tail)

def dirHintFor(target: Nearest, beeCoords: Hex.Coords, tail: List<&2, Policy.I32>) -> List<&2, Policy.I32>:
  match target:
    case NoTarget{}:
      Con{Policy.i32Zero(), Con{Policy.i32Zero(), tail}}
    case FoundTarget{dist, tCoords}:
      dirHintCoords(dist, beeCoords, tCoords, tail)

def dirHintAwayFor(target: Nearest, beeCoords: Hex.Coords, tail: List<&2, Policy.I32>) -> List<&2, Policy.I32>:
  match target:
    case NoTarget{}:
      Con{Policy.i32Zero(), Con{Policy.i32Zero(), tail}}
    case FoundTarget{dist, hCoords}:
      dirHintCoords(dist, hCoords, beeCoords, tail)

def bfsDirHint(
  bfsDir: Maybe<&2, Hex.Direction>,
  fallback: Nearest,
  +beeCoords: Hex.Coords,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  match bfsDir:
    case Some{d}:
      dirHintCoords(1n, beeCoords, Hex.step(beeCoords, d), tail)
    case None{}:
      dirHintFor(fallback, beeCoords, tail)

def isStandingOnField(mcell: Maybe<&2, Hex.HexCell>, turn: U32, maxTurns: U32) -> Bool:
  match mcell:
    case None{}:
      False{}
    case Some{cell}:
      isFieldTarget(cell, turn, maxTurns)

def fieldFallbackMem(
  memField: Nearest,
  nhGlobal: Nearest,
  beeCoords: Hex.Coords,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  match memField:
    case FoundTarget{dist, tCoords}:
      dirHintCoords(dist, beeCoords, tCoords, tail)
    case NoTarget{}:
      dirHintAwayFor(nhGlobal, beeCoords, tail)

def fieldFallbackHint(
  fallback: Nearest,
  memField: Nearest,
  nhGlobal: Nearest,
  beeCoords: Hex.Coords,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  match fallback:
    case FoundTarget{dist, tCoords}:
      dirHintCoords(dist, beeCoords, tCoords, tail)
    case NoTarget{}:
      fieldFallbackMem(memField, nhGlobal, beeCoords, tail)

def fieldDirHint(
  onField: Bool,
  bfsDir: Maybe<&2, Hex.Direction>,
  fallback: Nearest,
  memField: Nearest,
  nhGlobal: Nearest,
  +beeCoords: Hex.Coords,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  match onField:
    case True{}:
      Con{Policy.i32Zero(), Con{Policy.i32Zero(), tail}}
    case False{}:
      match bfsDir:
        case Some{d}:
          dirHintCoords(1n, beeCoords, Hex.step(beeCoords, d), tail)
        case None{}:
          fieldFallbackHint(fallback, memField, nhGlobal, beeCoords, tail)

def hiveFallbackHint(
  fallback: Nearest,
  nhGlobal: Nearest,
  beeCoords: Hex.Coords,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  match fallback:
    case FoundTarget{dist, tCoords}:
      dirHintCoords(dist, beeCoords, tCoords, tail)
    case NoTarget{}:
      dirHintFor(nhGlobal, beeCoords, tail)

def hiveDirHint(
  bfsDir: Maybe<&2, Hex.Direction>,
  fallback: Nearest,
  nhGlobal: Nearest,
  +beeCoords: Hex.Coords,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  match bfsDir:
    case Some{d}:
      dirHintCoords(1n, beeCoords, Hex.step(beeCoords, d), tail)
    case None{}:
      hiveFallbackHint(fallback, nhGlobal, beeCoords, tail)

def dirHints(
  +beeCoords: Hex.Coords,
  onField: Bool,
  bf: BfsFound,
  na: NearestAll,
  memField: Nearest,
  +nhGlobal: Nearest,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  match bf na:
    case BfsFound{bfField, bfHive, bfEnemy} NearestAll{nf, nh, ne}:
      t3 : List<&2, Policy.I32> = bfsDirHint(bfEnemy, ne, beeCoords, tail)
      t2 : List<&2, Policy.I32> = hiveDirHint(bfHive, nh, nhGlobal, beeCoords, t3)
      fieldDirHint(onField, bfField, nf, memField, nhGlobal, beeCoords, t2)

# ============================================================================
# Extra Economy, Regrowth & Cluster Features [42..49]
# ============================================================================

def nearestDistU32(n: Nearest) -> U32:
  match n:
    case NoTarget{}:
      8
    case FoundTarget{d, tc}:
      U32.from_nat(d)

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

def isFarFromHives(hives: List<&2, Hex.HiveInfo>, +c: Hex.Coords) -> Bool:
  match hives:
    case Nil{}:
      True{}
    case Con{Hex.HiveInfo{hc, hcs}, rest}:
      Bool.and(Nat.is_gt(Hex.hexDistance(c, hc), 1n), isFarFromHives(rest, c))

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
      ok : Bool = Bool.and(Hex.cellHasFlowers(Hex.lookupCell(hexMap, Hex.coordsShow(nb))), isFarFromHives(myHives, nb))
      countAdjUncoveredFieldsGo(rest, hexMap, myHives, c, Bool.pick(U32, ok, U32.add(acc, 1), acc))

# ============================================================================
# Top-Level Feature Extraction (always returns 50 I32 elements)
# ============================================================================

def extractWithMem(state: Hex.FullGameState, fmem: FieldMem, bee: Hex.BeeInfo) -> List<&2, Policy.I32>:
  match state:
    case Hex.FullGameState{+turn, +maxTurns, beeCost, hiveCost, wallCost, +myPlayer, +myResources, +hexMap, cells, myBees, +myHives}:
      match bee:
        case Hex.BeeInfo{+c, +coordStr, hasFlower}:
          +curCell : Maybe<&2, Hex.HexCell> = Hex.lookupCell(hexMap, coordStr)
          +curFl : U32 = cellFlowersVal(curCell)
          +nhGlobal : Nearest = nearestHiveInList(myHives, c)
          f49 : Policy.I32 = Policy.i32Pos(U32.min(U32.mul(nearestDistU32(nhGlobal), 128), 1024))
          f48 : Policy.I32 = Policy.i32Pos(U32.min(U32.mul(U32.from_nat(List.length(&2, Hex.HiveInfo, myHives)), 170), 1024))
          f47 : Policy.I32 = Policy.i32Pos(U32.mul(countAdjUncoveredFieldsGo(bfsAllDirs(), hexMap, myHives, c, 0), 170))
          f46 : Policy.I32 = Policy.i32Pos(U32.mul(countAdjActiveFieldsGo(bfsAllDirs(), hexMap, c, 0), 170))
          f45 : Policy.I32 = Policy.i32Pos(U32.div(U32.mul(U32.mod(turn, 40), 1024), 40))
          f44 : Policy.I32 = boolToQ10(isCashoutMode(turn, maxTurns))
          f43 : Policy.I32 = boolToQ10(U32.is_eq(curFl, 1))
          f42 : Policy.I32 = normFlowers(curFl)
          extra : List<&2, Policy.I32> = Con{f42, Con{f43, Con{f44, Con{f45, Con{f46, Con{f47, Con{f48, Con{f49, Nil{}}}}}}}}}
          f40 : Policy.I32 = boolToQ10(U32.is_ge(myResources, wallCost))
          f41 : Policy.I32 = boolToQ10(U32.is_ge(myResources, hiveCost))
          afford : List<&2, Policy.I32> = Con{f40, Con{f41, extra}}
          onField : Bool = isStandingOnField(curCell, turn, maxTurns)
          bf : BfsFound = bfsHints(c, hexMap, myPlayer, turn, maxTurns)
          na : NearestAll = scanNearestGo(cells, c, myPlayer, turn, maxTurns, NearestAll{NoTarget{}, NoTarget{}, NoTarget{}})
          memF : Nearest = nearestMemField(fmem, c, turn, maxTurns)
          hints : List<&2, Policy.I32> = dirHints(c, onField, bf, na, memF, nhGlobal, afford)
          nSE : List<&2, Policy.I32> = neighborFeats(Hex.lookupNeighbor(hexMap, c, Hex.DirSE{}), myPlayer, hints)
          nSW : List<&2, Policy.I32> = neighborFeats(Hex.lookupNeighbor(hexMap, c, Hex.DirSW{}), myPlayer, nSE)
          nW  : List<&2, Policy.I32> = neighborFeats(Hex.lookupNeighbor(hexMap, c, Hex.DirW{}), myPlayer, nSW)
          nNW : List<&2, Policy.I32> = neighborFeats(Hex.lookupNeighbor(hexMap, c, Hex.DirNW{}), myPlayer, nW)
          nNE : List<&2, Policy.I32> = neighborFeats(Hex.lookupNeighbor(hexMap, c, Hex.DirNE{}), myPlayer, nNW)
          nE  : List<&2, Policy.I32> = neighborFeats(Hex.lookupNeighbor(hexMap, c, Hex.DirE{}), myPlayer, nNE)
          f3 : Policy.I32 = boolToQ10(Hex.hasAdjacentFriendlyHive(hexMap, c, myPlayer))
          f2 : Policy.I32 = normTurn(turn, maxTurns)
          f1 : Policy.I32 = normResources(myResources)
          f0 : Policy.I32 = boolToQ10(hasFlower)
          Con{f0, Con{f1, Con{f2, Con{f3, nE}}}}

def extract(state: Hex.FullGameState, bee: Hex.BeeInfo) -> List<&2, Policy.I32>:
  extractWithMem(state, emptyFieldMem(), bee)
