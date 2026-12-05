class_name Court
extends RefCounted

# Sunna's Court (GDD build step 5, "Sunna, Sköll and the court" tab, inspired by
# Total War: Pharaoh). Every people courts her, the player and the AIs alike:
# one court action a turn (separate from the diplomatic action), three
# positions, and her trial when a rival's Favour passes her holder's.
# Rules only: main.gd shows them. Numbers are Claude's first defaults.

# --- Court actions (one a turn per people) -------------------------------------
const GIFT_GOLD := 6 # Gift: this much Gold (GameSpeed.cost)...
const GIFT_FAVOUR := 1 # ...for her Favour +1...
const GIFT_CAP := 7 # ...but gifts alone raise it only to 7 (like feeding: to reach 8 you must answer her requests or pass her trial)
const GIFT_GAP := 3 # one gift every 3 turns per people (span)
const WHISPER_MEMORY := 8 # Whisper: remind her of something real a rival did in the last 8 turns (span)...
const LIE_CHANCE := 0.35 # ...or tell a lie: she believes it this often...
const LIE_FAVOUR := -1 # ...and the rival's Favour falls; if she sees through it, the liar's falls by
const LIE_BACKFIRE := -2
const LIE_TRUST := -1 # an AI you lied about hears of it (caught or not)
const PETITION_FAVOUR := 6 # Petition: at Favour 6+, ask for her blessing...
const PETITION_FOOD := 4 # ...(GameSpeed.cost)
const PETITION_INDUSTRY := 4
const PETITION_GAP := 8 # ...once every 8 turns per people (span)

# --- Positions ------------------------------------------------------------------
const VOICE_FAVOUR := 6 # Her Voice: the people (not her protector) she trusts most, at 6+
const VALOUR_MEMORY := 10 # Shieldbearer: the people that wounded Sköll most often in the last 10 turns (span)
const SHIELD_FAVOUR := 1 # the Shieldbearer wounding him: her Favour +1...
const SHIELD_GAP := 3 # ...at most once every 3 turns (span)
const VOICE_ANSWER_COST := 5 # Her Voice answering a request her protector refused (Industry, GameSpeed.cost)

# --- Her trial (Nathan's rule) ----------------------------------------------------
const TRIAL_FAVOUR := 6 # a rival's Favour passes her protector's: at 6+ she sets a trial, below she simply leaves
const TRIAL_TURNS := 3 # turns to meet it (span)
const TRIAL_GAP := 5 # at most one trial (or leaving) every 5 turns (span)
const TRIAL_PASS := 1 # met: the protector's Favour +1...
const TRIAL_RIVAL := -2 # ...and the rival's courting loses effect
const TRIAL_FAIL := -1 # failed: she goes to the rival, and the old protector's Favour -1
const TRIALS := [
	{"title": "A hall for the dead sun", "text": "build a hall for her among your people", "cost": {"industry": 8}},
	{"title": "A feast for the hungry", "text": "feed every hungry mouth in the city", "cost": {"food": 8}},
	{"title": "Gold for the lost", "text": "pay the families of those Sköll took", "cost": {"gold": 10}},
]

# The GameState, held weakly (like Skoll and Rifts).
var game: GameState:
	get:
		return _game.get_ref()
var _game: WeakRef
var used := {} # people's name -> the turn it last acted at court
var last_gift := {} # name -> turn of its last gift
var last_petition := {} # name -> turn of its last petition
var last_shield := {} # name -> turn the Shieldbearer last earned Favour
var valour := {} # name -> turns it wounded Sköll (Array of turns)
var voice := "" # who is Her Voice ("" = nobody)
var trial := {} # her current trial: rival, title, text, cost, until (empty = none)
var last_trial := -100 # turn of the last trial (or of her leaving)
var stats := {"gifts": 0, "whispers": 0, "lies": 0, "lies_believed": 0, "petitions": 0, "trials": 0, "trials_passed": 0, "trials_failed": 0, "left": 0, "voice_answers": 0, "shield_favour": 0}

