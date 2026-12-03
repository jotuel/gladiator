import Base
import ./hex.bend as Hex
import ./memory.bend as Mem
import ./budget.bend as Budget

# ============================================================================
# Full-Map Obstacle-Aware BFS (Executed in Parallel per Bee via IO.fork)
# ============================================================================

type BfsEntry is Data:
  BfsEntry{dist: U32, firstDir: Hex.Direction}

type BfsQueueNode is Data:
  BfsQueueNode{coords: Hex.Coords, firstDir: Hex.Direction}

type BfsState is Data:
  BfsState{
    entries: Map<&2, Maybe<&2, BfsEntry>>,
    nextQueue: List<&2, BfsQueueNode>
  }

type BeeBfs is Data:
  BeeBfs{
    bee: Hex.BeeInfo,
    bfs: Map<&2, Maybe<&2, BfsEntry>>
  }

def allDirs() -> List<&2, Hex.Direction>:
  [Hex.DirE{}, Hex.DirNE{}, Hex.DirNW{}, Hex.DirW{}, Hex.DirSW{}, Hex.DirSE{}]

def lookupBfsUnwrap(pair: Map<&2, Maybe<&2, BfsEntry>> & Maybe<&2, BfsEntry>) -> Maybe<&2, BfsEntry>:
  (m2, val) = pair
  val

def lookupBfs(m: Map<&2, Maybe<&2, BfsEntry>>, key: String) -> Maybe<&2, BfsEntry>:
  lookupBfsUnwrap(Map.get(Maybe<&2, BfsEntry>, None{}, m, key))

def isBfsNone(m: Maybe<&2, BfsEntry>) -> Bool:
  match m:
    case None{}:
      True{}
    case Some{x}:
      False{}

def bfsEntryDir(m: Maybe<&2, BfsEntry>) -> Maybe<&2, Hex.Direction>:
  match m:
    case None{}:
      None{}
    case Some{BfsEntry{d, fd}}:
      Some{fd}

