import Base
import ./hex.bend as Hex
import ./protocol.bend as Proto
import ./policy.bend as Policy
import ./features.bend as Features
import ./budget.bend as Budget
import ./LAWS.bend as Laws

# ============================================================================
# Helper Lemmas for Signed Integers & Hex Geometry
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

def int_neg_6(x: Hex.Int) -> {Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(x)))))) == x : Hex.Int}:
  match x:
    case Hex.Pos{0n}:
      {==}
    case Hex.Pos{1n+p}:
      {==}
    case Hex.Neg{n}:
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

def Laws.rotate60_order_6(c):
  match c:
    case Features.Cube{x, y, z}:
      %Equal.sym(Hex.Int, Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(x)))))), x, int_neg_6(x)) : {Features.Cube{_, Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(y)))))), Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(z))))))} == Features.Cube{x, y, z} : Features.Cube}
      %Equal.sym(Hex.Int, Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(y)))))), y, int_neg_6(y)) : {Features.Cube{x, _, Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(z))))))} == Features.Cube{x, y, z} : Features.Cube}
      %Equal.sym(Hex.Int, Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(Hex.intNeg(z)))))), z, int_neg_6(z)) : {Features.Cube{x, y, _} == Features.Cube{x, y, z} : Features.Cube}
      {==}

def Laws.mirror4_involutive(c):
  match c:
    case Features.Cube{x, y, z}:
      {==}

def Laws.coords_cube_roundtrip_r8():
  {==}

def Laws.coords_cube_roundtrip_r9():
  {==}

# ============================================================================
# 2. Action Space & Order Validity Proofs
# ============================================================================

def Laws.direction_roundtrip(d):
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

def Laws.action_index_roundtrip(a):
  match a:
    case Hex.ActMove{Hex.DirE{}}:
      {==}
    case Hex.ActMove{Hex.DirNE{}}:
      {==}
    case Hex.ActMove{Hex.DirNW{}}:
      {==}
    case Hex.ActMove{Hex.DirW{}}:
      {==}
    case Hex.ActMove{Hex.DirSW{}}:
      {==}
    case Hex.ActMove{Hex.DirSE{}}:
      {==}
    case Hex.ActAttack{Hex.DirE{}}:
      {==}
    case Hex.ActAttack{Hex.DirNE{}}:
      {==}
    case Hex.ActAttack{Hex.DirNW{}}:
      {==}
    case Hex.ActAttack{Hex.DirW{}}:
      {==}
    case Hex.ActAttack{Hex.DirSW{}}:
      {==}
    case Hex.ActAttack{Hex.DirSE{}}:
      {==}
    case Hex.ActForage{}:
      {==}
    case Hex.ActBuildWall{Hex.DirE{}}:
      {==}
    case Hex.ActBuildWall{Hex.DirNE{}}:
      {==}
    case Hex.ActBuildWall{Hex.DirNW{}}:
      {==}
    case Hex.ActBuildWall{Hex.DirW{}}:
      {==}
    case Hex.ActBuildWall{Hex.DirSW{}}:
      {==}
    case Hex.ActBuildWall{Hex.DirSE{}}:
      {==}
    case Hex.ActBuildHive{}:
      {==}
    case Hex.ActStay{}:
      {==}

def Laws.action_order_roundtrip(a, coords):
  match a:
    case Hex.ActMove{d}:
      {==}
    case Hex.ActAttack{d}:
      {==}
    case Hex.ActForage{}:
      {==}
    case Hex.ActBuildWall{d}:
      {==}
    case Hex.ActBuildHive{}:
      {==}
    case Hex.ActStay{}:
      {==}

def Laws.action_produces_valid_order(a, coords):
  match a:
    case Hex.ActMove{d}:
      {==}
    case Hex.ActAttack{d}:
      {==}
    case Hex.ActForage{}:
      {==}
    case Hex.ActBuildWall{d}:
      {==}
    case Hex.ActBuildHive{}:
      {==}
    case Hex.ActStay{}:
      {==}

# ============================================================================
# 3. Action Masking & Policy Proofs
# ============================================================================

def bool_disc(b: Bool) -> Type:
  match b:
    case False{}:
      Unit
    case True{}:
      Empty

def absurd(-A: Type, e: Empty) -> A:
  match e:

def false_eq_true_absurd(e: {False{} == True{} : Bool}) -> Empty:
  %e : bool_disc(_)
  Unit{}

def pick_better_gt_respects(
  gt: Bool,
  score: F32,
  tIdx: Nat,
  tScore: F32,
  mrest: List<&2, Bool>,
  ih: {Policy.maskAt(mrest, tIdx) == True{} : Bool}
) -> {Policy.choiceRespectsMask(Con{True{}, mrest}, Policy.bestChoiceIdx(Some{Policy.pickBetterGt(gt, score, tIdx, tScore)})) == True{} : Bool}:
  match gt:
    case True{}:
      ih
    case False{}:
      {==}

def pick_better_respects(
  +score: F32,
  tailRes: Maybe<&2, Policy.BestChoice>,
  +mrest: List<&2, Bool>,
  ih: {Policy.choiceRespectsMask(mrest, Policy.bestChoiceIdx(tailRes)) == True{} : Bool}
) -> {Policy.choiceRespectsMask(Con{True{}, mrest}, Policy.bestChoiceIdx(Some{Policy.pickBetter(score, tailRes)})) == True{} : Bool}:
  match tailRes:
    case None{}:
      {==}
    case Some{Policy.BestChoice{+tIdx, +tScore}}:
      pick_better_gt_respects(Policy.f32Better(tScore, score), score, tIdx, tScore, mrest, ih)

def shift_best_respects(
  tailRes: Maybe<&2, Policy.BestChoice>,
  +mrest: List<&2, Bool>,
  ih: {Policy.choiceRespectsMask(mrest, Policy.bestChoiceIdx(tailRes)) == True{} : Bool}
) -> {Policy.choiceRespectsMask(Con{False{}, mrest}, Policy.bestChoiceIdx(Policy.shiftBest(tailRes))) == True{} : Bool}:
  match tailRes:
    case None{}:
      {==}
    case Some{Policy.BestChoice{tIdx, tScore}}:
      ih

def Laws.masked_argmax_respects_mask(logits, mask):
  match logits mask:
    case Nil{} Nil{}:
      {==}
    case Nil{} Con{b, mrest}:
      {==}
    case Con{s, lrest} Nil{}:
      {==}
    case Con{score, +lrest} Con{True{}, +mrest}:
      pick_better_respects(
        score,
        Policy.maskedArgmaxPair(lrest, mrest),
        mrest,
        Laws.masked_argmax_respects_mask(lrest, mrest))
    case Con{score, +lrest} Con{False{}, +mrest}:
      shift_best_respects(
        Policy.maskedArgmaxPair(lrest, mrest),
        mrest,
        Laws.masked_argmax_respects_mask(lrest, mrest))

def pick_better_gt_legal_some(
  gt: Bool,
  score: F32,
  tIdx: Nat,
  tScore: F32,
  mrest: List<&2, Bool>,
  ih: {Policy.maskAt(mrest, tIdx) == True{} : Bool}
) -> {Policy.choiceIsLegalSome(Con{True{}, mrest}, Policy.bestChoiceIdx(Some{Policy.pickBetterGt(gt, score, tIdx, tScore)})) == True{} : Bool}:
  match gt:
    case True{}:
      ih
    case False{}:
      {==}

def pick_better_legal_some(
  +score: F32,
  tailRes: Maybe<&2, Policy.BestChoice>,
  +mrest: List<&2, Bool>,
  ih: {Policy.choiceRespectsMask(mrest, Policy.bestChoiceIdx(tailRes)) == True{} : Bool}
) -> {Policy.choiceIsLegalSome(Con{True{}, mrest}, Policy.bestChoiceIdx(Some{Policy.pickBetter(score, tailRes)})) == True{} : Bool}:
  match tailRes:
    case None{}:
      {==}
    case Some{Policy.BestChoice{+tIdx, +tScore}}:
      pick_better_gt_legal_some(Policy.f32Better(tScore, score), score, tIdx, tScore, mrest, ih)

def shift_best_legal_some(
  tailRes: Maybe<&2, Policy.BestChoice>,
  +mrest: List<&2, Bool>,
  ih: {Policy.choiceIsLegalSome(mrest, Policy.bestChoiceIdx(tailRes)) == True{} : Bool}
) -> {Policy.choiceIsLegalSome(Con{False{}, mrest}, Policy.bestChoiceIdx(Policy.shiftBest(tailRes))) == True{} : Bool}:
  match tailRes:
    case None{}:
      ih
    case Some{Policy.BestChoice{tIdx, tScore}}:
      ih

