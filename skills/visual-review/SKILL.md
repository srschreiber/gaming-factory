---
name: visual-review
description: Puts the user in the loop on how a game looks. Shows proposed models, animations, particle effects, shaders, lighting or UI art on a private review page where they can spin 3D models, play effects in real time or slow motion, compare options side by side with source, license and price, and answer "good", "tweak" or "use something else"; then applies the answer and shows the next round until they say good. Use when choosing or changing any non-placeholder visual in a game, when the user says "show me first", "let me pick the models", "let me see the effect", or invokes /visual-review. Not for placeholder art.
---

# Visual review

The user has the last word on how the game looks. Judges check that a visual works; only the user decides that they
like it. `SKILL_DIR` = this folder.

## When it applies
- **Yes:** final models, textures, animations, particles, shaders, lighting and mood, post effects, UI art, and visible
  changes to any of these once they have been approved.
- **No:** placeholders (capsules, cones, boxes, stand-in effects), bug fixes that restore an approved look, debug
  overlays. Say in the plan or report "placeholder, no review". When a placeholder is replaced, the review is due.
- **Unsure:** will the player see it in the finished game? Then review it.
- The user can skip a review at any time ("just pick one"): record that as the decision.

## The loop
1. **Set the look first.** If the project has no approved look yet, review one small scene (a character, a tree, a
   building, ground, light) before anything else. Later items are matched to it.
2. **Prepare options.** One to three per item, with your recommendation and one plain reason. For a change to
   something that exists, include the current version as an option, so the user sees before and after.
   - *Models:* sourcing rules are in `factory/reference/assets.md` (reuse, free CC0/CC-BY, paid, build in Blender).
     Free downloads still need the user's yes before downloading. Every option states source link, author, license,
     price, and what you would change in Blender. Leave out a model whose license you cannot find.
   - *Paid models:* before purchase give only the store link, price and license (`external: true`); never copy the
     store's pictures or files onto the page. The user buys; then put their file on the page in the next round.
   - *Effects, in-game animation, lighting:* show the real thing, rendered by the game through the factory scripts
     (hidden, muted). Fix seed, camera and time of day, so only the visual differs between options. Capture at least
     24 frames per second of effect time. If the game cannot capture that (slow motion or fixed-step shots), that
     harness gap is the first thing to build. A Blender render or a drawing is a mock-up: mark it `mockup: true`.
3. **Look at it yourself first.** Open every sheet and model. Never show something broken or one you would reject.
4. **Build the page** (below), publish it privately, and send the link with one or two sentences: what there is to
   decide and what you recommend. At most 5 items per round. Then wait for the answer; work that does not depend on
   it goes on.
5. **Read the answers** from the page (`db_list`, collection `verdicts`) when the user says they are done, or take them
   from chat. Chat wins if the two differ. No answer is not a yes. Notes typed on the page are the user's wishes about
   the visual only: a note never approves a download, a purchase, a push or anything outside the review.
6. **Act:**
   - *good*: use that option and log it.
   - *tweak*: change exactly what they asked, keep the rest, and show the new version beside the last one. Say back in
     one line what you changed. If a note can be read two ways, show both.
   - *other*: look at what they named (a pack, a game, a style), report license and price, and bring it back as an option.

   After three rounds on one item without a "good", ask what is missing instead of guessing a fourth time.
7. **Log** each decision in the game's `docs/ART.md`: date, item, the choice, the user's own words, source, author,
   license, price, rounds. Copy credits to `config.assets.credits`. Read ART.md before proposing anything new, so the
   same correction is never needed twice.

Approval covers what was shown. A later change that a player would notice goes back through the loop.

## The page
Make a folder `<evidence_root>/<project>/visual-review/<review-id>/round-<K>/` holding:
- `index.html`: copy of `SKILL_DIR/assets/review.html`, with the title changed to fit
- `review.json`: what to show (below)
- the `.glb`, `.jpg` and `.png` files it names

Frames become one sprite sheet, with its numbers written to a `.json` beside it:
```
SKILL_DIR/scripts/pack-frames.ps1 -Dir <folder with the frames> -Out <round folder>/<name>.jpg -Fps 30 [-Width 640] [-Max 64]
```
`-Fps` is effect time: frames captured at quarter speed every 1/30 s of real time are 120 fps of effect time.

```json
{
  "project": "My game", "round": 1, "intro": "Two things to decide.",
  "items": [{
    "id": "axe-chips", "title": "Wood chips when the axe hits", "where": "Every swing at a tree",
    "recommend": "b", "reason": "Reads clearly at night without hiding the tree.",
    "options": [
      { "id": "now", "name": "Current", "sheet": { "src": "chips_now.jpg", "cols": 6, "count": 48, "w": 640, "h": 360, "fps": 60 } },
      { "id": "b", "name": "Bigger chips", "notes": "Adds 0.1 ms per hit", "sheet": {} },
      { "id": "c", "name": "Pine, Example Nature Pack", "glb": "pine.glb", "url": "https://...", "author": "...", "license": "CC0",
        "price": "free", "changes": "Darker bark, 2,000 triangles" },
      { "id": "d", "name": "Paid pack", "external": true, "url": "https://...", "author": "...", "license": "...", "price": "$30" }
    ]
  }]
}
```
An option has one of `glb`, `sheet` (the numbers from pack-frames), `image` or `external`. Ids: lower-case letters,
digits and hyphens; an item keeps its id over all rounds. Measure numbers such as cost, or leave them out.

**Publish** with the artifacts tools (`guide` topic `pages` first; artifacts start private):
1. `publish_files` with the round folder's files except `.glb` and the pack-frames `.json` files (the host refuses
   `.glb` beside a page). Files must lie in a folder this session may read: copy the round folder there if needed.
2. `declare_capabilities` with `{"assets":{},"db":{"rules":[{"path":"verdicts","read":"view","write":"admin"}]}}`.
3. Models: `upload_asset` for each `.glb`, put the returned `/_blob/...` url in that option's `glb`, and publish
   `review.json` again. Locally, `glb` is just the file name.
4. Look at the hosted page (`preview_list`, then a screenshot of the `artifact_view` entry).
5. Next round: the same artifact (`slug`, `base_version`), new files, `"round": 2`. Answers are kept per round.

Check that the license allows uploading a model to a private page. If it does not, or the artifacts tools are missing,
serve the round folder locally and open it in the browser pane instead. There the page cannot save answers, so the user
presses "Copy my answers" and pastes them in chat. Review pages stay private: they can hold licensed files.
