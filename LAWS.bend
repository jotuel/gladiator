import Base
import ./hex.bend as Hex
import ./protocol.bend as Proto
import ./policy.bend as Policy
import ./features.bend as Features
import ./budget.bend as Budget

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

law rotate60_order_6:
  for c: Features.Cube
  {Features.rotate60(Features.rotate60(Features.rotate60(Features.rotate60(Features.rotate60(Features.rotate60(c)))))) == c : Features.Cube}

law mirror4_involutive:
  for c: Features.Cube
  {Features.mirror4(Features.mirror4(c)) == c : Features.Cube}

law coords_cube_roundtrip_r8:
  {Features.cubeToCoords(8, Features.coordsToCube(8, Hex.Coords{Hex.Pos{11n}, Hex.Pos{23n}})) == Hex.Coords{Hex.Pos{11n}, Hex.Pos{23n}} : Hex.Coords}

law coords_cube_roundtrip_r9:
  {Features.cubeToCoords(9, Features.coordsToCube(9, Hex.Coords{Hex.Pos{11n}, Hex.Pos{13n}})) == Hex.Coords{Hex.Pos{11n}, Hex.Pos{13n}} : Hex.Coords}

# ============================================================================
# 2. Action Space & Order Validity Laws
# ============================================================================

law direction_roundtrip:
  for d: Hex.Direction
  {Hex.directionOfText(Hex.directionText(d)) == Some{d} : Maybe<&2, Hex.Direction>}

law action_index_roundtrip:
  for a: Hex.Action
  {Hex.actionOfIndex(Hex.indexOfAction(a)) == Some{a} : Maybe<&2, Hex.Action>}

law action_order_roundtrip:
  for a: Hex.Action
  for coords: String
  {Hex.orderToAction(Hex.actionToOrder(coords, a)) == Some{a} : Maybe<&2, Hex.Action>}

law action_produces_valid_order:
  for a: Hex.Action
  for coords: String
  {Hex.isValidOrder(Hex.actionToOrder(coords, a)) == True{} : Bool}

# ============================================================================
# 3. Action Masking & Policy Laws
# ============================================================================

# maskedArgmax NEVER selects a masked-out action (soundness).
law masked_argmax_respects_mask:
  for logits: List<&2, F32>
  for mask: List<&2, Bool>
  {Policy.choiceRespectsMask(mask, Policy.maskedArgmax(logits, mask)) == True{} : Bool}

# Whenever at least one paired action is legal, maskedArgmax returns Some{i}
# with mask[i] == True{} (completeness + soundness, NaN-safe).
law masked_argmax_selects_legal_when_available:
  for logits: List<&2, F32>
  for mask: List<&2, Bool>
  for h: {Policy.hasLegalPair(logits, mask) == True{} : Bool}
  {Policy.choiceIsLegalSome(mask, Policy.maskedArgmax(logits, mask)) == True{} : Bool}

# Legal action mask on a sample board blocks ROCK, allows WALKABLE, allows FORAGE on field,
# allows BUILD_WALL on walkable neighbor when myResources >= wallCost, blocks BUILD_HIVE when myResources < hiveCost.
law sample_legal_actions_mask:
  {Hex.legalActions(
    Proto.parseFullGameStateJson(
      "{\"turn\":2,\"rules\":{\"maxTurns\":1000,\"beeCost\":6,\"hiveCost\":16,\"wallCost\":1},\"playerResources\":[4,0],\"hexes\":{\"2,4\":{\"terrain\":\"FIELD\",\"resources\":5,\"entity\":{\"type\":\"BEE\",\"player\":0,\"hasFlower\":false}},\"2,6\":{\"terrain\":\"ROCK\"},\"1,5\":{\"terrain\":\"EMPTY\"},\"1,3\":{\"terrain\":\"EMPTY\",\"entity\":{\"type\":\"BEE\",\"player\":1,\"hasFlower\":true}},\"2,2\":{\"terrain\":\"EMPTY\",\"entity\":{\"type\":\"HIVE\",\"player\":0}}}}",
      0),
    Hex.BeeInfo{Hex.Coords{Hex.Pos{2n}, Hex.Pos{4n}}, "2,4", False{}})
   == [
     False{}, True{}, False{}, False{}, False{}, False{},
     False{}, False{}, True{}, False{}, False{}, False{},
     True{},
     False{}, True{}, False{}, False{}, False{}, False{},
     False{}, True{}
   ]
   : List<&2, Bool>}

