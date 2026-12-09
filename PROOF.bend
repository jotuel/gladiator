import Base
import ./hex.bend as Hex
import ./protocol.bend as Proto
import ./policy.bend as Policy
import ./features.bend as Features
import ./budget.bend as Assign
import ./LAWS.bend as Laws

# ============================================================================
# Helper Lemmas
# ============================================================================

def int_inc_dec(x: Hex.Int) -> {Hex.intInc(Hex.intDec(x)) == x : Hex.Int}:
  match x:
    case Hex.Pos{0n}:
      {==}
    case Hex.Pos{1n+p}:
      {==}
    case Hex.Neg{n}:
      {==}

def int_dec_inc(x: Hex.Int) -> {Hex.intDec(Hex.intInc(x)) == x : Hex.Int}:
  match x:
    case Hex.Pos{n}:
      {==}
    case Hex.Neg{0n}:
      {==}
    case Hex.Neg{1n+p}:
      {==}

def int_sub2_add2(+x: Hex.Int) -> {Hex.intSub2(Hex.intAdd2(x)) == x : Hex.Int}:
  %Equal.sym(Hex.Int, Hex.intDec(Hex.intInc(Hex.intInc(x))), Hex.intInc(x), int_dec_inc(Hex.intInc(x))) : {Hex.intDec(_) == x : Hex.Int}
  int_dec_inc(x)

def int_add2_sub2(+x: Hex.Int) -> {Hex.intAdd2(Hex.intSub2(x)) == x : Hex.Int}:
  %Equal.sym(Hex.Int, Hex.intInc(Hex.intDec(Hex.intDec(x))), Hex.intDec(x), int_inc_dec(Hex.intDec(x))) : {Hex.intInc(_) == x : Hex.Int}
  int_inc_dec(x)

def nat_abs_diff_self(n: Nat) -> {Hex.natAbsDiff(n, n) == 0n : Nat}:
  match n:
    case 0n:
      {==}
    case 1n+p:
      nat_abs_diff_self(p)

def int_abs_diff_self(x: Hex.Int) -> {Hex.intAbsDiff(x, x) == 0n : Nat}:
  match x:
    case Hex.Pos{n}:
      nat_abs_diff_self(n)
    case Hex.Neg{n}:
      nat_abs_diff_self(n)

def nat_le_add_r(a: Nat, b: Nat) -> {Nat.is_le(a, Nat.add(a, b)) == True{} : Bool}:
  match a:
    case 0n:
      match b:
        case 0n:
          {==}
        case 1n+bp:
          {==}
    case 1n+ap:
      nat_le_add_r(ap, b)

def nat_add_assoc(a: Nat, b: Nat, c: Nat) -> {Nat.add(Nat.add(a, b), c) == Nat.add(a, Nat.add(b, c)) : Nat}:
  match a:
    case 0n:
      {==}
    case 1n+ap:
      %nat_add_assoc(ap, b, c) : {1n+Nat.add(Nat.add(ap, b), c) == 1n+_ : Nat}
      {==}

def absurd(-A: Type, e: Empty) -> A:
  match e:

def maybe_nat_disc(m: Maybe<&2, Nat>) -> Type:
  match m:
    case None{}:
      Unit
    case Some{x}:
      Empty

def none_eq_some_absurd(x: Nat, e: {None{} == Some{x} : Maybe<&2, Nat>}) -> Empty:
  %e : maybe_nat_disc(_)
  Unit{}

def unSomeNat(m: Maybe<&2, Nat>, fallback: Nat) -> Nat:
  match m:
    case None{}:
      fallback
    case Some{x}:
      x

def some_inj_nat(a: Nat, b: Nat, e: {Some{a} == Some{b} : Maybe<&2, Nat>}) -> {a == b : Nat}:
  %e : {unSomeNat(Some{a}, 0n) == unSomeNat(_, 0n) : Nat}
  {==}

def bool_and_left_true(a: Bool, b: Bool, h: {Bool.and(a, b) == True{} : Bool}) -> {a == True{} : Bool}:
  match a:
    case True{}:
      {==}
    case False{}:
      h

def bool_and_right_true(a: Bool, b: Bool, h: {Bool.and(a, b) == True{} : Bool}) -> {b == True{} : Bool}:
  match a:
    case True{}:
      h
    case False{}:
      match b:
        case True{}:
          {==}
        case False{}:
          h

