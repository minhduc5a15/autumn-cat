"""blender -b /path/Autumn-Cat-V7.blend -P tools/clips.py

Read local transforms and morphs from the marked Blender timeline.
Produce the complete character GLB plus a tiny motion-only GLB for Godot.
"""
import bpy
from mathutils import Matrix
from pathlib import Path
import struct
import json
import gzip
import math
import tempfile

scene = bpy.context.scene
objects = scene.objects
rig = objects["Paws"]
axes = Matrix.Rotation(-math.pi / 2, 4, "X")
names = ["AutumnCat", "Torso", "Head pivot", "Flutter0", "Flutter1", "Open eyes", "Closed"]
bones = [p.name for p in rig.pose.bones if p.name != "Root"]
markers = sorted(scene.timeline_markers, key=lambda m: m.frame)
assert {m.name for m in markers} == {"Idle","Walk","Run","Dance","Sleep","Stretch","Jump","Kneading"}

def chunk(kind, data):
    return struct.pack("<I4s", len(data), kind) + data

class GLB:
    def __init__(self, data=None):
        if data:
            end = 20 + struct.unpack_from("<I", data, 12)[0]
            self.doc = json.loads(data[20:end])
            self.buf = bytearray(data[end+8:])
        else:
            nodes = [{"name": n.replace(" ", "")} for n in names+bones+["Chest","Squish","Tail"]]
            self.doc = dict(asset={"version":"2.0"}, scene=0, scenes=[{"nodes":list(range(len(nodes)))}],
                            nodes=nodes, bufferViews=[], accessors=[])
            self.buf = bytearray()
        self.ids = {n.get("name"): i for i,n in enumerate(self.doc["nodes"])}
        self.doc["animations"] = []

    def array(self, values, width):
        flat = [round(x,6) for row in values for x in row]
        block = struct.pack("<%df" % len(flat), *flat)
        views = self.doc["bufferViews"]
        views.append(dict(buffer=0,byteOffset=len(self.buf),byteLength=len(block)))
        self.buf.extend(block)
        entry = dict(bufferView=len(views)-1,componentType=5126,count=len(flat)//width,
                     type="SCALAR" if width==1 else "VEC%d"%width)
        if width==1:
            entry.update(min=[min(flat)],max=[max(flat)])
        self.doc["accessors"].append(entry)
        return len(self.doc["accessors"])-1

    def add(self, name, samples, compact):
        clip = dict(name=name,channels=[],samplers=[])
        self.doc["animations"].append(clip)
        times = self.array([(i*scene.render.fps_base/scene.render.fps,) for i in range(len(samples))],1)
        for node,path in samples[0]:
            if compact and path=="weights":
                continue
            if not compact and node in ["Chest","Squish","Tail"]:
                continue
            values = [s[node,path] for s in samples]
            if path=="rotation":
                for i in range(1,len(values)):
                    if sum(a*b for a,b in zip(values[i-1],values[i]))<0:
                        values[i]=tuple(-x for x in values[i])
            out=self.array(values,1 if path=="weights" else len(values[0]))
            idx=self.ids[node.replace(" ","") if compact else node]
            clip["channels"].append(dict(sampler=len(clip["samplers"]),target=dict(node=idx,path=path)))
            step = node in ["Open eyes","Closed"]
            clip["samplers"].append(dict(input=times, output=out, interpolation="STEP" if step else "LINEAR"))

    def binary(self):
        self.doc["buffers"]=[dict(byteLength=len(self.buf))]
        js=json.dumps(self.doc,separators=(",",":")).encode()
        body=chunk(b"JSON",js+b" "*(-len(js)%4))+chunk(b"BIN\0",self.buf)
        return struct.pack("<4sII",b"glTF",2,len(body)+12)+body

def pose(frame):
    scene.frame_set(frame)
    result={}
    for n in names+bones:
        if n in bones:
            p=rig.pose.bones[n]
            mat=p.parent.matrix.inverted() @ p.matrix
        else:
            mat=axes @ objects[n].matrix_local @ axes.inverted()
        loc,q,scale=mat.decompose()
        result[n,"translation"]=tuple(loc)
        result[n,"rotation"]=(q.x,q.y,q.z,q.w)
        if n in names:
            result[n,"scale"]=tuple(scale)
    for n in ("Body","Tailswish"):
        result[n,"weights"]=tuple(k.value for k in objects[n].data.shape_keys.key_blocks[1:])
    # A motion-only glTF has no morph meshes. Pack the six weights into
    # translation tracks on three helper nodes for the Godot mixer.
    body=result["Body","weights"]
    result["Chest","translation"]=body[:3]
    result["Squish","translation"]=(body[3],0,0)
    result["Tail","translation"]=result["Tailswish","weights"]+(0,)
    return result

scene.frame_set(markers[0].frame)
with tempfile.TemporaryDirectory() as folder:
    path=Path(folder)/"base.glb"
    bpy.ops.export_scene.gltf(filepath=str(path),export_animations=False,export_normals=False,
                              export_cameras=False,export_morph_normal=False,export_materials="EXPORT")
    full=GLB(path.read_bytes())
driver=GLB()
for i,m in enumerate(markers):
    end=markers[i+1].frame-1 if i+1<len(markers) else scene.frame_end
    samples=[pose(f) for f in range(m.frame,end+1)]
    full.add(m.name,samples,False)
    driver.add(m.name,samples,True)
Path("Autumn-Cat-V7.glb").write_bytes(full.binary())
Path("clips.glb.gz").write_bytes(gzip.compress(driver.binary(),mtime=0))
