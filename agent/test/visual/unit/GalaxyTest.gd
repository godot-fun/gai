class_name GalaxyTest

## The live effect stays on the spiral galaxy. The manual form library
## retains its own projection, morph queue and blast tests.

const EFFECT_SCRIPT := "res://agent/views/visuals/galaxy/Galaxy.gd"
const UNIVERSE_SCRIPT := "res://agent/views/visuals/galaxy/GalaxyUniverse.gd"
const CAMERA_SCRIPT := "res://agent/views/visuals/galaxy/GalaxyCamera.gd"
const PARTICLE_SHADER := "res://agent/views/visuals/galaxy/galaxy_particle.gdshader"
const PARTICLE_INK_SHADER := "res://agent/views/visuals/galaxy/galaxy_particle_ink.gdshader"
const PARTICLE_BODY := "res://agent/views/visuals/galaxy/galaxy_particle_body.gdshaderinc"
const MOTE_SHADER := "res://agent/views/visuals/galaxy/galaxy_motes.gdshader"
const MOTE_INK_SHADER := "res://agent/views/visuals/galaxy/galaxy_motes_ink.gdshader"
const MOTE_BODY := "res://agent/views/visuals/galaxy/galaxy_motes_body.gdshaderinc"
const BACKDROP_SHADER := "res://agent/views/visuals/galaxy/galaxy_backdrop.gdshader"
const BACKDROP_INK_SHADER := "res://agent/views/visuals/galaxy/galaxy_backdrop_ink.gdshader"
const BACKDROP_BODY := "res://agent/views/visuals/galaxy/galaxy_backdrop_body.gdshaderinc"
const LIGHT_SHADER := "res://agent/views/visuals/galaxy/galaxy_light.gdshader"
const LIGHT_INK_SHADER := "res://agent/views/visuals/galaxy/galaxy_light_ink.gdshader"
const LENS_SHADER := "res://agent/views/visuals/galaxy/galaxy_lens.gdshader"

const STEP := 1.0 / 60.0


static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.GALAXY)
	assert(effect != null)
	assert(effect is Galaxy)
	effect.free()
	pass


static func preview_registers_effect_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.gd")
	assert(source.contains("VisualControl.Type.GALAXY"))
	var preview := preload("res://agent/test/visual/galaxy/GalaxyPreview.tscn").instantiate()
	assert(preview.get_node("Galaxy") is Galaxy)
	assert(preview.get_child_count() == 1)
	preview.free()
	pass


static func shaders_exist_test() -> void:
	for path: String in [PARTICLE_SHADER, PARTICLE_INK_SHADER, MOTE_SHADER, MOTE_INK_SHADER,
			BACKDROP_SHADER, BACKDROP_INK_SHADER, LIGHT_SHADER, LIGHT_INK_SHADER, LENS_SHADER]:
		assert(load(path) is Shader)
	var effect := Galaxy.new()
	assert(effect.star_count() > 0)
	assert(effect.star_count() <= 80000)
	assert(effect.mote_count() > 0)
	assert(effect.mote_count() < effect.star_count())
	effect.free()
	pass


## Every particle's position is generated on the GPU from its instance id: the CPU may never
## upload per-particle data. The shaders must therefore not sample a simulation texture.
static func particles_are_pure_gpu_test() -> void:
	var particle := FileAccess.get_file_as_string(PARTICLE_BODY)
	assert(particle.contains("uint id = uint(INSTANCE_ID) + 1u;"))
	assert(not particle.contains("sampler2D"))
	assert(FileAccess.get_file_as_string(UNIVERSE_SCRIPT).contains("static func smooth01("))
	pass


## The first five are the source forms in source order; form ids are shader ids, so the nine
## extensions may only be appended.
static func forms_match_the_source_test() -> void:
	var names := ["GALAXY", "BLACK_HOLE", "DNA", "NEBULA", "SINGULARITY", "PULSAR", "RINGS", "WORMHOLE", "SUPERNOVA", "GLOBULAR_CLUSTER", "COSMIC_WEB", "COMET", "GALAXY_MERGER", "STELLAR_STREAM", "HOURGLASS", "CORONA", "UMBRA", "GAI", "GAI_NAME"]
	for index in range(names.size()):
		assert(GalaxyUniverse.Form.keys()[index] == names[index])
	pass


