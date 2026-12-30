class_name GoBoard
extends VisualEffect

## A shared, event-driven Go game suspended over a moonlit landscape.
## Reasoning previews variations, answers settle them and tools contest local groups.
## All game state stays in board coordinates, independent of viewport and projection.

enum Stone { BLACK, WHITE }

const BOARD_SIZE := 19
const Cliffs := preload("res://agent/views/visuals/go_board/Cliffs.gd")
const River := preload("res://agent/views/visuals/go_board/River.gd")
const READING := preload("res://agent/views/visuals/go_board/Reading.gdshader")
const LANDSCAPE := preload("res://agent/views/visuals/go_board/Shanshui.gdshader")
const Goban := preload("res://agent/views/visuals/go_board/Goban.gd")
const PITCH := 1.0 / 20.5
const BOARD_ASPECT := 1.29
const MAX_CANDIDATES := 6
const OPENING_INTERVAL := 0.33
const MOVE_INTERVAL := 0.21
const MAX_PENDING_MOVES := 8
const CANDIDATE_LIFE := 1.5
const CANDIDATE_COST := 0.05
const MOVE_COST := 0.16
const GROW_SECONDS := 0.16
const CAPTURE_FADE_SECONDS := 0.5
const FLASH_SECONDS := 0.6
const MARK_LIFE := 2.4
const KOMI_PER_TOKEN := 0.002
const MAX_KOMI := 20.0
const SCORE_SECONDS := 1.5
## Corner approaches, extensions and contact plays for the opening.
const OPENING: Array[Vector2i] = [
	Vector2i(15, 3), Vector2i(3, 15), Vector2i(15, 15), Vector2i(3, 3),
	Vector2i(5, 2), Vector2i(3, 5), Vector2i(5, 4), Vector2i(2, 9),
	Vector2i(13, 16), Vector2i(16, 5), Vector2i(14, 5), Vector2i(16, 3),
	Vector2i(15, 2), Vector2i(16, 2), Vector2i(15, 4), Vector2i(16, 4),
	Vector2i(13, 3), Vector2i(16, 8), Vector2i(5, 15), Vector2i(5, 16),
	Vector2i(6, 16), Vector2i(4, 16), Vector2i(6, 15), Vector2i(4, 14),
	Vector2i(5, 14), Vector2i(3, 12), Vector2i(8, 16), Vector2i(10, 2),
]


class Cell extends RefCounted:
	var side: int = Stone.BLACK
	var grow: float = 0.0


class Shadow extends RefCounted:
	var cell: Vector2i = Vector2i.ZERO
	var age: float = 0.0

	func opacity() -> float:
		return smoothstep(0.0, 0.12, age) * (1.0 - age / CANDIDATE_LIFE)


class FadingStone extends RefCounted:
	var cell: Vector2i = Vector2i.ZERO
	var side: int = Stone.BLACK
	var age: float = 0.0


class Mark extends RefCounted:
	var cell: Vector2i = Vector2i.ZERO
	var age: float = 0.0


class Flash extends RefCounted:
	var cell: Vector2i = Vector2i.ZERO
	var color: Color = Color.WHITE
	var scale: float = 1.0
	var age: float = 0.0


class TerritoryRegion extends RefCounted:
	var cells: Array[Vector2i] = []
	var owner: int = Stone.BLACK


var stones: Dictionary[Vector2i, Cell] = {}
var growing: Array[Cell] = []
var pieces_dirty := true
var shadows: Array[Shadow] = []
var fading: Array[FadingStone] = []
var marks: Array[Mark] = []
var flashes: Array[Flash] = []
## Each active tool reserves a group. Session ownership lets a detached chat release its highlights.
var fights: Dictionary[String, Vector2i] = {}
var fight_sessions: Dictionary[String, int] = {}
var contested: Dictionary[Vector2i, bool] = {}
## Cell -> true while a tool fight is highlighting the group's liberties.
var liberties: Dictionary[Vector2i, bool] = {}
var territory: Dictionary[Vector2i, int] = {}
var regions: Array[TerritoryRegion] = []
var hand: int = Stone.BLACK
var move_number: int = 0
var captures: PackedInt32Array = PackedInt32Array([0, 0])
var last_move := Vector2i(-1, -1)
var ko := Vector2i(-1, -1)
var content_charge: float = 0.0
var reasoning_charge: float = 0.0
var komi: float = 0.0
var black_score: int = 0
var white_score: float = 0.0
var scoring: bool = false
var stopped := false
var score_reveal: float = 0.0
var pending_moves := 0
var orientation := 0
var clock: float = 0.0
var light_theme: bool = false
var gold: Color
var ink: Color
var landscape: ColorRect
var relief: Cliffs
var table: Goban
var river: River
var landscape_room: float
var portrait: float
var scenery := ShaderMaterial.new()
var reading_material := ShaderMaterial.new()
var move_age := 1.0
var impact := Vector3.ZERO
var echo := Vector3.ZERO
var accent_color: Color = Color(0.55, 0.75, 1.0)
var error_color: Color = Color(1.0, 0.35, 0.35)
var rng := RandomNumberGenerator.new()
var starfield: GoBoardStarfield


