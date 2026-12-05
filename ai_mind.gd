class_name AIMind
extends RefCounted

# One AI people's mind (GDD Systems, "AI that wants things", decided 24 Nov):
# its leader's PERSONALITY and its current GOAL. Instead of rolling dice for
# offers and wars, every few turns each AI picks a goal ("win Sunna", "take
# the Celts' land", "build up before Sköll", "make the Norse my ally") and its
# wars, offers and builds serve it until it succeeds or fails. Its personality
# (aggression, honour, greed, devotion to Sunna) bends which goals it picks and
# how it pursues them. Before it declares war it WARNS (it grows cold and says
# so), so a war never comes out of nowhere (GDD "warnings before acting").
#
# Rules only, no drawing. GameState keeps one AIMind per AI faction
# (GameState.minds, mind_of); diplomacy.gd and game_state.gd ask it what the
# AI wants. "game" is the GameState (a weak link, like Diplomacy's).

enum Goal { NONE, BUILD_UP, WIN_SUNNA, CONQUER, BEFRIEND }

const GOAL_TURNS := 5 # it thinks its goal over at least this often (span), sooner if it succeeds or fails
const WARN_TURNS := 2 # it threatens war this long before declaring it (span; a patient leader one turn more)
const WARN_COOL := -1 # its Trust toward you each turn it threatens you ("grows cold")...
const WARN_COOL_MAX := 3 # ...at most this much per threat
const WAR_AFTER_WARNING := 0.5 # once the warning time is up, the chance each turn that it strikes
const CONQUER_LOSSES := 2 # it gives up a conquest after losing this many armies (GDD: "or loses two armies")
const CONQUER_GAP := 2 # it only sets out to conquer someone at most this much stronger...
const NOISE := 1.0 # a little randomness when picking a goal, so the same leader doesn't always do the same

# The leaders (names from the GDD's Factions tab; their traits from "AI that
# wants things": "Izanagi devoted and patient, Nuada honourable and never
# forgets, Ares aggressive and respects strength"). Traits run 0 to 1.
const PERSONALITIES := {
	"Japanese": {"leader": "Izanagi", "aggression": 0.2, "honour": 0.6, "greed": 0.3, "devotion": 1.0, "patient": true,
		"summary": "devoted to Sunna, patient"},
	"Celtic": {"leader": "Nuada", "aggression": 0.4, "honour": 1.0, "greed": 0.3, "devotion": 0.5, "patient": false,
		"summary": "honourable, never forgets a broken oath"},
	"Greek": {"leader": "Ares", "aggression": 1.0, "honour": 0.3, "greed": 0.6, "devotion": 0.3, "patient": false,
		"summary": "aggressive, respects strength"},
}
const DEFAULT := {"leader": "", "aggression": 0.5, "honour": 0.5, "greed": 0.5, "devotion": 0.5, "patient": false, "summary": ""}

var game: GameState:
	get:
		return _game.get_ref()
var _game: WeakRef
var faction: Faction
var traits: Dictionary
var goal := Goal.NONE
var target := "" # the faction a CONQUER or BEFRIEND goal is aimed at (its name)
var goal_since := 0
var losses_at_start := 0 # Faction.armies_lost when the goal began
var threat := "" # the faction it is threatening with war (its name), "" = none
var threat_since := 0
var threat_why := ""
var threat_cooled := 0 # Trust it has already lost toward you over this threat
var sunna_seen := HexMap.NO_CELL # fair play: where it last SAW Sunna in the open (it has no secret knowledge)
var goals_picked := {} # Goal -> how many times (for tests)

func _init(p_game: GameState, f: Faction) -> void:
	_game = weakref(p_game)
	faction = f
	traits = PERSONALITIES.get(f.name, DEFAULT)

func leader() -> String:
	var n: String = traits["leader"]
	return n if n != "" else "The " + faction.name

func trait_value(key: String) -> float:
	return traits[key]

