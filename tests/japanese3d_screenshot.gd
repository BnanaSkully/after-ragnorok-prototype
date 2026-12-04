extends SceneTree
const H := preload("res://tests/helpers.gd")
# The Japanese people's own models in the 3D view (Nathan's Meshy models): their city
# shows the shrine tile, their army the samurai, their scout the archer, their outpost
# the small shrine. Other peoples keep the Norse models.
# Needs a window (not --headless). Saved to $S.
var m
var ok := true
func check(cond: bool, what: String) -> void:
	print(("OK   " if cond else "FAIL ") + what)
	ok = ok and cond
func shot(file: String) -> void:
	for i in 3: await process_frame
	root.get_texture().get_image().save_png("%s/%s" % [OS.get_environment("S"), file])
func _initialize() -> void:
	seed(11)
	m = load("res://main.tscn").instantiate()
	root.add_child(m)
	for i in 3: await process_frame
	var s = m.state
	for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][0]["effects"])
	s.start_landing()
	s.try_land(H.landing_spots(s)[0])
	var jp: Faction = null
	for f in s.factions:
		if f.name == "Japanese": jp = f
	var home: Vector2i = jp.city_pos
	# an army in the city, a scout beside it and an outpost two hexes out
	var free: Array = []
	for n in HexMap.neighbours(home):
		if s.passable(n) and s.unit_at(n) == null: free.append(n)
	for u in jp.units:
		if u.is_scout(): u.pos = free[0]
		else: u.pos = home
	var out := HexMap.NO_CELL
	for n in HexMap.neighbours(free[1]):
		if s.passable(n) and n != home and HexMap.hex_distance(n, home) == 2 and s.unit_at(n) == null:
			out = n
			break
	jp.outposts.append(out)
	s.reveal_area(s.player, home, 3)
	# the player's scout watches from beside their city, so all of it is in sight
	for u in s.player.units:
		if u.is_scout(): u.pos = free[2]
	s.update_sight(); m.refresh()
	m.toggle_3d()
	var v = m.view_3d
	for i in 30: await process_frame
	check(v.tile_key(home) == "settlement_jp", "their city shows the shrine tile (%s)" % v.tile_key(home))
	var kinds := {}
	for u in jp.units:
		if v.figures.has(u): kinds[u.is_scout()] = v.figures[u].get_meta("scene").resource_path.get_file()
	check(kinds.get(false, "") == "samurai_jp.glb", "their army is the samurai (%s)" % kinds.get(false, "not seen"))
	check(kinds.get(true, "") == "archer_jp.glb", "their scout is the archer (%s)" % kinds.get(true, "not seen"))
	check(v.outpost_models.has(out) and v.outpost_models[out].get_meta("scene").resource_path.ends_with("outpost_jp.glb"), "their outpost is the small shrine")
	for u in s.player.units:
		if v.figures.has(u):
			check(v.figures[u].get_meta("scene").resource_path.ends_with("warrior.glb") or v.figures[u].get_meta("scene").resource_path.ends_with("scout.glb"), "the player's units keep the Norse models")
			break
	var anim: AnimationPlayer = v.figures[jp.units[0]].find_child("AnimationPlayer", true, false)
	check(anim != null and anim.has_animation("idle") and anim.has_animation("walk"), "the samurai has idle and walk")
	v.cam_target = v.cell_position(home); v.cam_distance = 6.0; v.place_camera()
	for i in 20: await process_frame
	await shot("japanese3d_city.png")
	v.cam_target = v.cell_position(out); v.cam_distance = 5.0; v.place_camera()
	for i in 20: await process_frame
	await shot("japanese3d_outpost.png")
	v.cam_target = v.cell_position(home); v.cam_distance = 12.0; v.place_camera()
	for i in 20: await process_frame
	await shot("japanese3d_wide.png")
	print("ALL OK" if ok else "FAILED")
	quit()