func _init(g: GameState) -> void:
	_game = weakref(g)

# --- When the court sits --------------------------------------------------------
# Only while her fate is open: she has fallen (or is with the peoples), and has
# neither risen nor been swallowed.
func is_open() -> bool:
	var d: SunDaughter = game.daughter
	return not d.not_fallen() and not d.is_risen() and not d.is_swallowed()

func can_act(f: Faction) -> bool:
	return is_open() and f.is_alive() and used.get(f.name, -1) != game.turn

# --- Moods (GDD 26 Nov: nobody sees her number) ---------------------------------
static func mood(favour: int) -> String:
	if favour <= 2:
		return "cold"
	if favour <= 4:
		return "distant"
	if favour == 5:
		return "wary"
	if favour <= 7:
		return "warm"
	if favour <= 9:
		return "fond"
	return "devoted"

# --- Deeds: what she can be reminded of -----------------------------------------
# Something real a people did. She sees everything her protector does, so a
# deed done while she shelters with them is already known to her (told).
func record(f: Faction, text: String) -> void:
	if f == null:
		return
	var d: SunDaughter = game.daughter
	f.deeds.append({"turn": game.turn, "text": text, "told": d.shelters_with(f)})
	if f.deeds.size() > 12:
		f.deeds.pop_front()

# The newest deed of f she doesn't know yet (empty if none).
func fresh_deed(f: Faction) -> Dictionary:
	for i in range(f.deeds.size() - 1, -1, -1):
		var deed: Dictionary = f.deeds[i]
		if deed["told"]:
			continue
		if game.turn - deed["turn"] > GameSpeed.span(WHISPER_MEMORY):
			break
		return deed
	return {}

# --- Actions ----------------------------------------------------------------------
# Why f can't do this now ("" = it can).
func gift_problem(f: Faction) -> String:
	if not can_act(f):
		return "one court action a turn" if is_open() else "the court does not sit"
	if game.turn - last_gift.get(f.name, -100) < GameSpeed.span(GIFT_GAP):
		return "she had a gift from you lately"
	if f.favour >= GIFT_CAP:
		return "gifts won't move her further"
	if f.gold < gift_cost():
		return "needs %d Gold" % gift_cost()
	return ""

static func gift_cost() -> int:
	return GameSpeed.cost(GIFT_GOLD)

func gift(f: Faction) -> String:
	if gift_problem(f) != "":
		return ""
	used[f.name] = game.turn
	last_gift[f.name] = game.turn
	f.gold -= gift_cost()
	game.daughter.change_favour(f, GIFT_FAVOUR)
	stats["gifts"] += 1
	return "%s sent gifts to %s." % [who(f, true), SunDaughter.NAME]

func whisper_problem(f: Faction, target: Faction, lie: bool) -> String:
	if not can_act(f):
		return "one court action a turn" if is_open() else "the court does not sit"
	if target == f or not target.is_alive():
		return "no one to whisper about"
	if not lie and fresh_deed(target).is_empty():
		return "she knows nothing new of them"
	return ""

# Whisper to her about target: a real deed (sure), or a lie (a gamble).
# Returns the message.
func whisper(f: Faction, target: Faction, lie: bool) -> String:
	if whisper_problem(f, target, lie) != "":
		return ""
	used[f.name] = game.turn
	var d: SunDaughter = game.daughter
	if not lie:
		var deed := fresh_deed(target)
		deed["told"] = true
		d.change_favour(target, -1)
		stats["whispers"] += 1
		return "%s reminded %s that %s %s." % [who(f, true), SunDaughter.NAME, who(target), deed["text"]]
	stats["lies"] += 1
	if target != game.player and f == game.player:
		game.relation(target).change_trust(LIE_TRUST) # they hear of it
	if randf() < LIE_CHANCE:
		stats["lies_believed"] += 1
		d.change_favour(target, LIE_FAVOUR)
		return "%s whispered a lie about %s to %s, and she believed it." % [who(f, true), who(target), SunDaughter.NAME]
	d.change_favour(f, LIE_BACKFIRE)
	return "%s whispered a lie about %s to %s. She saw through it and thinks less of %s." % [who(f, true), who(target), SunDaughter.NAME, "you" if f == game.player else "them"]

