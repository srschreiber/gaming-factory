---
name: crew
description: Task manager for helper agents. Keeps the queue of tasks on disk and decides from the plan limits and the PC's queue how many helpers run side by side, when to add one, when to put one on hold before a limit is hit, and when to resume. Use before starting two or more helpers, whenever one finishes, when the user asks about pace, workers, tokens or limits, or invokes /crew. Not for a single quick job.
---

# Crew: how many helpers, and when

**Aim:** 85 to 95 % of each limit used when it resets: nothing wasted. What counts is where the pace leads, not the percent now. Speed comes from independent work side by side, not from more agents on the same thing.

## The queue: `~/.factory/crew/<project>.md`
One table of every agreed task, and a small tree under it: state, size (S, M, L: who does it and how hard it is tested), what it needs first, which files it touches, where its work lies. It is the memory of the crew, so read it first in every session and after every summary, and trust it over the conversation.
- Change a row in the same step in which something changes: a helper starts, stops, hands off, a PR opens, the user decides.
- New ideas of the user go in at once, at the place the user gives them, else where they fit. Only the user drops a task or changes the order of big ones.
- **Next task:** the first *ready* row that touches nothing a *working* one touches. When a task is done, look which *waits* rows are *ready* now.
- Rows stay one line. Plans, verdicts and lessons belong on the issue.
- Only the lead writes it; helpers report.

## Shipped: `~/.factory/crew/<project>-shipped.csv`
One line per delivery: `shipped,what,hours,bugs_by_user,note` (hours from start to PR; bugs the user found in it later, added when they are found). Write it with `pulse.sh shipped`.

## Nothing lives only on this PC
A new PC must be able to pick up exactly where the work stands. Everything the work needs that is not code goes to the game's own (private) repo, branch `factory/state`, folder `factory-state/`: the queue and duties, the plans and the user's words (drafts), the lead's memory, `RESUME.md` (how to set up a new PC), every STATE.md, verdict and PR text, and which worktree is on which branch. `scripts/save-state.sh <project> <memory dir>` does it; it is the duty `save`, every 30 minutes, and after every hand-over. Helpers push their own `factory/*` branch after every commit (never force, never the default branch). What is not committed yet goes up as a snapshot on `backup/<worktree>` with every save. Every open queue row has a GitHub issue (label `factory`), so the plan is readable without this PC.

## Pulse: nothing periodic hangs on memory
New project: copy `templates/queue.md` and `templates/duties.txt` to `~/.factory/crew/<project>.md` and `<project>-duties.txt` and fill in the names.
`scripts/pulse.sh watch <project>` always runs in the background (`run_in_background`). It keeps snapshots and copies by itself, and ends as soon as a duty from `~/.factory/crew/<project>-duties.txt` is due or work on the PC stands still; its end wakes the lead. Do what it says, `pulse.sh done <project> <names>`, start it again in the same step. First thing in every session: read the queue, start the pulse. `pulse.sh list` shows what comes when.
- Not now? `pulse.sh later <project> <name> <minutes> "<why>"`: it comes back, at most 2 hours later, and can be put off three times. After that it is done, or the user hears why not.
- Whatever should happen "every so often" becomes a line in the duties file, never a sentence in a skill alone. A duty that found nothing five times gets rarer or goes.

## The goal: 95 % of every 5-hour window
What is left at a reset is lost, so every window should end near 95 %. A forecast well below that (more than 10 points) is waste, never "on track", unless something real is in the way. `crew.ps1` says "goal: … BEHIND" and names what holds it back; the lead acts on it in the same turn:
- **TOO FEW HELPERS:** start the next ready task. None ready? Make one ready: plan it, split it, or build the part that lies in new files only.
- **Measure before you say it:** `scripts/pc.ps1` tells what machine this is (it changes: desktop today, laptop tomorrow) and how busy CPU, disk and memory are now. Only its verdict may be called a bottleneck. Jobs that wait while the PC has room are held up by OUR queue rules: loosen those (creator, 2026-12-25: claimed for hours that the PC was the limit; it was 37 to 77 % busy).
- **PC FULL** (builds or test games wait): add helpers whose work needs no build (plans, judges, reviews, texts, research), and find out why jobs take so long (`turn.ps1`, `waits.csv`): the PC is a bottleneck to fix, not a reason to rest.
- **PC PAUSED** (the user plays): the same work without builds.
- **HELPER LIMIT:** go over it (`-Most`) while the PC and the lead keep up.
- **WEEK:** only when no reset by hand is left. Then slower is right, and the user hears it.
Never invent work for it: every added helper takes a row of the queue. When the user asks how it goes, tell them pace, goal and bottleneck in one sentence.

## Check (before a round, whenever a helper reports, and at least about every half hour of work)
1. `mcp__ccd_session_mgmt__get_usage`: the 5-hour and weekly windows (percent, time left).
2. `scripts/crew.ps1 -Used5h <%> -Left5hMins <min> -UsedWeek <%> -LeftWeekHours <h> -Workers <running now> -Project <name>`. It remembers each check, works out how fast the limits fill, over about 10, 30 and 90 minutes, counted per helper, and suggests `ADD`, `KEEP`, `WATCH` (maybe too much: look again soon) or `DROP` with a likely end, a range and the reason. If usage cannot be read, keep the crew as it is and start nobody new.
3. The PC: `turn.ps1` of the factory skill. Builds waiting over 10 minutes mean no more helpers who build; designers, planners, writers and reviewers still fit. Paused (the user plays) is no reason to stop anybody.

