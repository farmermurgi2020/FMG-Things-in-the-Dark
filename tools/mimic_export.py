# The approved Mimic model (tools/mimic_model.py) out of Blender, for tools/make-mimic-probe-body.js, which adds the skeleton.
# Points stay in the drawings' pixels: x to its left, y down, depth with the front negative.
# Run: blender -b --factory-startup <model.blend> -P tools/mimic_export.py -- <out.json>
import bpy, json, sys
import numpy as np
K, GROUND = 2.35 / 2234, 2200        # as in mimic_model.py
out = {}
for ob in bpy.data.objects:
    if ob.type != "MESH" or not ob.name.startswith("Mimic_"):
        continue
    me = ob.data
    me.calc_loop_triangles()
    uv, cn = me.uv_layers.active.data, me.corner_normals
    seen, verts, tris, home = {}, [], [], []
    for t in me.loop_triangles:
        tri = []
        for li in t.loops:
            v, n, q = me.loops[li].vertex_index, cn[li].vector, uv[li].uv
            key = (v, round(q.x, 5), round(q.y, 5), round(n.x, 2), round(n.y, 2), round(n.z, 2))
            if key not in seen:
                seen[key] = len(verts)
                c = ob.matrix_world @ me.vertices[v].co
                verts.append([round(x, 5) for x in (c.x / K, GROUND - c.z / K, c.y / K, n.x, -n.z, n.y, q.x, 1 - q.y)])
                home.append(v)
            tri.append(seen[key])
        tris.append(tri + [round(x, 3) for x in (t.normal.x, -t.normal.z, t.normal.y)])
    out[ob.name[6:]] = {"v": verts, "f": tris, "home": home}
    print(ob.name, len(verts), "points", len(tris), "triangles")
json.dump(out, open(sys.argv[-1], "w"))