def Laws.masked_argmax_selects_legal_when_available(logits, mask, h):
  match logits mask:
    case Nil{} Nil{}:
      absurd({Policy.choiceIsLegalSome(Nil{}, Policy.maskedArgmax(Nil{}, Nil{})) == True{} : Bool}, false_eq_true_absurd(h))
    case Nil{} Con{b, mrest}:
      absurd({Policy.choiceIsLegalSome(Con{b, mrest}, Policy.maskedArgmax(Nil{}, Con{b, mrest})) == True{} : Bool}, false_eq_true_absurd(h))
    case Con{s, lrest} Nil{}:
      absurd({Policy.choiceIsLegalSome(Nil{}, Policy.maskedArgmax(Con{s, lrest}, Nil{})) == True{} : Bool}, false_eq_true_absurd(h))
    case Con{score, +lrest} Con{True{}, +mrest}:
      pick_better_legal_some(
        score,
        Policy.maskedArgmaxPair(lrest, mrest),
        mrest,
        Laws.masked_argmax_respects_mask(lrest, mrest))
    case Con{score, +lrest} Con{False{}, +mrest}:
      shift_best_legal_some(
        Policy.maskedArgmaxPair(lrest, mrest),
        mrest,
        Laws.masked_argmax_selects_legal_when_available(lrest, mrest, h))

def Laws.sample_legal_actions_mask():
  {==}

def Laws.build_wall_blocked_without_resources(
  turn, maxTurns, beeCost, hiveCost, wallCost, numPlayers, myPlayer, myResources, hexMap, cells, myBees, myHives, bee, d, h
):
  match bee d:
    case Hex.BeeInfo{c, coordStr, hasFlower} Hex.DirE{}:
      %Equal.sym(Bool, U32.is_ge(myResources, wallCost), False{}, h) : {Bool.and(_, Hex.isWalkableCell(Hex.lookupNeighbor(hexMap, c, Hex.DirE{}))) == False{} : Bool}
      {==}
    case Hex.BeeInfo{c, coordStr, hasFlower} Hex.DirNE{}:
      %Equal.sym(Bool, U32.is_ge(myResources, wallCost), False{}, h) : {Bool.and(_, Hex.isWalkableCell(Hex.lookupNeighbor(hexMap, c, Hex.DirNE{}))) == False{} : Bool}
      {==}
    case Hex.BeeInfo{c, coordStr, hasFlower} Hex.DirNW{}:
      %Equal.sym(Bool, U32.is_ge(myResources, wallCost), False{}, h) : {Bool.and(_, Hex.isWalkableCell(Hex.lookupNeighbor(hexMap, c, Hex.DirNW{}))) == False{} : Bool}
      {==}
    case Hex.BeeInfo{c, coordStr, hasFlower} Hex.DirW{}:
      %Equal.sym(Bool, U32.is_ge(myResources, wallCost), False{}, h) : {Bool.and(_, Hex.isWalkableCell(Hex.lookupNeighbor(hexMap, c, Hex.DirW{}))) == False{} : Bool}
      {==}
    case Hex.BeeInfo{c, coordStr, hasFlower} Hex.DirSW{}:
      %Equal.sym(Bool, U32.is_ge(myResources, wallCost), False{}, h) : {Bool.and(_, Hex.isWalkableCell(Hex.lookupNeighbor(hexMap, c, Hex.DirSW{}))) == False{} : Bool}
      {==}
    case Hex.BeeInfo{c, coordStr, hasFlower} Hex.DirSE{}:
      %Equal.sym(Bool, U32.is_ge(myResources, wallCost), False{}, h) : {Bool.and(_, Hex.isWalkableCell(Hex.lookupNeighbor(hexMap, c, Hex.DirSE{}))) == False{} : Bool}
      {==}

def Laws.build_hive_blocked_without_resources(
  turn, maxTurns, beeCost, hiveCost, wallCost, numPlayers, myPlayer, myResources, hexMap, cells, myBees, myHives, bee, h
):
  match bee:
    case Hex.BeeInfo{c, coordStr, hasFlower}:
      %Equal.sym(Bool, U32.is_ge(myResources, hiveCost), False{}, h)
        : {Bool.and(_, Bool.and(Bool.not(hasFlower), Bool.and(Nat.is_lt(List.length(&2, Hex.HiveInfo, myHives), 8n), Bool.and(Hex.allHivesFar(myHives, c, 2n), Hex.hasAdjacentFlowerField(hexMap, c))))) == False{} : Bool}
      {==}

# ============================================================================
# 3b. Budget Reconciliation Conservation & Non-Overspending Proofs
# ============================================================================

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

