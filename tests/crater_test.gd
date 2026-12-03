extends SceneTree
const H := preload("res://tests/helpers.gd")

# The meteor, the crater and the ward of light (GDD build step 3; the island
# map only). Part 1: each rule on a set-up island game. Part 2: full Short
# island games, two players: a passive one that never moves its units, and a
# racer that sends its army and scout to the root's foot when the meteor
# falls and on to Sunna when the root lands. Counts who wins her, when, how
# often her ward is hit and how often Sköll swallows her, and looks for
# impossible states.

var problems := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		problems += 1
		if problems <= 12:
			print("PROBLEM: " + what)

func island_game(g: int) -> GameState:
	var s := GameState.new(GameSpeed.Speed.SHORT, GameState.MapType.ISLANDS)
	s.start_crossing()
	for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][(g >> step) & 1]["effects"])
	s.start_landing()
	var spots := H.landing_spots(s)
	s.try_land(spots[(g * 7) % spots.size()])
	return s

func play_turn(s: GameState) -> void:
	H.answer_choices(s)
	if s.has_pending_offer(): s.pending_relation().answer(false)
	s.end_turn()
	if s.has_pending_offer(): s.pending_relation().answer(false)

# The racer: every unit not guarding the city heads for the root's foot, then
# Sunna, and tries to persuade her from next to her.
func race(s: GameState) -> void:
	H.answer_choices(s)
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
				H.answer_choices(s)
				break
			var step := s.step_toward(u.pos, s.daughter.pos, s.player)
			if step == HexMap.NO_CELL and s.root_foot(s.player) != u.pos and s.turn < GameSpeed.roots_reach_centre():
				step = s.step_toward(u.pos, s.root_foot(s.player), s.player)
			if step == HexMap.NO_CELL or not s.player_unit_act(u, step):
				break
			H.answer_choices(s)