func summary() -> String:
	return traits["summary"]

func warn_turns() -> int:
	return GameSpeed.span(WARN_TURNS + (1 if traits["patient"] else 0))

# --- Thinking -------------------------------------------------------------------
# Called once a turn, before the AI acts: keep the goal, or pick a new one if it
# has succeeded, failed or run its time.
func think() -> void:
	if not faction.is_alive():
		return
	var why_over := goal_over()
	if goal == Goal.NONE or why_over != "" or game.turn - goal_since >= GameSpeed.span(GOAL_TURNS):
		pick_goal()

# Why the current goal is over ("" = it goes on).
func goal_over() -> String:
	var g := game
	var t := g.faction_named(target) if target != "" else null
	match goal:
		Goal.CONQUER:
			if t == null or not t.is_alive():
				return "gone"
			if t.overlord == faction.name:
				return "won"
			if faction.armies_lost - losses_at_start >= CONQUER_LOSSES:
				return "lost"
			if g.tribute_bound(faction, t):
				return "bound"
		Goal.WIN_SUNNA:
			var d := g.daughter
			if d.is_swallowed() or d.is_risen() or d.not_fallen():
				return "gone"
		Goal.BEFRIEND:
			var r := g.relation(faction)
			if r == null or r.at_war:
				return "lost"
			if r.pact_active():
				return "won"
	return ""

# Score every goal it could have and take the best (with a little noise).
func pick_goal() -> void:
	var g := game
	var best := Goal.BUILD_UP
	var best_target := ""
	var best_score := build_up_score() + randf() * NOISE
	var sunna := win_sunna_score()
	if sunna > -INF:
		sunna += randf() * NOISE
		if sunna > best_score:
			best = Goal.WIN_SUNNA
			best_score = sunna
			best_target = ""
	for other in g.factions:
		var s := conquer_score(other)
		if s > -INF:
			s += randf() * NOISE
			if s > best_score:
				best = Goal.CONQUER
				best_score = s
				best_target = other.name
	var friend := befriend_score()
	if friend > -INF:
		friend += randf() * NOISE
		if friend > best_score:
			best = Goal.BEFRIEND
			best_score = friend
			best_target = g.player.name
	set_goal(best, best_target)

func set_goal(new_goal: Goal, new_target: String) -> void:
	var changed := new_goal != goal or new_target != target
	goal = new_goal
	target = new_target
	goal_since = game.turn
	losses_at_start = faction.armies_lost
	goals_picked[new_goal] = goals_picked.get(new_goal, 0) + 1
	if threat != "" and not (new_goal == Goal.CONQUER and threat == target) and not (new_goal == Goal.WIN_SUNNA):
		lift_threat()
	if changed:
		var rumour := goal_rumour()
		if rumour != "":
			game.add_message(rumour)

# What word reaches you when it sets out on a goal (a rumour, not its plan).
func goal_rumour() -> String:
	var who := "%s of the %s" % [leader(), faction.name]
	match goal:
		Goal.CONQUER:
			var whom := "you" if target == game.player.name else "the " + target
			return "Rumour: %s is gathering armies and looks hard at %s." % [who, whom]
		Goal.WIN_SUNNA:
			if game.daughter.shelters_with(faction):
				return "Rumour: %s guards %s jealously." % [who, SunDaughter.NAME]
			return "Rumour: %s speaks of nothing but %s, their lost %s." % [who, SunDaughter.NAME, SunDaughter.claim_name(faction)]
		Goal.BEFRIEND:
			return "Rumour: %s speaks well of your people." % who
	return "" # (building up says nothing: it isn't news)

# Building up before Sköll: always possible; more so as he nears, when he hunts
# it, or when it is weaker than the others.
func build_up_score() -> float:
	var g := game
	var s := 1.0
	if g.turn >= GameSpeed.skoll_howl() - GameSpeed.span(2) and not g.skoll.active:
		s += 1.5
	if g.skoll.active and g.skoll.target == faction:
		s += 2.5
	var others := 0
	var total := 0
	for f in g.factions:
		if f != faction and f.is_alive():
			others += 1
			total += g.army_power(f)
	if others > 0 and g.army_power(faction) * others < total:
		s += 1.0
	return s