def isCellPassableLater(mcell: Maybe<&2, Hex.HexCell>, mmem: Maybe<&2, Mem.MemCell>) -> Bool:
  match mcell:
    case Some{Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match entKind:
        case Hex.EntHive{}:
          False{}
        case Hex.EntWall{}:
          False{}
        case _:
          Hex.isTerrainWalkable(terrain)
    case None{}:
      Mem.isMemCellPassable(mmem)

def bfsExpandOne(
  already: Bool,
  +entries: Map<&2, Maybe<&2, BfsEntry>>,
  +key: String,
  +nxt: Hex.Coords,
  +effDir: Hex.Direction,
  +depth: U32,
  isFirstLayer: Bool,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  +nextQueue: List<&2, BfsQueueNode>
) -> BfsState:
  match already:
    case True{}:
      BfsState{entries, nextQueue}
    case False{}:
      +mcell : Maybe<&2, Hex.HexCell> = Hex.lookupCell(hexMap, key)
      +mmem : Maybe<&2, Mem.MemCell> = Mem.lookupMem(memCells, key)
      +passable : Bool = Bool.pick(
        Bool,
        isFirstLayer,
        Hex.isWalkableCell(mcell),
        isCellPassableLater(mcell, mmem))
      entries2 : Map<&2, Maybe<&2, BfsEntry>> = Map.set(&2, Maybe<&2, BfsEntry>, entries, key, Some{BfsEntry{depth, effDir}})
      nq2 : List<&2, BfsQueueNode> = Bool.pick(
        List<&2, BfsQueueNode>,
        passable,
        Con{BfsQueueNode{nxt, effDir}, nextQueue},
        nextQueue)
      BfsState{entries2, nq2}

def bfsExpandWithGet(
  pair: Map<&2, Maybe<&2, BfsEntry>> & Maybe<&2, BfsEntry>,
  key: String,
  nxt: Hex.Coords,
  effDir: Hex.Direction,
  depth: U32,
  isFirstLayer: Bool,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  nq: List<&2, BfsQueueNode>
) -> BfsState:
  (entries2, seen) = pair
  bfsExpandOne(Bool.not(isBfsNone(seen)), entries2, key, nxt, effDir, depth, isFirstLayer, hexMap, memCells, nq)

def bfsStepOneDir(
  st: BfsState,
  +key: String,
  +nxt: Hex.Coords,
  +effDir: Hex.Direction,
  +depth: U32,
  isFirstLayer: Bool,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>
) -> BfsState:
  match st:
    case BfsState{entries, nq}:
      bfsExpandWithGet(
        Map.get(Maybe<&2, BfsEntry>, None{}, entries, key),
        key, nxt, effDir, depth, isFirstLayer, hexMap, memCells, nq)

def bfsStepDirs(
  dirs: List<&2, Hex.Direction>,
  +cur: Hex.Coords,
  +firstDir: Hex.Direction,
  +depth: U32,
  +isFirstLayer: Bool,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  st: BfsState
) -> BfsState:
  match dirs:
    case Nil{}:
      st
    case Con{+d, rest}:
      +nxt : Hex.Coords = Hex.step(cur, d)
      +key : String = Hex.coordsShow(nxt)
      effDir : Hex.Direction = Bool.pick(Hex.Direction, isFirstLayer, d, firstDir)
      st2 : BfsState = bfsStepOneDir(st, key, nxt, effDir, depth, isFirstLayer, hexMap, memCells)
      bfsStepDirs(rest, cur, firstDir, depth, isFirstLayer, hexMap, memCells, st2)

def bfsLayer(
  queue: List<&2, BfsQueueNode>,
  +depth: U32,
  +isFirstLayer: Bool,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  st: BfsState
) -> BfsState:
  match queue:
    case Nil{}:
      st
    case Con{BfsQueueNode{c, fd}, rest}:
      st2 : BfsState = bfsStepDirs(allDirs(), c, fd, depth, isFirstLayer, hexMap, memCells, st)
      bfsLayer(rest, depth, isFirstLayer, hexMap, memCells, st2)

def revQueueGo(xs: List<&2, BfsQueueNode>, acc: List<&2, BfsQueueNode>) -> List<&2, BfsQueueNode>:
  match xs:
    case Nil{}:
      acc
    case Con{h, t}:
      revQueueGo(t, Con{h, acc})

def bfsNextEntries(st: BfsState) -> Map<&2, Maybe<&2, BfsEntry>>:
  match st:
    case BfsState{entries, nq}:
      entries

def bfsNextQueue(st: BfsState) -> List<&2, BfsQueueNode>:
  match st:
    case BfsState{entries, nq}:
      revQueueGo(nq, Nil{})

def bfsRun(
  fuel: Nat,
  queue: List<&2, BfsQueueNode>,
  +depth: U32,
  isFirstLayer: Bool,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  entries: Map<&2, Maybe<&2, BfsEntry>>
) -> Map<&2, Maybe<&2, BfsEntry>>:
  match fuel queue:
    case 0n _:
      entries
    case _ Nil{}:
      entries
    case 1n+p Con{h, t}:
      +st2 : BfsState = bfsLayer(Con{h, t}, depth, isFirstLayer, hexMap, memCells, BfsState{entries, Nil{}})
      bfsRun(p, bfsNextQueue(st2), U32.add(depth, 1), False{}, hexMap, memCells, bfsNextEntries(st2))

def isStandingHarvestableFast(
  mcell: Maybe<&2, Hex.HexCell>,
  turn: U32,
  maxTurns: U32
) -> Bool:
  match mcell:
    case None{}:
      False{}
    case Some{Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match terrain:
        case Hex.TerrainField{}:
          Mem.isHarvestable(flowers, turn, maxTurns)
        case _:
          False{}

def computeBeeBfsRun(
  skip: Bool,
  c: Hex.Coords,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  e0: Map<&2, Maybe<&2, BfsEntry>>
) -> Map<&2, Maybe<&2, BfsEntry>>:
  match skip:
    case True{}:
      e0
    case False{}:
      bfsRun(16n, [BfsQueueNode{c, Hex.DirE{}}], 1, True{}, hexMap, memCells, e0)

def computeBeeBfs(
  +bee: Hex.BeeInfo,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  +myPlayer: U32,
  +turn: U32,
  +maxTurns: U32
) -> BeeBfs:
  match bee:
    case Hex.BeeInfo{+c, +cs, +hasFlower}:
      # Fast-path: skip expensive BFS when bee can immediately deliver or harvest!
      +canDeliver : Bool = Bool.and(hasFlower, Hex.hasAdjacentFriendlyHive(hexMap, c, myPlayer))
      +canHarv : Bool = Bool.and(Bool.not(hasFlower), isStandingHarvestableFast(Hex.lookupCell(hexMap, cs), turn, maxTurns))
      +skipBfs : Bool = Bool.or(canDeliver, canHarv)
      e0 : Map<&2, Maybe<&2, BfsEntry>> = Map.set(&2, Maybe<&2, BfsEntry>, Map.new(&2, Maybe<&2, BfsEntry>), cs, Some{BfsEntry{0, Hex.DirE{}}})
      bfs : Map<&2, Maybe<&2, BfsEntry>> = computeBeeBfsRun(skipBfs, c, hexMap, memCells, e0)
      BeeBfs{Hex.BeeInfo{c, cs, hasFlower}, bfs}

# ============================================================================
# Optimal Cluster-Center Hive Site Finder
# ============================================================================

type HiveTarget is Data:
  HiveTarget{coords: Hex.Coords, coordStr: String, netAdj1: U32, score: F32}

def isHiveTargetNone(ht: Maybe<&2, HiveTarget>) -> Bool:
  match ht:
    case None{}:
      True{}
    case Some{x}:
      False{}

def minDistToHivesGo(hives: List<&2, Hex.HiveInfo>, +c: Hex.Coords, +best: U32) -> U32:
  match hives:
    case Nil{}:
      best
    case Con{Hex.HiveInfo{hc, hcs}, rest}:
      d : U32 = U32.from_nat(Hex.hexDistance(c, hc))
      minDistToHivesGo(rest, c, U32.min(best, d))

def minDistToHives(hives: List<&2, Hex.HiveInfo>, c: Hex.Coords) -> U32:
  minDistToHivesGo(hives, c, 999)

def minDistToCoordsGo(cs: List<&2, Hex.Coords>, +c: Hex.Coords, +best: U32) -> U32:
  match cs:
    case Nil{}:
      best
    case Con{hc, rest}:
      d : U32 = U32.from_nat(Hex.hexDistance(c, hc))
      minDistToCoordsGo(rest, c, U32.min(best, d))

def minDistToCoords(cs: List<&2, Hex.Coords>, c: Hex.Coords) -> U32:
  minDistToCoordsGo(cs, c, 999)

def isUncoveredActiveField(
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  +myHives: List<&2, Hex.HiveInfo>,
  +c: Hex.Coords,
  +turn: U32
) -> Bool:
  +est : U32 = Mem.estFlowersAt(memCells, Hex.coordsShow(c), turn)
  +hasFlowers : Bool = U32.is_gt(est, 0)
  +uncovered : Bool = U32.is_gt(minDistToHives(myHives, c), 1)
  Bool.and(hasFlowers, uncovered)

def countUncoveredAdjFieldsGo(
  dirs: List<&2, Hex.Direction>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  +myHives: List<&2, Hex.HiveInfo>,
  +c: Hex.Coords,
  +turn: U32,
  +acc: U32
) -> U32:
  match dirs:
    case Nil{}:
      acc
    case Con{d, rest}:
      nb : Hex.Coords = Hex.step(c, d)
      acc2 : U32 = Bool.pick(U32, isUncoveredActiveField(memCells, myHives, nb, turn), U32.add(acc, 1), acc)
      countUncoveredAdjFieldsGo(rest, memCells, myHives, c, turn, acc2)

def isBlockedForHive(mcell: Maybe<&2, Hex.HexCell>) -> Bool:
  match mcell:
    case None{}:
      False{}
    case Some{Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match entKind:
        case Hex.EntHive{}:
          True{}
        case Hex.EntWall{}:
          True{}
        case _:
          Bool.not(Hex.isTerrainWalkable(terrain))

def sumUncoveredAdjFlowersGo(
  dirs: List<&2, Hex.Direction>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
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
      +est : U32 = Mem.estFlowersAt(memCells, Hex.coordsShow(nb), turn)
      +uncovered : Bool = U32.is_gt(minDistToHives(myHives, nb), 1)
      +addVal : U32 = Bool.pick(U32, uncovered, est, 0)
      sumUncoveredAdjFlowersGo(rest, memCells, myHives, c, turn, U32.add(acc, addVal))

def hiveSiteRoiOk(
  +netAdj1: U32,
  +adjFlowers: U32,
  +numHives: U32,
  +turn: U32,
  +maxTurns: U32
) -> Bool:
  +remTurns : U32 = Bool.pick(U32, Bool.and(U32.is_gt(maxTurns, 0), U32.is_gt(maxTurns, turn)), U32.sub(maxTurns, turn), 400)
  +remTicks : U32 = U32.div(remTurns, 40)
  +expYield : U32 = U32.add(adjFlowers, U32.mul(netAdj1, remTicks))
  +minAdj : U32 = Bool.pick(
    U32,
    U32.is_ge(numHives, 5),
    4,
    Bool.pick(U32, U32.is_ge(numHives, 3), 3, 2))
  +timeOk : Bool = Bool.and(U32.is_gt(remTurns, 350), U32.is_lt(turn, 550))
  Bool.and(timeOk, Bool.and(U32.is_ge(netAdj1, minAdj), U32.is_ge(expYield, 38)))

def betterHiveTarget(cand: HiveTarget, cur: Maybe<&2, HiveTarget>) -> Maybe<&2, HiveTarget>:
  match cand cur:
    case nc None{}:
      Some{nc}
    case HiveTarget{nc, ncs, nna, +ns} Some{HiveTarget{cc, ccs, cna, +cs}}:
      Bool.pick(Maybe<&2, HiveTarget>, F32.is_gt(ns, cs), Some{HiveTarget{nc, ncs, nna, ns}}, Some{HiveTarget{cc, ccs, cna, cs}})

def evalHiveCandidate(
  +c: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  +myHives: List<&2, Hex.HiveInfo>,
  +enemyHives: List<&2, Hex.Coords>,
  +numHives: U32,
  +turn: U32,
  +maxTurns: U32,
  +curBest: Maybe<&2, HiveTarget>
) -> Maybe<&2, HiveTarget>:
  +cs : String = Hex.coordsShow(c)
  +passable : Bool = Bool.and(
    Mem.isMemCellPassable(Mem.lookupMem(memCells, cs)),
    Bool.not(isBlockedForHive(Hex.lookupCell(hexMap, cs))))
  +minHiveDist : U32 = minDistToHives(myHives, c)
  +distOk : Bool = U32.is_ge(minHiveDist, 2)
  +adj1 : U32 = countUncoveredAdjFieldsGo(allDirs(), memCells, myHives, c, turn, 0)
  +adjFl : U32 = sumUncoveredAdjFlowersGo(allDirs(), memCells, myHives, c, turn, 0)
  +selfFl : U32 = Mem.estFlowersAt(memCells, cs, turn)
  +selfField : U32 = Bool.pick(U32, U32.is_gt(selfFl, 0), 1, 0)
  +netAdj1 : U32 = Bool.pick(U32, U32.is_ge(adj1, selfField), U32.sub(adj1, selfField), 0)
  +netAdjFl : U32 = Bool.pick(U32, U32.is_ge(adjFl, selfFl), U32.sub(adjFl, selfFl), 0)
  +nearEnemy : U32 = Bool.pick(U32, U32.is_le(minDistToCoords(enemyHives, c), 2), 1, 0)
  +valid : Bool = Bool.and(passable, Bool.and(distOk, hiveSiteRoiOk(netAdj1, netAdjFl, numHives, turn, maxTurns)))
  score : F32 = F32.sub(
    F32.add(F32.mul(U32.to_f32(netAdj1), 100.0), F32.mul(U32.to_f32(netAdjFl), 8.0)),
    F32.add(F32.mul(U32.to_f32(minHiveDist), 5.0), F32.mul(U32.to_f32(nearEnemy), 25.0)))
  Bool.pick(Maybe<&2, HiveTarget>, valid, betterHiveTarget(HiveTarget{c, cs, netAdj1, score}, curBest), curBest)

type CandAcc is Data:
  CandAcc{seen: Map<&2, Bool>, cands: List<&2, Hex.Coords>}

def addCoordIfUnseenMatch(
  has: Bool,
  seen2: Map<&2, Bool>,
  c: Hex.Coords,
  k: String,
  acc: List<&2, Hex.Coords>
) -> CandAcc:
  match has:
    case True{}:
      CandAcc{seen2, acc}
    case False{}:
      CandAcc{Map.set(&2, Bool, seen2, k, True{}), Con{c, acc}}

def addCoordIfUnseen(
  pair: Map<&2, Bool> & Bool,
  c: Hex.Coords,
  k: String,
  acc: List<&2, Hex.Coords>
) -> CandAcc:
  (seen2, has) = pair
  addCoordIfUnseenMatch(has, seen2, c, k, acc)

def addCoordToCandAcc(ca: CandAcc, c: Hex.Coords, +k: String) -> CandAcc:
  match ca:
    case CandAcc{seen, acc}:
      addCoordIfUnseen(Map.get(Bool, False{}, seen, k), c, k, acc)

def collectHiveCandidatesAround(
  dirs: List<&2, Hex.Direction>,
  +f: Hex.Coords,
  ca: CandAcc
) -> CandAcc:
  match dirs:
    case Nil{}:
      ca
    case Con{d, rest}:
      +nb : Hex.Coords = Hex.step(f, d)
      ca2 : CandAcc = addCoordToCandAcc(ca, nb, Hex.coordsShow(nb))
      collectHiveCandidatesAround(rest, f, ca2)

def collectHiveCandidatesStep(
  active: Bool,
  +f: Hex.Coords,
  fk: String,
  ca: CandAcc
) -> CandAcc:
  match active:
    case False{}:
      ca
    case True{}:
      ca1 : CandAcc = addCoordToCandAcc(ca, f, fk)
      collectHiveCandidatesAround(allDirs(), f, ca1)

def candAccList(ca: CandAcc) -> List<&2, Hex.Coords>:
  match ca:
    case CandAcc{seen, cands}:
      cands

def collectHiveCandidatesGo(
  fields: List<&2, Hex.Coords>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  +turn: U32,
  ca: CandAcc
) -> List<&2, Hex.Coords>:
  match fields:
    case Nil{}:
      candAccList(ca)
    case Con{+f, rest}:
      +fk : String = Hex.coordsShow(f)
      active : Bool = U32.is_gt(Mem.estFlowersAt(memCells, fk, turn), 0)
      ca2 : CandAcc = collectHiveCandidatesStep(active, f, fk, ca)
      collectHiveCandidatesGo(rest, memCells, turn, ca2)

def scanHiveCandidates(
  cands: List<&2, Hex.Coords>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  +myHives: List<&2, Hex.HiveInfo>,
  +enemyHives: List<&2, Hex.Coords>,
  +numHives: U32,
  +turn: U32,
  +maxTurns: U32,
  best: Maybe<&2, HiveTarget>
) -> Maybe<&2, HiveTarget>:
  match cands:
    case Nil{}:
      best
    case Con{c, rest}:
      best2 : Maybe<&2, HiveTarget> = evalHiveCandidate(c, hexMap, memCells, myHives, enemyHives, numHives, turn, maxTurns, best)
      scanHiveCandidates(rest, hexMap, memCells, myHives, enemyHives, numHives, turn, maxTurns, best2)

def findBestHiveSiteBranch(
  tooMany: Bool,
  kf: List<&2, Hex.Coords>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  myHives: List<&2, Hex.HiveInfo>,
  eh: List<&2, Hex.Coords>,
  numHives: U32,
  +turn: U32,
  maxTurns: U32
) -> Maybe<&2, HiveTarget>:
  match tooMany:
    case True{}:
      None{}
    case False{}:
      cands : List<&2, Hex.Coords> = collectHiveCandidatesGo(kf, memCells, turn, CandAcc{Map.new(&2, Bool), Nil{}})
      scanHiveCandidates(cands, hexMap, memCells, myHives, eh, numHives, turn, maxTurns, None{})

def findBestHiveSite(
  state: Hex.FullGameState,
  mem: Mem.WorldMem
) -> Maybe<&2, HiveTarget>:
  match state mem:
    case Hex.FullGameState{turn, maxTurns, beeCost, hiveCost, wallCost, myPlayer, myResources, hexMap, cells, myBees, +myHives} Mem.WorldMem{memCells, kw, kf, eh}:
      +nh : U32 = U32.from_nat(List.length(&2, Hex.HiveInfo, myHives))
      tooMany : Bool = U32.is_ge(nh, 6)
      findBestHiveSiteBranch(tooMany, kf, hexMap, memCells, myHives, eh, nh, turn, maxTurns)

# ============================================================================
# Coordinated Multi-Bee Action Planner & Priority Sorter
# ============================================================================

type PrioOrder is Data:
  PrioOrder{prio: U32, order: Hex.Order}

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

def findStealDir(
  dirs: List<&2, Hex.Direction>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +c: Hex.Coords,
  +myPlayer: U32
) -> Maybe<&2, Hex.Direction>:
  match dirs:
    case Nil{}:
      None{}
    case Con{+d, rest}:
      Bool.pick(
        Maybe<&2, Hex.Direction>,
        isEnemyCarryingBeeCell(Hex.lookupNeighbor(hexMap, c, d), myPlayer),
        Some{d},
        findStealDir(rest, hexMap, c, myPlayer))

def isStandingHarvestable(
  mcell: Maybe<&2, Hex.HexCell>,
  turn: U32,
  maxTurns: U32
) -> Bool:
  match mcell:
    case None{}:
      False{}
    case Some{Hex.HexCell{coords, cs, terrain, flowers, entKind, entPlayer, hasFlower}}:
      match terrain:
        case Hex.TerrainField{}:
          Mem.isHarvestable(flowers, turn, maxTurns)
        case _:
          False{}

def isStandingOnRegrowingHiveField(
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +c: Hex.Coords,
  +cs: String,
  +myPlayer: U32
) -> Bool:
  onField : Bool = Hex.cellHasFlowers(Hex.lookupCell(hexMap, cs))
  adjHive : Bool = Hex.hasAdjacentFriendlyHive(hexMap, c, myPlayer)
  Bool.and(onField, adjHive)

type HiveBfsAcc is Data:
  HiveBfsAcc{bestDist: U32, bestDir: Maybe<&2, Hex.Direction>}

def hiveBfsAccDir(acc: HiveBfsAcc) -> Maybe<&2, Hex.Direction>:
  match acc:
    case HiveBfsAcc{d, dir}:
      dir

def bestHiveBfsStep(
  entry: Maybe<&2, BfsEntry>,
  acc: HiveBfsAcc
) -> HiveBfsAcc:
  match entry acc:
    case None{} acc2:
      acc2
    case Some{BfsEntry{+d, fd}} HiveBfsAcc{+bestDist, +bestDir}:
      +better : Bool = U32.is_lt(d, bestDist)
      HiveBfsAcc{
        Bool.pick(U32, better, d, bestDist),
        Bool.pick(Maybe<&2, Hex.Direction>, better, Some{fd}, bestDir)}

def bestHiveBfsDirGo(
  hives: List<&2, Hex.HiveInfo>,
  +bfs: Map<&2, Maybe<&2, BfsEntry>>,
  acc: HiveBfsAcc
) -> Maybe<&2, Hex.Direction>:
  match hives:
    case Nil{}:
      hiveBfsAccDir(acc)
    case Con{Hex.HiveInfo{hc, hcs}, rest}:
      bestHiveBfsDirGo(rest, bfs, bestHiveBfsStep(lookupBfs(bfs, hcs), acc))

def greedyStepTowardGo(
  dirs: List<&2, Hex.Direction>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +c: Hex.Coords,
  +target: Hex.Coords,
  +reserved: List<&2, String>,
  +bestDist: U32,
  +bestDir: Maybe<&2, Hex.Direction>
) -> Maybe<&2, Hex.Direction>:
  match dirs:
    case Nil{}:
      bestDir
    case Con{+d, rest}:
      +nxt : Hex.Coords = Hex.step(c, d)
      +k : String = Hex.coordsShow(nxt)
      +ok : Bool = Bool.and(
        Hex.isWalkableCell(Hex.lookupCell(hexMap, k)),
        Bool.not(Budget.strInList(k, reserved)))
      +dist : U32 = U32.from_nat(Hex.hexDistance(nxt, target))
      +better : Bool = Bool.and(ok, U32.is_lt(dist, bestDist))
      greedyStepTowardGo(
        rest, hexMap, c, target, reserved,
        Bool.pick(U32, better, dist, bestDist),
        Bool.pick(Maybe<&2, Hex.Direction>, better, Some{d}, bestDir))

def pickMoveDirSafe(
  pref: Maybe<&2, Hex.Direction>,
  +c: Hex.Coords,
  +target: Hex.Coords,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +reserved: List<&2, String>
) -> Maybe<&2, Hex.Direction>:
  match pref:
    case Some{+d}:
      +k : String = Hex.coordsShow(Hex.step(c, d))
      +ok : Bool = Bool.and(
        Hex.isWalkableCell(Hex.lookupCell(hexMap, k)),
        Bool.not(Budget.strInList(k, reserved)))
      Bool.pick(Maybe<&2, Hex.Direction>, ok, Some{d}, greedyStepTowardGo(allDirs(), hexMap, c, target, reserved, 999, None{}))
    case None{}:
      greedyStepTowardGo(allDirs(), hexMap, c, target, reserved, 999, None{})

# Target selection for an unburdened bee
type TargetPick is Data:
  TargetPick{coords: Hex.Coords, coordStr: String, dir: Maybe<&2, Hex.Direction>, score: F32}

def betterTargetPick(cand: TargetPick, cur: Maybe<&2, TargetPick>) -> Maybe<&2, TargetPick>:
  match cand cur:
    case nc None{}:
      Some{nc}
    case TargetPick{nc, ncs, nd, +ns} Some{TargetPick{cc, ccs, cd, +cs}}:
      Bool.pick(Maybe<&2, TargetPick>, F32.is_gt(ns, cs), Some{TargetPick{nc, ncs, nd, ns}}, Some{TargetPick{cc, ccs, cd, cs}})

def evalFieldEntry(
  entry: Maybe<&2, BfsEntry>,
  +beeCoords: Hex.Coords,
  +f: Hex.Coords,
  fk: String,
  +est: U32,
  myHives: List<&2, Hex.HiveInfo>,
  curBest: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  match entry:
    case None{}:
      +hDist : U32 = minDistToHives(myHives, f)
      +adjBonus : F32 = Bool.pick(F32, U32.is_le(hDist, 1), 45.0, 0.0)
      +dist : U32 = U32.add(U32.from_nat(Hex.hexDistance(beeCoords, f)), 4)
      score : F32 = F32.sub(
        F32.add(F32.mul(U32.to_f32(est), 10.0), adjBonus),
        F32.add(F32.mul(U32.to_f32(dist), 12.0), F32.mul(U32.to_f32(hDist), 7.0)))
      betterTargetPick(TargetPick{f, fk, None{}, score}, curBest)
    case Some{BfsEntry{+dist, fd}}:
      +hDist : U32 = minDistToHives(myHives, f)
      +adjBonus : F32 = Bool.pick(F32, U32.is_le(hDist, 1), 45.0, 0.0)
      score : F32 = F32.sub(
        F32.add(F32.mul(U32.to_f32(est), 10.0), adjBonus),
        F32.add(F32.mul(U32.to_f32(dist), 12.0), F32.mul(U32.to_f32(hDist), 7.0)))
      betterTargetPick(TargetPick{f, fk, Some{fd}, score}, curBest)

def evalFieldIfOk(
  ok: Bool,
  beeCoords: Hex.Coords,
  f: Hex.Coords,
  +fk: String,
  est: U32,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  myHives: List<&2, Hex.HiveInfo>,
  curBest: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  match ok:
    case False{}:
      curBest
    case True{}:
      evalFieldEntry(lookupBfs(bfs, fk), beeCoords, f, fk, est, myHives, curBest)

def evalFieldTarget(
  beeCoords: Hex.Coords,
  +f: Hex.Coords,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  myHives: List<&2, Hex.HiveInfo>,
  claimed: List<&2, String>,
  +turn: U32,
  maxTurns: U32,
  curBest: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  +fk : String = Hex.coordsShow(f)
  +est : U32 = Mem.estFlowersAt(memCells, fk, turn)
  ok : Bool = Bool.and(Mem.isHarvestable(est, turn, maxTurns), Bool.not(Budget.strInList(fk, claimed)))
  evalFieldIfOk(ok, beeCoords, f, fk, est, bfs, myHives, curBest)

def pickBestFieldGo(
  fields: List<&2, Hex.Coords>,
  +beeCoords: Hex.Coords,
  +bfs: Map<&2, Maybe<&2, BfsEntry>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  +myHives: List<&2, Hex.HiveInfo>,
  +claimed: List<&2, String>,
  +turn: U32,
  +maxTurns: U32,
  best: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  match fields:
    case Nil{}:
      best
    case Con{f, rest}:
      best2 : Maybe<&2, TargetPick> = evalFieldTarget(beeCoords, f, bfs, memCells, myHives, claimed, turn, maxTurns, best)
      pickBestFieldGo(rest, beeCoords, bfs, memCells, myHives, claimed, turn, maxTurns, best2)

# Frontier exploration target selection (with hexDistance fallback beyond BFS horizon!)
def evalFrontierEntry(
  entry: Maybe<&2, BfsEntry>,
  beeCoords: Hex.Coords,
  +c: Hex.Coords,
  ck: String,
  curBest: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  match entry:
    case None{}:
      dist : U32 = U32.add(U32.from_nat(Hex.hexDistance(beeCoords, c)), 4)
      score : F32 = F32.sub(1000.0, U32.to_f32(dist))
      betterTargetPick(TargetPick{c, ck, None{}, score}, curBest)
    case Some{BfsEntry{dist, fd}}:
      score : F32 = F32.sub(1000.0, U32.to_f32(dist))
      betterTargetPick(TargetPick{c, ck, Some{fd}, score}, curBest)

def evalFrontierIfOk(
  ok: Bool,
  beeCoords: Hex.Coords,
  c: Hex.Coords,
  +ck: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  curBest: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  match ok:
    case False{}:
      curBest
    case True{}:
      evalFrontierEntry(lookupBfs(bfs, ck), beeCoords, c, ck, curBest)

def evalFrontierTarget(
  beeCoords: Hex.Coords,
  +c: Hex.Coords,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  claimed: List<&2, String>,
  curBest: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  +ck : String = Hex.coordsShow(c)
  ok : Bool = Bool.and(Mem.isFrontierCell(memCells, c), Bool.not(Budget.strInList(ck, claimed)))
  evalFrontierIfOk(ok, beeCoords, c, ck, bfs, curBest)

def pickBestFrontierGo(
  walkables: List<&2, Hex.Coords>,
  +beeCoords: Hex.Coords,
  +bfs: Map<&2, Maybe<&2, BfsEntry>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  +claimed: List<&2, String>,
  best: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  match walkables:
    case Nil{}:
      best
    case Con{c, rest}:
      best2 : Maybe<&2, TargetPick> = evalFrontierTarget(beeCoords, c, bfs, memCells, claimed, best)
      pickBestFrontierGo(rest, beeCoords, bfs, memCells, claimed, best2)

# Guard regrowing field target selection (with hexDistance fallback)
def evalGuardEntry(
  entry: Maybe<&2, BfsEntry>,
  beeCoords: Hex.Coords,
  +f: Hex.Coords,
  fk: String,
  myHives: List<&2, Hex.HiveInfo>,
  curBest: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  match entry:
    case None{}:
      +hDist : U32 = minDistToHives(myHives, f)
      +adjBonus : F32 = Bool.pick(F32, U32.is_le(hDist, 1), 100.0, 0.0)
      dist : U32 = U32.add(U32.from_nat(Hex.hexDistance(beeCoords, f)), 4)
      score : F32 = F32.sub(adjBonus, F32.add(F32.mul(U32.to_f32(dist), 8.0), F32.mul(U32.to_f32(hDist), 5.0)))
      betterTargetPick(TargetPick{f, fk, None{}, score}, curBest)
    case Some{BfsEntry{dist, fd}}:
      +hDist : U32 = minDistToHives(myHives, f)
      +adjBonus : F32 = Bool.pick(F32, U32.is_le(hDist, 1), 100.0, 0.0)
      score : F32 = F32.sub(adjBonus, F32.add(F32.mul(U32.to_f32(dist), 8.0), F32.mul(U32.to_f32(hDist), 5.0)))
      betterTargetPick(TargetPick{f, fk, Some{fd}, score}, curBest)

def evalGuardIfOk(
  ok: Bool,
  beeCoords: Hex.Coords,
  f: Hex.Coords,
  +fk: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  myHives: List<&2, Hex.HiveInfo>,
  curBest: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  match ok:
    case False{}:
      curBest
    case True{}:
      evalGuardEntry(lookupBfs(bfs, fk), beeCoords, f, fk, myHives, curBest)

def evalGuardFieldTarget(
  beeCoords: Hex.Coords,
  +f: Hex.Coords,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  myHives: List<&2, Hex.HiveInfo>,
  claimed: List<&2, String>,
  turn: U32,
  curBest: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  +fk : String = Hex.coordsShow(f)
  active : Bool = U32.is_gt(Mem.estFlowersAt(memCells, fk, turn), 0)
  ok : Bool = Bool.and(active, Bool.not(Budget.strInList(fk, claimed)))
  evalGuardIfOk(ok, beeCoords, f, fk, bfs, myHives, curBest)

def pickBestGuardGo(
  fields: List<&2, Hex.Coords>,
  +beeCoords: Hex.Coords,
  +bfs: Map<&2, Maybe<&2, BfsEntry>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  +myHives: List<&2, Hex.HiveInfo>,
  +claimed: List<&2, String>,
  +turn: U32,
  best: Maybe<&2, TargetPick>
) -> Maybe<&2, TargetPick>:
  match fields:
    case Nil{}:
      best
    case Con{f, rest}:
      best2 : Maybe<&2, TargetPick> = evalGuardFieldTarget(beeCoords, f, bfs, memCells, myHives, claimed, turn, best)
      pickBestGuardGo(rest, beeCoords, bfs, memCells, myHives, claimed, turn, best2)

# Find closest unburdened bee to the best hive site
type BuilderPick is Data:
  BuilderPick{beeCoordStr: String, dist: U32}

def betterBuilder(cs: String, +d: U32, cur: Maybe<&2, BuilderPick>) -> Maybe<&2, BuilderPick>:
  match cur:
    case None{}:
      Some{BuilderPick{cs, d}}
    case Some{BuilderPick{bcs, +bd}}:
      Bool.pick(Maybe<&2, BuilderPick>, U32.is_lt(d, bd), Some{BuilderPick{cs, d}}, Some{BuilderPick{bcs, bd}})

def pickHiveBuilderEntry(entry: Maybe<&2, BfsEntry>, cs: String, best: Maybe<&2, BuilderPick>) -> Maybe<&2, BuilderPick>:
  match entry:
    case None{}:
      best
    case Some{BfsEntry{d, fd}}:
      betterBuilder(cs, d, best)

def pickHiveBuilderGo(
  bees: List<&2, BeeBfs>,
  +targetStr: String,
  best: Maybe<&2, BuilderPick>
) -> Maybe<&2, BuilderPick>:
  match bees:
    case Nil{}:
      best
    case Con{BeeBfs{Hex.BeeInfo{c, cs, hasFlower}, bfs}, rest}:
      match hasFlower:
        case True{}:
          pickHiveBuilderGo(rest, targetStr, best)
        case False{}:
          best2 : Maybe<&2, BuilderPick> = pickHiveBuilderEntry(lookupBfs(bfs, targetStr), cs, best)
          pickHiveBuilderGo(rest, targetStr, best2)

def pickHiveBuilderFor(ht: Maybe<&2, HiveTarget>, bees: List<&2, BeeBfs>) -> Maybe<&2, BuilderPick>:
  match ht:
    case None{}:
      None{}
    case Some{HiveTarget{tc, tcs, na, sc}}:
      pickHiveBuilderGo(bees, tcs, None{})

def isDesignatedBuilder(cs: String, mb: Maybe<&2, BuilderPick>) -> Bool:
  match mb:
    case None{}:
      False{}
    case Some{BuilderPick{bcs, d}}:
      String.eq(cs, bcs)

# ============================================================================
# Per-Bee Decision Execution with Target Reservation & Claiming
# ============================================================================

type PlanAcc is Data:
  PlanAcc{
    orders: List<&2, PrioOrder>,
    reserved: List<&2, String>,
    claimedTargets: List<&2, String>,
    remBudget: Nat
  }

def addMaybeClaim(claimStr: Maybe<&2, String>, clm: List<&2, String>) -> List<&2, String>:
  match claimStr:
    case None{}:
      clm
    case Some{ck}:
      Con{ck, clm}

def emitMoveIfSome(
  md: Maybe<&2, Hex.Direction>,
  prio: U32,
  +c: Hex.Coords,
  cs: String,
  claimStr: Maybe<&2, String>,
  acc: PlanAcc
) -> PlanAcc:
  match md acc:
    case None{} PlanAcc{ords, res, clm, bud}:
      PlanAcc{ords, res, clm, bud}
    case Some{+d} PlanAcc{ords, res, clm, bud}:
      tgt : String = Hex.coordsShow(Hex.step(c, d))
      ord : PrioOrder = PrioOrder{prio, Hex.Order{"MOVE", cs, True{}, d}}
      PlanAcc{Con{ord, ords}, Con{tgt, res}, addMaybeClaim(claimStr, clm), bud}

def nearestHiveCoordsGo(hives: List<&2, Hex.HiveInfo>, +c: Hex.Coords, +bestDist: U32, +bestC: Hex.Coords) -> Hex.Coords:
  match hives:
    case Nil{}:
      bestC
    case Con{Hex.HiveInfo{+hc, hcs}, rest}:
      +d : U32 = U32.from_nat(Hex.hexDistance(c, hc))
      +better : Bool = U32.is_lt(d, bestDist)
      nearestHiveCoordsGo(rest, c, Bool.pick(U32, better, d, bestDist), Bool.pick(Hex.Coords, better, hc, bestC))

def nearestHiveCoords(hives: List<&2, Hex.HiveInfo>, +c: Hex.Coords) -> Hex.Coords:
  match hives:
    case Nil{}:
      c
    case Con{Hex.HiveInfo{+hc, hcs}, rest}:
      nearestHiveCoordsGo(rest, c, U32.from_nat(Hex.hexDistance(c, hc)), hc)

def planCarryingBranch(
  adjHive: Bool,
  +c: Hex.Coords,
  cs: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +myHives: List<&2, Hex.HiveInfo>,
  acc: PlanAcc
) -> PlanAcc:
  match adjHive acc:
    case True{} PlanAcc{ords, res, clm, bud}:
      PlanAcc{Con{PrioOrder{1, Hex.Order{"FORAGE", cs, False{}, Hex.DirE{}}}, ords}, res, clm, bud}
    case False{} PlanAcc{ords, +res, clm, bud}:
      pref : Maybe<&2, Hex.Direction> = bestHiveBfsDirGo(myHives, bfs, HiveBfsAcc{999, None{}})
      targetHive : Hex.Coords = nearestHiveCoords(myHives, c)
      md : Maybe<&2, Hex.Direction> = pickMoveDirSafe(pref, c, targetHive, hexMap, res)
      emitMoveIfSome(md, 5, c, cs, None{}, PlanAcc{ords, res, clm, bud})

def planCarryingBee(
  +c: Hex.Coords,
  cs: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  myHives: List<&2, Hex.HiveInfo>,
  myPlayer: U32,
  acc: PlanAcc
) -> PlanAcc:
  planCarryingBranch(Hex.hasAdjacentFriendlyHive(hexMap, c, myPlayer), c, cs, bfs, hexMap, myHives, acc)

def planBuilderSpend(
  spent: Maybe<&2, Nat>,
  +cs: String,
  ords: List<&2, PrioOrder>,
  res: List<&2, String>,
  clm: List<&2, String>,
  bud: Nat
) -> PlanAcc:
  match spent:
    case Some{bud2}:
      PlanAcc{Con{PrioOrder{3, Hex.Order{"BUILD_HIVE", cs, False{}, Hex.DirE{}}}, ords}, res, clm, bud2}
    case None{}:
      PlanAcc{ords, Con{cs, res}, clm, bud}

def planBuilderBranch(
  atSite: Bool,
  +c: Hex.Coords,
  +cs: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  tc: Hex.Coords,
  tcs: String,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  hiveCostNat: Nat,
  acc: PlanAcc
) -> PlanAcc:
  match atSite acc:
    case True{} PlanAcc{ords, res, clm, +bud}:
      planBuilderSpend(Budget.trySpend(bud, hiveCostNat), cs, ords, res, clm, bud)
    case False{} PlanAcc{ords, +res, clm, bud}:
      pref : Maybe<&2, Hex.Direction> = bfsEntryDir(lookupBfs(bfs, tcs))
      md : Maybe<&2, Hex.Direction> = pickMoveDirSafe(pref, c, tc, hexMap, res)
      emitMoveIfSome(md, 6, c, cs, None{}, PlanAcc{ords, res, clm, bud})

def planBuilderAction(
  c: Hex.Coords,
  +cs: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  ht: HiveTarget,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  hiveCostNat: Nat,
  acc: PlanAcc
) -> PlanAcc:
  match ht:
    case HiveTarget{tc, +tcs, na, sc}:
      planBuilderBranch(String.eq(cs, tcs), c, cs, bfs, tc, tcs, hexMap, hiveCostNat, acc)

def planGuardFallback(
  gPick: Maybe<&2, TargetPick>,
  +c: Hex.Coords,
  cs: String,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  acc: PlanAcc
) -> PlanAcc:
  match gPick acc:
    case None{} acc2:
      acc2
    case Some{TargetPick{gc, gcs, gdir, gsc}} PlanAcc{ords, +res, clm, bud}:
      md : Maybe<&2, Hex.Direction> = pickMoveDirSafe(gdir, c, gc, hexMap, res)
      emitMoveIfSome(md, 8, c, cs, Some{gcs}, PlanAcc{ords, res, clm, bud})

def planFrontierFallback(
  frPick: Maybe<&2, TargetPick>,
  +c: Hex.Coords,
  cs: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  kf: List<&2, Hex.Coords>,
  myHives: List<&2, Hex.HiveInfo>,
  turn: U32,
  acc: PlanAcc
) -> PlanAcc:
  match frPick acc:
    case Some{TargetPick{frc, frcs, frdir, frsc}} PlanAcc{ords, +res, clm, bud}:
      md : Maybe<&2, Hex.Direction> = pickMoveDirSafe(frdir, c, frc, hexMap, res)
      emitMoveIfSome(md, 8, c, cs, Some{frcs}, PlanAcc{ords, res, clm, bud})
    case None{} PlanAcc{ords, res, +clm, bud}:
      gPick : Maybe<&2, TargetPick> = pickBestGuardGo(kf, c, bfs, memCells, myHives, clm, turn, None{})
      planGuardFallback(gPick, c, cs, hexMap, PlanAcc{ords, res, clm, bud})

def planNoFieldBranch(
  onHomeRegrow: Bool,
  +c: Hex.Coords,
  cs: String,
  +bfs: Map<&2, Maybe<&2, BfsEntry>>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  kw: List<&2, Hex.Coords>,
  kf: List<&2, Hex.Coords>,
  myHives: List<&2, Hex.HiveInfo>,
  turn: U32,
  acc: PlanAcc
) -> PlanAcc:
  match onHomeRegrow acc:
    case True{} PlanAcc{ords, res, clm, bud}:
      PlanAcc{ords, res, Con{cs, clm}, bud}
    case False{} PlanAcc{ords, res, +clm, bud}:
      frPick : Maybe<&2, TargetPick> = pickBestFrontierGo(kw, c, bfs, memCells, clm, None{})
      planFrontierFallback(frPick, c, cs, bfs, hexMap, memCells, kf, myHives, turn, PlanAcc{ords, res, clm, bud})

def planFieldMoveOrStay(
  stayHome: Bool,
  +c: Hex.Coords,
  cs: String,
  fc: Hex.Coords,
  fcs: String,
  fdir: Maybe<&2, Hex.Direction>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  acc: PlanAcc
) -> PlanAcc:
  match stayHome acc:
    case True{} PlanAcc{ords, res, clm, bud}:
      PlanAcc{ords, res, Con{cs, clm}, bud}
    case False{} PlanAcc{ords, +res, clm, bud}:
      md : Maybe<&2, Hex.Direction> = pickMoveDirSafe(fdir, c, fc, hexMap, res)
      emitMoveIfSome(md, 7, c, cs, Some{fcs}, PlanAcc{ords, res, clm, bud})

def planFieldPickBranch(
  fPick: Maybe<&2, TargetPick>,
  +c: Hex.Coords,
  +cs: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  kw: List<&2, Hex.Coords>,
  kf: List<&2, Hex.Coords>,
  myHives: List<&2, Hex.HiveInfo>,
  myPlayer: U32,
  +turn: U32,
  acc: PlanAcc
) -> PlanAcc:
  match fPick:
    case Some{TargetPick{+fc, fcs, fdir, fsc}}:
      onHomeRegrow : Bool = isStandingOnRegrowingHiveField(hexMap, c, cs, myPlayer)
      regrowSoon : Bool = U32.is_ge(U32.mod(turn, 40), 32)
      farOther : Bool = U32.is_gt(U32.from_nat(Hex.hexDistance(c, fc)), 2)
      stay : Bool = Bool.and(onHomeRegrow, Bool.and(regrowSoon, farOther))
      planFieldMoveOrStay(stay, c, cs, fc, fcs, fdir, hexMap, acc)
    case None{}:
      onHomeRegrow : Bool = isStandingOnRegrowingHiveField(hexMap, c, cs, myPlayer)
      planNoFieldBranch(onHomeRegrow, c, cs, bfs, hexMap, memCells, kw, kf, myHives, turn, acc)

def planUnburdenedMove(
  +c: Hex.Coords,
  cs: String,
  +bfs: Map<&2, Maybe<&2, BfsEntry>>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  mem: Mem.WorldMem,
  +myHives: List<&2, Hex.HiveInfo>,
  myPlayer: U32,
  +turn: U32,
  maxTurns: U32,
  acc: PlanAcc
) -> PlanAcc:
  match mem acc:
    case Mem.WorldMem{+memCells, kw, +kf, eh} PlanAcc{ords, res, +clm, bud}:
      fPick : Maybe<&2, TargetPick> = pickBestFieldGo(kf, c, bfs, memCells, myHives, clm, turn, maxTurns, None{})
      planFieldPickBranch(fPick, c, cs, bfs, hexMap, memCells, kw, kf, myHives, myPlayer, turn, PlanAcc{ords, res, clm, bud})

def planForageOrMove(
  canHarv: Bool,
  c: Hex.Coords,
  +cs: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  mem: Mem.WorldMem,
  myHives: List<&2, Hex.HiveInfo>,
  myPlayer: U32,
  turn: U32,
  maxTurns: U32,
  acc: PlanAcc
) -> PlanAcc:
  match canHarv acc:
    case True{} PlanAcc{ords, res, clm, bud}:
      PlanAcc{Con{PrioOrder{2, Hex.Order{"FORAGE", cs, False{}, Hex.DirE{}}}, ords}, res, Con{cs, clm}, bud}
    case False{} acc2:
      planUnburdenedMove(c, cs, bfs, hexMap, mem, myHives, myPlayer, turn, maxTurns, acc2)

def planBuilderOrForage(
  isBuilder: Bool,
  ht: Maybe<&2, HiveTarget>,
  c: Hex.Coords,
  +cs: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  mem: Mem.WorldMem,
  myHives: List<&2, Hex.HiveInfo>,
  myPlayer: U32,
  +turn: U32,
  +maxTurns: U32,
  hiveCostNat: Nat,
  acc: PlanAcc
) -> PlanAcc:
  match isBuilder ht:
    case True{} Some{target}:
      planBuilderAction(c, cs, bfs, target, hexMap, hiveCostNat, acc)
    case _ _:
      canHarv : Bool = isStandingHarvestable(Hex.lookupCell(hexMap, cs), turn, maxTurns)
      planForageOrMove(canHarv, c, cs, bfs, hexMap, mem, myHives, myPlayer, turn, maxTurns, acc)

def planStealOrRest(
  steal: Maybe<&2, Hex.Direction>,
  c: Hex.Coords,
  +cs: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  mem: Mem.WorldMem,
  myHives: List<&2, Hex.HiveInfo>,
  myPlayer: U32,
  turn: U32,
  maxTurns: U32,
  +hiveTarget: Maybe<&2, HiveTarget>,
  builderPick: Maybe<&2, BuilderPick>,
  hiveCostNat: Nat,
  acc: PlanAcc
) -> PlanAcc:
  match steal acc:
    case Some{sd} PlanAcc{ords, res, clm, bud}:
      PlanAcc{Con{PrioOrder{0, Hex.Order{"ATTACK", cs, True{}, sd}}, ords}, res, clm, bud}
    case None{} acc2:
      isB : Bool = Bool.and(isDesignatedBuilder(cs, builderPick), Bool.not(isHiveTargetNone(hiveTarget)))
      planBuilderOrForage(isB, hiveTarget, c, cs, bfs, hexMap, mem, myHives, myPlayer, turn, maxTurns, hiveCostNat, acc2)

def planOneUnburdened(
  +c: Hex.Coords,
  cs: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  mem: Mem.WorldMem,
  myHives: List<&2, Hex.HiveInfo>,
  +myPlayer: U32,
  turn: U32,
  maxTurns: U32,
  hiveTarget: Maybe<&2, HiveTarget>,
  builderPick: Maybe<&2, BuilderPick>,
  hiveCostNat: Nat,
  acc: PlanAcc
) -> PlanAcc:
  steal : Maybe<&2, Hex.Direction> = findStealDir(allDirs(), hexMap, c, myPlayer)
  planStealOrRest(steal, c, cs, bfs, hexMap, mem, myHives, myPlayer, turn, maxTurns, hiveTarget, builderPick, hiveCostNat, acc)

def planOneBee(
  hasFlower: Bool,
  c: Hex.Coords,
  cs: String,
  bfs: Map<&2, Maybe<&2, BfsEntry>>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  mem: Mem.WorldMem,
  myHives: List<&2, Hex.HiveInfo>,
  myPlayer: U32,
  turn: U32,
  maxTurns: U32,
  hiveTarget: Maybe<&2, HiveTarget>,
  builderPick: Maybe<&2, BuilderPick>,
  hiveCostNat: Nat,
  acc: PlanAcc
) -> PlanAcc:
  match hasFlower:
    case True{}:
      planCarryingBee(c, cs, bfs, hexMap, myHives, myPlayer, acc)
    case False{}:
      planOneUnburdened(c, cs, bfs, hexMap, mem, myHives, myPlayer, turn, maxTurns, hiveTarget, builderPick, hiveCostNat, acc)

def planAllBees(
  bees: List<&2, BeeBfs>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +mem: Mem.WorldMem,
  +myHives: List<&2, Hex.HiveInfo>,
  +myPlayer: U32,
  +turn: U32,
  +maxTurns: U32,
  +hiveTarget: Maybe<&2, HiveTarget>,
  +builderPick: Maybe<&2, BuilderPick>,
  +hiveCostNat: Nat,
  acc: PlanAcc
) -> PlanAcc:
  match bees:
    case Nil{}:
      acc
    case Con{BeeBfs{Hex.BeeInfo{c, cs, hasFlower}, bfs}, rest}:
      acc2 : PlanAcc = planOneBee(hasFlower, c, cs, bfs, hexMap, mem, myHives, myPlayer, turn, maxTurns, hiveTarget, builderPick, hiveCostNat, acc)
      planAllBees(rest, hexMap, mem, myHives, myPlayer, turn, maxTurns, hiveTarget, builderPick, hiveCostNat, acc2)

# ============================================================================
# ROI-Driven Hive Spawning (Preferring Adjacent Harvestable Fields)
# ============================================================================

def countMyAdjFieldsGo(
  fields: List<&2, Hex.Coords>,
  +memCells: Map<&2, Maybe<&2, Mem.MemCell>>,
  +myHives: List<&2, Hex.HiveInfo>,
  +turn: U32,
  +acc: U32
) -> U32:
  match fields:
    case Nil{}:
      acc
    case Con{+f, rest}:
      +active : Bool = U32.is_gt(Mem.estFlowersAt(memCells, Hex.coordsShow(f), turn), 0)
      +near : Bool = U32.is_le(minDistToHives(myHives, f), 2)
      ok : Bool = Bool.and(active, near)
      countMyAdjFieldsGo(rest, memCells, myHives, turn, Bool.pick(U32, ok, U32.add(acc, 1), acc))

def countHarvFieldsGo(fields: List<&2, Hex.Coords>, +memCells: Map<&2, Maybe<&2, Mem.MemCell>>, +turn: U32, +maxTurns: U32, +acc: U32) -> U32:
  match fields:
    case Nil{}:
      acc
    case Con{f, rest}:
      ok : Bool = Mem.isHarvestable(Mem.estFlowersAt(memCells, Hex.coordsShow(f), turn), turn, maxTurns)
      countHarvFieldsGo(rest, memCells, turn, maxTurns, Bool.pick(U32, ok, U32.add(acc, 1), acc))

def minBeesForNextHive(numHives: U32) -> U32:
  U32.min(16, U32.add(U32.mul(numHives, 3), 2))

def shouldSaveForHive(
  ht: Maybe<&2, HiveTarget>,
  numBees: U32,
  numHives: U32,
  myResources: U32,
  hiveCost: U32,
  turn: U32,
  +maxTurns: U32
) -> Bool:
  match ht:
    case None{}:
      False{}
    case Some{HiveTarget{c, cs, netAdj1, sc}}:
      goodSite : Bool = U32.is_ge(netAdj1, 2)
      enoughBees : Bool = U32.is_ge(numBees, minBeesForNextHive(numHives))
      needSave : Bool = U32.is_lt(myResources, hiveCost)
      timeOk : Bool = Bool.or(U32.is_zero(maxTurns), U32.is_lt(U32.add(turn, 220), maxTurns))
      Bool.and(goodSite, Bool.and(enoughBees, Bool.and(needSave, timeOk)))

def pickBestSpawnDirGo(
  dirs: List<&2, Hex.Direction>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +c: Hex.Coords,
  +reserved: List<&2, String>,
  +turn: U32,
  +maxTurns: U32,
  +bestScore: U32,
  +bestDir: Maybe<&2, Hex.Direction>
) -> Maybe<&2, Hex.Direction>:
  match dirs:
    case Nil{}:
      bestDir
    case Con{+d, rest}:
      +nxt : Hex.Coords = Hex.step(c, d)
      +k : String = Hex.coordsShow(nxt)
      +mcell : Maybe<&2, Hex.HexCell> = Hex.lookupCell(hexMap, k)
      +ok : Bool = Bool.and(Hex.isWalkableCell(mcell), Bool.not(Budget.strInList(k, reserved)))
      +sc : U32 = Bool.pick(
        U32,
        isStandingHarvestable(mcell, turn, maxTurns),
        3,
        Bool.pick(U32, Hex.cellHasFlowers(mcell), 2, 1))
      +better : Bool = Bool.and(ok, U32.is_gt(sc, bestScore))
      pickBestSpawnDirGo(
        rest, hexMap, c, reserved, turn, maxTurns,
        Bool.pick(U32, better, sc, bestScore),
        Bool.pick(Maybe<&2, Hex.Direction>, better, Some{d}, bestDir))

def planSpawnTrySpend(
  spent: Maybe<&2, Nat>,
  hc: Hex.Coords,
  hcs: String,
  +d: Hex.Direction,
  sp: Nat,
  ords: List<&2, PrioOrder>,
  res: List<&2, String>,
  clm: List<&2, String>,
  bud: Nat,
  cont: Nat -> PlanAcc -> PlanAcc
) -> PlanAcc:
  match spent:
    case None{}:
      PlanAcc{ords, res, clm, bud}
    case Some{bud2}:
      tgt : String = Hex.coordsShow(Hex.step(hc, d))
      ord : PrioOrder = PrioOrder{9, Hex.Order{"SPAWN", hcs, True{}, d}}
      cont(sp, PlanAcc{Con{ord, ords}, Con{tgt, res}, clm, bud2})

def planSpawnPickStep(
  md: Maybe<&2, Hex.Direction>,
  hc: Hex.Coords,
  hcs: String,
  beeCostNat: Nat,
  sp: Nat,
  ords: List<&2, PrioOrder>,
  res: List<&2, String>,
  clm: List<&2, String>,
  +bud: Nat,
  cont: Nat -> PlanAcc -> PlanAcc
) -> PlanAcc:
  match md:
    case None{}:
      cont(1n+sp, PlanAcc{ords, res, clm, bud})
    case Some{d}:
      planSpawnTrySpend(Budget.trySpend(bud, beeCostNat), hc, hcs, d, sp, ords, res, clm, bud, cont)

def planSpawnsGo(
  hives: List<&2, Hex.HiveInfo>,
  slots: Nat,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +beeCostNat: Nat,
  +turn: U32,
  +maxTurns: U32,
  acc: PlanAcc
) -> PlanAcc:
  match hives slots acc:
    case _ 0n acc2:
      acc2
    case Nil{} 1n+sp acc2:
      acc2
    case Con{Hex.HiveInfo{+hc, hcs}, rest} 1n+sp PlanAcc{ords, +res, clm, bud}:
      md : Maybe<&2, Hex.Direction> = pickBestSpawnDirGo(allDirs(), hexMap, hc, res, turn, maxTurns, 0, None{})
      planSpawnPickStep(
        md, hc, hcs, beeCostNat, sp, ords, res, clm, bud,
        s => a => planSpawnsGo(rest, s, hexMap, beeCostNat, turn, maxTurns, a))

def computeSpawnSlots(
  +turn: U32,
  +maxTurns: U32,
  +numBees: U32,
  +numHives: U32,
  +myClusterFields: U32,
  +harvFields: U32,
  savingForHive: Bool
) -> Nat:
  +lateGame : Bool = Bool.or(
    Bool.and(U32.is_gt(maxTurns, 0), U32.is_ge(U32.add(turn, 250), maxTurns)),
    Bool.and(U32.is_ge(turn, 380), U32.is_ge(numBees, 12)))
  +desiredRaw : U32 = U32.max(5, U32.min(18, U32.add(myClusterFields, 4)))
  +hiveCap : U32 = U32.add(U32.mul(numHives, 4), 3)
  +desired : U32 = U32.min(desiredRaw, hiveCap)
  needMoreWork : Bool = Bool.or(U32.is_lt(numBees, 5), Bool.or(U32.is_ge(harvFields, 3), U32.is_lt(turn, 100)))
  canSpawn : Bool = Bool.and(
    Bool.not(lateGame),
    Bool.and(Bool.not(savingForHive), Bool.and(U32.is_lt(numBees, desired), needMoreWork)))
  Bool.pick(Nat, canSpawn, U32.to_nat(U32.sub(desired, numBees)), 0n)

# ============================================================================
# Priority Order Sorting (Insertion Sort — Small Lists, Pure & Verified)
# ============================================================================

def insertPrioOrder(item: PrioOrder, sorted: List<&2, PrioOrder>) -> List<&2, PrioOrder>:
  match item sorted:
    case item Nil{}:
      Con{item, Nil{}}
    case PrioOrder{+p1, +o1} Con{PrioOrder{+p2, +o2}, +t}:
      Bool.pick(
        List<&2, PrioOrder>,
        U32.is_le(p1, p2),
        Con{PrioOrder{p1, o1}, Con{PrioOrder{p2, o2}, t}},
        Con{PrioOrder{p2, o2}, insertPrioOrder(PrioOrder{p1, o1}, t)})

def sortPrioOrders(xs: List<&2, PrioOrder>) -> List<&2, PrioOrder>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{h, t}:
      insertPrioOrder(h, sortPrioOrders(t))

def stripPrios(xs: List<&2, PrioOrder>) -> List<&2, Hex.Order>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{PrioOrder{p, o}, t}:
      Con{o, stripPrios(t)}

def finishPlanOrders(acc: PlanAcc) -> List<&2, Hex.Order>:
  match acc:
    case PlanAcc{ords, res, clm, bud}:
      stripPrios(sortPrioOrders(ords))

# ============================================================================
# Top-Level Pure Coordinated Planner
# ============================================================================

def planOrders(
  +state: Hex.FullGameState,
  +mem: Mem.WorldMem,
  +beeBfsList: List<&2, BeeBfs>
) -> List<&2, Hex.Order>:
  match state mem:
    case Hex.FullGameState{+turn, +maxTurns, +beeCost, +hiveCost, wallCost, +myPlayer, +myResources, +hexMap, cells, +myBees, +myHives} Mem.WorldMem{+memCells, kw, +kf, eh}:
      +numBees : U32 = U32.from_nat(List.length(&2, Hex.BeeInfo, myBees))
      +numHives : U32 = U32.from_nat(List.length(&2, Hex.HiveInfo, myHives))
      +hiveTarget : Maybe<&2, HiveTarget> = findBestHiveSite(state, mem)
      +readyForBuilder : Bool = Bool.and(
        U32.is_ge(numBees, minBeesForNextHive(numHives)),
        U32.is_ge(U32.add(myResources, 4), hiveCost))
      +activeHiveTarget : Maybe<&2, HiveTarget> = Bool.pick(Maybe<&2, HiveTarget>, readyForBuilder, hiveTarget, None{})
      +builderPick : Maybe<&2, BuilderPick> = pickHiveBuilderFor(activeHiveTarget, beeBfsList)
      acc0 : PlanAcc = PlanAcc{Nil{}, Nil{}, Nil{}, U32.to_nat(myResources)}
      acc1 : PlanAcc = planAllBees(
        beeBfsList, hexMap, mem, myHives, myPlayer, turn, maxTurns,
        activeHiveTarget, builderPick, U32.to_nat(hiveCost), acc0)
      activeF : U32 = countMyAdjFieldsGo(kf, memCells, myHives, turn, 0)
      harvF : U32 = countHarvFieldsGo(kf, memCells, turn, maxTurns, 0)
      saving : Bool = shouldSaveForHive(hiveTarget, numBees, numHives, myResources, hiveCost, turn, maxTurns)
      slots : Nat = computeSpawnSlots(turn, maxTurns, numBees, numHives, activeF, harvF, saving)
      acc2 : PlanAcc = planSpawnsGo(myHives, slots, hexMap, U32.to_nat(beeCost), turn, maxTurns, acc1)
      finishPlanOrders(acc2)
