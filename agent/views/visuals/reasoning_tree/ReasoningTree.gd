class_name ReasoningTree
extends VisualEffect

## Visualizes public run state. Reasoning text drives growth but is deliberately never rendered.

const MAX_TRUNK_SEGMENTS := 9
const MAX_BRANCHES := 12
const ANCHOR_MIN := 0.2
const ANCHOR_MAX := float(MAX_TRUNK_SEGMENTS) - 0.25
const CROWN_HEIGHT_RATIO := 0.13
const CROWN_WIDTH_RATIO := 0.12
const MAX_CROWN_RADIUS := 180.0
const CROWN_LEAF_COUNT := 7
const MIN_BRANCH_LENGTH := 170.0
const MAX_BRANCH_WIDTH_RATIO := 0.30
const BRANCH_LENGTH_PER_SEGMENT := 3.5
const BOTTOM_BRANCH_LENGTH_RATIO := 0.45
const BRANCH_LENGTH_EASE_POWER := 1.10
const MIN_COMPLETION_LENGTH := 64.0
const COMPLETION_PARTICLE_COUNT := 96
const TRUNK_ALPHA_MIN := 0.16
const TRUNK_ALPHA_MAX := 0.34
const BRANCH_ALPHA_RUNNING := 0.28
const BRANCH_ALPHA_SUCCESS := 0.34
const BRANCH_ALPHA_FAILED := 0.20
const COMPLETION_BRANCH_ALPHA := 0.34
const TRUNK_GROWTH_EASE_POWER := 1.25
const BRANCH_CURVE_SEGMENTS := 18
const BRANCH_CURVE_RATIO := 0.10
const TREE_PULSE_SPEED := 230.0
const TREE_PULSE_INTERVAL := 2.0
const LEAF_PULSE_RADIUS := 52.0
const LEAF_PAIR_SPREAD := 0.72

enum BranchState { RUNNING, SUCCESS, FAILED }

var trunk_growth: float = 0.0
var target_trunk_growth: float = 0.0
var crown_growth: float = 0.0
var target_crown_growth: float = 0.0
var turn_index: int = 0
var branch_sequence: int = 0
var branches: Array[Dictionary] = []
var active_tool_indices: Dictionary[String, int] = {}
var completion_particles: GPUParticles2D
var visual_time: float = 0.0
var pulse_travel_distances: Array[float] = []
var pulse_spawn_elapsed: float = 0.0
var fluid_background: ReasoningTreeFluidBackground


func _ready() -> void:
	super._ready()
	fluid_background = ReasoningTreeFluidBackground.new()
	fluid_background.name = "FluidBackground"
	fluid_background.z_index = -1
	fluid_background.show_behind_parent = true
	add_child(fluid_background)
	# VisualEffect starts hidden because standalone effects fade themselves. This background
	# inherits the tree's visibility instead and never owns a second fade lifecycle.
	fluid_background.visible = true
	build_completion_particles()
	pass


func fade_in_seconds() -> float:
	return 0.35


func fade_out_seconds() -> float:
	return 0.45


func on_agent_start(_session_id: int) -> void:
	if fluid_background != null:
		fluid_background.on_agent_start(_session_id)
	# Stay below the first turn tip so the trunk only grows forward once turns begin.
	target_trunk_growth = trunk_growth_for_turn(1) * 0.5
	queue_redraw()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	if fluid_background != null:
		fluid_background.on_agent_end(_session_id, error_message)
	if StringUtils.is_blank(error_message):
		target_crown_growth = 1.0
		play_completion_burst()
	queue_redraw()
	if is_inside_tree():
		await get_tree().create_timer(0.9).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	turn_index += 1
	# Map turns across the full trunk using the configured limit so late tools do not pile at the tip.
	target_trunk_growth = trunk_growth_for_turn(turn_index, AgentSetting.get_max_turns())
	queue_redraw()
	pass


func on_turn_end(_session_id: int) -> void:
	queue_redraw()
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if fluid_background != null:
		fluid_background.on_message_update(_session_id, chunk, stream_kind)
	if chunk.is_empty():
		return
	if stream_kind != OpenAiClient.STREAM_KIND_REASONING:
		target_crown_growth = minf(0.82, target_crown_growth + 0.035)
	queue_redraw()
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	queue_redraw()
	pass


