class_name StellarFieldTest

## Contract checks for the STELLAR FIELD visual effect: registration, the act timeline the
## director runs, the run hooks that must reach it, and the bounded GPU budgets.

const EFFECT_SCRIPT := "res://agent/views/visuals/stellar_field/StellarField.gd"
const DIRECTOR_SCRIPT := "res://agent/views/visuals/stellar_field/StellarFieldDirector.gd"
const PARTICLE_SHADER := "res://agent/views/visuals/stellar_field/sf_particle.gdshader"
const SKY_SHADER := "res://agent/views/visuals/stellar_field/sf_backdrop.gdshader"
const LIGHT_SHADER := "res://agent/views/visuals/stellar_field/sf_light.gdshader"
const LENS_SHADER := "res://agent/views/visuals/stellar_field/sf_lens.gdshader"


static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.STELLAR_FIELD)
	assert(effect != null)
	assert(effect is StellarField)
	effect.free()
	pass


static func preview_registers_effect_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.gd")
	assert(source.contains("VisualControl.Type.STELLAR_FIELD"))
	pass


static func shaders_exist_test() -> void:
	assert(load(PARTICLE_SHADER) is Shader)
	assert(load(SKY_SHADER) is Shader)
	assert(load(LIGHT_SHADER) is Shader)
	assert(load(LENS_SHADER) is Shader)
	var effect := StellarField.new()
	assert(effect.particle_counts()["stars"] > 0)
	assert(effect.particle_counts()["gas"] > 0)
	# Every layer is a GPU particle field: no per-particle data may be uploaded each frame.
	for instance_count: int in [StellarField.STAR_COUNT_DESKTOP, StellarField.GAS_COUNT_DESKTOP, StellarField.MOTE_COUNT_DESKTOP]:
		assert(instance_count > 0 and instance_count <= 80000)
	effect.free()
	pass


static func birth_is_a_crane_descend_test() -> void:
	var director := StellarFieldDirector.new()
	director.begin_run()
	assert(director.act == StellarFieldDirector.Act.BIRTH)
	assert(director.flash > 0.5)
	assert(director.channel_distance.value > 5.0)
	assert(director.form_weights[StellarFieldDirector.Form.DUST] > 0.9)
	assert(director.form_target[StellarFieldDirector.Form.GALAXY] > 0.9)
	director.update(0.05)
	pass


static func interface_stays_visible_test() -> void:
	# The universe is light over the app, never a backdrop: every layer that paints the
	# universe only adds light. The lens is the one pass that replaces pixels, and it does so
	# only inside the disk around the horizon.
	for additive_shader_path: String in [SKY_SHADER, LIGHT_SHADER, PARTICLE_SHADER]:
		var source := FileAccess.get_file_as_string(additive_shader_path)
		assert(source.contains("render_mode blend_add"))
	var lens_source := FileAccess.get_file_as_string(LENS_SHADER)
	assert(lens_source.contains("hint_screen_texture"))
	assert(not lens_source.contains("render_mode blend_add"))
	assert(lens_source.contains("clamp(mask, 0.0, 1.0) * fade"))
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(not effect_source.contains("letterbox"))
	assert(effect_source.contains("func make_surface(node_name: String, base_material: ShaderMaterial) -> ColorRect:"))
	pass


static func autopilot_plays_the_acts_test() -> void:
	var director := StellarFieldDirector.new()
	director.begin_run()
	var seen: Dictionary[int, bool] = {}
	for step in range(900):
		director.update(0.05)
		seen[director.act] = true
		if director.act == StellarFieldDirector.Act.DETONATE:
			assert(director.blast > 0.0)
	assert(seen.has(StellarFieldDirector.Act.DRIFT))
	assert(seen.has(StellarFieldDirector.Act.SPIN))
	assert(seen.has(StellarFieldDirector.Act.COLLAPSE))
	assert(seen.has(StellarFieldDirector.Act.DETONATE))
	assert(seen.has(StellarFieldDirector.Act.REFORM))
	pass


## Runs the director past the birth so a tool lands in a free act.
static func settle_into_drift(director: StellarFieldDirector) -> void:
	for step in range(80):
		director.update(0.05)
	for step in range(30):
		director.update(0.05)
	pass


static func collapse_swallows_the_universe_test() -> void:
	var director := StellarFieldDirector.new()
	director.begin_run()
	settle_into_drift(director)
	assert(director.act == StellarFieldDirector.Act.DRIFT)
	director.on_tool_start("shell")
	assert(director.act == StellarFieldDirector.Act.COLLAPSE)
	for step in range(70):
		director.update(0.05)
	assert(director.collapse > 0.9)
	assert(director.hole_world_radius > 0.15)
	director.on_tool_end(false)
	assert(director.act == StellarFieldDirector.Act.DETONATE)
	assert(director.blast > 0.9)
	assert(director.shock_strength() > 0.0)
	for step in range(80):
		director.update(0.05)
	assert(director.blast < 0.5)
	assert(director.shock_strength() == 0.0)
	pass


