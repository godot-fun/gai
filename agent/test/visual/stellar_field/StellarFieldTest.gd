extends RefCounted

## [StellarFieldDirector] is pure state, so the form pipeline is testable without a single draw
## call. These cover the contract between the director and sf_particle.gdshader: slot order,
## one-hot morphs, normalised weights and the shots every form needs.

const SHADER_PATH := "res://agent/ui/visuals/stellar_field/sf_particle.gdshader"


func make_director() -> StellarFieldDirector:
	var director := StellarFieldDirector.new()
	director.viewport = Vector2(1280.0, 720.0)
	return director


## Every form needs a slot, a shot and a generator; a missing shot is a crash on morph_to().
func every_form_is_playable_test() -> void:
	for form in StellarFieldDirector.FORM_COUNT:
		assert(StellarFieldDirector.SHOTS.has(form), "form %d has no shot" % form)
		var weights := StellarFieldDirector.one_hot(form as StellarFieldDirector.Form)
		assert(weights.size() == StellarFieldDirector.FORM_COUNT)
		for index in StellarFieldDirector.FORM_COUNT:
			assert(is_equal_approx(weights[index], 1.0 if index == form else 0.0))
	pass


## The autopilot only ever lands on the seven destinations, each once per cycle, never on DUST.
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


## The shader blends whatever the director pushes, so the weights have to stay a normalised
## one-hot blend and move in small steps: a jump is what would read as a flicker, not a morph.
func weights_stay_normalised_through_a_run_test() -> void:
	var director := make_director()
	director.begin_run()
	var previous := director.form_weights.duplicate()
	var largest_step := 0.0
	for frame in 900:
		director.update(1.0 / 60.0)
		var previous_target := director.form_target.duplicate()
		for change in StellarFieldDirector.FORM_COUNT:
			assert(director.form_weights[change] >= -0.001 and director.form_weights[change] <= 1.001)
		# Collapse and detonation are the acts that move the cloud, not the weights; the blend is
		# only allowed to jump when the target itself changed.
		if director.form_target == previous_target:
			for change in StellarFieldDirector.FORM_COUNT:
				largest_step = maxf(largest_step, absf(director.form_weights[change] - previous[change]))
		var total := 0.0
		for change in StellarFieldDirector.FORM_COUNT:
			total += director.form_weights[change]
		assert(is_equal_approx(total, 1.0))
		previous = director.form_weights.duplicate()
	assert(largest_step < 0.25)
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
	assert(source.contains("uniform float form_weights[%d]" % StellarFieldDirector.FORM_COUNT))
	assert(not source.contains("form_weight_singularity"))
	for name: String in ["dust", "galaxy", "nebula", "helix", "singularity", "knot", "lattice", "ring", "logo", "emblem"]:
		assert(source.contains("vec3 sf_form_%s(" % name), "missing generator %s" % name)
		assert(source.contains("sf_form_%s(s, k)" % name) or source.contains("sf_form_%s(s)" % name),
			"%s is never blended into the cloud" % name)
	pass


## The brand forms have to stay readable. Their shots must be frontal (the letters are built in the
## XY plane) and the shader has to cancel the differential spin for both, or the letters turn
## edge-on within seconds. Asserted from source for the rotation half: shader code is not
## inspectable from a unit test.
func brand_forms_face_the_camera_test() -> void:
	for form: int in [StellarFieldDirector.Form.LOGO, StellarFieldDirector.Form.EMBLEM]:
		var shot: Dictionary = StellarFieldDirector.SHOTS[form]
		assert(absf(shot["azimuth"]) < 0.05, "the mark is only legible head-on")
		assert(absf(shot["elevation"]) < 0.15)
	var source := FileAccess.get_file_as_string(SHADER_PATH)
	assert(source.contains("* (1.0 - signboard)"), "the brand forms must cancel the differential spin")
	assert(source.contains("max(form_weights[8], form_weights[9])"), "both brand slots drive the signboard")
	assert(source.contains("sf_form_logo(s, k)"))
	assert(source.contains("sf_form_emblem(s, k)"))
	pass
