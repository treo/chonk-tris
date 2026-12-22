extends RefCounted
class_name TetrisGame

## Game rules are kept separate from drawing so they can be tested headlessly.
## Piece IDs are 1..7; zero is an empty cell.

enum State { PLAYING, PAUSED, GAME_OVER }

const WIDTH := 10
const HEIGHT := 20
const EMPTY := 0
const LOCK_DELAY := 0.5
const MAX_LOCK_RESETS := 15

const TYPES := ["I", "J", "L", "O", "S", "T", "Z"]
const SIZES := {"I": 4, "J": 3, "L": 3, "O": 2, "S": 3, "T": 3, "Z": 3}
const COLORS := {
	"I": 1, "J": 2, "L": 3, "O": 4, "S": 5, "T": 6, "Z": 7,
}

# The matrices use the conventional SRS spawn orientation. JLSTZ pieces use
# a 3x3 bounding box, I uses 4x4, and O uses a non-rotating 2x2 box.
const SHAPES := {
	"I": [
		[0, 0, 0, 0],
		[1, 1, 1, 1],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	],
	"J": [
		[1, 0, 0],
		[1, 1, 1],
		[0, 0, 0],
	],
	"L": [
		[0, 0, 1],
		[1, 1, 1],
		[0, 0, 0],
	],
	"O": [
		[1, 1],
		[1, 1],
	],
	"S": [
		[0, 1, 1],
		[1, 1, 0],
		[0, 0, 0],
	],
	"T": [
		[0, 1, 0],
		[1, 1, 1],
		[0, 0, 0],
	],
	"Z": [
		[1, 1, 0],
		[0, 1, 1],
		[0, 0, 0],
	],
}

# SRS kick coordinates are expressed with positive Y up, as in the SRS
# specification. is_valid() receives the converted board-space Y coordinate.
const JLSTZ_KICKS := {
	"0_1": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, -2), Vector2i(-1, -2)],
	"1_0": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, 2), Vector2i(1, 2)],
	"1_2": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, 2), Vector2i(1, 2)],
	"2_1": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, -2), Vector2i(-1, -2)],
	"2_3": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, -2), Vector2i(1, -2)],
	"3_2": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, 2), Vector2i(-1, 2)],
	"3_0": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, 2), Vector2i(-1, 2)],
	"0_3": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, -2), Vector2i(1, -2)],
}

const I_KICKS := {
	"0_1": [Vector2i(0, 0), Vector2i(-2, 0), Vector2i(1, 0), Vector2i(-2, -1), Vector2i(1, 2)],
	"1_0": [Vector2i(0, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(2, 1), Vector2i(-1, -2)],
	"1_2": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(2, 0), Vector2i(-1, 2), Vector2i(2, -1)],
	"2_1": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-2, 0), Vector2i(1, -2), Vector2i(-2, 1)],
	"2_3": [Vector2i(0, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(2, 1), Vector2i(-1, -2)],
	"3_2": [Vector2i(0, 0), Vector2i(-2, 0), Vector2i(1, 0), Vector2i(-2, -1), Vector2i(1, 2)],
	"3_0": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-2, 0), Vector2i(1, -2), Vector2i(-2, 1)],
	"0_3": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(2, 0), Vector2i(-1, 2), Vector2i(2, -1)],
}

var board: Array = []
var rng := RandomNumberGenerator.new()
var state: int = State.PLAYING

var current_type: String = ""
var current_rotation: int = 0
var current_x: int = 0
var current_y: int = 0

var bag: Array = []
var next_queue: Array = []
var held_type: String = ""
var can_hold: bool = true

var score: int = 0
var lines: int = 0
var level: int = 1
var last_clear: int = 0
var clear_flash: float = 0.0

var grounded: bool = false
var lock_timer: float = 0.0
var lock_resets: int = 0
var gravity_accumulator: float = 0.0

var _level_up_flash: float = 0.0

# Small event queue lets the view play sounds without coupling the rules to audio.
var events: Array = []


func _init() -> void:
	rng.randomize()
	reset()


