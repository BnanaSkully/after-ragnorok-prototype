extends Node

# MusicManager (an autoload, see project.godot): plays the music. It owns no game
# rules. It plays what it is told (play_menu, play_crossing, play_campaign,
# set_threat, play_stinger), and follow() reads the game state once after every
# change (main.gd calls it from refresh) to pick those calls. It only reads the
# state, like the views do.
#
# Two music players take turns so one track can crossfade into the next (on the
# "Music" bus). Stingers (short drum rolls) play on their own player and bus
# ("Stingers"); while one plays, the Music bus dips by STINGER_DUCK_DB.
# The buses are in default_bus_layout.tres (Godot's Audio tab); if that file is
# missing they are made here.
#
# Tracks (assets/audio, Nathan's music):
# - menu_theme: the main menu (no main menu yet: play_menu is never called)
# - the_crossing: once, during the Crossing. Its key clashes with the campaign
#   music, so it always fades out completely before anything else starts
# - campaign_drone_loop, campaign_mist_loop: normal play, same key and tempo;
#   they take turns every 2-3 plays with a CROSSFADE crossfade
# - threat_doom_loop: while Sköll hunts you or is near your land
# - roll_rise, roll_mid, roll_finale: one-shot drum stingers

const DIR := "res://assets/audio/"
const TRACKS := ["menu_theme", "the_crossing", "campaign_drone_loop", "campaign_mist_loop", "threat_doom_loop"]
const LOOPS := ["campaign_drone_loop", "campaign_mist_loop", "threat_doom_loop"] # seamless loops (Loop on in their import settings too)
const CAMPAIGN := ["campaign_drone_loop", "campaign_mist_loop"]
const STINGERS := ["roll_rise", "roll_mid", "roll_finale"]
const MUSIC_BUS := "Music"
const STINGER_BUS := "Stingers"

const CROSSFADE := 4.0 # seconds: campaign <-> campaign, campaign <-> threat, menu
const CROSSING_FADE_OUT := 3.0 # the Crossing fades out completely, then the campaign starts
const FADE_IN := 2.0 # a track starting from silence
const MENU_LOOP_FADE := 3.0 # the menu theme fades out at its end and back in from the start
const PLAYS_MIN := 2 # each campaign loop plays this many times...
const PLAYS_MAX := 3 # ...up to this many, then the other takes over
const STINGER_DUCK_DB := -8.0 # the Music bus dips this much while a stinger plays...
const STINGER_DUCK_TIME := 0.3 # ...over this long...
const STINGER_RESTORE_TIME := 1.5 # ...and comes back over this long when it ends
const SILENT_DB := -60.0

# What the game state means for the music (follow)
const NEAR_LAND := 3 # Sköll this close to your city or one of your outposts counts as near your land

var players: Array[AudioStreamPlayer] = []
var current := 0 # index into players: the one playing (or last played)
var stinger_player: AudioStreamPlayer
var mode := "" # "", "menu", "crossing", "campaign", "threat"
var threat := false # set_threat: Sköll is a danger to you
var campaign_track := 0 # index into CAMPAIGN
var campaign_left := 0.0 # seconds until the campaign loop hands over to the other one
var menu_fading := false
var volume := 1.0 # the Settings slider (0-1): Music and Stingers buses
var ducked := false
var bus_tween: Tween
var fade_tweens := {} # player -> Tween
var sequence := 0 # bumps on every change, so a fade that finishes late doesn't start an old track
var streams := {} # name -> AudioStream (loaded once)
# Headless runs (tests, the editor-warnings check) decide the music but play nothing:
# a stream still playing when Godot quits is reported as leaked. tests/music_test.gd turns this off.
var silent := DisplayServer.get_name() == "headless"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	make_buses()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = MUSIC_BUS
		p.volume_db = SILENT_DB
		add_child(p)
		players.append(p)
	players[0].finished.connect(on_track_finished.bind(0))
	players[1].finished.connect(on_track_finished.bind(1))
	stinger_player = AudioStreamPlayer.new()
	stinger_player.bus = STINGER_BUS
	stinger_player.finished.connect(on_stinger_finished)
	add_child(stinger_player)
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		volume = cfg.get_value("audio", "music", 1.0)
	set_music_volume(volume)

func make_buses() -> void:
	for bus_name in [MUSIC_BUS, STINGER_BUS]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus_name)
			AudioServer.set_bus_send(i, "Master")

