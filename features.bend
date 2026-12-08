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

def enemyFlagQ10(
  cell: Maybe<&2, Hex.HexCell>,
  myPlayer: U32,
  nbHiveDist: U32
) -> Policy.I32:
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
        case Hex.EntWall{}:
          Bool.pick(
            Policy.I32,
            U32.is_ne(entPlayer, myPlayer),
            Bool.pick(Policy.I32, U32.is_le(nbHiveDist, 1), Policy.i32One(), Policy.i32Pos(768)),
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

def isFriendlyEmptyBeeCell(cell: Maybe<&2, Hex.HexCell>, myPlayer: U32) -> Bool:
  match cell:
    case None{}:
      False{}
    case Some{Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match entKind:
        case Hex.EntBee{}:
          Bool.and(U32.is_eq(entPlayer, myPlayer), Bool.not(hasFlower))
        case _:
          False{}

# ============================================================================
# Exact Cube Coordinates & Map Symmetry Inference (arena/mapgen.go)
# ============================================================================

type Cube is Data:
  Cube{x: Hex.Int, y: Hex.Int, z: Hex.Int}

def rotate60(c: Cube) -> Cube:
  match c:
    case Cube{x, y, z}:
      Cube{Hex.intNeg(z), Hex.intNeg(x), Hex.intNeg(y)}

def rotate120(c: Cube) -> Cube:
  match c:
    case Cube{x, y, z}:
      Cube{y, z, x}

def rotate180(c: Cube) -> Cube:
  match c:
    case Cube{x, y, z}:
      Cube{Hex.intNeg(x), Hex.intNeg(y), Hex.intNeg(z)}

def rotate240(c: Cube) -> Cube:
  match c:
    case Cube{x, y, z}:
      Cube{z, x, y}

def mirror4(c: Cube) -> Cube:
  match c:
    case Cube{x, y, z}:
      Cube{x, z, y}

def mirror4Other(c: Cube) -> Cube:
  match c:
    case Cube{x, y, z}:
      Cube{Hex.intNeg(x), Hex.intNeg(z), Hex.intNeg(y)}

def natMax(+a: Nat, +b: Nat) -> Nat:
  Bool.pick(Nat, Nat.is_ge(a, b), a, b)

def cubeMaxAbs(c: Cube) -> Nat:
  match c:
    case Cube{x, y, z}:
      natMax(Hex.intAbs(x), natMax(Hex.intAbs(y), Hex.intAbs(z)))

def coordsToCube(+r: U32, c: Hex.Coords) -> Cube:
  match c:
    case Hex.Coords{+row, col}:
      rInt : Hex.Int = Hex.Pos{U32.to_nat(r)}
      +z : Hex.Int = Hex.intSub(row, rInt)
      rPlusMod : Hex.Int = Hex.Pos{U32.to_nat(U32.add(r, U32.mod(r, 2)))}
      num : Hex.Int = Hex.intSub(Hex.intSub(col, row), rPlusMod)
      +x : Hex.Int = Hex.intDiv2(num)
      y : Hex.Int = Hex.intSub(Hex.intNeg(x), z)
      Cube{x, y, z}

def cubeToCoords(+r: U32, cb: Cube) -> Hex.Coords:
  match cb:
    case Cube{x, y, +z}:
      rInt : Hex.Int = Hex.Pos{U32.to_nat(r)}
      row : Hex.Int = Hex.intAdd(z, rInt)
      shift : Hex.Int = Hex.Pos{U32.to_nat(U32.add(U32.mul(2, r), U32.mod(r, 2)))}
      col : Hex.Int = Hex.intAdd(Hex.intAdd(Hex.intMul2(x), z), shift)
      Hex.Coords{row, col}

def rMinFor(+numPlayers: U32) -> U32:
  Bool.pick(U32, U32.is_eq(numPlayers, 1), 6,
    Bool.pick(U32, U32.is_eq(numPlayers, 2), 8,
      Bool.pick(U32, U32.is_eq(numPlayers, 3), 10,
        Bool.pick(U32, U32.is_eq(numPlayers, 4), 11,
          Bool.pick(U32, U32.is_eq(numPlayers, 6), 12, 0)))))

def symmetryImages(+numPlayers: U32, +cb: Cube) -> List<&2, Cube>:
  Bool.pick(List<&2, Cube>, U32.is_eq(numPlayers, 2), [rotate180(cb)],
    Bool.pick(List<&2, Cube>, U32.is_eq(numPlayers, 3), [rotate120(cb), rotate240(cb)],
      Bool.pick(List<&2, Cube>, U32.is_eq(numPlayers, 4), [mirror4(cb), rotate180(cb), mirror4Other(cb)],
        Bool.pick(List<&2, Cube>, U32.is_eq(numPlayers, 6),
          [rotate60(cb), rotate120(cb), rotate180(cb), rotate240(cb), rotate60(rotate240(cb))],
          Nil{}))))

# ============================================================================
# Persistent World Memory (Walkable Terrain + Flower Fields + Symmetry Lock)
# ============================================================================

type MemCell is Data:
  MemCell{
    coords: Hex.Coords,
    terrain: Hex.Terrain,
    lastFlowers: U32,
    lastSeenTurn: U32,
    hasEnemyHive: Bool,
    observed: Bool
  }

type CandR is Data:
  CandR{c0: Bool, c1: Bool, c2: Bool}

type FieldMem is Data:
  FieldMem{
    cells: Map<&2, Maybe<&2, MemCell>>,
    walkables: List<&2, Hex.Coords>,
    fields: List<&2, Hex.Coords>,
    lockedRadius: Maybe<&2, U32>,
    candR: CandR,
    enemyHives: List<&2, Hex.Coords>,
    homeHive: Maybe<&2, Hex.Coords>
  }

def emptyFieldMem() -> FieldMem:
  FieldMem{
    Map.new(&2, Maybe<&2, MemCell>),
    Nil{},
    Nil{},
    None{},
    CandR{True{}, True{}, True{}},
    Nil{},
    None{}
  }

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
    case Some{MemCell{c, t, lf, lst, eh, obs}}:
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

def isRockTerrain(t: Hex.Terrain) -> Bool:
  match t:
    case Hex.TerrainRock{}:
      True{}
    case _:
      False{}

def coordsKeyInList(+k: String, xs: List<&2, Hex.Coords>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{h, t}:
      Bool.or(String.eq(k, Hex.coordsShow(h)), coordsKeyInList(k, t))

def addCoordsUnique(+c: Hex.Coords, +xs: List<&2, Hex.Coords>) -> List<&2, Hex.Coords>:
  Bool.pick(List<&2, Hex.Coords>, coordsKeyInList(Hex.coordsShow(c), xs), xs, Con{c, xs})

def firstHiveCoord(hives: List<&2, Hex.HiveInfo>) -> Maybe<&2, Hex.Coords>:
  match hives:
    case Nil{}:
      None{}
    case Con{Hex.HiveInfo{c, cs}, rest}:
      Some{c}

def ensureHomeHive(cur: Maybe<&2, Hex.Coords>, myHives: List<&2, Hex.HiveInfo>) -> Maybe<&2, Hex.Coords>:
  match cur:
    case Some{c}:
      Some{c}
    case None{}:
      firstHiveCoord(myHives)

def isHexCellNone(m: Maybe<&2, Hex.HexCell>) -> Bool:
  match m:
    case None{}:
      True{}
    case Some{x}:
      False{}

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

def keepCandIn(ok: Bool, +r: U32, c: Hex.Coords) -> Bool:
  Bool.and(ok, Nat.is_le(cubeMaxAbs(coordsToCube(r, c)), U32.to_nat(r)))

def keepCandOut(ok: Bool, +r: U32, nb: Hex.Coords) -> Bool:
  Bool.and(ok, Nat.is_gt(cubeMaxAbs(coordsToCube(r, nb)), U32.to_nat(r)))

def filterCandOutStep(
  missing: Bool,
  +nb: Hex.Coords,
  +r0: U32,
  cand: CandR
) -> CandR:
  match missing cand:
    case False{} x:
      x
    case True{} CandR{c0, c1, c2}:
      CandR{
        keepCandOut(c0, r0, nb),
        keepCandOut(c1, U32.add(r0, 1), nb),
        keepCandOut(c2, U32.add(r0, 2), nb)
      }

def filterCandOutDirs(
  dirs: List<&2, Hex.Direction>,
  +c: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +r0: U32,
  cand: CandR
) -> CandR:
  match dirs:
    case Nil{}:
      cand
    case Con{d, rest}:
      +nb : Hex.Coords = Hex.step(c, d)
      missing : Bool = isHexCellNone(Hex.lookupCell(hexMap, Hex.coordsShow(nb)))
      cand2 : CandR = filterCandOutStep(missing, nb, r0, cand)
      filterCandOutDirs(rest, c, hexMap, r0, cand2)

def filterCandInStep(cand: CandR, +r0: U32, +c: Hex.Coords) -> CandR:
  match cand:
    case CandR{c0, c1, c2}:
      CandR{
        keepCandIn(c0, r0, c),
        keepCandIn(c1, U32.add(r0, 1), c),
        keepCandIn(c2, U32.add(r0, 2), c)
      }

def filterCandCells(
  cells: List<&2, Hex.HexCell>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +myBees: List<&2, Hex.BeeInfo>,
  +myHives: List<&2, Hex.HiveInfo>,
  +r0: U32,
  cand: CandR
) -> CandR:
  match cells:
    case Nil{}:
      cand
    case Con{Hex.HexCell{+c, cs, t, fl, ek, ep, hf}, rest}:
      +cand1 : CandR = filterCandInStep(cand, r0, c)
      near : Bool = Bool.or(isNearOwnBees(myBees, c), isNearOwnHives(myHives, c))
      cand2 : CandR = Bool.pick(CandR, near, filterCandOutDirs(allDirs(), c, hexMap, r0, cand1), cand1)
      filterCandCells(rest, hexMap, myBees, myHives, r0, cand2)

def lockFromCandR(cand: CandR, +r0: U32) -> Maybe<&2, U32>:
  match cand:
    case CandR{True{}, False{}, False{}}:
      Some{r0}
    case CandR{False{}, True{}, False{}}:
      Some{U32.add(r0, 1)}
    case CandR{False{}, False{}, True{}}:
      Some{U32.add(r0, 2)}
    case _:
      None{}

def updateOneMemCell(mem: FieldMem, cell: Hex.HexCell, turn: U32, myPlayer: U32) -> FieldMem:
  match mem cell:
    case FieldMem{+cm, +ws, +fs, lr, cand, +ehList, hh} Hex.HexCell{+c, +cs, +terrain, flowers, +entKind, +entPlayer, hasFlower}:
      +prev : Maybe<&2, MemCell> = lookupMem(cm, cs)
      +isNew : Bool = isMemNone(prev)
      +isEH : Bool = isEnemyHiveEnt(entKind, entPlayer, myPlayer)
      eh : Bool = Bool.or(prevEnemyHive(prev), isEH)
      cm2 : Map<&2, Maybe<&2, MemCell>> = Map.set(&2, Maybe<&2, MemCell>, cm, cs, Some{MemCell{c, terrain, flowers, turn, eh, True{}}})
      ws2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, Bool.and(isNew, Hex.isTerrainWalkable(terrain)), Con{c, ws}, ws)
      fs2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, Bool.and(isNew, isFieldTerrain(terrain)), Con{c, fs}, fs)
      ehList2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, isEH, addCoordsUnique(c, ehList), ehList)
      FieldMem{cm2, ws2, fs2, lr, cand, ehList2, hh}