## Every form is rendered by one function in the shape library, and the cycle visits all of them.
static func every_form_has_a_shape_and_a_slot_test() -> void:
	var shapes := FileAccess.get_file_as_string("res://agent/views/visuals/galaxy/galaxy_shapes.gdshaderinc")
	for name: String in ["galaxy_shape", "hole_shape", "dna_shape", "nebula_shape", "singularity_shape", "pulsar_shape", "rings_shape", "wormhole_shape", "supernova_shape", "cluster_shape", "web_shape", "comet_shape", "merger_shape", "stream_shape", "hourglass_shape", "corona_shape", "umbra_shape", "gai_shape", "gai_name_shape"]:
		assert(shapes.contains("Shape %s(" % name))
	# the curated cycle holds each form exactly once, so no form is skipped or repeated
	assert(GalaxyUniverse.FORM_ORDER.size() == GalaxyUniverse.FORM_COUNT)
	var seen := {}
	for form: int in GalaxyUniverse.FORM_ORDER:
		assert(form >= 0 and form < GalaxyUniverse.FORM_COUNT)
		assert(not seen.has(form))
		seen[form] = true
	for index in range(GalaxyUniverse.FORM_COUNT):
		assert(seen.has(index))
	pass


static func camera_projection_matches_the_shader_test() -> void:
	var camera := GalaxyCamera.new()
	var universe := GalaxyUniverse.new()
	camera.snap_shot(GalaxyUniverse.Form.GALAXY)
	camera.update(universe, STEP, 0.0, GalaxyCamera.fit_distance(16.0 / 9.0), Vector2.ZERO, false)
	var frame := Vector2(2560.0, 1440.0)
	assert(camera.focal(frame.y) > 100.0)
	# the off-axis lens shift moves the subject, never the perspective
	var center := camera.center(frame)
	assert(center.x > frame.x * 0.5)
	# the singularity is always in front of the camera
	assert(camera.origin_view_z() < 0.0)
	assert(camera.cam_forward.dot(-camera.cam_pos) > 0.0)
	assert(camera.hole_radius_normalized(frame.y) > 0.0)
	pass


## Probe the low point of the orbit at both pointer extremes. Crossing the
## inclined disk would suddenly remove the gas while the stars remain visible.
static func camera_remains_above_the_lit_plane_test() -> void:
	var normal := Vector3.UP.rotated(Vector3.RIGHT, 0.34)
	var universe := GalaxyUniverse.new()
	universe.wave_radius = (GalaxyUniverse.WAVE_START + GalaxyUniverse.WAVE_END) * 0.5
	for aspect: float in [0.54, 1.78]:
		var fit := GalaxyCamera.fit_distance(aspect)
		for pointer: Vector2 in [Vector2(-1.0, -1.0), Vector2(1.0, -1.0)]:
			var camera := GalaxyCamera.new()
			for second in range(120):
				camera.update(universe, 1.0, float(second), fit, pointer, aspect < 0.9)
				assert(camera.cam_pos.normalized().dot(normal) > 0.1)
				assert(camera.cam_forward.is_normalized())
				assert(absf(camera.cam_right.dot(camera.cam_up)) < 0.0001)
	pass


