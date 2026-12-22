extends SceneTree

const Game = preload("res://scripts/tetris_game.gd")

var failures := 0


func _initialize() -> void:
	_test_initial_state()
	_test_seven_bag()
	_test_movement_and_drop()
	_test_hold()
	_test_line_clear_and_scoring()
	_test_rotation()
	_test_pause()
	_test_lock_delay()
	_test_level_up()
	_test_game_over()
	if failures == 0:
		print("All Tetris rule tests passed.")
	else:
		printerr("%d Tetris rule test(s) failed." % failures)
	quit(failures)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _test_initial_state() -> void:
	var game = Game.new()
	_check(game.board.size() == 20, "board has 20 rows")
	_check(game.board[0].size() == 10, "board has 10 columns")
	_check(not game.current_type.is_empty(), "a piece spawns")
	_check(game.next_queue.size() >= 3, "next queue is populated")
	_check(game.is_valid(game.current_type, game.current_rotation, game.current_x, game.current_y), "spawn is valid")


func _test_seven_bag() -> void:
	var game = Game.new()
	game.bag.clear()
	var seen := {}
	for i in range(7):
		var type: String = game._take_from_bag()
		seen[type] = true
	_check(seen.size() == 7, "one bag contains all seven unique pieces")


func _test_movement_and_drop() -> void:
	var game = Game.new()
	game.spawn_piece("O")
	var start_x: int = game.current_x
	_check(game.try_move(-1, 0) and game.current_x == start_x - 1, "horizontal movement")
	var old_score: int = game.score
	var distance: int = game.hard_drop()
	_check(distance > 0, "hard drop travels downward")
	_check(game.score == old_score + distance * 2, "hard drop awards two points per cell")
	_check(game.current_type != "O" or game.current_y == 0, "a new piece spawns after locking")


func _test_hold() -> void:
	var game = Game.new()
	game.spawn_piece("T")
	var original: String = game.current_type
	_check(game.hold_piece(), "hold succeeds when available")
	_check(game.held_type == original, "hold stores the current piece")
	_check(not game.can_hold, "hold cannot be used twice in one piece")
	_check(not game.hold_piece(), "second hold is rejected")
	game.lock_piece()
	_check(game.can_hold, "locking re-enables hold")


func _test_line_clear_and_scoring() -> void:
	var game = Game.new()
	game.spawn_piece("I")
	# Fill the bottom row except for the four cells occupied by a horizontal I.
	for x in range(4, 10):
		game.board[19][x] = 2
	game.current_x = 0
	game.current_y = 18
	game.hard_drop()
	_check(game.lines == 1, "a completed row is cleared")
	_check(game.score >= 100, "single line clear awards points")
	_check(game.board[19].count(0) == 10, "cleared row becomes empty")


func _test_rotation() -> void:
	var game = Game.new()
	game.spawn_piece("T")
	_check(game.rotate_piece(1), "clockwise rotation succeeds")
	_check(game.current_rotation == 1, "rotation state advances")
	_check(game.get_current_cells().size() == 4, "rotation preserves four cells")
	_check(game.rotate_piece(-1), "counterclockwise rotation succeeds")
	_check(game.current_rotation == 0, "counterclockwise rotation restores state")


func _test_lock_delay() -> void:
	var game = Game.new()
	game.spawn_piece("O")
	game.current_y = 18
	game.grounded = true
	game.lock_timer = 0.0
	_check(not game.soft_drop(), "soft drop cannot move through the floor")
	game.update(0.25)
	game.soft_drop()
	game.update(0.25)
	_check(game.board[19].count(0) < 10, "lock delay expires even while Down is held")


func _test_level_up() -> void:
	var game = Game.new()
	game.lines = 9
	game.spawn_piece("I")
	for x in range(4, 10):
		game.board[19][x] = 2
	game.current_x = 0
	game.current_y = 18
	game.hard_drop()
	_check(game.lines == 10 and game.level == 2, "ten lines advances the level")


func _test_game_over() -> void:
	var game = Game.new()
	game.board[1][4] = 1
	game.spawn_piece("O")
	_check(game.state == Game.State.GAME_OVER, "blocked spawn ends the game")


func _test_pause() -> void:
	var game = Game.new()
	game.spawn_piece("T")
	var old_y: int = game.current_y
	game.toggle_pause()
	game.update(10.0)
	_check(game.current_y == old_y, "pause stops gravity")
	game.toggle_pause()
	_check(game.state == Game.State.PLAYING, "pause toggles back to play")