def updateFieldMemGo(cells: List<&2, Hex.HexCell>, mem: FieldMem, +turn: U32, +myPlayer: U32) -> FieldMem:
  match cells:
    case Nil{}:
      mem
    case Con{cell, rest}:
      updateFieldMemGo(rest, updateOneMemCell(mem, cell, turn, myPlayer), turn, myPlayer)

def setEnemyHiveMemCell(
  prev: Maybe<&2, MemCell>,
  cm: Map<&2, Maybe<&2, MemCell>>,
  sc: Hex.Coords,
  sk: String
) -> Map<&2, Maybe<&2, MemCell>>:
  match prev:
    case None{}:
      Map.set(&2, Maybe<&2, MemCell>, cm, sk, Some{MemCell{sc, Hex.TerrainEmpty{}, 0, 0, True{}, False{}}})
    case Some{MemCell{c0, t0, lf0, lst0, eh0, obs0}}:
      Map.set(&2, Maybe<&2, MemCell>, cm, sk, Some{MemCell{c0, t0, lf0, lst0, True{}, obs0}})

def stampOneEnemyHive(mem: FieldMem, +sc: Hex.Coords) -> FieldMem:
  match mem:
    case FieldMem{+cm, ws, fs, lr, cand, ehList, hh}:
      +sk : String = Hex.coordsShow(sc)
      ehList2 : List<&2, Hex.Coords> = addCoordsUnique(sc, ehList)
      cm2 : Map<&2, Maybe<&2, MemCell>> = setEnemyHiveMemCell(lookupMem(cm, sk), cm, sc, sk)
      FieldMem{cm2, ws, fs, lr, cand, ehList2, hh}

def stampEnemyHiveCubes(imgs: List<&2, Cube>, mem: FieldMem, +r: U32) -> FieldMem:
  match imgs:
    case Nil{}:
      mem
    case Con{cb, rest}:
      stampEnemyHiveCubes(rest, stampOneEnemyHive(mem, cubeToCoords(r, cb)), r)

def stampHomeHiveSym(mem: FieldMem, +r: U32, +numPlayers: U32, mhh: Maybe<&2, Hex.Coords>) -> FieldMem:
  match mhh:
    case None{}:
      mem
    case Some{hh}:
      stampEnemyHiveCubes(symmetryImages(numPlayers, coordsToCube(r, hh)), mem, r)

def stampOneStaticStep(
  isEmpty: Bool,
  cm: Map<&2, Maybe<&2, MemCell>>,
  +ws: List<&2, Hex.Coords>,
  +fs: List<&2, Hex.Coords>,
  lr: Maybe<&2, U32>,
  cand: CandR,
  ehList: List<&2, Hex.Coords>,
  hh: Maybe<&2, Hex.Coords>,
  +sc: Hex.Coords,
  sk: String,
  +terrain: Hex.Terrain
) -> FieldMem:
  match isEmpty:
    case False{}:
      FieldMem{cm, ws, fs, lr, cand, ehList, hh}
    case True{}:
      +isFld : Bool = isFieldTerrain(terrain)
      fl : U32 = Bool.pick(U32, isFld, 8, 0)
      cm2 : Map<&2, Maybe<&2, MemCell>> = Map.set(&2, Maybe<&2, MemCell>, cm, sk, Some{MemCell{sc, terrain, fl, 0, False{}, False{}}})
      ws2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, isFld, Con{sc, ws}, ws)
      fs2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, isFld, Con{sc, fs}, fs)
      FieldMem{cm2, ws2, fs2, lr, cand, ehList, hh}

def stampOneStatic(mem: FieldMem, +sc: Hex.Coords, +terrain: Hex.Terrain) -> FieldMem:
  match mem:
    case FieldMem{+cm, ws, fs, lr, cand, ehList, hh}:
      +sk : String = Hex.coordsShow(sc)
      stampOneStaticStep(isMemNone(lookupMem(cm, sk)), cm, ws, fs, lr, cand, ehList, hh, sc, sk, terrain)

def stampStaticCubes(imgs: List<&2, Cube>, mem: FieldMem, +r: U32, +terrain: Hex.Terrain) -> FieldMem:
  match imgs:
    case Nil{}:
      mem
    case Con{cb, rest}:
      stampStaticCubes(rest, stampOneStatic(mem, cubeToCoords(r, cb), terrain), r, terrain)

def stampCellSymStep(
  isStatic: Bool,
  mem: FieldMem,
  +r: U32,
  numPlayers: U32,
  c: Hex.Coords,
  terrain: Hex.Terrain
) -> FieldMem:
  match isStatic:
    case False{}:
      mem
    case True{}:
      stampStaticCubes(symmetryImages(numPlayers, coordsToCube(r, c)), mem, r, terrain)