func on_tool_execution_start(_session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if fluid_background != null:
		fluid_background.on_tool_execution_start(_session_id, tool_call_id, tool_name, _args)
	branches.append(make_branch(tool_call_id, tool_name, branch_sequence, trunk_growth))
	branch_sequence += 1
	active_tool_indices[tool_call_id] = branches.size() - 1
	# Start growing this branch as soon as the tool starts. The first turn's trunk target can be
	# below ANCHOR_MIN, which otherwise leaves the newly-created branch invisible until tool end.
	target_trunk_growth = maxf(target_trunk_growth, float(branches[-1]["anchor"]))
	queue_redraw()
	pass


func on_tool_execution_end(_session_id: int, tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	if fluid_background != null:
		fluid_background.on_tool_execution_end(_session_id, tool_call_id, tool_name, result)
	if not active_tool_indices.has(tool_call_id):
		return
	var index: int = active_tool_indices[tool_call_id]
	branches[index]["state"] = BranchState.FAILED if result.is_error else BranchState.SUCCESS
	branches[index]["label"] = ToolVisualDisplay.title_name(tool_name, I18n.t("agent.visuals.tool"))
	active_tool_indices.erase(tool_call_id)
	# The first turn can target a trunk growth below ANCHOR_MIN. Once the tool finishes, still
	# advance far enough to let this branch reach its elbow and grow the completion leaves/twig.
	target_trunk_growth = maxf(target_trunk_growth, float(branches[index]["anchor"]))
	queue_redraw()
	pass


func build_completion_particles() -> void:
	completion_particles = GPUParticles2D.new()
	completion_particles.name = "CompletionBurst"
	completion_particles.amount = COMPLETION_PARTICLE_COUNT
	completion_particles.lifetime = 1.45
	completion_particles.one_shot = true
	completion_particles.explosiveness = 0.96
	completion_particles.randomness = 0.42
	completion_particles.emitting = false
	completion_particles.texture = make_particle_texture()
	var particle_material := ParticleProcessMaterial.new()
	particle_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	particle_material.emission_sphere_radius = 7.0
	particle_material.direction = Vector3(0.0, -1.0, 0.0)
	particle_material.spread = 180.0
	particle_material.initial_velocity_min = 95.0
	particle_material.initial_velocity_max = 260.0
	particle_material.gravity = Vector3(0.0, 85.0, 0.0)
	particle_material.scale_min = 0.45
	particle_material.scale_max = 1.35
	particle_material.damping_min = 12.0
	particle_material.damping_max = 34.0
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.32, 0.72, 1.0])
	gradient.colors = PackedColorArray([
		Color(Colors.primary_text, 0.95),
		Color(ThemeColor.accent_theme_color(), 0.92),
		Color(Colors.success, 0.72),
		Color(Colors.success, 0.0),
	])
	var color_ramp := GradientTexture1D.new()
	color_ramp.gradient = gradient
	particle_material.color_ramp = color_ramp
	completion_particles.process_material = particle_material
	add_child(completion_particles)
	pass


func play_completion_burst() -> void:
	if completion_particles == null or not is_inside_tree():
		return
	var base := Vector2(size.x * 0.5, size.y - Margin.ma_8)
	var segment_height := get_segment_height()
	completion_particles.position = trunk_point(base, segment_height, crown_anchor_segment())
	completion_particles.restart()
	completion_particles.emitting = true
	pass


static func make_particle_texture() -> ImageTexture:
	const TEXTURE_SIZE := 16
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	var center := Vector2(TEXTURE_SIZE - 1, TEXTURE_SIZE - 1) * 0.5
	for y in range(TEXTURE_SIZE):
		for x in range(TEXTURE_SIZE):
			var distance := Vector2(x, y).distance_to(center) / (float(TEXTURE_SIZE) * 0.5)
			var alpha := pow(clampf(1.0 - distance, 0.0, 1.0), 1.8)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(image)


