# spec.json schema

(The `//` comments are for explanation only; the real spec.json must be plain JSON.)

```json
{
  "name": "Lowpoly Fox",
  "slug": "lowpoly-fox",
  "mode": "create",                     // "create" | "improve"
  "brief": "A stylized low-poly fox for a mobile game, orange with white chest and tail tip.",
  "goal": null,                         // improve mode: what the user wants changed
  "source": null,                       // improve mode: original file path or "scene"
  "preserve": [],                       // improve mode: things that must NOT change
  "style": "stylized low-poly, flat colors",
  "target": "game",                     // "game" | "render" | "print"
  "scale_m": { "height": 0.5 },         // rough real-world size; any of height/width/depth
  "budgets": { "max_tris": 3000, "max_materials": 3 },
  "watertight": false,                  // true for "print"
  "rig": { "required": true, "type": "quadruped" },   // "humanoid" | "quadruped" | "simple" | "none"
  "animations": [
    { "name": "idle", "frames": [1, 48], "loop": true,  "description": "breathing, tail sway" },
    { "name": "run",  "frames": [1, 16], "loop": true,  "description": "gallop cycle, stays in place" }
  ],
  "acceptance": [
    "Reads as a fox from the side view: pointed ears, long snout, bushy tail",
    "White chest and tail tip visible in front and back views",
    "Run: all four paws leave the ground at least once; no paw goes below the floor"
  ],
  "pass_score": 7.5,
  "max_iterations": 4
}
```

## Defaults when the brief doesn't say

| field | default |
|---|---|
| target | `game` |
| budgets.max_tris | prop 2k · character 8k · hero 25k · render target: none (omit) |
| budgets.max_materials | 4 |
| rig | `none` unless animations are requested or it's a character |
| animations | characters: `idle` (loop) |
| pass_score | 7.5 (7.0 for quick drafts, 8.5 for hero assets) |
| max_iterations | 4 |

## Writing acceptance criteria

- 3–6 items. Each one must be **checkable in a render** (name the view or animation if it helps).
- Cover identity (does it read as X), the key features from the brief, and for each animation one motion property.
- In improve mode, include the goal as concrete outcomes ("tris ≤ 5000 with silhouette unchanged") and turn `preserve` into criteria the judge can check.