def stampCellsSym(cells: List<&2, Hex.HexCell>, mem: FieldMem, +r: U32, +numPlayers: U32) -> FieldMem:
  match cells:
    case Nil{}:
      mem
    case Con{Hex.HexCell{c, cs, +terrain, fl, ek, ep, hf}, rest}:
      static : Bool = Bool.or(isRockTerrain(terrain), isFieldTerrain(terrain))
      mem2 : FieldMem = stampCellSymStep(static, mem, r, numPlayers, c, terrain)
      stampCellsSym(rest, mem2, r, numPlayers)

def stampFieldsSym(flds: List<&2, Hex.Coords>, mem: FieldMem, +r: U32, +numPlayers: U32) -> FieldMem:
  match flds:
    case Nil{}:
      mem
    case Con{c, rest}:
      mem2 : FieldMem = stampStaticCubes(symmetryImages(numPlayers, coordsToCube(r, c)), mem, r, Hex.TerrainField{})
      stampFieldsSym(rest, mem2, r, numPlayers)

def applySymmetryAfterLock(
  lr2: Maybe<&2, U32>,
  mem1: FieldMem,
  +numPlayers: U32,
  hh2: Maybe<&2, Hex.Coords>,
  fs: List<&2, Hex.Coords>,
  cells: List<&2, Hex.HexCell>
) -> FieldMem:
  match lr2:
    case None{}:
      mem1
    case Some{+r}:
      mem2 : FieldMem = stampHomeHiveSym(mem1, r, numPlayers, hh2)
      mem3 : FieldMem = stampFieldsSym(fs, mem2, r, numPlayers)
      stampCellsSym(cells, mem3, r, numPlayers)

def applySymmetryUnlocked(
  r0Zero: Bool,
  cm: Map<&2, Maybe<&2, MemCell>>,
  ws: List<&2, Hex.Coords>,
  +fs: List<&2, Hex.Coords>,
  cand: CandR,
  ehList: List<&2, Hex.Coords>,
  +hh2: Maybe<&2, Hex.Coords>,
  +r0: U32,
  +numPlayers: U32,
  +cells: List<&2, Hex.HexCell>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  myBees: List<&2, Hex.BeeInfo>,
  myHives: List<&2, Hex.HiveInfo>
) -> FieldMem:
  match r0Zero:
    case True{}:
      FieldMem{cm, ws, fs, None{}, cand, ehList, hh2}
    case False{}:
      +cand2 : CandR = filterCandCells(cells, hexMap, myBees, myHives, r0, cand)
      +lr2 : Maybe<&2, U32> = lockFromCandR(cand2, r0)
      mem1 : FieldMem = FieldMem{cm, ws, fs, lr2, cand2, ehList, hh2}
      applySymmetryAfterLock(lr2, mem1, numPlayers, hh2, fs, cells)

def applySymmetryUpdate(
  mem: FieldMem,
  +numPlayers: U32,
  +cells: List<&2, Hex.HexCell>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +myBees: List<&2, Hex.BeeInfo>,
  +myHives: List<&2, Hex.HiveInfo>
) -> FieldMem:
  match mem:
    case FieldMem{cm, ws, +fs, lr, cand, ehList, hh}:
      match lr:
        case Some{+r}:
          +hh2 : Maybe<&2, Hex.Coords> = ensureHomeHive(hh, myHives)
          mem1 : FieldMem = FieldMem{cm, ws, fs, Some{r}, cand, ehList, hh2}
          mem2 : FieldMem = stampHomeHiveSym(mem1, r, numPlayers, hh2)
          stampCellsSym(cells, mem2, r, numPlayers)
        case None{}:
          +hh2 : Maybe<&2, Hex.Coords> = ensureHomeHive(hh, myHives)
          +r0 : U32 = rMinFor(numPlayers)
          applySymmetryUnlocked(U32.is_zero(r0), cm, ws, fs, cand, ehList, hh2, r0, numPlayers, cells, hexMap, myBees, myHives)

def updateFieldMem(mem: FieldMem, state: Hex.FullGameState) -> FieldMem:
  match state:
    case Hex.FullGameState{turn, maxTurns, beeCost, hiveCost, wallCost, numPlayers, myPlayer, myResources, hexMap, +cells, myBees, myHives}:
      mem1 : FieldMem = updateFieldMemGo(cells, mem, turn, myPlayer)
      applySymmetryUpdate(mem1, numPlayers, cells, hexMap, myBees, myHives)

def regrowEst(+lastFlowers: U32, lastSeenTurn: U32, curTurn: U32) -> U32:
  +t0 : U32 = U32.div(lastSeenTurn, 40)
  +t1 : U32 = U32.div(curTurn, 40)
  ticks : U32 = Bool.pick(U32, U32.is_ge(t1, t0), U32.sub(t1, t0), 0)
  Bool.pick(U32, U32.is_zero(lastFlowers), 0, U32.min(8, U32.add(lastFlowers, ticks)))

def memEstFlowers(m: Maybe<&2, MemCell>, curTurn: U32) -> U32:
  match m:
    case None{}:
      0
    case Some{MemCell{c, t, lf, lst, eh, obs}}:
      match t:
        case Hex.TerrainField{}:
          regrowEst(lf, lst, curTurn)
        case _:
          0

def isMemPassable(m: Maybe<&2, MemCell>) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{MemCell{c, t, lf, lst, eh, obs}}:
      Bool.and(Hex.isTerrainWalkable(t), Bool.not(eh))

