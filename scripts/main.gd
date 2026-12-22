extends Control

const GAME_SCRIPT = preload("res://scripts/tetris_game.gd")
const AUDIO_SCRIPT = preload("res://scripts/audio_manager.gd")

# A portrait, Art Deco interpretation of the supplied reference.
const VIEW_SIZE := Vector2(1122, 1402)
const BOARD_POS := Vector2(260, 180)
const CELL := 58.0
const BOARD_SIZE := Vector2(580, 1160)

const BG := Color(0.025, 0.035, 0.12)
const PANEL := Color(0.045, 0.055, 0.14)
const PANEL_LIGHT := Color(0.065, 0.075, 0.17)
const GOLD := Color(0.88, 0.68, 0.30)
const GOLD_LIGHT := Color(1.0, 0.88, 0.52)
const GOLD_DIM := Color(0.43, 0.33, 0.16)
const GRID := Color(0.16, 0.20, 0.38)
const TEXT := Color(0.96, 0.88, 0.65)
const MUTED := Color(0.62, 0.56, 0.40)
const PINK := Color(1.0, 0.30, 0.42)
const CYAN := Color(0.10, 0.85, 0.95)
const PIECE_COLORS := [
	Color(0, 0, 0), # empty
	Color(0.05, 0.85, 0.95), # I — cyan
	Color(0.12, 0.28, 0.95), # J — blue
	Color(1.0, 0.58, 0.12), # L — orange
	Color(1.0, 0.82, 0.12), # O — yellow
	Color(0.10, 0.85, 0.25), # S — green
	Color(0.72, 0.20, 1.0), # T — purple
	Color(1.0, 0.16, 0.24), # Z — red
]

const RESTART_RECT := Rect2(15, 1364, 150, 30)
const PAUSE_RECT := Rect2(180, 1364, 150, 30)
const MUTE_RECT := Rect2(957, 1364, 150, 30)
const OVERLAY_BUTTON_RECT := Rect2(411, 780, 300, 54)

const SCORE_RECT := Rect2(15, 220, 215, 220)
const LEVEL_RECT := Rect2(15, 475, 215, 180)
const LINES_RECT := Rect2(15, 690, 215, 185)
const NEXT_RECT := Rect2(892, 220, 215, 360)
const HOLD_RECT := Rect2(892, 610, 215, 180)

var game
var audio
var font: Font
var title_font: Font
var high_score: int = 0

var _last_state: int = -1
var _save_path := "user://neon_tetris.cfg"
var _repeat_timers := {"left": 0.0, "right": 0.0, "down": 0.0}
var _repeat_active := {"left": false, "right": false, "down": false}
var _repeat_delay_done := {"left": false, "right": false, "down": false}


func _ready() -> void:
	font = load("res://assets/ArtDecoSans.ttf")
	title_font = load("res://assets/ArtDecoSerif.ttf")
	if font == null:
		font = ThemeDB.fallback_font
	if title_font == null:
		title_font = font
	game = GAME_SCRIPT.new()
	audio = AUDIO_SCRIPT.new()
	add_child(audio)
	_load_high_score()
	focus_mode = Control.FOCUS_ALL
	grab_focus()
	queue_redraw()


func _process(delta: float) -> void:
	if game == null:
		return
	if game.state == GAME_SCRIPT.State.PLAYING:
		game.update(delta)

	for event_name in game.events:
		audio.play_sfx(event_name)
	game.events.clear()

	if game.score > high_score:
		high_score = game.score
	if game.state == GAME_SCRIPT.State.GAME_OVER and _last_state != GAME_SCRIPT.State.GAME_OVER:
		_on_game_over()
	_last_state = game.state

	_update_repeat("left", delta, KEY_LEFT, KEY_A, "left")
	_update_repeat("right", delta, KEY_RIGHT, KEY_D, "right")
	_update_repeat("down", delta, KEY_DOWN, KEY_S, "down")
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.echo:
			return
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if event.pressed:
			_handle_key(key)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_handle_click(event.position)


