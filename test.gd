extends SceneTree

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var cat = load("res://main.tscn").instantiate()
    root.add_child(cat)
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
    test_coat(cat)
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
    assert(rig.head_offset.y > .45 and rig.head_offset.x < -.3)
    assert(body.get_blend_shape_value(0) > .99)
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
    print("PASS: body motion and bounce, pinned vertices: ", pinned)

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