func _process(delta: float) -> void:
	# The trunk is a progress path. Tool events may arrive between turns, but they must never
	# pull the crown back down after it has started moving upward.
	target_trunk_growth = maxf(target_trunk_growth, trunk_growth)
	var changed := not is_equal_approx(trunk_growth, target_trunk_growth) or not is_equal_approx(crown_growth, target_crown_growth)
	if visible and trunk_growth > 0.0:
		visual_time += delta
		update_tree_pulses(delta)
		changed = true
	trunk_growth = maxf(trunk_growth, move_toward(trunk_growth, target_trunk_growth, delta * 2.3))
	crown_growth = move_toward(crown_growth, target_crown_growth, delta * 1.4)
	for branch: Dictionary in branches:
		if not can_branch_grow(trunk_growth, branch):
			continue
		var old_growth: float = branch["growth"]
		branch["growth"] = move_toward(old_growth, 1.0, delta * 2.8)
		changed = changed or old_growth != branch["growth"]
		if int(branch["state"]) != BranchState.RUNNING and is_equal_approx(float(branch["growth"]), 1.0):
			var old_completion_growth: float = branch["completion_growth"]
			branch["completion_growth"] = move_toward(old_completion_growth, 1.0, delta * 3.2)
			changed = changed or old_completion_growth != branch["completion_growth"]
	if changed:
		queue_redraw()
	pass


func _draw() -> void:
	if size.x < 120.0 or size.y < 120.0:
		return
	var base := Vector2(size.x * 0.5, size.y - Margin.ma_8)
	var segment_height := get_segment_height()
	var accent := contrast_color(ThemeColor.accent_theme_color())
	# Render branches below the trunk so their flat start caps disappear beneath the trunk stroke.
	# This produces a clean fork without a gap or a visible circular junction marker.
	for branch: Dictionary in branches:
		draw_branch(branch, base, segment_height)
	draw_trunk(base, segment_height, accent)
	draw_tree_pulses(base, segment_height, accent)
	draw_crown(base, segment_height, accent)
	pass


func draw_trunk(base: Vector2, segment_height: float, accent: Color) -> void:
	for index in range(mini(int(ceil(trunk_growth)), MAX_TRUNK_SEGMENTS)):
		var amount := clampf(trunk_growth - index, 0.0, 1.0)
		var from := trunk_point(base, segment_height, float(index))
		var to := from.lerp(trunk_point(base, segment_height, float(index + 1)), amount)
		draw_line(from, to, Color(accent, visual_alpha(lerpf(TRUNK_ALPHA_MIN, TRUNK_ALPHA_MAX, amount))), visual_stroke_width(3.0 + amount * 2.0), true)
	pass


func draw_branch(branch: Dictionary, base: Vector2, segment_height: float) -> void:
	var anchor_segment := float(branch["anchor"])
	var anchor := trunk_point(base, segment_height, anchor_segment)
	var direction: float = branch["direction"]
	var growth: float = branch["growth"]
	var branch_length := get_branch_length(segment_height, anchor_segment)
	var branch_vector := Vector2.from_angle(float(branch["angle"])) * branch_length
	var parent_control := branch_curve_control(anchor, anchor + branch_vector, branch_length)
	var parent_curve := quadratic_curve_points(anchor, parent_control, anchor + branch_vector, growth)
	var elbow := parent_curve[-1]
	var state: int = branch["state"]
	var accent := contrast_color(ThemeColor.accent_theme_color())
	var color := accent if state == BranchState.RUNNING else contrast_color(Colors.success if state == BranchState.SUCCESS else Colors.error)
	# The tool's parent branch keeps one identity color throughout execution. Completion state is
	# communicated by the child twig and its tip instead of repainting the whole branch.
	var parent_color := contrast_color(Colors.secondary_text) if state == BranchState.FAILED else accent
	var parent_alpha := BRANCH_ALPHA_FAILED if state == BranchState.FAILED else (BRANCH_ALPHA_SUCCESS if state == BranchState.SUCCESS else BRANCH_ALPHA_RUNNING)
	var pulse := running_pulse(visual_time, float(branch["animation_phase"])) if state == BranchState.RUNNING else 1.0
	var parent_width := visual_stroke_width((2.5 if state == BranchState.FAILED else 3.0) + (pulse - 1.0))
	if state == BranchState.RUNNING:
		draw_polyline(parent_curve, Color(parent_color, visual_alpha(parent_alpha * 0.22 * pulse)), visual_stroke_width(8.0 + pulse * 2.0), true)
	draw_polyline(parent_curve, Color(parent_color, visual_alpha(parent_alpha * pulse)), parent_width, true)
	if state == BranchState.RUNNING:
		if growth > 0.72:
			draw_branch_tip(elbow, direction, state, color, pulse)
			draw_branch_label(elbow, direction, String(branch["label"]), Color(color, clampf(0.72 + pulse * 0.22, 0.0, 1.0)))
		return
	var completion_growth: float = branch["completion_growth"]
	var completion_length := get_completion_length(branch_length)
	var completion_vector := get_completion_vector(branch, state, completion_length)
	var tip := elbow + completion_vector * completion_growth
	if state == BranchState.FAILED:
		draw_failed_twig(elbow, tip, completion_growth, color)
	else:
		var completion_control := branch_curve_control(elbow, elbow + completion_vector, completion_length * 0.45)
		var completion_curve := quadratic_curve_points(elbow, completion_control, elbow + completion_vector, completion_growth)
		draw_polyline(completion_curve, Color(color, visual_alpha(COMPLETION_BRANCH_ALPHA)), visual_stroke_width(3.0), true)
	if completion_growth > 0.72:
		if state == BranchState.SUCCESS:
			var leaf_glow := get_leaf_pulse_intensity(branch, segment_height, branch_length, completion_length)
			draw_success_leaves(tip, direction, branch, completion_growth, leaf_glow)
		else:
			draw_branch_tip(tip, direction, state, color)
		draw_branch_label(tip, direction, String(branch["label"]), color)
	pass