## The flight must work without tool calls and keep moving after arrival.
static func automatic_flight_through_the_arms_test() -> void:
	for aspect: float in [0.56, 1.78]:
		var camera := GalaxyCamera.new()
		var universe := GalaxyUniverse.new()
		universe.rebirth()
		var fit := GalaxyCamera.fit_distance(aspect)
		var normal := Vector3.UP.rotated(Vector3.RIGHT, GalaxyCamera.DISK_INCLINATION)
		var previous := 0.0
		for frame in range(900):
			universe.update(0.05)
			camera.update(universe, 0.05, universe.time, fit, Vector2(-1.0, -1.0), aspect < 0.9)
			if universe.flight_age <= GalaxyCamera.FLIGHT_START:
				assert(is_zero_approx(camera.immersion))
			assert(camera.immersion >= previous)
			assert(camera.immersion - previous < 0.006)
			previous = camera.immersion
			if universe.flight_age >= GalaxyCamera.FLIGHT_ARRIVAL:
				assert(is_equal_approx(camera.immersion, 1.0))
				assert(camera.distance < 2.2)
				assert(camera.view_fov > 60.0)
				assert(camera.flight_velocity.dot(camera.cam_forward) > 0.65)
				assert(camera.cam_pos.dot(normal) > 0.1)
				assert(camera.cam_forward.is_normalized())
				assert(absf(camera.cam_up.dot(camera.cam_right)) < 0.0001)
		universe.pull_back()
		for frame in range(55):
			universe.update(0.05)
			camera.update(universe, 0.05, universe.time, fit, Vector2.ZERO, aspect < 0.9)
			assert(camera.immersion <= previous)
			previous = camera.immersion
		assert(is_zero_approx(camera.immersion))
		assert(camera.distance > 6.0)
		universe.rebirth()
		camera.snap_shot(GalaxyUniverse.Form.GALAXY)
		assert(is_zero_approx(universe.flight_age))
		assert(camera.flight_position.is_zero_approx())
	pass


## Periodic wrapping must preserve the apparent position at every depth.
static func local_star_wrap_test() -> void:
	var camera := GalaxyCamera.new()
	var universe := GalaxyUniverse.new()
	universe.flight_age = 20.0
	var previous := Vector3(0.0, 0.0, 0.001)
	camera.flight_position = previous
	camera.update(universe, STEP, 0.0, GalaxyCamera.fit_distance(1.6), Vector2.ZERO, false)
	assert(camera.flight_position.z > 90.0)
	var next := previous + camera.flight_velocity * STEP
	for span: float in [3.0, 8.0, 24.0]:
		assert(next.posmod(span).distance_to(camera.flight_position.posmod(span)) < 0.00002)
	pass


## Check both sides of the route. A flyby must miss the lens, leave
## the nucleus visible and only change its star while both lights are out.
static func stellar_flyby_clearance_and_continuity_test() -> void:
	var camera := GalaxyCamera.new()
	var universe := GalaxyUniverse.new()
	for aspect: float in [0.55, 1.78, 2.4]:
		camera.snap_shot(GalaxyUniverse.Form.GALAXY)
		universe.reset()
		var fit := GalaxyCamera.fit_distance(aspect)
		var previous_light := 0.0
		var previous_cloud := 0.0
		var previous_heat := 0.0
		var passes := 0
		for frame in range(2500):
			universe.update(0.05)
			camera.update(universe, 0.05, universe.time, fit, Vector2.ZERO, aspect < 0.9)
			camera.frame_encounter(universe, aspect)
			assert(absf(camera.giant_light - previous_light) < 0.055)
			assert(absf(camera.nursery_light - previous_cloud) < 0.035)
			if not is_equal_approx(previous_heat, camera.giant_heat):
				assert(is_zero_approx(camera.giant_light) and is_zero_approx(camera.nursery_light))
			if camera.giant_light > 0.0:
				var offset := Vector2(camera.giant.x, camera.giant.y)
				assert(offset.length() > camera.giant.w * 2.0)
				assert(camera.giant.w > 0.0)
				if previous_light < 0.5 and camera.giant_light >= 0.5:
					passes += 1
			previous_light = camera.giant_light
			previous_cloud = camera.nursery_light
			previous_heat = camera.giant_heat
		assert(passes == 4)
	pass


static func encounter_framing_follows_aspect_test() -> void:
	var universe := GalaxyUniverse.new()
	var camera := GalaxyCamera.new()
	camera.immersion = 1.0
	universe.flight_age = GalaxyCamera.FIRST_ENCOUNTER - 2.0
	camera.frame_encounter(universe, 1.78)
	var wide := camera.giant
	assert(wide.x > absf(wide.y) and wide.z > 0.0)
	assert(is_zero_approx(camera.companion.w))
	camera.frame_encounter(universe, 0.56)
	assert(absf(camera.giant.y) > absf(camera.giant.x))
	assert(is_equal_approx(camera.giant.z, wide.z))
	universe.flight_age += GalaxyCamera.ENCOUNTER_INTERVAL
	camera.frame_encounter(universe, 1.78)
	assert(camera.giant.x < 0.0 and camera.giant_heat > 0.85)
	camera.snap_shot(GalaxyUniverse.Form.GALAXY)
	assert(camera.giant == Vector4.ZERO and camera.companion == Vector4.ZERO and camera.nursery == Vector4.ZERO)
	assert(is_zero_approx(camera.giant_light) and is_zero_approx(camera.nursery_light))
	pass


