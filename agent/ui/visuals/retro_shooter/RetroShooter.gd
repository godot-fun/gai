class_name RetroShooter
extends VisualEffect

## An agent-driven 80s synthwave flight shooter. Streamed text fires the ship's
## cannons, streamed tokens arrive as hostile craft, and direct hits destroy them.

const STAR_COUNT := 90
const TRAIL_COUNT := 12
const GRID_LANES := 15
const GRID_ROWS := 14
const SHIP_Y_SHARE := 0.9
const SHIP_MOVE_SPEED := 780.0
const SHIP_EDGE_MARGIN := 32.0
const SHIP_BOTTOM_MARGIN := 48.0
const SHIP_HORIZON_MARGIN := 50.0
const AUTO_CONTROL_DELAY := 3.0
const MUZZLE_FLASH_DURATION := 0.085
const GRID_SHOCK_DURATION := 0.48
const GRAZE_PADDING := 12.0
const BULLET_SPEED := 760.0
const LOCKED_HIT_PADDING := 5.0
const MAX_SHOT_CHARGE := 6.0
const FIRE_INTERVAL := 0.14
const MAX_BULLETS := 24
const BULLET_HORIZON_FADE_DISTANCE := 92.0
const ENEMY_APPROACH_SPEED := 0.22
const ENEMY_SPAWN_INTERVAL := 0.6
const ENEMY_SPAWN_RETRY := 0.18
const MAX_ENEMIES := 10
const PARTICLE_GRAVITY := 45.0
const MAX_PARTICLES := 180
const MAX_IMPACTS := 16
const IMPACT_DURATION := 0.34
const SHIP_HIT_RADIUS := 24.0
const SPAWN_CLEARANCE := 0.16
const SPAWN_CANDIDATES := 7
const COMBO_WINDOW := 1.5
const SHIP_RECOVERY_DURATION := 0.45

var stars: Array[Vector3] = []
var bullets: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var impacts: Array[Dictionary] = []
var muzzle_flashes: Array[Dictionary] = []
var grid_shocks: Array[Dictionary] = []
var trail: Array[Vector2] = []
var enemy_tokens: Dictionary[int, Array] = {}
var ship_position := Vector2.ZERO
var ship_target_x: float = 0.5
var elapsed: float = 0.0
var shot_charge: float = 0.0
var shot_cooldown: float = 0.0
var next_cannon_side: int = -1
var shake: float = 0.0
var flash: float = 0.0
var session_id: int = 0
var enemy_spawn_timer: float = 0.0
var ambient_enemy_id: int = 0
var target_enemy_id: String = ""
var combo: int = 0
var combo_timer: float = 0.0
var ship_recovery: float = 0.0
var manual_control_active: bool = false
var manual_control_cooldown: float = 0.0
var ship_velocity := Vector2.ZERO
var ship_tilt: float = 0.0
var recoil: float = 0.0
var target_lock_age: float = 0.0
var previous_target_enemy_id: String = ""
var running: bool = false
var reasoning: bool = false

var cyan := Color("00f3ff")
var magenta := Color("ff0055")
var violet := Color("d946ef")
var orange := Color("ff9900")


func _ready() -> void:
	super._ready()
	clip_contents = true
	pass


func on_agent_start(current_session_id: int) -> void:
	running = true
	session_id = current_session_id
	reasoning = false
	elapsed = 0.0
	shot_charge = 0.0
	shot_cooldown = 0.0
	next_cannon_side = -1
	shake = 0.0
	flash = 0.0
	enemy_spawn_timer = ENEMY_SPAWN_INTERVAL
	ambient_enemy_id = 0
	target_enemy_id = ""
	combo = 0
	combo_timer = 0.0
	ship_recovery = 0.0
	manual_control_active = false
	manual_control_cooldown = 0.0
	ship_velocity = Vector2.ZERO
	ship_tilt = 0.0
	recoil = 0.0
	target_lock_age = 0.0
	previous_target_enemy_id = ""
	ship_target_x = 0.5
	bullets.clear()
	enemies.clear()
	particles.clear()
	impacts.clear()
	muzzle_flashes.clear()
	grid_shocks.clear()
	enemy_tokens.clear()
	seed_stars()
	ship_position = Vector2(size.x * 0.5, size.y * SHIP_Y_SHARE)
	trail.clear()
	for index in range(TRAIL_COUNT):
		trail.append(ship_position + Vector2(0.0, float(index) * 5.0))
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	running = false
	reasoning = false
	if StringUtils.is_not_blank(error_message):
		explode(ship_position, Colors.error, 55)
		shake = 1.0
	else:
		fire_salvo(5)
		flash = 1.0
	if is_inside_tree():
		await get_tree().create_timer(0.55).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	reasoning = true
	pass


func on_turn_end(_session_id: int) -> void:
	reasoning = false
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	reasoning = stream_kind == OpenAiClient.STREAM_KIND_REASONING
	shot_charge = minf(shot_charge + SimulationEffect.stream_energy_for_length(chunk.length()) * (2.0 if reasoning else 5.0), MAX_SHOT_CHARGE)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	reasoning = false
	shot_charge = minf(shot_charge + 3.0, MAX_SHOT_CHARGE)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var anchor := SimulationEffect.tool_anchor(tool_name)
	var label := take_next_enemy_token(session_id)
	if label.is_empty():
		label = ToolVisualDisplay.title_name(tool_name)
	if append_enemy(tool_call_id, label, anchor.x):
		ship_target_x = clampf(anchor.x, 0.18, 0.82)
	pass