func reset() -> void:
	board.clear()
	for y in range(HEIGHT):
		var row: Array = []
		for x in range(WIDTH):
			row.append(EMPTY)
		board.append(row)

	state = State.PLAYING
	current_type = ""
	current_rotation = 0
	current_x = 0
	current_y = 0
	bag.clear()
	next_queue.clear()
	held_type = ""
	can_hold = true
	score = 0
	lines = 0
	level = 1
	last_clear = 0
	clear_flash = 0.0
	_level_up_flash = 0.0
	events.clear()
	grounded = false
	lock_timer = 0.0
	lock_resets = 0
	gravity_accumulator = 0.0

	for i in range(5):
		next_queue.append(_take_from_bag())
	spawn_next()


func update(delta: float) -> void:
	if state != State.PLAYING:
		return
	clear_flash = maxf(0.0, clear_flash - delta)
	_level_up_flash = maxf(0.0, _level_up_flash - delta)

	if grounded:
		lock_timer += delta
		if lock_timer >= LOCK_DELAY:
			lock_piece()
		return

	gravity_accumulator += delta
	if gravity_accumulator < get_fall_interval():
		return
	gravity_accumulator = 0.0

	if is_valid(current_type, current_rotation, current_x, current_y + 1):
		current_y += 1
		if not is_valid(current_type, current_rotation, current_x, current_y + 1):
			grounded = true
			lock_timer = 0.0
	else:
		grounded = true
		lock_timer = 0.0


func get_fall_interval() -> float:
	return maxf(0.08, 0.8 * pow(0.85, level - 1))


func try_move(dx: int, dy: int) -> bool:
	if state != State.PLAYING or current_type.is_empty():
		return false
	var new_x := current_x + dx
	var new_y := current_y + dy
	if not is_valid(current_type, current_rotation, new_x, new_y):
		if dy > 0:
			grounded = true
			# A failed downward move must not keep resetting the lock delay.
		return false

	current_x = new_x
	current_y = new_y
	grounded = not is_valid(current_type, current_rotation, current_x, current_y + 1)
	if lock_resets < MAX_LOCK_RESETS:
		lock_timer = 0.0
		lock_resets += 1
	if dx != 0:
		events.append("move")
	return true


func soft_drop() -> bool:
	if state != State.PLAYING or current_type.is_empty():
		return false
	if is_valid(current_type, current_rotation, current_x, current_y + 1):
		current_y += 1
		score += 1
		grounded = not is_valid(current_type, current_rotation, current_x, current_y + 1)
		lock_timer = 0.0
		events.append("move")
		return true
	grounded = true
	# Keep the existing lock timer when the piece is already resting.
	return false


func hard_drop() -> int:
	if state != State.PLAYING or current_type.is_empty():
		return 0
	var distance := 0
	while is_valid(current_type, current_rotation, current_x, current_y + 1):
		current_y += 1
		distance += 1
	score += distance * 2
	events.append("drop")
	lock_piece()
	return distance


func rotate_piece(direction: int) -> bool:
	if state != State.PLAYING or current_type.is_empty() or current_type == "O":
		return false
	var new_rotation := posmod(current_rotation + direction, 4)
	var kicks := _get_kicks(current_type, current_rotation, new_rotation)
	for kick in kicks:
		var test_x: int = current_x + kick.x
		# SRS tables use positive Y up; board coordinates use positive Y down.
		var test_y: int = current_y - kick.y
		if is_valid(current_type, new_rotation, test_x, test_y):
			current_rotation = new_rotation
			current_x = test_x
			current_y = test_y
			grounded = not is_valid(current_type, current_rotation, current_x, current_y + 1)
			if lock_resets < MAX_LOCK_RESETS:
				lock_timer = 0.0
				lock_resets += 1
			events.append("rotate")
			return true
	return false


func hold_piece() -> bool:
	if state != State.PLAYING or current_type.is_empty() or not can_hold:
		return false
	var old_type := current_type
	if held_type.is_empty():
		held_type = old_type
		spawn_next()
	else:
		var swap_type := held_type
		held_type = old_type
		spawn_piece(swap_type)
	can_hold = false
	lock_timer = 0.0
	lock_resets = 0
	gravity_accumulator = 0.0
	events.append("hold")
	return state == State.PLAYING


