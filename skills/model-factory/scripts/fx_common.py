"""Shared helpers for model-factory Blender scripts (runs inside Blender)."""
import bpy, json, sys, os, math
from mathutils import Vector

STAGE = "_factory_stage"
GEOM_TYPES = {"MESH", "CURVE", "SURFACE", "META", "FONT"}


def get_args(g):
    a = g.get("FACTORY_ARGS")
    if a is not None:
        return json.loads(a) if isinstance(a, str) else dict(a)
    if "--" in sys.argv:
        rest = sys.argv[sys.argv.index("--") + 1:]
        if rest:
            s = rest[0]
            if os.path.isfile(s):
                with open(s, encoding="utf-8") as f:
                    return json.load(f)
            return json.loads(s)
    return {}


def ensure_dir(p):
    os.makedirs(p, exist_ok=True)
    return p


def write_json(path, data):
    ensure_dir(os.path.dirname(os.path.abspath(path)))
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)


def emit(data):
    print("FACTORY_RESULT " + json.dumps(data))


def r(v, n=4):
    return [round(x, n) for x in v]


def content_objects(scene):
    st = bpy.data.collections.get(STAGE)
    skip = set(st.all_objects) if st else set()
    # objects used only as bone display shapes (e.g. the glTF importer's "Icosphere") aren't content
    for arm in scene.objects:
        if arm.type == "ARMATURE":
            for pb in arm.pose.bones:
                if pb.custom_shape is not None:
                    skip.add(pb.custom_shape)
    return [o for o in scene.objects if o not in skip and not o.hide_render]


def world_bbox(objs, depsgraph):
    mn = Vector((math.inf,) * 3)
    mx = Vector((-math.inf,) * 3)
    found = False
    for o in objs:
        if o.type not in GEOM_TYPES:
            continue
        oe = o.evaluated_get(depsgraph)
        for c in oe.bound_box:
            w = oe.matrix_world @ Vector(c)
            mn = Vector(map(min, mn, w))
            mx = Vector(map(max, mx, w))
            found = True
    return (mn, mx) if found else (None, None)


def action_fcurves(act):
    try:
        fc = list(act.fcurves)
        if fc:
            return fc
    except AttributeError:
        pass
    out = []
    for layer in getattr(act, "layers", []):
        for strip in layer.strips:
            for bag in getattr(strip, "channelbags", []):
                out.extend(bag.fcurves)
    return out


def assign_action(obj, act):
    ad = obj.animation_data or obj.animation_data_create()
    ad.action = act
    if hasattr(ad, "action_slot") and ad.action_slot is None:
        cands = list(getattr(ad, "action_suitable_slots", [])) or list(getattr(act, "slots", []))
        if cands:
            try:
                ad.action_slot = cands[0]
            except Exception:
                pass


def find_action_owner(scene, act):
    objs = content_objects(scene)
    for o in objs:
        ad = o.animation_data
        if not ad:
            continue
        if ad.action == act:
            return o
        for t in ad.nla_tracks:
            for s in t.strips:
                if s.action == act:
                    return o
    for o in objs:
        if o.type == "ARMATURE":
            return o
    for o in objs:
        if o.animation_data:
            return o
    return None


def pose_snapshot(obj):
    if obj.type == "ARMATURE":
        return {pb.name: [v for row in pb.matrix for v in row] for pb in obj.pose.bones}
    return {"__obj__": [v for row in obj.matrix_world for v in row]}


def loop_delta(scene, obj, act, start, end):
    """Max abs difference in pose matrices between frame start and end with act assigned."""
    ad = obj.animation_data or obj.animation_data_create()
    old = ad.action
    assign_action(obj, act)
    scene.frame_set(int(start))
    a = pose_snapshot(obj)
    scene.frame_set(int(end))
    b = pose_snapshot(obj)
    ad.action = old
    d = 0.0
    for k in a:
        if k in b:
            d = max(d, max(abs(x - y) for x, y in zip(a[k], b[k])))
    return d


