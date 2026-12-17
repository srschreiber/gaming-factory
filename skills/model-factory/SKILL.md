---
name: model-factory
description: 3D asset factory on Blender MCP. Creates new assets OR improves existing ones (.blend/.glb/.fbx/.obj or the open scene). Takes a brief (or a queue of briefs), writes a spec, builds the model in Blender, rigs and animates it, renders turntables and animation contact sheets, runs deterministic checks, has an independent judge score the result, and iterates until it passes, then exports .glb/.blend. Use when the user asks to make, model, rig, animate, or batch-produce 3D assets/characters/props in Blender, or invokes /model-factory.
argument-hint: "<brief> | improve <file|scene> [goal] | queue <file> | resume <slug>"
---

# Model Factory

A build → test → judge → revise loop for 3D assets, driven through the Blender MCP server.
Everything an asset produces lives in `factory/<slug>/` under the current working directory, or under a base folder the caller names (the game factory passes `<evidence_root>/<project>/assets/`, so nothing lands in a game repo by accident). Called from the game factory, the brief also carries the game's conventions (scale, axes, action names); follow them over the defaults here.

```
factory/
  LEDGER.md                 one line per finished asset (slug, iterations, score, verdict)
  <slug>/
    spec.json               the contract the judge grades against
    iterations/NN/
      scene.blend           snapshot of this iteration
      metrics.json          inspect_scene.py output (stats + hard gates)
      renders/              turntable + per-animation frames and contact sheets
      verdict.json          judge output
      changes.md            what the builder changed in this iteration
    final/                  <slug>.glb, <slug>.blend, turntable.png, report.md
```

Scripts are in this skill's `scripts/` folder (use this skill's base directory to make absolute paths).
Reference files: `references/spec-schema.md`, `references/judge-rubric.md`, `references/build-guide.md`, `references/setup.md`.

## 0. Preflight

1. Look for Blender MCP tools (names like `mcp__blender__execute_blender_code`, `mcp__blender__get_scene_info`, `mcp__blender__get_viewport_screenshot`). If they're deferred, load them with ToolSearch (`+blender`).
2. If there are none, or `get_scene_info` fails, stop and walk the user through `references/setup.md`. Don't install anything without asking. (Headless mode in setup.md is a fallback for render/inspect only.)
3. Calling a script: always through `execute_blender_code` with `runpy`, passing args as a dict:
   ```python
   import runpy
   runpy.run_path(r"<SKILL_DIR>/scripts/render_turntable.py",
                  init_globals={"FACTORY_ARGS": {"out_dir": r"<abs path>/renders"}})
   ```
   Each script prints one JSON line with its result. Use absolute paths with forward slashes.
4. Never call `wm.read_homefile` / `wm.open_mainfile` through MCP; it can drop the addon's socket. Use `scripts/clear_scene.py` to start fresh and `save_as_mainfile(copy=True)` to snapshot.

## 1. Intake → spec

Parse `$ARGUMENTS`:
- a brief → one asset
- `queue <file>` → one brief per non-empty line; do them one after another (Blender has one scene, so no parallel builds)
- `resume <slug>` → read `factory/<slug>/` and continue from the last iteration
- `improve <file or "scene"> [goal]` → improve an existing model; see **Improve mode** below

Write `factory/<slug>/spec.json` following `references/spec-schema.md`. Fill sensible defaults rather than interrogating the user; ask at most one round of questions, and only if the brief leaves something open that changes the build (for example: is it rigged? which animations? which poly budget or target?). **Acceptance criteria must be things you can see in a render** ("tail curls upward in side view"), not vibes ("looks cool"). Show the user the spec in 3–6 lines before building, but in queue mode don't wait for an answer.

## 2. Build the model

Follow `references/build-guide.md`. Short version:
- Run `clear_scene.py` first (unless resuming).
- Build procedurally with bpy in **small chunks**: one part per `execute_blender_code` call, and check each result. Name every object and material meaningfully.
- Conventions: meters, Z up, front faces −Y, feet/base at z = 0, origin at the base, scale applied, no stray objects.
- After each major part, take a quick `get_viewport_screenshot` to catch gross errors early (this does not replace judging).
- Optional asset sources (Poly Haven textures/HDRIs, Sketchfab, Hyper3D Rodin): use only if the addon shows them enabled **and** the user is fine with it; record licenses in `changes.md`.

## 3. Rig and animate (if the spec asks for it)

- A segmented/low-poly or hard-surface asset: rigid-parent the parts to bones (`parent_type='BONE'`). It's robust, there are no weight bugs, and it's ideal for robots/toys.
- An organic, continuous mesh: armature + `parent_set(type='ARMATURE_AUTO')`, then check that `unweighted_verts` == 0 in the metrics.
- One action per spec animation, **named exactly as in the spec**, with `use_fake_user = True`. Loops: the last keyframe equals the first keyframe (the gate checks this). Key the whole pose at the extremes; avoid gimbal flips (use quaternions or keep euler changes < 180°).

## 4. Test (deterministic)