func _ready() -> void:
	super._ready()
	clip_contents = true
	var desktop := BackBufferCopy.new()
	desktop.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	desktop.show_behind_parent = true
	add_child(desktop)
	starfield = GoBoardStarfield.new()
	starfield.name = "Starfield"
	add_child(starfield)
	relief = Cliffs.new()
	add_child(relief)
	visibility_changed.connect(sync_landscape_resolution)
	scenery.set_shader_parameter("relief", relief.get_texture())
	landscape = make_layer("Landscape", scenery, LANDSCAPE)
	river = River.new()
	river.name = "River"
	river.show_behind_parent = true
	add_child(river)
	table = Goban.new()
	add_child(table)
	table.setup(BOARD_SIZE, PITCH)
	var reading := make_layer("Reading", reading_material, READING)
	reading.show_behind_parent = false
	reading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sync_palette()
	on_resized()
	pass


func make_layer(layer_name: String, paint: ShaderMaterial, shader: Shader) -> ColorRect:
	var layer := ColorRect.new()
	layer.name = layer_name
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.show_behind_parent = true
	paint.shader = shader
	layer.material = paint
	add_child(layer)
	return layer


func on_resized() -> void:
	if table == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var rect := board_rect()
	reading_material.set_shader_parameter("hud", Vector2(hud_center(rect).y / size.y, hud_font_size(rect) / size.y))
	table.resize_stage(rect.size.x)
	sync_landscape_resolution()
	update_camera(0.0)
	landscape.size = size
	scenery.set_shader_parameter("aspect", size.x / size.y)
	portrait = 1.0 - smoothstep(0.68, 1.15, size.x / size.y)
	landscape_room = lerpf(rect.position.x, size.x * 0.44, portrait * portrait)
	scenery.set_shader_parameter("room", landscape_room / size.y)
	scenery.set_shader_parameter("portrait", portrait)
	scenery.set_shader_parameter("board_size", rect.size / size.y)
	update_river()
	queue_redraw()
	pass


func sync_landscape_resolution() -> void:
	relief.fit_height(size.y if is_visible_in_tree() else 0.0)
	pass


func update_river() -> void:
	river.update_scene(size, landscape_room, portrait, clock, gold, light_theme)
	scenery.set_shader_parameter("skiff", river.skiff / size.y)
	pass


func on_theme_changed() -> void:
	sync_palette()
	queue_redraw()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	queue_redraw()
	pass


func fade_out_seconds() -> float:
	return 0.45


func on_agent_start(_session_id: int) -> void:
	stones.clear()
	growing.clear()
	shadows.clear()
	pieces_dirty = true
	fading.clear()
	marks.clear()
	flashes.clear()
	fights.clear()
	fight_sessions.clear()
	contested.clear()
	liberties.clear()
	territory.clear()
	regions.clear()
	hand = Stone.BLACK
	move_number = 0
	captures = PackedInt32Array([0, 0])
	last_move = Vector2i(-1, -1)
	ko = Vector2i(-1, -1)
	content_charge = 0.0
	reasoning_charge = 0.0
	komi = 0.0
	black_score = 0
	white_score = 0.0
	scoring = false
	stopped = false
	score_reveal = 0.0
	pending_moves = 0
	orientation = rng.randi_range(0, 7)
	clock = 0.0
	move_age = 1.0
	impact = Vector3.ZERO
	echo = Vector3.ZERO
	sync_palette()
	if starfield != null:
		table.clear_stage()
		starfield.start_run()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	if is_user_stop(error_message):
		stopped = true
		return
	if StringUtils.is_not_blank(error_message) and in_bounds(last_move):
		# Flag the last intersection without changing the score.
		add_flash(last_move, Colors.error, 1.3)
		var mark := Mark.new()
		mark.cell = last_move
		marks.append(mark)
	start_scoring()
	if starfield != null:
		starfield.stop_run()
	if not is_inside_tree():
		score_reveal = 1.0
		return
	await get_tree().create_timer(SCORE_SECONDS).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	shadows.clear()
	pieces_dirty = true
	pass


