extends RefCounted

const NAMES := ["Idle","Walk","Run","Jump","Dance","Sleep","Stretch","Kneading"]
var driver: Node3D
var player: AnimationPlayer
var selected := ""
var current := ""
var jump_left := 0.0

func attach(host: Node3D) -> bool:
    var data := FileAccess.get_file_as_bytes("res://clips.glb.gz")
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    if doc.append_from_buffer(data.decompress_dynamic(4000000, FileAccess.COMPRESSION_GZIP), "", state) != OK:
        return false
    # Keep constant channels so a clip can restore the previous clip's pose.
    driver = doc.generate_scene(state, 24, false, false)
    if not driver:
        return false
    host.add_child(driver)
    player = driver.get_node("AnimationPlayer")
    player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    for label in NAMES:
        if not player.has_animation(label):
            return false
        player.get_animation(label).loop_mode = Animation.LOOP_LINEAR
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--clip="):
            var label := arg.trim_prefix("--clip=")
            if label in NAMES:
                selected = label
            else:
                push_warning("Unknown clip: " + label)
    return true

func cycle() -> void:
    var index := NAMES.find(selected)+1
    selected = NAMES[index] if index < NAMES.size() else ""
    print("Autumn Cat: ", selected if selected else "Auto")

func jump() -> void:
    jump_left = player.get_animation("Jump").length

func advance(dt: float, quiet: float, held: bool, behavior := "") -> void:
    var next := selected
    if held:
        jump_left = 0.0
        next = "Idle"
    elif jump_left > 0:
        next = "Jump"
        jump_left = maxf(0, jump_left-dt)
    elif next.is_empty() and behavior != "":
        next = behavior
    elif next.is_empty():
        if quiet < 7:
            next = "Idle"
        elif quiet < 13:
            next = "Kneading"
        elif quiet < 15.5:
            next = "Stretch"
        elif quiet < 32:
            next = "Idle"
        else:
            next = "Sleep"
    if current != next:
        player.play(next, .20 if current else 0.0)
        current = next
    player.advance(dt)

func add_paw_pose(paws, amount: float) -> void:
    var sk: Skeleton3D = paws.skeleton
    for index in paws.bones:
        var pose: Node3D = driver.get_node(NodePath(sk.get_bone_name(index)))
        var rest := sk.get_bone_rest(index)
        var delta := rest.basis.get_rotation_quaternion().inverse()*pose.quaternion
        sk.set_bone_pose_rotation(index, sk.get_bone_pose_rotation(index)*Quaternion.IDENTITY.slerp(delta, amount))
        sk.set_bone_pose_position(index, sk.get_bone_pose_position(index)+(pose.position-rest.origin)*amount)
