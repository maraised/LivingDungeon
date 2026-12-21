extends SceneTree
## Ports WeAreHack GLB monster models (40k tris, three 1024 px maps) into small
## game-ready GLBs (see tools/port_all_models.sh):
##   - LOD: Godot's own LOD generator makes half-step LODs; the finest LOD (~20k
##     triangles, 0.8x-0.95x of the source) is kept so the models stay detailed
##     and are not visibly decimated (the 10k / 5k LODs were too rough). The
##     vertex arrays are compacted to the kept index list.
##   - base colour: 512 px JPEG. The atlas gutters (the ~45 % of the WeAreHack
##     atlases that no UV triangle covers) are filled with dilated chart colours
##     BEFORE saving, so mipmaps never blend black gutter pixels into the charts
##     (that was the cause of the dark spots on the models).
##   - PBR: the original metallic-roughness(+occlusion) and normal maps are kept
##     as 256 px JPEGs. The material stays non-metallic (metallicFactor 0) but
##     uses the roughness/occlusion channels and the normal map.
##   - TANGENT is not stored: the Godot scene importer generates tangents
##     (meshes/ensure_tangents=true in the .glb.import files).
## Usage (from the repository root):
##   godot --headless --path game --script "$PWD/tools/port_models.gd" -- \
##       src1::dst1 src2::dst2 ...   or   @listfile (one src::dst per line)
## tools/port_all_models.sh writes the list of all 400 WeAreHack models.

const MAX_LOD_ERROR := 0.045  # all 400 source models: LOD0 error <= 0.0385
const MIN_TRIS := 16000       # keeps LOD0 (~18k-20k tris), rejects LOD1 (<= ~9k)
const BASE_SIZE := 512
const BASE_QUALITY := 0.86
const PBR_SIZE := 256
const MR_QUALITY := 0.85
const NORMAL_QUALITY := 0.90
const DIL_SIZE := 96          # resolution of the UV chart mask + gutter dilation
const DIL_PASSES := 24        # dilation passes at DIL_SIZE (25 % of the atlas width)
const DARK_LUM := 0.045       # "black spot" threshold on the base colour image

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var pairs: Array = []
	for a in args:
		if str(a).begins_with("@"):
			for line in FileAccess.get_file_as_string(str(a).substr(1)).split("\n", false):
				var t := line.strip_edges()
				if t != "" and not t.begins_with("#"):
					pairs.append(t)
		else:
			pairs.append(str(a))
	var ok := 0
	var t0 := Time.get_ticks_msec()
	var total_bytes := 0
	for pair in pairs:
		var pp := str(pair).split("::")
		if pp.size() < 2:
			continue
		var res := port_model(pp[0], pp[1])
		if str(res.get("err", "")) == "":
			ok += 1
			total_bytes += int(res.get("bytes", 0))
		else:
			print("PORT FAIL ", pp[0], ": ", res.get("err", ""))
	print("PORT done: %d/%d models, %.1f MB, %.1f s" % [ok, pairs.size(), total_bytes / 1048576.0, (Time.get_ticks_msec() - t0) / 1000.0])
	quit()


func _parse_glb(path: String) -> Dictionary:
	var d := FileAccess.get_file_as_bytes(path)
	if d.size() < 28 or d.decode_u32(0) != 0x46546C67:
		return {}
	var jlen: int = d.decode_u32(12)
	var j: Dictionary = JSON.parse_string(d.slice(20, 20 + jlen).get_string_from_utf8())
	return {"d": d, "j": j, "boff": 20 + jlen + 8}


## Raw bytes of accessor `ai` (tightly packed float / index data).
func _acc_bytes(g: Dictionary, ai: int) -> PackedByteArray:
	var j: Dictionary = g["j"]
	var a: Dictionary = j["accessors"][ai]
	var bv: Dictionary = j["bufferViews"][int(a["bufferView"])]
	var st: int = int(g["boff"]) + int(bv.get("byteOffset", 0)) + int(a.get("byteOffset", 0))
	var ln: int = int(bv["byteLength"])
	return (g["d"] as PackedByteArray).slice(st, st + ln)


