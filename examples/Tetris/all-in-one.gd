extends Node2D

# --- Constants & Config ---
const COLS = 10
const ROWS = 20
const CELL_SIZE = 30
const BOARD_COLOR = Color(0.1, 0.1, 0.1)
const GRID_COLOR = Color(0.2, 0.2, 0.2)
const BORDER_COLOR = Color(0.4, 0.4, 0.4)

# --- Difficulty Settings ---
const INITIAL_FALL_DELAY = 0.5 # Seconds (lower is faster)
const MIN_FALL_DELAY = 0.08 # Maximum speed limit
const SPEED_UP_FACTOR = 0.00005 # How much to decrease delay per point

# Tetromino shapes (coordinates relative to pivot)
const SHAPES = {
	"I": [Vector2(-1, 0), Vector2(0, 0), Vector2(1, 0), Vector2(2, 0)],
	"J": [Vector2(-1, -1), Vector2(-1, 0), Vector2(0, 0), Vector2(1, 0)],
	"L": [Vector2(1, -1), Vector2(-1, 0), Vector2(0, 0), Vector2(1, 0)],
	"O": [Vector2(0, -1), Vector2(1, -1), Vector2(0, 0), Vector2(1, 0)],
	"S": [Vector2(0, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(0, 0)],
	"T": [Vector2(0, -1), Vector2(-1, 0), Vector2(0, 0), Vector2(1, 0)],
	"Z": [Vector2(-1, -1), Vector2(0, -1), Vector2(0, 0), Vector2(1, 0)]
}

const COLORS = {
	"I": Color(0.0, 1.0, 1.0), # Cyan
	"J": Color(0.0, 0.0, 1.0), # Blue
	"L": Color(1.0, 0.5, 0.0), # Orange
	"O": Color(1.0, 1.0, 0.0), # Yellow
	"S": Color(0.0, 1.0, 0.0), # Green
	"T": Color(0.5, 0.0, 1.0), # Purple
	"Z": Color(1.0, 0.0, 0.0) # Red
}

# --- Game State ---
var grid = [] # 2D array [ROWS][COLS]
var current_piece = [] # Array of Vector2 positions
var current_name = ""
var current_pos = Vector2.ZERO # Actual grid position of the pivot
var next_name = ""
var held_name = ""
var can_hold = true
var fall_time = 0.0
var fall_delay = INITIAL_FALL_DELAY
var game_over = false
var paused = false
var score = 0

# DAS (Delayed Auto Shift) state
var move_dir = Vector2.ZERO
var move_hold_time = 0.0
var move_repeat_timer = 0.0
var rotate_hold_time = 0.0
var rotate_repeat_timer = 0.0
var down_hold_time = 0.0
var down_repeat_timer = 0.0
const DAS_DELAY = 0.5 # 0.5 second as requested
const REPEAT_DELAY = 0.05 # 0.05 second as requested
const FAST_REPEAT_DELAY = 0.03 # Extra fast for Down

func _ready():
	randomize()
	# Initialize grid with null or empty
	for y in range(ROWS):
		var row = []
		for x in range(COLS):
			row.append(null)
		grid.append(row)
	
	next_name = SHAPES.keys()[randi() % SHAPES.size()]
	spawn_piece()
	
	# Set simple background or just draw in _draw
	queue_redraw()

func spawn_piece():
	current_name = next_name
	next_name = SHAPES.keys()[randi() % SHAPES.size()]
	current_piece = SHAPES[current_name].duplicate()
	current_pos = Vector2(int(COLS / 2) - 1, 1)
	can_hold = true
	
	if not is_valid_move(current_pos, current_piece):
		game_over = true
		print("Game Over! Score: ", score)

func _process(delta):
	if game_over or paused:
		queue_redraw()
		return
	
	# Handle Continuous Movement (DAS)
	if move_dir != Vector2.ZERO:
		move_hold_time += delta
		if move_hold_time >= DAS_DELAY:
			move_repeat_timer += delta
			if move_repeat_timer >= REPEAT_DELAY:
				move_piece(move_dir)
				move_repeat_timer = 0.0

	# Handle Continuous Rotation
	if Input.is_action_pressed("ui_up"):
		rotate_hold_time += delta
		if rotate_hold_time >= DAS_DELAY:
			rotate_repeat_timer += delta
			if rotate_repeat_timer >= REPEAT_DELAY:
				rotate_piece()
				rotate_repeat_timer = 0.0
	else:
		rotate_hold_time = 0.0
		rotate_repeat_timer = 0.0

	# Handle Continuous Fast Drop
	if Input.is_action_pressed("ui_down"):
		down_hold_time += delta
		if down_hold_time >= DAS_DELAY:
			down_repeat_timer += delta
			if down_repeat_timer >= FAST_REPEAT_DELAY:
				move_piece(Vector2(0, 1))
				down_repeat_timer = 0.0
	else:
		down_hold_time = 0.0
		down_repeat_timer = 0.0

	fall_time += delta
	if fall_time >= fall_delay:
		if not move_piece(Vector2(0, 1)):
			place_piece()
			clear_lines()
			spawn_piece()
		fall_time = 0.0
	
	queue_redraw()

func _input(event):
	if game_over:
		if event.is_action_pressed("ui_accept"): # Restart on Enter
			reset_game()
		return

	if event.is_action_pressed("ui_cancel"): # ESC key usually
		paused = !paused
		queue_redraw()
		return

	if paused: return

	# Detect Start of Horizontal Movement
	if event.is_action_pressed("ui_left"):
		move_dir = Vector2(-1, 0)
		move_hold_time = 0.0
		move_repeat_timer = 0.0
		move_piece(move_dir)
	elif event.is_action_pressed("ui_right"):
		move_dir = Vector2(1, 0)
		move_hold_time = 0.0
		move_repeat_timer = 0.0
		move_piece(move_dir)
	
	# Detect Stop of Horizontal Movement
	if event.is_action_released("ui_left") and move_dir.x == -1:
		move_dir = Vector2.ZERO
	elif event.is_action_released("ui_right") and move_dir.x == 1:
		move_dir = Vector2.ZERO

	if event.is_action_pressed("ui_down"):
		move_piece(Vector2(0, 1))
		down_hold_time = 0.0
		down_repeat_timer = 0.0
	elif event.is_action_pressed("ui_up"):
		rotate_piece()
		rotate_hold_time = 0.0
		rotate_repeat_timer = 0.0
	elif event.is_action_pressed("ui_select"): # Space key usually
		hard_drop()
	elif Input.is_key_pressed(KEY_CTRL): # Left Control (or just Ctrl)
		hold_piece()

func move_piece(dir: Vector2) -> bool:
	var next_pos = current_pos + dir
	if is_valid_move(next_pos, current_piece):
		current_pos = next_pos
		return true
	return false

func rotate_piece():
	if current_name == "O": return # O doesn't rotate
	
	var rotated = []
	for p in current_piece:
		# (x, y) -> (-y, x) for 90 deg rotation
		rotated.append(Vector2(-p.y, p.x))
	
	if is_valid_move(current_pos, rotated):
		current_piece = rotated

func hard_drop():
	while move_piece(Vector2(0, 1)):
		pass
	place_piece()
	clear_lines()
	spawn_piece()
	fall_time = 0.0

func hold_piece():
	if not can_hold: return
	
	if held_name == "":
		held_name = current_name
		spawn_piece()
	else:
		var temp = current_name
		current_name = held_name
		held_name = temp
		current_piece = SHAPES[current_name].duplicate()
		current_pos = Vector2(int(COLS / 2) - 1, 1)
		
	can_hold = false
	fall_time = 0.0

func is_valid_move(pos: Vector2, piece: Array) -> bool:
	for p in piece:
		var grid_pos = pos + p
		if grid_pos.x < 0 or grid_pos.x >= COLS or grid_pos.y >= ROWS:
			return false
		if grid_pos.y >= 0 and grid[grid_pos.y][grid_pos.x] != null:
			return false
	return true

func place_piece():
	for p in current_piece:
		var grid_pos = current_pos + p
		if grid_pos.y >= 0:
			grid[grid_pos.y][grid_pos.x] = current_name

func clear_lines():
	var lines_cleared = 0
	var y = ROWS - 1
	while y >= 0:
		var full = true
		for x in range(COLS):
			if grid[y][x] == null:
				full = false
				break
		
		if full:
			grid.remove_at(y)
			var new_row = []
			for x in range(COLS): new_row.append(null)
			grid.insert(0, new_row)
			lines_cleared += 1
			# Don't decrement y, check current y again (which is the row above)
		else:
			y -= 1
	
	if lines_cleared > 0:
		score += lines_cleared * 100
		# Dynamic Difficulty: fall_delay = INITIAL - (score * factor)
		fall_delay = max(MIN_FALL_DELAY, INITIAL_FALL_DELAY - (score * SPEED_UP_FACTOR))

func reset_game():
	score = 0
	game_over = false
	paused = false
	held_name = ""
	can_hold = true
	move_dir = Vector2.ZERO
	move_hold_time = 0.0
	fall_delay = INITIAL_FALL_DELAY
	for y in range(ROWS):
		for x in range(COLS):
			grid[y][x] = null
	next_name = SHAPES.keys()[randi() % SHAPES.size()]
	spawn_piece()

func _draw():
	# Draw Background
	draw_rect(Rect2(0, 0, COLS * CELL_SIZE, ROWS * CELL_SIZE), BOARD_COLOR)
	
	# Draw Grid Lines
	for x in range(COLS + 1):
		draw_line(Vector2(x * CELL_SIZE, 0), Vector2(x * CELL_SIZE, ROWS * CELL_SIZE), GRID_COLOR)
	for y in range(ROWS + 1):
		draw_line(Vector2(0, y * CELL_SIZE), Vector2(COLS * CELL_SIZE, y * CELL_SIZE), GRID_COLOR)

	# Draw Placed Blocks
	for y in range(ROWS):
		for x in range(COLS):
			if grid[y][x] != null:
				var rect = Rect2(x * CELL_SIZE, y * CELL_SIZE, CELL_SIZE, CELL_SIZE)
				draw_rect(rect, COLORS[grid[y][x]])
				draw_rect(rect, Color.BLACK, false, 1.0) # Outline

	# Draw Current Piece
	if not game_over:
		for p in current_piece:
			var grid_pos = current_pos + p
			if grid_pos.y >= 0:
				var rect = Rect2(grid_pos.x * CELL_SIZE, grid_pos.y * CELL_SIZE, CELL_SIZE, CELL_SIZE)
				draw_rect(rect, COLORS[current_name])
				draw_rect(rect, Color.BLACK, false, 1.0) # Outline

	# Draw UI / Border
	draw_rect(Rect2(0, 0, COLS * CELL_SIZE, ROWS * CELL_SIZE), BORDER_COLOR, false, 2.0)
	
	# Draw Score
	# Note: In a real app we'd use a Label, but for all-in-one we use draw_string
	var font = ThemeDB.fallback_font
	draw_string(font, Vector2(COLS * CELL_SIZE + 20, 30), "Score: " + str(score), HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
	
	# Draw Next Preview
	draw_string(font, Vector2(COLS * CELL_SIZE + 20, 80), "NEXT", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.GRAY)
	draw_rect(Rect2(COLS * CELL_SIZE + 20, 90, 4 * CELL_SIZE, 4 * CELL_SIZE), Color(0.15, 0.15, 0.15))
	draw_rect(Rect2(COLS * CELL_SIZE + 20, 90, 4 * CELL_SIZE, 4 * CELL_SIZE), BORDER_COLOR, false, 1.0)
	var next_shape = SHAPES[next_name]
	for p in next_shape:
		var rect = Rect2(COLS * CELL_SIZE + 20 + (p.x + 1) * CELL_SIZE, 90 + (p.y + 2) * CELL_SIZE, CELL_SIZE, CELL_SIZE)
		draw_rect(rect, COLORS[next_name])
		draw_rect(rect, Color.BLACK, false, 1.0)

	# Draw Hold Preview
	draw_string(font, Vector2(COLS * CELL_SIZE + 20, 240), "HOLD", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.GRAY)
	draw_rect(Rect2(COLS * CELL_SIZE + 20, 250, 4 * CELL_SIZE, 4 * CELL_SIZE), Color(0.15, 0.15, 0.15))
	draw_rect(Rect2(COLS * CELL_SIZE + 20, 250, 4 * CELL_SIZE, 4 * CELL_SIZE), BORDER_COLOR, false, 1.0)
	if held_name != "":
		var hold_shape = SHAPES[held_name]
		var hold_color = COLORS[held_name]
		if not can_hold: hold_color = hold_color.darkened(0.5)
		for p in hold_shape:
			var rect = Rect2(COLS * CELL_SIZE + 20 + (p.x + 1) * CELL_SIZE, 250 + (p.y + 2) * CELL_SIZE, CELL_SIZE, CELL_SIZE)
			draw_rect(rect, hold_color)
			draw_rect(rect, Color.BLACK, false, 1.0)

	if game_over:
		draw_rect(Rect2(0, 0, COLS * CELL_SIZE, ROWS * CELL_SIZE), Color(0, 0, 0, 0.5))
		draw_string(font, Vector2(int(COLS * CELL_SIZE / 4), int(ROWS * CELL_SIZE / 2)), "GAME OVER", HORIZONTAL_ALIGNMENT_LEFT, -1, 48, Color.WHITE)
		draw_string(font, Vector2(int(COLS * CELL_SIZE / 4), int(ROWS * CELL_SIZE / 2 + 40)), "Enter to Restart", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.LIGHT_GRAY)
	elif paused:
		draw_rect(Rect2(0, 0, COLS * CELL_SIZE, ROWS * CELL_SIZE), Color(0, 0, 0, 0.5))
		draw_string(font, Vector2(int(COLS * CELL_SIZE / 4), int(ROWS * CELL_SIZE / 2 - 40)), "PAUSED", HORIZONTAL_ALIGNMENT_LEFT, -1, 48, Color.YELLOW)
		
		var controls = [
			"Controls:",
			"Arrows: Move & Rotate",
			"Space: Hard Drop",
			"L-Ctrl: Hold Piece",
			"ESC: Resume"
		]
		for i in range(controls.size()):
			draw_string(font, Vector2(int(COLS * CELL_SIZE / 4), int(ROWS * CELL_SIZE / 2 + 10 + i * 25)), controls[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