def bool_and_false_r(a: Bool) -> {Bool.and(a, False{}) == False{} : Bool}:
  match a:
    case True{}:
      {==}
    case False{}:
      {==}

# ============================================================================
# 1. Hex Geometry Proofs
# ============================================================================

def Laws.opposite_involutive(d):
  match d:
    case Hex.DirE{}:
      {==}
    case Hex.DirNE{}:
      {==}
    case Hex.DirNW{}:
      {==}
    case Hex.DirW{}:
      {==}
    case Hex.DirSW{}:
      {==}
    case Hex.DirSE{}:
      {==}

def Laws.step_opposite_inverse(c, d):
  match c d:
    case Hex.Coords{r, q} Hex.DirE{}:
      %Equal.sym(Hex.Int, Hex.intSub2(Hex.intAdd2(q)), q, int_sub2_add2(q)) : {Hex.Coords{r, _} == Hex.Coords{r, q} : Hex.Coords}
      {==}
    case Hex.Coords{r, q} Hex.DirNE{}:
      %Equal.sym(Hex.Int, Hex.intInc(Hex.intDec(r)), r, int_inc_dec(r)) : {Hex.Coords{_, Hex.intDec(Hex.intInc(q))} == Hex.Coords{r, q} : Hex.Coords}
      %Equal.sym(Hex.Int, Hex.intDec(Hex.intInc(q)), q, int_dec_inc(q)) : {Hex.Coords{r, _} == Hex.Coords{r, q} : Hex.Coords}
      {==}
    case Hex.Coords{r, q} Hex.DirNW{}:
      %Equal.sym(Hex.Int, Hex.intInc(Hex.intDec(r)), r, int_inc_dec(r)) : {Hex.Coords{_, Hex.intInc(Hex.intDec(q))} == Hex.Coords{r, q} : Hex.Coords}
      %Equal.sym(Hex.Int, Hex.intInc(Hex.intDec(q)), q, int_inc_dec(q)) : {Hex.Coords{r, _} == Hex.Coords{r, q} : Hex.Coords}
      {==}
    case Hex.Coords{r, q} Hex.DirW{}:
      %Equal.sym(Hex.Int, Hex.intAdd2(Hex.intSub2(q)), q, int_add2_sub2(q)) : {Hex.Coords{r, _} == Hex.Coords{r, q} : Hex.Coords}
      {==}
    case Hex.Coords{r, q} Hex.DirSW{}:
      %Equal.sym(Hex.Int, Hex.intDec(Hex.intInc(r)), r, int_dec_inc(r)) : {Hex.Coords{_, Hex.intInc(Hex.intDec(q))} == Hex.Coords{r, q} : Hex.Coords}
      %Equal.sym(Hex.Int, Hex.intInc(Hex.intDec(q)), q, int_inc_dec(q)) : {Hex.Coords{r, _} == Hex.Coords{r, q} : Hex.Coords}
      {==}
    case Hex.Coords{r, q} Hex.DirSE{}:
      %Equal.sym(Hex.Int, Hex.intDec(Hex.intInc(r)), r, int_dec_inc(r)) : {Hex.Coords{_, Hex.intDec(Hex.intInc(q))} == Hex.Coords{r, q} : Hex.Coords}
      %Equal.sym(Hex.Int, Hex.intDec(Hex.intInc(q)), q, int_dec_inc(q)) : {Hex.Coords{r, _} == Hex.Coords{r, q} : Hex.Coords}
      {==}

def Laws.hex_distance_zero(c):
  match c:
    case Hex.Coords{r, q}:
      %Equal.sym(Nat, Hex.intAbsDiff(r, r), 0n, int_abs_diff_self(r)) : {Nat.add(_, Hex.natDiv2(Nat.sub(Hex.intAbsDiff(q, q), _))) == 0n : Nat}
      %Equal.sym(Nat, Hex.intAbsDiff(q, q), 0n, int_abs_diff_self(q)) : {Nat.add(0n, Hex.natDiv2(Nat.sub(_, 0n))) == 0n : Nat}
      {==}

def Laws.hex_distance_neighbor_is_one(d):
  match d:
    case Hex.DirE{}:
      {==}
    case Hex.DirNE{}:
      {==}
    case Hex.DirNW{}:
      {==}
    case Hex.DirW{}:
      {==}
    case Hex.DirSW{}:
      {==}
    case Hex.DirSE{}:
      {==}