## Compare the stars' apparent angular radii at conjunction and after emergence.
static func binary_companion_emerges_from_behind_primary_test() -> void:
	var universe := GalaxyUniverse.new()
	var camera := GalaxyCamera.new()
	camera.immersion = 1.0
	for aspect: float in [0.55, 1.78]:
		for remaining: float in [5.0, 2.5]:
			universe.flight_age = GalaxyCamera.FIRST_ENCOUNTER + GalaxyCamera.ENCOUNTER_INTERVAL - remaining
			camera.frame_encounter(universe, aspect)
			var primary := Vector3(camera.giant.x, camera.giant.y, camera.giant.z)
			var secondary := Vector3(camera.companion.x, camera.companion.y, camera.companion.z)
			assert(camera.companion.w > 0.0 and secondary.z > primary.z)
			assert(primary.distance_to(secondary) > camera.giant.w + camera.companion.w)
			var angle := primary.angle_to(secondary)
			var a := asin(camera.giant.w / primary.length())
			var b := asin(camera.companion.w / secondary.length())
			if remaining > 4.0:
				assert(angle + b < a)
			else:
				assert(angle > a + b)
	pass


## Stopping mid-pass should never rewind a star or freeze a nearby cloud.
static func encounters_coast_out_of_view_test() -> void:
	for age: float in [18.5, 19.9, 27.5, 30.5]:
		var universe := GalaxyUniverse.new()
		var camera := GalaxyCamera.new()
		universe.flight_age = age
		camera.immersion = 1.0
		camera.frame_encounter(universe, 1.78)
		var last_giant := camera.giant.z
		var last_cloud := camera.nursery.z
		var last_weight := camera.giant_light + camera.nursery_light
		assert(last_weight > 0.0)
		universe.pull_back()
		for frame in range(100):
			universe.update(STEP)
			camera.frame_encounter(universe, 1.78)
			assert(camera.giant.z <= last_giant and camera.nursery.z <= last_cloud)
			assert(camera.giant_light + camera.nursery_light <= last_weight)
			last_giant = camera.giant.z
			last_cloud = camera.nursery.z
			last_weight = camera.giant_light + camera.nursery_light
		assert(is_zero_approx(last_weight))
	pass


static func cluster_shares_projection_and_only_draws_during_pass_test() -> void:
	var effect := Galaxy.new()
	effect.size = Vector2(1440.0, 900.0)
	effect.build_layers()
	effect.camera.immersion = 1.0
	effect.universe.flight_age = 16.0
	effect.push_uniforms()
	assert(effect.motes.multimesh.visible_instance_count == effect.mote_count())
	for layer: ShaderMaterial in [effect.particle_material, effect.mote_material, effect.backdrop_material]:
		assert(layer.get_shader_parameter("giant_body") == effect.camera.giant)
		assert(layer.get_shader_parameter("companion_body") == effect.camera.companion)
	assert(effect.camera.giant_light > 0.99)
	effect.universe.flight_age = 26.0
	effect.push_uniforms()
	var region := effect.camera.nursery
	assert(effect.camera.nursery_light > 0.99)
	assert(effect.motes.multimesh.visible_instance_count == -1)
	assert(effect.motes.multimesh.instance_count == effect.mote_count() + effect.cluster_count())
	assert(effect.backdrop_material.get_shader_parameter("nursery_center") == region)
	assert(effect.mote_material.get_shader_parameter("nursery_center") == region)
	effect.on_tool_execution_start(1, "a", "sample", {})
	effect.universe.update(STEP)
	effect.push_uniforms()
	assert(is_equal_approx(region.z - effect.camera.nursery.z, GalaxyCamera.CLUSTER_SPEED * STEP))
	effect.universe.rebirth()
	effect.push_uniforms()
	assert(effect.motes.multimesh.visible_instance_count == effect.mote_count())
	effect.free()
	pass