Make the iteration dir `factory/<slug>/iterations/NN/` (01, 02, …), then run:
1. `inspect_scene.py` with `{"out": ".../metrics.json", "spec": ".../spec.json"}` → stats, `gates` (must pass) and `warnings`.
2. `render_turntable.py` with `{"out_dir": ".../renders"}` → `turntable_sheet.png` (8 views; tile order in `turntable_manifest.json`).
3. For each spec animation, `render_animation.py` with `{"out_dir": ".../renders", "action": "<name>"}` → `anim_<name>_sheet.png` + `anim_<name>_stats.json` (per-frame ground height and drift).
4. Snapshot: `bpy.ops.wm.save_as_mainfile(filepath=r".../scene.blend", copy=True)`.

If a gate fails for an obvious mechanical reason (scale not applied, action misnamed), fix it and re-run step 4 before judging; the judge's time goes on things only it can assess.

## 5. Judge (independent)

Spawn **one fresh subagent per iteration** as the judge:
- `subagent_type: "model-judge"` if that agent exists; otherwise `general-purpose` with the full text of `references/judge-rubric.md` pasted at the top of the prompt.
- Give it **only**: the paths to spec.json, metrics.json, the contact sheets and the anim stats files. **Never** pass changes.md, your reasoning or earlier verdicts; the judge must not know what you meant to do, only what's there.
- For high-stakes assets (or if the user asks for it), use a panel: 3 judges in parallel; take the median per criterion and the union of `top_fixes`.

Save its JSON as `verdict.json`. Recompute the pass decision yourself; don't trust the judge's `verdict` field:

**PASS** = every gate passes **and** `overall >= spec.pass_score` **and** no criterion score < 5 **and** every acceptance item is `met: true`.

## 6. Revise loop

If it doesn't pass and `iteration < spec.max_iterations`:
- Take the judge's `top_fixes` (at most 3, highest impact first) plus any failed gates, apply them, and write `changes.md` for the next iteration (what was changed and why).
- Go to step 4 with NN+1.
- Watch for regressions: if `overall` drops by more than 1 point compared with the best iteration so far, revert to that iteration's scene.blend (append its objects, or rebuild from its changes) before continuing.

If it hits `max_iterations` without passing, ship the **best-scoring** iteration and say plainly that it did not pass and what's still wrong.

## 7. Ship

From the chosen iteration:
- `export_asset.py` with `{"out_dir": "factory/<slug>/final", "name": "<slug>"}` → `.glb` (all actions) + `.blend`.
- Copy the turntable sheet to `final/turntable.png`.
- Write `final/report.md`: spec summary, a score table per iteration, final gates, remaining issues, and the license notes for any downloaded assets.
- Add a line to `factory/LEDGER.md`: `| slug | iterations | overall | PASS/BEST-EFFORT | date |`.
- Show the user the turntable sheet (and one animation sheet) and the score history. Report honestly; don't round a failure up.

## Improve mode

For a model that already exists: a file (`.blend`, `.glb/.gltf`, `.fbx`, `.obj`, `.stl`) or `scene` (whatever is open in Blender now).

1. **Import without destroying anything.** For a file, run `clear_scene.py`, then `import_asset.py` with `{"path": "<abs path>"}` (for a .blend it appends all objects and actions, without opening the file). For `scene`, first snapshot the untouched scene to `factory/<slug>/original.blend` with `save_as_mainfile(copy=True)`.
2. **Derive the spec from the asset plus the user's goal.** Inspect it (`inspect_scene.py` with no spec, plus a turntable), then write spec.json: the brief describes what the asset *is*, the user's goal ("make it game-ready", "better walk cycle", "more detail on the face") goes in `goal`, and the acceptance criteria encode that goal. Keep anything the user didn't ask to change in `preserve` (for example: "overall silhouette", "existing UVs", "action names").
3. **Baseline = iteration 00.** Test and judge the asset exactly as imported. That is the score to beat; record it in report.md.
4. **Iterate as usual (steps 4–6)**, with two extra rules:
   - Make edits non-destructively where possible: modifiers before applying them, a duplicate before remeshing, new actions as `<name>_v2` until they beat the old one.
   - The judge also checks `preserve`: breaking a preserved property counts as an acceptance failure.
5. **Ship** as usual, and also keep `original.blend` in `final/` so the user can compare. In report.md put the score before → after for each criterion.

Typical improvements the loop handles well: cleaning topology (merging by distance, recalculating normals, fixing non-manifold geometry), decimating to a triangle budget, applying scale/rotation and fixing the origin, adding bevels/detail, reworking materials, fixing weights (unweighted vertices, candy-wrapping), polishing animations (arcs, overlap, contact, seamless loops), adding missing animations to an existing rig.

## Rules

- The judge grades renders, not intentions. If something can't be seen in the renders, add a view (`render_turntable.py` accepts custom `views`) instead of arguing.
- Never edit verdict.json or metrics.json by hand.
- Keep each `execute_blender_code` call short (well under the MCP timeout). Renders default to small sizes for that reason; raise `resolution` only for final/report.
- In queue mode, finish (ship or best-effort) each asset before starting the next, and run `clear_scene.py` between them.