# The track or stinger, or null if its file isn't there (the music just skips it).
func stream(track: String) -> AudioStream:
	if streams.has(track):
		return streams[track]
	var path: String = DIR + track + ".ogg"
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = track in LOOPS # even if the import setting was missed
	streams[track] = s
	return s

func missing_files() -> Array[String]:
	var list: Array[String] = []
	for track in TRACKS + STINGERS:
		if stream(track) == null:
			list.append(DIR + track + ".ogg")
	return list

# --- What plays -----------------------------------------------------------------------
func play_menu() -> void:
	if mode == "menu":
		return
	var was_crossing := mode == "crossing"
	mode = "menu"
	menu_fading = false
	if was_crossing:
		fade_out_then("menu_theme")
	else:
		crossfade_to("menu_theme", CROSSFADE)

func play_crossing() -> void:
	if mode == "crossing":
		return
	mode = "crossing"
	fade_out_then("the_crossing") # never a crossfade: its key clashes

func play_campaign() -> void:
	if mode == "campaign" or mode == "threat":
		return
	var was_crossing := mode == "crossing"
	mode = "threat" if threat else "campaign"
	var track := campaign_or_threat()
	if was_crossing:
		fade_out_then(track) # the Crossing fades out completely first
	else:
		crossfade_to(track, CROSSFADE)

func set_threat(active: bool) -> void:
	if threat == active:
		return
	threat = active
	if mode == "campaign" and active:
		mode = "threat"
		crossfade_to("threat_doom_loop", CROSSFADE)
	elif mode == "threat" and not active:
		mode = "campaign"
		crossfade_to(campaign_or_threat(), CROSSFADE)

# A drum roll over the music. Ignored while another is playing. Returns whether it plays.
func play_stinger(stinger: String) -> bool:
	if stinger_player.playing:
		return false
	var s := stream(stinger)
	if s == null:
		return false
	stinger_player.stream = s
	if not silent:
		stinger_player.play()
	ducked = true
	tween_music_bus(volume_db() + STINGER_DUCK_DB, STINGER_DUCK_TIME)
	return true

func is_stinger_playing() -> bool:
	return stinger_player.playing

func on_stinger_finished() -> void:
	ducked = false
	tween_music_bus(volume_db(), STINGER_RESTORE_TIME)

# The Settings slider: 0 (silent) to 1 (full).
func set_music_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	var db := volume_db()
	if bus_tween:
		bus_tween.kill()
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(MUSIC_BUS), db + (STINGER_DUCK_DB if ducked else 0.0))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(STINGER_BUS), db)

func volume_db() -> float:
	return linear_to_db(volume) if volume > 0.001 else -80.0

# --- How it plays -------------------------------------------------------------------
# The campaign loop to play now (or the threat loop), resetting when it hands over.
func campaign_or_threat() -> String:
	if mode == "threat":
		return "threat_doom_loop"
	if stream(CAMPAIGN[campaign_track]) == null:
		campaign_track = 1 - campaign_track # only one of the two is there
	var s := stream(CAMPAIGN[campaign_track])
	campaign_left = s.get_length() * randi_range(PLAYS_MIN, PLAYS_MAX) - CROSSFADE if s else 0.0
	return CAMPAIGN[campaign_track]

# The other player fades in with the track while this one fades out, at the same time.
func crossfade_to(track: String, time: float) -> void:
	sequence += 1
	var old := players[current]
	current = 1 - current
	var p := players[current]
	fade(old, SILENT_DB, time, true)
	start(p, track, time)

# Fades out whatever plays, completely, and only then starts the track.
func fade_out_then(track: String) -> void:
	sequence += 1
	var mine := sequence
	var old := players[current]
	current = 1 - current
	var p := players[current]
	fade(p, SILENT_DB, 0.0, true)
	if not old.playing:
		start(p, track, FADE_IN)
		return
	var t := fade(old, SILENT_DB, CROSSING_FADE_OUT, true)
	t.finished.connect(func():
		if mine == sequence:
			start(p, track, FADE_IN))

func start(p: AudioStreamPlayer, track: String, time: float) -> void:
	var s := stream(track)
	if s == null:
		p.stop()
		return
	p.stream = s
	p.volume_db = SILENT_DB
	if not silent:
		p.play()
	fade(p, 0.0, time, false)

func fade(p: AudioStreamPlayer, to_db: float, time: float, stop_after: bool) -> Tween:
	if fade_tweens.has(p) and fade_tweens[p]:
		fade_tweens[p].kill()
	var t := create_tween()
	t.tween_property(p, "volume_db", to_db, maxf(time, 0.01))
	if stop_after:
		t.tween_callback(p.stop)
	fade_tweens[p] = t
	return t

