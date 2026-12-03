class_name GameSpeed

# Game speed (standard 4X, GDD 26 Nov): how long a game lasts. Normal is the
# real game (160 turns), Long 240, Short 40 (for testing, and the speed every
# number in the prototype was tuned at).
#
# Every turn number in the code is written for the Short game (40 turns), and
# goes through one of these three helpers so it stretches with the speed:
#   at(t)     WHEN something happens, a story beat or "from turn t": stretches
#             with the length of the game (x4 on Normal, x6 on Long), so the
#             story keeps its place in percent of the game (GDD "Story and pacing")
#   span(n)   HOW LONG something lasts or how often it comes back (an oath's
#             length, a truce, the gap between Sunna's requests, Sköll's time in
#             the void, the season's calendar): stretches by PACE (x2 / x3)
#   cost(n)   what building and growing cost (Industry, the Food to grow, the
#             Industry a ruin gives): also x PACE, as Civ's game speeds do
# Things that happen every turn stay the same at every speed: moves, sight, HP,
# healing, damage, Food/Industry/Gold made and paid each turn.
#
# Why PACE and not the full x4: a game 4 times longer on a map 3 times bigger
# should let you build more, but not stretch every oath and truce to a quarter
# of the game. (Civ 6 does the same: Marathon is 6x the turns, 3x the costs.)
#
# The speed is a "static" setting (one game at a time): GameState sets it when
# a game starts. Short leaves every number exactly as it was.

enum Speed { SHORT, NORMAL, LONG }

const NAMES := ["Short", "Normal", "Long"]
const LENGTHS := [40, 160, 240] # turns in a game
const PACE := [1.0, 2.0, 3.0] # costs and recurring gaps are multiplied by this
const SHORT_LENGTH := 40 # the length every turn number in the code is written for

static var current := Speed.SHORT

static func length() -> int:
	return LENGTHS[current]

static func name_of(speed: int) -> String:
	return NAMES[speed]

# The turn a Short-game turn t becomes at this speed (a story beat).
static func at(t: int) -> int:
	if current == Speed.SHORT:
		return t
	return maxi(1, roundi(t * float(length()) / SHORT_LENGTH))

# How long a span of n Short-game turns lasts at this speed.
static func span(n: int) -> int:
	if current == Speed.SHORT or n <= 0:
		return n
	return maxi(1, roundi(n * PACE[current]))

# What a Short-game cost of n becomes at this speed.
static func cost(n: int) -> int:
	return span(n)