def try_spend_sound(
  rem: Nat,
  cost: Nat,
  rem2: Nat,
  e: {Budget.trySpend(rem, cost) == Some{rem2} : Maybe<&2, Nat>}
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

def bool_pick_spend_sound(
  ok: Bool,
  +rem: Nat,
  +cost: Nat,
  +rem2: Nat,
  e: {Bool.pick(Maybe<&2, Nat>, ok, Budget.trySpend(rem, cost), None{}) == Some{rem2} : Maybe<&2, Nat>}
) -> {Nat.add(cost, rem2) == rem : Nat}:
  match ok:
    case True{}:
      try_spend_sound(rem, cost, rem2, e)
    case False{}:
      absurd({Nat.add(cost, rem2) == rem : Nat}, none_eq_some_absurd(rem2, e))

def try_spend_with_reserve_sound(
  +rem: Nat,
  +cost: Nat,
  reserve: Nat,
  +rem2: Nat,
  e: {Budget.trySpendWithReserve(rem, cost, reserve) == Some{rem2} : Maybe<&2, Nat>}
) -> {Nat.add(cost, rem2) == rem : Nat}:
  bool_pick_spend_sound(Budget.canSpendWithReserve(rem, cost, reserve), rem, cost, rem2, e)

def Laws.reserve_floor_conserves(rem, cost, reserve, rem2, h):
  try_spend_with_reserve_sound(rem, cost, reserve, rem2, h)

def resultTotal(res: Budget.ReconcileResult, wallCost: Nat, hiveCost: Nat, beeCost: Nat) -> Nat:
  match res:
    case Budget.ReconcileResult{rem, ords}:
      Nat.add(Budget.totalOrdersCost(ords, wallCost, hiveCost, beeCost), rem)

def prepend_some_total(
  +ord: Hex.Order,
  res: Budget.ReconcileResult,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat
) -> {resultTotal(Budget.prependMaybeOrder(Some{ord}, res), wallCost, hiveCost, beeCost)
      == Nat.add(Budget.orderCost(ord, wallCost, hiveCost, beeCost), resultTotal(res, wallCost, hiveCost, beeCost)) : Nat}:
  match res:
    case Budget.ReconcileResult{rem, ords}:
      nat_add_assoc(
        Budget.orderCost(ord, wallCost, hiveCost, beeCost),
        Budget.totalOrdersCost(ords, wallCost, hiveCost, beeCost),
        rem)

def emit_free_with_reserve_conserves(
  mo: Maybe<&2, Hex.Order>,
  +rem: Nat,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @+r: Nat -> @+res2: List<&2, String> -> {resultTotal(tail(r, res2), wallCost, hiveCost, beeCost) == r : Nat},
  hZero: @ord: Hex.Order -> {mo == Some{ord} : Maybe<&2, Hex.Order>} -> {Budget.orderCost(ord, wallCost, hiveCost, beeCost) == 0n : Nat}
) -> {resultTotal(Budget.emitFreeWithReserve(mo, rem, reserved, tail), wallCost, hiveCost, beeCost) == rem : Nat}:
  match mo:
    case None{}:
      tailOk(rem, reserved)
    case Some{+ord}:
      +res2 : List<&2, String> = Budget.addReserved(Budget.orderTarget(ord), reserved)
      e1 : {resultTotal(Budget.prependMaybeOrder(Some{ord}, tail(rem, res2)), wallCost, hiveCost, beeCost)
            == Nat.add(Budget.orderCost(ord, wallCost, hiveCost, beeCost), resultTotal(tail(rem, res2), wallCost, hiveCost, beeCost)) : Nat}
        = prepend_some_total(ord, tail(rem, res2), wallCost, hiveCost, beeCost)
      e2 : {Budget.orderCost(ord, wallCost, hiveCost, beeCost) == 0n : Nat} = hZero(ord, {==})
      e3 : {resultTotal(tail(rem, res2), wallCost, hiveCost, beeCost) == rem : Nat} = tailOk(rem, res2)
      %Equal.sym(Nat, resultTotal(Budget.prependMaybeOrder(Some{ord}, tail(rem, res2)), wallCost, hiveCost, beeCost), Nat.add(Budget.orderCost(ord, wallCost, hiveCost, beeCost), resultTotal(tail(rem, res2), wallCost, hiveCost, beeCost)), e1)
        : {_ == rem : Nat}
      %Equal.sym(Nat, Budget.orderCost(ord, wallCost, hiveCost, beeCost), 0n, e2)
        : {Nat.add(_, resultTotal(tail(rem, res2), wallCost, hiveCost, beeCost)) == rem : Nat}
      e3

def unSomeOrder(m: Maybe<&2, Hex.Order>, fallback: Hex.Order) -> Hex.Order:
  match m:
    case None{}:
      fallback
    case Some{x}:
      x

def some_inj_order(a: Hex.Order, b: Hex.Order, e: {Some{a} == Some{b} : Maybe<&2, Hex.Order>}) -> {a == b : Hex.Order}:
  %e : {unSomeOrder(Some{a}, a) == unSomeOrder(_, a) : Hex.Order}
  {==}

def maybe_order_disc(m: Maybe<&2, Hex.Order>) -> Type:
  match m:
    case None{}:
      Unit
    case Some{x}:
      Empty

def none_eq_some_absurd_order(x: Hex.Order, e: {None{} == Some{x} : Maybe<&2, Hex.Order>}) -> Empty:
  %e : maybe_order_disc(_)
  Unit{}

def free_order_zero_cost(
  coordStr: String,
  act: Hex.Action,
  +ord: Hex.Order,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  e: {Budget.freeOrderOfAction(coordStr, Some{act}) == Some{ord} : Maybe<&2, Hex.Order>}
) -> {Budget.orderCost(ord, wallCost, hiveCost, beeCost) == 0n : Nat}:
  match act:
    case Hex.ActMove{d}:
      +o1 : Hex.Order = Hex.Order{"MOVE", coordStr, True{}, d}
      e1 : {o1 == ord : Hex.Order} = some_inj_order(o1, ord, e)
      %e1 : {Budget.orderCost(_, wallCost, hiveCost, beeCost) == 0n : Nat}
      {==}
    case Hex.ActAttack{d}:
      +o1 : Hex.Order = Hex.Order{"ATTACK", coordStr, True{}, d}
      e1 : {o1 == ord : Hex.Order} = some_inj_order(o1, ord, e)
      %e1 : {Budget.orderCost(_, wallCost, hiveCost, beeCost) == 0n : Nat}
      {==}
    case Hex.ActForage{}:
      +o1 : Hex.Order = Hex.Order{"FORAGE", coordStr, False{}, Hex.DirE{}}
      e1 : {o1 == ord : Hex.Order} = some_inj_order(o1, ord, e)
      %e1 : {Budget.orderCost(_, wallCost, hiveCost, beeCost) == 0n : Nat}
      {==}
    case Hex.ActBuildWall{d}:
      absurd({Budget.orderCost(ord, wallCost, hiveCost, beeCost) == 0n : Nat}, none_eq_some_absurd_order(ord, e))
    case Hex.ActBuildHive{}:
      absurd({Budget.orderCost(ord, wallCost, hiveCost, beeCost) == 0n : Nat}, none_eq_some_absurd_order(ord, e))
    case Hex.ActStay{}:
      absurd({Budget.orderCost(ord, wallCost, hiveCost, beeCost) == 0n : Nat}, none_eq_some_absurd_order(ord, e))

def maybe_dir_disc(m: Maybe<&2, Hex.Direction>) -> Type:
  match m:
    case None{}:
      Unit
    case Some{x}:
      Empty

def none_eq_some_absurd_dir(x: Hex.Direction, e: {None{} == Some{x} : Maybe<&2, Hex.Direction>}) -> Empty:
  %e : maybe_dir_disc(_)
  Unit{}

def bool_pick_fallback_unwrap_zero_cost(
  +ord1: Hex.Order,
  +fallback: Maybe<&2, Hex.Order>,
  +ord2: Hex.Order,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  isRes: Bool,
  ih: @o: Hex.Order -> {fallback == Some{o} : Maybe<&2, Hex.Order>} -> {Budget.orderCost(o, wallCost, hiveCost, beeCost) == 0n : Nat},
  h1: {Budget.orderCost(ord1, wallCost, hiveCost, beeCost) == 0n : Nat},
  e: {Bool.pick(Maybe<&2, Hex.Order>, isRes, fallback, Some{ord1}) == Some{ord2} : Maybe<&2, Hex.Order>}
) -> {Budget.orderCost(ord2, wallCost, hiveCost, beeCost) == 0n : Nat}:
  match isRes:
    case True{}:
      ih(ord2, e)
    case False{}:
      e1 : {ord1 == ord2 : Hex.Order} = some_inj_order(ord1, ord2, e)
      %e1 : {Budget.orderCost(_, wallCost, hiveCost, beeCost) == 0n : Nat}
      h1

def pick_fallback_unwrap_zero_cost(
  mo: Maybe<&2, Hex.Order>,
  +reserved: List<&2, String>,
  +fallback: Maybe<&2, Hex.Order>,
  +ord: Hex.Order,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  hMo: @o: Hex.Order -> {mo == Some{o} : Maybe<&2, Hex.Order>} -> {Budget.orderCost(o, wallCost, hiveCost, beeCost) == 0n : Nat},
  ih: @o: Hex.Order -> {fallback == Some{o} : Maybe<&2, Hex.Order>} -> {Budget.orderCost(o, wallCost, hiveCost, beeCost) == 0n : Nat},
  e: {Budget.pickFallbackUnwrap(mo, reserved, fallback) == Some{ord} : Maybe<&2, Hex.Order>}
) -> {Budget.orderCost(ord, wallCost, hiveCost, beeCost) == 0n : Nat}:
  match mo:
    case None{}:
      ih(ord, e)
    case Some{+ord1}:
      bool_pick_fallback_unwrap_zero_cost(
        ord1,
        fallback,
        ord,
        wallCost,
        hiveCost,
        beeCost,
        Budget.isTargetReserved(Budget.orderTarget(ord1), reserved),
        ih,
        hMo(ord1, {==}),
        e)

def pick_fallback_zero_cost(
  +coordStr: String,
  fallbacks: List<&2, Hex.Action>,
  +reserved: List<&2, String>,
  +ord: Hex.Order,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  e: {Budget.pickFallbackOrder(coordStr, fallbacks, reserved) == Some{ord} : Maybe<&2, Hex.Order>}
) -> {Budget.orderCost(ord, wallCost, hiveCost, beeCost) == 0n : Nat}:
  match fallbacks:
    case Nil{}:
      absurd({Budget.orderCost(ord, wallCost, hiveCost, beeCost) == 0n : Nat}, none_eq_some_absurd_order(ord, e))
    case Con{+act, +rest}:
      pick_fallback_unwrap_zero_cost(
        Budget.freeOrderOfAction(coordStr, Some{act}),
        reserved,
        Budget.pickFallbackOrder(coordStr, rest, reserved),
        ord,
        wallCost,
        hiveCost,
        beeCost,
        +o => h => free_order_zero_cost(coordStr, act, o, wallCost, hiveCost, beeCost, h),
        +o => h => pick_fallback_zero_cost(coordStr, rest, reserved, o, wallCost, hiveCost, beeCost, h),
        e)

def spawn_with_budget_conserves(
  spent: Maybe<&2, Nat>,
  +coordStr: String,
  +d: Hex.Direction,
  +rem: Nat,
  +slotsRest: Nat,
  +reserved: List<&2, String>,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  tail: Nat -> Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @+r: Nat -> @s: Nat -> @+res2: List<&2, String> -> {resultTotal(tail(r, s, res2), wallCost, hiveCost, beeCost) == r : Nat},
  hSpent: @+r2: Nat -> {spent == Some{r2} : Maybe<&2, Nat>} -> {Nat.add(beeCost, r2) == rem : Nat}
) -> {resultTotal(Budget.spawnWithBudget(spent, coordStr, d, rem, slotsRest, reserved, tail), wallCost, hiveCost, beeCost) == rem : Nat}:
  match spent:
    case None{}:
      tailOk(rem, 1n+slotsRest, reserved)
    case Some{+rem2}:
      ord : Hex.Order = Hex.Order{"SPAWN", coordStr, True{}, d}
      +res2 : List<&2, String> = Budget.addReserved(Budget.targetOfCoordStr(coordStr, d), reserved)
      e1 : {resultTotal(Budget.prependMaybeOrder(Some{ord}, tail(rem2, slotsRest, res2)), wallCost, hiveCost, beeCost)
            == Nat.add(beeCost, resultTotal(tail(rem2, slotsRest, res2), wallCost, hiveCost, beeCost)) : Nat}
        = prepend_some_total(ord, tail(rem2, slotsRest, res2), wallCost, hiveCost, beeCost)
      e2 : {resultTotal(tail(rem2, slotsRest, res2), wallCost, hiveCost, beeCost) == rem2 : Nat} = tailOk(rem2, slotsRest, res2)
      e3 : {Nat.add(beeCost, rem2) == rem : Nat} = hSpent(rem2, {==})
      %Equal.sym(Nat, resultTotal(Budget.prependMaybeOrder(Some{ord}, tail(rem2, slotsRest, res2)), wallCost, hiveCost, beeCost), Nat.add(beeCost, resultTotal(tail(rem2, slotsRest, res2), wallCost, hiveCost, beeCost)), e1)
        : {_ == rem : Nat}
      %Equal.sym(Nat, resultTotal(tail(rem2, slotsRest, res2), wallCost, hiveCost, beeCost), rem2, e2)
        : {Nat.add(beeCost, _) == rem : Nat}
      e3

def plan_hive_spawns_step_conserves(
  md: Maybe<&2, Hex.Direction>,
  coordStr: String,
  +rem: Nat,
  +reserveFloor: Nat,
  +slotsRest: Nat,
  +reserved: List<&2, String>,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  tail: Nat -> Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @+r: Nat -> @s: Nat -> @+res2: List<&2, String> -> {resultTotal(tail(r, s, res2), wallCost, hiveCost, beeCost) == r : Nat}
) -> {resultTotal(Budget.planHiveSpawnsStep(md, coordStr, rem, beeCost, reserveFloor, slotsRest, reserved, tail), wallCost, hiveCost, beeCost) == rem : Nat}:
  match md:
    case None{}:
      tailOk(rem, 1n+slotsRest, reserved)
    case Some{d}:
      spawn_with_budget_conserves(
        Budget.trySpendWithReserve(rem, beeCost, reserveFloor),
        coordStr,
        d,
        rem,
        slotsRest,
        reserved,
        wallCost,
        hiveCost,
        beeCost,
        tail,
        tailOk,
        +r2 => h => try_spend_with_reserve_sound(rem, beeCost, reserveFloor, r2, h))

def plan_hive_spawns_conserves(
  hives: List<&2, Hex.HiveInfo>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +rem: Nat,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  spawnSlots: Nat,
  +reserveFloor: Nat,
  +reserved: List<&2, String>
) -> {resultTotal(Budget.planHiveSpawns(hives, hexMap, rem, beeCost, spawnSlots, reserveFloor, reserved), wallCost, hiveCost, beeCost) == rem : Nat}:
  match hives spawnSlots:
    case _ 0n:
      {==}
    case Nil{} 1n+slotsRest:
      {==}
    case Con{Hex.HiveInfo{c, +coordStr}, +rest} 1n+slotsRest:
      plan_hive_spawns_step_conserves(
        Budget.pickSpawnDir(hexMap, c, coordStr, Budget.allDirs(), reserved),
        coordStr,
        rem,
        reserveFloor,
        slotsRest,
        reserved,
        wallCost,
        hiveCost,
        beeCost,
        r => s => res2 => Budget.planHiveSpawns(rest, hexMap, r, beeCost, s, reserveFloor, res2),
        +r => s => +res2 => plan_hive_spawns_conserves(rest, hexMap, r, wallCost, hiveCost, beeCost, s, reserveFloor, res2))

def reconcile_spend_branch_conserves(
  spent: Maybe<&2, Nat>,
  +spendOrder: Hex.Order,
  +coordStr: String,
  +fallbacks: List<&2, Hex.Action>,
  +rem: Nat,
  +cost: Nat,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +wsOk: Nat,
  +wsFail: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @+r: Nat -> @+ws: Nat -> @+res2: List<&2, String> -> {resultTotal(tail(r, ws, res2), wallCost, hiveCost, beeCost) == r : Nat},
  hCost: {Budget.orderCost(spendOrder, wallCost, hiveCost, beeCost) == cost : Nat},
  hSpent: @+r2: Nat -> {spent == Some{r2} : Maybe<&2, Nat>} -> {Nat.add(cost, r2) == rem : Nat}
) -> {resultTotal(Budget.reconcileSpendBranch(spent, spendOrder, coordStr, fallbacks, rem, wsOk, wsFail, reserved, tail), wallCost, hiveCost, beeCost) == rem : Nat}:
  match spent:
    case None{}:
      emit_free_with_reserve_conserves(
        Budget.pickFallbackOrder(coordStr, fallbacks, reserved),
        rem,
        wallCost,
        hiveCost,
        beeCost,
        reserved,
        r => res2 => tail(r, wsFail, res2),
        +r => +res2 => tailOk(r, wsFail, res2),
        +ord => h => pick_fallback_zero_cost(coordStr, fallbacks, reserved, ord, wallCost, hiveCost, beeCost, h))
    case Some{+rem2}:
      +res2 : List<&2, String> = Budget.addReserved(Budget.orderTarget(spendOrder), reserved)
      e1 : {resultTotal(Budget.prependMaybeOrder(Some{spendOrder}, tail(rem2, wsOk, res2)), wallCost, hiveCost, beeCost)
            == Nat.add(Budget.orderCost(spendOrder, wallCost, hiveCost, beeCost), resultTotal(tail(rem2, wsOk, res2), wallCost, hiveCost, beeCost)) : Nat}
        = prepend_some_total(spendOrder, tail(rem2, wsOk, res2), wallCost, hiveCost, beeCost)
      e2 : {resultTotal(tail(rem2, wsOk, res2), wallCost, hiveCost, beeCost) == rem2 : Nat} = tailOk(rem2, wsOk, res2)
      e3 : {Nat.add(cost, rem2) == rem : Nat} = hSpent(rem2, {==})
      %Equal.sym(Nat, resultTotal(Budget.prependMaybeOrder(Some{spendOrder}, tail(rem2, wsOk, res2)), wallCost, hiveCost, beeCost), Nat.add(Budget.orderCost(spendOrder, wallCost, hiveCost, beeCost), resultTotal(tail(rem2, wsOk, res2), wallCost, hiveCost, beeCost)), e1)
        : {_ == rem : Nat}
      %Equal.sym(Nat, Budget.orderCost(spendOrder, wallCost, hiveCost, beeCost), cost, hCost)
        : {Nat.add(_, resultTotal(tail(rem2, wsOk, res2), wallCost, hiveCost, beeCost)) == rem : Nat}
      %Equal.sym(Nat, resultTotal(tail(rem2, wsOk, res2), wallCost, hiveCost, beeCost), rem2, e2)
        : {Nat.add(cost, _) == rem : Nat}
      e3

def reconcile_spend_conserves(
  isRes: Bool,
  spent: Maybe<&2, Nat>,
  +spendOrder: Hex.Order,
  +coordStr: String,
  +fallbacks: List<&2, Hex.Action>,
  +rem: Nat,
  +cost: Nat,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +wsOk: Nat,
  +wsFail: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @+r: Nat -> @+ws: Nat -> @+res2: List<&2, String> -> {resultTotal(tail(r, ws, res2), wallCost, hiveCost, beeCost) == r : Nat},
  hCost: {Budget.orderCost(spendOrder, wallCost, hiveCost, beeCost) == cost : Nat},
  hSpent: @+r2: Nat -> {spent == Some{r2} : Maybe<&2, Nat>} -> {Nat.add(cost, r2) == rem : Nat}
) -> {resultTotal(Budget.reconcileSpend(isRes, spent, spendOrder, coordStr, fallbacks, rem, wsOk, wsFail, reserved, tail), wallCost, hiveCost, beeCost) == rem : Nat}:
  match isRes:
    case True{}:
      emit_free_with_reserve_conserves(
        Budget.pickFallbackOrder(coordStr, fallbacks, reserved),
        rem,
        wallCost,
        hiveCost,
        beeCost,
        reserved,
        r => res2 => tail(r, wsFail, res2),
        +r => +res2 => tailOk(r, wsFail, res2),
        +ord => h => pick_fallback_zero_cost(coordStr, fallbacks, reserved, ord, wallCost, hiveCost, beeCost, h))
    case False{}:
      reconcile_spend_branch_conserves(spent, spendOrder, coordStr, fallbacks, rem, cost, wallCost, hiveCost, beeCost, wsOk, wsFail, reserved, tail, tailOk, hCost, hSpent)

def reconcile_move_branch_conserves(
  isRes: Bool,
  +ord: Hex.Order,
  +coordStr: String,
  +fallbacks: List<&2, Hex.Action>,
  +rem: Nat,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @+r: Nat -> @+res2: List<&2, String> -> {resultTotal(tail(r, res2), wallCost, hiveCost, beeCost) == r : Nat},
  hCost: {Budget.orderCost(ord, wallCost, hiveCost, beeCost) == 0n : Nat}
) -> {resultTotal(Budget.reconcileMoveBranch(isRes, ord, coordStr, fallbacks, rem, reserved, tail), wallCost, hiveCost, beeCost) == rem : Nat}:
  match isRes:
    case True{}:
      emit_free_with_reserve_conserves(
        Budget.pickFallbackOrder(coordStr, fallbacks, reserved),
        rem,
        wallCost,
        hiveCost,
        beeCost,
        reserved,
        tail,
        tailOk,
        +o => h => pick_fallback_zero_cost(coordStr, fallbacks, reserved, o, wallCost, hiveCost, beeCost, h))
    case False{}:
      +res2 : List<&2, String> = Budget.addReserved(Budget.orderTarget(ord), reserved)
      e1 : {resultTotal(Budget.prependMaybeOrder(Some{ord}, tail(rem, res2)), wallCost, hiveCost, beeCost)
            == Nat.add(Budget.orderCost(ord, wallCost, hiveCost, beeCost), resultTotal(tail(rem, res2), wallCost, hiveCost, beeCost)) : Nat}
        = prepend_some_total(ord, tail(rem, res2), wallCost, hiveCost, beeCost)
      %Equal.sym(Nat, resultTotal(Budget.prependMaybeOrder(Some{ord}, tail(rem, res2)), wallCost, hiveCost, beeCost), Nat.add(Budget.orderCost(ord, wallCost, hiveCost, beeCost), resultTotal(tail(rem, res2), wallCost, hiveCost, beeCost)), e1)
        : {_ == rem : Nat}
      %Equal.sym(Nat, Budget.orderCost(ord, wallCost, hiveCost, beeCost), 0n, hCost)
        : {Nat.add(_, resultTotal(tail(rem, res2), wallCost, hiveCost, beeCost)) == rem : Nat}
      tailOk(rem, res2)

def reconcile_move_conserves(
  +coordStr: String,
  d: Hex.Direction,
  +fallbacks: List<&2, Hex.Action>,
  +rem: Nat,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @+r: Nat -> @+res2: List<&2, String> -> {resultTotal(tail(r, res2), wallCost, hiveCost, beeCost) == r : Nat}
) -> {resultTotal(Budget.reconcileMove(coordStr, d, fallbacks, rem, reserved, tail), wallCost, hiveCost, beeCost) == rem : Nat}:
  +ord : Hex.Order = Hex.Order{"MOVE", coordStr, True{}, d}
  reconcile_move_branch_conserves(
    Budget.isTargetReserved(Budget.orderTarget(ord), reserved),
    ord,
    coordStr,
    fallbacks,
    rem,
    wallCost,
    hiveCost,
    beeCost,
    reserved,
    tail,
    tailOk,
    {==})

def reconcile_one_bee_conserves(
  +coordStr: String,
  primary: Maybe<&2, Hex.Action>,
  +fallbacks: List<&2, Hex.Action>,
  +rem: Nat,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +wallSlots: Nat,
  +reserveFloor: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @+r: Nat -> @+ws: Nat -> @+res2: List<&2, String> -> {resultTotal(tail(r, ws, res2), wallCost, hiveCost, beeCost) == r : Nat}
) -> {resultTotal(Budget.reconcileOneBee(coordStr, primary, fallbacks, rem, wallCost, hiveCost, wallSlots, reserveFloor, reserved, tail), wallCost, hiveCost, beeCost) == rem : Nat}:
  match primary:
    case None{}:
      emit_free_with_reserve_conserves(
        Budget.pickFallbackOrder(coordStr, fallbacks, reserved),
        rem,
        wallCost,
        hiveCost,
        beeCost,
        reserved,
        r => res2 => tail(r, wallSlots, res2),
        +r => +res2 => tailOk(r, wallSlots, res2),
        +o => h => pick_fallback_zero_cost(coordStr, fallbacks, reserved, o, wallCost, hiveCost, beeCost, h))
    case Some{act}:
      match act:
        case Hex.ActMove{d}:
          reconcile_move_conserves(coordStr, d, fallbacks, rem, wallCost, hiveCost, beeCost, reserved, r => res2 => tail(r, wallSlots, res2), +r => +res2 => tailOk(r, wallSlots, res2))
        case Hex.ActAttack{d}:
          ord : Hex.Order = Hex.Order{"ATTACK", coordStr, True{}, d}
          e1 : {resultTotal(Budget.prependMaybeOrder(Some{ord}, tail(rem, wallSlots, reserved)), wallCost, hiveCost, beeCost)
                == Nat.add(0n, resultTotal(tail(rem, wallSlots, reserved), wallCost, hiveCost, beeCost)) : Nat}
            = prepend_some_total(ord, tail(rem, wallSlots, reserved), wallCost, hiveCost, beeCost)
          %Equal.sym(Nat, resultTotal(Budget.prependMaybeOrder(Some{ord}, tail(rem, wallSlots, reserved)), wallCost, hiveCost, beeCost), resultTotal(tail(rem, wallSlots, reserved), wallCost, hiveCost, beeCost), e1)
            : {_ == rem : Nat}
          tailOk(rem, wallSlots, reserved)
        case Hex.ActForage{}:
          ord : Hex.Order = Hex.Order{"FORAGE", coordStr, False{}, Hex.DirE{}}
          e1 : {resultTotal(Budget.prependMaybeOrder(Some{ord}, tail(rem, wallSlots, reserved)), wallCost, hiveCost, beeCost)
                == Nat.add(0n, resultTotal(tail(rem, wallSlots, reserved), wallCost, hiveCost, beeCost)) : Nat}
            = prepend_some_total(ord, tail(rem, wallSlots, reserved), wallCost, hiveCost, beeCost)
          %Equal.sym(Nat, resultTotal(Budget.prependMaybeOrder(Some{ord}, tail(rem, wallSlots, reserved)), wallCost, hiveCost, beeCost), resultTotal(tail(rem, wallSlots, reserved), wallCost, hiveCost, beeCost), e1)
            : {_ == rem : Nat}
          tailOk(rem, wallSlots, reserved)
        case Hex.ActBuildWall{d}:
          match wallSlots:
            case 0n:
              emit_free_with_reserve_conserves(
                Budget.pickFallbackOrder(coordStr, fallbacks, reserved),
                rem,
                wallCost,
                hiveCost,
                beeCost,
                reserved,
                r => res2 => tail(r, 0n, res2),
                +r => +res2 => tailOk(r, 0n, res2),
                +o => h => pick_fallback_zero_cost(coordStr, fallbacks, reserved, o, wallCost, hiveCost, beeCost, h))
            case 1n+wsRest:
              +ord : Hex.Order = Hex.Order{"BUILD_WALL", coordStr, True{}, d}
              reconcile_spend_conserves(
                Budget.isTargetReserved(Budget.orderTarget(ord), reserved),
                Budget.trySpendWithReserve(rem, wallCost, reserveFloor),
                ord,
                coordStr,
                fallbacks,
                rem,
                wallCost,
                wallCost,
                hiveCost,
                beeCost,
                wsRest,
                1n+wsRest,
                reserved,
                tail,
                tailOk,
                {==},
                +r2 => h => try_spend_with_reserve_sound(rem, wallCost, reserveFloor, r2, h))
        case Hex.ActBuildHive{}:
          +ord : Hex.Order = Hex.Order{"BUILD_HIVE", coordStr, False{}, Hex.DirE{}}
          reconcile_spend_conserves(
            Budget.isTargetReserved(Budget.orderTarget(ord), reserved),
            Budget.trySpend(rem, hiveCost),
            ord,
            coordStr,
            fallbacks,
            rem,
            hiveCost,
            wallCost,
            hiveCost,
            beeCost,
            wallSlots,
            wallSlots,
            reserved,
            tail,
            tailOk,
            {==},
            +r2 => h => try_spend_sound(rem, hiveCost, r2, h))
        case Hex.ActStay{}:
          tailOk(rem, wallSlots, reserved)

def reconcile_all_conserves(
  decisions: List<&2, Budget.BeeDecision>,
  +hives: List<&2, Hex.HiveInfo>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +rem: Nat,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +spawnSlots: Nat,
  +wallSlots: Nat,
  +reserveFloor: Nat,
  +reserved: List<&2, String>
) -> {resultTotal(Budget.reconcileAll(decisions, hives, hexMap, rem, wallCost, hiveCost, beeCost, spawnSlots, wallSlots, reserveFloor, reserved), wallCost, hiveCost, beeCost) == rem : Nat}:
  match decisions:
    case Nil{}:
      plan_hive_spawns_conserves(hives, hexMap, rem, wallCost, hiveCost, beeCost, spawnSlots, reserveFloor, reserved)
    case Con{Budget.BeeDecision{coordStr, primary, fallbacks}, +rest}:
      reconcile_one_bee_conserves(
        coordStr,
        primary,
        fallbacks,
        rem,
        wallCost,
        hiveCost,
        beeCost,
        wallSlots,
        reserveFloor,
        reserved,
        r => ws2 => res2 => Budget.reconcileAll(rest, hives, hexMap, r, wallCost, hiveCost, beeCost, spawnSlots, ws2, reserveFloor, res2),
        +r => +ws2 => +res2 => reconcile_all_conserves(rest, hives, hexMap, r, wallCost, hiveCost, beeCost, spawnSlots, ws2, reserveFloor, res2))

def reconcile_result_le(
  res: Budget.ReconcileResult,
  +budget: Nat,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  eq: {resultTotal(res, wallCost, hiveCost, beeCost) == budget : Nat}
) -> {Nat.is_le(Budget.totalOrdersCost(Budget.reconcileOrders(res), wallCost, hiveCost, beeCost), budget) == True{} : Bool}:
  match res:
    case Budget.ReconcileResult{finalRem, ords}:
      %eq : {Nat.is_le(Budget.totalOrdersCost(ords, wallCost, hiveCost, beeCost), _) == True{} : Bool}
      nat_le_add_r(Budget.totalOrdersCost(ords, wallCost, hiveCost, beeCost), finalRem)

def Laws.reconcile_macro_never_overspends(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, spawnSlots, wallSlots, reserveFloor):
  reconcile_result_le(
    Budget.reconcileAll(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, spawnSlots, wallSlots, reserveFloor, Nil{}),
    budget,
    wallCost,
    hiveCost,
    beeCost,
    reconcile_all_conserves(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, spawnSlots, wallSlots, reserveFloor, Nil{}))

def Laws.reconcile_never_overspends(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, turn, maxTurns, numBees, numHives):
  reconcile_result_le(
    Budget.reconcileAll(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, Budget.spawnSlotsFor(turn, maxTurns, numBees, numHives), 2n, 0n, Nil{}),
    budget,
    wallCost,
    hiveCost,
    beeCost,
    reconcile_all_conserves(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, Budget.spawnSlotsFor(turn, maxTurns, numBees, numHives), 2n, 0n, Nil{}))

# ============================================================================
# 3b. No-Target-Collision & Spawn Cutoff/Cap Proofs
# ============================================================================

def bool_pick_fallback_unwrap_not_reserved(
  +ord1: Hex.Order,
  +fallback: Maybe<&2, Hex.Order>,
  +reserved: List<&2, String>,
  +ord2: Hex.Order,
  +isRes: Bool,
  hIsRes: {Budget.isTargetReserved(Budget.orderTarget(ord1), reserved) == isRes : Bool},
  ih: @o: Hex.Order -> {fallback == Some{o} : Maybe<&2, Hex.Order>} -> {Budget.isTargetReserved(Budget.orderTarget(o), reserved) == False{} : Bool},
  e: {Bool.pick(Maybe<&2, Hex.Order>, isRes, fallback, Some{ord1}) == Some{ord2} : Maybe<&2, Hex.Order>}
) -> {Budget.isTargetReserved(Budget.orderTarget(ord2), reserved) == False{} : Bool}:
  match isRes:
    case True{}:
      ih(ord2, e)
    case False{}:
      e1 : {ord1 == ord2 : Hex.Order} = some_inj_order(ord1, ord2, e)
      %e1 : {Budget.isTargetReserved(Budget.orderTarget(_), reserved) == False{} : Bool}
      hIsRes

def pick_fallback_unwrap_not_reserved(
  mo: Maybe<&2, Hex.Order>,
  +reserved: List<&2, String>,
  +fallback: Maybe<&2, Hex.Order>,
  +ord: Hex.Order,
  ih: @o: Hex.Order -> {fallback == Some{o} : Maybe<&2, Hex.Order>} -> {Budget.isTargetReserved(Budget.orderTarget(o), reserved) == False{} : Bool},
  e: {Budget.pickFallbackUnwrap(mo, reserved, fallback) == Some{ord} : Maybe<&2, Hex.Order>}
) -> {Budget.isTargetReserved(Budget.orderTarget(ord), reserved) == False{} : Bool}:
  match mo:
    case None{}:
      ih(ord, e)
    case Some{+ord1}:
      bool_pick_fallback_unwrap_not_reserved(
        ord1,
        fallback,
        reserved,
        ord,
        Budget.isTargetReserved(Budget.orderTarget(ord1), reserved),
        {==},
        ih,
        e)

def pick_fallback_not_reserved(
  +coordStr: String,
  fallbacks: List<&2, Hex.Action>,
  +reserved: List<&2, String>,
  +ord: Hex.Order,
  e: {Budget.pickFallbackOrder(coordStr, fallbacks, reserved) == Some{ord} : Maybe<&2, Hex.Order>}
) -> {Budget.isTargetReserved(Budget.orderTarget(ord), reserved) == False{} : Bool}:
  match fallbacks:
    case Nil{}:
      absurd({Budget.isTargetReserved(Budget.orderTarget(ord), reserved) == False{} : Bool}, none_eq_some_absurd_order(ord, e))
    case Con{+act, +rest}:
      pick_fallback_unwrap_not_reserved(
        Budget.freeOrderOfAction(coordStr, Some{act}),
        reserved,
        Budget.pickFallbackOrder(coordStr, rest, reserved),
        ord,
        +o => h => pick_fallback_not_reserved(coordStr, rest, reserved, o, h),
        e)

def reconcile_orders_prepend_some(
  ord: Hex.Order,
  res: Budget.ReconcileResult
) -> {Budget.reconcileOrders(Budget.prependMaybeOrder(Some{ord}, res)) == Con{ord, Budget.reconcileOrders(res)} : List<&2, Hex.Order>}:
  match res:
    case Budget.ReconcileResult{rem, ords}:
      {==}

def cons_no_collision_helper(
  +ord: Hex.Order,
  +seen: List<&2, String>,
  +res: Budget.ReconcileResult,
  hNotRes: {Budget.isTargetReserved(Budget.orderTarget(ord), seen) == False{} : Bool},
  hRest: {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(res), Budget.addReserved(Budget.orderTarget(ord), seen)) == True{} : Bool}
) -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(Budget.prependMaybeOrder(Some{ord}, res)), seen) == True{} : Bool}:
  e1 : {Budget.reconcileOrders(Budget.prependMaybeOrder(Some{ord}, res)) == Con{ord, Budget.reconcileOrders(res)} : List<&2, Hex.Order>}
    = reconcile_orders_prepend_some(ord, res)
  %Equal.sym(List<&2, Hex.Order>, Budget.reconcileOrders(Budget.prependMaybeOrder(Some{ord}, res)), Con{ord, Budget.reconcileOrders(res)}, e1)
    : {Budget.ordersNoTargetCollisions(_, seen) == True{} : Bool}
  %Equal.sym(Bool, Budget.isTargetReserved(Budget.orderTarget(ord), seen), False{}, hNotRes)
    : {Bool.and(Bool.not(_), Budget.ordersNoTargetCollisions(Budget.reconcileOrders(res), Budget.addReserved(Budget.orderTarget(ord), seen))) == True{} : Bool}
  hRest