func draw_failed_twig(elbow: Vector2, tip: Vector2, completion_growth: float, color: Color) -> void:
	if completion_growth <= 0.0:
		return
	var axis := tip - elbow
	var perpendicular := axis.normalized().orthogonal() * 5.0
	var first_break := elbow.lerp(tip, 0.58)
	var second_break := elbow.lerp(tip, 0.70)
	var fracture := PackedVector2Array([elbow, first_break, first_break + perpendicular, second_break - perpendicular, second_break, tip])
	draw_polyline(fracture, Color(color, visual_alpha(BRANCH_ALPHA_FAILED)), visual_stroke_width(2.5), true)
	pass


func draw_branch_tip(tip: Vector2, direction: float, state: int, color: Color, pulse: float = 1.0) -> void:
	if state == BranchState.RUNNING:
		draw_circle(tip, 11.0 * pulse, Color(color, visual_alpha(0.06 * pulse)))
		draw_arc(tip, 8.0 * pulse, 0.0, TAU * 0.78, 18, Color(color, visual_alpha(0.72 + pulse * 0.20)), visual_stroke_width(2.0), true)
	else:
		draw_line(tip - Vector2(5.0, 5.0), tip + Vector2(5.0, 5.0), color, visual_stroke_width(2.0), true)
		draw_line(tip + Vector2(-5.0, 5.0), tip + Vector2(5.0, -5.0), color, visual_stroke_width(2.0), true)
	pass


func draw_success_leaves(tip: Vector2, direction: float, branch: Dictionary, completion_growth: float, pulse_glow: float) -> void:
	var growth := leaf_visual_growth(completion_growth)
	if growth <= 0.0:
		return
	var variant: int = branch["leaf_variant"]
	var phase: float = branch["animation_phase"]
	var sway := sin(visual_time * 1.35 + phase * TAU) * 0.075
	var accent := contrast_color(ThemeColor.accent_theme_color())
	var leaf_color := contrast_color(Colors.success).lerp(accent, 0.08 + float(variant) * 0.055)
	if pulse_glow > 0.0:
		draw_circle(tip, 18.0 + pulse_glow * 9.0, Color(leaf_color, visual_alpha(pulse_glow * 0.12)))
		draw_circle(tip, 9.0 + pulse_glow * 4.0, Color(leaf_color, visual_alpha(pulse_glow * 0.20)))
	var leaf_length := (17.0 + float(variant) * 2.5) * growth
	var leaf_width := (7.0 + float((variant + 1) % 3)) * growth
	var leaf_count: int = branch["leaf_count"]
	if leaf_count == 1:
		var leaf_angle := -PI * 0.5 + direction * 0.58 + sway
		draw_leaf(tip, leaf_angle, leaf_length, leaf_width, leaf_color, 0.72 + pulse_glow * 0.25)
	else:
		# Lift leaf clusters onto a short stem and fan them apart. Larger clusters use narrower
		# leaves so three- and four-leaf variants stay readable instead of merging into one shape.
		var stem_tip := tip + Vector2(0.0, -5.0 * growth)
		draw_line(tip, stem_tip, Color(leaf_color, visual_alpha(0.72)), visual_stroke_width(1.6), true)
		var cluster_width := leaf_width * lerpf(0.72, 0.58, float(leaf_count - 2))
		for leaf_index in range(leaf_count):
			var fan_angle := leaf_fan_angle(leaf_index, leaf_count)
			var leaf_sway := sway * (1.0 if leaf_index % 2 == 0 else -0.8)
			var length_scale := 0.84 + float((leaf_index + variant) % 3) * 0.055
			var variant_color := leaf_color.lerp(accent, float(leaf_index) * 0.035)
			draw_leaf(stem_tip, -PI * 0.5 + fan_angle + leaf_sway, leaf_length * length_scale, cluster_width,
				variant_color, 0.69 + pulse_glow * 0.26)
	pass