static func fast_tools_still_get_a_full_collapse_test() -> void:
	# A tool that starts and ends inside one frame must not cut the collapse: the blast is owed
	# and fires once the collapse has had its minimum screen time.
	var director := StellarFieldDirector.new()
	director.begin_run()
	settle_into_drift(director)
	director.on_tool_start("shell")
	director.on_tool_end(false)
	assert(director.act == StellarFieldDirector.Act.COLLAPSE)
	assert(director.detonate_owed)
	for step in range(40):
		director.update(0.05)
	assert(director.act == StellarFieldDirector.Act.COLLAPSE)
	assert(director.collapse > 0.5)
	for step in range(30):
		director.update(0.05)
	assert(director.act == StellarFieldDirector.Act.DETONATE)
	assert(director.detonate_owed == false)
	pass


static func tool_burst_is_coalesced_not_dropped_test() -> void:
	var director := StellarFieldDirector.new()
	director.begin_run()
	settle_into_drift(director)
	# Three tools fire in a burst while the film is still free.
	for index in range(3):
		director.on_tool_start("shell")
		director.on_tool_end(false)
	assert(director.act == StellarFieldDirector.Act.COLLAPSE)
	var collapse_steps := 0
	var seen_blast := false
	for step in range(240):
		director.update(0.05)
		if director.act == StellarFieldDirector.Act.COLLAPSE:
			collapse_steps += 1
		elif director.act == StellarFieldDirector.Act.DETONATE:
			seen_blast = true
	assert(collapse_steps * 0.05 >= StellarFieldDirector.minimum_seconds(StellarFieldDirector.Act.COLLAPSE))
	assert(seen_blast)
	pass


static func morph_completes_before_the_next_act_test() -> void:
	var director := StellarFieldDirector.new()
	director.begin_run()
	director.enter_act(StellarFieldDirector.Act.REFORM)
	# A tool arrives while the universe is still morphing into the new form.
	director.on_tool_start("shell")
	var energy_at_switch := -1.0
	for step in range(300):
		director.update(0.05)
		if director.act != StellarFieldDirector.Act.REFORM:
			energy_at_switch = director.morph_energy
			break
	assert(energy_at_switch >= 0.0)
	assert(energy_at_switch < 0.12)
	pass


static func minimum_act_time_covers_the_morph_test() -> void:
	assert(StellarFieldDirector.minimum_seconds(StellarFieldDirector.Act.REFORM) >= 3.0)
	assert(StellarFieldDirector.minimum_seconds(StellarFieldDirector.Act.COLLAPSE) >= 3.0)
	assert(StellarFieldDirector.minimum_seconds(StellarFieldDirector.Act.DETONATE) >= 1.0)
	pass


static func finish_collapses_before_the_fade_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("await get_tree().create_timer(StellarFieldDirector.end_animation_seconds()).timeout"))
	var director := StellarFieldDirector.new()
	director.begin_run()
	director.finish("")
	assert(director.ending)
	assert(director.collapse_target == 1.0)
	assert(StellarFieldDirector.end_animation_seconds() > 1.0)
	pass


static func agent_events_reach_the_director_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("director.on_turn_start()"))
	assert(effect_source.contains("director.on_message_update(chunk.length()"))
	assert(effect_source.contains("director.on_tool_start(tool_name)"))
	assert(effect_source.contains("director.on_tool_end(agent_tool_result.is_error)"))
	assert(effect_source.contains("director.finish(error_message)"))
	assert(effect_source.contains("director.begin_run()"))
	pass


static func idle_stream_warms_the_field_test() -> void:
	var director := StellarFieldDirector.new()
	director.begin_run()
	var base := director.energy_target
	director.on_message_update(400, true)
	assert(director.energy_target > base)
	assert(director.idle_time == 0.0)
	# A long quiet spell lets the field cool back down.
	for step in range(400):
		director.update(0.05)
	assert(director.energy_target < base + 0.4)
	pass


static func camera_projection_matches_the_shader_test() -> void:
	var director := StellarFieldDirector.new()
	director.viewport = Vector2(1280.0, 720.0)
	director.shots_snap(StellarFieldDirector.Form.GALAXY)
	director.update_camera(0.0)
	var center := Vector2(640.0, 360.0)
	# The singularity sits at the world origin, so it projects near the frame centre.
	var hole := director.project_origin(center)
	assert(absf(hole.x - center.x) < 120.0)
	assert(absf(hole.y - center.y) < 120.0)
	assert(director.hole_radius_pixels() > 1.0)
	# The camera always looks at the origin from the front of the view plane.
	var to_origin := -director.cam_pos
	assert(to_origin.dot(director.cam_forward) > 0.0)
	pass
