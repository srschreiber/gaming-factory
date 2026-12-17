"""Deterministic scene inspection: geometry/rig/animation stats + hard gates vs spec.

Args:
  out   path for metrics.json (required)
  spec  path to spec.json (optional; without it only stats + warnings are produced)
"""
import os, sys, json, importlib, bpy, bmesh
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fx_common as fx
importlib.reload(fx)

args = fx.get_args(globals())
spec = {}
if args.get("spec"):
    with open(args["spec"], encoding="utf-8") as f:
        spec = json.load(f)

scene = bpy.context.scene
fx.remove_stage()
dg = bpy.context.evaluated_depsgraph_get()
objs = fx.content_objects(scene)

m = {"blender": bpy.app.version_string, "fps": scene.render.fps,
     "scene_range": [scene.frame_start, scene.frame_end], "objects": [], "meshes": [],
     "armatures": [], "actions": []}

unapplied, mats = [], set()
tot_tris = 0
for o in objs:
    m["objects"].append({"name": o.name, "type": o.type, "parent": o.parent.name if o.parent else None,
                         "location": fx.r(o.location), "scale": fx.r(o.scale), "dimensions": fx.r(o.dimensions)})
    if o.type in fx.GEOM_TYPES and any(abs(s - 1) > 1e-3 for s in o.scale):
        unapplied.append(o.name)
    if o.type != "MESH":
        continue
    bm = bmesh.new()
    bm.from_object(o, dg)
    tris = sum(len(f.verts) - 2 for f in bm.faces)
    tot_tris += tris
    boundary = sum(1 for e in bm.edges if e.is_boundary)
    nonman = sum(1 for e in bm.edges if not e.is_manifold and not e.is_boundary)
    flipped = sum(1 for e in bm.edges if e.is_manifold and not e.is_contiguous)
    info = {"name": o.name, "verts": len(bm.verts), "faces": len(bm.faces), "tris": tris,
            "boundary_edges": boundary, "nonmanifold_edges": nonman, "inconsistent_normal_edges": flipped,
            "loose_verts": sum(1 for v in bm.verts if not v.link_edges),
            "degenerate_faces": sum(1 for f in bm.faces if f.calc_area() < 1e-10),
            "ngons": sum(1 for f in bm.faces if len(f.verts) > 4),
            "uv_layers": len(o.data.uv_layers),
            "materials": [s.material.name for s in o.material_slots if s.material],
            "modifiers": [md.type for md in o.modifiers]}
    bm.free()
    mats.update(info["materials"])
    arm_mods = [md for md in o.modifiers if md.type == "ARMATURE" and md.object]
    if arm_mods:
        deform = {b.name for md in arm_mods for b in md.object.data.bones if b.use_deform}
        gidx = {g.index for g in o.vertex_groups if g.name in deform}
        info["unweighted_verts"] = sum(
            1 for v in o.data.vertices if not any(g.group in gidx and g.weight > 1e-4 for g in v.groups))
        info["skinned_to"] = arm_mods[0].object.name
    elif o.parent and o.parent.type == "ARMATURE" and o.parent_type == "BONE":
        info["rigid_bone"] = o.parent_bone
    m["meshes"].append(info)

for o in objs:
    if o.type == "ARMATURE":
        m["armatures"].append({"name": o.name, "bones": len(o.data.bones),
                               "deform_bones": sum(1 for b in o.data.bones if b.use_deform),
                               "location": fx.r(o.location)})

for a in bpy.data.actions:
    fcs = fx.action_fcurves(a)
    m["actions"].append({"name": a.name, "frame_range": fx.r(a.frame_range, 2), "fcurves": len(fcs),
                         "keyframes": sum(len(fc.keyframe_points) for fc in fcs),
                         "fake_user": a.use_fake_user, "users": a.users})

mn, mx = fx.world_bbox(objs, dg)
m["bbox"] = {"min": fx.r(mn), "max": fx.r(mx), "size": fx.r(mx - mn)} if mn else None
m["totals"] = {"tris": tot_tris, "materials": len(mats), "meshes": len(m["meshes"]),
               "unapplied_scale": unapplied}

# ---------------- gates & warnings ----------------
gates, warns = [], []
def gate(name, ok, detail):
    gates.append({"name": name, "pass": bool(ok), "detail": detail})
def warn(cond, msg):
    if cond:
        warns.append(msg)

