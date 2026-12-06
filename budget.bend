import Base
import ./hex.bend as Hex

# ============================================================================
# Shared Resource-Budget Reconciliation & Target Reservation (Pure & Verified)
# ============================================================================

# Per-bee decision returned by parallel policy inference:
#   primary:   highest-scoring legal action across all 20 actions
#   fallbacks: ranked legal non-spending actions (indices 0..12) by logit
type BeeDecision is Data:
  BeeDecision{
    coordStr: String,
    primary: Maybe<&2, Hex.Action>,
    fallbacks: List<&2, Hex.Action>
  }

type ReconcileResult is Data:
  ReconcileResult{remBudget: Nat, orders: List<&2, Hex.Order>}

# Masks out spending actions (indices 13..19: BUILD_WALL & BUILD_HIVE)
# while preserving indices 0..12 (MOVE, ATTACK, FORAGE) and 20 (STAY).
def noSpendMaskBlock(mask: List<&2, Bool>, block: Nat) -> List<&2, Bool>:
  match mask block:
    case Nil{} _:
      Nil{}
    case xs 0n:
      xs
    case Con{b, rest} 1n+p:
      Con{False{}, noSpendMaskBlock(rest, p)}

def noSpendMaskGo(mask: List<&2, Bool>, keep: Nat) -> List<&2, Bool>:
  match mask keep:
    case Nil{} _:
      Nil{}
    case xs 0n:
      noSpendMaskBlock(xs, 7n)
    case Con{b, rest} 1n+p:
      Con{b, noSpendMaskGo(rest, p)}

def noSpendMask(mask: List<&2, Bool>) -> List<&2, Bool>:
  noSpendMaskGo(mask, 13n)

# Exact Nat subtraction: returns Some{rem - cost} iff rem >= cost, else None{}.
def trySpend(rem: Nat, cost: Nat) -> Maybe<&2, Nat>:
  match rem cost:
    case r 0n:
      Some{r}
    case 0n 1n+cp:
      None{}
    case 1n+rp 1n+cp:
      trySpend(rp, cp)

def canSpendWithReserve(rem: Nat, cost: Nat, reserve: Nat) -> Bool:
  Nat.is_ge(rem, Nat.add(cost, reserve))

def trySpendWithReserve(+rem: Nat, +cost: Nat, reserve: Nat) -> Maybe<&2, Nat>:
  Bool.pick(Maybe<&2, Nat>, canSpendWithReserve(rem, cost, reserve), trySpend(rem, cost), None{})

def orderCostMatch(
  isWall: Bool,
  isHive: Bool,
  isSpawn: Bool,
  wallCost: Nat,
  hiveCost: Nat,
  beeCost: Nat
) -> Nat:
  match isWall:
    case True{}:
      wallCost
    case False{}:
      match isHive:
        case True{}:
          hiveCost
        case False{}:
          match isSpawn:
            case True{}:
              beeCost
            case False{}:
              0n

def orderCost(o: Hex.Order, wallCost: Nat, hiveCost: Nat, beeCost: Nat) -> Nat:
  match o:
    case Hex.Order{+kind, coords, hasDir, dir}:
      orderCostMatch(
        String.eq(kind, "BUILD_WALL"),
        String.eq(kind, "BUILD_HIVE"),
        String.eq(kind, "SPAWN"),
        wallCost,
        hiveCost,
        beeCost)

def totalOrdersCost(
  orders: List<&2, Hex.Order>,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat
) -> Nat:
  match orders:
    case Nil{}:
      0n
    case Con{o, rest}:
      Nat.add(orderCost(o, wallCost, hiveCost, beeCost), totalOrdersCost(rest, wallCost, hiveCost, beeCost))

def consMaybeOrder(mo: Maybe<&2, Hex.Order>, rest: List<&2, Hex.Order>) -> List<&2, Hex.Order>:
  match mo:
    case None{}:
      rest
    case Some{ord}:
      Con{ord, rest}

def prependMaybeOrder(mo: Maybe<&2, Hex.Order>, res: ReconcileResult) -> ReconcileResult:
  match res:
    case ReconcileResult{rem, ords}:
      ReconcileResult{rem, consMaybeOrder(mo, ords)}

