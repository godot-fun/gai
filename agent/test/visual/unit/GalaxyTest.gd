class_name GalaxyTest

## Contract checks for the GALAXY visual effect: registration, the five source forms plus the
## fourteen extensions (including the brand mark and its word), the tool-call → form-change queue
## that keeps a fast agent from making the swarm jump, and the presentation the port deliberately
## drops (text, audio, letterbox).

const EFFECT_SCRIPT := "res://agent/views/visuals/galaxy/Galaxy.gd"
const UNIVERSE_SCRIPT := "res://agent/views/visuals/galaxy/GalaxyUniverse.gd"
const CAMERA_SCRIPT := "res://agent/views/visuals/galaxy/GalaxyCamera.gd"
const FORMS_SCRIPT := "res://agent/views/visuals/galaxy/GalaxyForms.gd"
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
	assert(GalaxyUniverse.FORM_COUNT == 19)
	var names := ["GALAXY", "BLACK_HOLE", "DNA", "NEBULA", "SINGULARITY", "PULSAR", "RINGS", "WORMHOLE", "SUPERNOVA", "GLOBULAR_CLUSTER", "COSMIC_WEB", "COMET", "GALAXY_MERGER", "STELLAR_STREAM", "HOURGLASS", "CORONA", "UMBRA", "GAI", "GAI_NAME"]
	for index in range(names.size()):
		assert(GalaxyUniverse.Form.keys()[index] == names[index])
	assert(GalaxyUniverse.BLACK_HOLE == 1)
	assert(GalaxyUniverse.Form.WORMHOLE == 7)
	assert(GalaxyUniverse.Form.COSMIC_WEB == 10)
	assert(GalaxyUniverse.Form.STELLAR_STREAM == 13)
	assert(GalaxyUniverse.Form.HOURGLASS == 14)
	assert(GalaxyUniverse.Form.UMBRA == 16)
	assert(GalaxyUniverse.Form.GAI == 17)
	assert(GalaxyUniverse.Form.GAI_NAME == 18)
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


static func shots_follow_the_source_test() -> void:
	assert(GalaxyCamera.SHOTS.size() == GalaxyUniverse.FORM_COUNT)
	# GALAXY: wide 3/4 hero with the subject pushed right of centre.
	var galaxy: Dictionary = GalaxyCamera.SHOTS[GalaxyUniverse.Form.GALAXY]
	assert(is_equal_approx(float(galaxy["fov"]), 44.0))
	assert(is_equal_approx(float(galaxy["shift_x"]), 0.16))
	# BLACK HOLE: long lens, near the disk plane, dead centre.
	var hole: Dictionary = GalaxyCamera.SHOTS[GalaxyUniverse.Form.BLACK_HOLE]
	assert(is_equal_approx(float(hole["fov"]), 30.0))
	assert(is_equal_approx(float(hole["shift_x"]), 0.0))
	# NEBULA: the wide-angle shot from inside the gas.
	assert(is_equal_approx(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.NEBULA]["fov"]), 58.0))
	# the extensions each get their own lens: a close beam-on view, a high ring-plane view,
	# and a wide lens straight down the wormhole's axis
	assert(is_equal_approx(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.PULSAR]["shift_x"]), -0.1))
	# the ring shot sits just above the ring plane: high enough to open the ellipse, low enough
	# that it does not flatten into a face-on disk
	assert(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.RINGS]["el"]) > 0.15)
	assert(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.RINGS]["el"]) < 0.6)
	assert(is_equal_approx(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.WORMHOLE]["az"]), 0.0))
	assert(is_equal_approx(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.WORMHOLE]["fov"]), 46.0))
	# the second extension: a 3/4 shell view, the tightest lens of the set on the cluster,
	# and the widest lens of the set on the web
	assert(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.SUPERNOVA]["az"]) != 0.0)
	assert(is_equal_approx(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.GLOBULAR_CLUSTER]["fov"]), 30.0))
	assert(is_equal_approx(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.COSMIC_WEB]["fov"]), 52.0))
	# the third extension: a near-plane comet view, the merger from above on the diagonal, and
	# the rolled wide shot that lets the stream cross the frame
	assert(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.COMET]["roll"]) > 0.0)
	assert(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.GALAXY_MERGER]["el"]) > 0.2)
	assert(float(GalaxyCamera.SHOTS[GalaxyUniverse.Form.STELLAR_STREAM]["roll"]) < 0.0)
	# every shot is complete: a missing key would divide into NaN at runtime
	for form in range(GalaxyUniverse.FORM_COUNT):
		for key: String in GalaxyCamera.KEYS:
			assert(GalaxyCamera.SHOTS[form].has(key))
		assert(float(GalaxyCamera.SHOTS[form]["dist"]) > 0.0)
		assert(float(GalaxyCamera.SHOTS[form]["fov"]) >= 20.0)
		assert(float(GalaxyCamera.SHOTS[form]["fov"]) <= 70.0)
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


static func a_tool_call_advances_one_form_test() -> void:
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
static func fast_tool_burst_never_jumps_test() -> void:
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


static func morph_duration_reads_quickly_test() -> void:
	# long enough to read as a transformation, short enough for one tool call to feel answered
	assert(GalaxyUniverse.MORPH_SECONDS >= 0.8)
	assert(GalaxyUniverse.MORPH_SECONDS <= 2.0)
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
	# The universe is light over the app, never a backdrop: every layer that paints matter
	# only adds light. The lens is the one pass that replaces pixels, and only around the hole.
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
	assert(effect.contains("gdf.events.theme_changed.connect(on_theme_changed)"))
	assert(effect.contains("static func uses_ink() -> bool:"))
	assert(effect.contains("ThemeColor.is_dark_theme()"))
	assert(effect.contains("particle_material.shader = particle_shader()"))
	assert(effect.contains("forms.apply_theme("))
	pass


## The port drops every piece of text the original drew (title, telemetry, hint, chapter cards,
## form labels, reticle) and the audio score, and it never letterboxes the frame.
static func no_text_no_audio_no_letterbox_test() -> void:
	for path: String in [EFFECT_SCRIPT, UNIVERSE_SCRIPT, CAMERA_SCRIPT, FORMS_SCRIPT]:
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


static func agent_events_drive_the_universe_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("universe.request_form_change()"))
	assert(effect_source.contains("universe.request_blast()"))
	assert(effect_source.contains("universe.rebirth()"))
	assert(effect_source.contains("universe.finish()"))
	pass


static func finish_collapses_before_the_fade_test() -> void:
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