func draw_leaf(origin: Vector2, angle: float, length: float, width: float, color: Color, alpha: float) -> void:
	# A leaf starts at zero scale. Skip the degenerate opening frames because Godot cannot
	# triangulate a polygon whose vertices all collapse onto the same point.
	if length < 0.5 or width < 0.25:
		return
	var polygon := make_leaf_polygon(origin, angle, length, width)
	draw_colored_polygon(polygon, Color(color, clampf(alpha, 0.0, 1.0)))
	var outline := polygon.duplicate()
	outline.append(polygon[0])
	draw_polyline(outline, Color(color.lightened(0.22), visual_alpha(clampf(alpha + 0.08, 0.0, 1.0))), visual_stroke_width(1.2), true)
	var vein_end := origin + Vector2.from_angle(angle) * length * 0.82
	draw_line(origin, vein_end, Color(color.lightened(0.30), visual_alpha(clampf(alpha * 0.62, 0.0, 1.0))), visual_stroke_width(1.0), true)
	pass


func get_leaf_pulse_intensity(branch: Dictionary, segment_height: float, branch_length: float, completion_length: float) -> float:
	var leaf_distance := branch_anchor_segment(branch) * segment_height + branch_length + completion_length
	var closest_distance := INF
	for pulse_distance in pulse_travel_distances:
		closest_distance = minf(closest_distance, absf(pulse_distance - leaf_distance))
	return clampf(1.0 - closest_distance / LEAF_PULSE_RADIUS, 0.0, 1.0)


## Emit one wavefront from the root. Once it passes an anchor, the same wave spreads through
## that branch while the original continues climbing the trunk.
func draw_tree_pulses(base: Vector2, segment_height: float, color: Color) -> void:
	if trunk_growth <= 0.0:
		return
	var trunk_length := trunk_growth * segment_height
	for pulse_distance in pulse_travel_distances:
		draw_tree_pulse_at_distance(base, segment_height, color, pulse_distance, trunk_length)
	pass


func draw_tree_pulse_at_distance(base: Vector2, segment_height: float, color: Color, pulse_distance: float,
		trunk_length: float) -> void:
	if pulse_distance <= trunk_length:
		var trunk_segment := pulse_distance / segment_height
		draw_pulse_light(trunk_point(base, segment_height, trunk_segment), color)
	for branch: Dictionary in branches:
		var anchor_segment := branch_anchor_segment(branch)
		var distance_after_anchor := pulse_distance - anchor_segment * segment_height
		if distance_after_anchor < 0.0:
			continue
		var branch_length := get_branch_length(segment_height, anchor_segment)
		var completion_length := get_completion_length(branch_length)
		var anchor := trunk_point(base, segment_height, anchor_segment)
		var growth: float = branch["growth"]
		var branch_vector := Vector2.from_angle(float(branch["angle"])) * branch_length
		var parent_control := branch_curve_control(anchor, anchor + branch_vector, branch_length)
		if distance_after_anchor <= branch_length * growth:
			var parent_progress := distance_after_anchor / branch_length
			draw_pulse_light(quadratic_curve_point(anchor, parent_control, anchor + branch_vector, parent_progress), color)
			continue
		var completion_growth: float = branch["completion_growth"]
		if completion_growth <= 0.0:
			continue
		var completion_distance := distance_after_anchor - branch_length
		if completion_distance < 0.0 or completion_distance > completion_length * completion_growth:
			continue
		var elbow := anchor + branch_vector
		var state: int = branch["state"]
		var completion_vector := get_completion_vector(branch, state, completion_length)
		var completion_control := branch_curve_control(elbow, elbow + completion_vector, completion_length * 0.45)
		var completion_progress := completion_distance / completion_length
		var pulse_color := contrast_color(Colors.error if state == BranchState.FAILED else Colors.success)
		draw_pulse_light(quadratic_curve_point(elbow, completion_control, elbow + completion_vector, completion_progress), pulse_color)
	pass


