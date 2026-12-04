# Shared bits for the test scripts (use: const H := preload("res://tests/helpers.gd")).

# Answers every waiting ruin/event pop-up with an affordable option
# (random, or always the first one).
static func answer_choices(s, random := true) -> int:
	var answered := 0
	while s.has_pending_choice():
		var opts: Array = s.pending_choices[0]["options"]
		var ok := []
		for i in opts.size():
			if s.can_afford(opts[i]["effects"]):
				ok.append(i)
		s.answer_choice(ok.pick_random() if random else ok[0])
		answered += 1
	return answered

# Every hex the player could land on.
static func landing_spots(s) -> Array:
	var spots := []
	for r in HexMap.ROWS:
		for c in HexMap.COLS:
			if s.can_land_at(Vector2i(c, r)):
				spots.append(Vector2i(c, r))
	return spots

# Makes the whole map plains: for tests that place units on fixed hexes and
# check one rule exactly (random terrain would block or change them).
static func flatten(s) -> void:
	for c in s.terrain:
		s.terrain[c] = Terrain.Type.PLAINS

# How many games a simulation plays: the number asked for, or fewer when the
# GAMES environment variable is set (quick runs while building, e.g. GAMES=50).
# Averages divide by this number; totals printed in quick mode are smaller.
static func games(full: int) -> int:
	var quick := OS.get_environment("GAMES")
	if quick != "" and int(quick) < full:
		print("(quick mode: %d games instead of %d)" % [int(quick), full])
		return int(quick)
	return full

# Measuring on the island map or another speed: MAP=islands and SPEED=normal
# (or long) make every game main.tscn starts from now on use them. Call it
# before the full-game part of a test (rule checks on fixed hexes stay on the
# classic map they were written for).
static func use_env_map() -> void:
	if OS.get_environment("MAP") == "islands":
		GameState.next_map = GameState.MapType.ISLANDS
		print("(island map)")
	var sp := OS.get_environment("SPEED")
	if sp == "normal":
		GameState.next_speed = GameSpeed.Speed.NORMAL
	elif sp == "long":
		GameState.next_speed = GameSpeed.Speed.LONG
	if sp != "":
		print("(speed %s)" % sp)

# The island map's racer (crater_test, active_sunna): while Sunna waits in
# the crater, every unit not guarding the city heads for the root's foot, then
# Sunna, and tries to persuade her from next to her.
static func race(s) -> void:
	answer_choices(s)
	if s.has_pending_offer(): s.pending_relation().answer(false)
	if not s.daughter.at_crater:
		return
	if s.player.scout_count() < GameState.MAX_SCOUTS:
		s.player_build_scout() # a second envoy
	for u in s.player.units.duplicate():
		if not u in s.player.units or u.pos == s.player.city_pos and not u.is_scout():
			continue
		var guard := 0
		while u in s.player.units and u.moves > 0 and s.daughter.at_crater and guard < 4:
			guard += 1
			if HexMap.is_neighbour(u.pos, s.daughter.pos):
				s.player_unit_act(u, s.daughter.pos)
				answer_choices(s)
				break
			var step: Vector2i = s.step_toward(u.pos, s.daughter.pos, s.player)
			if step == HexMap.NO_CELL and s.root_foot(s.player) != u.pos and s.turn < GameSpeed.roots_reach_centre():
				step = s.step_toward(u.pos, s.root_foot(s.player), s.player)
			if step == HexMap.NO_CELL or not s.player_unit_act(u, step):
				break
			answer_choices(s)
