import Base
import ./hex.bend as Hex
import ./protocol.bend as Proto
import ./policy.bend as Policy
import ./features.bend as Features
import ./budget.bend as Assign

# ============================================================================
# 1. Hex Geometry Laws
# ============================================================================

law opposite_involutive:
  for d: Hex.Direction
  {Hex.opposite(Hex.opposite(d)) == d : Hex.Direction}

law step_opposite_inverse:
  for c: Hex.Coords
  for d: Hex.Direction
  {Hex.step(Hex.step(c, d), Hex.opposite(d)) == c : Hex.Coords}

law hex_distance_zero:
  for c: Hex.Coords
  {Hex.hexDistance(c, c) == 0n : Nat}

law hex_distance_neighbor_is_one:
  for d: Hex.Direction
  {Hex.hexDistance(Hex.Coords{Hex.Pos{5n}, Hex.Pos{5n}}, Hex.step(Hex.Coords{Hex.Pos{5n}, Hex.Pos{5n}}, d)) == 1n : Nat}

# ============================================================================
# 2. Pairwise Assignment Safety Laws (Budget, Collisions, Order Validity)
# ============================================================================

# Verified order emission NEVER overspends initialBudget across BUILD_HIVE and SPAWN orders.
law assign_budget_conserves:
  for +rawOrders: List<&2, Hex.Order>
  for +initialBudget: Nat
  for +hiveCost: Nat
  for +beeCost: Nat
  {Nat.is_le(
     Assign.totalOrdersCost(
       Assign.emitResultOrders(Assign.emitVerifiedOrders(rawOrders, initialBudget, hiveCost, beeCost, Nil{})),
       hiveCost,
       beeCost),
     initialBudget)
   == True{} : Bool}

# Verified order emission NEVER produces target-hex collisions between MOVE/SPAWN orders.
law assign_no_target_collisions:
  for +rawOrders: List<&2, Hex.Order>
  for +initialBudget: Nat
  for +hiveCost: Nat
  for +beeCost: Nat
  {Assign.ordersNoTargetCollisions(
     Assign.emitResultOrders(Assign.emitVerifiedOrders(rawOrders, initialBudget, hiveCost, beeCost, Nil{})),
     Nil{})
   == True{} : Bool}

# Every order emitted by emitVerifiedOrders passes Hex.isValidOrder.
law all_emitted_orders_valid:
  for +rawOrders: List<&2, Hex.Order>
  for +initialBudget: Nat
  for +hiveCost: Nat
  for +beeCost: Nat
  {Assign.allValidOrders(
     Assign.emitResultOrders(Assign.emitVerifiedOrders(rawOrders, initialBudget, hiveCost, beeCost, Nil{})))
   == True{} : Bool}

# ============================================================================
# 3. Candidate Gating Laws (STAY and HiveSite)
# ============================================================================

# STAY is NEVER offered when other candidates exist and estFlowers != 1.
law stay_gated_to_one_flower:
  for isField: Bool
  for +estFlowers: U32
  for isCashout: Bool
  for state: Hex.FullGameState
  for td: Features.TurnData
  for bee: Hex.BeeInfo
  for beeBFS: Map<&2, U32>
  for h: {U32.is_eq(estFlowers, 1) == False{} : Bool}
  {Features.stayCandidates(isField, estFlowers, isCashout, True{}, state, td, bee, beeBFS)
   == Nil{} : List<&2, Features.Candidate>}

# STAY is NEVER offered when other candidates exist and cashout mode is active.
law stay_blocked_during_cashout:
  for isField: Bool
  for estFlowers: U32
  for state: Hex.FullGameState
  for td: Features.TurnData
  for bee: Hex.BeeInfo
  for beeBFS: Map<&2, U32>
  {Features.stayCandidates(isField, estFlowers, True{}, True{}, state, td, bee, beeBFS)
   == Nil{} : List<&2, Features.Candidate>}

# HiveSite candidates are NEVER offered when myRes < hiveCost.
law hive_site_gated_to_affordable:
  for +myRes: U32
  for +hiveCost: U32
  for numHives: Nat
  for sites: List<&2, Features.HiveSiteInfo>
  for state: Hex.FullGameState
  for td: Features.TurnData
  for bee: Hex.BeeInfo
  for beeBFS: Map<&2, U32>
  for h: {U32.is_ge(myRes, hiveCost) == False{} : Bool}
  {Features.hiveSiteCandidates(myRes, hiveCost, numHives, sites, state, td, bee, beeBFS)
   == Nil{} : List<&2, Features.Candidate>}

# ============================================================================
# 4. Protocol & Serialization Laws
# ============================================================================

law empty_orders_is_json_array:
  {Proto.ordersJson(Nil{}) == "[]" : String}

law single_move_order_json:
  {Proto.ordersJson(Con{Hex.Order{"MOVE", "1,2", True{}, Hex.DirNE{}}, Nil{}})
   == "[{\"type\":\"MOVE\",\"coords\":\"1,2\",\"direction\":\"NE\"}]" : String}

law single_forage_order_json:
  {Proto.ordersJson(Con{Hex.Order{"FORAGE", "2,4", False{}, Hex.DirE{}}, Nil{}})
   == "[{\"type\":\"FORAGE\",\"coords\":\"2,4\"}]" : String}

law single_build_hive_order_json:
  {Proto.ordersJson(Con{Hex.Order{"BUILD_HIVE", "2,4", False{}, Hex.DirE{}}, Nil{}})
   == "[{\"type\":\"BUILD_HIVE\",\"coords\":\"2,4\"}]" : String}

law take_orders_bounded:
  for n: Nat
  for xs: List<&2, Hex.Order>
  {Nat.is_le(List.length(&2, Hex.Order, Hex.takeOrders(n, xs)), n) == True{} : Bool}

law turn_zero_is_played:
  {Proto.shouldPlay(0, None{}) == True{} : Bool}

law same_turn_not_replayed:
  {Proto.shouldPlay(3, Some{3}) == False{} : Bool}

law next_turn_is_played:
  {Proto.shouldPlay(4, Some{3}) == True{} : Bool}

law join_response_parses:
  {Proto.parseJoinJson("{\"id\":1,\"token\":\"tok-42\"}") == Some{Proto.JoinInfo{1, "tok-42"}} : Maybe<&2, Proto.JoinInfo>}

law ws_msg_parses_fields:
  {Proto.parseWsMsgJson("{\"turn\":5,\"gameOver\":true}") == Proto.WsMsg{True{}, Some{5}} : Proto.WsMsg}