func lock_piece() -> void:
	if state != State.PLAYING or current_type.is_empty():
		return
	var blocked_above := false
	for cell in get_current_cells():
		var x: int = current_x + cell.x
		var y: int = current_y + cell.y
		if y < 0:
			blocked_above = true
		elif y < HEIGHT and x >= 0 and x < WIDTH:
			board[y][x] = COLORS[current_type]

	if blocked_above:
		state = State.GAME_OVER
		events.append("game_over")
		return
	events.append("lock")

	last_clear = clear_lines()
	if last_clear > 0:
		var clear_scores := [0, 100, 300, 500, 800]
		score += clear_scores[last_clear] * level
		lines += last_clear
		var old_level := level
		level = int(lines / 10) + 1
		if level > old_level:
			_level_up_flash = 1.0
			events.append("level")
		events.append("clear")
		clear_flash = 0.28

	can_hold = true
	lock_resets = 0
	lock_timer = 0.0
	gravity_accumulator = 0.0
	grounded = false
	spawn_next()


func clear_lines() -> int:
	var remaining: Array = []
	for row in board:
		if row.count(EMPTY) > 0:
			remaining.append(row)
	var cleared := HEIGHT - remaining.size()
	for i in range(cleared):
		var row: Array = []
		for x in range(WIDTH):
			row.append(EMPTY)
		remaining.push_front(row)
	board = remaining
	return cleared


func spawn_next() -> void:
	_ensure_queue()
	var type: String = next_queue.pop_front()
	_ensure_queue()
	spawn_piece(type)


func spawn_piece(type: String) -> void:
	current_type = type
	current_rotation = 0
	var size: int = SIZES[type]
	current_x = int((WIDTH - size) / 2.0)
	current_y = 0
	grounded = false
	lock_timer = 0.0
	lock_resets = 0
	gravity_accumulator = 0.0
	if not is_valid(type, current_rotation, current_x, current_y):
		state = State.GAME_OVER
		events.append("game_over")


func is_valid(type: String, rotation: int, piece_x: int, piece_y: int) -> bool:
	for cell in get_cells(type, rotation):
		var x: int = piece_x + cell.x
		var y: int = piece_y + cell.y
		if x < 0 or x >= WIDTH or y >= HEIGHT:
			return false
		# Cells above the visible field are legal during SRS kicks and spawn.
		if y >= 0 and board[y][x] != EMPTY:
			return false
	return true


func get_cells(type: String, rotation: int) -> Array:
	var matrix := _get_matrix(type, rotation)
	var cells: Array = []
	for y in range(matrix.size()):
		for x in range(matrix[y].size()):
			if matrix[y][x] != 0:
				cells.append(Vector2i(x, y))
	return cells


func get_current_cells() -> Array:
	if current_type.is_empty():
		return []
	return get_cells(current_type, current_rotation)


func get_ghost_y() -> int:
	if current_type.is_empty():
		return current_y
	var ghost_y := current_y
	while is_valid(current_type, current_rotation, current_x, ghost_y + 1):
		ghost_y += 1
	return ghost_y


func toggle_pause() -> void:
	if state == State.PLAYING:
		state = State.PAUSED
		events.append("pause")
	elif state == State.PAUSED:
		state = State.PLAYING
		events.append("pause")


func _ensure_queue() -> void:
	while next_queue.size() < 4:
		next_queue.append(_take_from_bag())


func _take_from_bag() -> String:
	if bag.is_empty():
		bag = [0, 1, 2, 3, 4, 5, 6]
		# Fisher-Yates with the game's own RNG keeps tests reproducible.
		for i in range(bag.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var temporary = bag[i]
			bag[i] = bag[j]
			bag[j] = temporary
	return TYPES[bag.pop_back()]


func _get_matrix(type: String, rotation: int) -> Array:
	var source: Array = SHAPES[type]
	var matrix: Array = []
	for row in source:
		matrix.append(row.duplicate())
	for i in range(posmod(rotation, 4)):
		matrix = _rotate_matrix(matrix)
	return matrix


func _rotate_matrix(matrix: Array) -> Array:
	var size := matrix.size()
	var rotated: Array = []
	for y in range(size):
		var row: Array = []
		for x in range(size):
			row.append(0)
		rotated.append(row)
	for y in range(size):
		for x in range(size):
			rotated[x][size - 1 - y] = matrix[y][x]
	return rotated


func _get_kicks(type: String, from_rotation: int, to_rotation: int) -> Array:
	if type == "O":
		return [Vector2i.ZERO]
	var table := I_KICKS if type == "I" else JLSTZ_KICKS
	var key := "%d_%d" % [from_rotation, to_rotation]
	return table.get(key, [Vector2i.ZERO])
