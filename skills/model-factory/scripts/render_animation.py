"""Render sampled frames of an animation from a fixed camera + contact sheet + per-frame stats.

Args:
  out_dir     (required)
  action      action name to play (assigned temporarily to its owner / first armature);
              omit to play the scene as is
  target      object name to assign the action to (optional)
  frames      number of evenly spaced samples (default 12) or an explicit list of frames
  range       [start, end] override (default: action.frame_range, else scene range)
  azimuth     default 35   elevation  default 12
  resolution  default 384  engine  default "WORKBENCH" (fast; use EEVEE for material checks)
  cols        default 4
Outputs: anim_<name>_NN.png, anim_<name>_sheet.png, anim_<name>_stats.json
"""
import os, sys, importlib, bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fx_common as fx
importlib.reload(fx)

args = fx.get_args(globals())
out_dir = fx.ensure_dir(args["out_dir"])
scene = bpy.context.scene
state = fx.RenderState(scene)
act_name = args.get("action")
owner, old_action = None, None
tag = act_name or "scene"
try:
    act = None
    if act_name:
        act = bpy.data.actions.get(act_name)
        if act is None:
            raise RuntimeError(f"action '{act_name}' not found; have: {[a.name for a in bpy.data.actions]}")
        owner = bpy.data.objects.get(args["target"]) if args.get("target") else fx.find_action_owner(scene, act)
        if owner is None:
            raise RuntimeError("no object to play the action on")
        old_action = owner.animation_data.action if owner.animation_data else None
        fx.assign_action(owner, act)

    if args.get("range"):
        start, end = args["range"]
    elif act is not None:
        start, end = act.frame_range
    else:
        start, end = scene.frame_start, scene.frame_end
    start, end = int(round(start)), int(round(end))

    fr = args.get("frames", 12)
    if isinstance(fr, list):
        frames = [int(f) for f in fr]
    else:
        n = max(2, int(fr))
        frames = sorted({int(round(start + (end - start) * i / (n - 1))) for i in range(n)})

    # pass 1: per-frame stats + union bbox for fixed framing
    objs = fx.content_objects(scene)
    stats, umin, umax = [], None, None
    for f in frames:
        scene.frame_set(f)
        dg = bpy.context.evaluated_depsgraph_get()
        mn, mx = fx.world_bbox(objs, dg)
        if mn is None:
            raise RuntimeError("no renderable geometry")
        stats.append({"frame": f, "min_z": round(mn.z, 4), "center": fx.r((mn + mx) / 2),
                      "size": fx.r(mx - mn)})
        umin = mn if umin is None else fx.Vector(map(min, umin, mn))
        umax = mx if umax is None else fx.Vector(map(max, umax, mx))

    center = (umin + umax) / 2
    radius = max((umax - umin).length / 2, 1e-3)
    cam, _ = fx.build_stage(scene, center, radius, floor_z=0.0)
    fx.setup_render(scene, args.get("engine", "WORKBENCH"), args.get("resolution", 384))
    cam.location = center + fx.direction(args.get("azimuth", 35), args.get("elevation", 12)) * fx.frame_distance(cam, radius)

    files = []
    for i, f in enumerate(frames):
        scene.frame_set(f)
        p = os.path.join(out_dir, f"anim_{tag}_{i:02d}.png")
        fx.render_to(scene, p)
        files.append({"file": p, "tile": i, "frame": f})
    sheet = fx.contact_sheet([x["file"] for x in files],
                             os.path.join(out_dir, f"anim_{tag}_sheet.png"), args.get("cols", 4))

    zs = [s["min_z"] for s in stats]
    c0 = stats[0]["center"]
    drift = max(((s["center"][0] - c0[0]) ** 2 + (s["center"][1] - c0[1]) ** 2) ** 0.5 for s in stats)
    summary = {"action": act_name, "range": [start, end], "frames": files, "per_frame": stats,
               "min_z_lowest": min(zs), "min_z_highest": max(zs),
               "max_horizontal_drift": round(drift, 4), "sheet": sheet}
    fx.write_json(os.path.join(out_dir, f"anim_{tag}_stats.json"), summary)
    fx.emit({"ok": True, "sheet": sheet, "frames": len(files),
             "min_z_lowest": min(zs), "max_horizontal_drift": round(drift, 4)})
finally:
    if owner is not None and owner.animation_data:
        owner.animation_data.action = old_action
    fx.remove_stage()
    state.restore()
