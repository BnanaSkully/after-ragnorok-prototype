class_name IslandMap

# The island map (GDD, decided 24 Nov; "Landfall scatters each people onto its
# own island", 26 Nov), as the RULES see it. A new one every game, always the
# same shape:
#   - four peoples' islands, one in each corner of the map (each people lands
#     on its own; the player's is picked at random)
#   - a small island in the middle, unreachable at first: the crater island of
#     GDD step 3 (the meteor, crater and ward are not built yet, so for now it
#     is empty land with ruins on it)
#   - Sköll's island, small and dead, at the top edge between the two top islands
#   - root bridges of Yggdrasil (Terrain.Type.ROOT) over the water:
#       * between neighbouring peoples' islands from the start, except across
#         the top, where Sköll's island sits (so rivals meet early: GDD "rivals
#         must be close enough to bump into before 15%")
#       * from every people's island to the middle island: they grow a little
#         each turn and reach it on the "roots reach the crater" beat
#         (GameSpeed.roots_reach_centre: turn 45 of 160)
#       * Sköll's own root, from his island to the middle island: it grows from
#         the turn he appears there and lands a turn or two after the others
#         (GameSpeed.skoll_arrival), and then he crosses
# Only data and hex coordinates here; GameState keeps the result and grows the
# roots (GameState "Islands").

const COLS := 28 # GDD default suggested 24 Nov: about 28 x 20
const ROWS := 20
# Where the islands sit before a little random jitter.
const PEOPLE_CENTRES := [Vector2i(6, 4), Vector2i(21, 4), Vector2i(6, 15), Vector2i(21, 15)]
const MIDDLE_CENTRE := Vector2i(14, 10)
const SKOLL_CENTRE := Vector2i(14, 1)
const JITTER := 1 # each people's island moves up to this many hexes
# Island sizes: every hex within CORE of the centre is land, then a ragged coast.
const PEOPLE_CORE := 3
const PEOPLE_COAST := [0.75, 0.3] # chance a hex 4 / 5 away is land (5 only beside land)
const MIDDLE_CORE := 2
const MIDDLE_COAST := [0.5] # 3 away
const SKOLL_CORE := 1
# The bridges that exist from turn 1: [island, island], by index into PEOPLE_CENTRES
# (0 top left, 1 top right, 2 bottom left, 3 bottom right). No bridge across the top.
const START_BRIDGES := [[0, 2], [2, 3], [3, 1]]
const MIDDLE := 4 # island numbers in "island_of"
const SKOLL := 5
# Land types on the islands (no lakes: an island of 60 hexes has no room).
const LAND_WEIGHTS := [56, 24, 14, 6]
const SKOLL_LAND := [Terrain.Type.HILLS, Terrain.Type.MOUNTAINS]

# A new island map. Returns {
#   "terrain": hex -> Terrain.Type,
#   "island_of": hex -> island number (0-3 peoples, MIDDLE, SKOLL) for land hexes,
#   "cities": the 4 peoples' city hexes (each island's centre, plains),
#   "middle": the middle island's centre hex,
#   "den": Sköll's hex on his island,
#   "middle_roots": [[hexes from a people's island to the middle, in growing order], ...],
#   "skoll_root": [hexes from his island to the middle, in growing order] }
static func generate() -> Dictionary:
	for attempt in 50:
		var result := try_generate()
		if not result.is_empty():
			return result
	return try_generate(true) # (never seen: give up on the checks)

static func try_generate(force := false) -> Dictionary:
	var terrain := {}
	var island_of := {}
	for row in ROWS:
		for col in COLS:
			terrain[Vector2i(col, row)] = Terrain.Type.WATER
	var cities: Array[Vector2i] = []
	for i in PEOPLE_CENTRES.size():
		var centre: Vector2i = PEOPLE_CENTRES[i] + Vector2i(randi_range(-JITTER, JITTER), randi_range(-JITTER, JITTER))
		cities.append(centre)
		raise_island(terrain, island_of, centre, i, PEOPLE_CORE, PEOPLE_COAST)
	raise_island(terrain, island_of, MIDDLE_CENTRE, MIDDLE, MIDDLE_CORE, MIDDLE_COAST)
	raise_island(terrain, island_of, SKOLL_CENTRE, SKOLL, SKOLL_CORE, [])
	# Land on each island: weighted and clumped like the classic map, kept inside the island.
	for c in island_of:
		terrain[c] = pick_land() if island_of[c] != SKOLL else SKOLL_LAND.pick_random()
	for p in 2:
		var copy := terrain.duplicate()
		for c in island_of:
			if island_of[c] == SKOLL or randf() >= 0.5:
				continue
			var same := HexMap.neighbours(c).filter(func(n): return island_of.get(n, -1) == island_of[c])
			if not same.is_empty():
				copy[c] = terrain[same.pick_random()]
		terrain = copy
	for city in cities: # a city on plains with open land around it
		terrain[city] = Terrain.Type.PLAINS
		for n in HexMap.neighbours(city):
			if island_of.get(n, -1) == island_of[city] and not Terrain.passable(terrain[n]):
				terrain[n] = Terrain.Type.PLAINS
	terrain[MIDDLE_CENTRE] = Terrain.Type.PLAINS
	var den := SKOLL_CENTRE
	terrain[den] = Terrain.Type.HILLS
	# Root bridges between neighbouring peoples (from turn 1).
	for pair in START_BRIDGES:
		for c in root_path(terrain, island_of, pair[0], pair[1]):
			terrain[c] = Terrain.Type.ROOT
	# Roots still to grow: to the middle island, and Sköll's.
	var middle_roots: Array = []
	for i in PEOPLE_CENTRES.size():
		middle_roots.append(root_path(terrain, island_of, i, MIDDLE))
	var skoll_root := root_path(terrain, island_of, SKOLL, MIDDLE)
	if not force and not checks_pass(terrain, island_of, cities, middle_roots, skoll_root):
		return {}
	return {"terrain": terrain, "island_of": island_of, "cities": cities, "middle": MIDDLE_CENTRE,
		"den": den, "middle_roots": middle_roots, "skoll_root": skoll_root}

