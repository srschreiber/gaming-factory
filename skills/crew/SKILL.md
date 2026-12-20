---
name: crew
description: Task manager for helper agents. Decides from the plan limits and the PC's queue how many helpers run side by side, when to add one, when to put one on hold before a limit is hit, and when to resume. Use before starting two or more helpers, whenever one finishes, when the user asks about pace, workers, tokens or limits, or invokes /crew. Not for a single quick job.
---

# Crew: how many helpers, and when

**Aim:** use what the plan gives, never run into a limit. Speed comes from independent work side by side, not from more agents on the same thing.

## Check (before a round, whenever a helper reports, and at least about every half hour of work)
1. `mcp__ccd_session_mgmt__get_usage`: the 5-hour and weekly windows (percent, time left).
2. `scripts/crew.ps1 -Used5h <%> -Left5hMins <min> -UsedWeek <%> -LeftWeekHours <h> -Workers <running now> -Project <name>`. It remembers each check, works out how fast the limits fill, and answers `ADD`, `KEEP`, `DROP` or `HOLD` with the reason. If usage cannot be read, keep the crew as it is and start nobody new.
3. The PC: `turn.ps1` of the factory skill. Builds waiting over 10 minutes mean no more helpers who build; designers, planners, writers and reviewers still fit. Paused (the user plays) is no reason to stop anybody.

## Act
- **ADD:** one more, only if there is a task that does not share files with a running one. Never invent work to spend tokens.
- **DROP:** start nobody when the next one finishes. If a helper has just begun, put that one on hold.
- **HOLD:** nobody new. Tell every helper (SendMessage): "Finish the edit you are on, leave the code compiling, write `handoff.md` in your evidence folder (done, open, next step), then stop." Then start a background timer that ends 2 minutes after the window resets (at most 10 minutes per foreground command, so run it in the background); when it wakes you, check again and resume.
- **Resume:** SendMessage to the same helper ("Read handoff.md and go on"). It still has its context; a new one would have to read everything again. Only if it is gone, start a new one with handoff.md.
- Who goes on hold first: the one whose work is least urgent to the user, then the one that has begun last. Never the one that holds a half-changed save or network format.

## Assigning
- Each helper: its own worktree, build folder and evidence folder, files that do not overlap, one shared brief, a clear end.
- Keep a list `crew.md` in the project's evidence folder: helper, task, worktree, state (working, on hold, done), what it waits for. Update it at every change, so that it survives a summary of the conversation.
- The lead merges one branch at a time and tests the whole once.
- Cheaper models for comparing numbers; more effort only where the user or the project says so.

## Tell the user
One line when the crew changes: how many, why, percent used, when it resets. Nothing when it stays.

Never buy or switch on extra usage; that is the user's.