def isCellPassable(mcell: Maybe<&2, Hex.HexCell>, mmem: Maybe<&2, MemCell>) -> Bool:
  match mcell:
    case Some{Hex.HexCell{c, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match entKind:
        case Hex.EntHive{}:
          False{}
        case _:
          Hex.isTerrainWalkable(terrain)
    case None{}:
      isMemPassable(mmem)

def isCellPassableNoBee(mcell: Maybe<&2, Hex.HexCell>, mmem: Maybe<&2, MemCell>) -> Bool:
  match mcell:
    case Some{Hex.HexCell{c, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match entKind:
        case Hex.EntHive{}:
          False{}
        case Hex.EntBee{}:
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
    distHiveSite: Map<&2, U32>,
    distEnemy: Map<&2, U32>,
    assignedFields: Map<&2, Maybe<&2, Hex.Coords>>,
    enemyHives: List<&2, Hex.Coords>,
    numHarvestableFields: U32,
    hasUncoveredHiveSite: Bool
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
  blockEnemy: Bool,
  myPlayer: U32,
  nextQ: List<&2, Hex.Coords>
) -> MultiBfsState:
  match already:
    case True{}:
      MultiBfsState{dists, nextQ}
    case False{}:
      +mc : Maybe<&2, Hex.HexCell> = Hex.lookupCell(hexMap, key)
      +mm : Maybe<&2, MemCell> = lookupMem(memCells, key)
      passable : Bool = Bool.pick(Bool, blockEnemy, isCellPassableNoBee(mc, mm), isCellPassable(mc, mm))
      bfsExpandPassable(passable, dists, key, nxt, nextDepth, nextQ)

def bfsExpandWithGet(
  pair: Map<&2, U32> & U32,
  key: String,
  nxt: Hex.Coords,
  nextDepth: U32,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  memCells: Map<&2, Maybe<&2, MemCell>>,
  blockEnemy: Bool,
  myPlayer: U32,
  nextQ: List<&2, Hex.Coords>
) -> MultiBfsState:
  (dists2, prev) = pair
  bfsExpandOne(U32.is_lt(prev, 999), dists2, key, nxt, nextDepth, hexMap, memCells, blockEnemy, myPlayer, nextQ)

def bfsStepOneDir(
  st: MultiBfsState,
  +key: String,
  +nxt: Hex.Coords,
  +nextDepth: U32,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  +blockEnemy: Bool,
  +myPlayer: U32
) -> MultiBfsState:
  match st:
    case MultiBfsState{dists, nq}:
      bfsExpandWithGet(Map.get(U32, 999, dists, key), key, nxt, nextDepth, hexMap, memCells, blockEnemy, myPlayer, nq)

def bfsStepDirs(
  dirs: List<&2, Hex.Direction>,
  +cur: Hex.Coords,
  +nextDepth: U32,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  +blockEnemy: Bool,
  +myPlayer: U32,
  st: MultiBfsState
) -> MultiBfsState:
  match dirs:
    case Nil{}:
      st
    case Con{d, rest}:
      +nxt : Hex.Coords = Hex.step(cur, d)
      +key : String = Hex.coordsShow(nxt)
      st2 : MultiBfsState = bfsStepOneDir(st, key, nxt, nextDepth, hexMap, memCells, blockEnemy, myPlayer)
      bfsStepDirs(rest, cur, nextDepth, hexMap, memCells, blockEnemy, myPlayer, st2)

def bfsLayer(
  q: List<&2, Hex.Coords>,
  +nextDepth: U32,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, MemCell>>,
  +blockEnemy: Bool,
  +myPlayer: U32,
  st: MultiBfsState
) -> MultiBfsState:
  match q:
    case Nil{}:
      st
    case Con{c, rest}:
      st2 : MultiBfsState = bfsStepDirs(allDirs(), c, nextDepth, hexMap, memCells, blockEnemy, myPlayer, st)
      bfsLayer(rest, nextDepth, hexMap, memCells, blockEnemy, myPlayer, st2)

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
  +blockEnemy: Bool,
  +myPlayer: U32,
  dists: Map<&2, U32>
) -> Map<&2, U32>:
  match fuel q:
    case 0n _:
      dists
    case _ Nil{}:
      dists
    case 1n+p Con{h, t}:
      +st2 : MultiBfsState = bfsLayer(Con{h, t}, U32.add(depth, 1), hexMap, memCells, blockEnemy, myPlayer, MultiBfsState{dists, Nil{}})
      multiBfsRun(p, mbfsNextQ(st2), U32.add(depth, 1), hexMap, memCells, blockEnemy, myPlayer, mbfsDists(st2))

def seedDistsGo(
  srcs: List<&2, Hex.Coords>,
  dists: Map<&2, U32>
) -> Map<&2, U32>:
  match srcs:
    case Nil{}:
      dists
    case Con{c, rest}:
      seedDistsGo(rest, Map.set(&2, U32, dists, Hex.coordsShow(c), 0))

def runMultiBfsDepth(
  fuel: Nat,
  +srcs: List<&2, Hex.Coords>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  memCells: Map<&2, Maybe<&2, MemCell>>,
  blockEnemy: Bool,
  myPlayer: U32
) -> Map<&2, U32>:
  d0 : Map<&2, U32> = seedDistsGo(srcs, Map.new(&2, U32))
  multiBfsRun(fuel, srcs, 0, hexMap, memCells, blockEnemy, myPlayer, d0)

def runMultiBfs(
  srcs: List<&2, Hex.Coords>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  memCells: Map<&2, Maybe<&2, MemCell>>,
  blockEnemy: Bool,
  myPlayer: U32
) -> Map<&2, U32>:
  runMultiBfsDepth(22n, srcs, hexMap, memCells, blockEnemy, myPlayer)

def isEnemyBeeEnt(entKind: Hex.EntityKind, entPlayer: U32, myPlayer: U32) -> Bool:
  match entKind:
    case Hex.EntBee{}:
      Bool.not(U32.is_eq(entPlayer, myPlayer))
    case _:
      False{}

def enemyBeeSrcsGo(
  cells: List<&2, Hex.HexCell>,
  +myPlayer: U32,
  +carryingOnly: Bool,
  +acc: List<&2, Hex.Coords>
) -> List<&2, Hex.Coords>:
  match cells:
    case Nil{}:
      acc
    case Con{Hex.HexCell{c, cs, terrain, flowers, entKind, entPlayer, hasFlower}, rest}:
      isEB : Bool = isEnemyBeeEnt(entKind, entPlayer, myPlayer)
      ok : Bool = Bool.and(isEB, Bool.or(Bool.not(carryingOnly), hasFlower))
      acc2 : List<&2, Hex.Coords> = Bool.pick(List<&2, Hex.Coords>, ok, Con{c, acc}, acc)
      enemyBeeSrcsGo(rest, myPlayer, carryingOnly, acc2)

def pickEnemySrcs(
  carrySrcs: List<&2, Hex.Coords>,
  allSrcs: List<&2, Hex.Coords>,
  hiveSrcs: List<&2, Hex.Coords>
) -> List<&2, Hex.Coords>:
  match carrySrcs:
    case Con{h, t}:
      Con{h, t}
    case Nil{}:
      match allSrcs:
        case Con{h, t}:
          Con{h, t}
        case Nil{}:
          hiveSrcs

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

def pickFieldSrcsWithExpand(
  expandNow: Bool,
  hSiteSrcs: List<&2, Hex.Coords>,
  +fSrcs: List<&2, Hex.Coords>
) -> List<&2, Hex.Coords>:
  match expandNow hSiteSrcs:
    case True{} Con{h, t}:
      Con{h, t}
    case _ _:
      fSrcs

# ============================================================================
# Upgrade 1: Deterministic Greedy Per-Bee Field Claiming (O(B * F), 0 extra BFS)
# ============================================================================

def strLt(a: String, b: String) -> Bool:
  match a b:
    case SNil{} SNil{}:
      False{}
    case SNil{} SCon{c, r}:
      True{}
    case SCon{c, r} SNil{}:
      False{}
    case SCon{+ca, ra} SCon{+cb, rb}:
      +ua : U32 = Char.to_u32(ca)
      +ub : U32 = Char.to_u32(cb)
      Bool.pick(Bool, U32.is_lt(ua, ub), True{},
        Bool.pick(Bool, U32.is_gt(ua, ub), False{}, strLt(ra, rb)))

def strInList(+s: String, xs: List<&2, String>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{h, t}:
      Bool.or(String.eq(s, h), strInList(s, t))

type RankedBee is Data:
  RankedBee{bee: Hex.BeeInfo, dist: U32}

def rankedBeeBefore(a: RankedBee, b: RankedBee) -> Bool:
  match a b:
    case RankedBee{Hex.BeeInfo{c1, cs1, hf1}, +d1} RankedBee{Hex.BeeInfo{c2, cs2, hf2}, +d2}:
      Bool.pick(Bool, U32.is_lt(d1, d2), True{},
        Bool.pick(Bool, U32.is_gt(d1, d2), False{}, strLt(cs1, cs2)))

def insertRankedBee(+item: RankedBee, xs: List<&2, RankedBee>) -> List<&2, RankedBee>:
  match xs:
    case Nil{}:
      Con{item, Nil{}}
    case Con{+h, +t}:
      Bool.pick(
        List<&2, RankedBee>,
        rankedBeeBefore(item, h),
        Con{item, Con{h, t}},
        Con{h, insertRankedBee(item, t)})

def sortEmptyBees(bees: List<&2, Hex.BeeInfo>, +dField: Map<&2, U32>) -> List<&2, RankedBee>:
  match bees:
    case Nil{}:
      Nil{}
    case Con{Hex.BeeInfo{c, +cs, hasFlower}, rest}:
      match hasFlower:
        case True{}:
          sortEmptyBees(rest, dField)
        case False{}:
          insertRankedBee(RankedBee{Hex.BeeInfo{c, cs, False{}}, lookupDist(dField, cs)}, sortEmptyBees(rest, dField))

def pickBestUnclaimedGo(
  fSrcs: List<&2, Hex.Coords>,
  +bc: Hex.Coords,
  +claimed: List<&2, String>,
  +bestDist: Nat,
  +bestCoord: Maybe<&2, Hex.Coords>
) -> Maybe<&2, Hex.Coords>:
  match fSrcs:
    case Nil{}:
      bestCoord
    case Con{+f, rest}:
      +fk : String = Hex.coordsShow(f)
      +taken : Bool = strInList(fk, claimed)
      +d : Nat = Hex.hexDistance(bc, f)
      +better : Bool = Bool.and(Bool.not(taken), Nat.is_lt(d, bestDist))
      bd2 : Nat = Bool.pick(Nat, better, d, bestDist)
      bc2 : Maybe<&2, Hex.Coords> = Bool.pick(Maybe<&2, Hex.Coords>, better, Some{f}, bestCoord)
      pickBestUnclaimedGo(rest, bc, claimed, bd2, bc2)

type AssignAcc is Data:
  AssignAcc{claimed: List<&2, String>, assigned: Map<&2, Maybe<&2, Hex.Coords>>}

def assignFieldsOne(
  picked: Maybe<&2, Hex.Coords>,
  bcs: String,
  acc: AssignAcc
) -> AssignAcc:
  match picked acc:
    case None{} x:
      x
    case Some{+fStar} AssignAcc{claimed, assigned}:
      assigned2 : Map<&2, Maybe<&2, Hex.Coords>> = Map.set(&2, Maybe<&2, Hex.Coords>, assigned, bcs, Some{fStar})
      AssignAcc{Con{Hex.coordsShow(fStar), claimed}, assigned2}

def assignAccClaimed(acc: AssignAcc) -> List<&2, String>:
  match acc:
    case AssignAcc{cl, asg}:
      cl

def assignAccMap(acc: AssignAcc) -> Map<&2, Maybe<&2, Hex.Coords>>:
  match acc:
    case AssignAcc{cl, asg}:
      asg

def assignFieldsGo(
  rbees: List<&2, RankedBee>,
  +fSrcs: List<&2, Hex.Coords>,
  +acc: AssignAcc
) -> Map<&2, Maybe<&2, Hex.Coords>>:
  match rbees:
    case Nil{}:
      assignAccMap(acc)
    case Con{RankedBee{Hex.BeeInfo{bc, bcs, hf}, bd}, rest}:
      picked : Maybe<&2, Hex.Coords> = pickBestUnclaimedGo(fSrcs, bc, assignAccClaimed(acc), 999n, None{})
      assignFieldsGo(rest, fSrcs, assignFieldsOne(picked, bcs, acc))

def assignFields(
  myBees: List<&2, Hex.BeeInfo>,
  dField: Map<&2, U32>,
  fSrcs0: List<&2, Hex.Coords>
) -> Map<&2, Maybe<&2, Hex.Coords>>:
  assignFieldsGo(sortEmptyBees(myBees, dField), fSrcs0, AssignAcc{Nil{}, Map.new(&2, Maybe<&2, Hex.Coords>)})

def lookupAssignedUnwrap(pair: Map<&2, Maybe<&2, Hex.Coords>> & Maybe<&2, Hex.Coords>) -> Maybe<&2, Hex.Coords>:
  (m2, v) = pair
  v

def lookupAssigned(m: Map<&2, Maybe<&2, Hex.Coords>>, k: String) -> Maybe<&2, Hex.Coords>:
  lookupAssignedUnwrap(Map.get(Maybe<&2, Hex.Coords>, None{}, m, k))

def buildTurnMaps(state: Hex.FullGameState, mem: FieldMem) -> TurnMaps:
  match state mem:
    case Hex.FullGameState{+turn, +maxTurns, beeCost, hiveCost, wallCost, numPlayers, +myPlayer, myResources, +hexMap, +cells, myBees, +myHives} FieldMem{+memCells, +ws, fs, lr, cand, +enemyHives, hh}:
      hiveSrcs : List<&2, Hex.Coords> = hiveCoordsOf(myHives)
      dHive : Map<&2, U32> = runMultiBfs(hiveSrcs, hexMap, memCells, False{}, myPlayer)
      +fSrcs0 : List<&2, Hex.Coords> = harvestableFieldSrcsGo(fs, hexMap, memCells, myPlayer, turn, maxTurns, Nil{})
      fSrcs : List<&2, Hex.Coords> = fieldOrFrontierSrcs(fSrcs0, ws, memCells)
      +hSiteSrcs : List<&2, Hex.Coords> = hiveSiteSrcsGo(ws, memCells, myHives, turn, Nil{})
      +dField : Map<&2, U32> = runMultiBfs(fSrcs, hexMap, memCells, True{}, myPlayer)
      dHiveSite : Map<&2, U32> = runMultiBfs(hSiteSrcs, hexMap, memCells, True{}, myPlayer)
      eCarry : List<&2, Hex.Coords> = enemyBeeSrcsGo(cells, myPlayer, True{}, Nil{})
      eAll : List<&2, Hex.Coords> = enemyBeeSrcsGo(cells, myPlayer, False{}, Nil{})
      eSrcs : List<&2, Hex.Coords> = pickEnemySrcs(eCarry, eAll, enemyHives)
      dEnemy : Map<&2, U32> = runMultiBfsDepth(12n, eSrcs, hexMap, memCells, False{}, myPlayer)
      assigned : Map<&2, Maybe<&2, Hex.Coords>> = assignFields(myBees, dField, fSrcs0)
      numHarv : U32 = U32.from_nat(List.length(&2, Hex.Coords, fSrcs0))
      hasSite : Bool = Bool.not(isListEmptyCoords(hSiteSrcs))
      TurnMaps{dHive, dField, dHiveSite, dEnemy, assigned, enemyHives, numHarv, hasSite}

# ============================================================================
# Per-Bee 50-Feature Extraction (O(1) per Bee Using Shared TurnMaps!)
# ============================================================================

def minWalkableDistGo(
  dirs: List<&2, Hex.Direction>,
  +c: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +dmap: Map<&2, U32>,
  +best: U32
) -> U32:
  match dirs:
    case Nil{}:
      best
    case Con{d, rest}:
      +nbKey : String = Hex.coordsShow(Hex.step(c, d))
      +walk : Bool = Hex.isWalkableCell(Hex.lookupCell(hexMap, nbKey))
      +nd : U32 = Bool.pick(U32, walk, lookupDist(dmap, nbKey), 999)
      best2 : U32 = U32.min(best, nd)
      minWalkableDistGo(rest, c, hexMap, dmap, best2)

def minWalkableDist(
  c: Hex.Coords,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  dmap: Map<&2, U32>
) -> U32:
  minWalkableDistGo(allDirs(), c, hexMap, dmap, 999)

def isBestStep(
  walkable: Bool,
  nbKey: String,
  +bestDist: U32,
  dmap: Map<&2, U32>
) -> Bool:
  +nbDist : U32 = lookupDist(dmap, nbKey)
  Bool.and(walkable, Bool.and(U32.is_lt(bestDist, 999), U32.is_eq(nbDist, bestDist)))

def neighborFeats(
  +c: Hex.Coords,
  d: Hex.Direction,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +dField: Map<&2, U32>,
  +dHive: Map<&2, U32>,
  +bestFieldDist: U32,
  +curHiveDist: U32,
  +myPlayer: U32,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  +nbKey : String = Hex.coordsShow(Hex.step(c, d))
  +nb : Maybe<&2, Hex.HexCell> = Hex.lookupCell(hexMap, nbKey)
  +walk : Bool = Hex.isWalkableCell(nb)
  +nbHD : U32 = lookupDist(dHive, nbKey)
  f0 : Policy.I32 = boolToQ10(walk)
  f1 : Policy.I32 = normFlowers(cellFlowersVal(nb))
  f2 : Policy.I32 = boolToQ10(isBestStep(walk, nbKey, bestFieldDist, dField))
  f3 : Policy.I32 = boolToQ10(Bool.and(walk, Bool.and(U32.is_lt(nbHD, 999), U32.is_lt(nbHD, curHiveDist))))
  f4 : Policy.I32 = enemyFlagQ10(nb, myPlayer, nbHD)
  Con{f0, Con{f1, Con{f2, Con{f3, Con{f4, tail}}}}}

def hiveSiteStepFeats(
  +c: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +dHiveSite: Map<&2, U32>,
  +bestSiteDist: U32,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  +kSE : String = Hex.coordsShow(Hex.step(c, Hex.DirSE{}))
  +kSW : String = Hex.coordsShow(Hex.step(c, Hex.DirSW{}))
  +kW  : String = Hex.coordsShow(Hex.step(c, Hex.DirW{}))
  +kNW : String = Hex.coordsShow(Hex.step(c, Hex.DirNW{}))
  +kNE : String = Hex.coordsShow(Hex.step(c, Hex.DirNE{}))
  +kE  : String = Hex.coordsShow(Hex.step(c, Hex.DirE{}))
  sSE : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kSE)), kSE, bestSiteDist, dHiveSite))
  sSW : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kSW)), kSW, bestSiteDist, dHiveSite))
  sW  : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kW)),  kW,  bestSiteDist, dHiveSite))
  sNW : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kNW)), kNW, bestSiteDist, dHiveSite))
  sNE : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kNE)), kNE, bestSiteDist, dHiveSite))
  sE  : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kE)),  kE,  bestSiteDist, dHiveSite))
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

