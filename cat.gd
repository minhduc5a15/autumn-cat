extends Node3D

const HEAD := Vector3(0, 4.64, 0)
var behavior := preload("res://behavior.gd").new()
var clips := preload("res://clips.gd").new()
var model: Node3D
var head: Node3D
var opened: Node3D
var irises: Array[Node3D] = []
var target := Vector2.ZERO
var gaze := Vector2.ZERO
var neck := Vector2.ZERO
var elapsed := 0.0
var quiet := 7.0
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
            behavior.can_move = true
            behavior.home = window.position.x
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
    if not clips.attach(self):
        push_error("Could not load Blender clips")
        get_tree().quit(1)
        return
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
                behavior.sample(target)
    if bridge_age > .5 and DisplayServer.get_name() == "X11":
        var delta := DisplayServer.mouse_get_position() - get_window().position - Vector2i(144,155)
        look(Vector2(atan(delta.x / 340.0), atan(delta.y / 340.0)) / 1.57)
        behavior.sample(target)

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
    var blocked := pressed or dragging or clips.selected != "" or clips.jump_left > 0
    behavior.step(dt, quiet, blocked, get_window())
    var aim := behavior.aim(target if active else Vector2.ZERO, paws)
    gaze = gaze.lerp(aim, 1-exp(-20*dt))
    neck = neck.lerp(aim, 1-exp(-6*dt))
    clips.advance(dt, quiet, dragging, behavior.clip())
    var pose := clips.driver
    if behavior.state == behavior.State.WATCH and not pressed and motion.pulse >= .5:
        paws.approach(target, quiet)
    paws.advance(dt, elapsed, quiet, neck.x, dragging)
    # Reserve space for the butterfly during large authored poses.
    var root_pose: Node3D = pose.get_node("AutumnCat")
    var desktop_root := root_pose.transform
    desktop_root.origin.y *= .55
    var torso: Node3D = pose.get_node("Torso")
    var skull: Node3D = pose.get_node("Headpivot")
    var authored := maxf(absf(skull.rotation.z)*4.3, root_pose.position.y*.85)
    var follow := neck * (1.0-.90*clampf(authored,0,1))
    motion.advance(dt, elapsed, follow, paws.weight_shift, paws.bob)
    # Base pose from Blender, live weight shifts and pointer reactions on top.
    var reaction := sin(PI*minf(paws.age/paws.duration,1.0)) if paws.action >= 0 else 0.0
    clips.add_paw_pose(paws, (1.0-paws.carry)*(1.0-reaction))
    model.transform = desktop_root * torso.transform
    var chest: Vector3 = pose.get_node("Chest").position
    var tail: Vector3 = pose.get_node("Tail").position
    motion.body.set_blend_shape_value(0, chest.x)
    motion.body.set_blend_shape_value(1, chest.y+motion.turn)
    motion.body.set_blend_shape_value(2, chest.z+motion.reach)
    motion.body.set_blend_shape_value(3, pose.get_node("Squish").position.x+motion.compression)
    motion.tail.set_blend_shape_value(0, tail.x-.19*motion.turn)
    motion.tail.set_blend_shape_value(1, tail.y+.24*motion.compression)
    var pitch := follow.y * deg_to_rad(30.0 if neck.y < 0 else 21.0)
    var gaze_rotation := Basis.from_euler(Vector3(pitch, follow.x*.46, -follow.x*.055))
    head.transform = desktop_root * skull.transform
    head.position += motion.head_offset
    head.basis = gaze_rotation * head.basis.scaled_local(Vector3.ONE + Vector3(.034,-.055,.025)*motion.compression)
    opened.visible = (active or not clips.selected.is_empty()) and pose.get_node("Openeyes").scale.x > .5 and motion.pulse >= .31
    if behavior.state == behavior.State.PET:
        opened.visible = false
        head.rotate_z(.09*sin(behavior.age*5)*sin(PI*behavior.age/behavior.duration))
    head.get_node("Closed").visible = not opened.visible
    for iris in irises:
        iris.position = Vector3(gaze.x*.057,-gaze.y*.056,0)
    head.get_node("Pupils").position = -HEAD + Vector3(neck.x*.089,-neck.y*.085,0)
    for j in 2:
        var wing := "Flutter%d" % j
        head.get_node(wing).transform = pose.get_node(wing).transform

    behavior.butterfly(head)

func _input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_B:
        clips.selected = ""
        clips.jump_left = 0
        quiet = 0
        behavior.flight()
    if event is InputEventMouseMotion and not pressed and not event.button_mask and clips.selected == "":
        behavior.pet(event.position,event.relative)
    if event.is_action_pressed("ui_cancel"):
        get_tree().quit()
    if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        release()
    if event is InputEventMouseButton and event.pressed:
        if event.button_index == MOUSE_BUTTON_RIGHT:
            get_tree().quit()
        elif event.button_index == MOUSE_BUTTON_MIDDLE:
            clips.cycle()
        elif event.button_index == MOUSE_BUTTON_LEFT:
            if behavior.state != behavior.State.WATCH:
                behavior.begin(behavior.State.WATCH, 0)
            quiet = 0
            if event.double_click:
                clips.jump()
                return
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
        behavior.home = get_window().position.x
        motion.tap()
        paws.spread = 1
    pressed = false
    dragging = false