static func arm_wave_and_retreat_framing_test() -> void:
	var universe := GalaxyUniverse.new()
	var camera := GalaxyCamera.new()
	var fit := GalaxyCamera.fit_distance(1.6)
	camera.update(universe, 6.0, 5.0, fit, Vector2.ZERO, false)
	var initial := camera.distance
	universe.wave_radius = GalaxyUniverse.WAVE_START
	camera.update(universe, 6.0, 5.0, fit, Vector2.ZERO, false)
	assert(is_equal_approx(camera.distance, initial))
	universe.wave_radius = (GalaxyUniverse.WAVE_START + GalaxyUniverse.WAVE_END) * 0.5
	camera.update(universe, 6.0, 5.0, fit, Vector2.ZERO, false)
	assert(camera.distance < initial)
	universe.pull_back()
	settle(universe, GalaxyUniverse.END_SECONDS + STEP)
	camera.update(universe, 6.0, 5.0, fit, Vector2.ZERO, false)
	assert(camera.distance > initial)
	pass


static func spiral_gas_follows_the_swarm_test() -> void:
	var universe := GalaxyUniverse.new()
	universe.rebirth()
	assert(is_zero_approx(universe.disk_weight()))
	settle(universe, 3.0)
	assert(is_equal_approx(universe.disk_weight(), 1.0))
	universe.request_form_change()
	var previous := universe.disk_weight()
	for frame in range(int(GalaxyUniverse.MORPH_SECONDS / STEP) + 2):
		universe.update(STEP)
		var weight := universe.disk_weight()
		assert(weight <= previous and weight >= 0.0)
		previous = weight
	assert(is_zero_approx(previous))
	universe.set_form(GalaxyUniverse.Form.GALAXY)
	settle(universe, 2.0)
	assert(is_equal_approx(universe.disk_weight(), 1.0))
	universe.finish()
	settle(universe, 1.0)
	assert(is_zero_approx(universe.disk_weight()))
	pass


static func spiral_gas_survives_the_blast_frame_test() -> void:
	var universe := GalaxyUniverse.new()
	universe.request_blast()
	assert(is_equal_approx(universe.disk_weight(), 1.0))
	settle(universe, 0.7)
	assert(universe.disk_weight() < 0.5)
	settle(universe, 5.0)
	assert(universe.disk_weight() > 0.99)
	pass


static func manual_request_advances_one_form_test() -> void:
	var universe := GalaxyUniverse.new()
	universe.rebirth()
	settle(universe, 3.0)
	assert(universe.form_b == GalaxyUniverse.Form.GALAXY)
	for step in range(GalaxyUniverse.FORM_COUNT):
		var before := universe.form_b
		universe.request_form_change()
		settle(universe, GalaxyUniverse.MORPH_SECONDS + 0.4)
		assert(universe.form_b == GalaxyUniverse.next_form(before))
		assert(universe.morph >= 1.0)
	pass


## The whole point of the queue: a burst of tools must not restart a morph half-way. Every
## change has to wait for the swarm to land on the previous form.
static func manual_preview_queue_never_jumps_test() -> void:
	var universe := GalaxyUniverse.new()
	universe.rebirth()
	settle(universe, 3.0)
	var start := universe.form_b
	for index in range(3):
		universe.request_form_change()
	assert(universe.pending_forms == 3)
	var changes := 0
	var morph_at_change: Array[float] = []
	for step in range(600):
		var previous_form := universe.form_b
		var previous_morph := universe.morph
		universe.update(STEP)
		if universe.form_b != previous_form:
			changes += 1
			morph_at_change.append(previous_morph)
	assert(changes == 3)
	for previous_morph: float in morph_at_change:
		# a new morph may only start once the previous one has fully landed
		assert(previous_morph >= 0.99)
	var expected := start
	for index in range(3):
		expected = GalaxyUniverse.next_form(expected)
	assert(universe.form_b == expected)
	assert(universe.pending_forms == 0)
	pass