def isStepCloserEnemy(
  walkable: Bool,
  nbKey: String,
  +curDist: U32,
  dmap: Map<&2, U32>
) -> Bool:
  +nbDist : U32 = lookupDist(dmap, nbKey)
  Bool.and(walkable, Bool.and(U32.is_lt(nbDist, 999), U32.is_lt(nbDist, curDist)))

def enemyStepFeats(
  +c: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +dEnemy: Map<&2, U32>,
  +curEnemyDist: U32,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  +kSE : String = Hex.coordsShow(Hex.step(c, Hex.DirSE{}))
  +kSW : String = Hex.coordsShow(Hex.step(c, Hex.DirSW{}))
  +kW  : String = Hex.coordsShow(Hex.step(c, Hex.DirW{}))
  +kNW : String = Hex.coordsShow(Hex.step(c, Hex.DirNW{}))
  +kNE : String = Hex.coordsShow(Hex.step(c, Hex.DirNE{}))
  +kE  : String = Hex.coordsShow(Hex.step(c, Hex.DirE{}))
  sSE : Policy.I32 = boolToQ10(isStepCloserEnemy(Hex.isWalkableCell(Hex.lookupCell(hexMap, kSE)), kSE, curEnemyDist, dEnemy))
  sSW : Policy.I32 = boolToQ10(isStepCloserEnemy(Hex.isWalkableCell(Hex.lookupCell(hexMap, kSW)), kSW, curEnemyDist, dEnemy))
  sW  : Policy.I32 = boolToQ10(isStepCloserEnemy(Hex.isWalkableCell(Hex.lookupCell(hexMap, kW)),  kW,  curEnemyDist, dEnemy))
  sNW : Policy.I32 = boolToQ10(isStepCloserEnemy(Hex.isWalkableCell(Hex.lookupCell(hexMap, kNW)), kNW, curEnemyDist, dEnemy))
  sNE : Policy.I32 = boolToQ10(isStepCloserEnemy(Hex.isWalkableCell(Hex.lookupCell(hexMap, kNE)), kNE, curEnemyDist, dEnemy))
  sE  : Policy.I32 = boolToQ10(isStepCloserEnemy(Hex.isWalkableCell(Hex.lookupCell(hexMap, kE)),  kE,  curEnemyDist, dEnemy))
  Con{sE, Con{sNE, Con{sNW, Con{sW, Con{sSW, Con{sSE, tail}}}}}}

def normDist16(d: U32) -> Policy.I32:
  Policy.i32Pos(U32.min(U32.mul(U32.min(d, 16), 64), 1024))

# ============================================================================
# Phase-2 Move 37 New Features [58..71] & 10 Macro Features
# ============================================================================

def minHexDistU32Go(xs: List<&2, Hex.Coords>, +c: Hex.Coords, +best: U32) -> U32:
  match xs:
    case Nil{}:
      best
    case Con{h, t}:
      d : U32 = U32.from_nat(Hex.hexDistance(c, h))
      minHexDistU32Go(t, c, U32.min(best, d))

def minHexDistU32(c: Hex.Coords, xs: List<&2, Hex.Coords>) -> U32:
  minHexDistU32Go(xs, c, 999)

def countAdjFriendlyEmptyBeesGo(
  dirs: List<&2, Hex.Direction>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +c: Hex.Coords,
  +myPlayer: U32,
  +acc: U32
) -> U32:
  match dirs:
    case Nil{}:
      acc
    case Con{d, rest}:
      ok : Bool = isFriendlyEmptyBeeCell(Hex.lookupNeighbor(hexMap, c, d), myPlayer)
      countAdjFriendlyEmptyBeesGo(rest, hexMap, c, myPlayer, Bool.pick(U32, ok, U32.add(acc, 1), acc))

def isPinchBlocker(cell: Maybe<&2, Hex.HexCell>) -> Bool:
  match cell:
    case None{}:
      True{}
    case Some{Hex.HexCell{c, cs, terrain, fl, entKind, ep, hf}}:
      match terrain:
        case Hex.TerrainRock{}:
          True{}
        case _:
          match entKind:
            case Hex.EntWall{}:
              True{}
            case _:
              False{}

def isPinchChokepoint(+hexMap: Map<&2, Maybe<&2, Hex.HexCell>>, +nb: Hex.Coords) -> Bool:
  pEW : Bool = Bool.and(
    isPinchBlocker(Hex.lookupNeighbor(hexMap, nb, Hex.DirE{})),
    isPinchBlocker(Hex.lookupNeighbor(hexMap, nb, Hex.DirW{})))
  pNESW : Bool = Bool.and(
    isPinchBlocker(Hex.lookupNeighbor(hexMap, nb, Hex.DirNE{})),
    isPinchBlocker(Hex.lookupNeighbor(hexMap, nb, Hex.DirSW{})))
  pNWSE : Bool = Bool.and(
    isPinchBlocker(Hex.lookupNeighbor(hexMap, nb, Hex.DirNW{})),
    isPinchBlocker(Hex.lookupNeighbor(hexMap, nb, Hex.DirSE{})))
  Bool.or(pEW, Bool.or(pNESW, pNWSE))

def isEnemyBeeCell(cell: Maybe<&2, Hex.HexCell>, myPlayer: U32) -> Bool:
  match cell:
    case None{}:
      False{}
    case Some{Hex.HexCell{c, cs, terrain, fl, entKind, entPlayer, hf}}:
      isEnemyBeeEnt(entKind, entPlayer, myPlayer)

def hasAdjacentEnemyBee(+hexMap: Map<&2, Maybe<&2, Hex.HexCell>>, +nb: Hex.Coords, +myPlayer: U32) -> Bool:
  Bool.or(isEnemyBeeCell(Hex.lookupNeighbor(hexMap, nb, Hex.DirE{}), myPlayer),
    Bool.or(isEnemyBeeCell(Hex.lookupNeighbor(hexMap, nb, Hex.DirNE{}), myPlayer),
      Bool.or(isEnemyBeeCell(Hex.lookupNeighbor(hexMap, nb, Hex.DirNW{}), myPlayer),
        Bool.or(isEnemyBeeCell(Hex.lookupNeighbor(hexMap, nb, Hex.DirW{}), myPlayer),
          Bool.or(isEnemyBeeCell(Hex.lookupNeighbor(hexMap, nb, Hex.DirSW{}), myPlayer),
            isEnemyBeeCell(Hex.lookupNeighbor(hexMap, nb, Hex.DirSE{}), myPlayer))))))

def wallTacticalOne(
  +c: Hex.Coords,
  d: Hex.Direction,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +dHive: Map<&2, U32>,
  +curHiveDist: U32,
  +myPlayer: U32,
  +enemyHives: List<&2, Hex.Coords>
) -> Policy.I32:
  +nb : Hex.Coords = Hex.step(c, d)
  +nbKey : String = Hex.coordsShow(nb)
  walk : Bool = Hex.isWalkableCell(Hex.lookupCell(hexMap, nbKey))
  nearOwn : Bool = Hex.hasAdjacentFriendlyHive(hexMap, nb, myPlayer)
  ok : Bool = Bool.and(walk, Bool.not(nearOwn))
  isBox : Bool = U32.is_eq(minHexDistU32(nb, enemyHives), 1)
  isPinch : Bool = isPinchChokepoint(hexMap, nb)
  isIntercept : Bool = Bool.and(
    hasAdjacentEnemyBee(hexMap, nb, myPlayer),
    U32.is_le(lookupDist(dHive, nbKey), curHiveDist))
  sig : Policy.I32 = Bool.pick(
    Policy.I32,
    isBox,
    Policy.i32One(),
    Bool.pick(
      Policy.I32,
      isPinch,
      Policy.i32Pos(768),
      Bool.pick(Policy.I32, isIntercept, Policy.i32Pos(512), Policy.i32Zero())))
  Bool.pick(Policy.I32, ok, sig, Policy.i32Zero())

def wallTacticalFeats(
  +c: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +dHive: Map<&2, U32>,
  +curHiveDist: U32,
  +myPlayer: U32,
  +enemyHives: List<&2, Hex.Coords>,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  wE  : Policy.I32 = wallTacticalOne(c, Hex.DirE{},  hexMap, dHive, curHiveDist, myPlayer, enemyHives)
  wNE : Policy.I32 = wallTacticalOne(c, Hex.DirNE{}, hexMap, dHive, curHiveDist, myPlayer, enemyHives)
  wNW : Policy.I32 = wallTacticalOne(c, Hex.DirNW{}, hexMap, dHive, curHiveDist, myPlayer, enemyHives)
  wW  : Policy.I32 = wallTacticalOne(c, Hex.DirW{},  hexMap, dHive, curHiveDist, myPlayer, enemyHives)
  wSW : Policy.I32 = wallTacticalOne(c, Hex.DirSW{}, hexMap, dHive, curHiveDist, myPlayer, enemyHives)
  wSE : Policy.I32 = wallTacticalOne(c, Hex.DirSE{}, hexMap, dHive, curHiveDist, myPlayer, enemyHives)
  Con{wE, Con{wNE, Con{wNW, Con{wW, Con{wSW, Con{wSE, tail}}}}}}

def carryingThreatFeat(hasFlower: Bool, +curEnemyDist: U32) -> Policy.I32:
  raw : U32 = Bool.pick(
    U32,
    U32.is_eq(curEnemyDist, 1),
    1024,
    Bool.pick(U32, U32.is_eq(curEnemyDist, 2), 512, 0))
  Policy.i32Pos(Bool.pick(U32, hasFlower, raw, 0))

def countFriendlyBeesR3Go(bees: List<&2, Hex.BeeInfo>, +c: Hex.Coords, +acc: U32) -> U32:
  match bees:
    case Nil{}:
      acc
    case Con{Hex.BeeInfo{bc, bcs, bhf}, rest}:
      ok : Bool = Nat.is_le(Hex.hexDistance(c, bc), 3n)
      countFriendlyBeesR3Go(rest, c, Bool.pick(U32, ok, U32.add(acc, 1), acc))

def countEnemyBeesR3Go(cells: List<&2, Hex.HexCell>, +c: Hex.Coords, +myPlayer: U32, +acc: U32) -> U32:
  match cells:
    case Nil{}:
      acc
    case Con{Hex.HexCell{hc, hcs, terrain, flowers, entKind, entPlayer, hasFlower}, rest}:
      ok : Bool = Bool.and(isEnemyBeeEnt(entKind, entPlayer, myPlayer), Nat.is_le(Hex.hexDistance(c, hc), 3n))
      countEnemyBeesR3Go(rest, c, myPlayer, Bool.pick(U32, ok, U32.add(acc, 1), acc))

def localBeeAdvFeat(+c: Hex.Coords, myBees: List<&2, Hex.BeeInfo>, cells: List<&2, Hex.HexCell>, myPlayer: U32) -> Policy.I32:
  +fCnt : U32 = countFriendlyBeesR3Go(myBees, c, 0)
  +eCnt : U32 = countEnemyBeesR3Go(cells, c, myPlayer, 0)
  +shifted : U32 = Bool.pick(U32, U32.is_ge(U32.add(fCnt, 4), eCnt), U32.sub(U32.add(fCnt, 4), eCnt), 0)
  clamped : U32 = U32.min(shifted, 8)
  Policy.i32Pos(U32.mul(clamped, 128))

def fallbackFieldStepFeats(
  +c: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +dField: Map<&2, U32>,
  +bestFieldDist: U32,
  tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  +kSE : String = Hex.coordsShow(Hex.step(c, Hex.DirSE{}))
  +kSW : String = Hex.coordsShow(Hex.step(c, Hex.DirSW{}))
  +kW  : String = Hex.coordsShow(Hex.step(c, Hex.DirW{}))
  +kNW : String = Hex.coordsShow(Hex.step(c, Hex.DirNW{}))
  +kNE : String = Hex.coordsShow(Hex.step(c, Hex.DirNE{}))
  +kE  : String = Hex.coordsShow(Hex.step(c, Hex.DirE{}))
  sSE : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kSE)), kSE, bestFieldDist, dField))
  sSW : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kSW)), kSW, bestFieldDist, dField))
  sW  : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kW)),  kW,  bestFieldDist, dField))
  sNW : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kNW)), kNW, bestFieldDist, dField))
  sNE : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kNE)), kNE, bestFieldDist, dField))
  sE  : Policy.I32 = boolToQ10(isBestStep(Hex.isWalkableCell(Hex.lookupCell(hexMap, kE)),  kE,  bestFieldDist, dField))
  Con{sE, Con{sNE, Con{sNW, Con{sW, Con{sSW, Con{sSE, tail}}}}}}

