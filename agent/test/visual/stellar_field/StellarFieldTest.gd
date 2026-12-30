extends RefCounted

## Exercise the timeline, projection and overlay lifecycle as well as the interface
## between [StellarFieldDirector] and the shaders.

## The particle layer is split into one body plus a dark (additive) and an ink (mix) wrapper, so the
## implementation is asserted once, in the body.
const PREVIEW_SCENE := preload("res://agent/test/visual/stellar_field/StellarFieldPreview.tscn")
const SHADER_PATH := "res://agent/views/visuals/stellar_field/sf_particle_body.gdshaderinc"


class MobileField extends StellarField:
	func uses_mobile_budget() -> bool:
		return true


func make_director() -> StellarFieldDirector:
	var director := StellarFieldDirector.new()
	director.viewport = Vector2(1280.0, 720.0)
	return director


## Every form needs a slot, a shot and a generator; a missing shot is a crash on morph_to().
func every_form_is_playable_test() -> void:
	assert(StellarFieldDirector.Form.size() == StellarFieldDirector.FORM_COUNT)
	for form in StellarFieldDirector.FORM_COUNT:
		assert(StellarFieldDirector.SHOTS.has(form), "form %d has no shot" % form)
		var weights := StellarFieldDirector.one_hot(form as StellarFieldDirector.Form)
		assert(weights.size() == StellarFieldDirector.FORM_COUNT)
		for index in StellarFieldDirector.FORM_COUNT:
			assert(is_equal_approx(weights[index], 1.0 if index == form else 0.0))
	pass


## Every destination appears once per cycle. The birth cloud is never a destination.
func autopilot_visits_every_destination_test() -> void:
	var seen := {}
	for form: int in StellarFieldDirector.FORM_ORDER:
		assert(form != StellarFieldDirector.Form.DUST, "DUST is the birth cloud, not a destination")
		assert(not seen.has(form), "form %d repeats in FORM_ORDER" % form)
		seen[form] = true
	assert(StellarFieldDirector.FORM_ORDER.size() == StellarFieldDirector.FORM_COUNT - 1)
	pass


## morph_next() walks FORM_ORDER in order and always leaves exactly one form at full weight.
func morph_next_walks_the_order_test() -> void:
	var director := make_director()
	for step in StellarFieldDirector.FORM_ORDER.size():
		director.morph_next()
		var expected: int = StellarFieldDirector.FORM_ORDER[(step + 1) % StellarFieldDirector.FORM_ORDER.size()]
		assert(is_equal_approx(director.form_target[expected], 1.0))
		var total := 0.0
		for index in StellarFieldDirector.FORM_COUNT:
			total += director.form_target[index]
		assert(is_equal_approx(total, 1.0))
	pass


## Check continuity even on the frame that changes the destination.
func weights_stay_normalised_through_a_run_test() -> void:
	var director := make_director()
	director.begin_run()
	var previous := director.form_weights.duplicate()
	var largest_step := 0.0
	for frame in 1800:
		director.update(1.0 / 60.0)
		var total := 0.0
		for index in StellarFieldDirector.FORM_COUNT:
			var weight := director.form_weights[index]
			assert(weight >= 0.0 and weight <= 1.0)
			largest_step = maxf(largest_step, absf(weight - previous[index]))
			total += weight
		assert(is_equal_approx(total, 1.0))
		previous = director.form_weights.duplicate()
	assert(largest_step > 0.0 and largest_step < 0.02)
	pass


## The singularity form is a hole of its own: the lens has to grow with its weight, otherwise the
## disk sits on a bright background with no shadow.
func singularity_form_grows_the_horizon_test() -> void:
	var director := make_director()
	director.ending = true
	director.morph_to(StellarFieldDirector.Form.SINGULARITY)
	for frame in 600:
		director.update(1.0 / 60.0)
	assert(director.form_weights[StellarFieldDirector.Form.SINGULARITY] > 0.99)
	assert(director.hole_world_radius > 0.13 + 0.09)
	pass


