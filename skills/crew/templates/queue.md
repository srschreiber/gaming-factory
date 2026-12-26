# <Project>: task queue
The lead keeps this file current; it wins over anybody's memory.
States: **working** (who), **hold** (handoff.md where), **testing**, **review** (PR), **ready** (can start now), **waits** (for what), **user** (only they can), **done**.
First thing in every session: start the watchdog (`pulse.sh watch <project>`, crew skill).
Take the first *ready* row whose "touches" does not overlap a *working* one.
**Fixed rules (user):** (what every feature must keep to, in the user's own words)

| # | Task | Size | State | Needs first | Touches | Where |
|---|---|---|---|---|---|---|
