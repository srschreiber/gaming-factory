"""Render a turntable of the scene content + a contact sheet.

Args (FACTORY_ARGS dict or `-- '<json>'`):
  out_dir     (required) folder for PNGs
  views       list of [azimuth_deg, elevation_deg]; default 8 around at 15 deg (0 = front, -Y)
  resolution  px, default 512
  engine      "EEVEE" (default) | "WORKBENCH" | "CYCLES"
  frame       frame to render at (default: current)
  prefix      default "turntable"
  cols        contact sheet columns, default 4
"""
import os, sys, importlib, bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fx_common as fx
importlib.reload(fx)

args = fx.get_args(globals())
out_dir = fx.ensure_dir(args["out_dir"])
views = args.get("views") or [[a, 15] for a in range(0, 360, 45)]
res = args.get("resolution", 512)
prefix = args.get("prefix", "turntable")
scene = bpy.context.scene
state = fx.RenderState(scene)
files = []
try:
    if "frame" in args:
        scene.frame_set(int(args["frame"]))
    dg = bpy.context.evaluated_depsgraph_get()
    mn, mx = fx.world_bbox(fx.content_objects(scene), dg)
    if mn is None:
        raise RuntimeError("no renderable geometry in scene")
    center = (mn + mx) / 2
    radius = max((mx - mn).length / 2, 1e-3)
    cam, _ = fx.build_stage(scene, center, radius, floor_z=0.0)
    fx.setup_render(scene, args.get("engine", "EEVEE"), res)
    dist = fx.frame_distance(cam, radius)
    for i, (az, el) in enumerate(views):
        cam.location = center + fx.direction(az, el) * dist
        p = os.path.join(out_dir, f"{prefix}_{i:02d}.png")
        fx.render_to(scene, p)
        files.append({"file": p, "tile": i, "azimuth": az, "elevation": el})
    sheet = fx.contact_sheet([f["file"] for f in files],
                             os.path.join(out_dir, f"{prefix}_sheet.png"), args.get("cols", 4))
    manifest = {"sheet": sheet, "views": files, "bbox_min": fx.r(mn), "bbox_max": fx.r(mx),
                "engine": scene.render.engine}
    fx.write_json(os.path.join(out_dir, f"{prefix}_manifest.json"), manifest)
    fx.emit({"ok": True, "sheet": sheet, "count": len(files)})
finally:
    fx.remove_stage()
    state.restore()
