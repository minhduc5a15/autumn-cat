extends RefCounted

# The baked mesh is in model space, Y up, nose facing +Z.
# Relative targets keep the vertex colors and the ink shell on the same rig.
const PAW_HEIGHT := 0.72
const DURATION := 0.52
enum Pose { INHALE, TURN, REACH, SQUASH }

var body: MeshInstance3D
var tail: MeshInstance3D
var shoulders := Vector2.ZERO
var pulse := DURATION
var head_offset := Vector3.ZERO
var compression := 0.0

func _init(model: Node3D) -> void:
    body = model.find_child("Body", true, false)
    tail = model.get_node("Tailswish")
    build_shapes(body, ["Inhale", "Turn", "Reach", "Squash"], body_offsets)
    build_shapes(tail, ["Sweep", "Curl"], tail_offsets)

func build_shapes(part: MeshInstance3D, names: Array, offsets: Callable) -> void:
    var surface := part.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
    var mesh := ArrayMesh.new()
    mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_RELATIVE
    var shapes: Array[Array] = []
    for label in names:
        mesh.add_blend_shape(label)
        var arrays := []
        arrays.resize(Mesh.ARRAY_MAX)
        shapes.append(arrays)
    # Only positions are animated. This unlit GLB has no normals or tangents.
    var buffers: Array[PackedVector3Array] = []
    for j in names.size():
        var buffer := PackedVector3Array()
        buffer.resize(vertices.size())
        buffers.append(buffer)
    for i in vertices.size():
        var delta: Array = offsets.call(vertices[i])
        for j in names.size():
            buffers[j][i] = delta[j]
    for j in names.size():
        shapes[j][Mesh.ARRAY_VERTEX] = buffers[j]
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface, shapes)
    part.mesh = mesh
    part.extra_cull_margin = 1.5

func body_offsets(p: Vector3) -> Array:
    var mobile := smoothstep(PAW_HEIGHT, 1.65, p.y)
    var chest := smoothstep(PAW_HEIGHT, 3.15, p.y)
    var belly := mobile * (1.0 - smoothstep(1.6, 3.2, p.y))
    var inhale := Vector3(.050*p.x*belly, .15*chest, .078*p.z*mobile)
    # Opposite shoulders move in depth. Paw bones control the lower legs separately.
    var turn := Vector3(.44 + .12*p.z, -.068*p.x, -.12*p.x) * chest
    var reach := Vector3(-.043*p.x*mobile, .39*chest, -.11*chest)
    var squash := Vector3(.115*p.x*mobile, -.51*chest, .088*p.z*mobile)
    return [inhale, turn, reach, squash]

func tail_offsets(p: Vector3) -> Array:
    var base := Vector3(-.26, 1, -1.09)
    var rooted := smoothstep(.43, 1.65, p.distance_to(base))
    var tip := smoothstep(1.03, 1.88, p.y) * rooted
    return [Vector3(.52, .12*p.x, -.13)*rooted, Vector3(.34,.25,.14)*tip]

func tap() -> void:
    pulse = 0.0

func spring(t: float) -> float:
    if t < .10:
        return smoothstep(0, .10, t)
    if t < .24:
        return lerpf(1, -.55, smoothstep(.10, .24, t))
    if t < .37:
        return lerpf(-.55, .17, smoothstep(.24, .37, t))
    return .17 * (1.0 - smoothstep(.37, DURATION, t))

func advance(dt: float, time: float, neck: Vector2, shift := 0.0, bob := 0.0) -> void:
    shoulders = shoulders.lerp(neck, 1-exp(-3.9*dt))
    pulse = minf(DURATION, pulse+dt)
    compression = spring(pulse)
    var breath := .5-.5*cos(time*PI*.5)
    var turn := shoulders.x*.94 + .06*sin(time*1.65)
    turn += shift/.44
    var reach := -shoulders.y + bob/.39
    body.set_blend_shape_value(Pose.INHALE, breath)
    body.set_blend_shape_value(Pose.TURN, turn)
    body.set_blend_shape_value(Pose.REACH, reach)
    body.set_blend_shape_value(Pose.SQUASH, compression)
    head_offset = Vector3(.44*turn, .15*breath+.39*reach-.51*compression, -.11*reach)
    var phase := time*2.15+.35*sin(time*1.1)
    tail.set_blend_shape_value(0, .8*sin(phase)-.19*turn)
    tail.set_blend_shape_value(1, .75*sin(phase-.9)+.24*compression)