func get_tree_pulse_path_length() -> float:
	var segment_height := get_segment_height()
	var longest_branch := get_branch_length(segment_height, ANCHOR_MAX)
	return trunk_growth * segment_height + longest_branch + get_completion_length(longest_branch)


func update_tree_pulses(delta: float) -> void:
	if pulse_travel_distances.is_empty():
		pulse_travel_distances.append(0.0)
	var travel_step := maxf(delta, 0.0) * TREE_PULSE_SPEED
	for index in range(pulse_travel_distances.size()):
		pulse_travel_distances[index] += travel_step
	var path_length := get_tree_pulse_path_length()
	for index in range(pulse_travel_distances.size() - 1, -1, -1):
		if pulse_travel_distances[index] > path_length:
			pulse_travel_distances.remove_at(index)
	pulse_spawn_elapsed += maxf(delta, 0.0)
	while pulse_spawn_elapsed >= TREE_PULSE_INTERVAL:
		pulse_spawn_elapsed -= TREE_PULSE_INTERVAL
		pulse_travel_distances.append(0.0)
	pass


func draw_pulse_light(point: Vector2, color: Color) -> void:
	draw_circle(point, 15.0, Color(color, visual_alpha(0.045)))
	draw_circle(point, 8.0, Color(color, visual_alpha(0.12)))
	draw_circle(point, 4.0, Color(color, visual_alpha(0.34)))
	draw_circle(point, 2.0, Color(color, 0.96))
	pass


func draw_branch_label(tip: Vector2, direction: float, label: String, color: Color) -> void:
	var font := Fonts.medium()
	var font_size := Typography.label_medium
	var text_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := tip + Vector2(12.0 if direction > 0.0 else -text_width - 12.0, 5.0)
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Colors.primary_text if ThemeColor.is_light_theme() else color)
	pass


func draw_crown(base: Vector2, segment_height: float, accent: Color) -> void:
	if crown_growth <= 0.0:
		return
	# Keep the crown attached to the current trunk tip while both grow into their final shape.
	var center := trunk_point(base, segment_height, crown_anchor_segment())
	var visual_growth := crown_visual_growth(crown_growth)
	var radius := get_crown_radius() * visual_growth
	if radius < 1.5:
		return
	var pulse_glow := get_crown_pulse_intensity(segment_height)
	var crown_color := contrast_color(Colors.success).lerp(accent, 0.18)
	if ThemeColor.is_light_theme():
		draw_circle(center, radius * 0.92, Color(crown_color, 0.08))
	if pulse_glow > 0.0:
		draw_circle(center, radius * 0.48 + pulse_glow * 14.0, Color(crown_color, visual_alpha(pulse_glow * 0.07)))
	# A compact seven-leaf terminal bud replaces the old bubble cloud. Outer leaves establish the
	# silhouette while alternating lengths keep the crown organic and readable at small sizes.
	for index in range(CROWN_LEAF_COUNT):
		var normalized := float(index) / float(CROWN_LEAF_COUNT - 1)
		var angle := lerpf(-PI * 0.88, -PI * 0.12, normalized)
		var sway := sin(visual_time * 0.72 + float(index) * 1.17) * 0.035
		var length_scale := 0.78 + float(index % 3) * 0.10
		var leaf_length := radius * 0.46 * length_scale
		var leaf_width := radius * (0.105 + float((index + 1) % 2) * 0.018)
		var stem_end := center + Vector2.from_angle(angle + sway) * radius * 0.13
		draw_line(center, stem_end, Color(crown_color, visual_alpha(0.38 + visual_growth * 0.28)), visual_stroke_width(1.5), true)
		var leaf_color := crown_color.lerp(accent, float(index % 3) * 0.055)
		draw_leaf(stem_end, angle + sway, leaf_length, leaf_width, leaf_color,
			0.48 + visual_growth * 0.32 + pulse_glow * 0.18)
	var core_radius := (3.0 + visual_growth * 4.0) * (1.0 + pulse_glow * 0.22)
	draw_circle(center, core_radius * 2.2, Color(accent, visual_alpha(0.07 + pulse_glow * 0.08)))
	draw_circle(center, core_radius, Color(accent, 0.72 + pulse_glow * 0.24))
	pass


