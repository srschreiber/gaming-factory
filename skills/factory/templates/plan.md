<!-- factory:plan v1 -->
> **Factory plan** · Plan version: **1** · Status: proposed · Reply in Claude Code with `/factory approve N` or `/factory revise N: …`

## Request
> <the user's words, verbatim>

## Goal
<2–4 sentences: what the player will notice, and why it's worth doing. Tie it to a design pillar.>

## The way (what the player sees and does; comes before any code)
1. <where he meets it> → <first click or key, as shown on screen> → <result he sees>
- He can't, because …: <how the world shows it: movement, effect, sound, colour, icon; words only if nothing else can say it>
- He changes his mind: <how he takes it back>
- Screens touched, and every other screen of their kind: <same design? if not, it moves in this plan>

## His words, one by one
- [ ] "<sentence of the request>" → <what will show it is done>

## Related work
- #<n> <title>: <what it taught us / what this builds on> <!-- from the context sweep; "none found" is fine -->

## Research
- <technique / source URL / why it applies>  <!-- web or docs research; omit if not needed -->

## Changes
| File | Change |
|---|---|
| `src/…` | … |

Assets: <none | briefs below>

## Assets (only if needed)
- **<slug>**: <description, scale, tris budget, rig + exact action names, conventions, where it's loaded>

  | Option | Link | License | Price | Format / tris / rigged | Size | Pick |
  |---|---|---|---|---|---|---|
  | reuse `assets/models/x.glb` | – | CC0 | – | glb / 2k / yes | – | |
  | <name> | <url> | CC0 | free | glb / 3k / yes | 1.2 MB | ✅ download, then `/model-factory improve` (<what changes>) |
  | build | – | own | – | – | – | fallback: `/model-factory <brief>` |

  Approving this plan approves the free downloads marked ✅ above. Paid picks are bought by you, not the factory.

## Sound
<what makes a sound now: event, sound, near or everywhere, variants; "none: nothing new happens" is rare. Music only if the mood changes>

## Visual review
<"none: no visible change" | "none: placeholders only" | one line per item the user will look at: id, what, options to show, how it is captured>

## Risks
- <gameplay, performance, networking/protocol VERSION, saves, other sessions' files, …> → <mitigation>

## Test plan
| Step | Profile / command | Extra env | Looks for |
|---|---|---|---|
| smoke | `smoke` | | no panics, flow markers |
| … | `shots` | `HORSE_MAP=…` | … |

## Acceptance criteria
- **AC1** <measurable: a log line, a number with a threshold, something visible in a named screenshot>
- **AC2** …

## Judge panel
code-reviewer, playtester, <others with one-line reason each>

## Out of scope
- …

## Size
<S / M / L> · <rough iterations expected> · <rough wall time incl. runs>
