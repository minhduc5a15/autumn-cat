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
    print("PASS: bridge, model, idle, gaze, limits and return to rest")
    quit()
