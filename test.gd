extends SceneTree

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var cat = load("res://main.tscn").instantiate()
    root.add_child(cat)
    cat.behavior.next_play = 1000 # Keep the original clip tests deterministic.
    assert(cat.head.get_node("Closed").visible)
    # Compare a point on the actual face with the head pivot to ignore breathing.
    var face = cat.head.get_node("Curious")
    var nose = Vector3(0, 4.29, 2.98)
    var rest = face.to_global(nose) - cat.head.global_position
    cat.look(Vector2(-1, -.7))
    cat.animate(.2)
    var above = face.to_global(nose) - cat.head.global_position
    assert(cat.opened.visible and above.x < rest.x and above.y > rest.y)
    assert(cat.irises[0].position.x < 0 and cat.irises[1].position.y > 0)
    cat.look(Vector2(0,-1))
    cat.animate(.7)
    var high = face.to_global(nose) - cat.head.global_position
    assert(high.y > above.y and high.z > 2.0)

    cat.look(Vector2(1, 1))
    cat.animate(.5)
    var below = face.to_global(nose) - cat.head.global_position
    assert(below.x > rest.x and below.y < rest.y)
    assert(cat.irises[0].position.x > 0 and cat.irises[1].position.y < 0)
    cat.look(Vector2(NAN, INF))
    assert(cat.target == Vector2.ONE)
    cat.animate(8)
    assert(not cat.opened.visible and cat.neck.length() < .001)
    cat.bridge_file = "user://test-%d" % OS.get_process_id()
    var sample = FileAccess.open(cat.bridge_file, FileAccess.WRITE)
    sample.store_string("1234 -0.25 0.5")
    sample.close()
    cat.sample_pointer()
    assert(cat.target == Vector2(-.25,.5))
    assert(cat.bridge_age == 0)
    DirAccess.remove_absolute(ProjectSettings.globalize_path(cat.bridge_file))
    test_motion(cat)
    test_paws(cat)
    test_clips(cat)
    test_coat(cat)
    test_behavior(cat)
    print("PASS: bridge, model, idle, gaze, limits and return to rest")
    quit()

func test_motion(cat) -> void:
    var rig = cat.motion
    var body = rig.body
    var shapes = body.mesh.surface_get_blend_shape_arrays(0)
    assert(body.get_blend_shape_count() == 4 and shapes.size() == 4)
    var points = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var pinned := 0
    for i in points.size():
        if points[i].y <= rig.PAW_HEIGHT:
            pinned += 1
            for shape in shapes:
                assert(shape[Mesh.ARRAY_VERTEX][i].is_zero_approx())
    assert(pinned > 100)
    rig.shoulders = Vector2.ZERO
    rig.advance(.05, 0, Vector2.RIGHT)
    assert(rig.shoulders.x > 0 and rig.shoulders.x < .5)
    rig.advance(1, 2, Vector2(-1,-1))
    assert(rig.head_offset.y > .35 and rig.head_offset.x < -.3)
    rig.advance(1, 4, Vector2(1,1))
    assert(rig.head_offset.y < -.3 and rig.head_offset.x > .3)
    rig.tap()
    rig.advance(.10, 4, Vector2.ZERO)
    assert(rig.compression > .99)
    rig.advance(.14, 4, Vector2.ZERO)
    assert(rig.compression < -.5)
    rig.advance(.28, 4, Vector2.ZERO)
    assert(is_zero_approx(rig.compression))
    assert(rig.tail.get_blend_shape_count() == 2)
    print("PASS: body motion and bounce, vertices reserved for paw rig: ", pinned)