def isClaimedStep(
  +c: Hex.Coords,
  d: Hex.Direction,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +target: Hex.Coords,
  +curD: Nat
) -> Bool:
  +nb : Hex.Coords = Hex.step(c, d)
  walk : Bool = Hex.isWalkableCell(Hex.lookupCell(hexMap, Hex.coordsShow(nb)))
  Bool.and(walk, Nat.is_lt(Hex.hexDistance(nb, target), curD))

def claimedFieldStepFeats(
  mTarget: Maybe<&2, Hex.Coords>,
  +c: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +dField: Map<&2, U32>,
  +bestFieldDist: U32,
  +tail: List<&2, Policy.I32>
) -> List<&2, Policy.I32>:
  match mTarget:
    case None{}:
      fallbackFieldStepFeats(c, hexMap, dField, bestFieldDist, tail)
    case Some{+target}:
      +curD : Nat = Hex.hexDistance(c, target)
      +bE  : Bool = isClaimedStep(c, Hex.DirE{},  hexMap, target, curD)
      +bNE : Bool = isClaimedStep(c, Hex.DirNE{}, hexMap, target, curD)
      +bNW : Bool = isClaimedStep(c, Hex.DirNW{}, hexMap, target, curD)
      +bW  : Bool = isClaimedStep(c, Hex.DirW{},  hexMap, target, curD)
      +bSW : Bool = isClaimedStep(c, Hex.DirSW{}, hexMap, target, curD)
      +bSE : Bool = isClaimedStep(c, Hex.DirSE{}, hexMap, target, curD)
      any : Bool = Bool.or(bE, Bool.or(bNE, Bool.or(bNW, Bool.or(bW, Bool.or(bSW, bSE)))))
      claimedList : List<&2, Policy.I32> = Con{boolToQ10(bE), Con{boolToQ10(bNE), Con{boolToQ10(bNW), Con{boolToQ10(bW), Con{boolToQ10(bSW), Con{boolToQ10(bSE), tail}}}}}}
      Bool.pick(List<&2, Policy.I32>, any, claimedList, fallbackFieldStepFeats(c, hexMap, dField, bestFieldDist, tail))

