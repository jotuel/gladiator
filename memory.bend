import Base
import ./hex.bend as Hex

# ============================================================================
# Persistent World Memory & Regrowth Estimator (Pure & Verified)
# ============================================================================

type MemCell is Data:
  MemCell{
    coords: Hex.Coords,
    coordStr: String,
    terrain: Hex.Terrain,
    lastFlowers: U32,
    lastSeenTurn: U32,
    hasEnemyHive: Bool
  }

type WorldMem is Data:
  WorldMem{
    cells: Map<&2, Maybe<&2, MemCell>>,
    knownWalkable: List<&2, Hex.Coords>,
    knownFields: List<&2, Hex.Coords>,
    enemyHives: List<&2, Hex.Coords>
  }

def emptyWorldMem() -> WorldMem:
  WorldMem{Map.new(&2, Maybe<&2, MemCell>), Nil{}, Nil{}, Nil{}}

def lookupMemUnwrap(pair: Map<&2, Maybe<&2, MemCell>> & Maybe<&2, MemCell>) -> Maybe<&2, MemCell>:
  (m2, val) = pair
  val

def lookupMem(cells: Map<&2, Maybe<&2, MemCell>>, key: String) -> Maybe<&2, MemCell>:
  lookupMemUnwrap(Map.get(Maybe<&2, MemCell>, None{}, cells, key))

def lookupMemNeighbor(cells: Map<&2, Maybe<&2, MemCell>>, c: Hex.Coords, d: Hex.Direction) -> Maybe<&2, MemCell>:
  lookupMem(cells, Hex.coordsShow(Hex.step(c, d)))

def isMaybeNone(m: Maybe<&2, MemCell>) -> Bool:
  match m:
    case None{}:
      True{}
    case Some{x}:
      False{}

def prevHadEnemyHive(m: Maybe<&2, MemCell>) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{MemCell{coords, cs, terrain, lf, lst, eh}}:
      eh

def isFieldTerrain(t: Hex.Terrain) -> Bool:
  match t:
    case Hex.TerrainField{}:
      True{}
    case _:
      False{}

def isEnemyHiveEnt(k: Hex.EntityKind, entPlayer: U32, myPlayer: U32) -> Bool:
  match k:
    case Hex.EntHive{}:
      U32.is_ne(entPlayer, myPlayer)
    case _:
      False{}

def mergeOneCell(
  mem: WorldMem,
  cell: Hex.HexCell,
  turn: U32,
  myPlayer: U32
) -> WorldMem:
  match mem cell:
    case WorldMem{+cells, +kw, +kf, +eh} Hex.HexCell{+c, +cs, +terrain, flowers, entKind, entPlayer, hasFlower}:
      +prev : Maybe<&2, MemCell> = lookupMem(cells, cs)
      +isNew : Bool = isMaybeNone(prev)
      +nowEnemyHive : Bool = Bool.or(prevHadEnemyHive(prev), isEnemyHiveEnt(entKind, entPlayer, myPlayer))
      +newEnemyHive : Bool = Bool.and(nowEnemyHive, Bool.not(prevHadEnemyHive(prev)))
      mc : MemCell = MemCell{c, cs, terrain, flowers, turn, nowEnemyHive}
      cells2 : Map<&2, Maybe<&2, MemCell>> = Map.set(&2, Maybe<&2, MemCell>, cells, cs, Some{mc})
      kw2 : List<&2, Hex.Coords> = Bool.pick(
        List<&2, Hex.Coords>,
        Bool.and(isNew, Hex.isTerrainWalkable(terrain)),
        Con{c, kw},
        kw)
      kf2 : List<&2, Hex.Coords> = Bool.pick(
        List<&2, Hex.Coords>,
        Bool.and(isNew, isFieldTerrain(terrain)),
        Con{c, kf},
        kf)
      eh2 : List<&2, Hex.Coords> = Bool.pick(
        List<&2, Hex.Coords>,
        newEnemyHive,
        Con{c, eh},
        eh)
      WorldMem{cells2, kw2, kf2, eh2}