def emit_free_with_reserve_no_collisions(
  mo: Maybe<&2, Hex.Order>,
  +rem: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @r: Nat -> @+res2: List<&2, String> -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(tail(r, res2)), res2) == True{} : Bool},
  hFree: @o: Hex.Order -> {mo == Some{o} : Maybe<&2, Hex.Order>} -> {Budget.isTargetReserved(Budget.orderTarget(o), reserved) == False{} : Bool}
) -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(Budget.emitFreeWithReserve(mo, rem, reserved, tail)), reserved) == True{} : Bool}:
  match mo:
    case None{}:
      tailOk(rem, reserved)
    case Some{+ord}:
      +res2 : List<&2, String> = Budget.addReserved(Budget.orderTarget(ord), reserved)
      cons_no_collision_helper(
        ord,
        reserved,
        tail(rem, res2),
        hFree(ord, {==}),
        tailOk(rem, res2))

def check_not_reserved_false(
  +b: Bool,
  h: {Bool.not(b) == True{} : Bool}
) -> {b == False{} : Bool}:
  match b:
    case False{}:
      {==}
    case True{}:
      absurd({True{} == False{} : Bool}, false_eq_true_absurd(h))

def unSomeDir(m: Maybe<&2, Hex.Direction>, fallback: Hex.Direction) -> Hex.Direction:
  match m:
    case None{}:
      fallback
    case Some{x}:
      x

