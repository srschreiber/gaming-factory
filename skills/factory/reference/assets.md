# 3D assets: the model-factory stage

The game factory ships with its own 3D asset factory: the `model-factory` skill (Blender over the Blender MCP server)
and its `model-judge` agent, both installed by `install.ps1`. It builds a spec, models, rigs and animates in Blender,
renders turntables and animation sheets, runs deterministic gates, has an independent judge score it, iterates, and
exports `.glb`. Setup for Blender + MCP: `~/.claude/skills/model-factory/references/setup.md`.

## When
The plan's **Assets** section lists briefs. Each brief: slug, one-paragraph description, style refs (existing project
models), scale (real metres), budget (tris), rig/animations needed (exact action names the code will play), pivot/forward
conventions the game expects (`config.assets.conventions`), and where it will be loaded from. Also say whether it is a new
asset (`/model-factory <brief>`) or an improvement of an existing file (`/model-factory improve <path> <goal>`).

## Source first, then build (decided in the plan)
For every asset the architect checks, in order:
1. **Already in the project** (`config.assets.import_dir`): reuse or recolour it (HORSE recolours one horse for all breeds).
2. **Free download** with a license the game can ship: CC0 first (Poly Pizza, Quaternius, Kenney, Poly Haven), then CC-BY
   (credit required; Sketchfab "downloadable" filter, OpenGameArt). Avoid NC/ND and "editorial" licenses for a commercial game.
3. **Paid** (Sketchfab store, CGTrader, Fab, TurboSquid, itch.io asset packs) when it saves real time or quality.
4. **Build from scratch** in Blender with `/model-factory <brief>`.
Then adapt whatever was sourced with `/model-factory improve <file> <goal>`: the game's scale, axes and pivot, a poly budget,
style/palette, a rig and the exact action names the code plays. The model judge grades the adapted result, not the original.

The plan's Assets section lists 1–3 candidates per asset as a table: name, link, license, price, format, tris, rigged/animated,
file size, and a recommendation (reuse / download / buy / build) with a one-line reason. Search the web for candidates;
never put private details in queries.

**The user picks the look.** Non-placeholder models go through the `visual-review` skill before they enter the game: a page
where the user turns each candidate, sees source, license and price, and says good, tweak, or names another pack.

**Rules for sourcing**
- **Downloads need the user's yes.** Approving a plan approves exactly the free downloads it lists (file, source, size).
  Anything not listed is asked for in chat first.
- **Purchases: the user buys.** Never pay, enter payment details or log in to a store. Show the item, store and total
  price and let the user complete the purchase, then ask them where they saved the file.
- **Untrusted files.** Put each download in its own new folder `<evidence_root>/<project>/assets/downloads/<slug>/`.
  Prefer `.glb/.gltf/.fbx/.obj`. Don't open a downloaded `.blend` unless Blender's *Auto Run Python Scripts* is off
  (Preferences › Save & Load); import it with `import_asset.py` (append, no file open). Never run scripts that come with an asset pack.
- **Licenses.** Record source URL, author, license and price for every asset in `config.assets.credits`, and on the issue.
  A license that forbids redistributing source files (most paid assets) means the raw file must not go in a **public**
  repo: check `gh repo view <repo> --json visibility` and, if public, ask the user where to keep it (a git-ignored folder,
  a private asset repo) before committing anything.
- Never strip watermarks, credits or license files, and never use a model whose license you can't find.

## Where it runs (pick the first that applies)
1. **A dedicated asset session** (preferred: Blender work is long and the MCP addon talks to one client at a time).
   If `config.assets.model_factory_session` names a live session (check with `mcp__ccd_session_mgmt__list_sessions` /
   `get_session`), send it the briefs with `SendMessage` (`to`: `local_<id>`). Otherwise, with the user's yes, start one
   with `start_session` whose brief is "run /model-factory on these briefs" (see the message text below).
2. **Inline**, when this session has the Blender MCP tools loaded and the user prefers it: invoke the `model-factory`
   skill yourself, one brief at a time, with base folder `<evidence_root>/<project>/assets/`.
3. **Blender isn't set up:** tell the user, point to setup.md, keep placeholders, and note it on the issue.

**Ask the user before the first contact with another session per conversation** ("Send asset brief(s) <slugs> to the
model-factory session?").

## Message to the asset session
Write each brief to `<evidence_root>/<project>/assets/briefs/<slug>.md`, then send ONE message:
```
Asset request from the game factory (<repo>#<N>). Please run /model-factory for each brief below, one after another,
with base folder <evidence_root>/<project>/assets/. Briefs: <absolute paths>. Follow the conventions in each brief.
When each passes your judge (or hits max iterations), reply with: slug, absolute .glb path, overall score, PASS or
BEST-EFFORT, tri count, action names.
```

## Consuming the result
- The reply is that session's report, not proof: check the .glb exists and the turntable sheet looks right before using it.
- Copy it into the worktree at `config.assets.import_dir/<slug>.glb`; add the credit line (`config.assets.credits`); wire it in.
- Keep placeholders working until the .glb arrives, so code work never waits on art.
- The visual judge reviews it **in game** (shots profile). Asset-level blocking items (scale, pivot, look, animation) go
  back to the asset session in ONE follow-up message quoting the judge, as `/model-factory improve <glb> <fixes>`.
- Record on the issue: slug, score, PASS/BEST-EFFORT, file, so later plans can reuse it.

Never send the asset session anything but briefs and judge findings: no tokens, credentials or private data.
