"""Run in Blender 4.3 with Autumn-V4.blend loaded, from the repo root."""
import bpy as b
import numpy as np
import json, struct, gzip
from collections import defaultdict

scene = b.context.scene
scene.frame_set(1)
groups = defaultdict(list)
for a in list(scene.objects):
    if a.type != 'MESH' or a.users_collection[0].name[:2] not in ('01','02','03','04','07','13'):
        continue
    name = a.name.split(' • ')[-1]
    if name.startswith('Autumn'):
        continue
    group = a.parent.name if a.parent else 'Body'
    if name.startswith('Closed eye'):
        group = 'Closed'
    if name.startswith('Pupil'):
        group = 'Pupils'
    groups[group].append(a)
    if a.data.shape_keys:
        a.shape_key_clear()
    for mod in a.modifiers:
        if mod.type == 'SUBSURF':
            mod.levels = 1
    target = 8200 if name == 'Pumpkin' else 4300 if name == 'Cheeks' else 2400 if name=='Hood' else 420 if group=='Curious' else 190
    if name.startswith('Vein'):
        target = 60
    m = a.modifiers.new('Desktop LOD','DECIMATE')
    m.ratio = min(1, target / max(1,sum(len(p.vertices)-2 for p in a.data.polygons)))
dg=b.context.evaluated_depsgraph_get()
buf=bytearray()
doc=dict(asset={'version':'2.0'}, scene=0, scenes=[dict(nodes=[])], nodes=[], meshes=[], bufferViews=[], accessors=[])
def access(a,code,kind):
    while len(buf)%4: buf.append(0)
    doc['bufferViews'].append(dict(buffer=0,byteOffset=len(buf),byteLength=a.nbytes))
    buf.extend(a.tobytes())
    entry=dict(bufferView=len(doc['bufferViews'])-1,componentType=code,count=len(a),type=kind)
    if code==5126:
        entry.update(min=a.min(0).tolist(),max=a.max(0).tolist())
    elif code==5121:
        entry.update(normalized=True)
    doc['accessors'].append(entry)
    return len(doc['accessors'])-1
for name, objects in groups.items():
    verts,colors,indices=[],[],[]
    count=0
    for ob in objects:
        ev=ob.evaluated_get(dg)
        mesh=ev.to_mesh()
        mesh.transform(ev.matrix_world)
        mesh.calc_loop_triangles()
        coords=np.empty(len(mesh.vertices)*3,'f')
        mesh.vertices.foreach_get('co',coords)
        coords=coords.reshape(-1,3)[:,[0,2,1]]
        coords[:,2]*=-1
        verts.append(coords.round(3))
        attr=mesh.color_attributes['Daylight']
        color=np.empty(len(mesh.vertices)*4,'f')
        attr.data.foreach_get('color',color)
        colors.append((color.reshape(-1,4).clip(0,1)*255).round())
        faces=np.empty(len(mesh.loop_triangles)*3,'i')
        mesh.loop_triangles.foreach_get('vertices',faces)
        indices.append(faces+count)
        count+=len(mesh.vertices)
        ev.to_mesh_clear()
    assert count<65536
    attrs=dict(POSITION=access(np.vstack(verts),5126,'VEC3'),COLOR_0=access(np.vstack(colors).astype('u1'),5121,'VEC4'))
    prim=dict(attributes=attrs,indices=access(np.concatenate(indices).astype('<u2'),5123,'SCALAR'))
    idx=len(doc['nodes'])
    doc['nodes'].append(dict(name=name.replace(' ',''),mesh=idx))
    doc['scenes'][0]['nodes'].append(idx)
    doc['meshes'].append(dict(primitives=[prim]))
    print(name,count)
while len(buf)%4: buf.append(0)
doc['buffers']=[dict(byteLength=len(buf))]
def chunk(tag,data):
    return struct.pack('<I4s',len(data),tag)+data
js=json.dumps(doc,separators=(',',':')).encode()
payload=chunk(b'JSON',js+b' '*(-len(js)%4))+chunk(b'BIN\0',buf)
with open('cat.glb.gz','wb') as f:
    f.write(gzip.compress(struct.pack('<4sII',b'glTF',2,len(payload)+12)+payload,mtime=0))
