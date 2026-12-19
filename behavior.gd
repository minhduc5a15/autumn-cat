extends RefCounted

enum State { WATCH, WALK, CHASE, BUTTERFLY, PET }
var state := State.WATCH
var age := 0.0
var duration := 0.0
var cooldown := 1.5
var next_play := randf_range(9, 15)
var home := 0
var destination := 0
var origin := 0
var can_move := false
var stay := "--stay" in OS.get_cmdline_user_args()
var stroke := 0.0
var stroke_age := 0.0
var previous := Vector2.ZERO
var sampled := false
var fast := false
var swat := false
var point := Vector3.ZERO
var blend := 0.0

func begin(which: State, seconds: float) -> void:
    state = which
    age = 0
    duration = seconds
    swat = false
    fast = false
    if state == State.WATCH:
        next_play = randf_range(18, 36)
        cooldown = randf_range(7, 12)

func flight() -> void:
    begin(State.BUTTERFLY, 4.8)

func pet(pos: Vector2, delta: Vector2) -> void:
    if state != State.WATCH and state != State.PET:
        return
    if ((pos-Vector2(144,105))/Vector2(85,64)).length() > 1:
        return
    stroke_age = 0
    stroke += minf(absf(delta.x), 20)
    if stroke >= 65:
        stroke = 0
        begin(State.PET, 1.65)

func sample(direction: Vector2) -> void:
    # Ignore changes created by our own window movement.
    if sampled and state == State.WATCH and cooldown <= 0:
        fast = absf(direction.x-previous.x) > .16 and absf(direction.x) > .32
    sampled = true
    previous = direction

func moving() -> bool:
    return state == State.WALK or state == State.CHASE

func travel(x: int, area: Rect2i, width: int, direction: int, chase: bool) -> bool:
    var left := maxi(area.position.x, home-220)
    var right := mini(area.end.x-width, home+220)
    if not can_move or stay or x < left or x > right:
        return false
    var distance := randi_range(90, 165)
    if chase:
        # Invert the bridge's atan mapping and stop before covering the pointer.
        var pixels := absf(tan(clampf(previous.x,-.95,.95)*PI/2))*width*1.18
        distance = mini(distance, floori(pixels-width*.60))
        if distance < 50:
            return false
    var goal := clampi(x+distance*direction, left, right)
    if not chase and absi(goal-x) < 65:
        goal = clampi(x-distance*direction, left, right)
    if absi(goal-x) < 50:
        return false
    origin = x
    destination = goal
    begin(State.CHASE if chase else State.WALK, absi(goal-x)/(177.0 if chase else 82.0))
    return true

func travel_x() -> int:
    return roundi(lerpf(origin,destination,smoothstep(0,duration,age)))

func step(dt: float, quiet: float, blocked: bool, window: Window) -> void:
    age += dt
    cooldown -= dt
    stroke_age += dt
    if stroke_age > .32:
        stroke = 0
    if blocked:
        if state != State.WATCH:
            begin(State.WATCH, 0)
        fast = false
        stroke = 0
        return
    if state != State.WATCH and not moving() and age >= duration:
        begin(State.WATCH, 0)
    if moving():
        var area := DisplayServer.screen_get_usable_rect(window.current_screen)
        if destination < area.position.x or destination+window.size.x > area.end.x:
            begin(State.WATCH, 0)
            return
        window.position = Vector2i(travel_x(),window.position.y)
        if age >= duration:
            begin(State.WATCH, 0)
        return
    if state != State.WATCH:
        return
    next_play -= dt
    var chase := fast and cooldown <= 0 and quiet < .2
    fast = false
    if not chase and (next_play > 0 or quiet >= 2):
        return
    if can_move and not stay and (chase or randf() < .5):
        var area := DisplayServer.screen_get_usable_rect(window.current_screen)
        var direction := int(signf(previous.x)) if chase else (1 if randf()<.5 else -1)
        if absi(window.position.x-home) > 220:
            home = window.position.x
        if travel(window.position.x,area,window.size.x,direction,chase):
            return
    if not chase:
        flight()

func clip() -> String:
    match state:
        State.WALK: return "Walk"
        State.CHASE: return "Run"
        State.BUTTERFLY: return "Jump" if age >= 1.65 and age < 3.15 else "Idle"
        State.PET: return "Idle"
    return ""

func aim(pointer: Vector2, paws) -> Vector2:
    if state == State.PET:
        return Vector2(.16*sin(age*5),-.26)*sin(PI*age/duration)
    if moving():
        return Vector2(.68*signi(destination-origin),-.05)
    if state != State.BUTTERFLY:
        return pointer
    # Sweep over the hood, dip toward the right paw, then circle back.
    var path := PackedVector3Array([Vector3(-1.69,7.38,1.74),Vector3(-2.65,8.85,3.8),
        Vector3(.4,8.95,4),Vector3(3.45,7,4),Vector3(3.5,3.05,4),
        Vector3(2.65,2.35,4),Vector3(3.75,5.6,4),Vector3(2,8.55,4),
        Vector3(-1,8.85,3.6),Vector3(-1.69,7.38,1.74)])
    var u := age/duration*(path.size()-1)
    var i := mini(floori(u),path.size()-2)
    point = path[i].cubic_interpolate(path[i+1],path[maxi(i-1,0)],path[mini(i+2,path.size()-1)],u-i)
    blend = smoothstep(0,.52,age)*smoothstep(0,.62,duration-age)
    if age >= 2.14 and not swat:
        paws.gesture(1,false)
        swat = true
    return pointer.lerp(Vector2(point.x/4,(4.7-point.y)/5),blend)

func butterfly(head: Node3D) -> void:
    # The meshes use absolute model coordinates. Rotate each wing at its hinge.
    var body: Node3D = head.get_node("Flight")
    body.position = Vector3(0,-4.64,0)
    body.basis = Basis.IDENTITY
    if state != State.BUTTERFLY:
        return
    var hinge := Vector3(-1.69,7.38,1.74)
    var roll := .34*sin(age*5)-.55
    var basis := Basis(Vector3.BACK,roll).scaled(Vector3.ONE*.79)
    var airborne := Transform3D(basis, point-basis*hinge)
    var rest := body.global_transform
    var basis_mix := rest.basis.orthonormalized().slerp(airborne.basis.orthonormalized(),blend)
    basis_mix = basis_mix.scaled(Vector3.ONE*lerpf(1,.79,blend))
    body.global_transform = Transform3D(basis_mix,(rest*hinge).lerp(point,blend)-basis_mix*hinge)
    for j in 2:
        var wing: Node3D = head.get_node("Flutter%d" % j)
        var flap := (.48+.45*sin(age*32))*(1-2*j)
        var turn := Basis(Vector3(.54,.84,0).normalized(),flap)
        var rotation := wing.basis.orthonormalized().slerp(turn,blend)
        wing.transform = body.transform * Transform3D(rotation,hinge-rotation*hinge)