func contrast_color(color: Color) -> Color:
	return ThemeColor.promote(color, Weights.w_3) if ThemeColor.is_light_theme() else color


func visual_alpha(alpha: float) -> float:
	return minf(alpha * 1.55, 1.0) if ThemeColor.is_light_theme() else alpha


func visual_stroke_width(width: float) -> float:
	return width + 0.8 if ThemeColor.is_light_theme() else width


func crown_anchor_segment() -> float:
	return clampf(trunk_growth, 0.0, float(MAX_TRUNK_SEGMENTS))


func get_crown_pulse_intensity(segment_height: float) -> float:
	var crown_distance := trunk_growth * segment_height
	var closest_distance := INF
	for pulse_distance in pulse_travel_distances:
		closest_distance = minf(closest_distance, absf(pulse_distance - crown_distance))
	return clampf(1.0 - closest_distance / LEAF_PULSE_RADIUS, 0.0, 1.0)


func trunk_point(base: Vector2, segment_height: float, segment: float) -> Vector2:
	# The trunk is rendered as straight lines between integer segment points. Interpolate those
	# same endpoints so fractional branch anchors sit exactly on the visible trunk.
	var lower_segment := floorf(segment)
	var segment_fraction := segment - lower_segment
	var lower_sway := sin(lower_segment * 1.35)
	var upper_sway := sin((lower_segment + 1.0) * 1.35)
	var sway := lerpf(lower_sway, upper_sway, segment_fraction) * minf(28.0, size.x * 0.022)
	return base + Vector2(sway, -segment * segment_height)


func get_crown_radius() -> float:
	return minf(minf(size.x * CROWN_WIDTH_RATIO, size.y * CROWN_HEIGHT_RATIO), MAX_CROWN_RADIUS)


func get_segment_height() -> float:
	var base_y := size.y - Margin.ma_8
	var crown_center_y := Margin.ma_8 + get_crown_radius()
	return maxf(12.0, (base_y - crown_center_y) / float(MAX_TRUNK_SEGMENTS))


func get_branch_length(segment_height: float, anchor_segment: float) -> float:
	var longest_length := minf(size.x * MAX_BRANCH_WIDTH_RATIO, maxf(MIN_BRANCH_LENGTH, segment_height * BRANCH_LENGTH_PER_SEGMENT))
	var height_ratio := clampf(anchor_segment / ANCHOR_MAX, 0.0, 1.0)
	var length_ratio := lerpf(BOTTOM_BRANCH_LENGTH_RATIO, 1.0, pow(height_ratio, BRANCH_LENGTH_EASE_POWER))
	return maxf(MIN_BRANCH_LENGTH, longest_length * length_ratio)


static func get_completion_length(branch_length: float) -> float:
	return maxf(MIN_COMPLETION_LENGTH, branch_length * 0.38)


## Keep the first blooms compact, then let them open progressively toward full size.
static func crown_visual_growth(growth: float) -> float:
	var normalized_growth := clampf(growth, 0.0, 1.0)
	return normalized_growth * normalized_growth


static func make_branch(tool_call_id: String, tool_name: String, branch_index: int, growth: float) -> Dictionary:
	var direction := -1.0 if branch_index % 2 == 0 else 1.0
	return {
		"id": tool_call_id,
		"label": ToolVisualDisplay.title_name(tool_name, I18n.t("agent.visuals.tool")),
		"state": BranchState.RUNNING,
		"anchor": clampf(growth, ANCHOR_MIN, ANCHOR_MAX),
		"direction": direction,
		"angle": branch_angle(branch_index),
		"completion_angle": completion_angle(branch_index),
		"animation_phase": fmod(float(branch_index) * 0.37, 1.0),
		"leaf_variant": absi(tool_name.hash()) % 3,
		"leaf_count": 1 + absi((tool_call_id + ":" + str(branch_index)).hash()) % 3,
		"growth": 0.0,
		"completion_growth": 0.0,
	}