func append_enemy(enemy_id: String, label: String, x: float) -> bool:
	if enemies.size() >= MAX_ENEMIES or label.is_empty():
		return false
	var enemy_color := orange if enemies.size() % 2 == 0 else violet
	enemies.append({
		"id": enemy_id,
		"label": label,
		"x": clampf(x, 0.12, 0.88),
		"depth": 0.04,
		"drift": randf_range(-0.08, 0.08),
		"color": enemy_color,
		"hit": 0.0,
		"spawn_age": 0.0,
	})
	return true


func take_next_enemy_token(session_id: int) -> String:
	var session_tokens: Array = enemy_tokens.get(session_id, [])
	while session_tokens.is_empty():
		var sentence := ChatEntryCursor.take_next_sentence_from_session(session_id)
		if sentence.is_empty():
			return ""
		for token in LocalTokenizer.split(sentence.text):
			session_tokens.append(token)
		enemy_tokens[session_id] = session_tokens
	return str(session_tokens.pop_front())


func on_tool_execution_end(_session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	for enemy: Dictionary in enemies:
		if str(enemy.get("id", "")) == tool_call_id:
			if result.is_error:
				enemy["color"] = Colors.error
			break
	retarget_ship()
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	var step := minf(delta, 1.0 / 20.0)
	elapsed += step
	shake = move_toward(shake, 0.0, step * 3.2)
	flash = move_toward(flash, 0.0, step * 2.5)
	shot_cooldown = move_toward(shot_cooldown, 0.0, delta)
	combo_timer = move_toward(combo_timer, 0.0, delta)
	ship_recovery = move_toward(ship_recovery, 0.0, delta)
	recoil = move_toward(recoil, 0.0, delta * 12.0)
	target_lock_age += delta
	if combo_timer <= 0.0:
		combo = 0
	update_ship(step, delta)
	update_stars(step)
	update_bullets(step)
	update_enemies(step)
	update_particles(step)
	update_impacts(step)
	update_muzzle_flashes(delta)
	update_grid_shocks(delta)
	update_enemy_spawning(step)
	if running and shot_charge >= 1.0 and shot_cooldown <= 0.0 and can_fire_at_target():
		shoot()
		shot_charge -= 1.0
	queue_redraw()
	pass


func update_enemy_spawning(delta: float) -> void:
	if not running or enemies.size() >= MAX_ENEMIES:
		return
	enemy_spawn_timer -= delta
	if enemy_spawn_timer > 0.0:
		return
	var label := take_next_enemy_token(session_id)
	if label.is_empty():
		enemy_spawn_timer = ENEMY_SPAWN_RETRY
		return
	ambient_enemy_id += 1
	append_enemy("ambient-%d" % ambient_enemy_id, label, choose_spawn_x())
	enemy_spawn_timer = ENEMY_SPAWN_INTERVAL
	pass


func update_ship(delta: float, control_delta: float = -1.0) -> void:
	retarget_ship()
	var manual_direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var previous_position := ship_position
	update_ship_motion(delta, manual_direction, delta if control_delta < 0.0 else control_delta)
	ship_velocity = (ship_position - previous_position) / maxf(delta, 0.0001)
	ship_tilt = move_toward(ship_tilt, clampf(ship_velocity.x / SHIP_MOVE_SPEED, -1.0, 1.0) * 0.34, delta * 3.8)
	trail.push_front(ship_position)
	if trail.size() > TRAIL_COUNT:
		trail.pop_back()
	pass


func update_ship_motion(delta: float, manual_direction: Vector2, control_delta: float = -1.0) -> void:
	var cooldown_delta := delta if control_delta < 0.0 else control_delta
	if not manual_direction.is_zero_approx():
		manual_control_active = true
		manual_control_cooldown = AUTO_CONTROL_DELAY
		ship_position += manual_direction.normalized() * SHIP_MOVE_SPEED * delta
		ship_position.x = clampf(ship_position.x, SHIP_EDGE_MARGIN, maxf(SHIP_EDGE_MARGIN, size.x - SHIP_EDGE_MARGIN))
		ship_position.y = clampf(ship_position.y, size.y * 0.5 + SHIP_HORIZON_MARGIN, maxf(size.y * 0.5 + SHIP_HORIZON_MARGIN, size.y - SHIP_BOTTOM_MARGIN))
		return
	manual_control_cooldown = move_toward(manual_control_cooldown, 0.0, cooldown_delta)
	manual_control_active = manual_control_cooldown > 0.0
	if manual_control_active:
		return
	var destination := Vector2(size.x * ship_target_x, size.y * SHIP_Y_SHARE)
	ship_position.x = move_toward(ship_position.x, destination.x, SHIP_MOVE_SPEED * delta)
	ship_position.y = move_toward(ship_position.y, destination.y, SHIP_MOVE_SPEED * delta)
	pass


func update_stars(delta: float) -> void:
	if stars.is_empty():
		seed_stars()
	for index in range(stars.size()):
		var star := stars[index]
		star.z += delta * (0.12 if reasoning else 0.2)
		if star.z > 1.0:
			star = Vector3(randf(), randf_range(0.02, 0.98), 0.0)
		stars[index] = star
	pass


func update_bullets(delta: float) -> void:
	for index in range(bullets.size() - 1, -1, -1):
		var bullet: Dictionary = bullets[index]
		bullet["age"] = float(bullet.get("age", 0.0)) + delta
		var start := Vector2(float(bullet["x"]), float(bullet["y"]))
		var velocity := Vector2(float(bullet.get("vx", 0.0)), float(bullet.get("vy", -BULLET_SPEED)))
		var finish := start + velocity * delta
		bullet["x"] = finish.x
		bullet["y"] = finish.y
		var enemy_index := find_hit_enemy(start, finish, str(bullet.get("target_id", "")))
		if enemy_index >= 0:
			destroy_enemy(enemy_index)
			bullets.remove_at(index)
		else:
			handle_bullet_grazes(start, finish, bullet)
			if finish.y <= size.y * 0.5:
				bullets.remove_at(index)
	pass


func update_enemies(delta: float) -> void:
	for index in range(enemies.size() - 1, -1, -1):
		var enemy: Dictionary = enemies[index]
		enemy["spawn_age"] = float(enemy.get("spawn_age", 1.0)) + delta
		enemy["depth"] = float(enemy["depth"]) + delta * ENEMY_APPROACH_SPEED
		enemy["x"] = clampf(float(enemy["x"]) + float(enemy["drift"]) * delta, 0.08, 0.92)
		enemy["hit"] = move_toward(float(enemy["hit"]), 0.0, delta * 4.0)
		if enemy_hits_ship(enemy):
			var collision_position := enemy_position(enemy).lerp(ship_position, 0.5)
			spawn_collision_explosion(collision_position, enemy["color"] as Color)
			grid_shocks.append({"position": collision_position, "age": 0.0, "color": enemy["color"]})
			enemies.remove_at(index)
			retarget_ship()
			combo = 0
			combo_timer = 0.0
			if ship_recovery <= 0.0:
				shake = 1.0
				flash = 1.0
			else:
				shake = maxf(shake, 0.35)
				flash = maxf(flash, 0.25)
			ship_recovery = SHIP_RECOVERY_DURATION
		elif enemy_position(enemy).y - enemy_hit_radius(enemy) > size.y + 12.0:
			enemies.remove_at(index)
			retarget_ship()
			combo = 0
			combo_timer = 0.0
	pass


func enemy_hits_ship(enemy: Dictionary) -> bool:
	return enemy_position(enemy).distance_to(ship_position) <= enemy_hit_radius(enemy) + SHIP_HIT_RADIUS


func can_fire_at_target() -> bool:
	if manual_control_active:
		return true
	if enemies.is_empty():
		return true
	var target := most_threatening_enemy()
	var horizontal_error := absf(ship_position.x - enemy_position(target).x)
	return horizontal_error <= maxf(14.0, enemy_hit_radius(target) * 0.55)


func find_hit_enemy(start: Vector2, finish: Vector2, locked_enemy_id: String = "") -> int:
	for index in range(enemies.size() - 1, -1, -1):
		var enemy: Dictionary = enemies[index]
		var position := enemy_position(enemy)
		var closest := Geometry2D.get_closest_point_to_segment(position, start, finish)
		var padding := LOCKED_HIT_PADDING if str(enemy.get("id", "")) == locked_enemy_id else 0.0
		if closest.distance_squared_to(position) <= (enemy_hit_radius(enemy) + padding) ** 2:
			return index
	return -1


func handle_bullet_grazes(start: Vector2, finish: Vector2, bullet: Dictionary) -> void:
	var grazed_ids: Dictionary = bullet.get("grazed_ids", {})
	for enemy: Dictionary in enemies:
		var enemy_id := str(enemy.get("id", ""))
		if grazed_ids.has(enemy_id):
			continue
		var position := enemy_position(enemy)
		var closest := Geometry2D.get_closest_point_to_segment(position, start, finish)
		var distance := closest.distance_to(position)
		var hit_radius := enemy_hit_radius(enemy)
		if distance > hit_radius and distance <= hit_radius + GRAZE_PADDING:
			spawn_graze_sparks(closest, enemy["color"] as Color)
			enemy["hit"] = 1.0
			grazed_ids[enemy_id] = true
	bullet["grazed_ids"] = grazed_ids
	pass


func spawn_graze_sparks(position: Vector2, color: Color) -> void:
	for index in range(5):
		if particles.size() >= MAX_PARTICLES:
			particles.pop_front()
		var direction := Vector2.from_angle(randf_range(-PI, 0.0))
		particles.append({"position": position, "velocity": direction * randf_range(60.0, 145.0), "life": randf_range(0.2, 0.38), "size": randf_range(1.0, 2.2), "color": color, "streak": true})
	pass


func enemy_hit_radius(enemy: Dictionary) -> float:
	var depth := float(enemy["depth"])
	var font_size := clampi(int(lerpf(float(Typography.label_small), float(Typography.headline_small), depth)), Typography.label_small, Typography.headline_small)
	var label_width := Fonts.code().get_string_size(str(enemy["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return maxf(14.0, maxf(label_width * 0.5, float(font_size) * 0.55) + 5.0)


func destroy_enemy(index: int) -> void:
	var enemy: Dictionary = enemies[index]
	var position := enemy_position(enemy)
	var color: Color = enemy["color"]
	var impact_scale := clampf(lerpf(0.55, 1.25, float(enemy["depth"])), 0.55, 1.25)
	spawn_impact(position, color, impact_scale)
	explode(position, color, 26)
	explode(position, cyan, 14)
	enemies.remove_at(index)
	retarget_ship()
	shake = 0.65
	flash = 0.7
	register_combo_hit()
	pass


func register_combo_hit() -> void:
	combo = combo + 1 if combo_timer > 0.0 else 1
	combo_timer = COMBO_WINDOW
	pass


func spawn_impact(position: Vector2, color: Color, scale: float = 1.0) -> void:
	if impacts.size() >= MAX_IMPACTS:
		impacts.pop_front()
	impacts.append({"position": position, "color": color, "age": 0.0, "seed": randf() * 1000.0, "scale": scale})
	pass


func retarget_ship() -> void:
	if enemies.is_empty() or size.x <= 0.0:
		ship_target_x = 0.5
		target_enemy_id = ""
		return
	var target := most_threatening_enemy()
	target_enemy_id = str(target.get("id", ""))
	if target_enemy_id != previous_target_enemy_id:
		target_lock_age = 0.0
		previous_target_enemy_id = target_enemy_id
	ship_target_x = clampf(enemy_position(target).x / size.x, 0.18, 0.82)
	pass


func most_threatening_enemy() -> Dictionary:
	var target: Dictionary = enemies[0]
	for enemy: Dictionary in enemies:
		if float(enemy["depth"]) > float(target["depth"]):
			target = enemy
	return target


func choose_spawn_x() -> float:
	var best_x := randf_range(0.14, 0.86)
	var best_clearance := spawn_clearance(best_x)
	for candidate_index in range(1, SPAWN_CANDIDATES):
		var candidate := randf_range(0.14, 0.86)
		var clearance := spawn_clearance(candidate)
		if clearance > best_clearance:
			best_x = candidate
			best_clearance = clearance
		if best_clearance >= SPAWN_CLEARANCE:
			break
	return best_x


func spawn_clearance(candidate_x: float) -> float:
	var clearance := 1.0
	for enemy: Dictionary in enemies:
		if float(enemy["depth"]) > 0.38:
			continue
		clearance = minf(clearance, absf(candidate_x - float(enemy["x"])))
	return clearance


func update_particles(delta: float) -> void:
	for index in range(particles.size() - 1, -1, -1):
		var particle: Dictionary = particles[index]
		particle["position"] = particle["position"] as Vector2 + particle["velocity"] as Vector2 * delta
		var velocity: Vector2 = particle["velocity"]
		velocity.y += PARTICLE_GRAVITY * delta
		particle["velocity"] = velocity
		particle["life"] = float(particle["life"]) - delta * 1.45
		if float(particle["life"]) <= 0.0:
			particles.remove_at(index)
	pass


func update_impacts(delta: float) -> void:
	for index in range(impacts.size() - 1, -1, -1):
		var impact: Dictionary = impacts[index]
		impact["age"] = float(impact["age"]) + delta
		if float(impact["age"]) >= IMPACT_DURATION:
			impacts.remove_at(index)
	pass


func update_muzzle_flashes(delta: float) -> void:
	for index in range(muzzle_flashes.size() - 1, -1, -1):
		var muzzle: Dictionary = muzzle_flashes[index]
		muzzle["age"] = float(muzzle["age"]) + delta
		if float(muzzle["age"]) >= MUZZLE_FLASH_DURATION:
			muzzle_flashes.remove_at(index)
	pass


func update_grid_shocks(delta: float) -> void:
	for index in range(grid_shocks.size() - 1, -1, -1):
		var shock: Dictionary = grid_shocks[index]
		shock["age"] = float(shock["age"]) + delta
		if float(shock["age"]) >= GRID_SHOCK_DURATION:
			grid_shocks.remove_at(index)
	pass


func shoot() -> void:
	var muzzle_position := ship_position + Vector2(float(next_cannon_side) * 9.0, -24.0)
	append_straight_bullet(muzzle_position)
	muzzle_flashes.append({"position": muzzle_position, "age": 0.0, "side": next_cannon_side})
	next_cannon_side *= -1
	shot_cooldown = FIRE_INTERVAL
	recoil = 1.0
	shake = maxf(shake, 0.12)
	pass


func fire_salvo(count: int) -> void:
	var horizon := size.y * 0.5
	var available_distance := maxf(ship_position.y - 24.0 - horizon - 24.0, 0.0)
	var spacing := minf(BULLET_SPEED * FIRE_INTERVAL, available_distance / maxf(float(count - 1), 1.0))
	for index in range(count):
		var side := -1.0 if index % 2 == 0 else 1.0
		var origin := Vector2(ship_position.x + side * 9.0, ship_position.y - 24.0 - float(index) * spacing)
		append_straight_bullet(origin)
	pass


func append_straight_bullet(origin: Vector2) -> void:
	if bullets.size() >= MAX_BULLETS:
		bullets.pop_front()
	var velocity := Vector2.UP * BULLET_SPEED
	var locked_id := "" if enemies.is_empty() else str(most_threatening_enemy().get("id", ""))
	bullets.append({"x": origin.x, "y": origin.y, "vx": velocity.x, "vy": velocity.y, "target_id": locked_id, "age": 0.0})
	pass


func explode(position: Vector2, color: Color, count: int) -> void:
	for index in range(count):
		if particles.size() >= MAX_PARTICLES:
			particles.pop_front()
		var direction := Vector2.from_angle(randf() * TAU)
		particles.append({
			"position": position,
			"velocity": direction * randf_range(55.0, 260.0),
			"life": randf_range(0.45, 1.0),
			"size": randf_range(1.5, 4.5),
			"color": color,
			"streak": false,
		})
	pass


func spawn_collision_explosion(position: Vector2, enemy_color: Color) -> void:
	var palette: Array[Color] = [Color.WHITE, cyan, magenta, enemy_color]
	for index in range(72):
		if particles.size() >= MAX_PARTICLES:
			particles.pop_front()
		var direction := Vector2.from_angle(randf() * TAU)
		var speed := randf_range(110.0, 430.0)
		particles.append({
			"position": position + direction * randf_range(0.0, 9.0),
			"velocity": direction * speed + Vector2(randf_range(-35.0, 35.0), randf_range(-25.0, 25.0)),
			"life": randf_range(0.55, 1.0),
			"size": randf_range(1.8, 5.2),
			"color": palette[index % palette.size()],
			"streak": index < 46,
		})
	pass


func seed_stars() -> void:
	stars.clear()
	for index in range(STAR_COUNT):
		stars.append(Vector3(randf(), randf_range(0.02, 0.98), randf()))
	pass


func enemy_position(enemy: Dictionary) -> Vector2:
	var depth := float(enemy["depth"])
	var horizon := size.y * 0.5
	var y := lerpf(horizon + 5.0, size.y * 0.91, pow(depth, 1.65))
	var x := lerpf(size.x * 0.5, size.x * float(enemy["x"]), depth)
	return Vector2(x, y)


func _draw() -> void:
	if size.x < 80.0 or size.y < 80.0:
		return
	var jitter := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake * 8.0
	draw_set_transform(jitter)
	draw_sun()
	draw_stars()
	draw_grid()
	draw_grid_shocks()
	draw_particles()
	draw_impacts()
	draw_bullets()
	draw_enemies()
	if running and should_draw_ship():
		draw_ship()
	draw_muzzle_flashes()
	if flash > 0.0:
		draw_rect(Rect2(-jitter, size), VisualColor.stroke(cyan, flash * 0.08))
	draw_set_transform(Vector2.ZERO)
	pass


func should_draw_ship() -> bool:
	return ship_recovery <= 0.0 or int(ship_recovery * 24.0) % 2 == 0


func draw_sun() -> void:
	var center := Vector2(size.x * 0.5, size.y * 0.345)
	var radius := minf(size.x, size.y) * 0.135
	draw_sun_glow(center, radius)
	# Thin anti-aliased strokes keep the disc circular and provide a much denser
	# hot-core gradient than a handful of flat polygons can produce.
	var step := 1.25
	var local_y := -radius
	while local_y <= radius:
		var half_width := sqrt(maxf(radius * radius - local_y * local_y, 0.0))
		var gradient := clampf((local_y + radius) / (radius * 2.0), 0.0, 1.0)
		var color := sun_gradient_color(gradient)
		var band_color := sun_band_color(gradient)
		if band_color.a > 0.0:
			color = color.lerp(band_color, band_color.a)
		draw_line(Vector2(center.x - half_width, center.y + local_y), Vector2(center.x + half_width, center.y + local_y), color, step + 0.75, true)
		local_y += step
	# Two fine rims add a bright photospheric edge without painting an opaque sky.
	draw_arc(center, radius, 0.0, TAU, 128, VisualColor.stroke(Color("fff7a1"), 0.72), 1.4, true)
	draw_arc(center, radius + 2.0, 0.0, TAU, 128, VisualColor.stroke(Color("ff5a2f"), 0.34), 2.2, true)
	pass


func sun_gradient_color(share: float) -> Color:
	var value := clampf(share, 0.0, 1.0)
	if value < 0.46:
		return Color("fffbd0").lerp(Color("fff51c"), value / 0.46)
	if value < 0.76:
		return Color("fff51c").lerp(Color("ff4b1f"), (value - 0.46) / 0.30)
	return Color("ff4b1f").lerp(Color("9d071b"), (value - 0.76) / 0.24)


func sun_band_color(share: float) -> Color:
	# Bands only occupy the lower half, grow toward the bottom, and remain inside
	# the circular silhouette because they are selected per scanline.
	var bands := [
		Vector3(0.51, 0.59, 0.90),
		Vector3(0.64, 0.70, 0.72),
		Vector3(0.75, 0.82, 0.86),
		Vector3(0.88, 0.95, 0.94),
	]
	for band: Vector3 in bands:
		if share >= band.x and share <= band.y:
			var edge := minf((share - band.x) / 0.018, (band.y - share) / 0.018)
			var alpha := clampf(edge, 0.0, 1.0) * band.z
			return Color(0.48, 0.005, 0.035, alpha)
	return Color.TRANSPARENT


func draw_sun_glow(center: Vector2, radius: float) -> void:
	# Warm bloom is strongest close to the limb and fades through orange/red. The
	# low alpha keeps the containing Control fully transparent outside the halo.
	for ring in range(24, 0, -1):
		var share := float(ring) / 24.0
		var glow_radius := radius * lerpf(1.015, 1.42, share)
		var glow_color := Color("ffb128").lerp(Color("ff174f"), share)
		var alpha := lerpf(0.075, 0.0015, pow(share, 0.62))
		draw_circle(center, glow_radius, VisualColor.stroke(glow_color, alpha), true, -1.0, true)
	for ring in range(8, 0, -1):
		var share := float(ring) / 8.0
		var glow_radius := radius * lerpf(1.003, 1.075, share)
		var alpha := lerpf(0.12, 0.012, share)
		draw_circle(center, glow_radius, VisualColor.stroke(Color("ff6a31"), alpha), true, -1.0, true)
	pass


func draw_stars() -> void:
	for star: Vector3 in stars:
		var spread := 0.42 + star.z * 0.68
		var point := Vector2(lerpf(size.x * 0.5, size.x * star.x, spread), lerpf(size.y * 0.5, size.y * star.y, spread))
		point.x -= ship_velocity.x * star.z * 0.018
		draw_circle(point, 0.7 + star.z * 1.6, VisualColor.stroke(Color.WHITE, 0.35 + star.z * 0.65))
	pass


func draw_grid() -> void:
	var horizon := size.y * 0.5
	var center_x := size.x * 0.5
	var accent := visual_theme_color()
	for lane in range(-GRID_LANES, GRID_LANES + 1):
		var share := float(lane) / float(GRID_LANES)
		draw_line(Vector2(center_x + share * size.x * 0.11, horizon), Vector2(center_x + share * size.x * 1.1, size.y), VisualColor.stroke(violet, 0.62), 1.0, true)
	var scroll := fmod(elapsed * 0.75, 1.0)
	for row in range(GRID_ROWS):
		var z := fmod((float(row) + scroll) / float(GRID_ROWS), 1.0)
		var y := horizon + pow(z, 2.2) * (size.y - horizon)
		draw_line(Vector2(0.0, y), Vector2(size.x, y), VisualColor.stroke(violet, 0.35 + z * 0.45), 1.0 + z, true)
	draw_line(Vector2(0.0, horizon), Vector2(size.x, horizon), accent, 2.0, true)
	pass


func draw_grid_shocks() -> void:
	for shock: Dictionary in grid_shocks:
		var progress := clampf(float(shock["age"]) / GRID_SHOCK_DURATION, 0.0, 1.0)
		var fade := 1.0 - progress
		var center: Vector2 = shock["position"]
		center.y = maxf(center.y, size.y * 0.5)
		var radius := lerpf(8.0, 150.0, 1.0 - pow(1.0 - progress, 3.0))
		var points := PackedVector2Array()
		for point_index in range(49):
			var angle := float(point_index) / 48.0 * TAU
			points.append(center + Vector2(cos(angle) * radius, sin(angle) * radius * 0.28))
		draw_polyline(points, VisualColor.stroke(shock["color"] as Color, fade * 0.65), maxf(1.0, 3.0 * fade), true)
	pass


func draw_ship() -> void:
	var control_color := visual_theme_color()
	for index in range(trail.size() - 1, 0, -1):
		var alpha := (1.0 - float(index) / float(trail.size())) * 0.24
		var tangent := trail[index - 1] - trail[index]
		var right_offset := Vector2(6.0, 0.0) if tangent.is_zero_approx() else tangent.normalized().orthogonal() * 6.0
		draw_line(trail[index] - right_offset, trail[index - 1] - right_offset, VisualColor.stroke(cyan, alpha), 2.8, true)
		draw_line(trail[index] + right_offset, trail[index - 1] + right_offset, VisualColor.stroke(magenta, alpha * 0.85), 2.8, true)
	var visual_position := ship_position + Vector2(0.0, recoil * 3.0)
	var tilt := ship_tilt
	var forward := Vector2(sin(tilt), -cos(tilt))
	var right := Vector2(-forward.y, forward.x)
	var points := PackedVector2Array([
		visual_position + forward * 26.0,
		visual_position + right * 19.0 - forward * 17.0,
		visual_position - forward * 9.0,
		visual_position - right * 19.0 - forward * 17.0,
	])
	draw_colored_polygon(points, Color(0.01, 0.0, 0.04, 0.92))
	draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), control_color, 2.2 + minf(float(combo), 4.0) * 0.18, true)
	var flame_boost := clampf(ship_velocity.length() / SHIP_MOVE_SPEED, 0.0, 1.0) * 8.0 + minf(float(combo), 5.0) * 1.2
	var flame_length := 17.0 + sin(elapsed * 31.0) * 4.0 + flame_boost
	for engine_side in [-1.0, 1.0]:
		var engine_position: Vector2 = visual_position + right * float(engine_side) * 7.0 - forward * 13.0
		var flame_direction: Vector2 = (-forward - Vector2(ship_velocity.x / SHIP_MOVE_SPEED, 0.0) * 0.22).normalized()
		draw_colored_polygon(PackedVector2Array([engine_position - right * 3.0, engine_position + flame_direction * flame_length, engine_position + right * 3.0]), VisualColor.stroke(magenta if engine_side > 0.0 else cyan, 0.9))
	pass


func visual_theme_color() -> Color:
	return VisualColor.appearance_color(ThemeColor.accent_theme_color())


func draw_muzzle_flashes() -> void:
	for muzzle: Dictionary in muzzle_flashes:
		var progress := clampf(float(muzzle["age"]) / MUZZLE_FLASH_DURATION, 0.0, 1.0)
		var fade := 1.0 - progress
		var position: Vector2 = muzzle["position"]
		var radius := lerpf(3.0, 11.0, progress)
		draw_circle(position, radius * 1.8, VisualColor.stroke(magenta, fade * 0.16), true, -1.0, true)
		draw_circle(position, radius, VisualColor.stroke(Color.WHITE, fade * 0.9), true, -1.0, true)
		draw_line(position - Vector2(radius * 1.8, 0.0), position + Vector2(radius * 1.8, 0.0), VisualColor.stroke(cyan, fade * 0.65), 1.4, true)
	pass


func draw_enemies() -> void:
	for enemy: Dictionary in enemies:
		var position := enemy_position(enemy)
		var depth := float(enemy["depth"])
		var color: Color = (enemy["color"] as Color).lerp(Color.WHITE, float(enemy.get("hit", 0.0)) * 0.7)
		var label := str(enemy["label"])
		var spawn_progress := clampf(float(enemy.get("spawn_age", 1.0)) / 0.25, 0.0, 1.0)
		var font_size := clampi(int(lerpf(float(Typography.label_small), float(Typography.headline_small), depth)), Typography.label_small, Typography.headline_small)
		var font := Fonts.code()
		var text_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var baseline := position + Vector2(-text_width * 0.5, float(font_size) * 0.35)
		if depth > 0.62:
			for echo_index in range(3, 0, -1):
				var echo_offset := Vector2(-float(enemy["drift"]) * 90.0 * float(echo_index), -float(echo_index) * 4.0)
				draw_string(font, baseline + echo_offset, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, VisualColor.stroke(color, (depth - 0.62) * 0.16 / float(echo_index)))
		if spawn_progress < 1.0:
			var split := (1.0 - spawn_progress) * 5.0
			draw_string(font, baseline - Vector2(split, 0.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, VisualColor.stroke(cyan, spawn_progress * 0.45))
			draw_string(font, baseline + Vector2(split, 0.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, VisualColor.stroke(magenta, spawn_progress * 0.45))
			var scan_width := maxf(6.0, text_width * spawn_progress)
			draw_line(position - Vector2(scan_width * 0.5, 0.0), position + Vector2(scan_width * 0.5, 0.0), VisualColor.stroke(Color.WHITE, 1.0 - spawn_progress), 1.4, true)
		# Soft repeated strokes make the transcript sentence read like a neon target.
		for glow in range(3, 0, -1):
			var offset := float(glow) * (0.7 + depth)
			var glow_color := VisualColor.stroke(color, 0.08 * float(4 - glow))
			draw_string(font, baseline + Vector2(offset, 0.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, glow_color)
			draw_string(font, baseline - Vector2(offset, 0.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, glow_color)
		draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, VisualColor.stroke(color, 0.92 * spawn_progress))
		draw_line(position + Vector2(-text_width * 0.52, float(font_size) * 0.62), position + Vector2(text_width * 0.52, float(font_size) * 0.62), VisualColor.stroke(color, 0.3 + depth * 0.45), 1.0 + depth, true)
		if str(enemy.get("id", "")) == target_enemy_id:
			draw_target_lock(position, text_width, float(font_size), depth)
	pass


func draw_target_lock(position: Vector2, text_width: float, text_height: float, depth: float) -> void:
	var pulse := 0.82 + sin(elapsed * 8.0) * 0.18
	var acquire := clampf(target_lock_age / 0.22, 0.0, 1.0)
	var half_width := (maxf(18.0, text_width * 0.62) + 5.0) * lerpf(1.65, 1.0, acquire)
	var half_height := (maxf(12.0, text_height * 0.7) + 4.0) * lerpf(1.65, 1.0, acquire)
	var corner := lerpf(5.0, 9.0, clampf(depth, 0.0, 1.0))
	var manual_fade := 0.35 if manual_control_active else 1.0
	var alignment := 1.0 - clampf(absf(ship_position.x - position.x) / 80.0, 0.0, 1.0)
	var lock_color := VisualColor.stroke(cyan.lerp(Color.WHITE, alignment * 0.7), 0.62 * pulse * acquire * manual_fade)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var anchor := position + Vector2(half_width * sx, half_height * sy)
			draw_line(anchor, anchor - Vector2(corner * sx, 0.0), lock_color, 1.4, true)
			draw_line(anchor, anchor - Vector2(0.0, corner * sy), lock_color, 1.4, true)
	pass


func draw_bullets() -> void:
	var accent := visual_theme_color()
	var core_color := accent.lightened(0.72) if ThemeColor.is_dark_theme() else accent.darkened(0.18)
	for bullet: Dictionary in bullets:
		var point := Vector2(float(bullet["x"]), float(bullet["y"]))
		var perspective_scale := bullet_perspective_scale(point.y)
		var visibility := bullet_visibility(point.y, float(bullet.get("age", 0.0)))
		visibility *= 1.0 + minf(float(combo), 5.0) * 0.06
		var head_radius := maxf(0.8, 2.4 * perspective_scale)
		draw_circle(point, head_radius * 2.2, VisualColor.stroke(accent, visibility * 0.18), true, -1.0, true)
		draw_circle(point, head_radius, VisualColor.stroke(core_color, visibility * 0.95), true, -1.0, true)
		for segment in range(4):
			var segment_share := 1.0 - float(segment) / 4.0
			var start_y := float(segment) * 6.0 * perspective_scale + head_radius
			var end_y := start_y + 4.2 * perspective_scale
			var tail_color := accent.lerp(core_color, float(segment) * 0.12)
			draw_line(point + Vector2(0.0, start_y), point + Vector2(0.0, end_y), VisualColor.stroke(tail_color, visibility * segment_share * 0.72), maxf(0.8, 2.2 * perspective_scale * segment_share), true)
	pass


func bullet_visibility(y: float, age: float) -> float:
	var horizon := size.y * 0.5
	var horizon_fade := clampf((y - horizon) / BULLET_HORIZON_FADE_DISTANCE, 0.0, 1.0)
	var muzzle_fade := clampf(age / 0.045, 0.0, 1.0)
	return horizon_fade * muzzle_fade


func bullet_perspective_scale(y: float) -> float:
	var horizon := size.y * 0.5
	var ship_y := size.y * SHIP_Y_SHARE
	if y >= horizon:
		return lerpf(0.34, 1.0, clampf((y - horizon) / maxf(ship_y - horizon, 1.0), 0.0, 1.0))
	return lerpf(0.16, 0.34, clampf(y / maxf(horizon, 1.0), 0.0, 1.0))


func draw_particles() -> void:
	for particle: Dictionary in particles:
		var color: Color = particle["color"]
		var life := float(particle["life"])
		var position: Vector2 = particle["position"]
		if bool(particle.get("streak", false)):
			var velocity: Vector2 = particle["velocity"]
			var tail := velocity.normalized() * minf(velocity.length() * 0.045, 18.0)
			draw_line(position, position - tail, VisualColor.stroke(color, life * 0.72), maxf(1.0, float(particle["size"]) * 0.7), true)
		draw_circle(position, float(particle["size"]), VisualColor.stroke(color, life))
	pass


func draw_impacts() -> void:
	for impact: Dictionary in impacts:
		var position: Vector2 = impact["position"]
		var color: Color = impact["color"]
		var seed := float(impact["seed"])
		var impact_scale := float(impact.get("scale", 1.0))
		var progress := clampf(float(impact["age"]) / IMPACT_DURATION, 0.0, 1.0)
		var fade := 1.0 - progress
		var eased := 1.0 - pow(1.0 - progress, 3.0)
		var plasma_radius := lerpf(4.0, 34.0, eased) * fade * impact_scale
		# Layered additive-looking discs form a white-hot ion core and cyan/magenta plasma shell.
		draw_circle(position, plasma_radius * 1.8, VisualColor.stroke(violet, fade * 0.08), true, -1.0, true)
		draw_circle(position, plasma_radius * 1.35, VisualColor.stroke(cyan, fade * 0.14), true, -1.0, true)
		draw_circle(position, plasma_radius, VisualColor.stroke(color, fade * 0.28), true, -1.0, true)
		var negative_core := clampf(1.0 - progress * 8.0, 0.0, 1.0)
		var core_color := Color(0.015, 0.0, 0.04).lerp(Color.WHITE, 1.0 - negative_core)
		draw_circle(position, plasma_radius * 0.52, VisualColor.stroke(core_color, fade * 0.92), true, -1.0, true)
		var arc_radius := lerpf(10.0, 58.0, eased) * impact_scale
		for arc_index in range(5):
			var arc := ion_arc_points(position, arc_radius, seed, arc_index, progress)
			draw_polyline(arc, VisualColor.stroke(cyan if arc_index % 2 == 0 else color, fade * 0.85), maxf(1.0, 2.6 * fade), true)
			draw_polyline(arc, VisualColor.stroke(Color.WHITE, fade * 0.45), maxf(0.7, 1.0 * fade), true)
		for ray_index in range(8):
			var angle := seed + float(ray_index) * TAU / 8.0
			var direction := Vector2.from_angle(angle)
			var ray_start := position + direction * plasma_radius * 0.45
			var ray_end := position + direction * arc_radius * lerpf(0.65, 1.15, abs(sin(seed + float(ray_index) * 2.31)))
			draw_line(ray_start, ray_end, VisualColor.stroke(cyan, fade * 0.38), maxf(0.8, 1.8 * fade), true)
	pass


func ion_arc_points(center: Vector2, radius: float, seed: float, arc_index: int, progress: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var start_angle := seed + float(arc_index) * TAU / 5.0 + progress * (0.7 if arc_index % 2 == 0 else -0.55)
	for point_index in range(9):
		var share := float(point_index) / 8.0
		var angle := start_angle + lerpf(-0.48, 0.48, share)
		var jitter := sin(seed * 3.17 + float(arc_index * 19 + point_index * 7)) * radius * 0.11
		points.append(center + Vector2.from_angle(angle) * (radius + jitter))
	return points
