class_name HexMap

# The hex grid as the RULES see it: map size, which hexes exist, how far apart
# two hexes are, and which hexes touch. No pixels or screen positions here, so
# the rules work the same however the map is drawn (2D now, maybe 3D later).
# Pointy-top hexes in offset rows (every odd row is shifted right by half a hex).
# Everything here is "static": other scripts call HexMap.hex_distance(a, b).
# Where hexes appear on screen is in hex_view_2d.gd.

# The map's size. Not constants any more: the classic map is 15 x 11, the
# island map 28 x 20 (island_map.gd). GameState sets it when a game starts
# (set_size); everything else just reads HexMap.COLS and HexMap.ROWS.
static var COLS := 15
static var ROWS := 11
const NO_CELL := Vector2i(-1, -1) # means "no hex", e.g. a unit that isn't on the map

static func set_size(cols: int, rows: int) -> void:
	COLS = cols
	ROWS = rows

static func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < COLS and cell.y >= 0 and cell.y < ROWS

# How many steps apart two hexes are. Converts our offset rows into
# "cube" hex coordinates, where distance is easy to work out.
static func hex_distance(a: Vector2i, b: Vector2i) -> int:
	@warning_ignore("integer_division") # (always even: exact)
	var aq := a.x - (a.y - (a.y & 1)) / 2
	@warning_ignore("integer_division")
	var bq := b.x - (b.y - (b.y & 1)) / 2
	var dq := aq - bq
	var dr := a.y - b.y
	@warning_ignore("integer_division") # (always even: exact)
	return (absi(dq) + absi(dr) + absi(dq + dr)) / 2

# Two different hexes on the map that share an edge.
static func is_neighbour(a: Vector2i, b: Vector2i) -> bool:
	return in_bounds(a) and in_bounds(b) and a != b and hex_distance(a, b) == 1

# All hexes touching this one (only ones on the map). In offset rows the six
# neighbours depend on whether the row is even or odd (odd rows sit half a hex right).
const EVEN_ROW_STEPS := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1)]
const ODD_ROW_STEPS := [Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]

static func neighbours(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not in_bounds(cell):
		return result
	for step in (ODD_ROW_STEPS if cell.y & 1 else EVEN_ROW_STEPS):
		var c: Vector2i = cell + step
		if in_bounds(c):
			result.append(c)
	return result