# Emits an order only if the action is non-spending (MOVE, ATTACK, FORAGE).
def freeOrderOfAction(coordStr: String, ma: Maybe<&2, Hex.Action>) -> Maybe<&2, Hex.Order>:
  match ma:
    case None{}:
      None{}
    case Some{act}:
      match act:
        case Hex.ActMove{d}:
          Some{Hex.Order{"MOVE", coordStr, True{}, d}}
        case Hex.ActAttack{d}:
          Some{Hex.Order{"ATTACK", coordStr, True{}, d}}
        case Hex.ActForage{}:
          Some{Hex.Order{"FORAGE", coordStr, False{}, Hex.DirE{}}}
        case Hex.ActBuildWall{d}:
          None{}
        case Hex.ActBuildHive{}:
          None{}
        case Hex.ActStay{}:
          None{}

# ============================================================================
# Target-Hex Reservation Helpers (zero friendly-on-friendly collisions)
# ============================================================================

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
      isWall : Bool = String.eq(kind, "BUILD_WALL")
      isSpawn : Bool = String.eq(kind, "SPAWN")
      claims : Bool = Bool.and(hasDir, Bool.or(isMove, Bool.or(isWall, isSpawn)))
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

def pickFallbackUnwrap(
  mo: Maybe<&2, Hex.Order>,
  reserved: List<&2, String>,
  fallback: Maybe<&2, Hex.Order>
) -> Maybe<&2, Hex.Order>:
  match mo:
    case None{}:
      fallback
    case Some{+ord}:
      Bool.pick(
        Maybe<&2, Hex.Order>,
        isTargetReserved(orderTarget(ord), reserved),
        fallback,
        Some{ord})

def pickFallbackOrder(
  +coordStr: String,
  fallbacks: List<&2, Hex.Action>,
  +reserved: List<&2, String>
) -> Maybe<&2, Hex.Order>:
  match fallbacks:
    case Nil{}:
      None{}
    case Con{act, rest}:
      pickFallbackUnwrap(
        freeOrderOfAction(coordStr, Some{act}),
        reserved,
        pickFallbackOrder(coordStr, rest, reserved))

def emitFreeWithReserve(
  mo: Maybe<&2, Hex.Order>,
  rem: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> ReconcileResult
) -> ReconcileResult:
  match mo:
    case None{}:
      tail(rem, reserved)
    case Some{+ord}:
      prependMaybeOrder(Some{ord}, tail(rem, addReserved(orderTarget(ord), reserved)))

# ============================================================================
# Hive Spawning (with Bee Cap, Late-Game Cutoff, and Target Reservation)
# ============================================================================

def beeCapFor(numHives: Nat) -> Nat:
  +raw : Nat = Nat.add(4n, Nat.mul(6n, numHives))
  Bool.pick(Nat, Nat.is_le(raw, 34n), raw, 34n)

def canSpawnNow(turn: U32, +maxTurns: U32, +numBees: Nat, +numHives: Nat) -> Bool:
  lateGame : Bool = Bool.and(U32.is_gt(maxTurns, 0), U32.is_ge(U32.add(turn, 300), maxTurns))
  atCap : Bool = Nat.is_ge(numBees, beeCapFor(numHives))
  Bool.not(Bool.or(lateGame, atCap))

def spawnSlotsFor(turn: U32, maxTurns: U32, +numBees: Nat, +numHives: Nat) -> Nat:
  Bool.pick(
    Nat,
    canSpawnNow(turn, maxTurns, numBees, numHives),
    Nat.sub(beeCapFor(numHives), numBees),
    0n)

def pickSpawnDir(
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +c: Hex.Coords,
  +coordStr: String,
  dirs: List<&2, Hex.Direction>,
  +reserved: List<&2, String>
) -> Maybe<&2, Hex.Direction>:
  match dirs:
    case Nil{}:
      None{}
    case Con{+d, rest}:
      walkable : Bool = Hex.isWalkableCell(Hex.lookupNeighbor(hexMap, c, d))
      free : Bool = Bool.not(isTargetReserved(targetOfCoordStr(coordStr, d), reserved))
      Bool.pick(
        Maybe<&2, Hex.Direction>,
        Bool.and(walkable, free),
        Some{d},
        pickSpawnDir(hexMap, c, coordStr, rest, reserved))

def allDirs() -> List<&2, Hex.Direction>:
  [Hex.DirE{}, Hex.DirNE{}, Hex.DirNW{}, Hex.DirW{}, Hex.DirSW{}, Hex.DirSE{}]

def spawnWithBudget(
  spent: Maybe<&2, Nat>,
  +coordStr: String,
  +d: Hex.Direction,
  rem: Nat,
  slotsRest: Nat,
  reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> ReconcileResult
) -> ReconcileResult:
  match spent:
    case None{}:
      tail(rem, 1n+slotsRest, reserved)
    case Some{rem2}:
      ord : Hex.Order = Hex.Order{"SPAWN", coordStr, True{}, d}
      prependMaybeOrder(Some{ord}, tail(rem2, slotsRest, addReserved(targetOfCoordStr(coordStr, d), reserved)))

