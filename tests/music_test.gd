extends SceneTree
const H := preload("res://tests/helpers.gd")

# The music (music_manager.gd, the MusicManager autoload): it loads, every music
# file is there, the buses exist, set_threat switches, stingers don't overlap,
# and following real games picks the right music and stingers without errors.
# Run: godot --headless --script tests/music_test.gd

func _initialize() -> void:
	await process_frame
	var mm = root.get_node_or_null("MusicManager")
	print("1. MusicManager loaded: %s (expect true)" % [mm != null])
	if mm == null:
		quit()
		return
	mm.silent = false # play for real (the dummy audio driver), and stop before quitting
	var missing: Array[String] = mm.missing_files()
	print("2. music files missing: %d %s (expect 0)" % [missing.size(), missing])
	var loops_ok := true
	for track in mm.LOOPS:
		var s = mm.stream(track)
		if s != null and not s.loop:
			loops_ok = false
	print("   loops set to loop: %s, buses Music %d and Stingers %d (expect true, both above 0)" % [loops_ok, AudioServer.get_bus_index("Music"), AudioServer.get_bus_index("Stingers")])

	# 3. set_threat and the modes
	var modes := []
	mm.play_crossing(); modes.append(mm.mode)
	mm.play_campaign(); modes.append(mm.mode)
	mm.set_threat(true); modes.append(mm.mode)
	mm.set_threat(true); modes.append(mm.mode)
	mm.set_threat(false); modes.append(mm.mode)
	mm.play_menu(); modes.append(mm.mode)
	mm.set_threat(true); modes.append(mm.mode) # stored, not played, outside the campaign
	mm.play_campaign(); modes.append(mm.mode)
	mm.set_threat(false); modes.append(mm.mode)
	for i in 5: await process_frame
	print("3. modes %s (expect [crossing, campaign, threat, threat, campaign, menu, menu, threat, campaign])" % [modes])

	# 3b. the Crossing fades out completely before the campaign starts (never a crossfade)
	mm.stop_all()
	mm.play_crossing()
	await create_timer(0.5).timeout
	var crossing_player = mm.players[mm.current]
	mm.play_campaign()
	await create_timer(1.0).timeout
	var overlap_early: bool = mm.players[mm.current].playing
	var crossing_quieter: bool = crossing_player.volume_db < -1.0
	await create_timer(mm.CROSSING_FADE_OUT + 0.5).timeout
	print("3b. 1 s after: campaign playing %s, Crossing fading %s; after the fade: Crossing playing %s, campaign playing %s (expect false, true, false, true)" % [overlap_early, crossing_quieter, crossing_player.playing, mm.players[mm.current].playing])

	# 3c. the two campaign loops take turns (here without waiting 2-3 plays)
	var tracks := [mm.CAMPAIGN[mm.campaign_track]]
	var left_ok: bool = mm.campaign_left > 90.0 # at least 2 plays of the shorter (48 s) less the crossfade
	mm.campaign_left = 0.05
	await create_timer(0.2).timeout
	tracks.append(mm.CAMPAIGN[mm.campaign_track])
	var both_playing: bool = mm.players[0].playing and mm.players[1].playing
	print("3c. campaign track %s -> %s, crossfading %s, first lasted 2-3 plays %s (expect two different, true, true)" % [tracks[0], tracks[1], both_playing, left_ok])

	# 4. stingers: one at a time, and the Music bus dips while one plays
	var first: bool = mm.play_stinger("roll_rise")
	var second: bool = mm.play_stinger("roll_finale")
	for i in 30: await process_frame
	var dipped: bool = AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")) < mm.volume_db() - 1.0
	print("4. stinger plays %s, a second while it plays %s, Music bus dipped %s (expect true, false, true)" % [first, second, dipped])
	mm.stinger_player.stop()
	mm.on_stinger_finished()

	# 5. what a change in the state is worth
	var base := {"wars": 0, "tributaries": 0, "devoured": 0, "skoll_in": false, "risen": false, "swallowed": false, "slain": false, "over": false}
	var cases := []
	for change in [{}, {"wars": 1}, {"tributaries": 1}, {"devoured": 1}, {"skoll_in": true}, {"risen": true}, {"wars": 1, "skoll_in": true}]:
		var now := base.duplicate()
		now.merge(change, true)
		cases.append(mm.stinger_for(base, now))
	print("5. stingers %s (expect [, roll_rise, roll_mid, roll_mid, roll_finale, roll_finale, roll_finale])" % [cases])

	# 6. real games: follow after every turn, as main.gd does
	var games := H.games(30)
	var counts := {}
	var threat_turns := 0
	var turns := 0
	var problems := 0
	for g in games:
		seed(g + 1)
		var s := GameState.new()
		s.start_crossing()
		mm.follow(s)
		if mm.mode != "crossing": problems += 1
		while not s.crossing_finished():
			s.choose(s.Crossing.EVENTS[s.crossing_step]["choices"][0]["effects"])
		s.start_landing()
		var spots := H.landing_spots(s)
		s.try_land(spots.pick_random())
		var before: Dictionary = mm.snapshot(s)
		mm.follow(s)
		if mm.mode != "campaign" and mm.mode != "threat": problems += 1
		while not s.game_over:
			H.answer_choices(s)
			if s.has_pending_offer(): s.pending_relation().answer(false)
			s.end_turn()
			H.answer_choices(s)
			if s.has_pending_offer(): s.pending_relation().answer(false)
			var now: Dictionary = mm.snapshot(s)
			var st: String = mm.stinger_for(before, now)
			if st != "": counts[st] = counts.get(st, 0) + 1
			before = now
			mm.stinger_player.stop() # let every change count (in play, one already playing is ignored)
			mm.follow(s)
			turns += 1
			if mm.threat: threat_turns += 1
			if mm.threat != mm.skoll_threat(s): problems += 1
			if (mm.mode == "threat") != mm.threat: problems += 1
	mm.stop_all()
	await create_timer(0.5).timeout # the audio thread lets go of what stopped
	print("6. %d games: stingers per game rise %.1f, mid %.2f, finale %.1f; threat music on %d%% of turns; problems %d (expect 0)" % [games, counts.get("roll_rise", 0) / float(games), counts.get("roll_mid", 0) / float(games), counts.get("roll_finale", 0) / float(games), roundi(100.0 * threat_turns / maxi(1, turns)), problems])
	quit()