func _handle_key(key: int) -> void:
	if key == KEY_M:
		audio.toggle_mute()
		return
	if key == KEY_R:
		_restart()
		return
	if game.state == GAME_SCRIPT.State.GAME_OVER:
		if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			_restart()
		return
	if key == KEY_P or key == KEY_ESCAPE:
		game.toggle_pause()
		return
	if game.state == GAME_SCRIPT.State.PAUSED:
		return

	match key:
		KEY_LEFT, KEY_A:
			game.try_move(-1, 0)
		KEY_RIGHT, KEY_D:
			game.try_move(1, 0)
		KEY_DOWN, KEY_S:
			game.soft_drop()
		KEY_UP, KEY_W, KEY_X:
			game.rotate_piece(1)
		KEY_Z, KEY_Q:
			game.rotate_piece(-1)
		KEY_SPACE:
			game.hard_drop()
		KEY_C, KEY_SHIFT:
			game.hold_piece()


func _handle_click(position: Vector2) -> void:
	if MUTE_RECT.has_point(position):
		audio.toggle_mute()
		return
	if RESTART_RECT.has_point(position):
		_restart()
		return
	if PAUSE_RECT.has_point(position) and game.state != GAME_SCRIPT.State.GAME_OVER:
		game.toggle_pause()
		return
	if OVERLAY_BUTTON_RECT.has_point(position):
		if game.state == GAME_SCRIPT.State.GAME_OVER:
			_restart()
		elif game.state == GAME_SCRIPT.State.PAUSED:
			game.toggle_pause()


func _restart() -> void:
	game.reset()
	_last_state = GAME_SCRIPT.State.PLAYING
	for name in _repeat_active:
		_repeat_active[name] = false
		_repeat_delay_done[name] = false
		_repeat_timers[name] = 0.0


func _on_game_over() -> void:
	if game.score > high_score:
		high_score = game.score
	_save_high_score()


func _update_repeat(name: String, delta: float, first_key: int, second_key: int, action: String) -> void:
	var key_down := Input.is_key_pressed(first_key)
	if second_key != KEY_NONE:
		key_down = key_down or Input.is_key_pressed(second_key)
	if game.state != GAME_SCRIPT.State.PLAYING or not key_down:
		_repeat_active[name] = false
		_repeat_delay_done[name] = false
		_repeat_timers[name] = 0.0
		return
	if not _repeat_active[name]:
		_repeat_active[name] = true
		_repeat_delay_done[name] = false
		_repeat_timers[name] = 0.0
		return

	_repeat_timers[name] += delta
	var delay := 0.18
	var interval := 0.075
	if name == "down":
		interval = 0.045
	var threshold := delay if not _repeat_delay_done[name] else interval
	if _repeat_timers[name] >= threshold:
		_repeat_timers[name] = 0.0
		_repeat_delay_done[name] = true
		match action:
			"left":
				game.try_move(-1, 0)
			"right":
				game.try_move(1, 0)
			"down":
				game.soft_drop()


func _load_high_score() -> void:
	var config := ConfigFile.new()
	if config.load(_save_path) == OK:
		high_score = int(config.get_value("game", "high_score", 0))
	else:
		high_score = 0


func _save_high_score() -> void:
	var config := ConfigFile.new()
	config.set_value("game", "high_score", high_score)
	config.save(_save_path)


func _exit_tree() -> void:
	if game != null and game.score > high_score:
		high_score = game.score
		_save_high_score()


# ---------------------------------------------------------------------------
# Art Deco drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	if font == null or game == null:
		return
	_draw_background()
	_draw_header()
	_draw_score_panel()
	_draw_level_panel()
	_draw_lines_panel()
	_draw_next_panel()
	_draw_hold_panel()
	_draw_sidebar_ornaments()
	_draw_board()
	_draw_footer()
	_draw_overlay()