## JPEG bytes of the image behind a glTF texture reference ({index: n}).
func _tex_bytes(g: Dictionary, tex_ref) -> PackedByteArray:
	if tex_ref == null:
		return PackedByteArray()
	var j: Dictionary = g["j"]
	var ti := int((tex_ref as Dictionary).get("index", -1))
	if ti < 0 or ti >= (j.get("textures", []) as Array).size():
		return PackedByteArray()
	var src := int((j["textures"][ti] as Dictionary).get("source", -1))
	if src < 0 or src >= (j.get("images", []) as Array).size():
		return PackedByteArray()
	var bv: Dictionary = j["bufferViews"][int(j["images"][src]["bufferView"])]
	var st: int = int(g["boff"]) + int(bv.get("byteOffset", 0))
	return (g["d"] as PackedByteArray).slice(st, st + int(bv["byteLength"]))


func _decode_jpg(raw: PackedByteArray) -> Image:
	if raw.is_empty():
		return null
	var img := Image.new()
	if img.load_jpg_from_buffer(raw) != OK:
		return null
	img.convert(Image.FORMAT_RGB8)
	return img


## Rasterizes the UV triangles into a DIL_SIZE x DIL_SIZE coverage mask.
func _uv_mask(uv: PackedVector2Array, idx: PackedInt32Array, d: int) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(d * d)
	mask.fill(0)
	for t in range(0, idx.size(), 3):
		var a: Vector2 = uv[idx[t]] * float(d)
		var b: Vector2 = uv[idx[t + 1]] * float(d)
		var c: Vector2 = uv[idx[t + 2]] * float(d)
		var x0 := clampi(int(floor(minf(a.x, minf(b.x, c.x)))) - 1, 0, d - 1)
		var x1 := clampi(int(ceil(maxf(a.x, maxf(b.x, c.x)))) + 1, 0, d - 1)
		var y0 := clampi(int(floor(minf(a.y, minf(b.y, c.y)))) - 1, 0, d - 1)
		var y1 := clampi(int(ceil(maxf(a.y, maxf(b.y, c.y)))) + 1, 0, d - 1)
		var area: float = (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
		if absf(area) < 1e-9:
			continue
		for y in range(y0, y1 + 1):
			var qy := float(y) + 0.5
			for x in range(x0, x1 + 1):
				var qx := float(x) + 0.5
				var w0: float = ((b.x - qx) * (c.y - qy) - (c.x - qx) * (b.y - qy)) / area
				var w1: float = ((c.x - qx) * (a.y - qy) - (a.x - qx) * (c.y - qy)) / area
				var w2: float = 1.0 - w0 - w1
				if w0 >= -0.03 and w1 >= -0.03 and w2 >= -0.03:
					mask[y * d + x] = 1
	return mask


## Fills every uncovered pixel of `rgb` (d x d, RGB8) with the colours of the
## covered pixels: iterative dilation, each pass grows the filled area by one
## pixel and averages the already filled 8-neighbours.
func _dilate(rgb: PackedByteArray, mask: PackedByteArray, d: int) -> int:
	var n := d * d
	var filled := mask.duplicate()
	var frontier := PackedInt32Array()
	for y in d:
		for x in d:
			var i := y * d + x
			if filled[i] != 0:
				continue
			var adj := false
			for dy in range(maxi(0, y - 1), mini(d, y + 2)):
				var row := dy * d
				for dx in range(maxi(0, x - 1), mini(d, x + 2)):
					if filled[row + dx] != 0:
						adj = true
						break
				if adj:
					break
			if adj:
				frontier.append(i)
	var queued := PackedByteArray()
	queued.resize(n)
	queued.fill(0)
	for i in frontier:
		queued[i] = 1
	var filled_count := 0
	for i in n:
		filled_count += filled[i]
	for pass_i in DIL_PASSES:
		if frontier.is_empty():
			break
		var new_rgb := PackedByteArray()
		new_rgb.resize(frontier.size() * 3)
		var next := PackedInt32Array()
		for k in frontier.size():
			var i := frontier[k]
			var x := i % d
			var y := i / d
			var r := 0
			var g := 0
			var b := 0
			var c := 0
			for dy in range(maxi(0, y - 1), mini(d, y + 2)):
				var row := dy * d
				for dx in range(maxi(0, x - 1), mini(d, x + 2)):
					var j := row + dx
					if j != i and filled[j] != 0:
						var o := j * 3
						r += rgb[o]
						g += rgb[o + 1]
						b += rgb[o + 2]
						c += 1
			if c > 0:
				var o3 := k * 3
				new_rgb[o3] = r / c
				new_rgb[o3 + 1] = g / c
				new_rgb[o3 + 2] = b / c
		for k in frontier.size():
			var i := frontier[k]
			filled[i] = 1
			filled_count += 1
			var o3 := k * 3
			rgb[i * 3] = new_rgb[o3]
			rgb[i * 3 + 1] = new_rgb[o3 + 1]
			rgb[i * 3 + 2] = new_rgb[o3 + 2]
			var x := i % d
			var y := i / d
			for dy in range(maxi(0, y - 1), mini(d, y + 2)):
				var row := dy * d
				for dx in range(maxi(0, x - 1), mini(d, x + 2)):
					var j := row + dx
					if filled[j] == 0 and queued[j] == 0:
						queued[j] = 1
						next.append(j)
		frontier = next
	var missing := n - filled_count
	if missing > 0:
		# far away gutters the passes did not reach: use the mean chart colour
		var sr := 0
		var sg := 0
		var sb := 0
		var sc := 0
		for i in n:
			if mask[i] != 0:
				sr += rgb[i * 3]
				sg += rgb[i * 3 + 1]
				sb += rgb[i * 3 + 2]
				sc += 1
		if sc > 0:
			var mr := sr / sc
			var mg := sg / sc
			var mb := sb / sc
			for i in n:
				if filled[i] == 0:
					rgb[i * 3] = mr
					rgb[i * 3 + 1] = mg
					rgb[i * 3 + 2] = mb
	return missing


## Builds the mip-safe base colour JPEG from the source atlas + UV mask.
## Returns {jpg, covered%, gutter_dark_before, gutter_dark_after}.
func _base_texture(src: Image, uv: PackedVector2Array, idx: PackedInt32Array) -> Dictionary:
	var mask := _uv_mask(uv, idx, DIL_SIZE)
	var covered := 0
	for m in mask:
		covered += m
	var sharp := src.duplicate() as Image
	sharp.resize(BASE_SIZE, BASE_SIZE, Image.INTERPOLATE_LANCZOS)
	var sharp_b := sharp.get_data()
	var low := src.duplicate() as Image
	low.resize(DIL_SIZE, DIL_SIZE, Image.INTERPOLATE_LANCZOS)
	var rgb := low.get_data()
	var missing := _dilate(rgb, mask, DIL_SIZE)
	var dil := Image.create_from_data(DIL_SIZE, DIL_SIZE, false, Image.FORMAT_RGB8, rgb)
	dil.resize(BASE_SIZE, BASE_SIZE, Image.INTERPOLATE_BILINEAR)
	var low_b := dil.get_data()
	# compose: chart pixels keep the crisp 512 px colour, gutter pixels get the
	# dilated colour (so every mip level stays in chart colours)
	var out := PackedByteArray()
	out.resize(BASE_SIZE * BASE_SIZE * 3)
	var xmap := PackedInt32Array()
	xmap.resize(BASE_SIZE)
	for x in BASE_SIZE:
		xmap[x] = x * DIL_SIZE / BASE_SIZE
	var dark_before := 0
	var dark_after := 0
	var gutter := 0
	for y in BASE_SIZE:
		var mrow := (y * DIL_SIZE / BASE_SIZE) * DIL_SIZE
		var o := y * BASE_SIZE * 3
		for x in BASE_SIZE:
			var si := o + x * 3
			if mask[mrow + xmap[x]] != 0:
				out[si] = sharp_b[si]
				out[si + 1] = sharp_b[si + 1]
				out[si + 2] = sharp_b[si + 2]
			else:
				out[si] = low_b[si]
				out[si + 1] = low_b[si + 1]
				out[si + 2] = low_b[si + 2]
				gutter += 1
				if _lum(sharp_b[si], sharp_b[si + 1], sharp_b[si + 2]) < DARK_LUM:
					dark_before += 1
				if _lum(low_b[si], low_b[si + 1], low_b[si + 2]) < DARK_LUM:
					dark_after += 1
	var img := Image.create_from_data(BASE_SIZE, BASE_SIZE, false, Image.FORMAT_RGB8, out)
	return {
		"jpg": img.save_jpg_to_buffer(BASE_QUALITY),
		"covered": 100.0 * float(covered) / float(DIL_SIZE * DIL_SIZE),
		"gutter": gutter,
		"dark_before": dark_before,
		"dark_after": dark_after,
		"missing": missing,
	}


func _lum(r: int, g: int, b: int) -> float:
	return (0.2126 * float(r) + 0.7152 * float(g) + 0.0722 * float(b)) / 255.0


func _resized_jpg(img: Image, size: int, quality: float) -> PackedByteArray:
	var im := img.duplicate() as Image
	if im.get_width() != size or im.get_height() != size:
		im.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return im.save_jpg_to_buffer(quality)


func port_model(src: String, dst: String) -> Dictionary:
	var g := _parse_glb(src)
	if g.is_empty():
		return {"err": "not a GLB"}
	var j: Dictionary = g["j"]
	var prim: Dictionary = j["meshes"][0]["primitives"][0]
	var attrs: Dictionary = prim["attributes"]
	var mat: Dictionary = (j["materials"] as Array)[0]
	var pbr: Dictionary = mat.get("pbrMetallicRoughness", {})
	var base_img := _decode_jpg(_tex_bytes(g, pbr.get("baseColorTexture")))
	if base_img == null:
		return {"err": "no base colour texture"}
	var mr_img := _decode_jpg(_tex_bytes(g, pbr.get("metallicRoughnessTexture")))
	if mr_img == null and mat.has("occlusionTexture"):
		mr_img = _decode_jpg(_tex_bytes(g, mat.get("occlusionTexture")))
	var nrm_img := _decode_jpg(_tex_bytes(g, mat.get("normalTexture")))

	var pos := _acc_bytes(g, int(attrs["POSITION"])).to_vector3_array()
	var nrm := _acc_bytes(g, int(attrs["NORMAL"])).to_vector3_array()
	var uv := _acc_bytes(g, int(attrs["TEXCOORD_0"])).to_vector2_array()
	var idx_a: Dictionary = j["accessors"][int(prim["indices"])]
	var ib := _acc_bytes(g, int(prim["indices"]))
	var idx := PackedInt32Array()
	idx.resize(int(idx_a["count"]))
	if int(idx_a["componentType"]) == 5123:
		for k in idx.size():
			idx[k] = ib.decode_u16(k * 2)
	else:
		for k in idx.size():
			idx[k] = ib.decode_u32(k * 4)

	# ---- LOD: take the lowest-detail LOD whose error stays small
	var im := ImporterMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, "", 0)
	im.generate_lods(25.0, 60.0, [])
	var lc := im.get_surface_lod_count(0)
	var use_idx: PackedInt32Array = idx
	for i in lc:
		var li := im.get_surface_lod_indices(0, i) as PackedInt32Array
		if im.get_surface_lod_size(0, i) <= MAX_LOD_ERROR and li.size() / 3 >= MIN_TRIS:
			use_idx = li
	var remap := {}
	var nv := PackedVector3Array()
	var nn := PackedVector3Array()
	var nu := PackedVector2Array()
	for k in use_idx:
		if not remap.has(k):
			remap[k] = nv.size()
			nv.append(pos[k])
			nn.append(nrm[k])
			nu.append(uv[k])
	var ni := PackedInt32Array()
	ni.resize(use_idx.size())
	for k in use_idx.size():
		ni[k] = int(remap[use_idx[k]])

	# ---- textures
	var base_res := _base_texture(base_img, nu, ni)
	var base_jpg: PackedByteArray = base_res["jpg"]
	var mr_jpg := _resized_jpg(mr_img, PBR_SIZE, MR_QUALITY) if mr_img != null else PackedByteArray()
	var normal_jpg := _resized_jpg(nrm_img, PBR_SIZE, NORMAL_QUALITY) if nrm_img != null else PackedByteArray()

	# ---- buffers
	var pos_bytes := nv.to_byte_array()
	var nrm_bytes := nn.to_byte_array()
	var uv_bytes := nu.to_byte_array()
	var idx_bytes := PackedByteArray()
	var use16 := nv.size() <= 65535
	if use16:
		idx_bytes.resize(ni.size() * 2)
		for k in ni.size():
			idx_bytes.encode_u16(k * 2, ni[k])
	else:
		idx_bytes = ni.to_byte_array()
	var blobs: Array = [pos_bytes, nrm_bytes, uv_bytes, idx_bytes, base_jpg]
	var targets: Array = [34962, 34962, 34962, 34963, 0]
	var tex_bv: Array = [4]          # bufferView of the base colour image
	var mat_idx := 1
	if not mr_jpg.is_empty():
		tex_bv.append(blobs.size())
		blobs.append(mr_jpg)
		targets.append(0)
	var normal_bv := -1
	if not normal_jpg.is_empty():
		normal_bv = blobs.size()
		blobs.append(normal_jpg)
		targets.append(0)
	var bin := PackedByteArray()
	var views: Array = []
	for bi in blobs.size():
		while bin.size() % 4 != 0:
			bin.append(0)
		var off := bin.size()
		bin.append_array(blobs[bi])
		var vd := {"buffer": 0, "byteOffset": off, "byteLength": (blobs[bi] as PackedByteArray).size()}
		if int(targets[bi]) != 0:
			vd["target"] = int(targets[bi])
		views.append(vd)
	var pmin := [1e9, 1e9, 1e9]
	var pmax := [-1e9, -1e9, -1e9]
	for v in nv:
		for a in 3:
			pmin[a] = minf(pmin[a], v[a])
			pmax[a] = maxf(pmax[a], v[a])
	var accessors: Array = [
		{"bufferView": 0, "componentType": 5126, "count": nv.size(), "type": "VEC3", "min": pmin, "max": pmax},
		{"bufferView": 1, "componentType": 5126, "count": nn.size(), "type": "VEC3"},
		{"bufferView": 2, "componentType": 5126, "count": nu.size(), "type": "VEC2"},
		{"bufferView": 3, "componentType": 5123 if use16 else 5125, "count": ni.size(), "type": "SCALAR"},
	]
	# images / textures: 0 = base colour
	var images: Array = [{"mimeType": "image/jpeg", "bufferView": tex_bv[0]}]
	var textures: Array = [{"sampler": 0, "source": 0}]
	# metallicFactor stays 0: the game's dungeon has no sky or reflection probe,
	# so a metallic surface (the WeAreHack sources have 0.7 on the knight armour)
	# would lose its diffuse light and render dark. The source ORM map is still
	# used for its roughness (G) and occlusion (R) channels.
	var pbr_out := {
		"baseColorFactor": [1, 1, 1, 1],
		"metallicFactor": 0.0,
		"roughnessFactor": 1.0 if not mr_jpg.is_empty() else 0.85,
		"baseColorTexture": {"index": 0},
	}
	var mat_out := {"pbrMetallicRoughness": pbr_out, "doubleSided": true}
	if not mr_jpg.is_empty():
		# the source ORM map: R = occlusion, G = roughness, B = metallic (unused)
		images.append({"mimeType": "image/jpeg", "bufferView": tex_bv[1]})
		var mr_ti := textures.size()
		textures.append({"sampler": 0, "source": mr_ti})
		pbr_out["metallicRoughnessTexture"] = {"index": mr_ti}
		mat_out["occlusionTexture"] = {"index": mr_ti, "strength": 1.0}
	if normal_bv >= 0:
		images.append({"mimeType": "image/jpeg", "bufferView": normal_bv})
		var n_ti := textures.size()
		textures.append({"sampler": 0, "source": n_ti})
		mat_out["normalTexture"] = {"index": n_ti, "scale": 1.0}
	var gltf := {
		"asset": {"version": "2.0", "generator": "Living Dungeon model port (port_models.gd)"},
		"scene": 0,
		"scenes": [{"nodes": [0]}],
		"nodes": [{"mesh": 0, "name": "Figure"}],
		"meshes": [{"primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
		"materials": [mat_out],
		"textures": textures,
		"images": images,
		"samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}],
		"accessors": accessors,
		"bufferViews": views,
		"buffers": [{"byteLength": bin.size()}],
	}
	while bin.size() % 4 != 0:
		bin.append(0)
	var jb := JSON.stringify(gltf).to_utf8_buffer()
	while jb.size() % 4 != 0:
		jb.append(32)
	var total := 12 + 8 + jb.size() + 8 + bin.size()
	var out := PackedByteArray()
	out.resize(total)
	out.encode_u32(0, 0x46546C67)       # "glTF"
	out.encode_u32(4, 2)
	out.encode_u32(8, total)
	out.encode_u32(12, jb.size())
	out.encode_u32(16, 0x4E4F534A)      # "JSON"
	out.encode_u32(20 + jb.size(), bin.size())
	out.encode_u32(24 + jb.size(), 0x004E4942)   # "BIN\0"
	for i in jb.size():
		out[20 + i] = jb[i]
	for i in bin.size():
		out[28 + jb.size() + i] = bin[i]
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		return {"err": "cannot write " + dst}
	f.store_buffer(out)
	f.close()
	var gutter: int = int(base_res["gutter"])
	print("PORT %s verts %d tris %d | %.0f KB (base %d, mr %d, normal %d KB) | charts %.1f%% gutter %d px, gutter dark %d -> %d, far fill %d" % [
		dst.get_file(), nv.size(), ni.size() / 3, total / 1024.0, base_jpg.size() / 1024, mr_jpg.size() / 1024, normal_jpg.size() / 1024,
		float(base_res["covered"]), gutter, int(base_res["dark_before"]), int(base_res["dark_after"]), int(base_res["missing"])])
	return {"err": "", "bytes": total}