# When myResources < wallCost (i.e. U32.is_ge(myResources, wallCost) == False{}),
# BUILD_WALL in every direction (indices 13..18) is masked out.
law build_wall_blocked_without_resources:
  for turn: U32
  for maxTurns: U32
  for beeCost: U32
  for hiveCost: U32
  for +wallCost: U32
  for numPlayers: U32
  for myPlayer: U32
  for +myResources: U32
  for hexMap: Map<&2, Maybe<&2, Hex.HexCell>>
  for cells: List<&2, Hex.HexCell>
  for myBees: List<&2, Hex.BeeInfo>
  for myHives: List<&2, Hex.HiveInfo>
  for bee: Hex.BeeInfo
  for d: Hex.Direction
  for h: {U32.is_ge(myResources, wallCost) == False{} : Bool}
  {Policy.maskAt(
     Hex.legalActions(
       Hex.FullGameState{turn, maxTurns, beeCost, hiveCost, wallCost, numPlayers, myPlayer, myResources, hexMap, cells, myBees, myHives},
       bee),
     Nat.add(13n, Hex.directionToNat(d)))
   == False{} : Bool}

# When myResources < hiveCost (i.e. U32.is_ge(myResources, hiveCost) == False{}),
# BUILD_HIVE (index 19) is masked out.
law build_hive_blocked_without_resources:
  for turn: U32
  for maxTurns: U32
  for beeCost: U32
  for +hiveCost: U32
  for wallCost: U32
  for numPlayers: U32
  for myPlayer: U32
  for +myResources: U32
  for hexMap: Map<&2, Maybe<&2, Hex.HexCell>>
  for cells: List<&2, Hex.HexCell>
  for myBees: List<&2, Hex.BeeInfo>
  for myHives: List<&2, Hex.HiveInfo>
  for bee: Hex.BeeInfo
  for h: {U32.is_ge(myResources, hiveCost) == False{} : Bool}
  {Policy.maskAt(
     Hex.legalActions(
       Hex.FullGameState{turn, maxTurns, beeCost, hiveCost, wallCost, numPlayers, myPlayer, myResources, hexMap, cells, myBees, myHives},
       bee),
     19n)
   == False{} : Bool}

# Reserve-floor spending guard conserves exact budget whenever it succeeds.
law reserve_floor_conserves:
  for +rem: Nat
  for +cost: Nat
  for reserve: Nat
  for +rem2: Nat
  for h: {Budget.trySpendWithReserve(rem, cost, reserve) == Some{rem2} : Maybe<&2, Nat>}
  {Nat.add(cost, rem2) == rem : Nat}

# Macro-gated reconciliation NEVER overspends for ANY spawnSlots, wallSlots, or reserveFloor.
law reconcile_macro_never_overspends:
  for +decisions: List<&2, Budget.BeeDecision>
  for +hives: List<&2, Hex.HiveInfo>
  for +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>
  for +budget: Nat
  for +wallCost: Nat
  for +hiveCost: Nat
  for +beeCost: Nat
  for +spawnSlots: Nat
  for +wallSlots: Nat
  for +reserveFloor: Nat
  {Nat.is_le(
     Budget.totalOrdersCost(
       Budget.reconcileBudgetsMacro(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, spawnSlots, wallSlots, reserveFloor),
       wallCost,
       hiveCost,
       beeCost),
     budget)
   == True{} : Bool}

# Macro-gated reconciliation NEVER produces target-hex collisions for ANY parameters.
law reconcile_macro_no_target_collisions:
  for +decisions: List<&2, Budget.BeeDecision>
  for +hives: List<&2, Hex.HiveInfo>
  for +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>
  for +budget: Nat
  for +wallCost: Nat
  for +hiveCost: Nat
  for +beeCost: Nat
  for +spawnSlots: Nat
  for +wallSlots: Nat
  for +reserveFloor: Nat
  {Budget.ordersNoTargetCollisions(
     Budget.reconcileBudgetsMacro(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, spawnSlots, wallSlots, reserveFloor),
     Nil{})
   == True{} : Bool}

