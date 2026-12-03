extends SceneTree
const H := preload("res://tests/helpers.gd")

# The island map (island_map.gd, GameState "Islands", Skoll.island_turn), Short
# speed, a passive player, played to turn 16. Checks in every game:
#   - you may only land on your own island; every AI city is on its own island
#   - on turn 1 every people's city can walk to every other (the starting
#     bridges), but not to the middle island or Sköll's
#   - the roots grow: the middle island is reachable on the "roots reach the
#     crater" turn and not the turn before; Sköll's root lands when he crosses
#   - Sköll appears on his island on his howl turn and crosses on his arrival turn
#   - every rift is on the island of the city it faces, never on a root
#   - ruins never on a root, ash or Sköll's island
#   - no unit ever on water, mountains or a root still growing
# And it counts whom Sköll hunts first (fair share 25%; Sunna's protector more;
# since GDD step 3 he usually goes for Sunna in the crater instead).

var problems := 0

func fail(what: String) -> void:
	problems += 1
	if problems <= 10:
		print("PROBLEM: " + what)

# Hexes a unit could walk to from "from" today (passable land and grown roots).
func reach(s, from: Vector2i) -> Dictionary:
	var seen := {from: true}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for n in HexMap.neighbours(c):
			if not seen.has(n) and s.passable(n):
				seen[n] = true
				queue.append(n)
	return seen

func _initialize() -> void:
	await process_frame
	GameState.next_map = GameState.MapType.ISLANDS
	var n := H.games(100)
	var first_on_you := 0; var first_on_her := 0; var her_sheltered := 0; var at_crater := 0
	var ruins := 0; var rifts := 0; var bridges := 0; var root_len := 0; var skoll_len := 0
	GameState.new(GameSpeed.Speed.SHORT, GameState.MapType.ISLANDS) # (sets GameSpeed.islands, which the calendar below depends on)
	var howl := GameSpeed.skoll_howl(); var cross := GameSpeed.skoll_arrival(); var reach_turn := GameSpeed.roots_reach_centre()
	print("Short speed on the island map: Sköll appears on turn %d, roots reach the middle island on %d, he crosses on %d" % [howl, reach_turn, cross])
	for g in n:
		seed(7000 + g)
		var s := GameState.new(GameSpeed.Speed.SHORT, GameState.MapType.ISLANDS)
		s.start_crossing()
		for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][g % 2]["effects"])
		s.start_landing()
		var spots := H.landing_spots(s)
		if spots.is_empty() or not spots.all(func(c): return s.island_of.get(c, -1) == s.player_island):
			fail("game %d: a landing spot off your island" % g)
		for f in s.ais:
			var isl: int = s.island_of.get(f.city_pos, -1)
			if isl < 0 or isl >= IslandMap.MIDDLE or isl == s.player_island:
				fail("game %d: the %s city is not on its own island" % [g, f.name])
		s.try_land(spots[(g * 5) % spots.size()])
		for c in s.terrain:
			if s.terrain[c] == Terrain.Type.ROOT: bridges += 1
		for path in s.middle_roots: root_len += path.size()
		skoll_len += s.skoll_root.size()
		var from: Vector2i = s.player.city_pos
		var r1 := reach(s, from)
		for f in s.ais:
			if not r1.has(f.city_pos):
				fail("game %d: on turn 1 you can't walk to the %s city" % [g, f.name])
		if r1.has(s.middle_island) or r1.has(s.skoll_den):
			fail("game %d: the middle island or Sköll's is reachable on turn 1" % g)
		for r in s.ruins:
			var c: Vector2i = r["cell"]
			if s.terrain_at(c) == Terrain.Type.ROOT or s.is_ash(c) or s.island_of.get(c, -1) == IslandMap.SKOLL:
				fail("game %d: ruins on a root, ash or Sköll's island" % g)
		ruins += s.ruins.size()
		var first_seen := false
		var guard := 0
		while not s.game_over and s.turn < 16 and guard < 60:
			guard += 1
			H.answer_choices(s)
			if s.has_pending_offer(): s.pending_relation().answer(false)
			var holder: Faction = s.daughter.holder if s.daughter.state == SunDaughter.State.SHELTERED else null
			s.end_turn()
			if s.has_pending_offer(): s.pending_relation().answer(false)
			var t: int = s.turn
			if t == howl and not s.skoll.on_island:
				fail("game %d: Sköll is not on his island on turn %d" % [g, t])
			if t == howl and s.skoll.pos != s.skoll_den:
				fail("game %d: Sköll appeared away from his den" % g)
			if t == reach_turn - 1 and reach(s, from).has(s.middle_island):
				fail("game %d: the middle island reachable a turn early" % g)
			if t == reach_turn and not reach(s, from).has(s.middle_island):
				fail("game %d: the middle island not reachable on turn %d" % [g, t])
			if t == cross:
				if s.skoll.on_island or s.island_of.get(s.skoll.pos, -1) != IslandMap.MIDDLE and HexMap.hex_distance(s.skoll.pos, s.middle_island) > 3:
					fail("game %d: Sköll didn't cross on turn %d (at %s)" % [g, t, s.skoll.pos])
				if not s.skoll_root.all(func(c): return s.terrain_at(c) == Terrain.Type.ROOT):
					fail("game %d: Sköll's root not grown when he crosses" % g)
				if s.daughter.at_crater:
					at_crater += 1 # (GDD step 3: he goes for Sunna in the crater, no city yet)
				elif not first_seen and s.skoll.target != null:
					first_seen = true
					if s.skoll.target == s.player: first_on_you += 1
					if holder != null:
						her_sheltered += 1
						if s.skoll.target == holder: first_on_her += 1
			if t == 3: # rifts are placed on turn 2
				for rc in s.rifts.cells:
					var who: String = s.rifts.city.get(rc, "")
					var f: Faction = s.factions.filter(func(x): return x.name == who).front() if who != "" else null
					rifts += 1
					if s.terrain_at(rc) == Terrain.Type.ROOT or f == null or s.island_of.get(rc, -1) != s.island_of.get(f.city_pos, -2):
						fail("game %d: a rift off its city's island (%s)" % [g, rc])
			for f in s.factions:
				for u in f.units:
					if not s.passable(u.pos) or s.root_growing(u.pos):
						fail("game %d turn %d: a %s unit on %s" % [g, t, f.name, Terrain.NAMES[s.terrain_at(u.pos)]])
	print("%d games: root bridges at the start %.1f hexes, roots to the middle %.1f hexes (all four), Sköll's root %.1f, ruins %.1f, rifts %.1f" % [n, bridges / float(n), root_len / float(n), skoll_len / float(n), ruins / float(n), rifts / float(n)])
	print("When Sköll crosses: he goes for Sunna in the crater in %d of %d games; otherwise his first hunt is on you %d of %d (fair share 25%%), on Sunna's protector %d of %d games where she was sheltered" % [at_crater, n, first_on_you, n - at_crater, first_on_her, her_sheltered])
	print("problems: %d (expect 0)" % problems)
	GameState.next_map = GameState.MapType.CLASSIC
	quit()
