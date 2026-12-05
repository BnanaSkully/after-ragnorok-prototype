extends SceneTree
const H := preload("res://tests/helpers.gd")
# Sunna's Court on screen (court.gd): the Sunna panel with the court (positions,
# her moods, Gift / Whisper / Petition, her trial) and the Whisper... pop-up.
# Saved to $S as court_*.png. Needs a window (not --headless):
#   S=/tmp/shots xvfb-run -a -s "-screen 0 1152x648x24" godot --rendering-driver opengl3 --script tests/court_screenshot.gd
var m
func click_at(pos: Vector2) -> void:
	Input.warp_mouse(pos)
	for i in 3: await process_frame
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT; e.pressed = pressed; e.position = pos; e.global_position = pos
		Input.parse_input_event(e)
		for i in 3: await process_frame
func click_button(b: Button) -> void:
	await click_at(b.get_global_rect().get_center())
func shot(file: String) -> void:
	Input.warp_mouse(Vector2(40, 620))
	for i in 3: await process_frame
	m.hover_cell = HexMap.NO_CELL; m.hover_pos = Vector2(-1, -1); m.queue_redraw()
	for i in 3: await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("S"), file])
func _initialize() -> void:
	seed(12)
	m = load("res://main.tscn").instantiate()
	root.add_child(m)
	for i in 3: await process_frame
	var s = m.state
	for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][0]["effects"])
	s.start_landing()
	s.try_land(H.landing_spots(s)[0])
	while s.turn < 12:
		H.answer_choices(s)
		s.end_turn()
		if s.has_pending_offer(): s.pending_relation().answer(false)
	H.answer_choices(s)
	var greek = s.ais[2]; var celtic = s.ais[1]
	s.daughter.join(s.player); s.player.favour = 6; greek.favour = 7; s.ais[0].favour = 4; celtic.favour = 5
	s.player.gold = 40
	s.ai_declare_war(celtic, s.ais[0], "test")
	s.court.wounded_skoll(greek)
	s.court.update_voice()
	s.court.last_trial = -100
	s.court.check_trial()
	print("trial: %s, pop-up: %s" % [s.court.trial_on(), s.pending_choices.map(func(c): return c["title"])])
	m.refresh()
	for i in 5: await process_frame
	await shot("court_trial_popup")
	s.answer_choice(1) # Not yet
	m.refresh()
	await click_button(m.icon_buttons["sunna"])
	print("sunna panel size %s" % m.panels["sunna"].size)
	await shot("court_panel")
	await click_button(m.whisper_button)
	await shot("court_whisper")
	print("whisper panel size %s" % m.whisper_panel.size)
	quit()