func on_turn_end(_session_id: int) -> void:
	shadows.clear()
	pieces_dirty = true
	content_charge = 0.0
	reasoning_charge = 0.0
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty() or scoring or stopped:
		return
	var energy := SimulationEffect.stream_energy_for_length(chunk.length())
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		reasoning_charge += energy * 1.4
		while reasoning_charge >= CANDIDATE_COST:
			reasoning_charge -= CANDIDATE_COST
			add_shadow()
		return
	content_charge += energy * 2.0
	while content_charge >= MOVE_COST:
		content_charge -= MOVE_COST
		if move_age >= MOVE_INTERVAL:
			play_move()
		else:
			pending_moves = mini(MAX_PENDING_MOVES, pending_moves + 1)
	pass


func on_message_complete(_session_id: int, usage: OpenAiUsage) -> void:
	if usage == null or scoring or stopped:
		return
	komi = minf(komi + float(maxi(usage.total_tokens, 0)) * KOMI_PER_TOKEN, MAX_KOMI)
	pass


## Tool call IDs are only unique within a chat. Keep the short ID when
## possible and namespace collisions until the second contest is released.
func fight_key(session_id: int, tool_call_id: String) -> String:
	var scoped := "%d/%s" % [session_id, tool_call_id]
	if tool_call_id.contains("/") or fight_sessions.has(scoped) or fight_sessions.get(tool_call_id, session_id) != session_id:
		return scoped
	return tool_call_id


