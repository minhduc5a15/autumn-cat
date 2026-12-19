"""Blender 4.3: blender -b --factory-startup -P tools/rig.py"""
import bpy as b
import gzip
import math
import tempfile
from pathlib import Path

b.ops.wm.read_factory_settings(use_empty=True)
scene = b.context.scene
arm = b.data.armatures.new("Paws")
rig = b.data.objects.new("Paws", arm)
scene.collection.objects.link(rig)
b.context.view_layer.objects.active = rig
rig.show_in_front = True
b.ops.object.mode_set(mode="EDIT")

def bone(name, x, y, depth, parent=None):
    item = arm.edit_bones.new(name)
    item.head = (x, -depth, y)
    item.tail = (x, -depth, y - .5)
    item.parent = parent
    return item

root = bone("Root", 0, 0, 0)
legs = [("FrontL", -1, True), ("FrontR", 1, True),
        ("BackL", -1, False), ("BackR", 1, False)]
for label, sign, front in legs:
    x = sign * (.91 if front else 1.85)
    d = 1.58 if front else .81
    upper = bone(label, x, 2.34 if front else 1.78, d, root)
    bone(label + "Paw", x, .81, d, upper)
b.ops.object.mode_set(mode="OBJECT")

verts, faces, weights, ink = [], [], [], []
def smooth(a, b, y):
    t = min(1., max(0., (y-a)/(b-a)))
    return t*t*(3-2*t)

def loft(rows, leg=None, front=False):
    # Each profile gives height, lateral center, depth, width and thickness.
    # Repeated corner cutting rounds the silhouette without a live modifier.
    for _ in range(2):
        rows = [rows[0]] + [tuple(u*(1-t)+v*t for u,v in zip(a,b_))
            for a,b_ in zip(rows,rows[1:]) for t in (.25,.75)] + [rows[-1]]
    sides = 24
    for shell in [False, True]:
        start = len(verts)
        for j,(y,x,d,w,h) in enumerate(rows):
            for k in range(sides):
                t = math.tau*k/sides
                pad = .048 if shell else 0.
                verts.append((x+(w+pad)*math.cos(t), -d+(h+pad)*math.sin(t),
                              y + pad*(2*j/(len(rows)-1)-1)))
                ink.append(shell)
                if leg:
                    fixed = smooth(1.55, 2.65, y) if front else smooth(1.1,2.1,y)
                    paw = 1-smooth(.56,1.23,y)
                    weights.append({"Root":fixed, leg:1-fixed-paw, leg+"Paw":paw})
                else:
                    weights.append({"Root":1})
                if j:
                    i = start+j*sides+k
                    n = start+j*sides+(k+1)%sides
                    f = (i-sides,n-sides,n,i)
                    faces.append(f[::-1] if shell else f)
        for off, reverse in [(0,True),((len(rows)-1)*sides,False)]:
            cap = tuple(range(start+off,start+off+sides))
            faces.append(cap[::-1] if reverse != shell else cap)

loft([(.26,0,0,.2,.2),(.32,0,0,1.3,1.05),(.84,0,0,2.14,1.55),
      (1.85,0,0,2.36,1.75),(2.94,0,0,2.07,1.45),(3.74,0,0,1,.7),(3.82,0,0,.1,.1)])
for name,s,front in legs:
    if front:
        profile=[(-.075,.85,1.86,.36,.43),(-.01,.85,1.86,.64,.66),
            (.32,.85,1.86,.73,.79),(.58,.85,1.8,.67,.75),(.8,.88,1.65,.59,.61),
            (1.53,1.09,1.45,.71,.7),(2.32,1.24,1,.92,.86),(2.96,1.31,.7,.56,.58),
            (3.08,1.36,.5,.1,.1)]
    else:
        profile=[(-.02,1.86,.8,.31,.28),(.04,1.86,.8,.54,.49),
            (.38,1.86,.8,.58,.7),(.56,1.86,.63,.5,.66),(.71,1.88,.13,.67,1.05),
            (1.35,1.85,-.05,.99,1.23),(2.02,1.76,-.1,.86,1.07),(2.52,1.59,0,.46,.53),
            (2.61,1.55,0,.1,.1)]
    loft([(y,x*s,d,w,h) for y,x,d,w,h in profile],name,front)

mesh = b.data.meshes.new("Body")
mesh.from_pydata(verts, [], faces)
mesh.update()
obj = b.data.objects.new("Body",mesh)
scene.collection.objects.link(obj)
attr = mesh.color_attributes.new(name="Coat",type="BYTE_COLOR",domain="POINT")
for i, dark in enumerate(ink):
    attr.data[i].color = (.016,.004,.019,1) if dark else (1,.43,.09,1)
mesh.color_attributes.active_color = attr
groups = {item.name:obj.vertex_groups.new(name=item.name) for item in arm.bones}
for i, ws in enumerate(weights):
    for label, w in ws.items():
        if w > 0:
            groups[label].add([i],w,"REPLACE")
obj.parent = rig
obj.modifiers.new("Paw skin","ARMATURE").object = rig
with tempfile.TemporaryDirectory() as tmp:
    path=Path(tmp)/"paws.glb"
    b.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_animations=False,
        export_normals=False, export_vertex_color="ACTIVE", export_materials="NONE")
    Path("paws.glb.gz").write_bytes(gzip.compress(path.read_bytes(),mtime=0))
