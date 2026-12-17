# Steam games: single-player and multiplayer

The factory's house stack: **Rust + Bevy** (pin an exact version), **steamworks-rs** behind a cargo feature `steam`,
3D from Blender. These are the patterns `/factory new` scaffolds and that architects and reviewers hold existing games to.
They are proven in HORSE (`examples/horse/config.json`).

`config.project.mode` is `"singleplayer"` or `"multiplayer"`. It decides what gets scaffolded, which judges exist
(no `net-judge` for single-player) and which standards apply.

## Both modes
**Test harness (every judge depends on it; scaffold it first)**
- `<GAME>_AUTOPLAY=1`: AI plays and menus click through by themselves, forever, through every screen of the loop.
- `<GAME>_MUTE=1`. Autoplay also hides the window and doesn't take focus or the gamepad. `<GAME>_SHOW=1` overrides for a human.
- `<GAME>_SHOTS=<dir>` + `<GAME>_SHOT_EVERY=<s>` (+ `_SHOT_AFTER`): screenshots from the game's own renderer, continuous updates.
- `<GAME>_WATCH=1`: one log line a second (`fps=… worst=…ms` plus game state) and `screen: <State>` on every state change.
- `<GAME>_TIMESCALE=<x>`, `<GAME>_SEED=<n>`, and scenario flags (`_MAP`, `_MODE`, `_LEVEL`…) to reach any content directly.
- Structured result lines (`[game] RESULT …` key=value) at the end of each round/level, for a `tools/critic.ps1` balance report.
- Test runs at low frame rate unless shots are on (stay out of the user's way).
- Everything in `reference/debuggability.md`: subsystem log targets, `<GAME>_DEBUG`, the `<GAME>_CONTROL` step/shot/dump
  channel, state dumps, `<GAME>_NETLOG` (multiplayer), input record/replay, a debug overlay and a crash-log panic hook.

**Steam (feature `steam`; the game must build and run without it)**
- `steamworks` crate; init **before** the renderer (so the overlay hooks), and fall back cleanly when Steam isn't running
  or `<GAME>_NO_STEAM=1` is set.
- Dev app id 480 (Spacewar) until the user has a real one: `DEV_APP_ID` constant plus a `<GAME>_STEAM_APPID` env override.
- `steam_api64.dll` / `libsteam_api.so` copied next to the exe by `build.rs` from `redist/`; the SDK and DLLs are **never committed**
  (git-ignored). The user downloads the Steamworks SDK with their own account.
- Rich presence; Steam Input or gamepad support with on-screen prompts matching the controller; 1280x800-friendly UI
  (Steam Deck), scalable text.
- Achievements and stats via `steamworks::UserStats` behind a small `achievements` module that is a no-op without Steam;
  a `<GAME>_ACH_LOG=1` flag logs unlocks so the play tester can check them.
- Cloud saves: saves in one folder (`%APPDATA%/<Game>/` on Windows), versioned save structs with a fallback to defaults;
  Steam Auto-Cloud is configured on the partner site by the user. The factory only documents the path pattern.
- Shipping: the factory can prepare `steam/app_build_<appid>.vdf` + depot scripts and a release build. **Uploading
  (steamcmd login), store pages, pricing and the Steamworks partner site are the user's**: never handle their Steam
  credentials or Steam Guard codes.

## Single-player
- Systems are deterministic given `<GAME>_SEED` (makes A/B balance and perf runs comparable).
- Save/continue, settings, pause; achievements and cloud saves as above.
- Panel: no `net-judge`. Balance targets come from the design pillars (difficulty curve, run length, win rate by skill).

## Multiplayer
- Host-authoritative server, clients send inputs, snapshots at a fixed rate with interpolation/dead reckoning
  (HORSE: renet 2 + renet_netcode, UDP, 30 Hz snapshots).
- Transports behind one enum: direct IP (always available, for tests and LAN) and Steam (`renet_steam` / Steam Networking
  Sockets) with friends-only lobbies, invites (overlay), `+connect_lobby` and `GameLobbyJoinRequested` handling.
- `const VERSION: u32` in the hello message; mismatch → clear "update the game" message. Bump on any wire change.
- Test flags: `<GAME>_HOST=<n players>` (start when n joined), `<GAME>_JOIN=<addr>`, `<GAME>_NAME`, plus an event log
  flag (HORSE: `_SNDLOG`) so the net judge can compare what each side saw.
- Log lines both sides print for the same event (round start/end, joins) → `net.pairs` in the config.
- Bots fill empty slots so autoplay matches are full.
- Steam lobby testing needs two Steam accounts on two PCs: the factory can't verify that; it says so in the report.

## `/factory new <name> singleplayer|multiplayer [pitch]`
1. Ask once for: name, pitch, genre/camera, and where to create the folder and GitHub repo (creating a repo needs the
   user's yes; `gh repo create <owner>/<name> --private` is the default suggestion).
2. Post **issue #1 "Scaffold"** as a normal factory plan (it must be approved like any other): cargo project with pinned
   Bevy, `.cargo/config.toml` short target dir (git-ignored), app states (Title → Game → Results → loop), the test harness
   above, an AI/autoplay driver, `feature steam` with the init/fallback pattern, (multiplayer) net module with direct IP +
   Steam transports and VERSION, `tools/critic.ps1` reading RESULT lines, README with flags, `.factory/config.json`, labels.
3. Acceptance for the scaffold: builds clean with and without `--features steam`; smoke autoplay loops through every state
   3 times without panics; shots profile produces non-black screenshots; (multiplayer) net-test passes with host + client;
   critic.ps1 prints a report from a 3-minute run.
4. After it merges, feature work proceeds with `/factory propose` as usual.
