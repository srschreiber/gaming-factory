# Implementation standards (the fixed bar)

A change ships only when every applicable line is true. Judges check these too; the orchestrator must not argue a gate away.

## Gate 1: code
1. **Builds clean.** `config.build.command` exits 0 in the worktree with the config's build env. Zero errors.
2. **No new warnings.** `build-check.ps1 -Baseline baseline/build.json` reports `new_warnings: []`. Silencing a warning
   with an `allow`/pragma counts as a new warning unless the plan says why.
3. **Checks pass.** Every command in `config.build.checks` (tests, `cargo check --features …`, lints) exits 0, run
   through `turn.ps1 -Run` so it never starves another agent's game run.
4. **Stays in scope.** The diff touches the files the plan named, plus small, obviously needed neighbours. Anything else is
   listed in the iteration comment with a reason.
5. **Compatibility.** If a wire format, network message, replicated state or save file changed, the version constant(s) in
   `config.net.version` / `config.saves.version` were bumped, and old saves either load or fail with a clear message.
6. **No secrets, no machine paths** in committed files (except config files that are machine-specific by design and already ignored).
7. **Readable.** It follows the surrounding code's style and naming; new tuning numbers are named constants with a comment.
8. **Debuggable** (`reference/debuggability.md`): new events, decisions, fallbacks and net messages log under their
   subsystem target with key=value fields; new state shows up in state dumps; a test can reach and step through the new
   situation (control-channel command or scenario flag). Missing harness pieces the change needs are added in the same plan.
9. **Sounds like something.** Sound is built with the feature, by whoever builds it, like its code and its looks: whatever is new and can be seen
   moving, hit, opened, placed or finished can be heard, fitting what it is made of and where it is. A feature without its sounds is not done, and
   "sounds later" is no follow-up. Sound effects are finished free samples, never computed in code or stacked from pieces (music and voices are not meant). Only a game that has no sound system yet is excused: then that system comes next.
   The sound judge belongs to the round BEFORE a handover like every other judge; the handover script refuses a build without the verdicts of code,
   visual, sound and newcomer (0.18.1 went out with a sound that never played: the judge was asked an hour too late).

## Gate 2: runs
10. **Smoke run passes**: `smoke` profile, no fail-pattern hits (panics, crashes), the game ran the full time or exited
   cleanly at its own end, the expected flow markers appear (`config.run.flow_markers`).
11. **No new log noise**: WARN/ERROR counts not higher than baseline by more than `config.limits.new_warn_tolerance` (default 0)
   unless the plan explains them.
12. **Acceptance evidence exists**: each acceptance criterion in the plan maps to a log line, number or screenshot in `evidence.md`.
    **A check counts only if it says what it compared.** No summary, zero compared, an error in its own log, a hang past its time limit, or a
    run on the wrong exe is a FAILURE, never a pass. Read errors and warnings before numbers; name what did not happen in the run.

## Gate 3: panel
13. Every judge on the panel returns `pass` at the bar in `judging.md` (9 for what a player meets, 8 for the rest). "Fail with only small things left" is a fail: do them.
14. Performance: no budget broken (`config.perf.budgets`) and no regression beyond `config.perf.max_regression_pct` vs baseline.
15. Networking (if on the panel): `net-test.ps1` passes and both sides reach the same races/rounds.

## Delivery
16. One commit per iteration is fine; final history is squashed only if the config asks. Message `<title> (#N)`, body ends `Refs #N`.
17. PR body: summary, `Closes #N`, gate results, the verdict table, and how to try it by hand.
18. The issue gets the final report with **Lessons**.

## Gate 4: a newcomer plays it (before any build goes to a person)
Tests that send the game commands prove that a thing works for somebody who knows the way. They don't prove that it can be found.
- The game needs raw input in its control channel: key down/up, typed text, mouse move, click, drag, wheel, through the same path a
  player's input takes. A project without it has a harness gap that comes before new features.