## A ring seen edge-on collapses into a line, and the singularity is already a disk: the ring's shot
## has to look down on the bands and differ from the disk's set-up.
func ring_shot_looks_down_on_the_bands_test() -> void:
	var shot: Dictionary = StellarFieldDirector.SHOTS[StellarFieldDirector.Form.RING]
	var disk: Dictionary = StellarFieldDirector.SHOTS[StellarFieldDirector.Form.SINGULARITY]
	assert(absf(shot["elevation"]) > 0.25)
	assert(absf(shot["elevation"] - disk["elevation"]) > 0.1)
	assert(absf(shot["roll"] - disk["roll"]) > 0.02)
	pass


## Asserted from source: shader code is not inspectable from a unit test, but the slot count is a
## two-sided contract, so a new form must be added to both the enum and the uniform.
func shader_slots_match_the_director_test() -> void:
	var source := FileAccess.get_file_as_string(SHADER_PATH)
	var declaration := "uniform float form_weights[%d]" % StellarFieldDirector.FORM_COUNT
	assert(source.contains(declaration))
	for body: String in ["sf_light_body.gdshaderinc", "sf_backdrop_body.gdshaderinc"]:
		assert(FileAccess.get_file_as_string(SHADER_PATH.get_base_dir().path_join(body)).contains(declaration))
	assert(not source.contains("form_weight_singularity"))
	for name: String in ["dust", "galaxy", "nebula", "helix", "singularity", "knot", "lattice", "ring", "logo", "emblem"]:
		assert(source.contains("vec3 sf_form_%s(" % name), "missing generator %s" % name)
		assert(source.contains("sf_form_%s(s, k)" % name) or source.contains("sf_form_%s(s)" % name),
			"%s is never blended into the cloud" % name)
	pass


## The lettering is laid out in XY and only sways around the up axis.
func brand_forms_face_the_camera_test() -> void:
	for form: int in [StellarFieldDirector.Form.LOGO, StellarFieldDirector.Form.EMBLEM]:
		var shot: Dictionary = StellarFieldDirector.SHOTS[form]
		assert(absf(shot["azimuth"]) < 0.05, "the mark is only legible head-on")
		assert(absf(shot["elevation"]) < 0.15)
	var source := FileAccess.get_file_as_string(SHADER_PATH)
	var rotation := source.find("p = sf_rot_y(p, spin)")
	assert(rotation >= 0 and rotation < source.find("mark += sf_form_logo(s, k)"))
	assert(rotation < source.find("mark += sf_form_emblem(s, k)"))
	assert(source.contains("max(form_weights[8], form_weights[9])"), "both brand slots drive the signboard")
	assert(source.contains("sf_form_logo(s, k)"))
	assert(source.contains("sf_form_emblem(s, k)"))
	pass


## Both particle themes compile the same body, so changing the page theme changes only the wrapper
## shader and cannot make the particle layers drift apart.
func particle_shader_variants_share_the_body_test() -> void:
	var glow: Shader = StellarField.PARTICLE_SHADER
	var ink: Shader = StellarField.PARTICLE_INK_SHADER
	assert(glow != ink, "the particle layer needs both theme variants")
	assert(ink.resource_path.ends_with("sf_particle_ink.gdshader"), ink.resource_path)
	var ink_source := FileAccess.get_file_as_string(ink.resource_path)
	assert(ink_source.contains("#define SF_INK"))
	assert(ink_source.contains("render_mode blend_mix"))
	var glow_source := FileAccess.get_file_as_string(glow.resource_path)
	assert(glow_source.contains("render_mode blend_add"))
	var body_line := ""
	for line: String in glow_source.split("\n"):
		if line.contains("_body.gdshaderinc"):
			body_line = line
	assert(body_line != "", "%s includes no body" % glow.resource_path)
	assert(ink_source.contains(body_line), "the ink wrapper must share the body")
	var effect := FileAccess.get_file_as_string("res://agent/views/visuals/stellar_field/StellarField.gd")
	assert(effect.contains("return PARTICLE_INK_SHADER if uses_ink() else PARTICLE_SHADER"))
	assert(effect.contains("material.shader = particle_shader()"))
	pass


