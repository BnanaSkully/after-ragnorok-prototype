extends SceneTree
# The meteor, the crater and the ward of light (GDD build step 3) on screen:
# a Short island game just after the meteor falls, in 2D (whole map and the
# goal line) and in 3D (close on the crater: the ward's dome and its light).
# Shots: crater_2d.png, crater_3d.png, crater_sunna_panel.png.
# Run: S=<dir> xvfb-run -a -s "-screen 0 1152x648x24" godot --rendering-driver opengl3 --script tests/crater_screenshot.gd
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
	for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][0]["effects"])
	s.start_landing()
	s.try_land(H.landing_spots(s)[0])
	check(s.daughter.not_fallen(), "before the meteor nobody knows of her")
	check("Nobody knows" in m.sunna_line(), "the Sunna panel before the meteor: %s" % m.sunna_line())
	var guard := 0
	while s.turn < GameSpeed.meteor_turn() and not s.game_over and guard < 30:
		guard += 1
		H.answer_choices(s)
		s.end_turn()
		if s.has_pending_offer(): s.pending_relation().answer(false)
	H.answer_choices(s)
	check(s.daughter.at_crater, "turn %d: she waits in the crater" % s.turn)
	for c in s.terrain: s.player.explored[c] = true
	s.update_sight(); m.refresh()
	for i in 5: await process_frame
	var tip: Array = m.hex_tooltip(s.crater)
	check(tip.any(func(l): return "ward" in l), "the crater's tooltip: %s" % " / ".join(tip))
	var land: Vector2i = s.crater_land().filter(func(c): return c != s.crater and HexMap.hex_distance(c, s.crater) == 2).front()
	var tip2: Array = m.hex_tooltip(land)
	check(tip2.any(func(l): return "crater" in l), "crater land's tooltip: %s" % " / ".join(tip2))
	var goal: String = m.goal_line()[0]
	check("crater" in goal or "Sunna" in goal, "the goal line: %s" % goal)
	await shot("crater_2d.png")
	m.open_panel = "sunna"; m.refresh()
	for i in 3: await process_frame
	await shot("crater_sunna_panel.png")
	m.open_panel = ""; m.refresh()
	m.toggle_3d()
	var v = m.view_3d
	v.cam_target = v.cell_position(s.crater); v.cam_distance = 11.0; v.place_camera()
	for i in 20: await process_frame
	check(v.ward_dome != null and v.ward_dome.visible, "the ward's dome shows in 3D")
	await shot("crater_3d.png")
	GameState.next_map = GameState.MapType.CLASSIC
	print("ALL OK" if not failed else "SOME CHECKS FAILED")
	quit()
