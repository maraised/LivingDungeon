extends SceneTree

func _initialize() -> void:
	print("NHHost exists: ", ClassDB.class_exists("NHHost"))
	if not ClassDB.class_exists("NHHost"):
		quit(1)
		return
	var h = ClassDB.instantiate("NHHost")
	var dir := "/tmp/nhgame"
	var probe := dir + "/probe.txt"
	DirAccess.remove_absolute(probe)
	var ok: bool = h.start(dir, probe, "name:Tester,number_pad:0,!hitpointbar,showexp,time,autopickup,pickup_types:$")
	print("start: ", ok)
	var out := ""
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2500:
		await create_timer(0.1).timeout
		var s: String = h.poll()
		out += s
	print("bytes: ", out.length(), " alive: ", h.alive())
	print("contains prompt: ", out.find("race, role") >= 0)
	h.feed("y")
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2000:
		await create_timer(0.1).timeout
		h.poll()
	h.feed("y")
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2500:
		await create_timer(0.1).timeout
		h.poll()
	h.feed(" ")
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2500:
		await create_timer(0.1).timeout
		h.poll()
	print("probe exists: ", FileAccess.file_exists(probe))
	h.feed("l")
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1500:
		await create_timer(0.1).timeout
		h.poll()
	if FileAccess.file_exists(probe):
		var f := FileAccess.open(probe, FileAccess.READ)
		var txt := f.get_as_text()
		for line in txt.split("\n"):
			if line.begins_with("hero") or line.begins_with("level"):
				print(line)
	h.stop()
	print("alive after stop: ", h.alive())
	quit(0)