# Shared resource reconciliation NEVER overspends the initial budget across
# all emitted BUILD_WALL, BUILD_HIVE, and SPAWN orders.
law reconcile_never_overspends:
  for +decisions: List<&2, Budget.BeeDecision>
  for +hives: List<&2, Hex.HiveInfo>
  for +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>
  for +budget: Nat
  for +wallCost: Nat
  for +hiveCost: Nat
  for +beeCost: Nat
  for +turn: U32
  for +maxTurns: U32
  for +numBees: Nat
  for +numHives: Nat
  {Nat.is_le(
     Budget.totalOrdersCost(
       Budget.reconcileBudgets(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, turn, maxTurns, numBees, numHives),
       wallCost,
       hiveCost,
       beeCost),
     budget)
   == True{} : Bool}

# No two emitted target-claiming orders (MOVE, BUILD_WALL, SPAWN) share the same destination hex.
law reconcile_no_target_collisions:
  for +decisions: List<&2, Budget.BeeDecision>
  for +hives: List<&2, Hex.HiveInfo>
  for +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>
  for +budget: Nat
  for +wallCost: Nat
  for +hiveCost: Nat
  for +beeCost: Nat
  for +turn: U32
  for +maxTurns: U32
  for +numBees: Nat
  for +numHives: Nat
  {Budget.ordersNoTargetCollisions(
     Budget.reconcileBudgets(decisions, hives, hexMap, budget, wallCost, hiveCost, beeCost, turn, maxTurns, numBees, numHives),
     Nil{})
   == True{} : Bool}

# When canSpawnNow is False (late-game cutoff or bee cap reached), planHiveSpawns emits zero orders.
law spawn_respects_cutoff_and_cap:
  for +hives: List<&2, Hex.HiveInfo>
  for +hexMap: Map<&2, Maybe<&2, Hex.HexCell>>
  for +rem: Nat
  for +beeCost: Nat
  for +turn: U32
  for +maxTurns: U32
  for +numBees: Nat
  for +numHives: Nat
  for +reserveFloor: Nat
  for +reserved: List<&2, String>
  for h: {Budget.canSpawnNow(turn, maxTurns, numBees, numHives) == False{} : Bool}
  {Budget.reconcileOrders(
     Budget.planHiveSpawns(
       hives,
       hexMap,
       rem,
       beeCost,
       Budget.spawnSlotsFor(turn, maxTurns, numBees, numHives),
       reserveFloor,
       reserved))
   == Nil{} : List<&2, Hex.Order>}

# ============================================================================
# 4. Golden Feature Vector Law (must match train/features.py bit-for-bit)
# ============================================================================

