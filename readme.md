# Policy-Network Agent in Bend

An end-to-end Hive Arena ML policy-network agent written in [Bend](https://bend-lang.com),
featuring a formally verified hex, action & budget-reconciliation core, a compact 42-feature
fixed-point (`Q10`) per-bee representation, offline training (behavior cloning + self-play
REINFORCE), exported quantized weights, and parallel per-bee inference via `IO.fork` + `IO.join`.

> [!IMPORTANT]
> Training recipe purposefully omitted as it is a competition.

## Structure

- `hex.bend` — Doubled-width hex math (`step`, `opposite`, `hexDistance`), signed `Int`,
  20-action discrete per-bee action space (`MOVE`, `ATTACK`, `FORAGE`, `BUILD_WALL`, `BUILD_HIVE`),
  `legalActions` masking, and order capping.
- `protocol.bend` — Arena JSON protocol (`/join`, `/game`, `/ws`, `/orders`), full game
  state parser (including `beeCost`, `hiveCost`, `wallCost`), and capped order array serialization.
- `policy.bend` — Pure fixed-point `Q10` (`1.0 = 1024`) `I32` arithmetic, 2-layer MLP
  forward pass (`42 -> 32 -> 32 -> 20`), and proven `maskedArgmax`.
- `features.bend` — 42-element per-bee feature extractor (4 self features, 6×5 immediate
  neighbor features, 3×2 direction hints to nearest flower field, friendly hive, and enemy bee,
  plus 2 affordability flags for walls and hives).
- `budget.bend` — Pure post-join shared resource-budget reconciliation across parallel bee
  build orders (`BUILD_WALL`, `BUILD_HIVE`) with non-spending fallbacks and hive `SPAWN` planning.
- `weights.bend` — Auto-generated Q10 fixed-point network weights (~3.1K parameters).
- `agent.bend` — Parallel per-bee inference (`IO.fork`/`IO.join`), shared budget reconciliation,
  and HTTP/WebSocket turn loop.
- `LAWS.bend` & `PROOF.bend` — Formal proofs of hex geometry invariants, action/order
  bijections, `maskedArgmax` soundness & completeness, resource-gated build masking,
  non-overspending budget reconciliation, order-cap bounds, golden feature vector parity,
  and JSON protocol parsing.

## Verifying Proofs & Typechecking

```sh
cd policy-agent-bend
bend PROOF.bend
bend agent.bend --check-only
```

## Running the Agent

```sh
bend policy-agent-bend/agent.bend <host> <gameid> <name>
```

Or via environment variables:

```sh
ARENA_HOST=localhost:8000 ARENA_GAME_ID=<gameid> ARENA_NAME=bend-policy bend policy-agent-bend/agent.bend
```
### or via Dockerfile

 ```sh
   docker build -t gladiator-agent .
   docker run --rm gladiator-agent <host> <gameid> <name>
 ```
