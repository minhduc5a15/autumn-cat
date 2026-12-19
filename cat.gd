extends Node3D

const HEAD := Vector3(0, 4.64, 0)
const WING := Vector3(-1.69, 7.38, 1.74)
var model: Node3D
var head: Node3D
var opened: Node3D
var irises: Array[Node3D] = []
var target := Vector2.ZERO
var gaze := Vector2.ZERO
var neck := Vector2.ZERO
var elapsed := 0.0
var quiet := 10.0
var poll := 0.0
var last_sample := ""
var bridge_age := 10.0
var bridge_file := ""
const Motion = preload("res://motion.gd")
var motion: Motion
const PawRig = preload("res://paws.gd")
var paws: PawRig
var pressed := false
var dragging := false
var press_point := Vector2.ZERO
var drag_time := 0.0
var desktop := DisplayServer.get_name() != "headless"

func _ready() -> void:
    get_viewport().transparent_bg = true
    if desktop:
        var window := get_window()
        window.title = "Autumn Cat #%d" % OS.get_process_id()
        window.transparent = true
        var area := DisplayServer.screen_get_usable_rect(window.current_screen)
        if DisplayServer.get_name() == "X11":
            window.position = area.end - window.size - Vector2i(22, 22)
        window.mouse_passthrough_polygon = PackedVector2Array([
            Vector2(42, 8), Vector2(128, 8), Vector2(150, 42), Vector2(234, 36),
            Vector2(266, 117), Vector2(259, 206), Vector2(218, 244),
            Vector2(242, 309), Vector2(46, 309), Vector2(65, 244),
            Vector2(23, 201), Vector2(21, 111)])
    if OS.has_environment("XDG_RUNTIME_DIR"):
        bridge_file = OS.get_environment("XDG_RUNTIME_DIR").path_join("autumn-cat-%d" % OS.get_process_id())
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 11.6
    camera.position = Vector3(0, 5.25, 16)
    add_child(camera)
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    var data := FileAccess.get_file_as_bytes("res://cat.glb.gz")
    var err := doc.append_from_buffer(data.decompress_dynamic(4000000, FileAccess.COMPRESSION_GZIP), "", state)
    if err != OK:
        push_error("Cannot load cat.glb.gz")
        get_tree().quit(1)
        return
    model = doc.generate_scene(state)
    # Replace V4's fused body before assigning the existing atlas.
    var legs_doc := GLTFDocument.new()
    var legs_state := GLTFState.new()
    var legs := FileAccess.get_file_as_bytes("res://paws.glb.gz")
    if legs_doc.append_from_buffer(legs.decompress_dynamic(4000000, FileAccess.COMPRESSION_GZIP), "", legs_state) != OK:
        push_error("Cannot load paws.glb.gz")
        get_tree().quit(1)
        return
    model.get_node("Body").free()
    var lower := legs_doc.generate_scene(legs_state)
    model.add_child(lower)
    add_child(model)
    paws = PawRig.new(lower.find_children("*","Skeleton3D",true,false)[0])
    preload("res://coat.gd").apply(model)
    motion = Motion.new(model)
    head = Node3D.new()
    add_child(head)
    head.position = HEAD
    for part in [model.get_node("Curious"), model.get_node("Closed"), model.get_node("Pupils"),
                 model.get_node("Flutter0"), model.get_node("Flutter1"), model.get_node("Flight")]:
        part.reparent(head)
    opened = Node3D.new()
    head.add_child(opened)
    for side in [-1, 1]:
        var eye := Node3D.new()
        opened.add_child(eye)
        eye.position = Vector3(1.12 * side, 0.07, 2.83)
        eye.rotation.y = side * 0.24
        oval(eye, Vector3.ZERO, Vector3(.346,.357,.115), "382036")
        oval(eye, Vector3(0,-.018,.036), Vector3(.305,.302,.106), "af7045")
        var iris := Node3D.new()
        eye.add_child(iris)
        irises.append(iris)
        oval(iris, Vector3(0,0,.134), Vector3(.267,.279,.083), "301c31")
        oval(iris, Vector3(-.089,.106,.207), Vector3(.079,.082,.024), "fff9e7")
        oval(iris, Vector3(.102,-.096,.206), Vector3(.036,.036,.014), "ffdaa1")
    animate(0.0)

