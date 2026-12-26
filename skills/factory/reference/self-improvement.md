# Self-improvement: the factory fixes itself

The factory is code too. When a run shows that its own process, prompts, scripts or defaults are wrong, it changes
them, the same way it changes a game: a small, evidenced change, recorded where future runs will read it.

## When: the retrospective
Run a retro at the end of every `approve` (after the report), every `audit`, and whenever a factory script or agent
visibly fails mid-run (fix the blocker right away; write the retro entry after).

Collect the friction, with evidence:
- **Broken tooling:** scripts that errored, produced wrong numbers, or needed manual workarounds.
- **Judging:** judges that passed something later found broken, failed something for a non-reason, or contradicted each
  other; criteria that weren't measurable; evidence that was missing again and again.
- **Planning:** plans the user had to revise (the revise comments say what the factory got wrong), files the architect
  missed, estimates that were far off, risks that happened but weren't listed.
- **Process:** steps that were skipped because they didn't fit; waiting or timeouts (e.g. background shells dying);
  steps run in the wrong order; questions the user had to answer that the config could have answered.
- **The user's words:** any "actually, do X instead", correction or new preference the user stated about how the
  factory should work.

## Stepping back: the reflection
A retro fixes what broke. A reflection asks whether the way of working still makes sense, so habits don't go stale unnoticed.

**When:** after every third delivery (parts of an issue count; the pulse of the `crew` skill says when, nobody has to remember), or sooner when the user corrects the same kind of thing twice. `REFLECTIONS.md` in the
factory repo holds the date and issues of the last one; preflight reads its newest entry. Do it at the end of a delivery, alone, from
records that exist already (issue comments, verdicts, LEARNED.md, the user's words). No agents, no new runs, about ten minutes.

**Look at the numbers first** (no guessing): hours per delivery and bugs the user found later (`~/.factory/crew/<project>-shipped.csv`), and where jobs
waited (`~/.factory/turns/waits.csv`). Hours going up, or more bugs than last time, is the thing to explain. Many bugs: slow down there, test more.
Many quiet deliveries: test less. The user calls the pace or the quality wrong: the way of working changes now, not at the next reflection.

**Ask:**
1. What did the **user** have to find or ask for that the factory should have caught? This counts most.
2. Which judge, check or step found something real, and which has found nothing for three issues? Shrink or drop a stale one;
   a judge the plan requires keeps its bar and gets a smaller brief or a cheaper model.
3. Where did time and tokens go without changing anything? What stood still, and who should have noticed?
4. Did the changes from the last reflection help? Undo those that didn't.
5. Which lines in LEARNED.md repeat or no longer hold? Build lasting ones into the skill; preflight reads only the newest 30.

**Then:** name what works and stays, change at most three things, and prefer taking away over adding. **"All working, no changes" is a
good result.** Add an entry to `REFLECTIONS.md` and tell the user in two or three sentences. The guardrails below hold here too.

## What to change, and how
For each item, pick the smallest fix at the right layer:

| Problem lives in | Fix |
|---|---|
| one project | that project's `.factory/config.json` (flags, profiles, budgets, hints, gaps) |
| one project, but more than settings: taste, extra checks, another way of working | that game's factory branch (`reference/game-branch.md`). Never a general problem: that is fixed in the general factory first, then merged into the game branch |
| every project | the general factory, in words that fit any game: `skills/factory/**`, `agents/*.md`, `scripts/*.ps1`, templates |
| the asset pipeline | `skills/model-factory/**` |

Rules:
1. Work in the factory's source repo (`source_repo` in `~/.factory/factory.json`, written by `install.ps1`). If the
   clone is missing, clone `https://github.com/srschreiber/gaming-factory` there first.
2. Make the edit, test it if it is a script (run it on the evidence that exposed the problem), run `install.ps1`, and
   commit with the identity from the project config: `factory: <what changed> (learned from <repo>#<N> or audit <date>)`.
   Push to the factory repo's default branch. The user authorised pushes to gaming-factory.
3. Add one line per change to `LEARNED.md` in the factory repo: date, source (issue or audit), the problem, the change.
   Future runs read the latest 30 lines of LEARNED.md during preflight.
4. Mention the self-changes in the issue's final report ("Factory changes from this run") and in chat.

## Guardrails (never self-modified)
- The **hard rules** in SKILL.md §0 and every `safety` list. The same goes for anything about credentials, payments,
  downloads, purchases, pushing to game repos, other sessions' files, hidden/muted/low-priority runs, killing processes,
  and screenshots of the user's screen. To change those, propose the diff to the user in chat and apply it only after their yes.
- Never lower a quality bar (judge pass scores, perf budgets, "no new warnings", required judges) to make a run pass.
  Raising a bar, or making a criterion more precise, is fine.
- Never delete evidence, verdicts or LEARNED.md history.
- One retro may change at most ~5 things. A bigger rethink becomes a proposal to the user.

## No change is a valid retro
If nothing in the factory got in the way, the retro changes nothing and says "no factory changes". Don't tweak a skill
just to show the loop ran.