func _draw_background() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), BG)
	# Layered navy bands and fine flecks create a textured, printed backdrop.
	for i in range(56):
		var shade := Color(0.025, 0.035, 0.11, 0.10 + (i % 4) * 0.025)
		draw_rect(Rect2(0, i * 26, VIEW_SIZE.x, 26), shade)
	for i in range(320):
		var x := float((i * 83 + 17) % 1122)
		var y := float((i * 137 + 41) % 1402)
		draw_circle(Vector2(x, y), 1.0 if i % 3 else 1.5, Color(0.45, 0.40, 0.28, 0.18))
	draw_rect(Rect2(2, 2, 1118, 1398), GOLD_DIM, false, 1.0)

	# Multiple fine arcs form the celestial Art Deco border.
	for radius in [300.0, 500.0, 700.0]:
		draw_arc(Vector2(0, 0), radius, 0.0, PI * 0.5, 64, Color(GOLD_DIM.r, GOLD_DIM.g, GOLD_DIM.b, 0.65), 1.2, true)
		draw_arc(Vector2(1122, 0), radius, PI * 0.5, PI, 64, Color(GOLD_DIM.r, GOLD_DIM.g, GOLD_DIM.b, 0.65), 1.2, true)
		draw_arc(Vector2(0, 1402), radius, -PI * 0.5, 0.0, 64, Color(GOLD_DIM.r, GOLD_DIM.g, GOLD_DIM.b, 0.65), 1.2, true)
		draw_arc(Vector2(1122, 1402), radius, PI, PI * 1.5, 64, Color(GOLD_DIM.r, GOLD_DIM.g, GOLD_DIM.b, 0.65), 1.2, true)
	for p in [Vector2(140, 45), Vector2(982, 45), Vector2(82, 1280), Vector2(1040, 1280)]:
		_draw_star(p, 22.0, GOLD)
	for p in [Vector2(82, 1160), Vector2(1040, 1160), Vector2(82, 1340), Vector2(1040, 1340)]:
		_draw_star(p, 10.0, GOLD_DIM)
	_draw_crescent(Vector2(72, 92), 28.0, GOLD)
	_draw_crescent(Vector2(1050, 92), 28.0, GOLD)

	# Nested geometric fans in the lower corners.
	for i in range(9):
		draw_line(Vector2(0, 1402), Vector2(55 + i * 22, 1190 - i * 16), GOLD_DIM, 1.0)
		draw_line(Vector2(1122, 1402), Vector2(1067 - i * 22, 1190 - i * 16), GOLD_DIM, 1.0)
	for radius in [150.0, 190.0, 230.0]:
		draw_arc(Vector2(0, 1402), radius, -PI * 0.5, 0.0, 32, GOLD, 1.2, true)
		draw_arc(Vector2(1122, 1402), radius, PI, PI * 1.5, 32, GOLD, 1.2, true)
	draw_line(Vector2(0, 1365), Vector2(1122, 1365), GOLD, 2.0)


func _draw_crescent(center: Vector2, radius: float, color: Color) -> void:
	draw_circle(center, radius, color)
	draw_circle(center + Vector2(radius * 0.38, -radius * 0.18), radius * 0.88, BG)


func _draw_header() -> void:
	# A crown, star, and stepped gold rules frame the large serif title.
	_draw_star(Vector2(561, 28), 18.0, GOLD_LIGHT)
	var crown := PackedVector2Array([
		Vector2(470, 58), Vector2(500, 28), Vector2(530, 58),
		Vector2(561, 18), Vector2(592, 58), Vector2(622, 28), Vector2(652, 58),
	])
	draw_polyline(crown, GOLD, 2.0, true)
	draw_line(Vector2(490, 62), Vector2(632, 62), GOLD_DIM, 1.0)
	draw_line(Vector2(200, 100), Vector2(320, 100), GOLD, 2.0)
	draw_line(Vector2(802, 100), Vector2(922, 100), GOLD, 2.0)
	draw_line(Vector2(220, 110), Vector2(300, 110), GOLD_DIM, 1.0)
	draw_line(Vector2(822, 110), Vector2(902, 110), GOLD_DIM, 1.0)
	_draw_star(Vector2(320, 100), 6.0, GOLD_LIGHT)
	_draw_star(Vector2(802, 100), 6.0, GOLD_LIGHT)
	_center_serif("TETRIS", 561, 155, 110, GOLD_LIGHT)