# ============================================================================
# 2. Pairwise Assignment Safety Proofs
# ============================================================================

def try_spend_sound(
  rem: Nat,
  cost: Nat,
  rem2: Nat,
  e: {Assign.trySpend(rem, cost) == Some{rem2} : Maybe<&2, Nat>}
) -> {Nat.add(cost, rem2) == rem : Nat}:
  match rem cost:
    case r 0n:
      Equal.sym(Nat, r, rem2, some_inj_nat(r, rem2, e))
    case 0n 1n+cp:
      absurd({Nat.add(1n+cp, rem2) == 0n : Nat}, none_eq_some_absurd(rem2, e))
    case 1n+rp 1n+cp:
      ih : {Nat.add(cp, rem2) == rp : Nat} = try_spend_sound(rp, cp, rem2, e)
      %Equal.sym(Nat, Nat.add(cp, rem2), rp, ih) : {1n+_ == 1n+rp : Nat}
      {==}

def emitTotal(res: Assign.EmitResult, hiveCost: Nat, beeCost: Nat) -> Nat:
  match res:
    case Assign.EmitResult{rem, ords}:
      Nat.add(Assign.totalOrdersCost(ords, hiveCost, beeCost), rem)

def prepend_order_total(
  +o: Hex.Order,
  res: Assign.EmitResult,
  +hiveCost: Nat,
  +beeCost: Nat
) -> {emitTotal(Assign.prependOrder(o, res), hiveCost, beeCost)
      == Nat.add(Assign.orderCost(o, hiveCost, beeCost), emitTotal(res, hiveCost, beeCost)) : Nat}:
  match res:
    case Assign.EmitResult{rem, ords}:
      nat_add_assoc(
        Assign.orderCost(o, hiveCost, beeCost),
        Assign.totalOrdersCost(ords, hiveCost, beeCost),
        rem)

def emit_order_spend_conserves(
  spent: Maybe<&2, Nat>,
  +o: Hex.Order,
  +rem: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> Assign.EmitResult,
  tailOk: @+r: Nat -> @+res2: List<&2, String> -> {emitTotal(tail(r, res2), hiveCost, beeCost) == r : Nat},
  hSpent: @+r2: Nat -> {spent == Some{r2} : Maybe<&2, Nat>} -> {Nat.add(Assign.orderCost(o, hiveCost, beeCost), r2) == rem : Nat}
) -> {emitTotal(Assign.emitOrderSpend(spent, o, rem, reserved, tail), hiveCost, beeCost) == rem : Nat}:
  match spent:
    case None{}:
      tailOk(rem, reserved)
    case Some{+rem2}:
      +res2 : List<&2, String> = Assign.addReserved(Assign.orderTarget(o), reserved)
      e1 : {emitTotal(Assign.prependOrder(o, tail(rem2, res2)), hiveCost, beeCost)
            == Nat.add(Assign.orderCost(o, hiveCost, beeCost), emitTotal(tail(rem2, res2), hiveCost, beeCost)) : Nat}
        = prepend_order_total(o, tail(rem2, res2), hiveCost, beeCost)
      e2 : {emitTotal(tail(rem2, res2), hiveCost, beeCost) == rem2 : Nat} = tailOk(rem2, res2)
      e3 : {Nat.add(Assign.orderCost(o, hiveCost, beeCost), rem2) == rem : Nat} = hSpent(rem2, {==})
      %Equal.sym(Nat, emitTotal(Assign.prependOrder(o, tail(rem2, res2)), hiveCost, beeCost), Nat.add(Assign.orderCost(o, hiveCost, beeCost), emitTotal(tail(rem2, res2), hiveCost, beeCost)), e1)
        : {_ == rem : Nat}
      %Equal.sym(Nat, emitTotal(tail(rem2, res2), hiveCost, beeCost), rem2, e2)
        : {Nat.add(Assign.orderCost(o, hiveCost, beeCost), _) == rem : Nat}
      e3

def emit_order_check_conserves(
  ok: Bool,
  +o: Hex.Order,
  +rem: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> Assign.EmitResult,
  tailOk: @+r: Nat -> @+res2: List<&2, String> -> {emitTotal(tail(r, res2), hiveCost, beeCost) == r : Nat}
) -> {emitTotal(Assign.emitOrderCheck(ok, o, rem, hiveCost, beeCost, reserved, tail), hiveCost, beeCost) == rem : Nat}:
  match ok:
    case False{}:
      tailOk(rem, reserved)
    case True{}:
      emit_order_spend_conserves(
        Assign.trySpend(rem, Assign.orderCost(o, hiveCost, beeCost)),
        o,
        rem,
        hiveCost,
        beeCost,
        reserved,
        tail,
        tailOk,
        +r2 => h => try_spend_sound(rem, Assign.orderCost(o, hiveCost, beeCost), r2, h))