def some_inj_dir(a: Hex.Direction, b: Hex.Direction, e: {Some{a} == Some{b} : Maybe<&2, Hex.Direction>}) -> {a == b : Hex.Direction}:
  %e : {unSomeDir(Some{a}, a) == unSomeDir(_, a) : Hex.Direction}
  {==}

def bool_pick_spawn_dir_not_reserved(
  +coordStr: String,
  +d1: Hex.Direction,
  +tail: Maybe<&2, Hex.Direction>,
  +reserved: List<&2, String>,
  +d2: Hex.Direction,
  +walkable: Bool,
  +free: Bool,
  hFree: {Bool.not(Budget.isTargetReserved(Budget.targetOfCoordStr(coordStr, d1), reserved)) == free : Bool},
  ih: {tail == Some{d2} : Maybe<&2, Hex.Direction>} -> {Budget.isTargetReserved(Budget.targetOfCoordStr(coordStr, d2), reserved) == False{} : Bool},
  e: {Bool.pick(Maybe<&2, Hex.Direction>, Bool.and(walkable, free), Some{d1}, tail) == Some{d2} : Maybe<&2, Hex.Direction>}
) -> {Budget.isTargetReserved(Budget.targetOfCoordStr(coordStr, d2), reserved) == False{} : Bool}:
  match walkable free:
    case True{} True{}:
      e1 : {d1 == d2 : Hex.Direction} = some_inj_dir(d1, d2, e)
      %e1 : {Budget.isTargetReserved(Budget.targetOfCoordStr(coordStr, _), reserved) == False{} : Bool}
      check_not_reserved_false(Budget.isTargetReserved(Budget.targetOfCoordStr(coordStr, d1), reserved), hFree)
    case False{} _:
      ih(e)
    case True{} False{}:
      ih(e)