func _draw_score_panel() -> void:
	_deco_panel(SCORE_RECT)
	_center_serif("SCORE", 122, 272, 28, GOLD)
	draw_rect(Rect2(35, 320, 175, 85), GOLD_DIM, false, 1.0)
	_center_serif("%06d" % game.score, 122, 385, 42, GOLD_LIGHT)
	_center_text("BEST  %06d" % high_score, 122, 425, 10, MUTED)


func _draw_level_panel() -> void:
	_deco_panel(LEVEL_RECT)
	_center_serif("LEVEL", 122, 527, 28, GOLD)
	draw_rect(Rect2(35, 555, 175, 75), GOLD_DIM, false, 1.0)
	_center_serif("%02d" % game.level, 122, 615, 44, GOLD_LIGHT)


func _draw_lines_panel() -> void:
	_deco_panel(LINES_RECT)
	_center_serif("LINES", 122, 742, 28, GOLD)
	draw_rect(Rect2(35, 770, 175, 75), GOLD_DIM, false, 1.0)
	_center_serif("%03d" % game.lines, 122, 830, 44, GOLD_LIGHT)


func _draw_sidebar_ornaments() -> void:
	# Open celestial space replaces the extra dashboard panels in the reference.
	draw_line(Vector2(122, 910), Vector2(122, 1110), GOLD_DIM, 1.0)
	_draw_star(Vector2(122, 960), 18.0, GOLD)
	_draw_star(Vector2(122, 1080), 10.0, GOLD_DIM)

	draw_line(Vector2(1000, 820), Vector2(1000, 1110), GOLD_DIM, 1.0)
	_draw_star(Vector2(1000, 950), 28.0, GOLD)
	_draw_star(Vector2(1000, 1100), 12.0, GOLD_DIM)


func _draw_next_panel() -> void:
	_deco_panel(NEXT_RECT)
	_center_serif("NEXT", 1000, 272, 28, GOLD)
	draw_rect(Rect2(915, 315, 170, 140), GOLD_DIM, false, 1.0)
	_draw_preview(game.next_queue[0], Vector2(1000, 385), 36.0)
	draw_line(Vector2(920, 465), Vector2(1080, 465), GOLD_DIM, 1.0)
	_draw_preview(game.next_queue[1], Vector2(950, 510), 18.0)
	_draw_preview(game.next_queue[2], Vector2(1050, 510), 18.0)
	_center_text("2", 950, 548, 10, MUTED)
	_center_text("3", 1050, 548, 10, MUTED)
	_center_text("7-BAG RANDOMIZER", 1000, 566, 9, GOLD)


func _draw_hold_panel() -> void:
	_deco_panel(HOLD_RECT)
	_center_serif("HOLD", 1000, 660, 22, GOLD)
	if game.held_type.is_empty():
		_center_text("EMPTY", 1000, 724, 16, MUTED)
	else:
		_draw_preview(game.held_type, Vector2(1000, 718), 23.0)
	_center_text("READY" if game.can_hold else "USED", 1000, 770, 10, GOLD if game.can_hold else MUTED)