def emit_verified_conserves(
  rawOrders: List<&2, Hex.Order>,
  +rem: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +reserved: List<&2, String>
) -> {emitTotal(Assign.emitVerifiedOrders(rawOrders, rem, hiveCost, beeCost, reserved), hiveCost, beeCost) == rem : Nat}:
  match rawOrders:
    case Nil{}:
      {==}
    case Con{+o, +rest}:
      ok : Bool = Bool.and(
        Hex.isValidOrder(o),
        Bool.not(Assign.isTargetReserved(Assign.orderTarget(o), reserved)))
      emit_order_check_conserves(
        ok,
        o,
        rem,
        hiveCost,
        beeCost,
        reserved,
        r => res2 => Assign.emitVerifiedOrders(rest, r, hiveCost, beeCost, res2),
        +r => +res2 => emit_verified_conserves(rest, r, hiveCost, beeCost, res2))

def emit_total_implies_le(
  res: Assign.EmitResult,
  +budget: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  h: {emitTotal(res, hiveCost, beeCost) == budget : Nat}
) -> {Nat.is_le(Assign.totalOrdersCost(Assign.emitResultOrders(res), hiveCost, beeCost), budget) == True{} : Bool}:
  match res:
    case Assign.EmitResult{+rem, +ords}:
      %h : {Nat.is_le(Assign.totalOrdersCost(ords, hiveCost, beeCost), _) == True{} : Bool}
      nat_le_add_r(Assign.totalOrdersCost(ords, hiveCost, beeCost), rem)

def Laws.assign_budget_conserves(rawOrders, initialBudget, hiveCost, beeCost):
  emit_total_implies_le(
    Assign.emitVerifiedOrders(rawOrders, initialBudget, hiveCost, beeCost, Nil{}),
    initialBudget,
    hiveCost,
    beeCost,
    emit_verified_conserves(rawOrders, initialBudget, hiveCost, beeCost, Nil{}))

# --- No Target Collisions Proof ---

def prepend_order_no_coll(
  +o: Hex.Order,
  res: Assign.EmitResult,
  +seen: List<&2, String>,
  hFree: {Bool.not(Assign.isTargetReserved(Assign.orderTarget(o), seen)) == True{} : Bool},
  hTail: {Assign.ordersNoTargetCollisions(Assign.emitResultOrders(res), Assign.addReserved(Assign.orderTarget(o), seen)) == True{} : Bool}
) -> {Assign.ordersNoTargetCollisions(Assign.emitResultOrders(Assign.prependOrder(o, res)), seen) == True{} : Bool}:
  match res:
    case Assign.EmitResult{rem, ords}:
      %Equal.sym(Bool, Bool.not(Assign.isTargetReserved(Assign.orderTarget(o), seen)), True{}, hFree)
        : {Bool.and(_, Assign.ordersNoTargetCollisions(ords, Assign.addReserved(Assign.orderTarget(o), seen))) == True{} : Bool}
      hTail

def emit_order_spend_no_coll(
  spent: Maybe<&2, Nat>,
  +o: Hex.Order,
  +rem: Nat,
  +seen: List<&2, String>,
  tail: Nat -> List<&2, String> -> Assign.EmitResult,
  hFree: {Bool.not(Assign.isTargetReserved(Assign.orderTarget(o), seen)) == True{} : Bool},
  tailOk: @+r: Nat -> @+res2: List<&2, String> -> {Assign.ordersNoTargetCollisions(Assign.emitResultOrders(tail(r, res2)), res2) == True{} : Bool}
) -> {Assign.ordersNoTargetCollisions(Assign.emitResultOrders(Assign.emitOrderSpend(spent, o, rem, seen, tail)), seen) == True{} : Bool}:
  match spent:
    case None{}:
      tailOk(rem, seen)
    case Some{+rem2}:
      +res2 : List<&2, String> = Assign.addReserved(Assign.orderTarget(o), seen)
      prepend_order_no_coll(o, tail(rem2, res2), seen, hFree, tailOk(rem2, res2))