static func branch_curve_control(from: Vector2, to: Vector2, curve_length: float) -> Vector2:
	return from.lerp(to, 0.5) + Vector2(0.0, -curve_length * BRANCH_CURVE_RATIO)


static func quadratic_curve_points(from: Vector2, control: Vector2, to: Vector2, progress: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var visible_progress := clampf(progress, 0.0, 1.0)
	for index in range(BRANCH_CURVE_SEGMENTS + 1):
		var t := visible_progress * float(index) / float(BRANCH_CURVE_SEGMENTS)
		var inverse := 1.0 - t
		points.append(inverse * inverse * from + 2.0 * inverse * t * control + t * t * to)
	return points


static func quadratic_curve_point(from: Vector2, control: Vector2, to: Vector2, progress: float) -> Vector2:
	var t := clampf(progress, 0.0, 1.0)
	var inverse := 1.0 - t
	return inverse * inverse * from + 2.0 * inverse * t * control + t * t * to


static func leaf_visual_growth(completion_growth: float) -> float:
	var growth := clampf((completion_growth - 0.58) / 0.42, 0.0, 1.0)
	return 1.0 - pow(1.0 - growth, 3.0)


static func make_leaf_polygon(origin: Vector2, angle: float, length: float, width: float) -> PackedVector2Array:
	var forward := Vector2.from_angle(angle)
	var normal := forward.orthogonal()
	var points := PackedVector2Array()
	const STEPS := 6
	for index in range(STEPS + 1):
		var t := float(index) / float(STEPS)
		points.append(origin + forward * length * t + normal * sin(t * PI) * width)
	for index in range(STEPS, -1, -1):
		var t := float(index) / float(STEPS)
		points.append(origin + forward * length * t - normal * sin(t * PI) * width)
	return points


static func leaf_fan_angle(leaf_index: int, leaf_count: int) -> float:
	if leaf_count <= 1:
		return 0.0
	var half_span := LEAF_PAIR_SPREAD + float(leaf_count - 2) * 0.17
	return lerpf(-half_span, half_span, float(leaf_index) / float(leaf_count - 1))


static func running_pulse(time: float, phase: float) -> float:
	return 0.92 + sin((time + phase) * TAU * 0.75) * 0.08


## Grow more of the trunk in early turns, then ease gently toward the crown.
static func trunk_growth_for_turn(turn: int, max_turns: int = AgentSetting.DEFAULT_MAX_TURNS) -> float:
	var turn_progress := clampf(float(turn) / float(max_turns), 0.0, 1.0)
	var eased_progress := 1.0 - pow(1.0 - turn_progress, TRUNK_GROWTH_EASE_POWER)
	return eased_progress * float(MAX_TRUNK_SEGMENTS)


## Alternate sides while raising every later branch tip above the previous one.
static func branch_angle(branch_index: int) -> float:
	var elevation_degrees := branch_elevation_degrees(branch_index)
	return deg_to_rad(180.0 + elevation_degrees) if branch_index % 2 == 0 else deg_to_rad(-elevation_degrees)


## Tool completion grows as a connected child branch with its own visible bend.
static func completion_angle(branch_index: int) -> float:
	var parent_angle := branch_angle(branch_index)
	# Bend farther upward, not back toward the horizontal. This keeps completed branch tips in
	# the same bottom-to-top order as their parent tips.
	var direction := 1.0 if branch_index % 2 == 0 else -1.0
	var bend_degrees := 8.0
	return parent_angle + deg_to_rad(direction * bend_degrees)


## Start nearly horizontal and rise slowly so large tool runs fan out instead of clustering upright.
static func branch_elevation_degrees(branch_index: int) -> float:
	return 10.0 + 52.0 * (1.0 - pow(0.94, branch_index))


static func branch_anchor_segment(branch: Dictionary) -> float:
	return float(branch["anchor"])


static func can_branch_grow(current_trunk_growth: float, branch: Dictionary) -> bool:
	return current_trunk_growth + 0.001 >= branch_anchor_segment(branch)


## Failed completion growth bends down under its own weight while preserving its full length.
static func get_completion_vector(branch: Dictionary, state: int, length: float) -> Vector2:
	var vector := Vector2.from_angle(float(branch["completion_angle"])) * length
	if state != BranchState.FAILED:
		return vector
	vector.y = maxf(absf(vector.y) * 0.35, length * 0.18)
	return vector.normalized() * length
