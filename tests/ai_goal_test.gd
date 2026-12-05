extends SceneTree
const H := preload("res://tests/helpers.gd")

# AI goals and personalities (GDD build step 4, ai_mind.gd).
# Part 1: each rule on a set-up game. Part 2: full games: which goals each
# leader picks, that every war comes after a warning, mood messages, and
# impossible states.

func new_game():
	var m = load("res://main.tscn").instantiate()
	root.add_child(m)
	var s = m.state
	for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][0]["effects"])
	H.flatten(s); s.start_landing(); s.try_land(Vector2i(6, 4))
	return m

func _initialize() -> void:
	await process_frame
	seed(4)
	var m = new_game(); var s = m.state
	var jp = s.ais[0]; var celtic = s.ais[1]; var greek = s.ais[2]
	# 1. leaders and traits
	for f in s.ais:
		var mind = s.mind_of(f)
		print("1. %s: %s (%s) aggression %.1f honour %.1f greed %.1f devotion %.1f" % [f.name, mind.leader(), mind.summary(), mind.trait_value("aggression"), mind.trait_value("honour"), mind.trait_value("greed"), mind.trait_value("devotion")])
	# 2. what each leader picks on turn 1 (100 picks each, nothing special going on)
	for f in s.ais:
		var mind = s.mind_of(f)
		var picks := {}
		for i in 100:
			mind.pick_goal()
			var k: String = mind.goal_name()
			picks[k] = picks.get(k, 0) + 1
		print("2. %s on turn 1, 100 picks: %s" % [mind.leader(), picks])
	# 3. Ares far stronger than you and distrustful: he sets out to conquer you
	for i in 4: greek.add_unit(s.free_spot_near(greek.city_pos))
	s.relation(greek).trust = -3
	var ares = s.mind_of(greek)
	var on_you := 0
	for i in 100:
		ares.pick_goal()
		if ares.conquering() == s.player: on_you += 1
	print("3. Ares 4 armies stronger, Trust -3: picks 'conquer you' %d of 100 (expect most)" % on_you)
	# 4. he warns before he strikes, and grows cold meanwhile
	ares.set_goal(AIMind.Goal.CONQUER, s.player.name)
	var r = s.relation(greek)
	r.trust = 0
	var log := []
	var war_turn := -1
	for i in 10:
		s.messages.clear()
		r.rival_consider_war()
		for msg in s.messages:
			if msg.begins_with("WARNING") or "DECLARED WAR" in msg: log.append("turn %d: %s" % [s.turn, msg.substr(0, 60)])
		if r.at_war: war_turn = s.turn; break
		s.turn += 1
	print("4. Ares set on conquering you: %s" % [log])
	print("   war on turn %d, %d turns after the warning (expect >= %d); his Trust now %d (expect -%d: he grew cold)" % [war_turn, war_turn - 1, ares.warn_turns(), r.trust, AIMind.WARN_COOL_MAX])
	m.free()
	# 5. the threat is lifted when his goal changes
	m = new_game(); s = m.state; greek = s.ais[2]; ares = s.mind_of(greek); r = s.relation(greek)
	ares.set_goal(AIMind.Goal.CONQUER, s.player.name)
	r.rival_consider_war()
	var threatened: bool = ares.threatens(s.player)
	s.messages.clear()
	ares.set_goal(AIMind.Goal.BUILD_UP, "")
	r.rival_consider_war()
	print("5. threatened=%s, then he builds up instead: threatens=%s, message '%s'" % [threatened, ares.threatens(s.player), " | ".join(s.messages)])
	# 6. an ally that trusts you never sets out against you (Nathan, 4 Dec); one that distrusts you may
	r.pact_turns_left = 10; r.trust = 2
	print("6. allied, Trust 2: Ares's 'conquer you' score %s (expect -inf)" % ares.conquer_score(s.player))
	r.trust = -1
	print("   allied, Trust -1: score %.2f (a number: possible)" % ares.conquer_score(s.player))
	var nuada = s.mind_of(s.ais[1])
	s.relation(s.ais[1]).pact_turns_left = 10; s.relation(s.ais[1]).trust = -1
	print("   Nuada allied, Trust -1: score %.2f (lower: he is honourable); breaks an oath when ready %.0f%%, Ares %.0f%%" % [nuada.conquer_score(s.player), nuada.break_oath_chance() * 100, ares.break_oath_chance() * 100])
	m.free()
	# 7. fair play: an AI that wants Sunna only goes where it has seen her
	m = new_game(); s = m.state; jp = s.ais[0]
	var izanagi = s.mind_of(jp)
	s.daughter.go_rogue(Vector2i(2, 2))
	izanagi.set_goal(AIMind.Goal.WIN_SUNNA, "")
	var army = jp.units[0]
	army.pos = Vector2i(12, 9)
	s.update_sight_for(jp)
	izanagi.look_for_sunna()
	var unseen = s.ai_sunna_goal(jp, army)
	army.pos = Vector2i(3, 3)
	s.update_sight_for(jp)
	izanagi.look_for_sunna()
	var seen = s.ai_sunna_goal(jp, army)
	army.pos = Vector2i(12, 9)
	s.update_sight_for(jp)
	izanagi.look_for_sunna()
	var remembered = s.ai_sunna_goal(jp, army)
	print("7. Sunna at (2,2): out of sight -> %s (expect (-1, -1)); in sight -> %s (expect (2, 2)); out of sight again, remembered -> %s (expect (2, 2))" % [unseen, seen, remembered])
	izanagi.set_goal(AIMind.Goal.BUILD_UP, "")
	army.pos = Vector2i(9, 9)
	s.update_sight_for(jp)
	print("   an AI not after her, 5+ hexes away, sees her=%s: goes after her -> %s (expect (-1, -1))" % [s.can_see(jp, Vector2i(2, 2)), s.ai_sunna_goal(jp, army)])
	m.free()
	# 8. moods: a message only when a line is crossed, and never back and forth
	m = new_game(); s = m.state; r = s.relation(s.ais[1])
	var moods := []
	for change in [1, 1, 1, -1, 1, -1, 1, 1, 1, -3, -3, -3, -3, 1, -1, 1]:
		s.messages.clear()
		r.change_trust(change)
		var said = s.messages.filter(func(x): return "(Celtic)" in x)
		moods.append("%+d->%s%s" % [change, r.mood_word(), (": " + said[0]) if not said.is_empty() else ""])
	print("8. Nuada's mood as Trust moves:")
	for x in moods: print("     " + x)
	# 9. a devoted leader never gives her up; Sunna's requests by personality
	s.daughter.join(s.ais[0])
	s.turn = 20
	print("9. Izanagi holds her, Sköll hunting him: wants rid of her=%s (expect false)" % s.ai_wants_rid_of_daughter(s.ais[0]))
	var grants := {}
	for f in s.ais:
		var n := 0
		for i in 1000:
			if s.mind_of(f).grants_request(): n += 1
		grants[s.mind_of(f).leader()] = "%d%%" % roundi(n / 10.0)
	print("   grants her requests (when he can pay): %s" % grants)
	m.free()

	# Part 2: full games, a player who builds, explores a little and answers at random.
	H.use_env_map()
	var n_games: int = H.games(300)
	var picks := {}
	var st := {"wars on you": 0, "warned first": 0, "uprisings": 0, "ai-ai wars": 0, "ai-ai warned first": 0, "threats on you": 0, "threats lifted": 0, "mood messages": 0, "rumours": 0}
	var bad := {}
	var ends := {}
	for g in n_games:
		m = load("res://main.tscn").instantiate()
		root.add_child(m)
		s = m.state
		for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][(g >> step) & 1]["effects"])
		s.start_landing()
		var spots = H.landing_spots(s)
		s.try_land(spots[(g * 7) % spots.size()])
		var threatened_by := {} # leader -> turn it first threatened you (this threat)
		var ai_threats := {} # "Greek>Celtic" -> true
		while not s.game_over:
			H.answer_choices(s)
			if s.player.industry >= 10 and s.player.walls < 2 and s.turn >= 8: s.player_build_walls()
			elif s.gold_change(s.player) >= GameState.ARMY_GOLD: s.player_build_unit()
			if randf() < 0.3: s.player_propose_pact(s.ais[randi() % 3])
			s.messages.clear()
			s.end_turn()
			for msg in s.messages:
				if msg.begins_with("WARNING"):
					st["threats on you"] += 1
					for mm in s.minds:
						if msg.contains(mm.leader()): threatened_by[mm.faction.name] = s.turn
				if "steps back from war" in msg: st["threats lifted"] += 1
				if msg.begins_with("Rumour"): st["rumours"] += 1
				if msg.ends_with("(Celtic)") or msg.ends_with("(Greek)") or msg.ends_with("(Japanese)"): st["mood messages"] += 1
				if " threatens the " in msg:
					for a in s.ais:
						for b in s.ais:
							if a != b and msg.contains("of the %s threatens the %s" % [a.name, b.name]): ai_threats[a.name + ">" + b.name] = true
				if " declared war on the " in msg and msg.begins_with("The "):
					st["ai-ai wars"] += 1
					for a in s.ais:
						for b in s.ais:
							if a != b and msg.begins_with("The %s declared war on the %s" % [a.name, b.name]) and ai_threats.has(a.name + ">" + b.name):
								st["ai-ai warned first"] += 1
								ai_threats.erase(a.name + ">" + b.name)
				if "DECLARED WAR on you" in msg:
					if "rose up against your rule" in msg:
						st["uprisings"] += 1
						continue
					st["wars on you"] += 1
					for f in s.ais:
						if msg.contains(" %s " % f.name) or msg.contains("%s BROKE" % f.name) or msg.contains("%s DECLARED" % f.name):
							if threatened_by.has(f.name) and s.turn - threatened_by[f.name] >= s.mind_of(f).warn_turns():
								st["warned first"] += 1
							threatened_by.erase(f.name)
			if s.has_pending_offer(): s.pending_relation().answer(randf() < 0.5)
			for rr in s.relations:
				if rr.at_war and rr.pact_active(): bad["at war with an ally"] = 1
				if rr.trust < -10 or rr.trust > 10: bad["trust range"] = 1
			for mm in s.minds:
				if mm.goal == AIMind.Goal.CONQUER and (mm.target == mm.faction.name or s.faction_named(mm.target) == null): bad["bad conquest target"] = 1
			if s.turn > GameSpeed.at(GameState.END_TURN) + 1: bad["game never ended"] = 1; break
		for mm in s.minds:
			if not picks.has(mm.leader()): picks[mm.leader()] = {}
			for k in mm.goals_picked:
				var key: String = AIMind.Goal.keys()[k]
				picks[mm.leader()][key] = picks[mm.leader()].get(key, 0) + mm.goals_picked[k]
		ends[s.end_title] = ends.get(s.end_title, 0) + 1
		m.free()
	print("%d games, per game: %s" % [n_games, ", ".join(st.keys().map(func(k): return "%s %.2f" % [k, st[k] / float(n_games)]))])
	for leader in picks:
		var total := 0
		for k in picks[leader]: total += picks[leader][k]
		print("   %s's goals: %s" % [leader, ", ".join(picks[leader].keys().map(func(k): return "%s %d%%" % [k, roundi(picks[leader][k] * 100.0 / total)]))])
	print("Endings: %s" % ends)
	print("Impossible states: %s" % (bad if bad.size() > 0 else "none"))
	quit()