# Every hex within "core" of the centre becomes land of this island, then each
# ring further out with the chance in "coast" (only beside land already raised).
static func raise_island(terrain: Dictionary, island_of: Dictionary, centre: Vector2i, id: int, core: int, coast: Array) -> void:
	for row in ROWS:
		for col in COLS:
			var c := Vector2i(col, row)
			if HexMap.in_bounds(c) and HexMap.hex_distance(c, centre) <= core:
				island_of[c] = id
				terrain[c] = Terrain.Type.PLAINS
	for ring in coast.size():
		var reach: int = core + 1 + ring
		var raised: Array[Vector2i] = []
		for row in ROWS:
			for col in COLS:
				var c := Vector2i(col, row)
				if island_of.has(c) or HexMap.hex_distance(c, centre) != reach:
					continue
				var beside := HexMap.neighbours(c).any(func(n): return island_of.get(n, -1) == id)
				# keep a channel of water between islands (no two islands touching)
				var touches_other := HexMap.neighbours(c).any(func(n): return island_of.has(n) and island_of[n] != id)
				if beside and not touches_other and randf() < coast[ring]:
					raised.append(c)
		for c in raised:
			island_of[c] = id
			terrain[c] = Terrain.Type.PLAINS

static func pick_land() -> int:
	var roll := randi() % 100
	for t in LAND_WEIGHTS.size():
		if roll < LAND_WEIGHTS[t]:
			return t
		roll -= LAND_WEIGHTS[t]
	return Terrain.Type.PLAINS

# The water hexes of a root bridge from island a to island b, from a's side to
# b's: it starts at the two land hexes nearest each other (passable ones) and
# walks straight across, one hex at a time.
static func root_path(terrain: Dictionary, island_of: Dictionary, a: int, b: int) -> Array[Vector2i]:
	var from := HexMap.NO_CELL
	var to := HexMap.NO_CELL
	var best := 999
	for c in island_of:
		if island_of[c] != a or not Terrain.passable(terrain[c]):
			continue
		for d in island_of:
			if island_of[d] != b or not Terrain.passable(terrain[d]):
				continue
			var dist := HexMap.hex_distance(c, d)
			if dist < best:
				best = dist
				from = c
				to = d
	var path: Array[Vector2i] = []
	var at := from
	var been := {from: true}
	while at != to:
		var next := HexMap.NO_CELL
		var next_d := 999
		for n in HexMap.neighbours(at):
			if (island_of.has(n) and n != to) or been.has(n):
				continue # round other land, never over it, and never back over itself
			var dn := HexMap.hex_distance(n, to)
			# straight on; on a tie prefer water already a root, then any water
			if dn < next_d or (dn == next_d and terrain[n] == Terrain.Type.ROOT):
				next_d = dn
				next = n
		if next == HexMap.NO_CELL or path.size() > COLS + ROWS:
			return [] as Array[Vector2i] # (boxed in or wandering: checks_pass rejects this map)
		at = next
		been[at] = true
		if at == to or island_of.has(at):
			break
		if terrain[at] == Terrain.Type.WATER or terrain[at] == Terrain.Type.ROOT:
			path.append(at)
	return path

# A usable map: every people's island all in one piece and joined to the
# others by the starting bridges, with no way onto the middle island or
# Sköll's before the roots grow; the roots really reach the middle island.
static func checks_pass(terrain: Dictionary, island_of: Dictionary, cities: Array[Vector2i], middle_roots: Array, skoll_root: Array[Vector2i]) -> bool:
	# every passable hex on the peoples' islands and their bridges, reachable from the first city
	var want := 0
	for c in terrain:
		if Terrain.passable(terrain[c]) and island_of.get(c, -1) < MIDDLE:
			want += 1
	var seen := {cities[0]: true}
	var queue: Array[Vector2i] = [cities[0]]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for n in HexMap.neighbours(c):
			if not Terrain.passable(terrain[n]):
				continue
			if island_of.get(n, -1) >= MIDDLE:
				return false # a starting bridge runs beside the middle island or Sköll's: they'd be reachable on turn 1
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	if seen.size() != want:
		return false
	# no root still to grow may run over land or a starting bridge
	for path in middle_roots + [skoll_root]:
		if path.is_empty():
			return false
		for c in path:
			if terrain[c] != Terrain.Type.WATER:
				return false
	# the middle island's land all joined up
	var middle: Array = island_of.keys().filter(func(c): return island_of[c] == MIDDLE and Terrain.passable(terrain[c]))
	var mseen := {middle[0]: true}
	var mq: Array = [middle[0]]
	while not mq.is_empty():
		var c: Vector2i = mq.pop_front()
		for n in HexMap.neighbours(c):
			if not mseen.has(n) and island_of.get(n, -1) == MIDDLE and Terrain.passable(terrain[n]):
				mseen[n] = true
				mq.append(n)
	return mseen.size() == middle.size()

# How many hexes of a root (of "length") have grown on "turn", growing evenly
# from turn "start" (none yet) to turn "done" (all of it).
static func grown(length: int, turn: int, start: int, done: int) -> int:
	if turn <= start:
		return 0
	if turn >= done:
		return length
	return clampi(floori(length * float(turn - start) / (done - start)), 0, length)
