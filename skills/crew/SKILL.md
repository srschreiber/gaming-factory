---
name: crew
description: Task manager for helper agents. Keeps the queue of tasks on disk and decides from the plan limits and the PC's queue how many helpers run side by side, when to add one, when to put one on hold before a limit is hit, and when to resume. Use before starting two or more helpers, whenever one finishes, when the user asks about pace, workers, tokens or limits, or invokes /crew. Not for a single quick job.
---

# Crew: how many helpers, and when

**Aim:** 85 to 90 % of each limit used when it resets: nothing wasted, headroom left. What counts is where the pace leads, not the percent now. Speed comes from independent work side by side, not from more agents on the same thing.

## The queue: `~/.factory/crew/<project>.md`
One table of every agreed task, and a small tree under it: state, size (S, M, L: who does it and how hard it is tested), what it needs first, which files it touches, where its work lies. It is the memory of the crew, so read it first in every session and after every summary, and trust it over the conversation.
- Change a row in the same step in which something changes: a helper starts, stops, hands off, a PR opens, the user decides.
- New ideas of the user go in at once, at the place the user gives them, else where they fit. Only the user drops a task or changes the order of big ones.
- **Next task:** the first *ready* row that touches nothing a *working* one touches. When a task is done, look which *waits* rows are *ready* now.
- Rows stay one line. Plans, verdicts and lessons belong on the issue.
- Only the lead writes it; helpers report.

## Check (before a round, whenever a helper reports, and at least about every half hour of work)
1. `mcp__ccd_session_mgmt__get_usage`: the 5-hour and weekly windows (percent, time left).
2. `scripts/crew.ps1 -Used5h <%> -Left5hMins <min> -UsedWeek <%> -LeftWeekHours <h> -Workers <running now> -Project <name>`. It remembers each check, works out how fast the limits fill, and answers `ADD`, `KEEP` or `DROP` with the reason. If usage cannot be read, keep the crew as it is and start nobody new.
3. The PC: `turn.ps1` of the factory skill. Builds waiting over 10 minutes mean no more helpers who build; designers, planners, writers and reviewers still fit. Paused (the user plays) is no reason to stop anybody.

## Act
- **Nearer the limit, fewer helpers,** whatever the pace: from 45 % of the 5 hours at most 3, from 60 % 2, from 75 % 1 (week: 75 % 2, 82 % 1). `DROP` may have to be done more than once: drop down to the number it names. Start nothing big (size L) from 60 % on.
- **ADD:** one more, only if there is a task that does not share files with a running one. Never invent work to spend tokens.
- **DROP:** put the one with the lowest priority on hold now.
- **Never stop everybody to save tokens:** what is left at the reset is lost. The last one works on until the limit itself stops it. From 88 % on that one works in small finished steps and keeps handoff.md current, snapshots run, and the timer for the reset is set.
- **Putting one on hold:** tell it (SendMessage): "Finish the edit you are on, leave the code compiling, write `handoff.md` in your evidence folder (done, open, next step), then stop." As soon as anybody is on hold, or from 80 % on, start a background timer that ends 2 minutes after the window resets (run it in the background); when it wakes you, check again and resume.
- **Resume:** SendMessage to the same helper ("Read handoff.md and go on"). It still has its context; a new one would have to read everything again. Only if it is gone, start a new one with handoff.md.
- Who goes on hold first: the one whose work is least urgent to the user, then the one that has begun last. Never the one that holds a half-changed save or network format.

## Assigning
- Each helper: its own worktree, build folder and evidence folder, files that do not overlap, one shared brief, a clear end.
- The helper's row in the queue names it, its worktree and its evidence folder.
- The lead merges one branch at a time and tests the whole once.
- **Nothing gets lost:** while helpers work, `scripts/snapshot.sh <name>=<worktree>...` runs every 10 minutes in the background. It keeps unsaved work as a local commit without touching their files.
- Cheaper models for comparing numbers; more effort only where the user or the project says so.

## Tell the user
One line when the crew changes: how many, why, percent used, when it resets. Nothing when it stays.

Never buy or switch on extra usage; that is the user's.