func _initialize() -> void:
	await process_frame
	var meteor := 0
	seed(5)
	var s := island_game(1)
	meteor = GameSpeed.meteor_turn()
	print("Short speed on the island map: meteor on turn %d, roots reach the middle island on %d, Sköll crosses on %d" % [meteor, GameSpeed.roots_reach_centre(), GameSpeed.skoll_arrival()])
	# 1. Before the meteor nobody knows of her; it falls on the beat
	check(s.daughter.not_fallen() and s.daughter.holder == null, "she has a protector before the meteor")
	check(not s.messages.any(func(m): return SunDaughter.NAME in m), "a Sunna message at the Landing")
	while s.turn < meteor - 1: play_turn(s)
	check(s.daughter.not_fallen() and s.crater == HexMap.NO_CELL, "the meteor fell early")
	play_turn(s)
	var d := s.daughter
	print("1. turn %d: fallen=%s, at the crater=%s (expect true), ward %d (expect %d), crater %s = middle island %s" % [s.turn, not d.not_fallen(), d.at_crater, d.ward, SunDaughter.WARD_HITS, s.crater, s.middle_island])
	check(d.at_crater and d.is_rogue() and d.pos == s.crater and d.ward == SunDaughter.WARD_HITS, "she isn't waiting in the crater")
	for f in s.factions:
		check(f.explored.has(s.crater) and s.can_see(f, s.crater), "the %s can't see the crater" % f.name)
	check(s.crater_land().all(func(c): return not s.is_ash(c)), "ash on the crater land")
	# 2. Crater land: an outpost there however far from your city, +CRATER_FOOD Food
	var spot: Vector2i = s.crater_land().filter(func(c): return c != s.crater and s.passable(c) and not s.ruins.any(func(r): return r["cell"] == c)).front()
	var u: Unit = s.player.add_unit(spot) # (a unit there so the hex is in sight)
	s.update_sight()
	s.player.industry = 50
	H.answer_choices(s)
	if s.has_pending_offer(): s.pending_relation().answer(false)
	var food0 := s.food_change(s.player)
	var far := HexMap.hex_distance(spot, s.player.city_pos)
	var built := s.player_build_outpost(spot)
	print("2. outpost on crater land %d hexes from your city (range %d): built=%s (expect true), Food %d -> %d (expect +%d or more)" % [far, GameState.OUTPOST_RANGE, built, food0, s.food_change(s.player), GameState.CRATER_FOOD])
	check(built and s.food_change(s.player) >= food0 + GameState.CRATER_FOOD, "crater outpost")
	check(not s.can_place_outpost(s.player, s.crater), "an outpost allowed on the crater itself")
	s.player.outposts.clear()
	s.player.remove_unit(u)
	# 3. The ward: Sköll reaching her is thrown back to his island, twice; then he swallows her
	var sk := s.skoll
	while s.turn < GameSpeed.skoll_arrival(): play_turn(s)
	if d.at_crater:
		print("3. turn %d: Sköll crossed: on his island=%s (expect false), %d from her, hunting %s" % [s.turn, sk.on_island, HexMap.hex_distance(sk.pos, d.pos), sk.target_text()])
		var hits := []
		var guard := 0
		while d.at_crater and guard < 20 and not s.game_over:
			guard += 1
			var ward0 := d.ward
			# (keep the AIs away so the ward is what this checks)
			for f in s.ais:
				for au in f.units.duplicate():
					if s.island_of.get(au.pos, -1) == IslandMap.MIDDLE: f.remove_unit(au)
			play_turn(s)
			if d.ward < ward0:
				hits.append(s.turn)
				check(sk.on_island and sk.pos == s.skoll_den, "the ward didn't throw him back to his island")
				check(sk.cross_turn == s.turn + GameSpeed.span(Skoll.WARD_RECOVER), "he comes again on the wrong turn")
		print("   ward hit on turns %s (expect %d hits, %d turns apart or more), swallowed on turn %d: %s (expect true)" % [hits, SunDaughter.WARD_HITS, Skoll.WARD_RECOVER + 1, s.turn, d.is_swallowed()])
		check(hits.size() == SunDaughter.WARD_HITS and d.is_swallowed(), "the ward didn't hold twice then break")
	# 4. Persuading her at the crater
	seed(6)
	s = island_game(2)
	while s.turn < meteor: play_turn(s)
	d = s.daughter
	var next_to: Vector2i = HexMap.neighbours(d.pos).filter(func(c): return s.passable(c) and not s.is_blocked(c)).front()
	u = s.player.add_unit(next_to)
	s.player.favour = SunDaughter.MAX_FAVOUR # (100%)
	s.player_unit_act(u, d.pos)
	print("4. a unit beside her, Favour 10: she shelters with you=%s, at the crater=%s (expect true, false), unit still beside the crater=%s" % [d.shelters_with(s.player), d.at_crater, u.pos == next_to])
	check(d.shelters_with(s.player) and not d.at_crater, "persuading her at the crater")
	while s.turn < GameSpeed.skoll_arrival(): play_turn(s)
	print("   Sköll crosses on turn %d with her gone: hunting %s (expect a city)" % [s.turn, s.skoll.target_text()])
	check(s.skoll.target != null, "Sköll hunts nobody")
	# 5. The classic map keeps the old rule: she chooses at the Landing
	var c := GameState.new()
	c.start_crossing(); c.start_landing()
	check(c.daughter.holder != null and not c.daughter.not_fallen(), "classic map: she didn't choose at the Landing")
	print("5. classic map: she chose the %s at the Landing (expect someone)" % (c.daughter.holder.name if c.daughter.holder else "nobody"))

	# Part 2: full games
	for racer in ([true] if OS.get_environment("RACER_ONLY") != "" else [false, true]):
		var n := H.games(300)
		var won := {"you": 0, "an AI": 0, "swallowed at the crater": 0, "nobody by the end": 0}
		var won_turn := 0.0; var won_n := 0
		var hits := 0.0; var crater_outposts := 0.0; var ai_crater_outposts := 0.0
		var ends := {}
		for g in n:
			seed(9000 + g)
			s = island_game(g)
			d = s.daughter
			var winner := ""
			while not s.game_over:
				var was_at := d.at_crater
				var ward0 := d.ward
				if racer: race(s)
				if was_at and not d.at_crater and winner == "" and d.holder == s.player:
					winner = "you" # (won by your unit this turn)
					won_turn += s.turn; won_n += 1
				play_turn(s)
				if was_at and d.ward < ward0: hits += ward0 - d.ward
				if was_at and not d.at_crater and winner == "":
					won_turn += s.turn; won_n += 1
					if d.is_swallowed(): winner = "swallowed at the crater"
					elif d.holder == s.player: winner = "you"
					else: winner = "an AI"
				if s.turn == 25:
					crater_outposts += s.player.outposts.filter(func(o): return s.is_crater_land(o)).size()
					for f in s.ais: ai_crater_outposts += f.outposts.filter(func(o): return s.is_crater_land(o)).size()
				# impossible states
				check(not (d.at_crater and d.holder != null), "game %d: at the crater with a protector" % g)
				check(not (d.at_crater and d.pos != s.crater), "game %d: at the crater but somewhere else" % g)
				check(d.ward >= 0, "game %d: the ward below 0" % g)
				check(s.turn <= GameSpeed.meteor_turn() or not d.not_fallen(), "game %d: no meteor" % g)
				for f in s.factions:
					for fu in f.units:
						check(s.passable(fu.pos) and fu.pos != d.pos, "game %d: a unit on water, mountains or on her" % g)
				for cc in s.crater_land():
					check(not s.is_ash(cc), "game %d: ash on the crater land" % g)
			if winner == "":
				winner = "nobody by the end"
			won[winner] += 1
			ends[s.end_title] = ends.get(s.end_title, 0) + 1
		print("%s player, %d games: who won her at the crater %s; on turn %.1f on average; ward hits %.2f a game; crater outposts on turn 25: yours %.2f, the AIs' %.2f" % ["Racing" if racer else "Passive", n, won, won_turn / maxf(1, won_n), hits / n, crater_outposts / n, ai_crater_outposts / n])
		print("   Endings: %s" % ends)
	print("problems: %d (expect 0)" % problems)
	quit()