def pick_spawn_dir_not_reserved(
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +c: Hex.Coords,
  +coordStr: String,
  dirs: List<&2, Hex.Direction>,
  +reserved: List<&2, String>,
  +d: Hex.Direction,
  e: {Budget.pickSpawnDir(hexMap, c, coordStr, dirs, reserved) == Some{d} : Maybe<&2, Hex.Direction>}
) -> {Budget.isTargetReserved(Budget.targetOfCoordStr(coordStr, d), reserved) == False{} : Bool}:
  match dirs:
    case Nil{}:
      absurd({Budget.isTargetReserved(Budget.targetOfCoordStr(coordStr, d), reserved) == False{} : Bool}, none_eq_some_absurd_dir(d, e))
    case Con{+d1, +rest}:
      bool_pick_spawn_dir_not_reserved(
        coordStr,
        d1,
        Budget.pickSpawnDir(hexMap, c, coordStr, rest, reserved),
        reserved,
        d,
        Hex.isWalkableCell(Hex.lookupNeighbor(hexMap, c, d1)),
        Bool.not(Budget.isTargetReserved(Budget.targetOfCoordStr(coordStr, d1), reserved)),
        {==},
        h => pick_spawn_dir_not_reserved(hexMap, c, coordStr, rest, reserved, d, h),
        e)

