extends RefCounted

# Left and right are screen-relative. Blender bones run downwards in rest pose.
const LEGS := ["FrontL", "FrontR", "BackL", "BackR"]
const REST_TIME := 7.0
var skeleton: Skeleton3D
var bones: Array[int] = []
var carry := 0.0
var weight_shift := 0.0
var bob := 0.0
var action := -1
var age := 1.0
var duration := .68
var recoil := false
var armed := true
var spread := 0.0

func _init(rig: Skeleton3D) -> void:
    skeleton = rig
    for label in LEGS:
        bones.append(rig.find_bone(label))
        bones.append(rig.find_bone(label+"Paw"))

func gesture(index: int, retract: bool) -> void:
    action = index
    recoil = retract
    duration = .40 if retract else .72
    age = 0.0

func tap(pixel: Vector2) -> bool:
    if pixel.y >= 277 and absf(pixel.x-144) <= 69:
        var side := 0 if pixel.x < 144 else 1
        gesture(side + (2 if absf(pixel.x-144) > 42 else 0), true)
        return true
    spread = 1
    return false

func approach(direction: Vector2, quiet: float) -> void:
    var distance := direction.length()
    if distance > .32:
        armed = true
    if armed and distance < .235 and quiet < .15 and action == -1 and carry < .02:
        gesture(0 if direction.x < 0 else 1, false)
        armed = false

func advance(dt: float, time: float, quiet: float, lean: float, held: bool) -> void:
    if held:
        action = -1
        armed = false
    age += dt
    if age >= duration:
        action = -1
    var strength := pow(sin(PI*minf(age/duration,1)),2.0) if action >= 0 else 0.0
    spread = maxf(0,spread-dt*2.4)
    carry = lerpf(carry, 1 if held else 0, 1-exp(-14*dt))
    var side := -1 if action == 0 or action == 2 else 1
    weight_shift = -side*strength*.12
    bob = .18*carry
    for j in 4:
        var front := j < 2
        var sign_x := -1 if j%2 == 0 else 1
        var chosen := strength if j == action else 0.0
        var lift := 0.0
        var swing := sin(time*5.6+j*1.7)*carry
        var outward := .11*spread*float(front) + .07*lean*sign_x
        var forward := 0.0
        if recoil:
            lift += chosen*(.42 if front else .28)
            forward -= chosen*.18
            outward -= chosen*.075
        else:
            outward += .56*chosen
            forward += .86*chosen
        # All four paws hang a little lower when picked up.
        lift += (.045*swing-.23*carry)
        outward += .11*swing + .055*carry
        var upper := bones[2*j]
        var paw := bones[2*j+1]
        var rest := skeleton.get_bone_rest(upper)
        var roll := sign_x*outward
        var rot := Basis(Vector3.BACK,roll)*Basis(Vector3.RIGHT,-forward)
        var offset := Vector3(0,lift, .06*swing)
        # Parent axes are flipped around X in this particular Blender export.
        var parent := skeleton.get_bone_global_rest(0).basis
        skeleton.set_bone_pose_position(upper,rest.origin+parent.inverse()*offset)
        var basis := parent.inverse()*rot*parent*rest.basis
        skeleton.set_bone_pose_rotation(upper,basis.get_rotation_quaternion())
        var wrist := Basis(Vector3.RIGHT,forward*.75)*Basis(Vector3.BACK,roll*.54)
        skeleton.set_bone_pose_rotation(paw,wrist.get_rotation_quaternion())
