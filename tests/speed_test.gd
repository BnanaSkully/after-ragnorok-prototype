extends SceneTree
const H := preload("res://tests/helpers.gd")

# Game speeds (game_speed.gd): Short 40, Normal 160, Long 240 turns.
# Part 1: the helpers (beats stretch with the length, spans and costs with PACE).
# Part 2: whole games by a passive player at each speed: how long they last,
# how they end, Sköll's returns and Strength, ash, armies, and impossible states.
# MAP=islands plays them on the island map (default: the map GameState.new() makes).

func _initialize() -> void:
	await process_frame
	for sp in [GameSpeed.Speed.SHORT, GameSpeed.Speed.NORMAL, GameSpeed.Speed.LONG]:
		GameSpeed.current = sp
		print("1. %s: length %d, Sköll arrives %d (Short 14), Sunna may rise from %d (Short 20), oath %d turns (Short 10), army %d Industry (Short 5), season every %d from %d" % [GameSpeed.name_of(sp), GameSpeed.length(), GameSpeed.at(Skoll.ARRIVAL_TURN), GameSpeed.at(GameState.RISE_TURN), GameSpeed.span(Diplomacy.PACT_LENGTH), GameSpeed.cost(GameState.UNIT_COST), GameSpeed.span(Rifts.SEASON_EVERY), GameSpeed.at(Rifts.SEASON_FIRST)])
	var islands := OS.get_environment("MAP") == "islands"
	var speeds := [GameSpeed.Speed.SHORT, GameSpeed.Speed.NORMAL, GameSpeed.Speed.LONG]
	var counts := {GameSpeed.Speed.SHORT: H.games(100), GameSpeed.Speed.NORMAL: H.games(40), GameSpeed.Speed.LONG: H.games(20)}
	for sp in speeds:
		var endings := {}
		var turns := 0; var returns := 0; var strength := 0; var ash := 0; var armies := 0; var pop := 0
		var risen := 0; var devoured_factions := 0; var impossible := 0; var ms := 0
		for g in counts[sp]:
			seed(5000 + g)
			var t0 := Time.get_ticks_msec()
			var s := GameState.new(sp, GameState.MapType.ISLANDS if islands else GameState.MapType.CLASSIC)
			s.start_crossing()
			for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][g % 2]["effects"])
			s.start_landing()
			var spots := H.landing_spots(s)
			s.try_land(spots[(g * 7) % spots.size()])
			var guard := 0
			while not s.game_over and guard < 400:
				guard += 1
				H.answer_choices(s)
				s.end_turn()
				if s.has_pending_offer(): s.pending_relation().answer(randf() < 0.5)
				for f in s.factions:
					for u in f.units:
						if not s.passable(u.pos): impossible += 1
			ms += Time.get_ticks_msec() - t0
			endings[s.end_title] = endings.get(s.end_title, 0) + 1
			turns += s.turn; returns += s.skoll.returns; strength += s.skoll.strength; ash += s.ash.size()
			armies += s.army_count(s.player) + s.ais.reduce(func(a, f): return a + s.army_count(f), 0)
			pop += s.player.population
			if s.daughter.state == SunDaughter.State.RISEN: risen += 1
			devoured_factions += s.devoured.size()
		var n: int = counts[sp]
		print("2. %s (%s map), %d games: last turn %.1f, Sköll's returns %.1f, his Strength at the end %.1f, ash %.1f hexes, armies on the map %.1f, your population %.1f, Sunna risen %d%%, factions devoured %.2f a game, %.0f ms a game" % [GameSpeed.name_of(sp), "islands" if islands else "classic", n, turns / float(n), returns / float(n), strength / float(n), ash / float(n), armies / float(n), pop / float(n), 100 * risen / n, devoured_factions / float(n), ms / float(n)])
		print("   endings: %s; impossible states (unit on water or mountains): %d" % [endings, impossible])
	GameSpeed.current = GameSpeed.Speed.SHORT
	quit()