func _draw_board() -> void:
	var frame := Rect2(BOARD_POS - Vector2(20, 20), BOARD_SIZE + Vector2(40, 40))
	_deco_panel(frame, Color(0.025, 0.035, 0.10))
	draw_rect(Rect2(BOARD_POS, BOARD_SIZE), Color(0.025, 0.035, 0.10))

	for x in range(11):
		var px := BOARD_POS.x + x * CELL
		draw_line(Vector2(px, BOARD_POS.y), Vector2(px, BOARD_POS.y + BOARD_SIZE.y), GRID, 1.0)
	for y in range(21):
		var py := BOARD_POS.y + y * CELL
		draw_line(Vector2(BOARD_POS.x, py), Vector2(BOARD_POS.x + BOARD_SIZE.x, py), GRID, 1.0)
	draw_rect(Rect2(BOARD_POS, BOARD_SIZE), GOLD_DIM, false, 2.0)

	# A faint vertical light trail behind the active piece.
	if not game.current_type.is_empty():
		var trail_color: Color = PIECE_COLORS[game.COLORS[game.current_type]]
		for cell in game.get_current_cells():
			var x: int = game.current_x + cell.x
			var y: int = game.current_y + cell.y
			if x >= 0 and x < 10 and y >= 0:
				var center_x := BOARD_POS.x + x * CELL + CELL * 0.5
				draw_line(Vector2(center_x, BOARD_POS.y), Vector2(center_x, BOARD_POS.y + y * CELL), Color(trail_color.r, trail_color.g, trail_color.b, 0.22), 3.0)

	for y in range(20):
		for x in range(10):
			var piece_id: int = game.board[y][x]
			if piece_id != 0:
				var rect := Rect2(BOARD_POS + Vector2(x * CELL, y * CELL), Vector2(CELL, CELL)).grow(-2)
				_draw_block(rect, piece_id)

	if game.state == GAME_SCRIPT.State.PLAYING and not game.current_type.is_empty():
		var ghost_y: int = game.get_ghost_y()
		if ghost_y != game.current_y:
			for cell in game.get_current_cells():
				var x: int = game.current_x + cell.x
				var y: int = ghost_y + cell.y
				if x >= 0 and x < 10 and y >= 0 and y < 20:
					var rect := Rect2(BOARD_POS + Vector2(x * CELL, y * CELL), Vector2(CELL, CELL)).grow(-4)
					_draw_block(rect, game.COLORS[game.current_type], true)

	if not game.current_type.is_empty():
		for cell in game.get_current_cells():
			var x: int = game.current_x + cell.x
			var y: int = game.current_y + cell.y
			if x >= 0 and x < 10 and y >= 0 and y < 20:
				var rect := Rect2(BOARD_POS + Vector2(x * CELL, y * CELL), Vector2(CELL, CELL)).grow(-2)
				_draw_block(rect, game.COLORS[game.current_type])

	if game.clear_flash > 0.0:
		draw_rect(Rect2(BOARD_POS, BOARD_SIZE), Color(1.0, 0.90, 0.55, game.clear_flash * 0.30))
	if game._level_up_flash > 0.0:
		draw_rect(frame, Color(1.0, 0.86, 0.48, game._level_up_flash * 0.75), false, 3.0)
	# Corner stars on the board frame.
	for p in [frame.position + Vector2(14, 14), Vector2(frame.end.x - 14, frame.position.y + 14), Vector2(frame.position.x + 14, frame.end.y - 14), frame.end - Vector2(14, 14)]:
		_draw_star(p, 8.0, GOLD_LIGHT)


func _draw_footer() -> void:
	_draw_button(RESTART_RECT, "RESTART", GOLD)
	var pause_label := "RESUME" if game.state == GAME_SCRIPT.State.PAUSED else "PAUSE"
	_draw_button(PAUSE_RECT, pause_label, GOLD)
	_draw_button(MUTE_RECT, "MUTED" if audio.muted else "SOUND", GOLD)
	_center_text("ARROWS / WASD  •  SPACE DROP  •  C HOLD  •  P PAUSE", 561, 1390, 10, MUTED)


func _draw_overlay() -> void:
	if game.state != GAME_SCRIPT.State.PAUSED and game.state != GAME_SCRIPT.State.GAME_OVER:
		return
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.008, 0.015, 0.055, 0.80))
	var panel := Rect2(261, 500, 600, 380)
	_deco_panel(panel, Color(0.035, 0.045, 0.12))
	if game.state == GAME_SCRIPT.State.PAUSED:
		_center_serif("PAUSED", 561, 594, 46, GOLD_LIGHT)
		_center_text("Take a breath. Your stack is safe.", 561, 646, 15, MUTED)
		_center_text("P / ESC TO RESUME", 561, 700, 13, GOLD)
		_draw_button(OVERLAY_BUTTON_RECT, "RESUME", GOLD)
		_center_text("R  RESTART", 561, 858, 11, MUTED)
	else:
		_center_serif("GAME OVER", 561, 594, 46, PINK)
		_center_serif("SCORE  %06d" % game.score, 561, 656, 25, GOLD_LIGHT)
		_center_text("BEST  %06d" % high_score, 561, 704, 14, GOLD)
		_draw_button(OVERLAY_BUTTON_RECT, "PLAY AGAIN", GOLD)
		_center_text("ENTER / SPACE TO RESTART  •  R ANYTIME", 561, 858, 11, MUTED)


