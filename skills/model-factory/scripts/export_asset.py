"""Export the finished asset.

Args:
  out_dir  (required)   name  (required)
  formats  default ["glb", "blend"]; also "fbx"
"""
import os, sys, importlib, bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fx_common as fx
importlib.reload(fx)

args = fx.get_args(globals())
out = fx.ensure_dir(args["out_dir"])
name = args["name"]
fmts = args.get("formats", ["glb", "blend"])
fx.remove_stage()
for a in bpy.data.actions:
    a.use_fake_user = True
written = []

if bpy.context.object and bpy.context.object.mode != "OBJECT":
    bpy.ops.object.mode_set(mode="OBJECT")
if "glb" in fmts:
    p = os.path.join(out, name + ".glb")
    kw = dict(filepath=p, export_format="GLB", export_apply=True, export_animations=True)
    try:
        bpy.ops.export_scene.gltf(**kw, export_animation_mode="ACTIONS")
    except TypeError:
        bpy.ops.export_scene.gltf(**kw)
    written.append(p)
if "fbx" in fmts:
    p = os.path.join(out, name + ".fbx")
    bpy.ops.export_scene.fbx(filepath=p, apply_scale_options="FBX_SCALE_ALL", bake_anim=True,
                             bake_anim_use_all_actions=True, add_leaf_bones=False)
    written.append(p)
if "blend" in fmts:
    p = os.path.join(out, name + ".blend")
    bpy.ops.wm.save_as_mainfile(filepath=p, copy=True)
    written.append(p)
fx.emit({"ok": True, "files": written})
