# What the factory has learned

One line per self-change: date · source · problem → change. Newest last. The factory reads the last 30 lines in
preflight (skills/factory/reference/self-improvement.md).

- 2026-12-17 · build · agents installed mid-session aren't spawnable until a new session → SKILL §6 fallback: general-purpose + paste the agent file.
- 2026-12-17 · HORSE runs · PowerShell log lines serialized with object metadata → scripts cast every line to [string].
- 2026-12-17 · HORSE runs · game crashed writing shots to a missing dir → run-game.ps1 creates env-value dirs under -Out.
- 2026-12-17 · HORSE perf · load hitch in the first samples skewed worst_ms → summarise-log skips 5 warm-up samples.
- 2026-12-17 · HORSE audit · background shell hit its 10-min limit mid-evidence → scripts/start-detached.ps1; audit step 1 runs one detached driver.
- 2026-12-17 · HORSE audit · progress file written as UTF-16 by Out-File → write progress with -Encoding utf8.
- 2026-12-17 · examples · user home path leaked into a committed config → {home} path token in configs.
- 2026-12-17 · HORSE audit · graphics engineer couldn't find budgets: untracked .factory/config.json isn't in a clean worktree → always pass the config by absolute path.
- 2026-12-17 · HORSE audit · code-side specialists idle while evidence built → audit runs in two waves (code-side during build, evidence-side after DONE).
- 2026-12-17 · HORSE audit · gh not signed in blocked everything → preflight keeps working locally with drafts; GitHub writes replay later.
- 2026-12-17 · HORSE audit · most proposals touch files another session is editing → triage marks collisions with work in flight.
- 2026-12-17 · user · "factory should be self improving" → retro step after every approve/audit (reference/self-improvement.md), this file.
- 2026-12-17 · HORSE batch 1 · parallel issue worktrees share one target dir, so builds overwrite each other's exe → run each iteration from a copy in iter-K/, and give issues built at the same time their own target dir (copy window race); reuse a same-commit audit as baseline.
- 2026-12-17 · user · "don't be critical for the sake of it; the current state can be fine" → judging.md "No criticism quota", 0-4 audit proposals, a line in every judge/specialist agent, suggester "up to N", retro may change nothing.
- 2026-12-17 · HORSE batch 1 · read-only architects can't save their plan → the orchestrator saves every plan to drafts/<slug>.md itself as soon as it arrives.
- 2026-12-17 · HORSE audit · run-profile.ps1 died after the first run: $out (summary) overwrote $Out (folder), PowerShell names are case-insensitive → renamed to $json; scripts must be run end-to-end once before an audit relies on them.
- 2026-12-17 · user · "vfx should also have opinions on lighting" → factory-vfx-artist is also the lighting artist (key light, sky, fog, exposure, grade, per-map mood) in plan, judge and audit modes.
- 2026-12-17 · HORSE batch 1 · an issue build nearly overwrote the exe a running audit still needed → every build, audit and issue, gets its own CARGO_TARGET_DIR (horse-factory-<slug>); never share one across concurrent work.
- 2026-12-17 · HORSE grass plan · the only perf profile ran on a map with no grass, so ground rendering changes couldn't be measured → perf_grass profile (map 0); planners must check the perf map shows what the change touches.
- 2026-12-17 · HORSE audit · balance profile lost its quotes ("sam r" path) through powershell -Command → run-profile runs command profiles from a .ps1 file; command profiles create their output dir.
- 2026-12-17 · factory · install.ps1 deleted the installed skill before copying; a running job held a script open and the install was left half-done → installer syncs file by file and warns about files in use.
- 2026-12-18 · user · wants to see and steer visuals (models, particle effects) before they go in, not for placeholders → `visual-review` skill: private page with 3D viewer and effect player, good/tweak/other answers; a step in approve, plan template, architect and assets.md.
- 2026-12-18 · Gullfjord scaffold · game-control.ps1 reused sequence numbers and took old acks for new ones → numbers start above any already used in cmd.txt and ack.txt.
- 2026-12-18 · user · wants lore kept consistent, a lore writer, real playtests, and fewer tokens → `lore` and `playtest` skills (no agents); judging.md "Token budget": panel sized to the change, 80-line brief, read by search, cheaper model for number checks. Pass scores unchanged.
- 2026-12-18 · Gullfjord scaffold · host and guest with equally cold caches hid a start-up bug → net games also test a warm guest with a cold host, and a late join.
- 2026-12-18 · Gullfjord scaffold · two false regressions came from machine load and random seeds → compare old and new exe back to back, balance runs on fixed seeds.
- 2026-12-18 · Gullfjord scaffold · steam and non-steam builds share one exe name → build the non-steam workspace last, before copying the exe.
- 2026-12-18 · user · agents testing at the same time spoiled each other's runs (19 of 126 game processes overlapped another issue's; a crowd bench fell from 534 to 4 fps) → turn lock in the run and build scripts (`turn-lib.ps1`, `turn.ps1`), gaming mode with `/factory pause`.
- 2026-12-18 · Gullfjord tools · an edit script failed, the old code was measured and called faster → scripts stop on the first failure; check the new exe differs before timing it.
- 2026-12-18 · Gullfjord tools · a judge failed a change because the gate log was still empty → start judges only when the final check log is complete.
- 2026-12-18 · Gullfjord tools · every test exe opened a Windows firewall prompt → automated runs and tests bind to 127.0.0.1.
- 2026-12-18 · user · a save window waited on the PC and was mentioned far down in a message → lead with anything that waits on the user, at once.
- 2026-12-18 · user · designs grew too many rules ("no over engineered", "no pressure") → one sentence per mechanic; cut modifiers before proposing.
- 2026-12-18 · user · the look scene waited through every houses test → two game runs share the PC, speed tests stay alone, and any run may ask to be alone with a reason (`-Alone "<why>"`, `FACTORY_ALONE`); runs name whom they shared with.
- 2026-12-18 · user · "Should judge have both casual and more hardcore gamers opinions too" → the fun judge scores every change as a casual and as a dedicated player and looks for the compromise; one agent, not two.
- 2026-12-18 · user · "base factory is more general but you can check it out and override" → a game may have its own factory branch (`game/<name>`, `game-branch.ps1`, `GAME.md`); the general factory stays general.
- 2026-12-18 · user · "don't just fix it on game branch doesn't help others" → general problems are fixed on the default branch first, then merged into the game branch.
- 2026-12-18 · Gullfjord look · a shader that failed to compile passed the build and every test → search each run's log for shader and pipeline errors.
- 2026-12-18 · Gullfjord houses · two bots acting on the same beat opened and closed one door forever → give every bot its own phase and period.
- 2026-12-18 · user · "our goal is to not get stuck with stale flows" → a reflection after every third shipped issue (`REFLECTIONS.md`), and a "Factory:" line in every report; the playtest skill runs the exact command and looks at the first minutes.
- 2026-12-19 · Gullfjord piles · game-control.ps1 stopped a test because the game was reading the command file at that moment → it tries again for a second.
- 2026-12-19 · Gullfjord people · an edit silently did nothing and every check stayed green → after scripted edits look at the list of changed files, not only at the checks.
- 2026-12-19 · Gullfjord people · a model was shown from the front only, its side had half a face missing → look at every new model from front, side and back before showing it.
- 2026-12-19 · Gullfjord shore · a net run said pass while its log held 27 warnings about misplaced animals → read the warnings of a run before reporting it; a run with a stopped clock says nothing about evenings.
- 2026-12-19 · Gullfjord shore · two check runs wrote to one result file and a film nearly began on the old build → every run gets its own result file.