def extractWithMaps(state: Hex.FullGameState, tmaps: TurnMaps, bee: Hex.BeeInfo) -> List<&2, Policy.I32>:
  match state tmaps:
    case Hex.FullGameState{+turn, +maxTurns, beeCost, hiveCost, wallCost, numPlayers, +myPlayer, +myResources, +hexMap, cells, myBees, +myHives} TurnMaps{+dHive, +dField, +dHiveSite, +dEnemy, assigned, +enemyHives, numHarv, hasSite}:
      match bee:
        case Hex.BeeInfo{+c, +coordStr, +hasFlower}:
          +curCell : Maybe<&2, Hex.HexCell> = Hex.lookupCell(hexMap, coordStr)
          +curFl : U32 = cellFlowersVal(curCell)
          +adjHive : Bool = Hex.hasAdjacentFriendlyHive(hexMap, c, myPlayer)
          +curHiveDist : U32 = lookupDist(dHive, coordStr)
          +curFieldDist : U32 = lookupDist(dField, coordStr)
          +curSiteDist : U32 = lookupDist(dHiveSite, coordStr)
          +curEnemyDist : U32 = lookupDist(dEnemy, coordStr)
          +bestFieldDist : U32 = Bool.pick(U32, U32.is_zero(curFieldDist), 999, minWalkableDist(c, hexMap, dField))
          +bestSiteDist : U32 = Bool.pick(U32, U32.is_zero(curSiteDist), 999, minWalkableDist(c, hexMap, dHiveSite))
          +hDistClamped : U32 = U32.min(curHiveDist, 8)
          f72 : Policy.I32 = carryingThreatFeat(hasFlower, curEnemyDist)
          f73 : Policy.I32 = localBeeAdvFeat(c, myBees, cells, myPlayer)
          wFeats : List<&2, Policy.I32> = wallTacticalFeats(c, hexMap, dHive, curHiveDist, myPlayer, enemyHives, Con{f72, Con{f73, Nil{}}})
          f65 : Policy.I32 = normDist16(minHexDistU32(c, enemyHives))
          f64 : Policy.I32 = Policy.i32Pos(U32.min(U32.mul(countAdjFriendlyEmptyBeesGo(allDirs(), hexMap, c, myPlayer, 0), 256), 1024))
          tail58 : List<&2, Policy.I32> = claimedFieldStepFeats(lookupAssigned(assigned, coordStr), c, hexMap, dField, bestFieldDist, Con{f64, Con{f65, wFeats}})
          eSteps : List<&2, Policy.I32> = enemyStepFeats(c, hexMap, dEnemy, curEnemyDist, tail58)
          f51 : Policy.I32 = normDist16(bestSiteDist)
          f50 : Policy.I32 = normDist16(bestFieldDist)
          tail50 : List<&2, Policy.I32> = Con{f50, Con{f51, eSteps}}
          f49 : Policy.I32 = Policy.i32Pos(U32.min(U32.mul(hDistClamped, 128), 1024))
          f48 : Policy.I32 = Policy.i32Pos(U32.min(U32.mul(U32.from_nat(List.length(&2, Hex.HiveInfo, myHives)), 170), 1024))
          f47 : Policy.I32 = Policy.i32Pos(U32.mul(countAdjUncoveredFieldsGo(allDirs(), hexMap, myHives, c, 0), 170))
          f46 : Policy.I32 = Policy.i32Pos(U32.mul(countAdjActiveFieldsGo(allDirs(), hexMap, c, 0), 170))
          f45 : Policy.I32 = Policy.i32Pos(U32.div(U32.mul(U32.mod(turn, 40), 1024), 40))
          f44 : Policy.I32 = boolToQ10(isCashoutMode(turn, maxTurns))
          f43 : Policy.I32 = boolToQ10(U32.is_eq(curFl, 1))
          f42 : Policy.I32 = normFlowers(curFl)
          extra : List<&2, Policy.I32> = Con{f42, Con{f43, Con{f44, Con{f45, Con{f46, Con{f47, Con{f48, Con{f49, tail50}}}}}}}}
          f40 : Policy.I32 = boolToQ10(U32.is_ge(myResources, wallCost))
          f41 : Policy.I32 = boolToQ10(U32.is_ge(myResources, hiveCost))
          afford : List<&2, Policy.I32> = Con{f40, Con{f41, extra}}
          siteFeats : List<&2, Policy.I32> = hiveSiteStepFeats(c, hexMap, dHiveSite, bestSiteDist, afford)
          nSE : List<&2, Policy.I32> = neighborFeats(c, Hex.DirSE{}, hexMap, dField, dHive, bestFieldDist, curHiveDist, myPlayer, siteFeats)
          nSW : List<&2, Policy.I32> = neighborFeats(c, Hex.DirSW{}, hexMap, dField, dHive, bestFieldDist, curHiveDist, myPlayer, nSE)
          nW  : List<&2, Policy.I32> = neighborFeats(c, Hex.DirW{},  hexMap, dField, dHive, bestFieldDist, curHiveDist, myPlayer, nSW)
          nNW : List<&2, Policy.I32> = neighborFeats(c, Hex.DirNW{}, hexMap, dField, dHive, bestFieldDist, curHiveDist, myPlayer, nW)
          nNE : List<&2, Policy.I32> = neighborFeats(c, Hex.DirNE{}, hexMap, dField, dHive, bestFieldDist, curHiveDist, myPlayer, nNW)
          nE  : List<&2, Policy.I32> = neighborFeats(c, Hex.DirE{},  hexMap, dField, dHive, bestFieldDist, curHiveDist, myPlayer, nNE)
          f3 : Policy.I32 = boolToQ10(adjHive)
          f2 : Policy.I32 = normTurn(turn, maxTurns)
          f1 : Policy.I32 = normResources(myResources)
          f0 : Policy.I32 = boolToQ10(hasFlower)
          Con{f0, Con{f1, Con{f2, Con{f3, nE}}}}