def engine_id(pref):
    items = [i.identifier for i in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    p = (pref or "").upper()
    if p.startswith("EEVEE"):
        for c in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
            if c in items:
                return c
    if p == "CYCLES" and "CYCLES" in items:
        return "CYCLES"
    return "BLENDER_WORKBENCH"


class RenderState:
    """Save/restore the scene settings that the factory's renders touch."""

    def __init__(self, scene):
        self.s = scene
        r_ = scene.render
        sh = scene.display.shading
        self.v = dict(engine=r_.engine, rx=r_.resolution_x, ry=r_.resolution_y,
                      pct=r_.resolution_percentage, fp=r_.filepath,
                      fmt=r_.image_settings.file_format, transp=r_.film_transparent,
                      cam=scene.camera, frame=scene.frame_current, world=scene.world,
                      light=sh.light, ctype=sh.color_type, shadows=sh.show_shadows)

    def restore(self):
        s, v = self.s, self.v
        r_ = s.render
        r_.engine = v["engine"]; r_.resolution_x = v["rx"]; r_.resolution_y = v["ry"]
        r_.resolution_percentage = v["pct"]; r_.filepath = v["fp"]
        r_.image_settings.file_format = v["fmt"]; r_.film_transparent = v["transp"]
        s.camera = v["cam"]; s.world = v["world"]
        sh = s.display.shading
        sh.light = v["light"]; sh.color_type = v["ctype"]; sh.show_shadows = v["shadows"]
        s.frame_set(v["frame"])


def remove_stage():
    col = bpy.data.collections.get(STAGE)
    if col:
        for o in list(col.all_objects):
            data = o.data
            bpy.data.objects.remove(o, do_unlink=True)
            if data is None or data.users:
                continue
            if isinstance(data, bpy.types.Camera):
                bpy.data.cameras.remove(data)
            elif isinstance(data, bpy.types.Light):
                bpy.data.lights.remove(data)
            elif isinstance(data, bpy.types.Mesh):
                bpy.data.meshes.remove(data)
        bpy.data.collections.remove(col)
    for name in ("_fx_world",):
        w = bpy.data.worlds.get(name)
        if w and w.users == 0:
            bpy.data.worlds.remove(w)
    m = bpy.data.materials.get("_fx_floor_mat")
    if m and m.users == 0:
        bpy.data.materials.remove(m)


def build_stage(scene, center, radius, floor_z=0.0, lens=50.0):
    remove_stage()
    col = bpy.data.collections.new(STAGE)
    scene.collection.children.link(col)

    tgt = bpy.data.objects.new("_fx_target", None)
    tgt.location = center
    col.objects.link(tgt)

    cd = bpy.data.cameras.new("_fx_cam")
    cd.lens = lens
    cd.clip_start = max(radius * 0.01, 0.001)
    cd.clip_end = max(radius * 100, 100)
    cam = bpy.data.objects.new("_fx_cam", cd)
    col.objects.link(cam)
    tc = cam.constraints.new("TRACK_TO")
    tc.target = tgt
    tc.track_axis = "TRACK_NEGATIVE_Z"
    tc.up_axis = "UP_Y"
    scene.camera = cam

    for name, az, el, energy in (("key", -40, 45, 3.5), ("fill", 50, 25, 1.2), ("rim", 160, 35, 2.5)):
        ld = bpy.data.lights.new("_fx_" + name, "SUN")
        ld.energy = energy
        lo = bpy.data.objects.new("_fx_" + name, ld)
        d = direction(az, el)  # from target toward light
        lo.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
        col.objects.link(lo)

    s = radius * 6
    me = bpy.data.meshes.new("_fx_floor")
    me.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
    fl = bpy.data.objects.new("_fx_floor", me)
    fl.location = (center.x, center.y, floor_z)
    mat = bpy.data.materials.get("_fx_floor_mat") or bpy.data.materials.new("_fx_floor_mat")
    mat.diffuse_color = (0.42, 0.42, 0.44, 1)
    try:
        mat.use_nodes = True
        b = mat.node_tree.nodes.get("Principled BSDF")
        if b:
            b.inputs["Base Color"].default_value = (0.42, 0.42, 0.44, 1)
            b.inputs["Roughness"].default_value = 0.9
    except Exception:
        pass
    me.materials.append(mat)
    col.objects.link(fl)

    w = bpy.data.worlds.get("_fx_world") or bpy.data.worlds.new("_fx_world")
    w.color = (0.55, 0.57, 0.6)
    try:
        if w.use_nodes or getattr(w, "node_tree", None):
            bg = w.node_tree.nodes.get("Background")
            if bg:
                bg.inputs[0].default_value = (0.55, 0.57, 0.6, 1)
                bg.inputs[1].default_value = 0.6
    except Exception:
        pass
    scene.world = w
    return cam, tgt


def direction(az_deg, el_deg):
    """Unit vector from target toward viewer. az 0 = front (-Y), 90 = +X side."""
    az, el = math.radians(az_deg), math.radians(el_deg)
    return Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))


def frame_distance(cam, radius, margin=1.15):
    fov = cam.data.angle
    return radius / math.sin(fov / 2) * margin


def setup_render(scene, engine, res):
    r_ = scene.render
    r_.engine = engine_id(engine)
    r_.resolution_x = r_.resolution_y = int(res)
    r_.resolution_percentage = 100
    r_.image_settings.file_format = "PNG"
    r_.film_transparent = False
    sh = scene.display.shading
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_shadows = True
    if r_.engine.startswith("BLENDER_EEVEE"):
        try:
            scene.eevee.taa_render_samples = 16
        except Exception:
            pass
    if r_.engine == "CYCLES":
        scene.cycles.samples = 32


def render_to(scene, path):
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def contact_sheet(paths, out_path, cols=4, gap=4):
    import numpy as np
    tiles = []
    for p in paths:
        im = bpy.data.images.load(p, check_existing=False)
        w, h = im.size
        px = np.empty(w * h * 4, dtype=np.float32)
        im.pixels.foreach_get(px)
        tiles.append(px.reshape(h, w, 4))
        bpy.data.images.remove(im)
    if not tiles:
        return None
    h, w = tiles[0].shape[:2]
    n = len(tiles)
    cols = min(cols, n)
    rows = math.ceil(n / cols)
    W, H = cols * w + (cols - 1) * gap, rows * h + (rows - 1) * gap
    sheet = np.zeros((H, W, 4), np.float32)
    sheet[..., 3] = 1.0
    sheet[..., :3] = 0.08
    for i, t in enumerate(tiles):
        rr, cc = divmod(i, cols)
        y0 = (rows - 1 - rr) * (h + gap)  # pixel rows are bottom-up
        x0 = cc * (w + gap)
        sheet[y0:y0 + h, x0:x0 + w] = t
    out = bpy.data.images.new("_fx_sheet", W, H, alpha=True)
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = out_path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    return out_path