## Theme changes replace shaders on the existing layers, preserving the director and multimeshes.
func effect_selects_theme_shader_variants_test() -> void:
	var effect := FileAccess.get_file_as_string("res://agent/views/visuals/stellar_field/StellarField.gd")
	for required: String in ["theme_changed", "ThemeColor", "is_dark_theme", "uses_ink", "particle_shader()", "sky_shader()", "light_shader()"]:
		assert(effect.contains(required), "%s must participate in theme selection" % required)
	assert(effect.contains("func on_theme_changed()"))
	assert(effect.contains("apply_theme()"))
	pass


## The ink palette lives beside the neon one in the shared include, so every layer inherits it.
func ink_palette_lives_in_the_shared_include_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/stellar_field/sf_common.gdshaderinc")
	assert(source.contains("#ifdef SF_INK"))
	assert(source.contains("vec3 sf_star_tint(float temperature, float heat) {"))
	assert(source.count("vec3 sf_star_tint(") == 2, "one neon palette, one ink palette")
	pass


func advance(director: StellarFieldDirector, seconds: float) -> void:
	for frame in roundi(seconds * 20.0):
		director.update(0.05)
	pass


func camera_spring_is_frame_rate_independent_test() -> void:
	var slow := StellarFieldDirector.Channel.new()
	var fast := StellarFieldDirector.Channel.new()
	for channel: StellarFieldDirector.Channel in [slow, fast]:
		channel.snap(5.5)
		channel.target = 2.8
		channel.kick(1.75)
	for frame in 20:
		slow.update(1.0 / 20.0)
		for substep in 6:
			fast.update(1.0 / 120.0)
		assert(is_equal_approx(slow.value, fast.value))
		assert(is_equal_approx(slow.velocity, fast.velocity))
	pass


func entire_cycle_settles_without_camera_drift_test() -> void:
	var director := make_director()
	director.begin_run()
	var seen := {}
	for step in 4400:
		director.update(0.05)
		assert(director.spin >= 0.0 and director.spin < TAU)
		assert(director.cam_forward.is_normalized() and director.cam_up.is_normalized() and director.cam_right.is_normalized())
		assert(absf(director.cam_forward.dot(director.cam_up)) < 0.00001)
		assert(director.cam_right.cross(director.cam_forward).is_equal_approx(director.cam_up))
		assert(director.shake.is_finite() and director.shake.length() < 7.0)
		if director.act == StellarFieldDirector.Act.DRIFT:
			assert(director.form_weights == director.form_target)
			assert(is_zero_approx(director.morph_energy))
			seen[director.form_weights.find(1.0)] = true
	for form: int in StellarFieldDirector.FORM_ORDER:
		assert(seen.has(form))
	pass


func tall_viewport_keeps_the_helix_upright_test() -> void:
	var director := make_director()
	director.morph_to(StellarFieldDirector.Form.HELIX)
	advance(director, 3.0)
	var landscape_roll := director.roll
	var zoom := director.focal(director.viewport.y) / director.viewport.y
	director.viewport = Vector2(480, 900)
	director.update(0.0)
	assert(absf(director.roll) < absf(landscape_roll) * 0.5)
	assert(director.focal(director.viewport.y) / director.viewport.y < zoom * 0.6)
	pass


func stream_wave_runs_to_completion_across_chunks_test() -> void:
	var director := make_director()
	assert(is_zero_approx(director.stream_pulse().z))
	director.on_message_update(8, true)
	advance(director, 0.25)
	var crest := director.stream_pulse()
	assert(crest.y < 0.2 and crest.z > 0.9)
	director.on_message_update(15, false)
	advance(director, 0.25)
	assert(director.stream_pulse().x > crest.x)
	assert(director.stream_pulse().y == crest.y)
	advance(director, StellarFieldDirector.PULSE_SECONDS)
	assert(is_zero_approx(director.stream_pulse().z))
	director.on_message_update(20, false)
	advance(director, 0.25)
	assert(director.stream_pulse().y > 0.8 and director.stream_pulse().z > 0.9)
	pass