func test_coat(cat) -> void:
    var image = preload("res://coat.gd").atlas()
    assert(image != null and image.get_size() == Vector2i(640,1024))
    for sample in [[50,997,"2c192f"], [320,180,"f6b665"], [320,60,"b96231"]]:
        var color = image.get_pixel(sample[0],sample[1])
        var ref = Color(sample[2])
        assert(Vector3(color.r-ref.r, color.g-ref.g, color.b-ref.b).length() < .04)
    var checked := 0
    for part in cat.find_children("*", "MeshInstance3D", true, false):
        if not part.material_override.albedo_texture:
            continue
        checked += 1
        var surface = part.mesh.surface_get_arrays(0)
        var uv = surface[Mesh.ARRAY_TEX_UV]
        var ids = surface[Mesh.ARRAY_INDEX]
        assert(uv.size() == surface[Mesh.ARRAY_VERTEX].size())
        # No triangle should interpolate from a swatch to another atlas band.
        for i in range(0, ids.size(), 3):
            for j in 3:
                var a = uv[ids[i+j]]
                var b = uv[ids[i+(j+1)%3]]
                assert(a.x >= 0 and a.x <= 1 and a.y >= 0 and a.y <= 1)
                assert(absf(a.y-b.y) < .1)
    assert(checked == 8)
    print("PASS: coat palette and UV continuity on all eight parts")

func test_paws(cat) -> void:
    var paws = cat.paws
    var sk = paws.skeleton
    assert(sk.get_bone_count() == 9)
    var body = cat.motion.body
    assert(body.get_node(body.skeleton) == sk)
    var surface = body.mesh.surface_get_arrays(0)
    var weights = surface[Mesh.ARRAY_WEIGHTS]
    var joints = surface[Mesh.ARRAY_BONES]
    var used := {}
    for i in range(0, weights.size(), 4):
        var total := 0.0
        for j in 4:
            total += weights[i+j]
            if weights[i+j] > .01:
                used[joints[i+j]] = true
        assert(absf(total-1) < .001)
    assert(used.size() == 9)
    paws.advance(1, 0, 0, 0, false)
    for j in 4:
        assert(paws.tap(Vector2([121,167,92,196][j],294)))
        paws.advance(.2, 2, 0, 0, false)
        assert(paws.action == j)
        assert(toe(sk,paws.bones[j*2+1]).y > .54)
        paws.advance(.4, 2, 0, 0, false)
    paws.approach(Vector2(-.15,0),0)
    paws.advance(.36, 2, 0, 0, false)
    assert(paws.action == 0 and toe(sk,paws.bones[1]).y > 1.1)
    paws.advance(.5, 2, 0, 0, false)
    paws.approach(Vector2(-.1,0),0)
    assert(paws.action == -1)
    paws.approach(Vector2.ONE,0)
    paws.approach(Vector2(.12,0),0)
    assert(paws.action == 1)
    paws.advance(.55, 3, 0, 0, true)
    for j in 4:
        assert(toe(sk,paws.bones[j*2+1]).y < .29)
    cat.dragging = true
    cat.release()
    assert(not cat.dragging and cat.motion.pulse == 0)
    paws.advance(1, 4, 0, 0, false)
    for j in 4:
        assert(absf(toe(sk,paws.bones[j*2+1]).y-.38) < .01)
    print("PASS: skin, four recoil targets, reach, carry and release")

func toe(sk: Skeleton3D, bone: int) -> Vector3:
    sk.force_update_all_bone_transforms()
    var rest := sk.get_bone_global_rest(bone)
    var point := rest.origin + Vector3(0,-.43,.15)
    return sk.get_bone_global_pose(bone) * (rest.affine_inverse() * point)

func test_clips(cat) -> void:
    var clips = cat.clips
    var sk = cat.paws.skeleton
    var paws = cat.paws
    cat.target = Vector2.ZERO
    cat.quiet = 50
    cat.motion.pulse = 1
    assert(clips.player.get_animation_list().size() == 8)
    for label in clips.NAMES:
        clips.selected = label
        var peak := -10.0
        var low := 10.0
        var sides := [0.0,0.0]
        var inhale := 0.0
        var reach := 0.0
        var stride := 0.0
        var frames := roundi(clips.player.get_animation(label).length*24)
        for i in frames:
            cat.animate(1.0/24)
            assert(cat.head.transform.is_finite())
            peak = maxf(peak,cat.head.position.y)
            low = minf(low,cat.head.position.y)
            inhale = maxf(inhale,cat.motion.body.get_blend_shape_value(0))
            reach = minf(reach,cat.motion.body.get_blend_shape_value(2))
            for side in 2:
                var point = toe(sk, paws.bones[2*side+1])
                sides[side] = maxf(sides[side],point.y)
                stride = maxf(stride,point.z-1.73)
        match label:
            "Idle": assert(inhale > .98)
            "Walk", "Run": assert(stride > .3)
            "Dance": assert(sides.min() > 1.3)
            "Kneading": assert(sides.min() > .68)
            "Jump": assert(peak > 5.6 and peak < 5.8 and low < 4.3)
            "Sleep": assert(low < 3.6)
            "Stretch": assert(reach < -.7)
    clips.selected = ""
    for sample in [[0,"Idle"],[8,"Kneading"],[14,"Stretch"],[40,"Sleep"],[0,"Idle"]]:
        cat.quiet = sample[0]
        for i in 10:
            cat.animate(1.0/24)
        assert(clips.current == sample[1])
    assert(cat.model.scale.is_equal_approx(Vector3.ONE))
    clips.jump()
    cat.animate(.01)
    assert(clips.current == "Jump")
    print("PASS: eight Blender clips, idle schedule, jump override and wake transition")