def emit_order_check_no_coll(
  ok: Bool,
  +o: Hex.Order,
  +rem: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +seen: List<&2, String>,
  tail: Nat -> List<&2, String> -> Assign.EmitResult,
  hOk: {ok == True{} : Bool} -> {Bool.not(Assign.isTargetReserved(Assign.orderTarget(o), seen)) == True{} : Bool},
  tailOk: @+r: Nat -> @+res2: List<&2, String> -> {Assign.ordersNoTargetCollisions(Assign.emitResultOrders(tail(r, res2)), res2) == True{} : Bool}
) -> {Assign.ordersNoTargetCollisions(Assign.emitResultOrders(Assign.emitOrderCheck(ok, o, rem, hiveCost, beeCost, seen, tail)), seen) == True{} : Bool}:
  match ok:
    case False{}:
      tailOk(rem, seen)
    case True{}:
      emit_order_spend_no_coll(
        Assign.trySpend(rem, Assign.orderCost(o, hiveCost, beeCost)),
        o,
        rem,
        seen,
        tail,
        hOk({==}),
        tailOk)

def emit_verified_no_coll(
  rawOrders: List<&2, Hex.Order>,
  +rem: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +seen: List<&2, String>
) -> {Assign.ordersNoTargetCollisions(Assign.emitResultOrders(Assign.emitVerifiedOrders(rawOrders, rem, hiveCost, beeCost, seen)), seen) == True{} : Bool}:
  match rawOrders:
    case Nil{}:
      {==}
    case Con{+o, +rest}:
      ok : Bool = Bool.and(
        Hex.isValidOrder(o),
        Bool.not(Assign.isTargetReserved(Assign.orderTarget(o), seen)))
      emit_order_check_no_coll(
        ok,
        o,
        rem,
        hiveCost,
        beeCost,
        seen,
        r => res2 => Assign.emitVerifiedOrders(rest, r, hiveCost, beeCost, res2),
        h => bool_and_right_true(Hex.isValidOrder(o), Bool.not(Assign.isTargetReserved(Assign.orderTarget(o), seen)), h),
        +r => +res2 => emit_verified_no_coll(rest, r, hiveCost, beeCost, res2))

def Laws.assign_no_target_collisions(rawOrders, initialBudget, hiveCost, beeCost):
  emit_verified_no_coll(rawOrders, initialBudget, hiveCost, beeCost, Nil{})

# --- All Emitted Orders Valid Proof ---

def prepend_order_valid(
  +o: Hex.Order,
  res: Assign.EmitResult,
  hValid: {Hex.isValidOrder(o) == True{} : Bool},
  hTail: {Assign.allValidOrders(Assign.emitResultOrders(res)) == True{} : Bool}
) -> {Assign.allValidOrders(Assign.emitResultOrders(Assign.prependOrder(o, res))) == True{} : Bool}:
  match res:
    case Assign.EmitResult{rem, ords}:
      %Equal.sym(Bool, Hex.isValidOrder(o), True{}, hValid)
        : {Bool.and(_, Assign.allValidOrders(ords)) == True{} : Bool}
      hTail

def emit_order_spend_valid(
  spent: Maybe<&2, Nat>,
  +o: Hex.Order,
  +rem: Nat,
  +seen: List<&2, String>,
  tail: Nat -> List<&2, String> -> Assign.EmitResult,
  hValid: {Hex.isValidOrder(o) == True{} : Bool},
  tailOk: @+r: Nat -> @+res2: List<&2, String> -> {Assign.allValidOrders(Assign.emitResultOrders(tail(r, res2))) == True{} : Bool}
) -> {Assign.allValidOrders(Assign.emitResultOrders(Assign.emitOrderSpend(spent, o, rem, seen, tail))) == True{} : Bool}:
  match spent:
    case None{}:
      tailOk(rem, seen)
    case Some{+rem2}:
      +res2 : List<&2, String> = Assign.addReserved(Assign.orderTarget(o), seen)
      prepend_order_valid(o, tail(rem2, res2), hValid, tailOk(rem2, res2))

