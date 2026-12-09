import Base
import ./hex.bend as Hex
import ./policy.bend as Policy
import ./features.bend as Features

# ============================================================================
# Pairwise Greedy Assignment, Round-0 Action Execution & Verified Emission
# Mirrors train-go/pairwise/bot.go with provable budget, collision & validity
# ============================================================================

type ScoredPair is Data:
  ScoredPair{
    beeIdx: Nat,
    beeCoords: Hex.Coords,
    beeCoordStr: String,
    beeHasFlower: Bool,
    cand: Features.Candidate,
    score: F32
  }

type Assignment is Data:
  Assignment{
    beeIdx: Nat,
    beeCoords: Hex.Coords,
    beeCoordStr: String,
    beeHasFlower: Bool,
    cand: Features.Candidate
  }

type MoveReq is Data:
  MoveReq{
    beeIdx: Nat,
    beeCoords: Hex.Coords,
    beeCoordStr: String,
    beeHasFlower: Bool,
    targetCoords: Hex.Coords,
    targetStr: String,
    prio: U32
  }

type Bucket0State is Data:
  Bucket0State{
    attacks: List<&2, Hex.Order>,
    delivers: List<&2, Hex.Order>,
    builds: List<&2, Hex.Order>,
    pickups: List<&2, Hex.Order>,
    movers: List<&2, MoveReq>,
    remRes: U32
  }

type BestStep is Data:
  BestStep{
    found: Bool,
    dir: Hex.Direction,
    nbStr: String,
    bestScoreD: U32,
    bestRawD: U32,
    bestHex: U32
  }

type MovePassState is Data:
  MovePassState{
    occupied: Map<&2, Bool>,
    bfsCache: Map<&2, Maybe<&2, Map<&2, U32>>>,
    orders: List<&2, Hex.Order>,
    remaining: List<&2, MoveReq>
  }

type BestSpawn is Data:
  BestSpawn{
    found: Bool,
    hiveStr: String,
    dir: Hex.Direction,
    nbStr: String,
    score: U32
  }

type EmitResult is Data:
  EmitResult{remBudget: Nat, orders: List<&2, Hex.Order>}

# ============================================================================
# Order Cost, Target Reservation & Verified Emission (Formally Proven)
# ============================================================================

def trySpend(rem: Nat, cost: Nat) -> Maybe<&2, Nat>:
  match rem cost:
    case r 0n:
      Some{r}
    case 0n 1n+cp:
      None{}
    case 1n+rp 1n+cp:
      trySpend(rp, cp)

def orderCostMatch(isHive: Bool, isSpawn: Bool, hiveCost: Nat, beeCost: Nat) -> Nat:
  match isHive:
    case True{}:
      hiveCost
    case False{}:
      match isSpawn:
        case True{}:
          beeCost
        case False{}:
          0n

def orderCost(o: Hex.Order, hiveCost: Nat, beeCost: Nat) -> Nat:
  match o:
    case Hex.Order{+kind, coords, hasDir, dir}:
      orderCostMatch(
        String.eq(kind, "BUILD_HIVE"),
        String.eq(kind, "SPAWN"),
        hiveCost,
        beeCost)

def totalOrdersCost(orders: List<&2, Hex.Order>, +hiveCost: Nat, +beeCost: Nat) -> Nat:
  match orders:
    case Nil{}:
      0n
    case Con{o, rest}:
      Nat.add(orderCost(o, hiveCost, beeCost), totalOrdersCost(rest, hiveCost, beeCost))