func _draw_preview(type: String, center: Vector2, cell_size: float) -> void:
	if type.is_empty():
		return
	var cells: Array = game.get_cells(type, 0)
	var min_x := 999
	var min_y := 999
	var max_x := -999
	var max_y := -999
	for cell in cells:
		min_x = mini(min_x, cell.x)
		min_y = mini(min_y, cell.y)
		max_x = maxi(max_x, cell.x)
		max_y = maxi(max_y, cell.y)
	var preview_size := Vector2((max_x - min_x + 1) * cell_size, (max_y - min_y + 1) * cell_size)
	var origin := center - preview_size * 0.5
	for cell in cells:
		var local: Vector2i = cell - Vector2i(min_x, min_y)
		var rect := Rect2(origin + Vector2(local) * cell_size, Vector2(cell_size, cell_size)).grow(-1)
		_draw_block(rect, game.COLORS[type])


func _draw_block(rect: Rect2, piece_id: int, ghost: bool = false) -> void:
	var color: Color = PIECE_COLORS[piece_id]
	var size := rect.size.x
	if ghost:
		draw_rect(rect, Color(color.r, color.g, color.b, 0.07), true)
		draw_rect(rect, Color(color.r, color.g, color.b, 0.65), false, 2.0)
		draw_rect(rect.grow(-4), Color(color.r, color.g, color.b, 0.35), false, 1.0)
		return

	# Four shaded bevel facets give each block a cut-gem, three-dimensional face.
	draw_rect(rect.grow(4), Color(color.r, color.g, color.b, 0.12), true)
	draw_rect(rect, color.darkened(0.35), true)
	var inner_inset := minf(maxf(5.0, size * 0.13), size * 0.25)
	var inner := rect.grow(-inner_inset)
	var p := rect.position
	var e := rect.end
	var i := inner.position
	var ie := inner.end
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(2, 2), Vector2(e.x - 2, p.y + 2),
		Vector2(ie.x - 2, i.y + 2), Vector2(i.x + 2, i.y + 2),
	]), color.lightened(0.28))
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(2, 2), Vector2(i.x + 2, i.y + 2),
		Vector2(i.x + 2, ie.y - 2), Vector2(p.x + 2, e.y - 2),
	]), color.lightened(0.14))
	draw_colored_polygon(PackedVector2Array([
		Vector2(e.x - 2, p.y + 2), Vector2(e.x - 2, e.y - 2),
		Vector2(ie.x - 2, ie.y - 2), Vector2(ie.x - 2, i.y + 2),
	]), color.darkened(0.28))
	draw_colored_polygon(PackedVector2Array([
		Vector2(p.x + 2, e.y - 2), Vector2(i.x + 2, ie.y - 2),
		Vector2(ie.x - 2, ie.y - 2), Vector2(e.x - 2, e.y - 2),
	]), color.darkened(0.42))
	draw_rect(inner, color.darkened(0.05), true)
	draw_rect(inner, color.lightened(0.22), false, 1.0)
	var core_inset := minf(maxf(9.0, size * 0.25), size * 0.30)
	var core := rect.grow(-core_inset)
	draw_rect(core, color.lightened(0.08), true)
	draw_rect(core, color.lightened(0.30), false, 1.0)
	var center := rect.get_center()
	var radius := core.size.x * 0.20
	var diamond := PackedVector2Array([
		Vector2(center.x, center.y - radius),
		Vector2(center.x + radius, center.y),
		Vector2(center.x, center.y + radius),
		Vector2(center.x - radius, center.y),
		Vector2(center.x, center.y - radius),
	])
	draw_colored_polygon(diamond, Color(color.r, color.g, color.b, 0.45))
	draw_polyline(diamond, color.lightened(0.55), 1.0, true)
	draw_rect(rect, color.lightened(0.32), false, 2.0)
	draw_line(p + Vector2(4, 4), Vector2(e.x - 4, p.y + 4), color.lightened(0.65), 1.5)
	draw_line(p + Vector2(4, 4), Vector2(p.x, e.y - 4), color.lightened(0.45), 1.2)


