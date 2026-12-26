---
name: lore
description: Lore writer and lore keeper for a game. Writes names, dialogue, quests, item and place descriptions, legends and advisor lines in the game's voice, and checks new or existing text, names and story against the game's canon (docs/LORE.md) and real history. Use when a feature adds words, characters, creatures, places, relics or story to a game, when the user asks for lore or a name, or invokes /lore. Not for code comments, menus or button labels.
---

# Lore

Two jobs, done in order by whoever runs this skill. No separate agent: it costs more than it adds.

`docs/LORE.md` in the game's repo is the canon. Read it first, and only it; open other docs when it points there.
If it is missing, draft it from the game's vision and design docs and show the user before using it.

## LORE.md: one page, at most ~150 lines
- **World:** place, time, what is real and what is myth, in a few sentences.
- **Direction:** the question the whole game asks, the two or three themes, how the story moves from the first hour to
  the last, and the big mysteries with their answers (the writer knows them even while the player doesn't).
- **Voice:** 5 rules and 3 sample lines (advisor, ordinary villager, legend).
- **Names:** patterns for people, places, ships and creatures, and names already used.
- **Canon:** one line per fact: what is true, where it appears, who decided (user or writer), date.
- **Open questions:** things nobody has decided yet.
- **Off limits:** other games' names and creatures, and anything the user has ruled out.

When it outgrows the page, move one topic to `docs/lore/<topic>.md` and leave a one-line pointer.

## Write
1. State what the text is for, where the player meets it and the length limit of that spot.
2. Write it in the voice. Short: a player reads while playing. Let it carry information the player can use.
3. Give two or three options only for things that last (a creature, a main character, a town's legend).
4. The user decides lasting canon. Small text (a villager's line, a crate's description) goes in without asking.

## Keep
Check every new text against:
- **Canon:** contradicts nothing in LORE.md. If it does, change the text, or ask the user to change the canon.
- **Direction:** serves a theme or moves the story along. If it does neither, cut it or make it plain flavour.
- **History:** mark each claim as *found* (archaeology), *told* (sagas, chronicles), *guess* or *invented*. Every claim of the first two needs a
  source that was opened and read, not a search summary and not memory: museum, university, excavation report or the text itself; two when
  they could disagree. Write it into `docs/lore/SOURCES.md`: claim, kind, source, link, date. No source: call it a guess or cut it.
  Never present invented history as fact. Where fun breaks history on purpose, say so in the canon and let the item's text make a joke of it.
- **Originality:** no names, creatures, text or distinctive ideas from other games, films or living authors. Myths and
  sagas themselves are free to use; modern translations are not, so use your own words.
- **Respect:** real faiths and peoples are portrayed as people, not jokes. Avoid symbols that hate groups have adopted,
  or tell the user about the association first.

Then add the new facts to LORE.md, one line each. Anything shown to players as true is checked against SOURCES.md before each release. Report only conflicts and open questions, not a list of what passed.

## In the factory
Runs inside the feature's issue: write while planning or implementing, keep before the judges. The user's own words about
the world are canon the moment they say them; record them as said.