func petition_problem(f: Faction) -> String:
	if not can_act(f):
		return "one court action a turn" if is_open() else "the court does not sit"
	if f.favour < PETITION_FAVOUR:
		return "she must be warm toward you first"
	if game.turn - last_petition.get(f.name, -100) < GameSpeed.span(PETITION_GAP):
		return "you asked her lately (again on turn %d)" % (last_petition[f.name] + GameSpeed.span(PETITION_GAP))
	return ""

# Her blessing: Food and Industry for the city.
func petition(f: Faction) -> String:
	if petition_problem(f) != "":
		return ""
	used[f.name] = game.turn
	last_petition[f.name] = game.turn
	f.food += GameSpeed.cost(PETITION_FOOD)
	f.industry += GameSpeed.cost(PETITION_INDUSTRY)
	stats["petitions"] += 1
	return "%s asked %s for her blessing: +%d Food, +%d Industry." % [who(f, true), SunDaughter.NAME, GameSpeed.cost(PETITION_FOOD), GameSpeed.cost(PETITION_INDUSTRY)]

# --- Positions ----------------------------------------------------------------------
func protector() -> Faction:
	var d: SunDaughter = game.daughter
	return d.holder if d.state == SunDaughter.State.SHELTERED else null

func voice_faction() -> Faction:
	return game.faction_named(voice) if voice != "" else null

func shieldbearer() -> Faction:
	var best: Faction = null
	var best_n := 0
	for f in game.factions:
		if not f.is_alive():
			continue
		var n: int = valour.get(f.name, []).filter(func(t): return game.turn - t <= GameSpeed.span(VALOUR_MEMORY)).size()
		if n > best_n:
			best_n = n
			best = f
	return best

# Her Voice: the people she trusts most after her protector (6+). A tie keeps
# whoever holds it. Called once a turn.
func update_voice() -> void:
	var holder := protector()
	var current := voice_faction()
	var best: Faction = null
	for f in game.factions:
		if not f.is_alive() or f == holder or f.favour < VOICE_FAVOUR:
			continue
		if best == null or f.favour > best.favour or (f.favour == best.favour and f == current):
			best = f
	var new_voice := best.name if best != null else ""
	if new_voice != voice:
		voice = new_voice
		if best != null:
			game.add_message("%s are now Her Voice at %s's court." % [who(best, true), SunDaughter.NAME])

# Someone's attack wounded Sköll: valour, and Favour for the Shieldbearer.
func wounded_skoll(by: Faction) -> void:
	if by == null or not is_open():
		return
	var turns: Array = valour.get(by.name, [])
	turns.append(game.turn)
	valour[by.name] = turns
	if shieldbearer() == by and game.turn - last_shield.get(by.name, -100) >= GameSpeed.span(SHIELD_GAP):
		last_shield[by.name] = game.turn
		game.daughter.change_favour(by, SHIELD_FAVOUR)
		stats["shield_favour"] += 1
		game.add_message("%s fought Sköll in %s's name as her Shieldbearer. Her Favour toward %s +%d." % [who(by, true), SunDaughter.NAME, "you" if by == game.player else "them", SHIELD_FAVOUR])

