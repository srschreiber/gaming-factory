"""Empty the current scene without reloading the file (keeps the MCP addon connection alive)."""
import os, sys, importlib, bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fx_common as fx
importlib.reload(fx)

if bpy.context.object and bpy.context.object.mode != "OBJECT":
    bpy.ops.object.mode_set(mode="OBJECT")
fx.remove_stage()
scene = bpy.context.scene
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
for c in list(scene.collection.children_recursive):
    bpy.data.collections.remove(c)
for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.armatures, bpy.data.actions,
             bpy.data.cameras, bpy.data.lights, bpy.data.curves, bpy.data.images, bpy.data.node_groups):
    for d in list(coll):
        d.use_fake_user = False
        if d.users == 0:
            coll.remove(d)
try:
    bpy.ops.outliner.orphans_purge(do_recursive=True)
except Exception:
    pass
scene.frame_start, scene.frame_end = 1, 250
fx.emit({"ok": True, "objects": len(bpy.data.objects)})
