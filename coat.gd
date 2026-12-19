extends RefCounted

# The atlas uses display colors. Godot handles the albedo texture color
# space, including on the Compatibility renderer. UVs follow the rest mesh.
const SIZE := Vector2(640, 1024)
const INK := Vector2(50, 997)
const CREAM := Vector2(150, 997)
const NOSE := Vector2(250, 997)
const VEIN := Vector2(350, 997)

static func atlas() -> Image:
    var image := Image.new()
    var source := FileAccess.get_file_as_string("res://coat.svg.txt")
    if image.load_svg_from_string(source) != OK:
        return null
    image.generate_mipmaps()
    return image

# The V4 GLB batches several Blender objects into each mesh. Its original
# linear COLOR_0 values distinguish ink, leaf green, eye cream and fur.
static func texel(group: StringName, p: Vector3, c: Color) -> Vector2:
    if c.r < .04:
        return INK
    match group:
        &"Curious":
            if c.g >= c.r * .95 and c.b < .15:
                return Vector2(clampf(640*(c.g-.20)/.26, 35, 605), 895)
            if p.y > 6.8:
                return CREAM
            if absf(p.x) < .34 and p.y > 4.06 and p.y < 4.5 and c.g < .25:
                return NOSE
            return Vector2(320+100*p.x, 666-100*p.y)
        &"Body":
            return Vector2(320+100*p.x, 840-100*p.y)
        &"Flutter0", &"Flutter1":
            if c.r < .15:
                return VEIN
            return Vector2(clampf(640*(c.r-.17)/.25, 35, 605), 945)
        &"Tailswish":
            return Vector2(550 if c.b > .1 else 450, 997)
    return INK

static func apply(model: Node3D) -> void:
    var image := atlas()
    if not image:
        push_error("Invalid Autumn Cat coat atlas")
        return
    var paint := StandardMaterial3D.new()
    paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    paint.albedo_texture = ImageTexture.create_from_image(image)
    paint.texture_repeat = false
    for part in model.find_children("*", "MeshInstance3D", true, false):
        var surface: Array = part.mesh.surface_get_arrays(0)
        var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
        var colors: PackedColorArray = surface[Mesh.ARRAY_COLOR]
        var uv := PackedVector2Array()
        uv.resize(vertices.size())
        for i in vertices.size():
            uv[i] = texel(part.name, vertices[i], colors[i]) / SIZE
        surface[Mesh.ARRAY_TEX_UV] = uv
        surface[Mesh.ARRAY_COLOR] = null
        var mesh := ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
        part.mesh = mesh
        part.material_override = paint
