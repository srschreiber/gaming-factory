"""Bring an existing asset into the current scene (improve mode).

Args:
  path  .blend | .glb | .gltf | .fbx | .obj | .stl  (required)
For .blend, all objects and actions are appended (the file is not opened).
"""
import os, sys, importlib, bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fx_common as fx
importlib.reload(fx)

args = fx.get_args(globals())
path = args["path"]
ext = os.path.splitext(path)[1].lower()
before = set(bpy.data.objects)

if ext == ".blend":
    with bpy.data.libraries.load(path, link=False) as (src, dst):
        dst.objects = list(src.objects)
        dst.actions = list(src.actions)
    for o in dst.objects:
        if o is not None and o.type not in {"CAMERA", "LIGHT"}:
            bpy.context.scene.collection.objects.link(o)
    for a in dst.actions:
        if a is not None:
            a.use_fake_user = True
elif ext in (".glb", ".gltf"):
    bpy.ops.import_scene.gltf(filepath=path)
elif ext == ".fbx":
    bpy.ops.import_scene.fbx(filepath=path)
elif ext == ".obj":
    (bpy.ops.wm.obj_import if hasattr(bpy.ops.wm, "obj_import") else bpy.ops.import_scene.obj)(filepath=path)
elif ext == ".stl":
    (bpy.ops.wm.stl_import if hasattr(bpy.ops.wm, "stl_import") else bpy.ops.import_mesh.stl)(filepath=path)
else:
    raise RuntimeError(f"unsupported format: {ext}")

for a in bpy.data.actions:
    a.use_fake_user = True
new = [o for o in bpy.data.objects if o not in before]
fx.emit({"ok": True, "imported": [f"{o.name} ({o.type})" for o in new],
         "actions": [a.name for a in bpy.data.actions]})
