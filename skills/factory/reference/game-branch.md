# A game's own factory

The factory on the default branch is general: it knows how to plan, build, judge and ship games, not what one game should
be. A game may have its own version on a branch, `game/<name>`, and change anything there that suits it better.

## Where does a change belong?
| It is about | Put it in |
|---|---|
| flags, profiles, budgets, pillars, file paths | the game's `.factory/config.json` |
| how the team should think or work for this one game: taste, extra checks, another order of steps, its own judge or script | the game's factory branch |
| something most games would want | the general factory |

Try the config first, then the branch.

## Found a problem in the general factory? Fix it there
A bug, a missing check or a lesson that would help other games is **never fixed only on the game branch**: nobody else would get it.
1. Make the fix on the default branch, in words that fit any game, with its line in `LEARNED.md`. Test and commit it there.
2. Run `game-branch.ps1 -Game <name>`: it merges the general factory into the game branch, so the game has the fix too.
3. If the game branch already held its own version of the fix, take that out, so the two don't drift apart.

Ask of every change on a game branch: "would another game want this?" If yes or not sure, it goes to the general factory.

## How it works
- The config names it: `"factory": { "branch": "game/<name>" }`. Without that key nothing changes.
- `scripts/game-branch.ps1 -Game <name>` creates the branch and checks it out to `~/.factory/games/<name>`, or merges the
  general factory into it. Run it in preflight. On a conflict it changes nothing and says so.
- **Read the factory from there for this game:** SKILL.md, `reference/`, `templates/`, `scripts/`. In the config, `{skill}`
  means `~/.factory/games/<name>/skills/factory`. The installed copy in `~/.claude` stays general and serves every other game.
- **`GAME.md`** at the top of the branch holds the game's own rules in short. Every planner, implementer and judge gets its path.
- **Agents:** installed ones are general. When the branch changed `agents/factory-<role>.md`, add to that agent's prompt:
  "For this game your instructions are in <path>; where they differ from yours, they win."
- Lessons for one game go into its `GAME.md`, not into `LEARNED.md`: both sides add lines there and would conflict.
- A branch is worth having only for real differences. Fewer changes mean fewer conflicts later.

## What a branch may not do
- Loosen the hard rules (SKILL.md section 0), a `safety` list, or a quality bar. It may be stricter.
- Flow back as a whole: general fixes start on the default branch (above); the game branch itself is never merged into it.
- Be pushed without a look: the factory repo may be public while the game is private. Keep the branch on the PC unless the user
  says to push that branch, and never put secrets or personal details in it.