func oval(parent: Node3D, pos: Vector3, radii: Vector3, tint: String) -> void:
    var node := MeshInstance3D.new()
    node.mesh = SphereMesh.new()
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = Color(tint)
    node.material_override = material
    parent.add_child(node)
    node.position = pos
    node.scale = radii * 2.0

func look(direction: Vector2) -> void:
    if not direction.is_finite():
        return
    direction = direction.clamp(Vector2(-1,-1),Vector2.ONE)
    if direction.distance_to(target) > .0005:
        quiet = 0
    target = direction

func sample_pointer() -> void:
    if bridge_file != "" and FileAccess.file_exists(bridge_file):
        var raw := FileAccess.get_file_as_string(bridge_file)
        if raw != last_sample:
            last_sample = raw
            var fields := raw.split(" ")
            if fields.size() == 3 and fields[1].is_valid_float() and fields[2].is_valid_float():
                bridge_age = 0
                look(Vector2(float(fields[1]), float(fields[2])))
    if bridge_age > .5 and DisplayServer.get_name() == "X11":
        var delta := DisplayServer.mouse_get_position() - get_window().position - Vector2i(144,155)
        look(Vector2(atan(delta.x / 340.0), atan(delta.y / 340.0)) / 1.57)

func _process(dt: float) -> void:
    if not model:
        return
    bridge_age += dt
    poll -= dt
    if desktop and poll <= 0:
        sample_pointer()
        poll = .032
    if dragging:
        drag_time += dt
        if drag_time > .12 and not (DisplayServer.mouse_get_button_state() & MOUSE_BUTTON_MASK_LEFT):
            release()
    animate(dt)

func animate(dt: float) -> void:
    elapsed += dt
    quiet += dt
    var active := quiet < PawRig.REST_TIME
    var aim := target if active else Vector2.ZERO
    gaze = gaze.lerp(aim, 1-exp(-20*dt))
    neck = neck.lerp(aim, 1-exp(-6*dt))
    if not pressed and motion.pulse >= .5:
        paws.approach(target, quiet)
    paws.advance(dt, elapsed, quiet, neck.x, dragging)
    motion.advance(dt, elapsed, neck, paws.weight_shift, paws.bob)
    head.position = HEAD + motion.head_offset
    head.scale = Vector3.ONE + Vector3(.034,-.055,.025)*motion.compression
    # The face points along +Z. Negative X rotation lifts the nose.
    var pitch := neck.y * deg_to_rad(30.0 if neck.y < 0 else 21.0)
    head.rotation = Vector3(pitch + paws.stretch*.13, neck.x*.46, .037*sin(1.7*elapsed)-neck.x*.055)
    opened.visible = active and fmod(elapsed,3.8) < 3.66 and motion.pulse >= .31
    head.get_node("Closed").visible = not opened.visible
    for iris in irises:
        iris.position = Vector3(gaze.x*.057,-gaze.y*.056,0)
    head.get_node("Pupils").position = -HEAD + Vector3(neck.x*.089,-neck.y*.085,0)
    for j in 2:
        var wing := head.get_node("Flutter%d" % j) as Node3D
        wing.transform = pivot(WING,Vector3(.54,.84,0).normalized(),(1-2*j)*(.16+.16*sin(elapsed*9)))
        wing.position -= HEAD

func pivot(point: Vector3, axis: Vector3, angle: float) -> Transform3D:
    var rot := Basis(axis,angle)
    return Transform3D(rot,point-rot*point)

func _input(event: InputEvent) -> void:
    if event.is_action_pressed("ui_cancel"):
        get_tree().quit()
    if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        release()
    if event is InputEventMouseButton and event.pressed:
        if event.button_index == MOUSE_BUTTON_RIGHT:
            get_tree().quit()
        elif event.button_index == MOUSE_BUTTON_LEFT:
            pressed = true
            press_point = event.position
            paws.armed = false
            if not paws.tap(press_point):
                motion.tap()
    if event is InputEventMouseMotion and pressed and not dragging:
        if event.position.distance_to(press_point) > 5 and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
            dragging = true
            drag_time = 0
            get_window().start_drag()
    if event is InputEventMouseMotion and bridge_age > .5 and DisplayServer.get_name() != "X11":
        look((event.position - Vector2(144,155))/130.0)

func release() -> void:
    if dragging:
        motion.tap()
        paws.spread = 1
    pressed = false
    dragging = false