gate("has_geometry", mn is not None, f"{len(m['meshes'])} meshes")
b = spec.get("budgets", {})
if "max_tris" in b:
    gate("tri_budget", tot_tris <= b["max_tris"], f"{tot_tris} / {b['max_tris']}")
if "max_materials" in b:
    gate("material_budget", len(mats) <= b["max_materials"], f"{len(mats)} / {b['max_materials']}")
size = spec.get("scale_m", {})
if m["bbox"]:
    for key, axis in (("width", 0), ("depth", 1), ("height", 2)):
        if key in size:
            got, want = m["bbox"]["size"][axis], size[key]
            gate(f"size_{key}", abs(got - want) <= 0.25 * want, f"{got:.3f} m vs {want} m (±25%)")
    h = max(m["bbox"]["size"][2], 0.01)
    warn(abs(m["bbox"]["min"][2]) > max(0.02, 0.02 * h), f"not grounded: bbox min z = {m['bbox']['min'][2]}")
if spec.get("target", "game") == "game":
    gate("scale_applied", not unapplied, f"unapplied: {unapplied}" if unapplied else "ok")
if spec.get("watertight") or spec.get("target") == "print":
    bad = [x["name"] for x in m["meshes"] if x["boundary_edges"] or x["nonmanifold_edges"]]
    gate("watertight", not bad, f"open/non-manifold: {bad}" if bad else "ok")

rig = spec.get("rig", {})
if rig.get("required"):
    gate("has_armature", bool(m["armatures"]), f"{len(m['armatures'])} armatures")
    bound = [x for x in m["meshes"] if "skinned_to" in x or "rigid_bone" in x]
    gate("meshes_bound_to_rig", len(bound) == len(m["meshes"]) and bound,
         f"{len(bound)}/{len(m['meshes'])} meshes skinned or bone-parented")
    unw = {x["name"]: x["unweighted_verts"] for x in m["meshes"] if x.get("unweighted_verts")}
    gate("no_unweighted_verts", not unw, str(unw) if unw else "ok")

loops = {}
cur_frame = scene.frame_current
for an in spec.get("animations", []):
    name = an["name"]
    act = bpy.data.actions.get(name)
    rec = next((x for x in m["actions"] if x["name"] == name), None)
    gate(f"anim_{name}_exists", act is not None and rec and rec["keyframes"] > 0,
         f"{rec['keyframes']} keys" if rec else f"missing; have {[x['name'] for x in m['actions']]}")
    if act is None:
        continue
    if not act.use_fake_user:
        warns.append(f"action '{name}' has no fake user (may be lost on save)")
    if an.get("frames"):
        s, e = an["frames"]
        fs, fe = act.frame_range
        gate(f"anim_{name}_range", abs(fs - s) <= 1 and abs(fe - e) <= 1, f"{fs:g}-{fe:g} vs {s}-{e}")
    if an.get("loop"):
        owner = fx.find_action_owner(scene, act)
        if owner:
            s, e = an.get("frames") or act.frame_range
            d = fx.loop_delta(scene, owner, act, s, e)
            loops[name] = round(d, 6)
            gate(f"anim_{name}_loops", d < 1e-3, f"first/last pose delta {d:.5f} (on {owner.name})")
m["loop_deltas"] = loops
scene.frame_set(cur_frame)

for x in m["meshes"]:
    warn(x["inconsistent_normal_edges"], f"{x['name']}: {x['inconsistent_normal_edges']} edges with inconsistent normals")
    warn(x["degenerate_faces"], f"{x['name']}: {x['degenerate_faces']} degenerate faces")
    warn(x["loose_verts"], f"{x['name']}: {x['loose_verts']} loose verts")
    warn(x["ngons"] and spec.get("target", "game") == "game", f"{x['name']}: {x['ngons']} ngons")
    warn(not x["materials"], f"{x['name']}: no material")
    warn(x["uv_layers"] == 0 and spec.get("target", "game") == "game", f"{x['name']}: no UVs")

m["gates"], m["warnings"] = gates, warns
m["gates_ok"] = all(g["pass"] for g in gates)
fx.write_json(args["out"], m)
fx.emit({"ok": True, "gates_ok": m["gates_ok"], "failed": [g["name"] for g in gates if not g["pass"]],
         "tris": tot_tris, "warnings": len(warns)})
