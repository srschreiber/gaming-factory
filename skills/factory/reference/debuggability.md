# Debuggability standard

Factory code must be easy to see into. A tester (human or agent) must be able to:
- tell from logs alone what the game did and why
- pause it, walk it frame by frame and screenshot each step
- see exactly what each player sent and received over the network

`/factory new` scaffolds all of this. On existing games, the first factory issue that needs a missing piece adds it,
and the plan says so.
`<GAME>` is the env prefix (HORSE uses `HORSE_`); `config.debug` names the real flags.

## 1. Logs that explain the game
- **Categories.** Use the engine's logging (Rust: `tracing` / Bevy `info!`/`debug!`/`trace!`) with one **target per
  subsystem**: `game::state`, `game::input`, `game::ai`, `game::physics`, `game::items`, `game::net`, `game::audio`,
  `game::save`, `game::ui`. Turn them on with `RUST_LOG`, or `<GAME>_LOG=net=trace,ai=debug`.
- **Debug mode** (`<GAME>_DEBUG=1`, or any debug build with the flag) logs at debug level by default:
  - every state/screen transition
  - every gameplay event: spawn, despawn, hit, pickup, use, score, finish, death
  - every input action (not raw axes each frame)
  - AI decisions with their reason, e.g. `ai: Dusty takes OLD HIGHWAY (top 31.2 >= avg 29.8)`
  - config/tuning values at startup
- **Line format:** `[t=12.34s f=740 tick=370] target: event key=value key=value`: game time, frame and sim tick on every
  line, `key=value` pairs, entity names not bare ids, and units in the key (`speed_mps=37.7`). One event per line.
  Grep-able, and parseable by the factory scripts.
- **Why, not just what.** When something is refused, skipped, clamped or falls back, log the reason once (rate-limit
  repeats): `item: use refused reason=cooldown left_s=1.2`.
- **No per-frame spam at debug level.** Per-frame values go to `trace` or to the once-a-second watch line.
- **Release builds:** debug logging is off unless the flag is set, and costs nothing then (no formatting when disabled).
- **Panic hook:** on panic, write the last ~500 log lines plus a state dump to `<save dir>/crash-<time>.txt`, and say where.

## 2. Step-by-step control channel
The game accepts commands from a file, so a tester can drive it without touching the window. It is **only active when
`<GAME>_CONTROL=<dir>` is set**; the window stays hidden as usual.

- The game polls `<dir>/cmd.txt` once per frame. On finding a line it appends `<dir>/ack.txt` with `<seq> ok <details>`,
  or `<seq> err <reason>`, then truncates `cmd.txt`.
- Commands (`<seq> <command> [args]`):

| Command | Effect |
|---|---|
| `pause` / `resume` | freeze/unfreeze sim time (rendering continues so screenshots work) |
| `step <n>` | advance exactly n fixed sim ticks, then pause |
| `shot <name>` | save a screenshot to `<dir>/shots/<name>.png` after this frame renders |
| `dump <name>` | write world state JSON to `<dir>/dumps/<name>.json` (see 3) |
| `state <State>` | jump to a game state/screen (menus, race, results, shop…) |
| `set <key> <value>` | change a tuning value or debug toggle at runtime (whitelisted keys only) |
| `spawn <what> [args]` / `give <item>` | create test situations (scenario helpers) |
| `seed <n>` | reseed RNG for the next round |
| `overlay on/off` | the debug overlay in the next screenshots |
| `quit` | exit cleanly |

- Determinism: with a fixed seed and the same inputs, `step` sequences reproduce exactly (single-player and the host).
- The factory drives it with `scripts/game-control.ps1` (start, send commands, wait for acks, collect shots and dumps).
- A **debug overlay** (toggle key + `overlay on`) draws key state on screen: entity names, velocities, AI targets and
  intents, hitboxes/trigger volumes, net stats (ping, tick, snapshot age, bytes/s), and the frame/tick counter.
  Screenshots then show the "why" too.

## 3. State dumps
`dump` (and the F-key equivalent) writes one JSON with:
- the game state/screen, time, tick and seed
- for every gameplay entity: name, kind, position, velocity, key components (health, item, cooldowns, AI state/target)
- round/race standings
- net role and the peers

Same schema on host and client, so `diff` works.

## 4. Network visibility (multiplayer)
- `<GAME>_NETLOG=1` logs every message sent and received on each side, one line each:
  `[tick] net: send|recv to|from=<peer> chan=<reliable|unreliable> type=<MsgType> bytes=<n> summary=<short key=value>`.
  Snapshots log a summary (entity count, tick, size). `<GAME>_NETLOG=full` adds the decoded payload as JSON.
- Per-second net stats line: ping, jitter, packet loss, bytes/s in/out, snapshot rate, the client's
  interpolation delay, and resends.
- Every client applies host data with a log of corrections: `net: correct entity=Dusty pos_err_m=0.8`.
  Large corrections are WARN.
- The control channel works on host and client. The factory steps both to the same tick and diffs their `dump` JSON
  (`net-test.ps1` + `game-control.ps1`). The fields that must match are listed in `config.net.parity_fields`.
- Version mismatches, rejects and disconnects log the reason on both sides.

## 5. Input record and replay
`<GAME>_RECORD=<file>` writes per-tick input actions (and the seed). `<GAME>_REPLAY=<file>` plays them back instead of
the player or autoplay. A bug report becomes a replay file plus a step number, and judges can re-run exactly what happened.

## 6. Code shape that helps
- Small systems with one job, named for what they do. Each logs its key decisions under its own target.
- State in components and resources, not hidden in closures or statics, so dumps can see it.
- Tuning numbers are named constants (or a tuning resource the `set` command can change).
- Game logic is testable without rendering: pure functions for rules and maths, with unit tests for the tricky ones.
- Errors carry context (`with_context`, `expect("why this can't fail")`); no silent `let _ =` on fallible game logic.

## What the judges check
- **Code reviewer (blocking):** new gameplay events, decisions, fallbacks and net messages log under the right target with
  key=value fields; no per-frame debug spam; dump schema extended for new state; control commands added when a new
  situation can't otherwise be reached in a test.
- **Play tester:** each acceptance criterion can be checked from logs, dumps or control-channel shots. If not, that is
  "missing evidence", and the fix is more observability, not a guess.
- **Net judge:** NETLOG shows the new data reaching clients; dumps match on `parity_fields` at the same tick.
