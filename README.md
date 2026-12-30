# gaming-factory

A game development software team for [Claude Code](https://claude.com/claude-code). You ask for a feature in plain words.
The factory writes a plan as a GitHub issue. You approve or revise it. Then it builds the change in its own git worktree
and holds it to fixed standards. A panel of judge agents reviews it (code, play testing, visuals, balance, fun, level design,
performance, networking), and the factory iterates until they pass. It then opens a PR and reports on the issue.

**GitHub issues are the factory's memory.** Plans, revisions, approvals, every iteration's verdicts, and a final
**Lessons** list all go on the issue. Each new plan starts by reading the related old issues, so the factory gets better
the more you use it.

The flow is inspired by LangChain's Open SWE (plan → human approval → implement → review → PR), rebuilt as native
Claude Code skills and agents and specialised for games.

## Install

```powershell
git clone https://github.com/srschreiber/gaming-factory.git
cd gaming-factory
.\install.ps1                      # copies the 6 skills + 21 agents into ~/.claude (backs up anything it replaces)
.\install.ps1 -Labels -Repo you/yourgame   # once per game repo: creates the factory:* labels
```

Needs `git` and the GitHub CLI: `winget install --id GitHub.cli`, then `gh auth login` (you sign in, the factory never handles tokens).
`.\install.ps1 -Link` symlinks instead of copying, so edits in this repo go live. `.\install.ps1 -Uninstall` removes it.
Scripts are PowerShell (Windows PowerShell 5.1 or `pwsh` 7 on macOS/Linux).

## Point it at a game

Each game gets one file: `<game>/.factory/config.json` (schema: [skills/factory/reference/config.md](skills/factory/reference/config.md)).
It holds everything project-specific: build command, test-run flags and profiles, how to read fps from logs, the balance tool,
the host+client net test, protocol version constant, design pillars, asset conventions and the commit identity.

- New game: open Claude Code in the game folder and say `/factory init`. It reads the project and drafts the config for you to check.
- Example: [examples/horse/config.json](examples/horse/config.json) for HORSE (Rust + Bevy 0.20.1, autoplay env flags, `tools/critic.ps1` balance runs, host/client net test).

For games with no automated play mode, the first factory issue should add one: an autoplay or test flag that plays without
input, mutes sound, hides the window and prints key events to the log. Every judge depends on it.

## Use it

In Claude Code, opened in the game's folder:

| You say | The factory does |
|---|---|
| `/factory propose make the lasso item pull harder` | reads related issues, code (and the web, for state-of-the-art techniques), posts a plan issue labelled `factory:proposed` |
| `/factory revise 12: keep the rope visual, only change the numbers` | updates the plan (version 2), comments what changed |
| `/factory approve 12` | implements in a worktree → gates → judge panel → iterate → PR `Closes #12` → final report on #12 → files up to 3 follow-up suggestions |
| `/factory status` | open factory issues by state; cleans up merged worktrees |
| `/factory judge 12` / `/factory judge main` | re-runs the tests + panel without changing code (an audit) |
| `/factory new mygame singleplayer` (or `multiplayer`) | scaffolds a new Rust/Bevy Steam game with the test harness built in, posted as issue 1 for your approval |
| `/factory suggest` | play-tests the current main branch and files improvement ideas as `factory:suggestion` issues |

Plain words work too ("approve #12", "revise #12 to …").

## The team

A whole game studio, 21 agents plus the 3D model factory:

| Agent | Role |
|---|---|
| factory-game-designer | designs mechanics, tuning numbers, feedback and fit with your pillars |
| factory-level-architect | lays out tracks, maps and levels |
| factory-graphics-engineer | GPU programming: WGSL/WESL shaders, compute, render graph, GPU cost and portability (plans, builds and judges) |
| factory-vfx-artist | particles, shaders, post FX and juice (screen shake, hit-stop), with frame budgets (also judges effects) |
| factory-audio-designer | soundtrack, SFX and voice: finds existing music/sounds or designs them; sets the mix (also judges audio) |
| factory-music-composer | writes and produces the game's own music with theory, free instrument recordings and REAPER |
| factory-music-critic | judges that music from notes and measurements before you hear it, and says what only your ears can decide |
| factory-architect | technical plan: code, past issues, web research; folds the briefs into one plan |
| factory-release-engineer | infra and deployment: CI, release builds, packaging, Steam depots (plans, builds and judges) |
| factory-implementer | gameplay, netcode and tools programmer; implements approved plans in a worktree |
| lore skill | writer and keeper in one: names, dialogue and legends, checked against one page of canon and real history |
| playtest skill | gives you a build and a few things to try, then turns what you say into fixes and ideas |
| visual-review skill | shows you models, effects and lighting on a private page; you answer good, tweak or use something else (not for placeholders) |
| model-factory skill + model-judge | 3D artist: sources, adapts or builds Blender models and exports .glb |
| factory-code-reviewer | correctness, scope, engine-version APIs, compatibility |
| factory-playtester | autoplay logs: crashes, stuck flow, does the feature actually trigger |
| factory-longrun-tester | old, much played worlds: what runs out, who gets stuck or idle, what gets slow or lost with time |
| factory-visual-judge | models, effects, camera, art style, from the game's own screenshots |
| factory-ux-judge | menus, HUD, onboarding, prompts, accessibility |
| factory-controls-judge | input ergonomics: gamepad/keyboard layouts, reach, prompts, remapping, Steam Deck |
| factory-balance-judge | statistical runs, baseline vs new |
| factory-fun-judge | agency, clarity, comedy, pacing, fairness against your design pillars |
| factory-level-critic | flow, readability, risk/reward of built levels |
| factory-perf-judge | fps / frame-time budgets and A/B regression vs baseline |
| factory-net-judge | multiplayer: host+client run in sync, protocol VERSION bumps |
| factory-suggester | files follow-up issues from the judges' notes |

Judges only read evidence (logs, screenshots, diffs, numbers) and reply with a JSON verdict
([reference/judging.md](skills/factory/reference/judging.md)). The orchestrator runs the game, never the judges.

## The scheduler: many helpers without hitting your limits

The `crew` skill runs several helpers side by side and keeps them inside your Claude plan. Say `/crew`, or start more than one task.

- **How many helpers:** `crew.ps1` reads your 5-hour and weekly usage, forecasts the end of both and suggests adding, keeping or dropping helpers. The goal is 95 % of every 5-hour window; when the pace is lower it says what holds it back.
- **Promotions:** double usage or a one-time reset is a dated exception (`~/.factory/crew/promo.json`, see `templates/promo.example.json`). It ends by itself.
- **One PC, many jobs:** builds and test games take turns (`turn.ps1`), in batches; a job that needs the PC alone waits for a quiet moment. It pauses while you play.
- **Nothing hangs on memory:** `pulse.sh` wakes the lead for timed duties (limits, saving, disk space, speed, old worlds). Start from `templates/duties.txt` and `templates/queue.md`.
- **A new PC can take over:** `save-state.sh` puts the queue, plans, memory and even work not committed yet on GitHub every 30 minutes, into your private game repo.
- **Quick starts:** `seed-target.sh` gives a new helper the compiled engine of a finished one; `disk-check.sh` clears old build folders before the drive fills.

## Single-player or multiplayer Steam games

Set `project.mode` to `singleplayer` or `multiplayer` and fill the `steam` section. The factory knows the Steam patterns
for both, written up in [reference/steam-games.md](skills/factory/reference/steam-games.md):
- **Both:** steamworks-rs behind a `steam` feature with a no-Steam fallback, dev app 480, the redistributable copied by
  `build.rs` and never committed, rich presence, gamepad/Steam Deck readiness.
- **Single-player:** achievements, cloud-save paths, seeded determinism.
- **Multiplayer:** host-authoritative netcode (direct IP plus Steam lobbies and invites), a protocol `VERSION`, bots,
  and host/join test flags for the net judge.

Single-player games get no net judge. Uploading builds and the Steamworks partner site stay with you: the factory never
handles your Steam login.

## Standards every change must meet

See [reference/standards.md](skills/factory/reference/standards.md). In short:
- builds clean, no new warnings vs a baseline build of the same branch, checks pass
- smoke run without panics, and the game's flow markers appear
- each acceptance criterion has evidence
- every judge on the panel passes
- no perf budget broken or regression over 10%
- net test passes, with a VERSION bump if wire formats changed
- commit identity from the config, no secrets, PR links the issue

## Safety built in

- Test runs are hidden, muted and at below-normal priority. Only the processes the factory started are stopped (by PID),
  so a copy of the game you're playing is never killed. The factory never screenshots your screen.
- Builds go to a separate target dir so your own build is never overwritten.
- All work happens in `worktree_root/<game>-<N>`; the main checkout (where you or other sessions are editing) is never touched.
- Pushing to the default branch, new labels and closing issues need your yes in chat; PRs are the default delivery.

## 3D assets: Blender, sourced or built

The repo includes a **model factory** (`skills/model-factory` + the `model-judge` agent). It drives Blender over the
[Blender MCP](https://github.com/ahujasid/blender-mcp) server through a loop: spec → model → rig/animate → render
turntables and animation sheets → deterministic gates → independent judge → revise → export `.glb`.
Setup: [skills/model-factory/references/setup.md](skills/model-factory/references/setup.md).

Assets are **sourced before they are built**, checked in this order:
1. Reuse something already in the game.
2. Download a free CC0/CC-BY model (Poly Pizza, Quaternius, Kenney, Poly Haven, Sketchfab…).
3. Buy one. The plan shows the price, and **you** make the purchase; the factory never pays.
4. Build it from scratch.

Sourced models are adapted in Blender (`/model-factory improve <file> <goal>`) to the game's scale, pivot, poly budget,
style, rig and animation names. Plans list every candidate with its link, license, price and size; approving a plan
approves only the free downloads it marks. License rules (credits, no paid source files in public repos) are in
[reference/assets.md](skills/factory/reference/assets.md). Long Blender work can run in its own Claude Code session
(set `assets.model_factory_session`); the factory asks you before contacting another session.

Defaults: game code in **Rust** (Bevy), 3D in **Blender**. A project config can override them.

## It improves itself

After every `approve` and `audit` the factory runs a retro: what broke in its own scripts, what the judges missed,
what you had to correct, which evidence was missing. It fixes the smallest right thing (the game's config, or the
factory's skills, agents and scripts in this repo), commits it, and adds a line to [LEARNED.md](LEARNED.md), which
every run reads first. After every third shipped issue it also steps back and asks whether its way of working is still right
([REFLECTIONS.md](REFLECTIONS.md)): what works stays, what went stale goes, and "no changes" is a fine answer. It never loosens its own safety rules or quality bars; those changes are proposed to you
instead. Details: `skills/factory/reference/self-improvement.md`.

## General by default, yours if you want

The default branch fits any game. If your game needs a different taste, extra checks or another way of working, give it its own
branch, `game/<name>`: the factory checks it out beside the general one, uses it for that game only, and may change itself there.
It keeps getting the general updates, and your other games never notice. It can be stricter than the base, never looser.
A general problem found by one game is fixed in the base first and then merged into that game's branch, so every game gets it.
Details: `skills/factory/reference/game-branch.md`.

## Layout

```
install.ps1                     installer
skills/factory/SKILL.md         the orchestrator (/factory)
skills/factory/reference/       config schema, standards, judging protocol, asset hand-off
skills/factory/templates/       plan, report, example config
skills/factory/scripts/         run-profile (any config profile), run-game, net-test, game-control (step/shot/dump),
                                build-check, summarise-log, contact-sheet (PowerShell); turn (who is running, gaming mode)
LEARNED.md, REFLECTIONS.md      what went wrong and was changed; is the way of working still right
tests/turn-test.ps1             tests for the turn lock (stand-in programs, about 3 min)
tests/this-pc-only-test.ps1     tests that a test host stays on this PC (stand-in files, starts nothing, a few seconds)
skills/model-factory/           Blender asset factory (/model-factory) + its Blender-side scripts
agents/factory-*.md             the 12 team members
agents/model-judge.md           the 3D asset judge
examples/horse/config.json      a real project config
```