# Winning Sunna (or, holding her, keeping her and raising her): a devoted
# leader wants it most; it's only possible while her fate is open.
func win_sunna_score() -> float:
	var d := game.daughter
	if d.is_swallowed() or d.is_risen() or d.not_fallen():
		return -INF
	var s := trait_value("devotion") * 3.0
	if d.at_crater or d.is_rogue():
		s += 1.5 # she's there for the taking
	elif d.shelters_with(faction):
		s += 1.0 # keep her, and make her rise with us
	elif d.holder != null:
		# someone else holds her: it means war or a demand, so it must not be weaker
		if game.army_power(faction) < game.army_power(d.holder):
			s -= 2.0
	return s

# Conquering "other": an aggressive leader wants it most; never a much stronger
# people, never its own overlord or tributary, never its ally unless it
# distrusts you (Nathan, 4 Dec: an ally that trusts you stays loyal), and an
# honourable leader hardly ever turns on an ally.
func conquer_score(other: Faction) -> float:
	var g := game
	if other == faction or not other.is_alive() or g.tribute_bound(faction, other):
		return -INF
	var armies := faction.units.filter(func(u): return not u.is_scout()).size()
	if armies < 1:
		return -INF
	var gap := g.army_power(faction) - g.army_power(other)
	if gap < -CONQUER_GAP and not g.at_war(faction, other):
		return -INF
	var s := trait_value("aggression") * (3.0 + gap * 0.3) - trait_value("honour") * 0.5
	if g.at_war(faction, other):
		s += 1.5 # already at war: see it through
	if g.daughter.shelters_with(other):
		s += trait_value("devotion") * 1.5 # take her holder's city and she is ours
	if other == g.player:
		var r := g.relation(faction)
		if r.in_truce():
			return -INF
		if r.pact_active():
			if r.trust >= Diplomacy.RIVAL_BREAK_TRUST:
				return -INF
			s -= trait_value("honour") * 4.0
		s -= r.trust * 0.25 # it hates you: all the more reason
	elif g.turn < g.ai_truce_until.get(g.pair_key(faction, other), 0):
		return -INF
	if g.skoll.active and g.skoll.target == faction:
		s -= 2.0 # the wolf is at its own gates
	return s

# Making you its ally: a peaceful or honourable leader that trusts you, or one
# afraid of Sköll. (AIs make no alliances with each other yet.)
func befriend_score() -> float:
	var g := game
	var r := g.relation(faction)
	if r == null or r.at_war or r.pact_active() or r.is_oathbreaker() or g.tribute_bound(faction, g.player) or not g.player.is_alive():
		return -INF
	var s := (1.0 - trait_value("aggression")) * 1.5 + trait_value("honour") * 0.5 + r.trust * 0.25
	if g.turn >= GameSpeed.skoll_howl():
		s += 0.5
	if g.daughter.shelters_with(faction) and not g.recognised(faction):
		s += 1.5 # holding her, it needs another people to recognise her before she can rise
	return s

# --- What the goal means for the AI's choices --------------------------------------
func wants_war_on(other: Faction) -> String:
	var g := game
	if goal == Goal.CONQUER and target == other.name:
		return "%s wants your land" % leader() if other == g.player else "%s wants their land" % leader()
	if goal == Goal.WIN_SUNNA and g.daughter.shelters_with(other) and g.army_power(faction) >= g.army_power(other):
		return "%s wants %s, their lost sun" % [leader(), SunDaughter.claim_name(faction)]
	return ""

func wants_sunna() -> bool:
	return goal == Goal.WIN_SUNNA