static func morph_is_continuous_test() -> void:
	var universe := GalaxyUniverse.new()
	universe.rebirth()
	settle(universe, 3.0)
	universe.request_form_change()
	var previous := 0.0
	for step in range(200):
		universe.update(STEP)
		assert(universe.morph >= previous)
		# one frame at 60 fps may not skip a noticeable part of the morph
		assert(universe.morph - previous <= 0.05)
		if universe.morph >= 1.0:
			break
		previous = universe.morph
	assert(universe.morph >= 1.0)
	pass


static func form_queue_is_bounded_test() -> void:
	var universe := GalaxyUniverse.new()
	for index in range(40):
		universe.request_form_change()
	assert(universe.pending_forms == GalaxyUniverse.MAX_QUEUED_FORMS)
	pass


static func blast_is_throttled_test() -> void:
	var universe := GalaxyUniverse.new()
	universe.rebirth()
	settle(universe, 3.0)
	universe.request_blast()
	assert(universe.blast > 0.0)
	var first_age := universe.blast_age
	universe.request_blast()
	# a second tool finishing in the same breath does not strobe the frame
	assert(universe.blast_age < first_age + 0.001)
	pass


static func interface_stays_readable_test() -> void:
	# The lens and bloom share a capture of the background stars before UI drawing.
	for additive_path: String in [BACKDROP_SHADER, PARTICLE_SHADER, MOTE_SHADER, LIGHT_SHADER]:
		assert(FileAccess.get_file_as_string(additive_path).contains("render_mode blend_add"))
	# The light-theme twins paint ink instead of light: `blend_mix`, so nothing is added to the
	# white page and nothing is washed out.
	for ink_path: String in [BACKDROP_INK_SHADER, PARTICLE_INK_SHADER, MOTE_INK_SHADER, LIGHT_INK_SHADER]:
		assert(FileAccess.get_file_as_string(ink_path).contains("render_mode blend_mix"))
	var lens := FileAccess.get_file_as_string(LENS_SHADER)
	assert(lens.contains("hint_screen_texture"))
	assert(not lens.contains("render_mode blend_add"))
	assert(lens.contains("clamp(mask, 0.0, 1.0) * fade"))
	pass


## Additive light adds nothing to white chat, so every additive layer has an `_ink` twin that
## compiles the same body with `blend_mix` and the `GALAXY_INK` define: the brightness the
## additive pass would have summed is spent as alpha over the ink palette.
static func light_theme_draws_ink_from_the_same_body_test() -> void:
	for pair: Array in [[PARTICLE_SHADER, PARTICLE_INK_SHADER, PARTICLE_BODY],
			[BACKDROP_SHADER, BACKDROP_INK_SHADER, BACKDROP_BODY],
			[MOTE_SHADER, MOTE_INK_SHADER, MOTE_BODY]]:
		var glow := FileAccess.get_file_as_string(pair[0])
		var ink := FileAccess.get_file_as_string(pair[1])
		var body_line := ""
		for line: String in glow.split("\n"):
			if line.contains("_body.gdshaderinc"):
				body_line = line
		assert(body_line != "", "%s includes no body" % pair[0])
		assert(ink.contains(body_line), "%s must share the body of %s" % [pair[1], pair[0]])
		assert(ink.contains("#define GALAXY_INK"))
		assert(FileAccess.get_file_as_string(pair[2]).contains("#ifdef GALAXY_INK"))
	var common := FileAccess.get_file_as_string("res://agent/views/visuals/galaxy/galaxy_common.gdshaderinc")
	assert(common.contains("vec3 galaxy_ink_tint("))
	assert(common.contains("float galaxy_ink_level("))
	# the light layer's ink pass keeps the structures that read as shapes (photon ring, shockwave,
	# streak) and drops the bloom: a bloom taken off a white frame only smears it grey
	var light_ink := FileAccess.get_file_as_string(LIGHT_INK_SHADER)
	assert(not light_ink.contains("hint_screen_texture"))
	assert(not light_ink.contains("textureLod"))
	assert(light_ink.contains("ring"))
	pass


## The effect has to follow the page: a single additive look is invisible on a white one.
static func effect_follows_the_theme_test() -> void:
	var effect := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect.contains("func on_theme_changed() -> void:"))
	assert(effect.contains("static func uses_ink() -> bool:"))
	assert(effect.contains("ThemeColor.is_dark_theme()"))
	assert(effect.contains("particle_material.shader = particle_shader()"))
	pass