def mergeCells(
  visCells: List<&2, Hex.HexCell>,
  mem: WorldMem,
  +turn: U32,
  +myPlayer: U32
) -> WorldMem:
  match visCells:
    case Nil{}:
      mem
    case Con{cell, rest}:
      mergeCells(rest, mergeOneCell(mem, cell, turn, myPlayer), turn, myPlayer)

def updateWorldMem(mem: WorldMem, state: Hex.FullGameState) -> WorldMem:
  match state:
    case Hex.FullGameState{turn, maxTurns, beeCost, hiveCost, wallCost, myPlayer, myResources, hexMap, cells, myBees, myHives}:
      mergeCells(cells, mem, turn, myPlayer)

# ============================================================================
# Exact 40-Turn Regrowth Estimation & Sustainable Harvesting Policy
# ============================================================================

def regrowTicks(lastSeenTurn: U32, curTurn: U32) -> U32:
  +t0 : U32 = U32.div(lastSeenTurn, 40)
  +t1 : U32 = U32.div(curTurn, 40)
  Bool.pick(U32, U32.is_ge(t1, t0), U32.sub(t1, t0), 0)

def estFlowersNonZero(lastFlowers: U32, lastSeenTurn: U32, curTurn: U32) -> U32:
  U32.min(8, U32.add(lastFlowers, regrowTicks(lastSeenTurn, curTurn)))

def estFlowersOfCell(mc: MemCell, curTurn: U32) -> U32:
  match mc:
    case MemCell{coords, cs, terrain, +lastFlowers, lastSeenTurn, eh}:
      match terrain:
        case Hex.TerrainField{}:
          Bool.pick(U32, U32.is_zero(lastFlowers), 0, estFlowersNonZero(lastFlowers, lastSeenTurn, curTurn))
        case _:
          0

def estFlowersMaybe(m: Maybe<&2, MemCell>, curTurn: U32) -> U32:
  match m:
    case None{}:
      0
    case Some{mc}:
      estFlowersOfCell(mc, curTurn)

def estFlowersAt(cells: Map<&2, Maybe<&2, MemCell>>, key: String, curTurn: U32) -> U32:
  estFlowersMaybe(lookupMem(cells, key), curTurn)

# Endgame cashout: true when no more 40-turn regrowth ticks will occur before maxTurns.
def isCashoutMode(turn: U32, +maxTurns: U32) -> Bool:
  Bool.and(U32.is_gt(maxTurns, 0), U32.is_ge(U32.add(turn, 40), maxTurns))

# Minimum flowers to leave in a field so it keeps regrowing (1 normally, 0 in cashout).
def minKeepFlowers(turn: U32, maxTurns: U32) -> U32:
  Bool.pick(U32, isCashoutMode(turn, maxTurns), 0, 1)

# A field is harvestable iff its flowers strictly exceed minKeepFlowers.
def isHarvestable(flowers: U32, turn: U32, maxTurns: U32) -> Bool:
  U32.is_gt(flowers, minKeepFlowers(turn, maxTurns))

# ============================================================================
# Memory Walkability & Frontier Detection
# ============================================================================

def isMemCellPassable(mc: Maybe<&2, MemCell>) -> Bool:
  match mc:
    case None{}:
      False{}
    case Some{MemCell{coords, cs, terrain, lf, lst, hasEnemyHive}}:
      Bool.and(Hex.isTerrainWalkable(terrain), Bool.not(hasEnemyHive))

def isFrontierCell(+cells: Map<&2, Maybe<&2, MemCell>>, +c: Hex.Coords) -> Bool:
  Bool.or(isMaybeNone(lookupMemNeighbor(cells, c, Hex.DirE{})),
    Bool.or(isMaybeNone(lookupMemNeighbor(cells, c, Hex.DirNE{})),
      Bool.or(isMaybeNone(lookupMemNeighbor(cells, c, Hex.DirNW{})),
        Bool.or(isMaybeNone(lookupMemNeighbor(cells, c, Hex.DirW{})),
          Bool.or(isMaybeNone(lookupMemNeighbor(cells, c, Hex.DirSW{})),
            isMaybeNone(lookupMemNeighbor(cells, c, Hex.DirSE{})))))))
