extends SceneTree
const H := preload("res://tests/helpers.gd")
# The terrain tile kit in a real game (seed 11, turn 16, like mood3d_screenshot.gd):
# close-ups of dead land under ash (tilekit_dead.png), green hills (tilekit_hills.png)
# a stretch of plains and forest showing their different layouts (tilekit_land.png),
# shore rocks and reeds by water (tilekit_shore.png) and the board's basalt edge (tilekit_edge.png).
# Needs a window (not --headless). Saved to $S.
var m
func shot(file: String) -> void:
	for i in 5: await process_frame
	root.get_texture().get_image().save_png("%s/%s" % [OS.get_environment("S"), file])
# The explored hex of this land nearest the player's city (or NO_CELL).
func nearest(s, test: Callable) -> Vector2i:
	var best := HexMap.NO_CELL
	for c in s.terrain:
		if s.player_has_explored(c) and test.call(c):
			if best == HexMap.NO_CELL or HexMap.hex_distance(c, s.player.city_pos) < HexMap.hex_distance(best, s.player.city_pos):
				best = c
	return best
func look(cell: Vector2i, distance: float, file: String) -> void:
	if cell == HexMap.NO_CELL:
		print("nothing for ", file)
		return
	var v = m.view_3d
	v.cam_target = v.cell_position(cell); v.cam_distance = distance; v.place_camera()
	await shot(file)
	print(file, " at ", cell, " shows ", v.tile_key(cell))
func _initialize() -> void:
	seed(11)
	m = load("res://main.tscn").instantiate()
	root.add_child(m)
	for i in 3: await process_frame
	var s = m.state
	for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][0]["effects"])
	s.start_landing()
	var spots: Array = H.landing_spots(s)
	spots.sort_custom(func(a, b): return absi(a.x - 7) + absi(a.y - 5) < absi(b.x - 7) + absi(b.y - 5))
	s.try_land(spots[0])
	s.update_sight(); m.refresh()
	m.toggle_3d()
	while s.turn <= 15 and not s.game_over:
		H.answer_choices(s)
		s.end_turn()
		if s.has_pending_offer(): s.pending_relation().answer(false)
		H.answer_choices(s)
		s.reveal_area(s.player, s.player.city_pos, mini(2 + int(s.turn / 3.0), 7))
		s.update_sight()
	m.refresh()
	for i in 30: await process_frame
	await look(nearest(s, func(c): return s.is_ash(c)), 6.0, "tilekit_dead.png")
	await look(nearest(s, func(c): return s.terrain[c] == Terrain.Type.HILLS and not s.is_ash(c)), 6.0, "tilekit_hills.png")
	await look(s.player.city_pos + Vector2i(2, 2), 11.0, "tilekit_land.png")
	await look(nearest(s, func(c): return s.terrain[c] == Terrain.Type.WATER), 6.0, "tilekit_shore.png")
	var v = m.view_3d
	v.cam_target = v.cell_position(Vector2i(0, HexMap.ROWS - 1)); v.cam_distance = 10.0; v.place_camera()
	await shot("tilekit_edge.png")
	quit()