func test_behavior(cat) -> void:
    var b = cat.behavior
    cat.clips.jump_left = 0
    var key := InputEventKey.new()
    key.pressed = true
    key.keycode = KEY_B
    cat._input(key)
    var jumped := false
    var caught := false
    var previous: Vector3
    var hinge := Vector3(-1.69,7.38,1.74)
    var body = cat.head.get_node("Flight")
    for frame in 150:
        cat.animate(1./30)
        var here: Vector3 = body.to_global(hinge)
        if frame > 0:
            assert(previous.distance_to(here) < .6)
        previous = here
        if b.state == b.State.BUTTERFLY:
            for name in ["Flutter0","Flutter1"]:
                var wing = cat.head.get_node(name)
                assert(wing.to_global(hinge).distance_to(here) < .002)
                for v in wing.global_transform*wing.mesh.surface_get_arrays(0)[0]:
                    assert(absf(v.x) < 5.22 and v.y < 11.05 and v.y > -.55)
        jumped = jumped or cat.clips.current == "Jump"
        caught = caught or (cat.paws.action == 1 and here.y < 3 and cat.neck.x > .15)
    assert(jumped and caught and b.state == b.State.WATCH)
    assert(body.position == -cat.HEAD)
    var stroke := InputEventMouseMotion.new()
    stroke.position = Vector2(126,91)
    stroke.relative = Vector2(15,0)
    for i in 5:
        cat._input(stroke)
    cat.animate(.1)
    assert(not cat.opened.visible and b.state == b.State.PET)
    cat.animate(1.7)
    assert(b.state == b.State.WATCH and cat.opened.visible)
    b.flight()
    cat.animate(.85)
    cat.dragging = true
    cat.animate(.04)
    assert(b.state == b.State.WATCH and body.position == -cat.HEAD)
    cat.release()
    b.can_move = true
    b.stay = false
    b.home = -310
    var area := Rect2i(-1920,0,1920,1080)
    b.previous = Vector2(.6,0)
    assert(not b.travel(-310,area,288,1,true))
    assert(b.travel(-310,area,288,1,false))
    assert(b.destination < -310 and b.destination >= -530 and b.clip() == "Walk")
    assert(b.travel_x() == -310)
    b.age = b.duration*.5
    assert(b.travel_x() < -310 and b.travel_x() > b.destination)
    b.age = b.duration
    assert(b.travel_x() == b.destination)
    b.previous = Vector2(-.6,0)
    assert(b.travel(-310,area,288,-1,true) and b.clip() == "Run")
    b.stay = true
    assert(not b.travel(-310,area,288,-1,false))
    b.begin(b.State.WATCH,0)
    b.cooldown = 0
    b.sample(Vector2.ZERO)
    b.sample(Vector2(.6,.1))
    assert(b.fast)
    b.next_play = 0
    cat.quiet = 38
    cat.animate(.05)
    assert(b.state == b.State.WATCH and cat.clips.current == "Sleep")
    cat.look(Vector2.ONE)
    cat.animate(.05)
    assert(b.state == b.State.BUTTERFLY)
    print("PASS: butterfly path, pounce, landing, petting, interrupt, travel limits and sleep")