# Sample board:
#   turn=250, maxTurns=1000 -> turnProgress = 256
#   myResources=8           -> myResourcesNorm = min(1024, 8*32) = 256
#   bee at (2,4), hasFlower=false, player=0
#   neighbors of (2,4):
#     E  = (2,6): ROCK                                       -> [0, 0, 0, 0, 0]
#     NE = (1,5): FIELD (flowers=6), no entity               -> [1024, 1024, 0, 0, 0]
#     NW = (1,3): EMPTY, enemy BEE (player=1)                -> [0, 0, 1024, 0, 0]
#     W  = (2,2): EMPTY, friendly HIVE (player=0)            -> [0, 0, 0, 0, 1024]
#     SW = (3,3): absent                                     -> [0, 0, 0, 0, 0]
#     SE = (3,5): EMPTY, enemy WALL (player=1)               -> [0, 0, 0, 1024, 0]
#   adjacentToOwnHive = True (W is friendly hive)            -> 1024
#   direction hints:
#     nearest field = (1,5), dist=1, dRow=-1, dCol=+1        -> (-1024, +512)
#     nearest own hive = (2,2), dist=1, dRow=0, dCol=-2      -> (0, -1024)
#     nearest enemy bee = (1,3), dist=1, dRow=-1, dCol=-1    -> (-1024, -512)
law golden_feature_vector:
  {Features.extract(
    Proto.parseFullGameStateJson(
      "{\"turn\":250,\"rules\":{\"maxTurns\":1000,\"beeCost\":6},\"playerResources\":[8,0],\"hexes\":{\"2,4\":{\"terrain\":\"EMPTY\",\"entity\":{\"type\":\"BEE\",\"player\":0,\"hasFlower\":false}},\"2,6\":{\"terrain\":\"ROCK\"},\"1,5\":{\"terrain\":\"FIELD\",\"resources\":6},\"1,3\":{\"terrain\":\"EMPTY\",\"entity\":{\"type\":\"BEE\",\"player\":1,\"hasFlower\":false}},\"2,2\":{\"terrain\":\"EMPTY\",\"entity\":{\"type\":\"HIVE\",\"player\":0}},\"3,5\":{\"terrain\":\"EMPTY\",\"entity\":{\"type\":\"WALL\",\"player\":1}}}}",
      0),
    Hex.BeeInfo{Hex.Coords{Hex.Pos{2n}, Hex.Pos{4n}}, "2,4", False{}})
   == [
     Policy.I32{False{}, 0},    Policy.I32{False{}, 256},  Policy.I32{False{}, 256},  Policy.I32{False{}, 1024},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 1024}, Policy.I32{False{}, 768},  Policy.I32{False{}, 1024}, Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 512},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 768},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 1024}, Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 256},
     Policy.I32{False{}, 170},  Policy.I32{False{}, 170},  Policy.I32{False{}, 170},  Policy.I32{False{}, 128},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 1024},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 1024}, Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 1024},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 768},  Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 512}
   ]
   : List<&2, Policy.I32>}

# Rock-obstacle multi-source BFS test: bee at (2,4), rock at (2,6), flower field at (2,8),
# walkable detour (2,4) -> NE (1,5) -> E (1,7) -> SE (2,8).
# Multi-source BFS sets isStepTowardField = 1024 on NE (index 11) and 0 on E (index 6).
law golden_bfs_around_rock:
  {Features.extract(
    Proto.parseFullGameStateJson(
      "{\"turn\":0,\"rules\":{\"maxTurns\":1000,\"beeCost\":6,\"hiveCost\":16,\"wallCost\":1},\"playerResources\":[0,0],\"hexes\":{\"2,4\":{\"terrain\":\"EMPTY\",\"entity\":{\"type\":\"BEE\",\"player\":0,\"hasFlower\":false}},\"2,6\":{\"terrain\":\"ROCK\"},\"1,5\":{\"terrain\":\"EMPTY\"},\"1,7\":{\"terrain\":\"EMPTY\"},\"2,8\":{\"terrain\":\"FIELD\",\"resources\":5}}}",
      0),
    Hex.BeeInfo{Hex.Coords{Hex.Pos{2n}, Hex.Pos{4n}}, "2,4", False{}})
   == [
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 1024}, Policy.I32{False{}, 0},    Policy.I32{False{}, 1024}, Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 1024},
     Policy.I32{False{}, 128},  Policy.I32{False{}, 1024},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 1024}, Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 1024},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 768},  Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},    Policy.I32{False{}, 0},
     Policy.I32{False{}, 0},    Policy.I32{False{}, 640}
   ]
   : List<&2, Policy.I32>}

# ============================================================================
# 5. Protocol & Serialization Laws
# ============================================================================

law empty_orders_is_json_array:
  {Proto.ordersJson(Nil{}) == "[]" : String}

law single_move_order_json:
  {Proto.ordersJson(Con{Hex.Order{"MOVE", "1,2", True{}, Hex.DirNE{}}, Nil{}})
   == "[{\"type\":\"MOVE\",\"coords\":\"1,2\",\"direction\":\"NE\"}]" : String}

law single_forage_order_json:
  {Proto.ordersJson(Con{Hex.Order{"FORAGE", "2,4", False{}, Hex.DirE{}}, Nil{}})
   == "[{\"type\":\"FORAGE\",\"coords\":\"2,4\"}]" : String}

law single_build_wall_order_json:
  {Proto.ordersJson(Con{Hex.Order{"BUILD_WALL", "2,4", True{}, Hex.DirNE{}}, Nil{}})
   == "[{\"type\":\"BUILD_WALL\",\"coords\":\"2,4\",\"direction\":\"NE\"}]" : String}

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