def countCarryingBeesGo(bees: List<&2, Hex.BeeInfo>, +acc: U32) -> U32:
  match bees:
    case Nil{}:
      acc
    case Con{Hex.BeeInfo{c, cs, hasFlower}, rest}:
      countCarryingBeesGo(rest, Bool.pick(U32, hasFlower, U32.add(acc, 1), acc))

def turnMapsHasUncoveredSite(tmaps: TurnMaps) -> Bool:
  match tmaps:
    case TurnMaps{dh, df, dhs, de, af, eh, nh, hasSite}:
      hasSite

def extractMacroFeatures(state: Hex.FullGameState, tmaps: TurnMaps) -> List<&2, Policy.I32>:
  match state tmaps:
    case Hex.FullGameState{+turn, +maxTurns, beeCost, hiveCost, wallCost, numPlayers, myPlayer, myResources, hexMap, cells, +myBees, myHives} TurnMaps{dh, df, dhs, de, af, eh, numHarv, hasSite}:
      +numBeesU : U32 = U32.from_nat(List.length(&2, Hex.BeeInfo, myBees))
      +numHivesU : U32 = U32.from_nat(List.length(&2, Hex.HiveInfo, myHives))
      numCarryU : U32 = countCarryingBeesGo(myBees, 0)
      turnsRem : U32 = Bool.pick(U32, U32.is_ge(maxTurns, turn), U32.sub(maxTurns, turn), 0)
      m0 : Policy.I32 = normTurn(turn, maxTurns)
      m1 : Policy.I32 = Policy.i32Pos(U32.min(U32.div(U32.mul(turnsRem, 1024), 400), 1024))
      m2 : Policy.I32 = normResources(myResources)
      m3 : Policy.I32 = Policy.i32Pos(U32.min(U32.mul(numBeesU, 32), 1024))
      m4 : Policy.I32 = Policy.i32Pos(U32.min(U32.mul(numHivesU, 128), 1024))
      m5 : Policy.I32 = Policy.i32Pos(U32.min(U32.div(U32.mul(numBeesU, 128), U32.max(1, numHivesU)), 1024))
      m6 : Policy.I32 = Policy.i32Pos(U32.min(U32.mul(numHarv, 32), 1024))
      m7 : Policy.I32 = boolToQ10(hasSite)
      m8 : Policy.I32 = Policy.i32Pos(U32.min(U32.mul(numPlayers, 170), 1024))
      m9 : Policy.I32 = Policy.i32Pos(U32.div(U32.mul(numCarryU, 1024), U32.max(1, numBeesU)))
      [m0, m1, m2, m3, m4, m5, m6, m7, m8, m9]

def extract(+state: Hex.FullGameState, bee: Hex.BeeInfo) -> List<&2, Policy.I32>:
  mem : FieldMem = updateFieldMem(emptyFieldMem(), state)
  tmaps : TurnMaps = buildTurnMaps(state, mem)
  extractWithMaps(state, tmaps, bee)