func overlapping_calls_are_released_by_their_own_sessions_test() -> void:
	var effect := StellarField.new()
	effect.on_agent_start(1)
	var director := effect.director
	advance(director, 5.5)
	effect.on_tool_execution_start(1, "same", "read", {})
	effect.on_tool_execution_start(2, "same", "read", {})
	effect.on_tool_execution_start(2, "same", "read", {})
	assert(director.active_tools == 2)
	advance(director, 4.5)
	effect.on_session_detached(1)
	effect.on_tool_execution_end(1, "same", "read", AgentToolResult.ok(""))
	assert(director.active_tools == 1 and director.act == StellarFieldDirector.Act.COLLAPSE)
	effect.on_tool_execution_end(2, "same", "read", AgentToolResult.ok(""))
	assert(director.active_tools == 0 and director.act == StellarFieldDirector.Act.DETONATE)
	assert(effect.session_tools.is_empty())
	effect.free()
	pass


func tool_during_blast_waits_for_the_next_form_test() -> void:
	var director := make_director()
	director.enter_act(StellarFieldDirector.Act.DETONATE)
	director.on_tool_start("read")
	director.on_tool_end(false)
	advance(director, 1.0)
	assert(director.act == StellarFieldDirector.Act.DETONATE)
	advance(director, 3.0)
	assert(director.act == StellarFieldDirector.Act.REFORM)
	assert(director.form_weights[StellarFieldDirector.Form.KNOT] == 1.0)
	advance(director, 1.0)
	assert(director.act == StellarFieldDirector.Act.COLLAPSE)
	advance(director, 3.3)
	assert(director.act == StellarFieldDirector.Act.DETONATE)
	assert(not director.queued_collapse and not director.detonate_owed)
	pass


func horizon_does_not_return_after_the_singularity_test() -> void:
	var director := make_director()
	director.form_index = StellarFieldDirector.FORM_ORDER.size() - 1
	director.morph_to(StellarFieldDirector.Form.SINGULARITY)
	advance(director, 3.0)
	assert(director.horizon() > 0.99)
	director.enter_act(StellarFieldDirector.Act.COLLAPSE)
	advance(director, 3.5)
	director.enter_act(StellarFieldDirector.Act.DETONATE)
	var previous := director.hole_radius_pixels()
	for step in 80:
		director.update(0.05)
		if director.blast_age < StellarFieldDirector.RELEASE_SECONDS:
			assert(director.hole_radius_pixels() <= previous)
			previous = director.hole_radius_pixels()
		else:
			assert(is_zero_approx(director.horizon()))
	assert(director.form_weights[StellarFieldDirector.Form.GALAXY] == 1.0)
	pass


func ending_and_restart_reset_the_afterglow_test() -> void:
	var director := make_director()
	director.begin_run()
	director.on_tool_start("read")
	director.finish("")
	advance(director, 1.0)
	assert(director.horizon() > 0.95 and is_zero_approx(director.finale()))
	advance(director, StellarFieldDirector.END_SECONDS - 1.0)
	assert(is_equal_approx(director.finale(), 1.0))
	director.begin_run()
	assert(not director.ending and is_zero_approx(director.finale()))
	assert(is_zero_approx(director.horizon()) and is_zero_approx(director.shock_strength()))
	assert(director.active_tools == 0 and not director.queued_collapse)
	pass