# Her protector refused her request: Her Voice may answer it instead.
# Returns true if an AI Voice answered (the player's Voice gets a pop-up).
func protector_refused(holder: Faction) -> void:
	var v := voice_faction()
	if v == null or v == holder or not v.is_alive():
		return
	var price := GameSpeed.cost(VOICE_ANSWER_COST)
	if v == game.player:
		game.pending_choices.append({"title": "HER VOICE", "text": "The %s refused %s's request. As Her Voice you may answer it in their stead." % [holder.name, SunDaughter.NAME], "options": [
			{"label": "Answer it (%d Industry): her Favour +1" % price, "effects": {"industry": -price, "her_favour": 1}, "result": "%s smiles on her Voice." % SunDaughter.NAME},
			{"label": "Leave it", "effects": {}, "result": "You keep out of it."},
		]})
		return
	var m: AIMind = game.mind_of(v)
	if v.industry >= price and m != null and m.grants_request():
		v.industry -= price
		game.daughter.change_favour(v, 1)
		stats["voice_answers"] += 1
		game.add_message("The %s, Her Voice, answered %s's request in %s stead." % [v.name, SunDaughter.NAME, "your" if holder == game.player else "the %s'" % holder.name])

# --- Her trial ----------------------------------------------------------------------
# The rival she now trusts more than her protector (highest Favour; null if none).
func rival_of(holder: Faction) -> Faction:
	var best: Faction = null
	for f in game.factions:
		if f == holder or not f.is_alive() or f.favour <= holder.favour:
			continue
		if best == null or f.favour > best.favour or (f.favour == best.favour and randf() < 0.5):
			best = f
	return best

static func trial_price(t: Dictionary) -> Dictionary:
	var out := {}
	for k in t["cost"]:
		out[k] = GameSpeed.cost(t["cost"][k])
	return out

static func price_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k in cost:
		parts.append("%d %s" % [cost[k], k.capitalize()])
	return ", ".join(parts)

static func can_pay(f: Faction, cost: Dictionary) -> bool:
	return f.food >= cost.get("food", 0) and f.industry >= cost.get("industry", 0) and f.gold >= cost.get("gold", 0)

static func pay(f: Faction, cost: Dictionary) -> void:
	f.food -= cost.get("food", 0)
	f.industry -= cost.get("industry", 0)
	f.gold -= cost.get("gold", 0)

func trial_on() -> bool:
	return not trial.is_empty()

# Her trial lapses if she is no longer with the people it was set for (she rose,
# walked out, was swallowed, traded or carried off). Called at the end of a turn.
func tidy() -> void:
	if trial_on() and (protector() == null or protector().name != trial["holder"]):
		trial = {}

# Once a turn (after she may have walked out): start, settle or fail her trial.
func check_trial() -> void:
	var g := game
	var holder := protector()
	if trial_on():
		if holder == null or g.faction_named(trial["holder"]) != holder:
			trial = {} # she is no longer there: the trial lapses
			return
		var contender: Faction = g.faction_named(trial["rival"])
		if holder != g.player: # an AI protector meets it when it can, by its personality
			var m: AIMind = g.mind_of(holder)
			if can_pay(holder, trial["cost"]) and (m == null or m.wants_sunna() or m.grants_request()):
				pass_trial()
				return
		if g.turn > trial["until"]:
			fail_trial(holder, contender)
		return
	if holder == null or not is_open() or g.turn - last_trial < GameSpeed.span(TRIAL_GAP):
		return
	var rival := rival_of(holder)
	if rival == null or rival.city_pos == HexMap.NO_CELL:
		return
	last_trial = g.turn
	if holder.favour < TRIAL_FAVOUR:
		stats["left"] += 1
		g.daughter.join(rival)
		g.add_message("%s trusts %s more than %s and goes to them. They call her %s." % [SunDaughter.NAME, "you" if rival == g.player else "the " + rival.name, "you" if holder == g.player else "the " + holder.name, SunDaughter.claim_name(rival)])
		record(holder, "lost her trust")
		return
	var t: Dictionary = TRIALS.pick_random()
	trial = {"holder": holder.name, "rival": rival.name, "title": t["title"], "text": t["text"], "cost": trial_price(t), "until": g.turn + GameSpeed.span(TRIAL_TURNS)}
	stats["trials"] += 1
	if holder == g.player:
		g.add_message("HER TRIAL: %s is drawn to the %s. To keep her, %s (%s) by turn %d." % [SunDaughter.NAME, rival.name, trial["text"], price_text(trial["cost"]), trial["until"]])
		g.pending_choices.append(trial_choice())
	elif rival == g.player:
		g.add_message("%s is drawn to you: she has set the %s a trial. If they fail it by turn %d, she comes to you." % [SunDaughter.NAME, holder.name, trial["until"]])
	else:
		g.add_message("%s has set the %s a trial: she is drawn to the %s." % [SunDaughter.NAME, holder.name, rival.name])

