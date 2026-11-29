class_name Ground
extends Node3D
## Flat ground for a large level: one collider for the whole area, and a
## patch of visible ground that follows the camera.

const PATCH_SIZE := 1400.0
const SNAP := 50.0
const THICKNESS := 4.0
## Metres covered by one repeat of the ground texture.
const TEXTURE_SPAN := 70.0

var _area := AABB()
var _color := Color.WHITE
var _patch: MeshInstance3D


static func create(area: AABB, color: Color) -> Ground:
	var ground := Ground.new()
	ground._area = area
	ground._color = color
	return ground


func _ready() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(_area.size.x, THICKNESS, _area.size.z)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.add_child(collision)
	var centre := _area.get_center()
	body.position = Vector3(centre.x, -THICKNESS / 2.0, centre.z)
	add_child(body)

	var plane := PlaneMesh.new()
	plane.size = Vector2(PATCH_SIZE, PATCH_SIZE)
	_patch = MeshInstance3D.new()
	_patch.mesh = plane
	_patch.material_override = _material()
	_patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Moved by hand to follow the camera, so the engine must not interpolate it.
	_patch.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_patch)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var at := camera.global_position
	_patch.global_position = Vector3(snappedf(at.x, SNAP), 0.0, snappedf(at.z, SNAP))


func _material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var shades := Gradient.new()
	shades.set_color(0, Color(0.66, 0.66, 0.66))
	shades.set_color(1, Color.WHITE)
	var texture := NoiseTexture2D.new()
	texture.width = 512
	texture.height = 512
	texture.seamless = true
	texture.generate_mipmaps = true
	texture.noise = noise
	texture.color_ramp = shades

	var material := StandardMaterial3D.new()
	material.albedo_color = _color
	material.albedo_texture = texture
	material.roughness = 1.0
	# Mapped in world space, so the texture stays put while the patch moves.
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / TEXTURE_SPAN
	return material
