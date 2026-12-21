class_name TexUtil
extends RefCounted
## Texture and material helpers. Textures live in res://assets/textures and
## are loaded through Godot's import pipeline (VRAM compressed, mipmapped; see
## the *.import files) so they work the same in the editor and in exports.

static var _cache: Dictionary = {}


static func load_image_texture(res_path: String) -> Texture2D:
	if _cache.has(res_path):
		return _cache[res_path]
	var tex := load(res_path) as Texture2D
	if tex == null:
		push_error("Texture not found: " + res_path)
	_cache[res_path] = tex
	return tex


static func clear_cache() -> void:
	_cache.clear()


## PBR material from <base>_diff.jpg, <base>_nor_gl.jpg and <base>_rough.jpg.
## base: name without suffix inside assets/textures (e.g. "wall").
## uv_scale: 1/tile for SurfaceTool meshes with UVs in metres, or a plain repeat
## count for primitive meshes (BoxMesh, CylinderMesh ...) whose UVs are 0..1.
static func pbr(base: String, uv_scale: Vector3, tint := Color.WHITE, rough_mul := 1.0, normal_strength := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var dir := "res://assets/textures/" + base
	m.albedo_texture = load_image_texture(dir + "_diff.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load_image_texture(dir + "_nor_gl.jpg")
	m.normal_scale = normal_strength
	m.roughness_texture = load_image_texture(dir + "_rough.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = rough_mul
	m.metallic = 0.0
	m.metallic_specular = 0.45
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = uv_scale
	return m


static func flat(color: Color, roughness := 0.65, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


static func unshaded_alpha(color: Color, texture: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.albedo_texture = texture
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m