## The port drops every piece of text the original drew (title, telemetry, hint, chapter cards,
## form labels, reticle) and the audio score, and it never letterboxes the frame.
static func no_text_no_audio_no_letterbox_test() -> void:
	for path: String in [EFFECT_SCRIPT, UNIVERSE_SCRIPT, CAMERA_SCRIPT]:
		var source := FileAccess.get_file_as_string(path)
		assert(not source.contains("draw_string"))
		assert(not source.contains("Label"))
		# the original letterboxed the frame and scored it; neither survives the port
		assert(not source.contains("uLetterbox"))
		assert(not source.contains("AudioStream"))
		assert(not source.contains("Audio."))
	for path: String in [PARTICLE_BODY, MOTE_BODY, BACKDROP_BODY, LIGHT_SHADER, LENS_SHADER]:
		var source := FileAccess.get_file_as_string(path)
		assert(not source.contains("font"))
		assert(not source.contains("draw_string"))
		assert(not source.contains("letterbox"))
	pass


static func agent_events_keep_the_galaxy_in_view_test() -> void:
	var effect := Galaxy.new()
	effect.on_agent_start(1)
	var universe := effect.universe
	settle(universe, 3.0)
	for index in range(40):
		effect.on_tool_execution_start(1, str(index), "sample", {})
		effect.on_tool_execution_end(1, str(index), "sample", null)
		universe.update(STEP)
		assert(universe.form_b == GalaxyUniverse.Form.GALAXY)
		assert(universe.pending_forms == 0)
		assert(is_zero_approx(universe.blast))
		assert(is_equal_approx(universe.disk_weight(), 1.0))
	assert(universe.wave_radius > GalaxyUniverse.WAVE_START)
	assert(universe.wave_radius < GalaxyUniverse.WAVE_END)
	effect.on_agent_end(1, "")
	settle(universe, GalaxyUniverse.END_SECONDS + STEP)
	assert(is_equal_approx(universe.retreat, 1.0))
	assert(is_zero_approx(universe.hole_strength()))
	assert(is_equal_approx(universe.disk_weight(), 1.0))
	effect.free()
	pass


static func tool_bursts_never_restart_a_light_wave_test() -> void:
	var universe := GalaxyUniverse.new()
	universe.light_arms()
	settle(universe, 1.25)
	var radius := universe.wave_radius
	for index in range(100):
		universe.light_arms()
	assert(universe.wave_pending)
	universe.update(STEP)
	assert(universe.wave_radius > radius)
	settle(universe, 3.0)
	assert(not universe.wave_pending)
	assert(universe.wave_radius < radius)
	settle(universe, 4.0)
	assert(is_equal_approx(universe.wave_radius, GalaxyUniverse.WAVE_END))
	pass


static func galaxy_has_only_render_layers_test() -> void:
	var visuals := VisualControl.new()
	var effect := SimulateAgent.prepare_effect(visuals, VisualControl.Type.GALAXY) as Galaxy
	effect.build_layers()
	assert(visuals.layer == VisualControl.BACKGROUND_LAYER)
	assert(effect.get_child_count() == 5)
	for child in effect.get_children():
		assert(child is ColorRect or child is MultiMeshInstance2D)
		assert(child.material is ShaderMaterial)
	visuals.free()
	pass


static func manual_collapse_test() -> void:
	assert(FileAccess.get_file_as_string(EFFECT_SCRIPT).contains("await get_tree().create_timer(GalaxyUniverse.end_animation_seconds()).timeout"))
	var universe := GalaxyUniverse.new()
	universe.finish()
	assert(universe.ending)
	assert(universe.collapse_target == 1.0)
	settle(universe, GalaxyUniverse.end_animation_seconds())
	assert(universe.collapse > 0.9)
	pass


## Runs the universe forward in fixed steps until [param seconds] have passed.
static func settle(universe: GalaxyUniverse, seconds: float) -> void:
	var steps := int(seconds / STEP)
	for step in range(steps):
		universe.update(STEP)
	pass
