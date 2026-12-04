extends SceneTree
# The island map (GDD build step 2) on screen: the Landing on your own island,
# then turn 12 of a Short game with every hex shown (the roots have reached the
# middle island and Sköll has crossed), in 2D and in 3D (whole map, and close on
# a root bridge). Shots: islands_landing_2d.png, islands_2d.png, islands_3d.png,
# islands_root_3d.png, islands_settings.png.
# Run: S=<dir> xvfb-run -a -s "-screen 0 1152x648x24" godot --rendering-driver opengl3 --script tests/island_screenshot.gd
const H := preload("res://tests/helpers.gd")
var failed := false

func shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(OS.get_environment("S").path_join(file))

func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	failed = failed or not ok

func _initialize() -> void:
	seed(7)
	GameState.next_map = GameState.MapType.ISLANDS
	var m = load("res://main.tscn").instantiate()
	root.add_child(m)
	for i in 3: await process_frame
	var s = m.state
	check(s.map_type == GameState.MapType.ISLANDS, "a new game on the island map")
	for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][0]["effects"])
	s.start_landing()
	m.refresh()
	for i in 3: await process_frame
	await shot("islands_landing_2d.png")
	var spots := H.landing_spots(s)
	check(spots.all(func(c): return s.island_of.get(c, -1) == s.player_island), "every landing spot is on your own island (%d spots)" % spots.size())
	s.try_land(spots[0])
	var guard := 0
	while s.turn < 12 and not s.game_over and guard < 30:
		guard += 1
		H.answer_choices(s)
		s.end_turn()
		if s.has_pending_offer(): s.pending_relation().answer(false)
	H.answer_choices(s)
	for c in s.terrain: s.player.explored[c] = true
	s.update_sight(); m.refresh()
	for i in 5: await process_frame
	var root_hex: Vector2i = s.middle_roots[s.player_island][0]
	var tip: Array = m.hex_tooltip(root_hex)
	check(tip.any(func(l): return "root of Yggdrasil" in l), "a root bridge's tooltip: %s" % " / ".join(tip))
	await shot("islands_2d.png")
	m.toggle_3d()
	var v = m.view_3d
	var mid: Vector3 = v.cell_position(Vector2i(HexMap.COLS / 2, HexMap.ROWS / 2))
	v.cam_target = mid; v.cam_distance = 34.0; v.place_camera()
	for i in 20: await process_frame
	await shot("islands_3d.png")
	v.cam_target = v.cell_position(root_hex); v.cam_distance = 9.0; v.place_camera()
	for i in 20: await process_frame
	await shot("islands_root_3d.png")
	m.open_panel = "settings"; m.refresh()
	for i in 3: await process_frame
	check("Islands" in m.map_button.text and "Short" in m.speed_button.text, "Settings show the map and speed: %s / %s" % [m.map_button.text, m.speed_button.text])
	await shot("islands_settings.png")
	GameState.next_map = GameState.MapType.CLASSIC
	print("ALL OK" if not failed else "SOME CHECKS FAILED")
	quit()