func conquering() -> Faction:
	return game.faction_named(target) if goal == Goal.CONQUER else null

func befriending_player() -> bool:
	return goal == Goal.BEFRIEND

# --- Warnings before war (GDD: "a rival grows cold and complains before declaring war") ---
# It wants war on "other" for "why". The first time, it only threatens (a
# message, and toward you it grows cold); once the warning time is up it may
# strike. Returns true when it is time to declare war.
func ready_to_strike(other: Faction, why: String) -> bool:
	var g := game
	if threat != other.name:
		threat = other.name
		threat_since = g.turn
		threat_why = why
		threat_cooled = 0
		if other == g.player:
			g.add_message("WARNING: %s of the %s threatens you with war (%s). They will strike in %d turns or more unless things change." % [leader(), faction.name, why, warn_turns()])
		else:
			g.add_message("%s of the %s threatens the %s with war (%s)." % [leader(), faction.name, other.name, why])
		cool(other)
		return false
	threat_why = why
	cool(other)
	return g.turn - threat_since >= warn_turns() and randf() < WAR_AFTER_WARNING

# While it threatens you, its Trust in you falls a little each turn.
func cool(other: Faction) -> void:
	var g := game
	if other != g.player or threat_cooled >= WARN_COOL_MAX:
		return
	g.relation(faction).change_trust(WARN_COOL)
	threat_cooled -= WARN_COOL

# It no longer wants that war: it says so.
func lift_threat() -> void:
	if threat == "":
		return
	var g := game
	if threat == g.player.name and g.player.is_alive():
		g.add_message("%s of the %s steps back from war with you." % [leader(), faction.name])
	threat = ""
	threat_why = ""

func threatens(other: Faction) -> bool:
	return threat == other.name

# --- Fair play: it only knows where Sunna is if it has seen her --------------------------
func look_for_sunna() -> void:
	var g := game
	var d := g.daughter
	if not d.is_rogue():
		sunna_seen = HexMap.NO_CELL
		return
	if g.can_see(faction, d.pos):
		sunna_seen = d.pos
	elif sunna_seen != HexMap.NO_CELL:
		# it reached where it last saw her and she's gone: it has lost her trail
		for u in faction.units:
			if u.pos == sunna_seen or HexMap.is_neighbour(u.pos, sunna_seen):
				sunna_seen = HexMap.NO_CELL
				break

# Where its units should go to find her (NO_CELL: it doesn't know).
func sunna_goal() -> Vector2i:
	return sunna_seen

# --- Personality in small choices ---------------------------------------------------
# Does it grant one of Sunna's requests while it holds her? A devoted leader
# always does when it can; a greedy one often keeps its Industry.
func grants_request() -> bool:
	var keep := trait_value("greed") * (1.0 - trait_value("devotion"))
	return randf() >= keep

# Does it want rid of her when she's a burden? A devoted leader never gives her up.
func would_give_her_up() -> bool:
	return trait_value("devotion") < 0.8

# How much an army lead counts when it judges you (Ares respects strength).
func strength_weight() -> float:
	return 0.5 + trait_value("aggression")

# How long it refuses new oaths after you break one (Nuada never forgets: twice as long).
func oathbreaker_turns() -> int:
	var turns := GameSpeed.span(Diplomacy.OATHBREAKER_TURNS)
	return turns * 2 if trait_value("honour") >= 1.0 else turns

# Once it has warned an ally and the time is up, the chance it really breaks its
# oath (on top of WAR_AFTER_WARNING): Ares always, Izanagi 90%, Nuada 50%.
func break_oath_chance() -> float:
	return clampf(1.5 - trait_value("honour"), 0.0, 1.0)

func goal_name() -> String:
	match goal:
		Goal.BUILD_UP:
			return "build up"
		Goal.WIN_SUNNA:
			return "win Sunna"
		Goal.CONQUER:
			return "conquer the " + target
		Goal.BEFRIEND:
			return "befriend you"
	return "none"