def strInList(+s: String, xs: List<&2, String>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{h, t}:
      Bool.or(String.eq(s, h), strInList(s, t))

def targetOfParsedCoords(mc: Maybe<&2, Hex.Coords>, d: Hex.Direction) -> Maybe<&2, String>:
  match mc:
    case None{}:
      None{}
    case Some{c}:
      Some{Hex.coordsShow(Hex.step(c, d))}

def targetOfCoordStr(coordStr: String, d: Hex.Direction) -> Maybe<&2, String>:
  targetOfParsedCoords(Hex.coordsParse(coordStr), d)

def orderTarget(o: Hex.Order) -> Maybe<&2, String>:
  match o:
    case Hex.Order{+kind, coords, hasDir, dir}:
      isMove : Bool = String.eq(kind, "MOVE")
      isSpawn : Bool = String.eq(kind, "SPAWN")
      claims : Bool = Bool.and(hasDir, Bool.or(isMove, isSpawn))
      Bool.pick(Maybe<&2, String>, claims, targetOfCoordStr(coords, dir), None{})

def isTargetReserved(mt: Maybe<&2, String>, reserved: List<&2, String>) -> Bool:
  match mt:
    case None{}:
      False{}
    case Some{t}:
      strInList(t, reserved)

def addReserved(mt: Maybe<&2, String>, reserved: List<&2, String>) -> List<&2, String>:
  match mt:
    case None{}:
      reserved
    case Some{t}:
      Con{t, reserved}

def ordersNoTargetCollisions(orders: List<&2, Hex.Order>, +seen: List<&2, String>) -> Bool:
  match orders:
    case Nil{}:
      True{}
    case Con{+o, rest}:
      Bool.and(
        Bool.not(isTargetReserved(orderTarget(o), seen)),
        ordersNoTargetCollisions(rest, addReserved(orderTarget(o), seen)))

def allValidOrders(orders: List<&2, Hex.Order>) -> Bool:
  match orders:
    case Nil{}:
      True{}
    case Con{o, rest}:
      Bool.and(Hex.isValidOrder(o), allValidOrders(rest))

def prependOrder(o: Hex.Order, res: EmitResult) -> EmitResult:
  match res:
    case EmitResult{rem, ords}:
      EmitResult{rem, Con{o, ords}}

def emitOrderSpend(
  spent: Maybe<&2, Nat>,
  +o: Hex.Order,
  rem: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> EmitResult
) -> EmitResult:
  match spent:
    case None{}:
      tail(rem, reserved)
    case Some{rem2}:
      prependOrder(o, tail(rem2, addReserved(orderTarget(o), reserved)))

def emitOrderCheck(
  ok: Bool,
  +o: Hex.Order,
  +rem: Nat,
  hiveCost: Nat,
  beeCost: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> EmitResult
) -> EmitResult:
  match ok:
    case False{}:
      tail(rem, reserved)
    case True{}:
      emitOrderSpend(trySpend(rem, orderCost(o, hiveCost, beeCost)), o, rem, reserved, tail)

def emitVerifiedOrders(
  rawOrders: List<&2, Hex.Order>,
  +rem: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +reserved: List<&2, String>
) -> EmitResult:
  match rawOrders:
    case Nil{}:
      EmitResult{rem, Nil{}}
    case Con{+o, rest}:
      ok : Bool = Bool.and(
        Hex.isValidOrder(o),
        Bool.not(isTargetReserved(orderTarget(o), reserved)))
      emitOrderCheck(
        ok,
        o,
        rem,
        hiveCost,
        beeCost,
        reserved,
        r => res2 => emitVerifiedOrders(rest, r, hiveCost, beeCost, res2))

def emitResultOrders(res: EmitResult) -> List<&2, Hex.Order>:
  match res:
    case EmitResult{rem, ords}:
      ords

# ============================================================================
# Insertion Sort for ScoredPairs (score desc, beeIdx asc)
# ============================================================================

def pairBetter(a: ScoredPair, b: ScoredPair) -> Bool:
  match a b:
    case ScoredPair{bi1, bc1, bs1, hf1, c1, +s1} ScoredPair{bi2, bc2, bs2, hf2, c2, +s2}:
      Bool.or(
        Policy.f32Better(s1, s2),
        Bool.and(Bool.not(Policy.f32Better(s2, s1)), Nat.is_lt(bi1, bi2)))

def splitPairs(xs: List<&2, ScoredPair>, a: List<&2, ScoredPair>, b: List<&2, ScoredPair>) -> List<&2, ScoredPair> & List<&2, ScoredPair>:
  match xs:
    case Nil{}:
      (a, b)
    case Con{x, Nil{}}:
      (Con{x, a}, b)
    case Con{x, Con{y, rest}}:
      splitPairs(rest, Con{x, a}, Con{y, b})

def mergePairsBranch(
  takeX: Bool,
  kTrue: Unit -> List<&2, ScoredPair>,
  kFalse: Unit -> List<&2, ScoredPair>
) -> List<&2, ScoredPair>:
  match takeX:
    case True{}:
      kTrue(Unit{})
    case False{}:
      kFalse(Unit{})

def mergePairs(xs: List<&2, ScoredPair>, ys: List<&2, ScoredPair>) -> List<&2, ScoredPair>:
  match xs ys:
    case Nil{} b:
      b
    case a Nil{}:
      a
    case Con{+x, +xr} Con{+y, +yr}:
      mergePairsBranch(
        pairBetter(x, y),
        u => Con{x, mergePairs(xr, Con{y, yr})},
        u => Con{y, mergePairs(Con{x, xr}, yr)})

def mergeSortSplit(
  p: List<&2, ScoredPair> & List<&2, ScoredPair>,
  k: List<&2, ScoredPair> -> List<&2, ScoredPair> -> List<&2, ScoredPair>
) -> List<&2, ScoredPair>:
  (a, b) = p
  k(a, b)

def mergeSortPairsGo(fuel: Nat, xs: List<&2, ScoredPair>) -> List<&2, ScoredPair>:
  match fuel xs:
    case 0n l:
      l
    case 1n+p Nil{}:
      Nil{}
    case 1n+p Con{x, Nil{}}:
      Con{x, Nil{}}
    case 1n+p Con{x, Con{y, rest}}:
      +p2 : Nat = p
      mergeSortSplit(
        splitPairs(Con{x, Con{y, rest}}, Nil{}, Nil{}),
        a => b => mergePairs(mergeSortPairsGo(p2, a), mergeSortPairsGo(p2, b)))

def sortScoredPairs(xs: List<&2, ScoredPair>) -> List<&2, ScoredPair>:
  mergeSortPairsGo(16n, xs)

# ============================================================================
# Global Non-Conflicting Greedy Assignment + Fallback
# ============================================================================

type GreedyState is Data:
  GreedyState{
    assignedBees: Map<&2, Bool>,
    usedTargets: Map<&2, U32>,
    hiveSitesUsed: U32,
    acc: List<&2, Assignment>
  }

def isHiveSiteKind(kind: Features.TargetKind) -> Bool:
  match kind:
    case Features.TargetHiveSite{}:
      True{}
    case _:
      False{}

def greedyAssignStep(
  take: Bool,
  p: ScoredPair,
  beeKey: String,
  tKey: String,
  curUsed: U32,
  isHiveSite: Bool,
  assignedBees: Map<&2, Bool>,
  usedTargets: Map<&2, U32>,
  +hiveSitesUsed: U32,
  acc: List<&2, Assignment>
) -> GreedyState:
  match take:
    case False{}:
      GreedyState{assignedBees, usedTargets, hiveSitesUsed, acc}
    case True{}:
      match p:
        case ScoredPair{bi, bc, bs, hf, cand, sc}:
          ab2 : Map<&2, Bool> = Map.set(&2, Bool, assignedBees, beeKey, True{})
          ut2 : Map<&2, U32> = Map.set(&2, U32, usedTargets, tKey, U32.add(curUsed, 1))
          hsu2 : U32 = Bool.pick(U32, isHiveSite, U32.add(hiveSitesUsed, 1), hiveSitesUsed)
          GreedyState{ab2, ut2, hsu2, Con{Assignment{bi, bc, bs, hf, cand}, acc}}

def greedyAssignOne(p: ScoredPair, capSingleHive: Bool, st: GreedyState) -> GreedyState:
  match p st:
    case ScoredPair{+bi, bc, bs, hf, Features.Candidate{+kind, tc, +tstr, feats, +cap}, sc} GreedyState{+assignedBees, +usedTargets, +hiveSitesUsed, acc}:
      +beeKey : String = U32.show(U32.from_nat(bi))
      +tKey : String = Features.targetKey(kind, tstr)
      already : Bool = Features.lookupBool(assignedBees, beeKey)
      +curUsed : U32 = Features.lookupU32(usedTargets, tKey, 0)
      +isHS : Bool = isHiveSiteKind(kind)
      hiveBlocked : Bool = Bool.and(capSingleHive, Bool.and(isHS, U32.is_ge(hiveSitesUsed, 1)))
      canTake : Bool = Bool.and(Bool.not(already), Bool.and(Bool.not(hiveBlocked), U32.is_lt(curUsed, U32.from_nat(cap))))
      greedyAssignStep(canTake, ScoredPair{bi, bc, bs, hf, Features.Candidate{kind, tc, tstr, feats, cap}, sc}, beeKey, tKey, curUsed, isHS, assignedBees, usedTargets, hiveSitesUsed, acc)

def greedyAssignGo(pairs: List<&2, ScoredPair>, +capSingleHive: Bool, st: GreedyState) -> GreedyState:
  match pairs:
    case Nil{}:
      st
    case Con{p, rest}:
      greedyAssignGo(rest, capSingleHive, greedyAssignOne(p, capSingleHive, st))

# Fallback: since sortedPairs is already sorted by score descending, the first pair
# for an unassigned bee with cap > 1 (or first pair overall) is its highest-scoring!
def orElseAssign(cur: Maybe<&2, Assignment>, fallback: Assignment) -> Maybe<&2, Assignment>:
  match cur:
    case Some{a}:
      Some{a}
    case None{}:
      Some{fallback}

def findFallbackStep(
  isMatch: Bool,
  isMulti: Bool,
  a: Assignment,
  bestAny: Maybe<&2, Assignment>
) -> Maybe<&2, Assignment>:
  match isMatch isMulti:
    case False{} _:
      bestAny
    case True{} True{}:
      Some{a}
    case True{} False{}:
      orElseAssign(bestAny, a)

def findFallbackForBee(
  pairs: List<&2, ScoredPair>,
  +wantBee: Nat,
  bestAny: Maybe<&2, Assignment>
) -> Maybe<&2, Assignment>:
  match pairs:
    case Nil{}:
      bestAny
    case Con{ScoredPair{+bi, bc, bs, hf, Features.Candidate{kind, tc, tstr, feats, +cap}, sc}, rest}:
      +isMatch : Bool = Nat.is_eq(bi, wantBee)
      +isMulti : Bool = Nat.is_gt(cap, 1n)
      +best2 : Maybe<&2, Assignment> = findFallbackStep(isMatch, isMulti, Assignment{bi, bc, bs, hf, Features.Candidate{kind, tc, tstr, feats, cap}}, bestAny)
      Bool.pick(
        Maybe<&2, Assignment>,
        Bool.and(isMatch, isMulti),
        best2,
        findFallbackForBee(rest, wantBee, best2))

def consMaybeAssign(ma: Maybe<&2, Assignment>, xs: List<&2, Assignment>) -> List<&2, Assignment>:
  match ma:
    case None{}:
      xs
    case Some{a}:
      Con{a, xs}

def addFallbackIfMissing(
  already: Bool,
  bi: Nat,
  sortedPairs: List<&2, ScoredPair>,
  acc: List<&2, Assignment>
) -> List<&2, Assignment>:
  match already:
    case True{}:
      acc
    case False{}:
      consMaybeAssign(findFallbackForBee(sortedPairs, bi, None{}), acc)

def addFallbacksGo(
  bees: List<&2, Hex.BeeInfo>,
  +beeIdx: Nat,
  +assignedBees: Map<&2, Bool>,
  +sortedPairs: List<&2, ScoredPair>,
  acc: List<&2, Assignment>
) -> List<&2, Assignment>:
  match bees:
    case Nil{}:
      acc
    case Con{bee, rest}:
      beeKey : String = U32.show(U32.from_nat(beeIdx))
      acc2 : List<&2, Assignment> = addFallbackIfMissing(Features.lookupBool(assignedBees, beeKey), beeIdx, sortedPairs, acc)
      addFallbacksGo(rest, 1n+beeIdx, assignedBees, sortedPairs, acc2)

def finishGreedyAssignment(
  bees: List<&2, Hex.BeeInfo>,
  sorted: List<&2, ScoredPair>,
  gs: GreedyState
) -> List<&2, Assignment>:
  match gs:
    case GreedyState{assignedBees, usedTargets, hiveSitesUsed, acc}:
      addFallbacksGo(bees, 0n, assignedBees, sorted, acc)

def runGreedyAssignment(
  bees: List<&2, Hex.BeeInfo>,
  pairs: List<&2, ScoredPair>,
  capSingleHive: Bool
) -> List<&2, Assignment>:
  +sorted : List<&2, ScoredPair> = sortScoredPairs(pairs)
  finishGreedyAssignment(bees, sorted, greedyAssignGo(sorted, capSingleHive, GreedyState{Features.emptyBoolMap(), Features.emptyU32Map(), 0, Nil{}}))

# ============================================================================
# Bucket 0: Immediate In-Place Actions (ATTACK, DELIVER, BUILD_HIVE, PICKUP)
# ============================================================================

def coordsEq(a: Hex.Coords, b: Hex.Coords) -> Bool:
  Nat.is_eq(Hex.hexDistance(a, b), 0n)

def dirBetweenGo(dirs: List<&2, Hex.Direction>, +a: Hex.Coords, +b: Hex.Coords) -> Maybe<&2, Hex.Direction>:
  match dirs:
    case Nil{}:
      None{}
    case Con{+d, rest}:
      Bool.pick(
        Maybe<&2, Hex.Direction>,
        coordsEq(Hex.step(a, d), b),
        Some{d},
        dirBetweenGo(rest, a, b))

def dirBetween(a: Hex.Coords, b: Hex.Coords) -> Maybe<&2, Hex.Direction>:
  dirBetweenGo(Features.allDirs(), a, b)

def bucket0AttackDir(
  md: Maybe<&2, Hex.Direction>,
  bi: Nat,
  bc: Hex.Coords,
  +bs: String,
  hf: Bool,
  tc: Hex.Coords,
  ts: String,
  st: Bucket0State
) -> Bucket0State:
  match md st:
    case Some{d} Bucket0State{att, deliv, bld, pick, mov, remRes}:
      Bucket0State{Con{Hex.Order{"ATTACK", bs, True{}, d}, att}, deliv, bld, pick, mov, remRes}
    case None{} Bucket0State{att, deliv, bld, pick, mov, remRes}:
      Bucket0State{att, deliv, bld, pick, Con{MoveReq{bi, bc, bs, hf, tc, ts, 2}, mov}, remRes}

def bucket0Enemy(
  isAdj: Bool,
  bi: Nat,
  +bc: Hex.Coords,
  bs: String,
  hf: Bool,
  +tc: Hex.Coords,
  ts: String,
  st: Bucket0State
) -> Bucket0State:
  match isAdj:
    case True{}:
      bucket0AttackDir(dirBetween(bc, tc), bi, bc, bs, hf, tc, ts, st)
    case False{}:
      match st:
        case Bucket0State{att, deliv, bld, pick, mov, remRes}:
          Bucket0State{att, deliv, bld, pick, Con{MoveReq{bi, bc, bs, hf, tc, ts, 2}, mov}, remRes}

def bucket0Deliver(
  isDeliv: Bool,
  isAdj: Bool,
  bi: Nat,
  bc: Hex.Coords,
  bs: String,
  hf: Bool,
  tc: Hex.Coords,
  ts: String,
  st: Bucket0State
) -> Bucket0State:
  match isDeliv isAdj st:
    case False{} _ s:
      s
    case True{} True{} Bucket0State{att, deliv, bld, pick, mov, remRes}:
      Bucket0State{att, Con{Hex.Order{"FORAGE", bs, False{}, Hex.DirE{}}, deliv}, bld, pick, mov, U32.add(remRes, 1)}
    case True{} False{} Bucket0State{att, deliv, bld, pick, mov, remRes}:
      Bucket0State{att, deliv, bld, pick, Con{MoveReq{bi, bc, bs, hf, tc, ts, 3}, mov}, remRes}

def bucket0BuildAfford(
  canBuild: Bool,
  bs: String,
  hiveCost: U32,
  st: Bucket0State
) -> Bucket0State:
  match canBuild st:
    case False{} s:
      s
    case True{} Bucket0State{att, deliv, bld, pick, mov, remRes}:
      Bucket0State{att, deliv, Con{Hex.Order{"BUILD_HIVE", bs, False{}, Hex.DirE{}}, bld}, pick, mov, U32.sub(remRes, hiveCost)}

def bucket0HiveSite(
  sameCell: Bool,
  bi: Nat,
  bc: Hex.Coords,
  +bs: String,
  hf: Bool,
  tc: Hex.Coords,
  ts: String,
  +hiveCost: U32,
  st: Bucket0State
) -> Bucket0State:
  match sameCell st:
    case True{} Bucket0State{att, deliv, bld, pick, mov, +remRes}:
      bucket0BuildAfford(U32.is_ge(remRes, hiveCost), bs, hiveCost, Bucket0State{att, deliv, bld, pick, mov, remRes})
    case False{} Bucket0State{att, deliv, bld, pick, mov, remRes}:
      Bucket0State{att, deliv, bld, pick, Con{MoveReq{bi, bc, bs, hf, tc, ts, 2}, mov}, remRes}

def cellHarvestable(cell: Maybe<&2, Hex.HexCell>, drainMode: Bool) -> Bool:
  match cell:
    case None{}:
      False{}
    case Some{Hex.HexCell{coords, cs, terrain, +flowers, entKind, entPlayer, hasFlower}}:
      match terrain:
        case Hex.TerrainField{}:
          Bool.or(U32.is_gt(flowers, 1), Bool.and(drainMode, U32.is_gt(flowers, 0)))
        case _:
          False{}

def bucket0Field(
  sameCell: Bool,
  canPick: Bool,
  bi: Nat,
  bc: Hex.Coords,
  +bs: String,
  hf: Bool,
  tc: Hex.Coords,
  ts: String,
  st: Bucket0State
) -> Bucket0State:
  match sameCell canPick st:
    case True{} True{} Bucket0State{att, deliv, bld, pick, mov, remRes}:
      Bucket0State{att, deliv, bld, Con{Hex.Order{"FORAGE", bs, False{}, Hex.DirE{}}, pick}, mov, remRes}
    case True{} False{} s:
      # Strict 1-flower regrowth conservation before drainMode: stay/camp without destroying field
      s
    case False{} _ Bucket0State{att, deliv, bld, pick, mov, remRes}:
      Bucket0State{att, deliv, bld, pick, Con{MoveReq{bi, bc, bs, hf, tc, ts, 1}, mov}, remRes}

def bucket0Frontier(
  sameCell: Bool,
  bi: Nat,
  bc: Hex.Coords,
  bs: String,
  hf: Bool,
  tc: Hex.Coords,
  ts: String,
  st: Bucket0State
) -> Bucket0State:
  match sameCell st:
    case True{} s:
      s
    case False{} Bucket0State{att, deliv, bld, pick, mov, remRes}:
      Bucket0State{att, deliv, bld, pick, Con{MoveReq{bi, bc, bs, hf, tc, ts, 0}, mov}, remRes}

def bucket0ByKind(
  kind: Features.TargetKind,
  isAdj: Bool,
  sameCell: Bool,
  bi: Nat,
  bc: Hex.Coords,
  +bs: String,
  +hf: Bool,
  tc: Hex.Coords,
  +ts: String,
  ownHiveMap: Map<&2, Bool>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  hiveCost: U32,
  drainMode: Bool,
  st0: Bucket0State
) -> Bucket0State:
  match kind:
    case Features.TargetEnemyCarry{}:
      bucket0Enemy(isAdj, bi, bc, bs, hf, tc, ts, st0)
    case Features.TargetEnemyEmpty{}:
      bucket0Enemy(isAdj, bi, bc, bs, hf, tc, ts, st0)
    case Features.TargetDeliverOrStay{}:
      bucket0Deliver(Bool.and(hf, Features.lookupBool(ownHiveMap, ts)), isAdj, bi, bc, bs, hf, tc, ts, st0)
    case Features.TargetHiveSite{}:
      bucket0HiveSite(sameCell, bi, bc, bs, hf, tc, ts, hiveCost, st0)
    case Features.TargetField{}:
      bucket0Field(sameCell, cellHarvestable(Hex.lookupCell(hexMap, bs), drainMode), bi, bc, bs, hf, tc, ts, st0)
    case Features.TargetFrontier{}:
      bucket0Frontier(sameCell, bi, bc, bs, hf, tc, ts, st0)

def bucket0One(
  a: Assignment,
  +ownHiveMap: Map<&2, Bool>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +hiveCost: U32,
  +drainMode: Bool,
  st: Bucket0State
) -> Bucket0State:
  match a st:
    case Assignment{bi, +bc, +bs, hf, Features.Candidate{kind, +tc, +ts, feats, cap}} Bucket0State{att, deliv, bld, pick, mov, remRes}:
      isAdj : Bool = Nat.is_eq(Hex.hexDistance(bc, tc), 1n)
      sameCell : Bool = String.eq(bs, ts)
      st0 : Bucket0State = Bucket0State{att, deliv, bld, pick, mov, remRes}
      bucket0ByKind(kind, isAdj, sameCell, bi, bc, bs, hf, tc, ts, ownHiveMap, hexMap, hiveCost, drainMode, st0)

def runBucket0(
  assigns: List<&2, Assignment>,
  +ownHiveMap: Map<&2, Bool>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +hiveCost: U32,
  +drainMode: Bool,
  st: Bucket0State
) -> Bucket0State:
  match assigns:
    case Nil{}:
      st
    case Con{a, rest}:
      runBucket0(rest, ownHiveMap, hexMap, hiveCost, drainMode, bucket0One(a, ownHiveMap, hexMap, hiveCost, drainMode, st))

# ============================================================================
# Bucket 1: 2-Pass BFS-Guided Movement (collision-free)
# ============================================================================

def moverBetter(a: MoveReq, b: MoveReq) -> Bool:
  match a b:
    case MoveReq{bi1, bc1, bs1, hf1, tc1, ts1, +p1} MoveReq{bi2, bc2, bs2, hf2, tc2, ts2, +p2}:
      +d1 : Nat = Hex.hexDistance(bc1, tc1)
      +d2 : Nat = Hex.hexDistance(bc2, tc2)
      Bool.or(
        U32.is_gt(p1, p2),
        Bool.and(
          U32.is_eq(p1, p2),
          Bool.or(
            Nat.is_lt(d1, d2),
            Bool.and(Nat.is_eq(d1, d2), Nat.is_lt(bi1, bi2)))))

def insertMover(m: MoveReq, xs: List<&2, MoveReq>) -> List<&2, MoveReq>:
  match xs:
    case Nil{}:
      Con{m, Nil{}}
    case Con{+h, +t}:
      +it : MoveReq = m
      Bool.pick(
        List<&2, MoveReq>,
        moverBetter(it, h),
        Con{it, Con{h, t}},
        Con{h, insertMover(it, t)})

def sortMovers(xs: List<&2, MoveReq>) -> List<&2, MoveReq>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{h, t}:
      insertMover(h, sortMovers(t))

def revMovers(xs: List<&2, MoveReq>, acc: List<&2, MoveReq>) -> List<&2, MoveReq>:
  match xs:
    case Nil{}:
      acc
    case Con{h, t}:
      revMovers(t, Con{h, acc})

def initOccupiedBees(bees: List<&2, Hex.BeeInfo>, m: Map<&2, Bool>) -> Map<&2, Bool>:
  match bees:
    case Nil{}:
      m
    case Con{Hex.BeeInfo{c, cs, hf}, rest}:
      initOccupiedBees(rest, Map.set(&2, Bool, m, cs, True{}))

def initOccupiedEnemies(enemies: List<&2, Features.EnemyBeeInfo>, m: Map<&2, Bool>) -> Map<&2, Bool>:
  match enemies:
    case Nil{}:
      m
    case Con{Features.EnemyBeeInfo{c, cs, hf}, rest}:
      initOccupiedEnemies(rest, Map.set(&2, Bool, m, cs, True{}))

def getOrComputeBfsGot(
  cache2: Map<&2, Maybe<&2, Map<&2, U32>>>,
  got: Maybe<&2, Map<&2, U32>>,
  memCells: Map<&2, Maybe<&2, Features.MemCell>>,
  targetCoords: Hex.Coords,
  targetStr: String
) -> Map<&2, Maybe<&2, Map<&2, U32>>> & Map<&2, U32>:
  match got:
    case Some{dmap}:
      (cache2, dmap)
    case None{}:
      +dmap : Map<&2, U32> = Features.bfsFrom(memCells, targetCoords, 22n)
      (Map.set(&2, Maybe<&2, Map<&2, U32>>, cache2, targetStr, Some{dmap}), dmap)

def getOrComputeBfsPair(
  pair: Map<&2, Maybe<&2, Map<&2, U32>>> & Maybe<&2, Map<&2, U32>>,
  memCells: Map<&2, Maybe<&2, Features.MemCell>>,
  targetCoords: Hex.Coords,
  targetStr: String
) -> Map<&2, Maybe<&2, Map<&2, U32>>> & Map<&2, U32>:
  (cache2, got) = pair
  getOrComputeBfsGot(cache2, got, memCells, targetCoords, targetStr)

def getOrComputeTargetBfs(
  cache: Map<&2, Maybe<&2, Map<&2, U32>>>,
  memCells: Map<&2, Maybe<&2, Features.MemCell>>,
  targetCoords: Hex.Coords,
  +targetStr: String
) -> Map<&2, Maybe<&2, Map<&2, U32>>> & Map<&2, U32>:
  getOrComputeBfsPair(Map.get(Maybe<&2, Map<&2, U32>>, None{}, cache, targetStr), memCells, targetCoords, targetStr)

def considerMoveDir(
  blocked: Bool,
  d: Hex.Direction,
  +nc: Hex.Coords,
  +nstr: String,
  targetCoords: Hex.Coords,
  tBFS: Map<&2, U32>,
  +curD: U32,
  +allowDetour: Bool,
  +hasFlower: Bool,
  enemyAdjMap: Map<&2, Bool>,
  best: BestStep
) -> BestStep:
  match blocked best:
    case True{} b:
      b
    case False{} BestStep{found, bDir, bNb, +bScoreD, bRawD, +bHex}:
      +rawD : U32 = Features.lookupU32(tBFS, Hex.coordsKey(nc), 999)
      +allowed : Bool = Bool.pick(
        Bool,
        allowDetour,
        U32.is_le(rawD, U32.add(curD, 1)),
        U32.is_lt(rawD, curD))
      pen : U32 = Bool.pick(
        U32,
        Bool.and(hasFlower, Features.lookupBool(enemyAdjMap, nstr)),
        3,
        0)
      +scoreD : U32 = U32.add(rawD, pen)
      +hd : U32 = U32.from_nat(Hex.hexDistance(nc, targetCoords))
      better : Bool = Bool.and(
        allowed,
        Bool.or(
          U32.is_lt(scoreD, bScoreD),
          Bool.and(U32.is_eq(scoreD, bScoreD), U32.is_lt(hd, bHex))))
      Bool.pick(
        BestStep,
        better,
        BestStep{True{}, d, nstr, scoreD, rawD, hd},
        BestStep{found, bDir, bNb, bScoreD, bRawD, bHex})

def pickBestMoveStep(
  dirs: List<&2, Hex.Direction>,
  +beeCoords: Hex.Coords,
  +targetCoords: Hex.Coords,
  +memCells: Map<&2, Maybe<&2, Features.MemCell>>,
  +occupied: Map<&2, Bool>,
  +tBFS: Map<&2, U32>,
  +curD: U32,
  +allowDetour: Bool,
  +hasFlower: Bool,
  +enemyAdjMap: Map<&2, Bool>,
  best: BestStep
) -> BestStep:
  match dirs:
    case Nil{}:
      best
    case Con{+d, rest}:
      +nc : Hex.Coords = Hex.step(beeCoords, d)
      +nstr : String = Hex.coordsShow(nc)
      blocked : Bool = Bool.or(
        Features.isBlockedKey(memCells, Hex.coordsKey(nc)),
        Features.lookupBool(occupied, nstr))
      best2 : BestStep = considerMoveDir(blocked, d, nc, nstr, targetCoords, tBFS, curD, allowDetour, hasFlower, enemyAdjMap, best)
      pickBestMoveStep(rest, beeCoords, targetCoords, memCells, occupied, tBFS, curD, allowDetour, hasFlower, enemyAdjMap, best2)

def commitMoveStep(
  okMove: Bool,
  dir: Hex.Direction,
  nbStr: String,
  mr: MoveReq,
  occupied: Map<&2, Bool>,
  cache2: Map<&2, Maybe<&2, Map<&2, U32>>>,
  orders: List<&2, Hex.Order>,
  rem: List<&2, MoveReq>
) -> MovePassState:
  match okMove mr:
    case True{} MoveReq{bi, bc, +bs, hf, tc, ts, prio}:
      occ1 : Map<&2, Bool> = Map.set(&2, Bool, occupied, bs, False{})
      occ2 : Map<&2, Bool> = Map.set(&2, Bool, occ1, nbStr, True{})
      MovePassState{occ2, cache2, Con{Hex.Order{"MOVE", bs, True{}, dir}, orders}, rem}
    case False{} mr2:
      MovePassState{occupied, cache2, orders, Con{mr2, rem}}

def applyBestMoveStep(
  step: BestStep,
  mr: MoveReq,
  allowDetour: Bool,
  +curD: U32,
  occupied: Map<&2, Bool>,
  cache2: Map<&2, Maybe<&2, Map<&2, U32>>>,
  orders: List<&2, Hex.Order>,
  rem: List<&2, MoveReq>
) -> MovePassState:
  match step:
    case BestStep{found, dir, nbStr, bestScoreD, +bestRawD, bestHex}:
      okMove : Bool = Bool.and(
        found,
        Bool.or(
          U32.is_lt(bestRawD, curD),
          Bool.and(allowDetour, U32.is_le(bestRawD, U32.add(curD, 1)))))
      commitMoveStep(okMove, dir, nbStr, mr, occupied, cache2, orders, rem)

def moveOneWithBfs(
  mr: MoveReq,
  +allowDetour: Bool,
  memCells: Map<&2, Maybe<&2, Features.MemCell>>,
  +occupied: Map<&2, Bool>,
  enemyAdjMap: Map<&2, Bool>,
  cachePair: Map<&2, Maybe<&2, Map<&2, U32>>> & Map<&2, U32>,
  orders: List<&2, Hex.Order>,
  rem: List<&2, MoveReq>
) -> MovePassState:
  match mr:
    case MoveReq{bi, +bc, +bs, +hf, +tc, ts, prio}:
      (cache2, +tBFS) = cachePair
      +curD : U32 = Features.lookupU32(tBFS, Hex.coordsKey(bc), 999)
      best : BestStep = pickBestMoveStep(Features.allDirs(), bc, tc, memCells, occupied, tBFS, curD, allowDetour, hf, enemyAdjMap, BestStep{False{}, Hex.DirE{}, "", 9999, 9999, 999})
      applyBestMoveStep(best, MoveReq{bi, bc, bs, hf, tc, ts, prio}, allowDetour, curD, occupied, cache2, orders, rem)

def getTargetOrHiveBfs(
  useHive: Bool,
  cache: Map<&2, Maybe<&2, Map<&2, U32>>>,
  memCells: Map<&2, Maybe<&2, Features.MemCell>>,
  dHive: Map<&2, U32>,
  targetCoords: Hex.Coords,
  targetStr: String
) -> Map<&2, Maybe<&2, Map<&2, U32>>> & Map<&2, U32>:
  match useHive:
    case True{}:
      (cache, dHive)
    case False{}:
      getOrComputeTargetBfs(cache, memCells, targetCoords, targetStr)

def runMovePass(
  movers: List<&2, MoveReq>,
  +allowDetour: Bool,
  +memCells: Map<&2, Maybe<&2, Features.MemCell>>,
  +dHive: Map<&2, U32>,
  +enemyAdjMap: Map<&2, Bool>,
  st: MovePassState
) -> MovePassState:
  match movers st:
    case Nil{} s:
      s
    case Con{MoveReq{bi, bc, bs, hf, +tc, +ts, +prio}, rest} MovePassState{occ, cache, orders, rem}:
      st2 : MovePassState = moveOneWithBfs(
        MoveReq{bi, bc, bs, hf, tc, ts, prio},
        allowDetour,
        memCells,
        occ,
        enemyAdjMap,
        getTargetOrHiveBfs(U32.is_eq(prio, 3), cache, memCells, dHive, tc, ts),
        orders,
        rem)
      runMovePass(rest, allowDetour, memCells, dHive, enemyAdjMap, st2)

def finishMovesPass3(st3: MovePassState) -> Map<&2, Bool> & List<&2, Hex.Order>:
  match st3:
    case MovePassState{occ3, cache3, orders3, rem3}:
      (occ3, orders3)

def runMovesPass3(st2: MovePassState, memCells: Map<&2, Maybe<&2, Features.MemCell>>, dHive: Map<&2, U32>, enemyAdjMap: Map<&2, Bool>) -> Map<&2, Bool> & List<&2, Hex.Order>:
  match st2:
    case MovePassState{occ2, cache2, orders2, rem2}:
      finishMovesPass3(runMovePass(revMovers(rem2, Nil{}), True{}, memCells, dHive, enemyAdjMap, MovePassState{occ2, cache2, orders2, Nil{}}))

def runMovesPass2(st1: MovePassState, +memCells: Map<&2, Maybe<&2, Features.MemCell>>, +dHive: Map<&2, U32>, +enemyAdjMap: Map<&2, Bool>) -> Map<&2, Bool> & List<&2, Hex.Order>:
  match st1:
    case MovePassState{occ1, cache1, orders1, rem1}:
      runMovesPass3(runMovePass(revMovers(rem1, Nil{}), False{}, memCells, dHive, enemyAdjMap, MovePassState{occ1, cache1, orders1, Nil{}}), memCells, dHive, enemyAdjMap)

def runMoves3Pass(
  movers: List<&2, MoveReq>,
  +memCells: Map<&2, Maybe<&2, Features.MemCell>>,
  +dHive: Map<&2, U32>,
  +enemyAdjMap: Map<&2, Bool>,
  occupied0: Map<&2, Bool>
) -> Map<&2, Bool> & List<&2, Hex.Order>:
  sorted : List<&2, MoveReq> = sortMovers(movers)
  emptyCache : Map<&2, Maybe<&2, Map<&2, U32>>> = Map.new(&2, Maybe<&2, Map<&2, U32>>)
  runMovesPass2(runMovePass(sorted, False{}, memCells, dHive, enemyAdjMap, MovePassState{occupied0, emptyCache, Nil{}, Nil{}}), memCells, dHive, enemyAdjMap)

# ============================================================================
# Bucket 2: SPAWN via MacroNet + Safety Rails
# ============================================================================

def considerSpawnDir(
  blocked: Bool,
  d: Hex.Direction,
  nc: Hex.Coords,
  +nstr: String,
  hstr: String,
  estFlowersMap: Map<&2, U32>,
  ownBeeMap: Map<&2, Bool>,
  best: BestSpawn
) -> BestSpawn:
  match blocked best:
    case True{} b:
      b
    case False{} BestSpawn{+found, bHive, bDir, bNb, +bScore}:
      flBonus : U32 = Bool.pick(U32, U32.is_gt(Features.lookupU32(estFlowersMap, nstr, 0), 0), 3, 0)
      adjCnt : U32 = Features.adjFriendlyBeesCount(Features.allDirs(), nc, ownBeeMap)
      +sc : U32 = U32.sub(U32.add(10, flBonus), U32.min(adjCnt, 10))
      better : Bool = Bool.or(Bool.not(found), U32.is_gt(sc, bScore))
      Bool.pick(
        BestSpawn,
        better,
        BestSpawn{True{}, hstr, d, nstr, sc},
        BestSpawn{found, bHive, bDir, bNb, bScore})

def pickBestSpawnForHive(
  dirs: List<&2, Hex.Direction>,
  +hc: Hex.Coords,
  +hstr: String,
  +memCells: Map<&2, Maybe<&2, Features.MemCell>>,
  +occupied: Map<&2, Bool>,
  +estFlowersMap: Map<&2, U32>,
  +ownBeeMap: Map<&2, Bool>,
  best: BestSpawn
) -> BestSpawn:
  match dirs:
    case Nil{}:
      best
    case Con{+d, rest}:
      +nc : Hex.Coords = Hex.step(hc, d)
      +nstr : String = Hex.coordsShow(nc)
      blocked : Bool = Bool.or(
        Features.isBlockedKey(memCells, Hex.coordsKey(nc)),
        Features.lookupBool(occupied, nstr))
      best2 : BestSpawn = considerSpawnDir(blocked, d, nc, nstr, hstr, estFlowersMap, ownBeeMap, best)
      pickBestSpawnForHive(rest, hc, hstr, memCells, occupied, estFlowersMap, ownBeeMap, best2)

def checkHiveForSpawn(
  used: Bool,
  hc: Hex.Coords,
  hstr: String,
  memCells: Map<&2, Maybe<&2, Features.MemCell>>,
  occupied: Map<&2, Bool>,
  estFlowersMap: Map<&2, U32>,
  ownBeeMap: Map<&2, Bool>,
  best: BestSpawn
) -> BestSpawn:
  match used:
    case True{}:
      best
    case False{}:
      pickBestSpawnForHive(Features.allDirs(), hc, hstr, memCells, occupied, estFlowersMap, ownBeeMap, best)

def findBestSpawnGo(
  hives: List<&2, Hex.HiveInfo>,
  +hiveUsed: Map<&2, Bool>,
  +memCells: Map<&2, Maybe<&2, Features.MemCell>>,
  +occupied: Map<&2, Bool>,
  +estFlowersMap: Map<&2, U32>,
  +ownBeeMap: Map<&2, Bool>,
  best: BestSpawn
) -> BestSpawn:
  match hives:
    case Nil{}:
      best
    case Con{Hex.HiveInfo{hc, +hstr}, rest}:
      best2 : BestSpawn = checkHiveForSpawn(
        Features.lookupBool(hiveUsed, hstr),
        hc,
        hstr,
        memCells,
        occupied,
        estFlowersMap,
        ownBeeMap,
        best)
      findBestSpawnGo(rest, hiveUsed, memCells, occupied, estFlowersMap, ownBeeMap, best2)

type SpawnCtx is Data:
  SpawnCtx{
    state: Hex.FullGameState,
    td: Features.TurnData,
    turn: U32,
    mt: U32,
    beeCost: U32,
    myHives: List<&2, Hex.HiveInfo>,
    cm: Map<&2, Maybe<&2, Features.MemCell>>,
    efMap: Map<&2, U32>,
    ob: Map<&2, Bool>
  }

type SpawnState is Data:
  SpawnState{
    remRes: U32,
    curBees: U32,
    hiveUsed: Map<&2, Bool>,
    occupied: Map<&2, Bool>,
    orders: List<&2, Hex.Order>,
    done: Bool
  }

def spawnCommit(
  go: Bool,
  +hstr: String,
  dir: Hex.Direction,
  nbStr: String,
  beeCost: U32,
  remRes: U32,
  curBees: U32,
  hiveUsed: Map<&2, Bool>,
  occupied: Map<&2, Bool>,
  acc: List<&2, Hex.Order>
) -> SpawnState:
  match go:
    case False{}:
      SpawnState{remRes, curBees, hiveUsed, occupied, acc, True{}}
    case True{}:
      ord : Hex.Order = Hex.Order{"SPAWN", hstr, True{}, dir}
      hu2 : Map<&2, Bool> = Map.set(&2, Bool, hiveUsed, hstr, True{})
      occ2 : Map<&2, Bool> = Map.set(&2, Bool, occupied, nbStr, True{})
      SpawnState{U32.sub(remRes, beeCost), U32.add(curBees, 1), hu2, occ2, Con{ord, acc}, False{}}

def blitzMacroShouldSpawn(
  +turn: U32,
  +mt: U32,
  +numPlayers: U32,
  +nHives: U32,
  +numLiv: U32,
  +numHs: U32,
  +remRes: U32,
  +curBees: U32,
  +hiveCost: U32,
  beeCost: U32
) -> Bool:
  +isMulti : Bool = U32.is_ge(numPlayers, 4)
  +tb0 : U32 = Bool.pick(U32, U32.is_ge(numPlayers, 6), 18, Bool.pick(U32, isMulti, 22, 32))
  fieldCap : U32 = U32.max(12, U32.add(numLiv, 6))
  targetBees : U32 = Bool.pick(U32, Bool.and(U32.is_gt(numLiv, 0), U32.is_gt(turn, 100)), U32.min(tb0, fieldCap), tb0)
  sc0 : U32 = Bool.pick(U32, U32.is_ge(numPlayers, 6), 200, Bool.pick(U32, isMulti, 220, 280))
  spawnCutoff : U32 = Bool.pick(U32, U32.is_lt(mt, 600), U32.div(mt, 3), sc0)
  maxHives : U32 = Bool.pick(U32, isMulti, 3, 5)
  hc0 : U32 = Bool.pick(U32, U32.is_ge(numPlayers, 6), 200, Bool.pick(U32, isMulti, 220, 260))
  hiveCutoff : U32 = Bool.pick(U32, U32.is_lt(mt, 600), U32.div(mt, 3), hc0)
  canSpawnTurn : Bool = Bool.or(
    U32.is_lt(turn, spawnCutoff),
    Bool.and(U32.is_lt(curBees, 8), U32.is_lt(U32.add(turn, 300), mt)))
  minBeesForHive : U32 = Bool.pick(
    U32,
    U32.is_gt(nHives, 0),
    U32.add(4, U32.mul(U32.sub(nHives, 1), 5)),
    1)
  canExpand : Bool = Bool.and(
    U32.is_lt(nHives, maxHives),
    Bool.and(
      U32.is_ge(curBees, minBeesForHive),
      Bool.and(U32.is_lt(turn, hiveCutoff), U32.is_gt(numHs, 0))))
  spawnReserve : U32 = Bool.pick(
    U32,
    Bool.and(canExpand, Bool.and(U32.is_ge(curBees, 5), U32.is_lt(remRes, U32.add(hiveCost, 12)))),
    hiveCost,
    0)
  Bool.and(
    canSpawnTurn,
    Bool.and(
      U32.is_lt(curBees, targetBees),
      U32.is_ge(remRes, U32.add(beeCost, spawnReserve))))

def spawnStepBest(bs: BestSpawn, +ctx: SpawnCtx, st: SpawnState) -> SpawnState:
  match bs ctx st:
    case BestSpawn{False{}, hstr, dir, nbStr, sc} _ SpawnState{rr, cb, hu, occ, acc, done}:
      SpawnState{rr, cb, hu, occ, acc, True{}}
    case BestSpawn{True{}, hstr, dir, nbStr, sc} SpawnCtx{Hex.FullGameState{t0, mt0, bc0, +hc0, wc0, np, mp0, mr0, hm0, cells0, mb0, mh0}, Features.TurnData{fm0, dh0, liv0, fr0, hs0, eb0, oh0, ob0, ebm0, ea0, ef0, al0, numLiv, numHs}, turn, mt, +bc, mh, cm, ef, ob} SpawnState{+rr, +cb, hu, occ, acc, done}:
      hiveCost : U32 = Bool.pick(U32, U32.is_zero(hc0), 16, hc0)
      nHives : U32 = U32.from_nat(List.length(&2, Hex.HiveInfo, mh))
      wants : Bool = blitzMacroShouldSpawn(turn, mt, np, nHives, numLiv, numHs, rr, cb, hiveCost, bc)
      spawnCommit(wants, hstr, dir, nbStr, bc, rr, cb, hu, occ, acc)

def spawnStepCont(canCont: Bool, +ctx: SpawnCtx, st: SpawnState) -> SpawnState:
  match canCont ctx st:
    case False{} _ SpawnState{rr, cb, hu, occ, acc, done}:
      SpawnState{rr, cb, hu, occ, acc, True{}}
    case True{} SpawnCtx{state, td, turn, mt, bc, myHives, cm, efMap, ob} SpawnState{rr, cb, +hu, +occ, acc, done}:
      bs : BestSpawn = findBestSpawnGo(myHives, hu, cm, occ, efMap, ob, BestSpawn{False{}, "", Hex.DirE{}, "", 0})
      spawnStepBest(bs, ctx, SpawnState{rr, cb, hu, occ, acc, done})

def spawnOneStep(+ctx: SpawnCtx, st: SpawnState) -> SpawnState:
  match ctx st:
    case SpawnCtx{state, td, turn, mt, beeCost, mh, cm, ef, ob} SpawnState{+rr, cb, hu, occ, acc, done}:
      match done:
        case True{}:
          SpawnState{rr, cb, hu, occ, acc, True{}}
        case False{}:
          canCont : Bool = Bool.and(U32.is_ge(rr, beeCost), U32.is_lt(U32.add(turn, 40), mt))
          spawnStepCont(canCont, ctx, SpawnState{rr, cb, hu, occ, acc, False{}})

def runSpawnLoop(fuel: Nat, +ctx: SpawnCtx, st: SpawnState) -> SpawnState:
  match fuel:
    case 0n:
      st
    case 1n+p:
      runSpawnLoop(p, ctx, spawnOneStep(ctx, st))

def spawnStateResult(st: SpawnState) -> List<&2, Hex.Order>:
  match st:
    case SpawnState{rr, cb, hu, occ, acc, done}:
      acc

# ============================================================================
# Top-Level Order Assembly (Round-0 Priority + Verified Emission)
# ============================================================================

def revOrders(xs: List<&2, Hex.Order>, acc: List<&2, Hex.Order>) -> List<&2, Hex.Order>:
  match xs:
    case Nil{}:
      acc
    case Con{h, t}:
      revOrders(t, Con{h, acc})

def appendOrders(xs: List<&2, Hex.Order>, ys: List<&2, Hex.Order>) -> List<&2, Hex.Order>:
  match xs:
    case Nil{}:
      ys
    case Con{h, t}:
      Con{h, appendOrders(t, ys)}

def assembleFinalOrders(
  att: List<&2, Hex.Order>,
  deliv: List<&2, Hex.Order>,
  bld: List<&2, Hex.Order>,
  pick: List<&2, Hex.Order>,
  moveOrds: List<&2, Hex.Order>,
  spawnOrds: List<&2, Hex.Order>
) -> List<&2, Hex.Order>:
  appendOrders(
    revOrders(att, Nil{}),
    appendOrders(
      revOrders(deliv, Nil{}),
      appendOrders(
        revOrders(bld, Nil{}),
        appendOrders(
          revOrders(pick, Nil{}),
          appendOrders(
            revOrders(moveOrds, Nil{}),
            revOrders(spawnOrds, Nil{}))))))

def makeSpawnCtx(
  +state: Hex.FullGameState,
  +td: Features.TurnData,
  beeCost: U32
) -> SpawnCtx:
  match state td:
    case Hex.FullGameState{turn, +maxTurns, bc, hc, wc, np, mp, mr, hm, cells, myBees, myHives} Features.TurnData{Features.FieldMem{cm, kf, kw}, dHive, liv, front, hs, eb, oh, ob, ebm, ea, efMap, al, nl, nh}:
      mt : U32 = Bool.pick(U32, U32.is_zero(maxTurns), 1000, maxTurns)
      SpawnCtx{state, td, turn, mt, beeCost, myHives, cm, efMap, ob}

def finishMovesAndSpawns(
  moveRes: Map<&2, Bool> & List<&2, Hex.Order>,
  att: List<&2, Hex.Order>,
  deliv: List<&2, Hex.Order>,
  bld: List<&2, Hex.Order>,
  pick: List<&2, Hex.Order>,
  remRes: U32,
  state: Hex.FullGameState,
  td: Features.TurnData,
  myBees: List<&2, Hex.BeeInfo>,
  myHives: List<&2, Hex.HiveInfo>,
  beeCost: U32
) -> List<&2, Hex.Order>:
  (occAfterMoves, moveOrds) = moveRes
  ctx : SpawnCtx = makeSpawnCtx(state, td, beeCost)
  st0 : SpawnState = SpawnState{
    remRes,
    U32.from_nat(List.length(&2, Hex.BeeInfo, myBees)),
    Features.emptyBoolMap(),
    occAfterMoves,
    Nil{},
    False{}
  }
  assembleFinalOrders(
    att,
    deliv,
    bld,
    pick,
    moveOrds,
    spawnStateResult(runSpawnLoop(List.length(&2, Hex.HiveInfo, myHives), ctx, st0)))

def finishBuildRawOrders(
  b0: Bucket0State,
  state: Hex.FullGameState,
  td: Features.TurnData,
  cm: Map<&2, Maybe<&2, Features.MemCell>>,
  dHive: Map<&2, U32>,
  ea: Map<&2, Bool>,
  eb: List<&2, Features.EnemyBeeInfo>,
  +myBees: List<&2, Hex.BeeInfo>,
  myHives: List<&2, Hex.HiveInfo>,
  beeCost: U32
) -> List<&2, Hex.Order>:
  match b0:
    case Bucket0State{att, deliv, bld, pick, mov, remRes}:
      occ0 : Map<&2, Bool> = initOccupiedEnemies(eb, initOccupiedBees(myBees, Features.emptyBoolMap()))
      finishMovesAndSpawns(
        runMoves3Pass(mov, cm, dHive, ea, occ0),
        att,
        deliv,
        bld,
        pick,
        remRes,
        state,
        td,
        myBees,
        myHives,
        beeCost)

def buildRawOrders(
  +state: Hex.FullGameState,
  +td: Features.TurnData,
  pairs: List<&2, ScoredPair>
) -> List<&2, Hex.Order>:
  match state td:
    case Hex.FullGameState{+turn, +mt, +bc, +hc, wc, np, mp, +mr, hm, cells, +myBees, myHives} Features.TurnData{Features.FieldMem{cm, kf, kw}, dHive, liv, front, hs, eb, oh, ob, ebm, ea, ef, al, nl, nh}:
      +hiveCost : U32 = Bool.pick(U32, U32.is_zero(hc), 16, hc)
      beeCost : U32 = Bool.pick(U32, U32.is_zero(bc), 6, bc)
      mtEff : U32 = Bool.pick(U32, U32.is_zero(mt), 1000, mt)
      drainMode : Bool = U32.is_ge(U32.add(turn, 40), mtEff)
      capSingleHive : Bool = U32.is_lt(mr, U32.mul(2, hiveCost))
      assigns : List<&2, Assignment> = runGreedyAssignment(myBees, pairs, capSingleHive)
      b0 : Bucket0State = runBucket0(assigns, oh, hm, hiveCost, drainMode, Bucket0State{Nil{}, Nil{}, Nil{}, Nil{}, Nil{}, mr})
      finishBuildRawOrders(b0, state, td, cm, dHive, ea, eb, myBees, myHives, beeCost)

def decideOrders(
  +state: Hex.FullGameState,
  td: Features.TurnData,
  pairs: List<&2, ScoredPair>
) -> List<&2, Hex.Order>:
  match state:
    case Hex.FullGameState{turn, mt, +bc, +hc, wc, np, mp, mr, hm, cells, myBees, myHives}:
      hiveCost : Nat = U32.to_nat(Bool.pick(U32, U32.is_zero(hc), 16, hc))
      beeCost : Nat = U32.to_nat(Bool.pick(U32, U32.is_zero(bc), 6, bc))
      emitResultOrders(emitVerifiedOrders(buildRawOrders(state, td, pairs), U32.to_nat(mr), hiveCost, beeCost, Nil{}))
