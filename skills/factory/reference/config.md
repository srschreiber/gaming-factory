# `.factory/config.json` schema

One file per game project, at `<project root>/.factory/config.json`. Everything project-specific lives here, so the
same skill and agents work for any game. Path tokens: `{root}` main checkout, `{wt}` issue worktree, `{exe}` exe under
test, `{out}` current evidence folder, `{skill}` = `~/.claude/skills/factory` (or the game's own factory branch, see game-branch.md), `{home}` = the user's home folder (keeps personal paths out of committed configs). Keys starting with `_` are comments.
Start from `templates/config.example.json`; `/factory init` fills it in by reading the project.

| Key | Meaning |
|---|---|
| `project.name / title / pitch` | Slug for folders, display name, one-line pitch the judges get |
| `project.repo` | `owner/name` for `gh -R` |
| `project.default_branch`, `project.base` | PR target, and what new worktrees branch from (e.g. `origin/main`) |
| `project.mode` | `singleplayer` or `multiplayer` (decides the net judge, net gates and what `/factory new` scaffolds) |
| `steam` | `{enabled, feature, dev_app_id, app_id, features: [lobbies, invites, achievements, cloud_saves, rich_presence, steam_input]}`; see reference/steam-games.md |
| `project.engine` | Language/engine/versions: the architect and reviewer must respect it (API versions matter) |
| `project.commit_identity` | `{name, email}` used for every commit (use a noreply address) |
| `factory.branch` | Optional, `game/<name>`: this game's own version of the factory, see reference/game-branch.md |
| `paths.worktree_root` | Where issue worktrees go. Keep it short on Windows (260-char paths) |
| `paths.evidence_root` | Where build logs, run logs, screenshots, verdicts go: `<root>/<project>/issue-<N>/…` |
| `context.docs` | Files the architect reads for context (README, design doc, balance log) |
| `context.module_map` | One line per main module, to save the architect a crawl |
| `context.design_pillars` | What the game is trying to be; the fun judge and suggester grade against these |
| `context.research.web` | Architect may search the web for state-of-the-art techniques (no private details in queries) |
| `build.command` | Build command, run in the worktree |
| `build.env` | `K=V` env for builds; on compiled games point the target dir away from the user's own build |
| `build.exe` | The built game binary that runs use |
| `build.checks` | Extra commands that must exit 0 (tests, feature builds, lints) |
| `build.warning_regex / error_regex` | How to count warnings/errors in build output |
| `run.base_env` | Env for every automated run (autoplay, mute, hidden, logging) |
| `run.forbidden_env` | Env that must never be set (e.g. "show window") |
| `run.fail_patterns` | Log regexes that fail any run (panics, crashes, version mismatch, "game stood still": the game itself warns about every frame over 2 s in play, with what it waited for) |
| `run.flow_markers` | Log regexes the smoke run must hit (the game actually progressed) |
| `run.fps_regex / worst_regex` | How to read frame rate / worst frame from logs |
| `run.flags_doc` | Where the game's test flags are documented, so plans can pick scenarios |
| `run.profiles.<name>` | `{what, secs, env[]}` for run-game.ps1, or `{what, command, secs}` for a project tool. Standard names: `smoke`, `shots`, `perf`, `balance` |
| `old_worlds` | `{dir, secs, env[]}` for `old-worlds.ps1`: a folder with one save folder per old world; `{save}` in env is the copy that is played. After a release run it with `-Keep`, so that they age |
| `net.*` | Host/client env, `parity_fields` (state-dump fields host and client must agree on at the same tick), `pairs` ("name\|hostRegex\|clientRegex"), `must_see` ("side\|regex"), `fail_patterns`, `preflight`, `version {file, regex}`, `wire_paths`, `rule`. Omit `net` for single-player games |
| `net.this_pc_only` | `{env[], or_env[], hosts, knows}`: keeps test hosts off the network. `env`: the game's switch, set for every run. `hosts`: regex for a run that hosts, over its env entries and exe path (net-test's host always is one). `knows`: plain text that only an exe with the switch contains. `or_env`: older switches that do the same. A host with neither is refused. Old worktrees lack the entry: put it into `<evidence_root>/<project>/.factory/config.json` too, which run-game.ps1 finds from `-Out` |
| `debug` | `{log_env, debug_flag, control_flag, netlog_flag, record_flag, replay_flag, dump_flag, overlay_key, existing[], gaps[]}`: the game's debuggability hooks (reference/debuggability.md); `gaps` lists what is missing so plans add it |
| `saves.*` | Save file locations and the compatibility rule |
| `perf.budgets` | `fps_avg_min`, `fps_p05_min`, `worst_ms_p95_max` for the configured build |
| `perf.max_regression_pct` | Allowed slowdown vs the baseline exe |
| `assets.*` | Model-factory session id, `import_dir`, format, conventions (scale, axes, naming), credits file |
| `judges.always` | Judges on every panel |
| `judges.bars` | Pass score per judge (`default` for the rest) |
| `judges.hints` | When the architect should put each judge on the panel |
| `delivery.mode` | `pr` (default) or `push` (push still needs the user's yes in chat) |
| `limits` | `max_iterations`, `max_suggestions`, `new_warn_tolerance` |
| `safety` | Project-specific hard rules; added to the skill's own |

For a game without some capability (no screenshots, no net, no balance tool), leave the profile out; the architect then
can't put that judge on a panel without first proposing the missing tool as part of the plan.