def emit_order_check_valid(
  ok: Bool,
  +o: Hex.Order,
  +rem: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +seen: List<&2, String>,
  tail: Nat -> List<&2, String> -> Assign.EmitResult,
  hOk: {ok == True{} : Bool} -> {Hex.isValidOrder(o) == True{} : Bool},
  tailOk: @+r: Nat -> @+res2: List<&2, String> -> {Assign.allValidOrders(Assign.emitResultOrders(tail(r, res2))) == True{} : Bool}
) -> {Assign.allValidOrders(Assign.emitResultOrders(Assign.emitOrderCheck(ok, o, rem, hiveCost, beeCost, seen, tail))) == True{} : Bool}:
  match ok:
    case False{}:
      tailOk(rem, seen)
    case True{}:
      emit_order_spend_valid(
        Assign.trySpend(rem, Assign.orderCost(o, hiveCost, beeCost)),
        o,
        rem,
        seen,
        tail,
        hOk({==}),
        tailOk)

def emit_verified_valid(
  rawOrders: List<&2, Hex.Order>,
  +rem: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +seen: List<&2, String>
) -> {Assign.allValidOrders(Assign.emitResultOrders(Assign.emitVerifiedOrders(rawOrders, rem, hiveCost, beeCost, seen))) == True{} : Bool}:
  match rawOrders:
    case Nil{}:
      {==}
    case Con{+o, +rest}:
      ok : Bool = Bool.and(
        Hex.isValidOrder(o),
        Bool.not(Assign.isTargetReserved(Assign.orderTarget(o), seen)))
      emit_order_check_valid(
        ok,
        o,
        rem,
        hiveCost,
        beeCost,
        seen,
        r => res2 => Assign.emitVerifiedOrders(rest, r, hiveCost, beeCost, res2),
        h => bool_and_left_true(Hex.isValidOrder(o), Bool.not(Assign.isTargetReserved(Assign.orderTarget(o), seen)), h),
        +r => +res2 => emit_verified_valid(rest, r, hiveCost, beeCost, res2))

def Laws.all_emitted_orders_valid(rawOrders, initialBudget, hiveCost, beeCost):
  emit_verified_valid(rawOrders, initialBudget, hiveCost, beeCost, Nil{})

# ============================================================================
# 3. Candidate Gating Proofs (STAY and HiveSite)
# ============================================================================

def Laws.stay_gated_to_one_flower(isField, estFlowers, isCashout, state, td, bee, beeBFS, h):
  match isField:
    case False{}:
      {==}
    case True{}:
      %Equal.sym(Bool, U32.is_eq(estFlowers, 1), False{}, h)
        : {Features.stayCandidatesWhen(Bool.or(Bool.and(_, Bool.not(isCashout)), False{}), state, td, bee, beeBFS) == Nil{} : List<&2, Features.Candidate>}
      {==}

def Laws.stay_blocked_during_cashout(isField, estFlowers, state, td, bee, beeBFS):
  match isField:
    case False{}:
      {==}
    case True{}:
      %Equal.sym(Bool, Bool.and(U32.is_eq(estFlowers, 1), False{}), False{}, bool_and_false_r(U32.is_eq(estFlowers, 1)))
        : {Features.stayCandidatesWhen(Bool.or(_, False{}), state, td, bee, beeBFS) == Nil{} : List<&2, Features.Candidate>}
      {==}

def Laws.hive_site_gated_to_affordable(myRes, hiveCost, numHives, sites, state, td, bee, beeBFS, h):
  %Equal.sym(Bool, U32.is_ge(myRes, hiveCost), False{}, h)
    : {Features.hiveSiteCandidatesWhen(Bool.and(_, Nat.is_lt(numHives, 8n)), sites, state, td, bee, beeBFS) == Nil{} : List<&2, Features.Candidate>}
  {==}

# ============================================================================
# 4. Protocol & Serialization Proofs
# ============================================================================

def Laws.empty_orders_is_json_array():
  {==}

def Laws.single_move_order_json():
  {==}

def Laws.single_forage_order_json():
  {==}

def Laws.single_build_hive_order_json():
  {==}

def Laws.take_orders_bounded(n, xs):
  match n xs:
    case 0n Nil{}:
      {==}
    case 0n Con{h, t}:
      {==}
    case 1n+p Nil{}:
      {==}
    case 1n+p Con{h, t}:
      Laws.take_orders_bounded(p, t)

def Laws.turn_zero_is_played():
  {==}

def Laws.same_turn_not_replayed():
  {==}

def Laws.next_turn_is_played():
  {==}

def Laws.join_response_parses():
  {==}

def Laws.ws_msg_parses_fields():
  {==}