func _deco_panel(rect: Rect2, fill: Color = PANEL) -> void:
	# Squared, stepped gold frame rather than a modern rounded card.
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = GOLD
	style.set_border_width_all(3)
	style.set_corner_radius_all(0)
	draw_style_box(style, rect)
	draw_rect(rect.grow(-4), GOLD, false, 1.0)
	draw_rect(rect.grow(-7), GOLD_DIM, false, 1.0)
	draw_rect(rect.grow(-10), GOLD_DIM, false, 1.0)
	var corner := 13.0
	var x := rect.position.x
	var y := rect.position.y
	var right := rect.end.x
	var bottom := rect.end.y
	# Stepped corner accents.
	draw_polyline(PackedVector2Array([Vector2(x + corner, y), Vector2(x, y), Vector2(x, y + corner), Vector2(x + 6, y + corner), Vector2(x + 6, y + 6), Vector2(x + corner, y + 6)]), GOLD_LIGHT, 1.2, true)
	draw_polyline(PackedVector2Array([Vector2(right - corner, y), Vector2(right, y), Vector2(right, y + corner), Vector2(right - 6, y + corner), Vector2(right - 6, y + 6), Vector2(right - corner, y + 6)]), GOLD_LIGHT, 1.2, true)
	draw_polyline(PackedVector2Array([Vector2(x + corner, bottom), Vector2(x, bottom), Vector2(x, bottom - corner), Vector2(x + 6, bottom - corner), Vector2(x + 6, bottom - 6), Vector2(x + corner, bottom - 6)]), GOLD_LIGHT, 1.2, true)
	draw_polyline(PackedVector2Array([Vector2(right - corner, bottom), Vector2(right, bottom), Vector2(right, bottom - corner), Vector2(right - 6, bottom - corner), Vector2(right - 6, bottom - 6), Vector2(right - corner, bottom - 6)]), GOLD_LIGHT, 1.2, true)
	_draw_star(Vector2(rect.get_center().x, y + 12), 5.0, GOLD)


func _draw_button(rect: Rect2, label: String, accent: Color) -> void:
	var hovered := rect.has_point(get_local_mouse_position())
	_deco_panel(rect, PANEL_LIGHT.lightened(0.08) if hovered else PANEL_LIGHT)
	if hovered:
		draw_rect(rect.grow(-3), accent, false, 1.0)
	_center_text(label, rect.get_center().x, rect.position.y + 25, 11, GOLD_LIGHT if hovered else TEXT)


func _draw_star(center: Vector2, radius: float, color: Color) -> void:
	for i in range(8):
		var angle := float(i) * PI / 4.0
		var length := radius if i % 2 == 0 else radius * 0.45
		draw_line(center, center + Vector2(cos(angle), sin(angle)) * length, color, 1.2, true)
	draw_circle(center, 2.0, color)


func _text(value: String, position: Vector2, size: int, color: Color) -> void:
	draw_string(font, position, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _center_text(value: String, center_x: float, baseline_y: float, size: int, color: Color) -> void:
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(value, Vector2(center_x - width * 0.5, baseline_y), size, color)


func _right_text(value: String, right_x: float, baseline_y: float, size: int, color: Color) -> void:
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(value, Vector2(right_x - width, baseline_y), size, color)


func _center_serif(value: String, center_x: float, baseline_y: float, size: int, color: Color) -> void:
	var width := title_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(title_font, Vector2(center_x - width * 0.5, baseline_y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