- `factory-newcomer` plays the finished build with pictures and raw input only. Goals: one per feature in the build, in a player's
  words, plus one old one per area the build touched, plus at least two that cross features (put a new thing on an old one,
  change it, take it away, run out of material half way, do it far from home).
- One goal is always: do it, change your mind, undo it. Another: do it without enough material.
- When interface code changed (menus, panels, HUD, prompts, input): one goal is curiosity: open the menus and pages that changed, move the
  mouse slowly and quickly over everything in them, pick a few. Not when nothing of the interface changed: a newcomer costs tokens.
- One test hovers and picks EVERY tile of EVERY page with real mouse messages. It runs with the unit tests, costs no tokens, so it always runs
  (a hover crashed a build four judges had passed).
- The newcomer's size follows the change: a small fix gets the two or three goals it touches, only a big build the full list.
- What moves is judged as a row of frames (water, plants, animals, sky, camera, brushing past), never by one still. At least one row is taken through the player's OWN camera, doing what the complaint was about: a free camera from the side showed twigs giving way while they still filled the player's screen (0.18.0).
- The first hour is measured, as a test over many seeds: way to the first wood, stone, water, food, flat ground; time until the first goal is done.
- The same subject criticised by a second newcomer or judge is no longer patched: the idea behind it is questioned first.
- Before a build goes out all hints of the first hour are read in a row: is this needed for the next one, has the thing the name and picture of its tile, could it be shown on the spot instead?
- Every thing a player can hold: pick up, drop, give, set down, lose. What does not work needs a reason a player would accept.
- After every session of a real player each find is sorted: could we have found it (then which check was missing), or is it taste? Written into LEARNED.md, the missing check added, cheapest kind first (a test before an agent).
- **A tool the player makes things with (drawing a house, a level editor, a character maker) is tested by MAKING something whole with it,** and then by USING what was made (walk in, up the stair, onto the deck, sleep there), by the interface only: a small thing, a crooked one, a big one. Count minutes, clicks, parts taken out again, clicks without effect; film it; a newcomer does the same; the controls and ux judges answer one question: how easy or annoying was it? Every build that touches the tool, and once for every such tool that never had it.
- What a player can save (a plan, a loadout, a map) is saved, loaded after a restart, used again in another place and in a new world;
  every release round has one run with such saves in place.
- Stuck on a goal = the build is not handed over. A fresh newcomer checks the fix, never the same one.
- The second fault of the same kind is not patched like the first: name the rule that must always hold (nobody falls off a rope but by himself), enforce it in one place, and let a test take thousands of random steps and watch only that rule.
- A line "refused" in the log is no pass. A pass is that the player understands at once, by what is seen and heard; by words only if nothing else can say it.
- When a screen gets a new design, every screen of its kind moves in the same release, or the release waits.
- A release holds as many features as were really played through. More features ready means more releases, not a bigger one.

## The interface is part of every feature, and is planned first
- A plan for anything a player does starts with the way: what he sees, first click, second click, result; what he sees when he can't; how
  he takes it back. Then the code. A feature whose interface comes "later" is not planned.
- **His words are the checklist.** The issue lists every sentence of the request. An issue closes only when each one is ticked with a picture,
  or named to him as not done. Doing less than he asked is his decision, never the lead's, and never silent.
- **The same complaint twice stops the line:** it becomes the next task, before any feature, and its cause is looked for.
- **Judges' notes on the interface are not a polish list for later.** They are done before the build is handed over.
- After every session of a person: `scripts/play-signals.sh <log> <rules>` (no tokens): refused again and again, searched without a hit, begun
  and never finished. The same on every newcomer run. What it finds is read before new work starts.

## Pictures keep their quality at every size (checked by a test, not by luck)
- One texel density for the whole game (named in the project's design), measured by a unit test over every mesh, material and scale in use, with
  named exceptions; stretching one way more than 1.5 : 1 fails. Things that grow repeat their texture, they don't stretch it.
- Far off: mips keep contrast and coverage. UI: icons at whole multiples or cleanly filtered, checked at small, common and 4K windows.