def planHiveSpawnsStep(
  md: Maybe<&2, Hex.Direction>,
  coordStr: String,
  +rem: Nat,
  beeCost: Nat,
  reserveFloor: Nat,
  slotsRest: Nat,
  reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> ReconcileResult
) -> ReconcileResult:
  match md:
    case None{}:
      tail(rem, 1n+slotsRest, reserved)
    case Some{d}:
      spawnWithBudget(trySpendWithReserve(rem, beeCost, reserveFloor), coordStr, d, rem, slotsRest, reserved, tail)

def planHiveSpawns(
  hives: List<&2, Hex.HiveInfo>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +rem: Nat,
  +beeCost: Nat,
  spawnSlots: Nat,
  +reserveFloor: Nat,
  +reserved: List<&2, String>
) -> ReconcileResult:
  match hives spawnSlots:
    case _ 0n:
      ReconcileResult{rem, Nil{}}
    case Nil{} 1n+slotsRest:
      ReconcileResult{rem, Nil{}}
    case Con{Hex.HiveInfo{c, +coordStr}, rest} 1n+slotsRest:
      md : Maybe<&2, Hex.Direction> = pickSpawnDir(hexMap, c, coordStr, allDirs(), reserved)
      planHiveSpawnsStep(
        md,
        coordStr,
        rem,
        beeCost,
        reserveFloor,
        slotsRest,
        reserved,
        r => s => res2 => planHiveSpawns(rest, hexMap, r, beeCost, s, reserveFloor, res2))

# ============================================================================
# Bee Build Reconciliation + Hive Spawns
# ============================================================================

def reconcileSpendBranch(
  spent: Maybe<&2, Nat>,
  +spendOrder: Hex.Order,
  coordStr: String,
  fallbacks: List<&2, Hex.Action>,
  rem: Nat,
  wsOk: Nat,
  wsFail: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> ReconcileResult
) -> ReconcileResult:
  match spent:
    case None{}:
      emitFreeWithReserve(pickFallbackOrder(coordStr, fallbacks, reserved), rem, reserved, r => res2 => tail(r, wsFail, res2))
    case Some{rem2}:
      prependMaybeOrder(Some{spendOrder}, tail(rem2, wsOk, addReserved(orderTarget(spendOrder), reserved)))

def reconcileSpend(
  isRes: Bool,
  spent: Maybe<&2, Nat>,
  spendOrder: Hex.Order,
  coordStr: String,
  fallbacks: List<&2, Hex.Action>,
  rem: Nat,
  wsOk: Nat,
  wsFail: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> ReconcileResult
) -> ReconcileResult:
  match isRes:
    case True{}:
      emitFreeWithReserve(pickFallbackOrder(coordStr, fallbacks, reserved), rem, reserved, r => res2 => tail(r, wsFail, res2))
    case False{}:
      reconcileSpendBranch(spent, spendOrder, coordStr, fallbacks, rem, wsOk, wsFail, reserved, tail)

def reconcileMoveBranch(
  isRes: Bool,
  +ord: Hex.Order,
  coordStr: String,
  fallbacks: List<&2, Hex.Action>,
  rem: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> ReconcileResult
) -> ReconcileResult:
  match isRes:
    case True{}:
      emitFreeWithReserve(pickFallbackOrder(coordStr, fallbacks, reserved), rem, reserved, tail)
    case False{}:
      prependMaybeOrder(Some{ord}, tail(rem, addReserved(orderTarget(ord), reserved)))

def reconcileMove(
  +coordStr: String,
  d: Hex.Direction,
  fallbacks: List<&2, Hex.Action>,
  rem: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> ReconcileResult
) -> ReconcileResult:
  +ord : Hex.Order = Hex.Order{"MOVE", coordStr, True{}, d}
  reconcileMoveBranch(isTargetReserved(orderTarget(ord), reserved), ord, coordStr, fallbacks, rem, reserved, tail)