## Decide: the lead's judgement, not the script's
The script only suggests; pace jumps about. Weigh, then decide, and write one line why into the queue when you overrule it:
- **How sure is the forecast?** Lookbacks that agree: trust it. The short one alone far above the others: a burst, wait. The short one falling below the others: it is calming down already. A wide range: change nothing big, look again in 5 to 10 minutes.
- **Is it a burst?** Helpers cost most at the start (reading everything) and in long test output; they cost nearly nothing while builds run or the PC is paused. Judge by what they do next, not by what they just did.
- **Headroom and time:** the same overshoot matters with two hours left (hours of standing still) and hardly with ten minutes left (the reset comes at once). Plenty of room shortly before a reset: start something small that is ready.
- **The week:** five good hours are no use if the week is empty two days early. If both pull apart, the week wins. A week that lasts fewer hours than are left is a budget to place, not an alarm: spend it on the big tasks and on the hours in which the user wants results, go down to one helper in between, and keep about 5 % for talking with the user.
- **Which limit comes first?** The last three lines say it by the clock (the user asked for this, 2026-12-20). 5 hours first: fewer helpers until that reset. Week first: spending faster only moves the standstill forward, so place the budget: finish what is nearly done at full pace, then one helper, big new tasks after the weekly reset. Tell the user which limit it is and when it would be full.
- **What would be lost?** Rather let one finish who is nearly done than stop it; rather hold one who has barely begun. Holding and resuming costs too, so not back and forth: at most one change per check.

## Promotions: a dated exception, never a new normal
When the plan gives more for a while (double usage, a reset one presses by hand), the lead checks it at the source and writes `~/.factory/crew/promo.json`: `name`, `source`, `starts`, `ends` (UTC), `most` (helpers), and for a reset by hand `reset_by` (last chance), `reset_plan` (when to ask at the latest), `reset_where`, `reset_used` (true once pressed; a week that falls is noticed too). `crew.ps1` says "PROMO EXCEPTION" on every check between the dates, lets the week end at the reset by hand, says when to ask the user for it, measures the pace only from readings on the same side of a date, and goes back to normal by itself. Nothing about a promotion goes into the rules or the duties.

**A reset pressed by hand is another calculation.** While it is unused there are two budgets, the rest of this week and a whole fresh one, and the first is lost if it is not used up by the last day. `crew.ps1` shows when to press it at this pace and at the goal, what would be lost, and how long everything would then stand still until the normal reset. It never starts by itself, not even at 100 %, and Claude does not press it: ask the user at 90 % of the week or on the planned day, in the chat and on their phone (PushNotification), while there is still usage left to write to them. Ask again every hour until the week falls. After it: check usage, resume everybody.

## Act
- **Only the pace decides, never the percent alone:** 70 % used with four helpers stays at four when that leads to 95 % at the reset. Near the reset the forecast gets better, so check every 5 to 10 minutes from 70 % on.
- **ADD:** one more, only if there is a task that does not share files with a running one. Never invent work to spend tokens.
- **DROP:** put those with the lowest priority on hold now, down to the number it names.
- **STOP ALL at 97 % (week: 95 %):** put everybody on hold, check that the two wake-up timers are set (2 and 15 minutes after the reset), write the state into the queue, then only answer the user. Being cut off in the middle costs more than the last 3 %. Never stop everybody earlier just to save tokens: what is left at the reset is lost.
- **Putting one on hold:** tell it (SendMessage): "Finish the edit you are on, leave the code compiling, write `handoff.md` in your evidence folder (done, open, next step), then stop." As soon as anybody is on hold, or from 80 % on, start a background timer that ends 2 minutes after the window resets (run it in the background); when it wakes you, check again and resume.
- **Resume:** SendMessage to the same helper ("Read handoff.md and go on"). It still has its context; a new one would have to read everything again. Only if it is gone, start a new one with handoff.md.
- Who goes on hold first: the one whose work is least urgent to the user, then the one that has begun last. Never the one that holds a half-changed save or network format.

## Assigning
- Each helper: its own worktree, build folder and evidence folder, files that do not overlap, one shared brief, a clear end. Before it starts: `scripts/seed-target.sh <project> <slug>` gives its build folder the compiled engine of a finished one (first build 2.5 minutes instead of 10).
- The helper's row in the queue names it, its worktree and its evidence folder.
- The lead merges one branch at a time and tests the whole once.
- **Tests per batch, not per helper:** no speed test in any helper brief (each run empties the PC for everybody); helpers run the automatic tests and one short look at their feature (plus an old save if saves change). Several players, frame rate and judges come once, after the lead merged the branches one by one with the automatic tests after each. More bugs found by the user than before (`bugs_by_user`): test more again.
- **Judges are the QA and never skipped for a batch:** code, play tester, net and visual on the merged result, every time; fun and controls when there is something new to do; balance, level, sound when touched. A fail is fixed and that judge looks again before the user gets the build. Only a change of looks alone goes without its own panel, and is then judged with the next batch.
- **Nothing gets lost:** the pulse keeps unsaved work as local commits (`scripts/snapshot.sh`) without touching the helpers' files.
- Cheaper models for comparing numbers; more effort only where the user or the project says so.

## Tell the user
One line when the crew changes: how many, why, percent used, when it resets. Nothing when it stays.

Never buy or switch on extra usage; that is the user's.