func overlay_visibility_resize_and_theme_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := StellarField.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_process(false)
	assert(effect.field.transparent_bg and effect.field.gui_disable_input)
	assert(effect.field.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	advance(effect.director, 4.5)
	effect.push_uniforms()
	assert(effect.field.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(effect.trail_layer.visible)
	var stars := effect.star_layer.multimesh
	var age := effect.director.time
	var previous := ThemeColor.current_theme
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
	effect.on_theme_changed()
	var ink := StellarField.uses_ink()
	ThemeColor.current_theme = previous
	assert(effect.lens_material.get_shader_parameter("ink") == ink)
	for index in effect.particle_materials.size():
		var material := effect.particle_materials[index]
		assert(material.get_shader_parameter("layer") == index + 1)
		assert(material.shader == (StellarField.PARTICLE_INK_SHADER if ink else StellarField.PARTICLE_SHADER))
	effect.on_theme_changed()
	effect.size = Vector2(540, 960)
	assert(effect.director.viewport == effect.size)
	assert(effect.star_layer.multimesh == stars and effect.director.time == age)
	assert(effect.field.size.y > effect.field.size.x)
	assert(stars.custom_aabb.size == Vector3(effect.field.size.x, effect.field.size.y, 1.0))
	assert(effect.lens_material.get_shader_parameter("resolution") == Vector2(effect.field.size))
	effect.size = Vector2.ZERO
	assert(effect.field.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.size = Vector2(960, 540)
	assert(effect.field.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	effect.set_visual_visible(false, false)
	assert(effect.field.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.queue_free()
	await tree.process_frame
	pass


func pointer_response_scales_with_the_viewport_test() -> void:
	var effect := StellarField.new()
	var strengths := PackedFloat64Array()
	for fps: int in [20, 120]:
		effect.size = Vector2(1280, 720) * (1.0 if fps == 20 else 2.0)
		effect.on_agent_start(1)
		var delta := 1.0 / fps
		for step in range(fps + 1):
			effect.update_pointer(effect.size * Vector2(0.25 + step * delta * 0.45, 0.5), delta)
		strengths.append(effect.pointer_strength)
		assert(effect.pointer_strength > 0.5)
		for step in fps:
			effect.update_pointer(effect.pointer, delta)
		assert(effect.pointer_strength < 0.03)
	assert(is_equal_approx(strengths[0], strengths[1]))
	effect.free()
	pass


func press_preview_key(preview: Control, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	preview._unhandled_key_input(event)
	pass


func standalone_preview_controls_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var previous_theme := ThemeColor.current_theme
	var preview := PREVIEW_SCENE.instantiate() as Control
	tree.root.add_child.call_deferred(preview)
	await tree.process_frame
	preview.set_process(false)
	var effect := preview.get_node("StellarField") as StellarField
	var director := effect.director
	press_preview_key(preview, KEY_SPACE)
	var age := director.time
	preview._process(0.05)
	assert(is_equal_approx(director.time, age))
	press_preview_key(preview, KEY_PERIOD)
	assert(is_equal_approx(director.time, age + 1.0 / 60.0))
	for index in range(1, StellarFieldDirector.FORM_COUNT):
		press_preview_key(preview, (KEY_0 + index) as Key)
		assert(director.form_weights[index] == 1.0)
		assert(StellarFieldDirector.FORM_ORDER[director.form_index] == index)
		assert(director.aim_offset.is_zero_approx(), "held shots must skip the birth camera")
	press_preview_key(preview, KEY_T)
	assert(ThemeColor.current_theme != previous_theme)
	press_preview_key(preview, KEY_SPACE)
	press_preview_key(preview, KEY_S)
	age = director.time
	preview._process(0.04)
	assert(is_equal_approx(director.time, age + 0.01))
	press_preview_key(preview, KEY_S)
	press_preview_key(preview, KEY_B)
	assert(director.act == StellarFieldDirector.Act.COLLAPSE)
	for step in 70:
		preview._process(0.05)
	assert(director.act == StellarFieldDirector.Act.DETONATE)
	press_preview_key(preview, KEY_ENTER)
	assert(director.ending)
	press_preview_key(preview, KEY_R)
	assert(not director.ending and director.act == StellarFieldDirector.Act.BIRTH)
	preview.queue_free()
	await tree.process_frame
	assert(ThemeColor.current_theme == previous_theme)
	pass


func orbit_enters_the_disk_and_resets_test() -> void:
	var director := make_director()
	director.begin_run()
	advance(director, 0.95)
	assert(director.aim_offset.length() > 0.10)
	advance(director, 3.15)
	assert(director.aim_offset.is_zero_approx())
	var wide := director.cam_pos.length()
	director.enter_act(StellarFieldDirector.Act.COLLAPSE)
	advance(director, 3.4)
	assert(director.dive.value > 0.95 and director.cam_pos.length() < wide * 0.70)
	assert(director.hole_radius_pixels() > director.viewport.y * 0.12)
	director.begin_run()
	assert(is_zero_approx(director.dive.value) and is_zero_approx(director.dive.velocity))
	assert(director.aim_offset.is_zero_approx() and director.cam_pos.length() > 5.0)
	pass


func shell_hides_one_continuous_morph_test() -> void:
	var director := make_director()
	director.enter_act(StellarFieldDirector.Act.COLLAPSE)
	advance(director, 3.4)
	var from := director.form_weights.duplicate()
	var previous := director.cam_pos
	director.enter_act(StellarFieldDirector.Act.DETONATE)
	assert(director.form_weights == from)
	assert(director.form_index == 1 and director.form_target[StellarFieldDirector.Form.KNOT] == 1.0)
	var previous_radius := director.shock_radius()
	var elapsed := 0.0
	for step in 68:
		director.update(0.05)
		assert(director.morph_time >= elapsed and director.form_index == 1)
		assert(director.shock_radius() >= previous_radius)
		assert(previous.distance_to(director.cam_pos) < 0.34)
		elapsed = director.morph_time
		previous = director.cam_pos
		previous_radius = director.shock_radius()
	assert(director.act == StellarFieldDirector.Act.REFORM)
	assert(director.form_weights == director.form_target)
	assert(is_zero_approx(director.shock_strength()) and director.dive.value < 0.05)
	pass


func gas_budget_and_lifetime_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := MobileField.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_process(false)
	effect.size = Vector2(2560, 1600)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	assert(effect.field.size.x * effect.field.size.y <= StellarField.PIXEL_BUDGET_MOBILE * 1.005)
	assert(effect.volume.size.x * effect.volume.size.y <= StellarField.VOLUME_BUDGET_MOBILE * 1.005)
	assert(effect.volume_material.get_shader_parameter("steps") == StellarField.VOLUME_STEPS_MOBILE)
	assert(StellarField.VOLUME_STEPS_MOBILE < StellarField.VOLUME_STEPS_DESKTOP)
	assert(effect.volume_material.get_shader_parameter("noise_cube") == effect.light_material.get_shader_parameter("noise_cube"))
	assert(effect.volume.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	advance(effect.director, 4.5)
	effect.push_uniforms()
	assert(effect.volume.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(effect.volume_material.get_shader_parameter("amounts").x == 1.0)
	effect.hide()
	assert(effect.volume.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.show()
	assert(effect.volume.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	effect.director.enter_act(StellarFieldDirector.Act.COLLAPSE)
	advance(effect.director, 2.0)
	effect.push_uniforms()
	assert(not effect.volume_active and effect.volume.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.director.enter_act(StellarFieldDirector.Act.DETONATE)
	advance(effect.director, 0.5)
	effect.push_uniforms()
	assert(effect.volume_active and effect.volume_material.get_shader_parameter("amounts").z > 0.95)
	for material in effect.optics_materials:
		assert(is_equal_approx(material.get_shader_parameter("shock_radius"), effect.director.shock_radius()))
		assert(is_equal_approx(material.get_shader_parameter("shock_strength"), effect.director.shock_strength()))
	advance(effect.director, 3.0)
	effect.push_uniforms()
	assert(not effect.volume_active)
	assert(not effect.sky_material.get_shader_parameter("volume_active"))
	for material in effect.particle_materials:
		assert(not material.get_shader_parameter("volume_active"))
	effect.queue_free()
	await tree.process_frame
	pass


func end_mid_release_preserves_the_projected_radius_test() -> void:
	var director := make_director()
	director.enter_act(StellarFieldDirector.Act.COLLAPSE)
	advance(director, 3.4)
	director.enter_act(StellarFieldDirector.Act.DETONATE)
	director.update(StellarFieldDirector.RELEASE_SECONDS * 0.5)
	var radius := director.hole_radius_pixels()
	assert(radius > 1.0)
	director.finish("")
	assert(is_equal_approx(director.hole_radius_pixels(), radius))
	director.update(1.0 / 60.0)
	assert(absf(director.hole_radius_pixels() - radius) < 0.06 * radius)
	advance(director, 0.6)
	assert(director.hole_radius_pixels() > radius)
	pass


func planets_follow_the_ring_and_share_its_projection_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := StellarField.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_process(false)
	effect.size = Vector2(1280, 720)
	effect.set_visual_visible(true, false)
	var director := effect.director
	director.reset()
	director.enter_act(StellarFieldDirector.Act.DRIFT)
	director.morph_to(StellarFieldDirector.Form.RING)
	advance(director, 1.10)
	effect.push_uniforms()
	var trails := effect.trail_layer.material as ShaderMaterial
	assert(trails.get_shader_parameter("transfer") and not effect.planet_layer.visible)
	advance(director, 1.20)
	effect.push_uniforms()
	assert(effect.planet_layer.visible and not effect.volume_active)
	assert(effect.planet_layer.multimesh.instance_count == 2)
	assert(not trails.get_shader_parameter("transfer"))
	for parameter in ["center", "cam_pos", "cam_right", "cam_up", "focal", "time", "spin"]:
		assert(effect.planet_material.get_shader_parameter(parameter) == trails.get_shader_parameter(parameter))
	director.enter_act(StellarFieldDirector.Act.COLLAPSE)
	advance(director, 0.5)
	effect.push_uniforms()
	assert(not effect.planet_layer.visible)
	effect.queue_free()
	await tree.process_frame
	pass


func preview_tour_visits_each_form_before_fading_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var preview := PREVIEW_SCENE.instantiate() as Control
	tree.root.add_child.call_deferred(preview)
	await tree.process_frame
	preview.set_process(false)
	var effect := preview.get_node("StellarField") as StellarField
	var director := effect.director
	press_preview_key(preview, KEY_G)
	var visited: Array[int] = []
	for frame in 1120:
		preview.step_preview(0.05)
		if director.ending:
			break
		var form := director.form_weights.find(1.0)
		if form > 0 and not visited.has(form):
			visited.append(form)
	assert(director.ending and visited == StellarFieldDirector.FORM_ORDER)
	assert(director.active_tools == 0 and effect.session_tools.is_empty())
	for frame in 72:
		preview.step_preview(0.05)
	assert(not director.ending and director.act == StellarFieldDirector.Act.BIRTH)
	preview.queue_free()
	await tree.process_frame
	pass


## Compare the rendered nucleus with the same pixel covered by a narrow text stroke.
## UI draws after the star field in both palettes, even when the star saturates.
func rendered_nucleus_preserves_foreground_strokes_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(640, 360)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await tree.process_frame
	var visuals := VisualControl.new()
	view.add_child(visuals)
	var background := ColorRect.new()
	background.size = Vector2(view.size)
	visuals.add_child(background)
	var stroke := ColorRect.new()
	stroke.size = Vector2(3, 15)
	view.add_child(stroke)
	var field := SimulateAgent.prepare_effect(visuals, VisualControl.Type.STELLAR_FIELD) as StellarField
	field.set_process(false)
	field.director.reset()
	field.director.form_seed = 13.424
	field.director.enter_act(StellarFieldDirector.Act.DRIFT)
	var centre := Vector2i(((Vector2(0.5, 0.5) + field.director.screen_shift()) * background.size).floor())
	stroke.position = Vector2(centre) - Vector2(1, 7)

	var previous := ThemeColor.current_theme
	var weakest_contrast := 1.0
	var maximum_error := 0.0
	for theme in [ThemeColor.ThemeEnum.DARK, ThemeColor.ThemeEnum.LIGHT]:
		ThemeColor.current_theme = theme
		ThemeColor.refresh_derived_colors()
		field.on_theme_changed()
		background.color = Color.BLACK if ThemeColor.is_dark_theme() else Color.WHITE
		stroke.color = Color(0.76, 0.86, 0.91) if ThemeColor.is_dark_theme() else Color(0.12, 0.16, 0.24)
		stroke.visible = true
		field.set_visual_visible(false, false)
		await RenderingServer.frame_post_draw
		var original := view.get_texture().get_image().get_pixelv(centre)
		stroke.visible = false
		field.set_visual_visible(true, false)
		for frame in 3:
			await RenderingServer.frame_post_draw
		var star := view.get_texture().get_image().get_pixelv(centre)
		weakest_contrast = minf(weakest_contrast, absf(star.get_luminance() - background.color.get_luminance()))
		stroke.visible = true
		await RenderingServer.frame_post_draw
		var difference := original - view.get_texture().get_image().get_pixelv(centre)
		maximum_error = maxf(maximum_error, Vector3(difference.r, difference.g, difference.b).length())
	ThemeColor.current_theme = previous
	ThemeColor.refresh_derived_colors()
	view.queue_free()
	await tree.process_frame
	assert(weakest_contrast > 0.35, "the unmasked nucleus should be visible in both themes")
	assert(maximum_error < 0.012, "the foreground stroke must keep its original colour")
	pass