func on_tool_execution_start(session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var key := fight_key(session_id, tool_call_id)
	if scoring or stopped or fights.has(key):
		return
	var cell := pick_fight_cell()
	if not in_bounds(cell):
		var before := move_number
		play_move()
		if move_number == before:
			return
		cell = last_move
	if not stones.has(cell):
		return
	fights[key] = cell
	fight_sessions[key] = session_id
	refresh_liberties()
	pass


func on_session_detached(session_id: int) -> void:
	for tool_id: String in fight_sessions.keys():
		if fight_sessions[tool_id] == session_id:
			release_fight(tool_id)
	refresh_liberties()
	pass


func release_fight(tool_id: String) -> void:
	fights.erase(tool_id)
	fight_sessions.erase(tool_id)
	pass


func refresh_liberties() -> void:
	pieces_dirty = true
	contested.clear()
	liberties.clear()
	for cell: Vector2i in fights.values():
		var group := group_cells(cell)
		for member: Vector2i in group:
			contested[member] = true
		for liberty: Vector2i in liberties_of(group):
			liberties[liberty] = true
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var key := fight_key(session_id, tool_call_id)
	if stopped or not fights.has(key):
		return
	var cell := fights[key]
	release_fight(key)
	if stones.has(cell) and not scoring:
		if result.is_error:
			lose_fight(cell)
		else:
			win_fight(cell)
	refresh_liberties()
	pass


## The tool wins the local fight: enemy groups without liberties come off the board.
func win_fight(cell: Vector2i) -> void:
	var side := stones[cell].side
	var captured := capture_adjacent_enemy(cell, side)
	captures[side] += captured
	add_flash(cell, accent_color, 1.0 + 0.22 * float(captured))
	if table != null:
		table.burst(plane_point(cell), clock, Goban.Burst.WIN)
	pass


## A failed tool gives the contested intersection to the other side.
func lose_fight(cell: Vector2i) -> void:
	var opponent := 1 - stones[cell].side
	var lost := capture_group(cell, true)
	var mark := Mark.new()
	mark.cell = cell
	marks.append(mark)
	captures[opponent] += lost
	add_flash(cell, error_color, 1.0 + 0.2 * float(lost))
	place_stone(cell, opponent, false)
	pass


func step_board(delta: float) -> void:
	if stopped:
		return
	clock += delta
	impact.z = maxf(0.0, impact.z - delta / 0.78)
	echo.z = maxf(0.0, echo.z - delta / 0.78)
	if move_age < GROW_SECONDS and move_age + delta >= GROW_SECONDS:
		echo = impact
		var point := plane_point(last_move)
		impact = Vector3(point.x, point.y, 1.0)
		if table != null:
			table.burst(point, clock, Goban.Burst.LAND)
	move_age += delta
	if not growing.is_empty() or not shadows.is_empty() or not fading.is_empty():
		pieces_dirty = true
	for index in range(growing.size() - 1, -1, -1):
		var stone := growing[index]
		stone.grow = minf(stone.grow + delta / GROW_SECONDS, 1.0)
		if stone.grow >= 1.0:
			growing.remove_at(index)
	for index in range(shadows.size() - 1, -1, -1):
		shadows[index].age += delta
		if shadows[index].age >= CANDIDATE_LIFE:
			shadows.remove_at(index)
	for index in range(fading.size() - 1, -1, -1):
		fading[index].age += delta
		if fading[index].age >= CAPTURE_FADE_SECONDS:
			fading.remove_at(index)
	for index in range(marks.size() - 1, -1, -1):
		marks[index].age += delta
		if marks[index].age >= MARK_LIFE:
			marks.remove_at(index)
	for index in range(flashes.size() - 1, -1, -1):
		flashes[index].age += delta
		if flashes[index].age >= FLASH_SECONDS:
			flashes.remove_at(index)
	if scoring:
		score_reveal = minf(score_reveal + delta / SCORE_SECONDS, 1.0)
	elif pending_moves > 0 and move_age >= MOVE_INTERVAL:
		pending_moves -= 1
		play_move()
	elif move_number < 8 and clock >= 0.22 and move_age >= OPENING_INTERVAL:
		# Set the four corners and first approaches even during a slow first token.
		play_move()
	pass


## Reasoning previews empty points without changing captures.
func add_shadow() -> void:
	if scoring or stopped or shadows.size() >= MAX_CANDIDATES:
		return
	var cell := pick_move_cell()
	if not in_bounds(cell):
		return
	var shadow := Shadow.new()
	shadow.cell = cell
	shadows.append(shadow)
	pass


## Plays the oldest shadow when one exists, so the answer visibly settles a reading branch.
func play_move() -> void:
	if scoring or stopped:
		return
	var cell := Vector2i(-1, -1)
	while not shadows.is_empty():
		var preview: Shadow = shadows.pop_front()
		# An intervening tool or reply can close a preview's last liberty.
		if can_place(preview.cell) and survives(preview.cell):
			cell = preview.cell
			break
	if not in_bounds(cell):
		cell = pick_move_cell()
	if not place_stone(cell, hand, true):
		return
	var taken := capture_adjacent_enemy(cell, hand)
	captures[hand] += taken
	ko = Vector2i(-1, -1)
	if taken == 1 and group_cells(cell).size() == 1 and liberties_of([cell]).size() == 1:
		ko = fading.back().cell
	hand = 1 - hand
	move_age = 0.0
	if not fights.is_empty() or not contested.is_empty():
		refresh_liberties()
	pass


func place_stone(cell: Vector2i, side: int, counts_as_move: bool) -> bool:
	if not can_place(cell):
		return false
	var stone_cell := Cell.new()
	stone_cell.side = side
	stones[cell] = stone_cell
	growing.append(stone_cell)
	if counts_as_move:
		move_number += 1
		last_move = cell
	return true


func can_place(cell: Vector2i) -> bool:
	return in_bounds(cell) and cell != ko and not stones.has(cell) and not shadowed(cell)


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < BOARD_SIZE and cell.y < BOARD_SIZE


func shadowed(cell: Vector2i) -> bool:
	for shadow: Shadow in shadows:
		if shadow.cell == cell:
			return true
	return false


func neighbors(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if cell.x > 0:
		result.append(Vector2i(cell.x - 1, cell.y))
	if cell.x < BOARD_SIZE - 1:
		result.append(Vector2i(cell.x + 1, cell.y))
	if cell.y > 0:
		result.append(Vector2i(cell.x, cell.y - 1))
	if cell.y < BOARD_SIZE - 1:
		result.append(Vector2i(cell.x, cell.y + 1))
	return result


func group_cells(start: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not stones.has(start):
		return result
	var side := stones[start].side
	var stack: Array[Vector2i] = [start]
	var seen: Dictionary[Vector2i, bool] = {start: true}
	while not stack.is_empty():
		var cell: Vector2i = stack.pop_back()
		result.append(cell)
		for next_cell: Vector2i in neighbors(cell):
			if seen.has(next_cell) or not stones.has(next_cell):
				continue
			if stones[next_cell].side != side:
				continue
			seen[next_cell] = true
			stack.append(next_cell)
	return result


func liberties_of(group: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var seen: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in group:
		for next_cell: Vector2i in neighbors(cell):
			if stones.has(next_cell) or seen.has(next_cell):
				continue
			seen[next_cell] = true
			result.append(next_cell)
	return result


## Removes a group from the board and returns how many stones came off.
func capture_group(cell: Vector2i, loss: bool = false) -> int:
	var group := group_cells(cell)
	if group.is_empty():
		return 0
	var side := stones[cell].side
	for tool_id: String in fights.keys():
		if fights[tool_id] in group:
			release_fight(tool_id)
	if table != null:
		for index in range(mini(8, group.size())):
			table.burst(plane_point(group[index]), clock, Goban.Burst.LOSS if loss else Goban.Burst.CAPTURE)
	for member: Vector2i in group:
		stones.erase(member)
		var fading_stone := FadingStone.new()
		fading_stone.cell = member
		fading_stone.side = side
		fading.append(fading_stone)
	return group.size()


## Captures every adjacent enemy group that lost its last liberty.
func capture_adjacent_enemy(cell: Vector2i, side: int) -> int:
	var captured := 0
	for next_cell: Vector2i in neighbors(cell):
		if not stones.has(next_cell) or stones[next_cell].side == side:
			continue
		if liberties_of(group_cells(next_cell)).is_empty():
			captured += capture_group(next_cell)
	return captured


## Prefer contact fights, then isolated groups. Reserve each group for a single tool.
func pick_fight_cell() -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_cost := INF
	var seen: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in stones:
		if seen.has(cell) or stones[cell].side != hand:
			continue
		var group := group_cells(cell)
		var reserved := false
		var contact := false
		var target := cell
		for member: Vector2i in group:
			seen[member] = true
			if fights.find_key(member) != null:
				reserved = true
			for adjacent: Vector2i in neighbors(member):
				if stones.has(adjacent) and stones[adjacent].side != hand:
					contact = true
					target = member
		if reserved:
			continue
		var cost := float(liberties_of(group).size()) + (0.0 if contact else float(BOARD_SIZE * BOARD_SIZE))
		if cost < best_cost:
			best = target
			best_cost = cost
	return best


func orient(cell: Vector2i) -> Vector2i:
	var p := Vector2i(cell.y, cell.x) if orientation & 1 else cell
	if orientation & 2:
		p.x = BOARD_SIZE - 1 - p.x
	if orientation & 4:
		p.y = BOARD_SIZE - 1 - p.y
	return p


func has_open_neighbor(cell: Vector2i) -> bool:
	for neighbor: Vector2i in neighbors(cell):
		if not stones.has(neighbor):
			return true
	return false


## Read each connected group once per decision. Its last two liberties carry
## tactical weight for either player. This keeps the middlegame from turning
## into a random walk or a single dense block of stones.
func tactical_points() -> Dictionary[Vector2i, float]:
	var urgency: Dictionary[Vector2i, float] = {}
	var visited: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in stones:
		if visited.has(cell):
			continue
		var group := group_cells(cell)
		for member: Vector2i in group:
			visited[member] = true
		var air := liberties_of(group)
		if air.is_empty() or air.size() > 2:
			continue
		var enemy := stones[cell].side != hand
		var priority := 0.58 if enemy else 0.46
		if air.size() == 1:
			priority = (6.0 if enemy else 3.4) + 0.34 * mini(6, group.size())
		for liberty: Vector2i in air:
			urgency[liberty] = urgency.get(liberty, 0.0) + priority
	return urgency


## A move into a fully surrounded point must capture an adjacent group
## or connect to a friendly group with another liberty.
func survives(cell: Vector2i) -> bool:
	for contact: Vector2i in neighbors(cell):
		if not stones.has(contact):
			return true
		var friendly := stones[contact].side == hand
		var air := liberties_of(group_cells(contact))
		if (friendly and air.size() > 1) or (not friendly and air.size() == 1):
			return true
	return false


func pick_move_cell() -> Vector2i:
	for index in range(move_number, OPENING.size()):
		var candidate := orient(OPENING[index])
		if can_place(candidate) and has_open_neighbor(candidate):
			return candidate
	if stones.size() + shadows.size() >= BOARD_SIZE * BOARD_SIZE:
		return Vector2i(-1, -1)
	var urgency := tactical_points()
	var best := Vector2i(-1, -1)
	var high := -INF
	var local := rng.randf() < 0.69
	for y in range(BOARD_SIZE):
		for x in range(BOARD_SIZE):
			var cell := Vector2i(x, y)
			if not can_place(cell):
				continue
			var friends := 0
			var enemies := 0
			var adjacent := neighbors(cell)
			for contact: Vector2i in adjacent:
				if stones.has(contact):
					if stones[contact].side == hand:
						friends += 1
					else:
						enemies += 1
			var air := adjacent.size() - friends - enemies
			var weight: float = urgency.get(cell, 0.0)
			if air == 0 and (weight < 1.0 or not survives(cell)):
				continue
			var border := mini(mini(x, BOARD_SIZE - 1 - x), mini(y, BOARD_SIZE - 1 - y))
			var score := weight + rng.randf() * 1.52
			if border <= 1:
				score -= 0.70 * (2 - border)
			elif border <= 3:
				score += 0.48 if move_number < 100 else 0.13
			if friends == 1:
				score += 0.56
			if enemies == 1:
				score += 0.32
			if air <= 1:
				score -= 0.83 if friends > 0 else 2.1
			if local:
				var distance := cell.distance_squared_to(last_move)
				if distance <= 2:
					score += 1.02
				elif distance <= 5:
					score += 0.73
			if score > high:
				high = score
				best = cell
	return best


## Empty regions that touch a single color become that color's territory.
func compute_territory(out_regions: Array[TerritoryRegion] = []) -> Dictionary[Vector2i, int]:
	out_regions.clear()
	var result: Dictionary[Vector2i, int] = {}
	var visited: Dictionary[Vector2i, bool] = {}
	for y in range(BOARD_SIZE):
		for x in range(BOARD_SIZE):
			var start := Vector2i(x, y)
			if stones.has(start) or visited.has(start):
				continue
			visited[start] = true
			var region: Array[Vector2i] = [start]
			var border_black := false
			var border_white := false
			var cursor := 0
			while cursor < region.size():
				var cell: Vector2i = region[cursor]
				cursor += 1
				for next_cell: Vector2i in neighbors(cell):
					if stones.has(next_cell):
						if stones[next_cell].side == Stone.BLACK:
							border_black = true
						else:
							border_white = true
						continue
					if visited.has(next_cell):
						continue
					visited[next_cell] = true
					region.append(next_cell)
			if border_black == border_white:
				continue
			var area := TerritoryRegion.new()
			area.owner = Stone.BLACK if border_black else Stone.WHITE
			area.cells = region
			out_regions.append(area)
			for member: Vector2i in region:
				result[member] = area.owner
	out_regions.sort_custom(func(a: TerritoryRegion, b: TerritoryRegion) -> bool: return a.cells.size() > b.cells.size())
	return result


func count_side(side: int) -> int:
	var total := 0
	for cell: Cell in stones.values():
		if cell.side == side:
			total += 1
	return total


func start_scoring() -> void:
	if scoring:
		return
	scoring = true
	pending_moves = 0
	shadows.clear()
	pieces_dirty = true
	fights.clear()
	fight_sessions.clear()
	contested.clear()
	score_reveal = 0.0
	liberties.clear()
	territory = compute_territory(regions)
	if table != null:
		table.burst(Vector2.ZERO, clock, Goban.Burst.COUNT)
	black_score = count_side(Stone.BLACK)
	white_score = float(count_side(Stone.WHITE)) + komi
	for territory_owner: int in territory.values():
		if territory_owner == Stone.BLACK:
			black_score += 1
		else:
			white_score += 1.0
	pass


func add_flash(cell: Vector2i, color: Color, base_scale: float) -> void:
	var flash := Flash.new()
	flash.cell = cell
	flash.color = color
	flash.scale = base_scale
	flashes.append(flash)
	pass


func sync_palette() -> void:
	light_theme = not ThemeColor.is_dark_theme()
	gold = Color("945b23") if light_theme else Color("ffdb91")
	ink = Color("184844") if light_theme else Color("e2f5ec")
	accent_color = VisualColor.appearance_color(ThemeColor.accent_theme_color()).lerp(ink, 0.42)
	error_color = Colors.error
	if starfield != null:
		starfield.sync_palette()
		table.set_light(light_theme, accent_color)
		scenery.set_shader_parameter("daylight", light_theme)
	pass


func board_rect() -> Rect2:
	var aspect := size.x / maxf(1.0, size.y)
	var width_ratio := lerpf(0.746, 0.687, smoothstep(0.67, 0.96, aspect))
	var height := minf(size.y * 0.736, size.x * width_ratio / BOARD_ASPECT)
	var span := Vector2(height * BOARD_ASPECT, height)
	return Rect2(size * Vector2(0.5, 0.437) - span * 0.5, span)


func plane_point(cell: Vector2i) -> Vector2:
	return (Vector2(cell) - Vector2.ONE * float(BOARD_SIZE - 1) * 0.5) * PITCH


func update_camera(delta: float) -> void:
	var aim := get_local_mouse_position() / size * 2.0 - Vector2.ONE
	aim = aim.clamp(-Vector2.ONE, Vector2.ONE)
	table.frame(board_rect(), clock, aim, delta, impact, echo, score_reveal if scoring else -1.0)
	scenery.set_shader_parameter("drift", table.cursor * 0.42 + Vector2(sin(clock * 0.22), cos(clock * 0.18)) * 0.23)
	pass


## All marks use the same physical camera as the board and stones.
func cell_center(cell: Vector2i, height: float = 0.0) -> Vector2:
	var p := plane_point(cell)
	if table != null:
		return table.project(Vector3(p.x, height * PITCH, p.y))
	var rect := board_rect()
	var elevation := deg_to_rad(Goban.REST_ANGLE)
	return rect.get_center() + rect.size.x * Vector2(p.x, p.y * sin(elevation)) / (1.0 - p.y * cos(elevation) / Goban.DISTANCE)


func stone_radius(cell: Vector2i) -> float:
	var p := plane_point(cell)
	var width := table.span if table != null else board_rect().size.x
	var depth := table.axes.z.dot(Vector3(p.x, 0.0, p.y)) if table != null else p.y * cos(deg_to_rad(Goban.REST_ANGLE))
	return width * PITCH * Goban.RADIUS / (1.0 - depth / Goban.DISTANCE)


func _process(delta: float) -> void:
	if stopped or not is_visible_in_tree() or size.x <= 0.0 or size.y <= 0.0:
		return
	step_board(minf(delta, 0.1))
	scenery.set_shader_parameter("phase", clock)
	update_camera(delta)
	if pieces_dirty:
		update_pieces()
		pieces_dirty = false
	update_river()
	queue_redraw()
	pass


func update_pieces() -> void:
	table.begin_batch()
	for shadow: Shadow in shadows:
		table.show_candidate(shadow.cell, shadow.opacity())
	for cell: Vector2i in stones:
		var stone := stones[cell]
		var lift := 2.45 * (1.0 - stone.grow * stone.grow)
		table.add_lens(cell, plane_point(cell), stone.side, lift, smoothstep(0.0, 0.51, stone.grow), false)
	for stone: FadingStone in fading:
		var progress := stone.age / CAPTURE_FADE_SECONDS
		table.add_lens(stone.cell, plane_point(stone.cell), stone.side, progress * 1.65, 1.0 - progress, true)
	for cell: Vector2i in contested:
		table.set_contest(cell, true)
	for cell: Vector2i in liberties:
		table.set_contest(cell, false)
	table.end_batch()
	pass


func foreshortening(cell: Vector2i) -> float:
	return clampf((cell_center(cell+Vector2i.DOWN)-cell_center(cell)).length() * Goban.RADIUS / stone_radius(cell), 0.28, 1.0)


func _draw() -> void:
	if board_rect().size.y < 1.0 or table == null:
		return
	if not shadows.is_empty():
		draw_variations()
	if not scoring and stones.has(last_move):
		var pulse := sin(clock * 3.2)
		var color := gold if stones[last_move].side == Stone.BLACK else Color("c14928")
		ring(last_move, 0.29 + 0.035 * pulse, Color(color, smoothstep(0.76, 1.0, stones[last_move].grow)))
	for mark: Mark in marks:
		var center := cell_center(mark.cell, Goban.HEIGHT * 2.0)
		var reach := stone_radius(mark.cell) * 0.51
		var color := Color(error_color, 1.0 - mark.age / MARK_LIFE)
		for sign_x in [-1, 1]:
			var offset := Vector2(sign_x, 1.0) * reach
			draw_line(center - offset, center + offset, color, 1.8, true)
	for cell: Vector2i in fights.values():
		draw_contest(cell)
	for flash: Flash in flashes:
		var fade := 1.0 - flash.age / FLASH_SECONDS
		ring(flash.cell, 1.0 + (1.0 - fade * fade) * minf(4.0, flash.scale * 1.6), Color(flash.color, fade))
	for cell: Vector2i in liberties:
		var radius := stone_radius(cell) * (0.32 + 0.09 * sin(clock * 5.0))
		draw_colored_polygon(polygon_points(cell_center(cell), radius, 4, 0.0), gold)
	draw_territory()
	draw_hud(board_rect())
	pass


## Preview stones are etched into the board shader. Only join nearby
## variations so a jump to a different corner never crosses the entire chat.
func draw_variations() -> void:
	var anchor := last_move
	for shadow: Shadow in shadows:
		var end := shadow.cell
		var opacity := shadow.opacity()
		if in_bounds(anchor) and anchor.distance_squared_to(end) <= 42:
			var a := plane_point(anchor)
			var b := plane_point(end)
			var points := PackedVector2Array()
			var colors := PackedColorArray()
			for i in range(29):
				var t := float(i) / 28.0
				var pos := a.lerp(b, t)
				var lift := sin(PI * t)
				var h := PITCH * (0.31 + lift * (0.31 + a.distance_to(b) * 2.5))
				points.append(table.project(Vector3(pos.x, h, pos.y)))
				var pulse := exp(-abs(t - fmod(shadow.age * 1.55, 1.0)) * 14.0)
				colors.append(Color(gold, opacity * lift * (0.36 + 0.64 * pulse)))
			draw_polyline_colors(points, colors, 1.25, true)
		anchor = end
	pass


func draw_contest(cell: Vector2i) -> void:
	var radius := stone_radius(cell)
	var point := plane_point(cell)
	for index in range(2):
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for sample in range(33):
			var t := float(sample) / 32.0
			var angle := index * PI + clock * 2.45 + 3.6 * t
			var pos := point + Vector2.from_angle(angle) * PITCH * (0.74 - 0.13 * t)
			var elevation := PITCH * (0.28 + 0.22 * sin(angle * 2.0 + clock))
			points.append(table.project(Vector3(pos.x, elevation, pos.y)))
			colors.append(Color(gold, t * t))
		draw_polyline_colors(points, colors, maxf(1.5, radius * 0.11), true)
		var tip := points[points.size() - 1]
		draw_circle(tip, radius * 0.35, Color(gold, 0.22), true, -1.0, true)
		draw_circle(tip, radius * 0.15, gold, true, -1.0, true)
	pass


func ring(cell: Vector2i, factor: float, color: Color) -> void:
	var radius := stone_radius(cell)
	var point := plane_point(cell)
	var points := PackedVector2Array()
	var height := PITCH * Goban.HEIGHT * 2.0 if stones.has(cell) else 0.0
	for index in range(49):
		var pos := point + Vector2.from_angle(index * TAU / 48.0) * PITCH * Goban.RADIUS * factor
		points.append(table.project(Vector3(pos.x, height, pos.y)))
	draw_polyline(points, color, maxf(1.0, radius * 0.11), true)
	pass


func draw_territory() -> void:
	if not scoring:
		return
	for region: TerritoryRegion in regions:
		var color := Color("111d24") if region.owner == Stone.BLACK else Color("fff5df")
		for cell: Vector2i in region.cells:
			var delay := float(cell.x + cell.y) / float(BOARD_SIZE * 2 - 2) * 0.58
			var reveal := smoothstep(delay, delay + 0.22, score_reveal)
			var half := Vector2(1.0, foreshortening(cell)) * stone_radius(cell) * 0.27 * reveal
			draw_rect(Rect2(cell_center(cell) - half, half * 2.0), Color(color, 0.84 * reveal))
	pass


func hud_center(rect: Rect2) -> Vector2:
	return Vector2(rect.get_center().x, rect.end.y + rect.size.y * 0.148)


func hud_font_size(rect: Rect2) -> int:
	var minimum := Typography.title_medium if size.x > 760.0 else Typography.label_large
	return clampi(roundi(rect.size.y / 44.0), minimum, Typography.display_small)


func draw_hud(rect: Rect2) -> void:
	if rect.size.y < 170.0:
		return
	var text: String
	if scoring:
		var black := StringUtils.format(I18n.t("agent.visuals.go_black"), black_score)
		var white := StringUtils.format(I18n.t("agent.visuals.go_white"), snappedf(white_score, 0.1))
		var bonus := StringUtils.format(I18n.t("agent.visuals.go_komi"), snappedf(komi, 0.1))
		text = "%s     ·     %s     ·     %s" % [black, white, bonus]
	else:
		var moves := StringUtils.format(I18n.t("agent.visuals.go_move"), move_number)
		var taken := StringUtils.format(I18n.t("agent.visuals.go_captures"), captures[Stone.BLACK], captures[Stone.WHITE])
		text = "%s     ·     %s" % [moves, taken]
	var font := Fonts.medium()
	var font_size := hud_font_size(rect)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if width > size.x * 0.92:
		return
	var center := hud_center(rect)
	draw_centered_text(center + Vector2.DOWN * font_size * 0.35, text, font, font_size, ink)
	if width + font_size * 6.0 > size.x:
		return
	for dir: float in [-1.0, 1.0]:
		var start := center + Vector2.RIGHT * dir * (width * 0.5 + font_size)
		var end := start + Vector2.RIGHT * dir * minf(rect.size.x * 0.12, (size.x - width) * 0.5 - font_size * 2.0)
		var gradient := PackedColorArray([Color(gold, 0.91), Color(gold, 0.07)])
		draw_polyline_colors(PackedVector2Array([start, end]), gradient, maxf(1.0, font_size * 0.058), true)
		draw_colored_polygon(polygon_points(start, font_size * 0.21, 4, 0.0), gold)
	pass