def spawn_with_budget_no_collisions(
  spent: Maybe<&2, Nat>,
  +coordStr: String,
  +d: Hex.Direction,
  rem: Nat,
  +slotsRest: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @r: Nat -> @s: Nat -> @+res2: List<&2, String> -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(tail(r, s, res2)), res2) == True{} : Bool},
  hNotRes: {Budget.isTargetReserved(Budget.targetOfCoordStr(coordStr, d), reserved) == False{} : Bool}
) -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(Budget.spawnWithBudget(spent, coordStr, d, rem, slotsRest, reserved, tail)), reserved) == True{} : Bool}:
  match spent:
    case None{}:
      tailOk(rem, 1n+slotsRest, reserved)
    case Some{+rem2}:
      +ord : Hex.Order = Hex.Order{"SPAWN", coordStr, True{}, d}
      +res2 : List<&2, String> = Budget.addReserved(Budget.targetOfCoordStr(coordStr, d), reserved)
      cons_no_collision_helper(
        ord,
        reserved,
        tail(rem2, slotsRest, res2),
        hNotRes,
        tailOk(rem2, slotsRest, res2))

def plan_hive_spawns_step_no_collisions(
  md: Maybe<&2, Hex.Direction>,
  +coordStr: String,
  +rem: Nat,
  beeCost: Nat,
  reserveFloor: Nat,
  slotsRest: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @r: Nat -> @s: Nat -> @+res2: List<&2, String> -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(tail(r, s, res2)), res2) == True{} : Bool},
  hDir: @d: Hex.Direction -> {md == Some{d} : Maybe<&2, Hex.Direction>} -> {Budget.isTargetReserved(Budget.targetOfCoordStr(coordStr, d), reserved) == False{} : Bool}
) -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(Budget.planHiveSpawnsStep(md, coordStr, rem, beeCost, reserveFloor, slotsRest, reserved, tail)), reserved) == True{} : Bool}:
  match md:
    case None{}:
      tailOk(rem, 1n+slotsRest, reserved)
    case Some{+d}:
      spawn_with_budget_no_collisions(
        Budget.trySpendWithReserve(rem, beeCost, reserveFloor),
        coordStr,
        d,
        rem,
        slotsRest,
        reserved,
        tail,
        tailOk,
        hDir(d, {==}))

def plan_hive_spawns_no_collisions(
  hives: List<&2, Hex.HiveInfo>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  rem: Nat,
  +beeCost: Nat,
  spawnSlots: Nat,
  +reserveFloor: Nat,
  +reserved: List<&2, String>
) -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(Budget.planHiveSpawns(hives, hexMap, rem, beeCost, spawnSlots, reserveFloor, reserved)), reserved) == True{} : Bool}:
  match hives spawnSlots:
    case _ 0n:
      {==}
    case Nil{} 1n+slotsRest:
      {==}
    case Con{Hex.HiveInfo{+c, +coordStr}, +rest} 1n+slotsRest:
      plan_hive_spawns_step_no_collisions(
        Budget.pickSpawnDir(hexMap, c, coordStr, Budget.allDirs(), reserved),
        coordStr,
        rem,
        beeCost,
        reserveFloor,
        slotsRest,
        reserved,
        r => s => res2 => Budget.planHiveSpawns(rest, hexMap, r, beeCost, s, reserveFloor, res2),
        r => s => +res2 => plan_hive_spawns_no_collisions(rest, hexMap, r, beeCost, s, reserveFloor, res2),
        +d => h => pick_spawn_dir_not_reserved(hexMap, c, coordStr, Budget.allDirs(), reserved, d, h))

def reconcile_spend_branch_no_collisions(
  spent: Maybe<&2, Nat>,
  +spendOrder: Hex.Order,
  +coordStr: String,
  +fallbacks: List<&2, Hex.Action>,
  +rem: Nat,
  +wsOk: Nat,
  +wsFail: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @r: Nat -> @ws: Nat -> @+res2: List<&2, String> -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(tail(r, ws, res2)), res2) == True{} : Bool},
  hNotRes: {Budget.isTargetReserved(Budget.orderTarget(spendOrder), reserved) == False{} : Bool}
) -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(Budget.reconcileSpendBranch(spent, spendOrder, coordStr, fallbacks, rem, wsOk, wsFail, reserved, tail)), reserved) == True{} : Bool}:
  match spent:
    case None{}:
      emit_free_with_reserve_no_collisions(
        Budget.pickFallbackOrder(coordStr, fallbacks, reserved),
        rem,
        reserved,
        r => res2 => tail(r, wsFail, res2),
        r => +res2 => tailOk(r, wsFail, res2),
        +o => h => pick_fallback_not_reserved(coordStr, fallbacks, reserved, o, h))
    case Some{+rem2}:
      +res2 : List<&2, String> = Budget.addReserved(Budget.orderTarget(spendOrder), reserved)
      cons_no_collision_helper(
        spendOrder,
        reserved,
        tail(rem2, wsOk, res2),
        hNotRes,
        tailOk(rem2, wsOk, res2))

def reconcile_spend_no_collisions(
  +isRes: Bool,
  spent: Maybe<&2, Nat>,
  +spendOrder: Hex.Order,
  +coordStr: String,
  +fallbacks: List<&2, Hex.Action>,
  +rem: Nat,
  +wsOk: Nat,
  +wsFail: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @r: Nat -> @ws: Nat -> @+res2: List<&2, String> -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(tail(r, ws, res2)), res2) == True{} : Bool},
  hIsRes: {Budget.isTargetReserved(Budget.orderTarget(spendOrder), reserved) == isRes : Bool}
) -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(Budget.reconcileSpend(isRes, spent, spendOrder, coordStr, fallbacks, rem, wsOk, wsFail, reserved, tail)), reserved) == True{} : Bool}:
  match isRes:
    case True{}:
      emit_free_with_reserve_no_collisions(
        Budget.pickFallbackOrder(coordStr, fallbacks, reserved),
        rem,
        reserved,
        r => res2 => tail(r, wsFail, res2),
        r => +res2 => tailOk(r, wsFail, res2),
        +o => h => pick_fallback_not_reserved(coordStr, fallbacks, reserved, o, h))
    case False{}:
      reconcile_spend_branch_no_collisions(spent, spendOrder, coordStr, fallbacks, rem, wsOk, wsFail, reserved, tail, tailOk, hIsRes)

def reconcile_move_branch_no_collisions(
  +isRes: Bool,
  +ord: Hex.Order,
  +coordStr: String,
  +fallbacks: List<&2, Hex.Action>,
  +rem: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @r: Nat -> @+res2: List<&2, String> -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(tail(r, res2)), res2) == True{} : Bool},
  hIsRes: {Budget.isTargetReserved(Budget.orderTarget(ord), reserved) == isRes : Bool}
) -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(Budget.reconcileMoveBranch(isRes, ord, coordStr, fallbacks, rem, reserved, tail)), reserved) == True{} : Bool}:
  match isRes:
    case True{}:
      emit_free_with_reserve_no_collisions(
        Budget.pickFallbackOrder(coordStr, fallbacks, reserved),
        rem,
        reserved,
        tail,
        tailOk,
        +o => h => pick_fallback_not_reserved(coordStr, fallbacks, reserved, o, h))
    case False{}:
      +res2 : List<&2, String> = Budget.addReserved(Budget.orderTarget(ord), reserved)
      cons_no_collision_helper(
        ord,
        reserved,
        tail(rem, res2),
        hIsRes,
        tailOk(rem, res2))

