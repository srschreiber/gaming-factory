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
- 2026-12-17 · HORSE batch 1 · parallel issue worktrees share one target dir, so builds overwrite each other's exe → run each iteration from a copy in iter-K/; reuse a same-commit audit as baseline.
- 2026-12-17 · user · "don't be critical for the sake of it; the current state can be fine" → judging.md "No criticism quota", 0-4 audit proposals, a line in every judge/specialist agent, suggester "up to N", retro may change nothing.
- 2026-12-17 · HORSE batch 1 · read-only architects can't save their plan → the orchestrator saves every plan to drafts/<slug>.md itself as soon as it arrives.