func tween_music_bus(to_db: float, time: float) -> void:
	if bus_tween:
		bus_tween.kill()
	var bus := AudioServer.get_bus_index(MUSIC_BUS)
	bus_tween = create_tween()
	bus_tween.tween_method(func(db: float): AudioServer.set_bus_volume_db(bus, db), AudioServer.get_bus_volume_db(bus), to_db, time)

func on_track_finished(i: int) -> void:
	if i != current:
		return
	if mode == "menu": # menu_theme isn't a seamless loop: it starts again from silence
		menu_fading = false
		start(players[i], "menu_theme", MENU_LOOP_FADE)
	# the_crossing plays once and then there is silence until the campaign

func _process(delta: float) -> void:
	var p := players[current] if not players.is_empty() else null
	if p == null or not p.playing:
		return
	if mode == "campaign":
		campaign_left -= delta
		if campaign_left <= 0.0 and stream(CAMPAIGN[1 - campaign_track]) != null:
			campaign_track = 1 - campaign_track
			crossfade_to(campaign_or_threat(), CROSSFADE)
	elif mode == "menu" and not menu_fading and p.stream and p.get_playback_position() > p.stream.get_length() - MENU_LOOP_FADE:
		menu_fading = true
		fade(p, SILENT_DB, MENU_LOOP_FADE, false) # ends faded; on_track_finished starts it again

# --- Following the game -----------------------------------------------------------------
# Reads the game state (never changes it) and picks the music: the Crossing, the
# campaign or the threat loop, and a stinger when something big has just happened.
var followed: WeakRef = null # the game last followed (weak: a new game replaces it)
var last := {} # what the state looked like last time (to spot what changed)

func follow(game: GameState) -> void:
	if game.phase == GameState.Phase.CROSSING:
		play_crossing()
	else:
		play_campaign()
	set_threat(skoll_threat(game))
	var now := snapshot(game)
	if followed != null and is_same(game, followed.get_ref()):
		var stinger := stinger_for(last, now)
		if stinger != "":
			play_stinger(stinger)
	followed = weakref(game)
	last = now

# Sköll is loose and hunting your city, or near your land.
static func skoll_threat(game: GameState) -> bool:
	var sk := game.skoll
	if sk == null or not sk.active or sk.slain or not game.player.is_alive():
		return false
	if sk.target == game.player:
		return true
	if HexMap.hex_distance(sk.pos, game.player.city_pos) <= NEAR_LAND:
		return true
	for o in game.player.outposts:
		if HexMap.hex_distance(sk.pos, o) <= NEAR_LAND:
			return true
	return false

static func snapshot(game: GameState) -> Dictionary:
	var wars := 0
	var tributaries := 0
	for i in game.factions.size():
		var a := game.factions[i]
		if a.overlord != "":
			tributaries += 1
		for j in range(i + 1, game.factions.size()):
			if game.at_war(a, game.factions[j]):
				wars += 1
	var sk := game.skoll
	return {
		"wars": wars,
		"tributaries": tributaries,
		"devoured": game.devoured.size(),
		"skoll_in": sk != null and sk.active,
		"risen": game.daughter.is_risen(),
		"swallowed": game.daughter.is_swallowed(),
		"slain": sk != null and sk.slain,
		"over": game.game_over,
	}

# Which stinger what changed between two snapshots deserves ("" = none). The
# biggest wins: only one plays at a time.
static func stinger_for(before: Dictionary, now: Dictionary) -> String:
	if before.is_empty():
		return ""
	for key in ["skoll_in", "risen", "swallowed", "slain", "over"]:
		if now[key] and not before[key]:
			return "roll_finale"
	if now["devoured"] > before["devoured"] or now["tributaries"] > before["tributaries"]:
		return "roll_mid"
	if now["wars"] > before["wars"]:
		return "roll_rise"
	return ""

# Stops everything and lets go of the streams. Godot reports a stream still
# playing when it quits as leaked, so this runs when the window is closed (the
# audio thread gets a moment to let go) and when the game quits.
func stop_all() -> void:
	sequence += 1
	for t in fade_tweens.values():
		if t:
			t.kill()
	for p in players + [stinger_player]:
		p.stop()
		p.stream = null
	mode = ""

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		stop_all()

func _exit_tree() -> void:
	stop_all()
	streams.clear()
