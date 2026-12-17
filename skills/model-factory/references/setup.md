# Setup: Blender + Blender MCP (Windows)

1. **Blender 4.2+** (tested target 4.2–5.x): https://www.blender.org/download/
2. **uv** (runs the MCP server):
   ```powershell
   powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"
   ```
3. **The Blender addon**: download `addon.py` from https://github.com/ahujasid/blender-mcp →
   Blender › Edit › Preferences › Add-ons › Install from disk… › choose addon.py › enable "Interface: Blender MCP".
4. In Blender, press N in the 3D viewport › the **BlenderMCP** tab › **Connect to MCP server**.
   (Optional toggles there: Poly Haven, Sketchfab, Hyper3D Rodin.)
5. Register the MCP server with Claude Code:
   ```powershell
   claude mcp add blender --scope user -- uvx blender-mcp
   ```
6. Restart the Claude session, then check: `get_scene_info` should return the default scene.

Only one MCP client should talk to the addon at a time (close Cursor/Claude Desktop sessions that use it).

## Headless fallback (render + inspect only)

If MCP isn't available but Blender is installed, the test scripts also run headless against a saved .blend:
```powershell
& "C:\Program Files\Blender Foundation\Blender 4.2\blender.exe" -b scene.blend --python scripts/render_turntable.py -- '{"out_dir":"C:/path/renders"}'
```
The last argument can also be the path to a .json file with the args.
