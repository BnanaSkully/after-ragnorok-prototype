extends SceneTree
const H := preload("res://tests/helpers.gd")

# Sunna's Court (GDD build step 5, court.gd).
# Part 1: each rule on a set-up game. Part 2: full games: how often each court
# action, position and trial happens, where she ends up, and impossible states.

func new_game():
	var m = load("res://main.tscn").instantiate()
	root.add_child(m)
	var s = m.state
	for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][0]["effects"])
	H.flatten(s); s.start_landing(); s.try_land(Vector2i(6, 4))
	return m

func _initialize() -> void:
	await process_frame
	seed(5)
	var m = new_game(); var s = m.state; var c = s.court
	var jp = s.ais[0]; var celtic = s.ais[1]; var greek = s.ais[2]
	# 1. gift: Gold for Favour, once a turn, capped
	s.daughter.join(greek)
	s.player.favour = 5; s.player.gold = 50
	s.player_court_gift()
	print("1. gift: Favour 5 -> %d (expect 6), Gold 50 -> %d (expect %d)" % [s.player.favour, s.player.gold, 50 - Court.gift_cost()])
	print("   a second court action this turn: '%s' (expect one court action a turn)" % c.gift_problem(s.player))
	s.turn += 1
	print("   next turn: '%s' (expect: she had a gift lately)" % c.gift_problem(s.player))
	s.turn += Court.GIFT_GAP; s.player.favour = Court.GIFT_CAP
	print("   at Favour %d: '%s' (expect: gifts won't move her further)" % [Court.GIFT_CAP, c.gift_problem(s.player)])
	# 2. whisper: a real deed (sure), nothing new (refused), a lie (a gamble)
	s.turn += 1
	print("2. whisper about the Celtic with no deed: '%s' (expect: she knows nothing new)" % c.whisper_problem(s.player, celtic, false))
	s.ai_declare_war(celtic, jp, "test")
	var cf = celtic.favour
	s.player_court_whisper("Celtic", false)
	print("   the Celtic declared war on the Japanese; you remind her: Celtic Favour %d -> %d (expect -1)" % [cf, celtic.favour])
	s.turn += 1
	print("   the same deed again: '%s' (expect: she knows nothing new)" % c.whisper_problem(s.player, celtic, false))
	var believed := 0; var backfired := 0; var trust_lost := 0
	for i in 400:
		s.turn += 1
		s.player.favour = 5; celtic.favour = 5
		var t0 = s.relation(celtic).trust
		s.player_court_whisper("Celtic", true)
		if celtic.favour < 5: believed += 1
		if s.player.favour < 5: backfired += 1
		if s.relation(celtic).trust < t0: trust_lost += 1
		s.relation(celtic).trust = 0
	print("   400 lies about the Celtic: believed %d%% (expect about %d%%), backfired %d%%, the Celtic heard of it %d%% (expect 100%%)" % [believed / 4, roundi(Court.LIE_CHANCE * 100), backfired / 4, trust_lost / 4])
	# 3. she sees what her protector does: deeds done while she shelters with you are already known
	s.daughter.join(s.player)
	s.court.record(s.player, "test deed")
	print("3. a deed done while she shelters with you is already known: %s (expect true)" % s.player.deeds[-1]["told"])
	# 4. petition: needs Favour 6+, then once every PETITION_GAP turns
	s.turn += 1; s.player.favour = 5
	print("4. petition at Favour 5: '%s'" % c.petition_problem(s.player))
	s.player.favour = 6
	var food0 = s.player.food; var ind0 = s.player.industry
	s.player_court_petition()
	print("   at 6: Food +%d, Industry +%d (expect +%d, +%d)" % [s.player.food - food0, s.player.industry - ind0, Court.PETITION_FOOD, Court.PETITION_INDUSTRY])
	s.turn += 1
	print("   next turn: '%s'" % c.petition_problem(s.player))
	m.queue_free()
	# 5. positions: Her Voice, Shieldbearer
	m = new_game(); s = m.state; c = s.court
	jp = s.ais[0]; celtic = s.ais[1]; greek = s.ais[2]
	s.daughter.join(jp)
	s.player.favour = 7; celtic.favour = 8; greek.favour = 3; jp.favour = 9
	c.update_voice()
	print("5. Her Voice: %s (expect Celtic: highest Favour after her protector)" % c.voice)
	s.player.favour = 8; c.update_voice()
	print("   you tie the Celtic at 8: %s (expect Celtic: a tie keeps it)" % c.voice)
	s.player.favour = 9; c.update_voice()
	print("   you pass them: %s (expect Norse)" % c.voice)
	s.player.industry = 20
	c.protector_refused(jp)
	print("   the Japanese refuse her request: a pop-up offers you, Her Voice, to answer it: %s" % (s.pending_choices[-1]["title"] if s.has_pending_choice() else "none"))
	s.pending_choices.clear()
	s.player.favour = 5
	c.wounded_skoll(s.player)
	print("   you wound Sköll once: Shieldbearer %s, Favour 5 -> %d (expect 6)" % [c.shieldbearer().name, s.player.favour])
	c.wounded_skoll(s.player)
	print("   again the same turn: Favour %d (expect 6: once every %d turns)" % [s.player.favour, Court.SHIELD_GAP])
	m.queue_free()
	# 6. her trial: a rival passes her protector
	m = new_game(); s = m.state; c = s.court
	jp = s.ais[0]; greek = s.ais[2]
	s.daughter.join(s.player); s.player.favour = 6; greek.favour = 7; jp.favour = 4; s.ais[1].favour = 4
	s.turn = 12
	c.check_trial()
	print("6. the Greek (7) pass you (6): trial %s, pop-up '%s'" % [c.trial_on(), s.pending_choices[-1]["title"] if s.has_pending_choice() else "none"])
	var cost = c.trial["cost"]
	print("   it costs %s, by turn %d (expect %d)" % [Court.price_text(cost), c.trial["until"], 12 + Court.TRIAL_TURNS])
	s.player.food = 50; s.player.industry = 50; s.player.gold = 50
	var opts = s.pending_choices[-1]["options"]
	s.answer_choice(0)
	print("   met it: trial over %s, your Favour %d (expect 7), the Greek %d (expect 5), she stays %s" % [not c.trial_on(), s.player.favour, greek.favour, s.daughter.shelters_with(s.player)])
	greek.favour = 9; s.turn += 1
	c.check_trial()
	print("   a turn later the Greek pass you again: new trial %s (expect false: at most one every %d turns)" % [c.trial_on(), Court.TRIAL_GAP])
	s.turn = 12 + Court.TRIAL_GAP; s.pending_choices.clear()
	c.check_trial()
	print("   turn %d: trial %s; you let the deadline pass..." % [s.turn, c.trial_on()])
	s.pending_choices.clear()
	s.turn = c.trial["until"] + 1
	c.check_trial()
	print("   failed: she goes to the Greek %s (expect true), your Favour %d (expect 6)" % [s.daughter.shelters_with(greek), s.player.favour])
	# below 6 she simply leaves
	s.daughter.join(s.player); s.player.favour = 5; greek.favour = 6
	s.turn += Court.TRIAL_GAP
	c.check_trial()
	print("   your Favour 5, the Greek 6: she simply leaves for them %s (expect true), no trial %s" % [s.daughter.shelters_with(greek), not c.trial_on()])
	# works both ways: an AI protector, you are the rival
	s.player.favour = 8; greek.favour = 6; greek.food = 0; greek.industry = 0; greek.gold = 0
	s.turn += Court.TRIAL_GAP
	c.check_trial()
	print("   the Greek hold her at 6, you are at 8: trial on the Greek %s; they can't pay..." % c.trial_on())
	s.turn = c.trial["until"] + 1
	c.check_trial()
	print("   ...so she comes to you: %s (expect true)" % s.daughter.shelters_with(s.player))
	m.queue_free()

	H.use_env_map()
	# Part 2: full games (a passive builder that answers pop-ups at random and never uses the court)
	var n_games: int = H.games(300)
	var st := {"gifts": 0.0, "whispers": 0.0, "lies": 0.0, "lies_believed": 0.0, "petitions": 0.0, "trials": 0.0, "trials_passed": 0.0, "trials_failed": 0.0, "left": 0.0, "voice_answers": 0.0, "shield_favour": 0.0, "voice changes": 0.0, "she changed protector": 0.0, "you hold her at the end": 0.0}
	var ends := {}; var bad := {}
	for g in n_games:
		m = load("res://main.tscn").instantiate()
		root.add_child(m)
		s = m.state
		for step in 4: s.choose(s.Crossing.EVENTS[step]["choices"][(g >> step) & 1]["effects"])
		s.start_landing()
		var spots = H.landing_spots(s)
		s.try_land(spots[(g * 7) % spots.size()])
		var last_holder = null
		while not s.game_over:
			H.answer_choices(s)
			if s.player.walls < 2 and s.player.industry >= GameState.WALL_COST and s.turn >= 8: s.player_build_walls()
			elif s.gold_change(s.player) >= GameState.ARMY_GOLD: s.player_build_unit()
			s.end_turn()
			if s.has_pending_offer(): s.pending_relation().answer(randf() < 0.5)
			for msg in s.messages:
				if "now Her Voice" in msg: st["voice changes"] += 1
			var h = s.daughter.holder if s.daughter.state == SunDaughter.State.SHELTERED else null
			if h != null and last_holder != null and h != last_holder: st["she changed protector"] += 1
			if h != null: last_holder = h
			for f in s.factions:
				if f.favour < 0 or f.favour > SunDaughter.MAX_FAVOUR: bad["Favour out of range"] = 1
				if f.gold < -100: bad["Gold far below 0"] = 1
			if s.court.trial_on() and s.court.protector() == null: bad["a trial with nobody holding her"] = 1
			if s.turn > GameState.END_TURN * 6: bad["game ran past the end"] = 1; break
		for k in s.court.stats: st[k] += s.court.stats[k]
		if s.daughter.holder == s.player and (s.daughter.state == SunDaughter.State.SHELTERED or s.daughter.is_risen()): st["you hold her at the end"] += 1
		ends[s.end_title] = ends.get(s.end_title, 0) + 1
		m.queue_free()
		await process_frame
	var line := []
	for k in st: line.append("%s %.2f" % [k, st[k] / n_games])
	print("Per game: " + ", ".join(line))
	print("Endings (%d games): %s" % [n_games, ends])
	print("Impossible states: %s" % ("none" if bad.is_empty() else str(bad.keys())))
	quit()