def reconcile_move_no_collisions(
  +coordStr: String,
  +d: Hex.Direction,
  +fallbacks: List<&2, Hex.Action>,
  +rem: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @r: Nat -> @+res2: List<&2, String> -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(tail(r, res2)), res2) == True{} : Bool}
) -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(Budget.reconcileMove(coordStr, d, fallbacks, rem, reserved, tail)), reserved) == True{} : Bool}:
  +ord : Hex.Order = Hex.Order{"MOVE", coordStr, True{}, d}
  reconcile_move_branch_no_collisions(
    Budget.isTargetReserved(Budget.orderTarget(ord), reserved),
    ord,
    coordStr,
    fallbacks,
    rem,
    reserved,
    tail,
    tailOk,
    {==})

def reconcile_one_bee_no_collisions(
  +coordStr: String,
  primary: Maybe<&2, Hex.Action>,
  +fallbacks: List<&2, Hex.Action>,
  +rem: Nat,
  wallCost: Nat,
  hiveCost: Nat,
  +wallSlots: Nat,
  reserveFloor: Nat,
  +reserved: List<&2, String>,
  tail: Nat -> Nat -> List<&2, String> -> Budget.ReconcileResult,
  tailOk: @r: Nat -> @ws: Nat -> @+res2: List<&2, String> -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(tail(r, ws, res2)), res2) == True{} : Bool}
) -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(Budget.reconcileOneBee(coordStr, primary, fallbacks, rem, wallCost, hiveCost, wallSlots, reserveFloor, reserved, tail)), reserved) == True{} : Bool}:
  match primary:
    case None{}:
      emit_free_with_reserve_no_collisions(
        Budget.pickFallbackOrder(coordStr, fallbacks, reserved),
        rem,
        reserved,
        r => res2 => tail(r, wallSlots, res2),
        r => +res2 => tailOk(r, wallSlots, res2),
        +o => h => pick_fallback_not_reserved(coordStr, fallbacks, reserved, o, h))
    case Some{act}:
      match act:
        case Hex.ActMove{d}:
          reconcile_move_no_collisions(coordStr, d, fallbacks, rem, reserved, r => res2 => tail(r, wallSlots, res2), r => +res2 => tailOk(r, wallSlots, res2))
        case Hex.ActAttack{d}:
          +ord : Hex.Order = Hex.Order{"ATTACK", coordStr, True{}, d}
          cons_no_collision_helper(ord, reserved, tail(rem, wallSlots, reserved), {==}, tailOk(rem, wallSlots, reserved))
        case Hex.ActForage{}:
          +ord : Hex.Order = Hex.Order{"FORAGE", coordStr, False{}, Hex.DirE{}}
          cons_no_collision_helper(ord, reserved, tail(rem, wallSlots, reserved), {==}, tailOk(rem, wallSlots, reserved))
        case Hex.ActBuildWall{d}:
          match wallSlots:
            case 0n:
              emit_free_with_reserve_no_collisions(
                Budget.pickFallbackOrder(coordStr, fallbacks, reserved),
                rem,
                reserved,
                r => res2 => tail(r, 0n, res2),
                r => +res2 => tailOk(r, 0n, res2),
                +o => h => pick_fallback_not_reserved(coordStr, fallbacks, reserved, o, h))
            case 1n+wsRest:
              +ord : Hex.Order = Hex.Order{"BUILD_WALL", coordStr, True{}, d}
              reconcile_spend_no_collisions(
                Budget.isTargetReserved(Budget.orderTarget(ord), reserved),
                Budget.trySpendWithReserve(rem, wallCost, reserveFloor),
                ord,
                coordStr,
                fallbacks,
                rem,
                wsRest,
                1n+wsRest,
                reserved,
                tail,
                tailOk,
                {==})
        case Hex.ActBuildHive{}:
          +ord : Hex.Order = Hex.Order{"BUILD_HIVE", coordStr, False{}, Hex.DirE{}}
          reconcile_spend_no_collisions(
            Budget.isTargetReserved(Budget.orderTarget(ord), reserved),
            Budget.trySpend(rem, hiveCost),
            ord,
            coordStr,
            fallbacks,
            rem,
            wallSlots,
            wallSlots,
            reserved,
            tail,
            tailOk,
            {==})
        case Hex.ActStay{}:
          tailOk(rem, wallSlots, reserved)

def reconcile_all_no_collisions(
  decisions: List<&2, Budget.BeeDecision>,
  +hives: List<&2, Hex.HiveInfo>,
  +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>,
  +rem: Nat,
  +wallCost: Nat,
  +hiveCost: Nat,
  +beeCost: Nat,
  +spawnSlots: Nat,
  +wallSlots: Nat,
  +reserveFloor: Nat,
  +reserved: List<&2, String>
) -> {Budget.ordersNoTargetCollisions(Budget.reconcileOrders(Budget.reconcileAll(decisions, hives, hexMap, rem, wallCost, hiveCost, beeCost, spawnSlots, wallSlots, reserveFloor, reserved)), reserved) == True{} : Bool}:
  match decisions:
    case Nil{}:
      plan_hive_spawns_no_collisions(hives, hexMap, rem, beeCost, spawnSlots, reserveFloor, reserved)
    case Con{Budget.BeeDecision{coordStr, primary, fallbacks}, +rest}:
      reconcile_one_bee_no_collisions(
        coordStr,
        primary,
        fallbacks,
        rem,
        wallCost,
        hiveCost,
        wallSlots,
        reserveFloor,
        reserved,
        r => ws2 => res2 => Budget.reconcileAll(rest, hives, hexMap, r, wallCost, hiveCost, beeCost, spawnSlots, ws2, reserveFloor, res2),
        r => ws2 => +res2 => reconcile_all_no_collisions(rest, hives, hexMap, r, wallCost, hiveCost, beeCost, spawnSlots, ws2, reserveFloor, res2))

def Laws.reconcile_macro_no_target_collisions(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, spawnSlots, wallSlots, reserveFloor):
  reconcile_all_no_collisions(
    decisions,
    hives,
    hexMap,
    budget,
    wallCost,
    hiveCost,
    beeCost,
    spawnSlots,
    wallSlots,
    reserveFloor,
    Nil{})

def Laws.reconcile_no_target_collisions(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, turn, maxTurns, numBees, numHives):
  reconcile_all_no_collisions(
    decisions,
    hives,
    hexMap,
    budget,
    wallCost,
    hiveCost,
    beeCost,
    Budget.spawnSlotsFor(turn, maxTurns, numBees, numHives),
    2n,
    0n,
    Nil{})

def Laws.spawn_respects_cutoff_and_cap(hives, hexMap, rem, beeCost, turn, maxTurns, numBees, numHives, reserveFloor, reserved, h):
  match hives:
    case Nil{}:
      %Equal.sym(Bool, Budget.canSpawnNow(turn, maxTurns, numBees, numHives), False{}, h)
        : {Budget.reconcileOrders(Budget.planHiveSpawns(Nil{}, hexMap, rem, beeCost, Bool.pick(Nat, _, Nat.sub(Budget.beeCapFor(numHives), numBees), 0n), reserveFloor, reserved)) == Nil{} : List<&2, Hex.Order>}
      {==}
    case Con{hv, rest}:
      match hv:
        case Hex.HiveInfo{c, coordStr}:
          %Equal.sym(Bool, Budget.canSpawnNow(turn, maxTurns, numBees, numHives), False{}, h)
            : {Budget.reconcileOrders(Budget.planHiveSpawns(Con{Hex.HiveInfo{c, coordStr}, rest}, hexMap, rem, beeCost, Bool.pick(Nat, _, Nat.sub(Budget.beeCapFor(numHives), numBees), 0n), reserveFloor, reserved)) == Nil{} : List<&2, Hex.Order>}
          {==}

# ============================================================================
# 4. Golden Feature Vector Proof
# ============================================================================

def Laws.golden_feature_vector():
  {==}

def Laws.golden_bfs_around_rock():
  {==}

# ============================================================================
# 5. Protocol & Serialization Proofs
# ============================================================================

def Laws.empty_orders_is_json_array():
  {==}

def Laws.single_move_order_json():
  {==}

def Laws.single_forage_order_json():
  {==}

def Laws.single_build_wall_order_json():
  {==}

def Laws.single_build_hive_order_json():
  {==}

def Laws.take_orders_bounded(n, xs):
  match n xs:
    case 0n _:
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
