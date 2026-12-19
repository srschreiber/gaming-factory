---
name: playtest
description: Turns a real person's play session into fixes. Prepares a build that is easy to start with two or three things to try, then takes the player's own words afterwards, finds the matching moments in the game's log, and sorts everything into fix now, new issue, or design question. Use when the user wants to play or test their game, says what felt good, boring, confusing or broken after playing, passes on friends' feedback, or invokes /playtest. Not for automated test runs.
---

# Playtest

Only people can say whether a game is fun. Keep it light for the player and cheap in tokens: no agents, no judges.

## Before: hand over a build
1. Use a build that has passed the factory's gates. Copy it to `<evidence_root>/<project>/playtest/<date>/`, so later
   builds don't overwrite it. Keep the log and a save folder there; never use or change the player's normal saves.
2. Check it as the player will meet it, hidden and muted: run **the exact command you will give them**, from a plain shell in
   another folder, until the game is playable. Then look at five or six pictures of its first minutes yourself: would this make
   you stop and say "that looks wrong"? Fix it, or name it in step 3.
3. Tell the player, in under ten lines: what it looks like now if that differs from pictures they have seen, the one command or file that starts it, the controls, how to invite a friend if
   it is multiplayer, two or three things to try, and what is known to be unfinished. The player starts it, not you:
   this run is visible and has sound.

Choose things to try that answer an open question ("is chopping five trees boring?"), not a tour of features.

## After: listen
Ask at most three questions, then stop: what was the best moment, where did you get bored or stuck, what did you want to
do but couldn't? Save the answers word for word in `notes.md`. Never argue with how something felt.

## Then: connect and sort
- Find the moments in the log with a search for the event or time they describe. Read only those lines, not the whole log.
- Sort each point: **broken** (has a cause in the log or code), **feels wrong** (works, but a number, timing or hint is
  off), **wish** (new), **liked** (protect it: later changes must not lose it).
- Reply with one short table: their words, what you found, what you suggest. Say when the log shows nothing.
- With their yes: small fixes join the current issue or one batch issue; a wish becomes a `factory:suggestion`; a design
  question gets one clear choice to make. Put what they liked in the design doc under "Keep".

Friends' feedback goes the same way; record "a friend", not their name, in issues and files.