# The pop-up for the player's trial (also offered again from the Sunna panel).
func trial_choice() -> Dictionary:
	return {"title": "HER TRIAL: " + String(trial["title"]).to_upper(), "text": "%s is drawn to the %s. To keep her, %s by turn %d. Fail, and she goes to them." % [SunDaughter.NAME, trial["rival"], trial["text"], trial["until"]], "options": [
		{"label": "Meet it now (%s)" % price_text(trial["cost"]), "effects": {"meet_trial": true}, "result": ""},
		{"label": "Not yet (until turn %d)" % trial["until"], "effects": {}, "result": "She waits, watching."},
	]}

func trial_problem() -> String:
	if not trial_on() or trial["holder"] != game.player.name:
		return "no trial"
	if not can_pay(game.player, trial["cost"]):
		return "needs %s" % price_text(trial["cost"])
	return ""

func pass_trial() -> void:
	var g := game
	var holder: Faction = g.faction_named(trial["holder"])
	var rival: Faction = g.faction_named(trial["rival"])
	pay(holder, trial["cost"])
	g.daughter.change_favour(holder, TRIAL_PASS)
	if rival != null:
		g.daughter.change_favour(rival, TRIAL_RIVAL)
	stats["trials_passed"] += 1
	g.add_message("%s met %s's trial. She stays, and the %s's courting loses its pull." % [who(holder, true), SunDaughter.NAME, trial["rival"]] if holder != g.player else "You met %s's trial. She stays, and the %s's courting loses its pull. Her Favour +%d." % [SunDaughter.NAME, trial["rival"], TRIAL_PASS])
	trial = {}

func fail_trial(holder: Faction, rival: Faction) -> void:
	var g := game
	trial = {}
	stats["trials_failed"] += 1
	g.daughter.change_favour(holder, TRIAL_FAIL)
	record(holder, "failed her trial")
	if rival == null or not rival.is_alive():
		return
	g.daughter.join(rival)
	g.add_message("%s failed %s's trial. She goes to %s, who call her %s." % [who(holder, true), SunDaughter.NAME, "you" if rival == g.player else "the " + rival.name, SunDaughter.claim_name(rival)])

# --- The AIs play the court ------------------------------------------------------------
# Once a turn for each AI, by its goal and personality.
func ai_turn(f: Faction) -> void:
	if not can_act(f):
		return
	var g := game
	var m: AIMind = g.mind_of(f)
	if m == null:
		return
	var holder := protector()
	var wants := m.wants_sunna() or holder == f
	var upkeep: int = g.gold_change(f)
	var spare_gold: bool = f.gold - gift_cost() >= maxi(0, -upkeep) * 3
	var msg := ""
	if petition_problem(f) == "" and (holder == f or randf() < 0.25):
		msg = petition(f)
	elif wants and holder != null and holder != f and whisper_problem(f, holder, false) == "":
		msg = whisper(f, holder, false)
	elif gift_problem(f) == "" and spare_gold and randf() < (0.8 if wants else 0.25 * m.trait_value("devotion")):
		msg = gift(f)
	elif wants and holder != null and holder != f and randf() < 0.3 * (1.0 - m.trait_value("honour")):
		msg = whisper(f, holder, true)
	if msg != "":
		g.add_message(msg)

func who(f: Faction, cap := false) -> String:
	if f == game.player:
		return "You" if cap else "you"
	return ("The " if cap else "the ") + f.name
