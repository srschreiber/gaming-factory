# Build guide (Blender via MCP)

## Working style
- One part per `execute_blender_code` call (body, head, legs, …). End each call with a `print()` of what was created so the result is verifiable.
- Make it idempotent: delete an object by name before recreating it, so a step can be re-run.
- Prefer primitives + modifiers (Mirror, Subdivision, Bevel, Solidify, Array) for speed; apply them before rigging/export if the target is `game`.
- Shade smooth + auto smooth (4.1+: `bpy.ops.object.shade_auto_smooth()` / "Smooth by Angle") for organic shapes; flat for low-poly styles.
- Materials: Principled BSDF with base color, roughness and metallic is enough for most styles. Name them `M_<part>`.
- Finish each model pass with: apply scale (`transform_apply(scale=True, rotation=True)`), origin at the base, base at z = 0.

## Typical snippets
```python
import bpy, bmesh
def get_or_new_mat(name, rgba, rough=0.6, metal=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = rgba   # Workbench renders (animation sheets) use this; EEVEE uses the node below
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = rgba
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m

def kill(name):
    o = bpy.data.objects.get(name)
    if o: bpy.data.objects.remove(o, do_unlink=True)
```

Operators that need a selection/context (parent_set, join, transform_apply): first
`bpy.ops.object.select_all(action='DESELECT')`, select the objects, set `bpy.context.view_layer.objects.active`, and make sure you're in OBJECT mode. If an operator complains about context, wrap it in `with bpy.context.temp_override(...)`.

## Rigging
- Create the armature in edit mode via `arm.data.edit_bones.new()`; name the bones `root, hips, spine, chest, neck, head, upper_arm.L …` (use `.L/.R` for mirroring).
- `root` at the origin, everything parented to it. Roll the bones so that local X is the main bend axis.
- Rigid (keeps the part where it is):
  ```python
  mw = child.matrix_world.copy()
  child.parent = arm; child.parent_type = 'BONE'; child.parent_bone = 'forearm.L'
  child.matrix_world = mw
  ```
- Skinned: mesh selected, armature active → `bpy.ops.object.parent_set(type='ARMATURE_AUTO')`. If metrics show `unweighted_verts > 0`, the heat weighting failed: often caused by overlapping/non-manifold mesh parts; fix the mesh (merge by distance) or fall back to `ARMATURE_ENVELOPE` + manual weights.

## Animation
```python
arm = bpy.data.objects["Rig"]
act = bpy.data.actions.new("walk"); act.use_fake_user = True
arm.animation_data_create(); arm.animation_data.action = act
pb = arm.pose.bones["thigh.L"]; pb.rotation_mode = 'XYZ'
for f, ang in [(1, 0.5), (9, -0.5), (17, 0.5)]:
    pb.rotation_euler.x = ang; pb.keyframe_insert("rotation_euler", frame=f)
```
- For cycles: the first key == the last key; set `scene.frame_start/end` to the range.
- In-place locomotion (game target): the root doesn't travel; the hips bob.
- Contact: feet (or base) should touch z ≈ 0 on contact frames; `anim_<name>_stats.json` `min_z` should hover near 0, not go clearly negative.
- Good motion: offset timing between limbs (overlap), ease in/out (Bezier is the default), and secondary motion on tails/ears/antennas.

## Improve-mode toolkit
- Cleanup: `bpy.ops.mesh.remove_doubles(threshold=0.0001)`, `normals_make_consistent(inside=False)`, delete loose geometry, `mesh.fill_holes`.
- Budget: a Decimate modifier (`COLLAPSE`, ratio = budget / current tris); check the silhouette in the turntable afterwards.
- Detail: Bevel modifier on hard edges; Subdivision + Shrinkwrap for smoothing; edge loops at joints for better deformation.
- Animation polish: work on a duplicate action (`act.copy()` → rename to `<name>_v2`); adjust keys via `fcurve.keyframe_points`.