def reconcileOneBee(
  +coordStr: String,
  primary: Maybe<&2, Hex.Action>,
  fallbacks: List<&2, Hex.Action>,
  +rem: Nat,
  wallCost: Nat,
  hiveCost: Nat,
  +wallSlots: Nat,
  reserveFloor: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> ReconcileResult
) -> ReconcileResult:
  match primary:
    case None{}:
      emitFreeWithReserve(pickFallbackOrder(coordStr, fallbacks, reserved), rem, reserved, r => res2 => tail(r, wallSlots, res2))
    case Some{act}:
      match act:
        case Hex.ActMove{d}:
          reconcileMove(coordStr, d, fallbacks, rem, reserved, r => res2 => tail(r, wallSlots, res2))
        case Hex.ActAttack{d}:
          prependMaybeOrder(Some{Hex.Order{"ATTACK", coordStr, True{}, d}}, tail(rem, wallSlots, reserved))
        case Hex.ActForage{}:
          prependMaybeOrder(Some{Hex.Order{"FORAGE", coordStr, False{}, Hex.DirE{}}}, tail(rem, wallSlots, reserved))
        case Hex.ActBuildWall{d}:
          match wallSlots:
            case 0n:
              emitFreeWithReserve(pickFallbackOrder(coordStr, fallbacks, reserved), rem, reserved, r => res2 => tail(r, 0n, res2))
            case 1n+wsRest:
              +ord : Hex.Order = Hex.Order{"BUILD_WALL", coordStr, True{}, d}
              reconcileSpend(
                isTargetReserved(orderTarget(ord), reserved),
                trySpendWithReserve(rem, wallCost, reserveFloor),
                ord,
                coordStr,
                fallbacks,
                rem,
                wsRest,
                1n+wsRest,
                reserved,
                tail)
        case Hex.ActBuildHive{}:
          +ord : Hex.Order = Hex.Order{"BUILD_HIVE", coordStr, False{}, Hex.DirE{}}
          reconcileSpend(
            isTargetReserved(orderTarget(ord), reserved),
            trySpend(rem, hiveCost),
            ord,
            coordStr,
            fallbacks,
            rem,
            wallSlots,
            wallSlots,
            reserved,
            tail)
        case Hex.ActStay{}:
          tail(rem, wallSlots, reserved)

def reconcileAll(
  decisions: List<&2, BeeDecision>,
  hives: List<&2, Hex.HiveInfo>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  rem: Nat,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  spawnSlots: Nat,
  wallSlots: Nat,
  +reserveFloor: Nat,
  reserved: List<&2, String>
) -> ReconcileResult:
  match decisions:
    case Nil{}:
      planHiveSpawns(hives, hexMap, rem, beeCost, spawnSlots, reserveFloor, reserved)
    case Con{BeeDecision{coordStr, primary, fallbacks}, rest}:
      reconcileOneBee(
        coordStr,
        primary,
        fallbacks,
        rem,
        wallCost,
        hiveCost,
        wallSlots,
        reserveFloor,
        reserved,
        r => ws2 => res2 => reconcileAll(rest, hives, hexMap, r, wallCost, hiveCost, beeCost, spawnSlots, ws2, reserveFloor, res2))

def reconcileOrders(res: ReconcileResult) -> List<&2, Hex.Order>:
  match res:
    case ReconcileResult{rem, ords}:
      ords

def reconcileRem(res: ReconcileResult) -> Nat:
  match res:
    case ReconcileResult{rem, ords}:
      rem

def ordersNoTargetCollisions(orders: List<&2, Hex.Order>, +seen: List<&2, String>) -> Bool:
  match orders:
    case Nil{}:
      True{}
    case Con{+o, rest}:
      Bool.and(
        Bool.not(isTargetReserved(orderTarget(o), seen)),
        ordersNoTargetCollisions(rest, addReserved(orderTarget(o), seen)))

def reconcileBudgetsMacro(
  decisions: List<&2, BeeDecision>,
  hives: List<&2, Hex.HiveInfo>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  initialBudget: Nat,
  wallCost: Nat,
  hiveCost: Nat,
  beeCost: Nat,
  spawnSlots: Nat,
  wallSlots: Nat,
  reserveFloor: Nat
) -> List<&2, Hex.Order>:
  reconcileOrders(reconcileAll(decisions, hives, hexMap, initialBudget, wallCost, hiveCost, beeCost, spawnSlots, wallSlots, reserveFloor, Nil{}))

def reconcileBudgets(
  decisions: List<&2, BeeDecision>,
  hives: List<&2, Hex.HiveInfo>,
  hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  initialBudget: Nat,
  wallCost: Nat,
  hiveCost: Nat,
  beeCost: Nat,
  turn: U32,
  maxTurns: U32,
  numBees: Nat,
  numHives: Nat
) -> List<&2, Hex.Order>:
  spawnSlots : Nat = spawnSlotsFor(turn, maxTurns, numBees, numHives)
  reconcileOrders(reconcileAll(decisions, hives, hexMap, initialBudget, wallCost, hiveCost, beeCost, spawnSlots, 2n, 0n, Nil{}))
