extends SceneTree
## Small helper used while checking screenshots:
##   godot --headless --script tools/crop_image.gd -- in.png out.png x y w h [scale]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 6:
		print("usage: in.png out.png x y w h [scale]")
		quit(1)
		return
	var img := Image.load_from_file(args[0])
	if img == null:
		print("crop: could not load ", args[0])
		quit(1)
		return
	var x := int(args[2])
	var y := int(args[3])
	var w := int(args[4])
	var h := int(args[5])
	var k := int(args[6]) if args.size() > 6 else 1
	var region := img.get_region(Rect2i(x, y, w, h))
	if k != 1:
		region.resize(w * k, h * k, Image.INTERPOLATE_LANCZOS)
	region.save_png(args[1])
	print("crop: saved ", args[1])
	quit(0)
