class_name EventHorizonTest

## Contract checks for the EVENT HORIZON visual effect: registration, the original page
## colours on torn pieces (no heat tint), audio removal, camera framing, the mini
## timeline and the Paczynski-Wiita pull direction.

const EFFECT_SCRIPT := "res://agent/views/visuals/event_horizon/EventHorizon.gd"
const DEBRIS_SCRIPT := "res://agent/views/visuals/event_horizon/EventHorizonDebris.gd"
const SHARD_SHADER := "res://agent/views/visuals/event_horizon/eh_shard.gdshader"
const FINAL_SHADER := "res://agent/views/visuals/event_horizon/eh_final.gdshader"
const BLACKHOLE_SHADER := "res://agent/views/visuals/event_horizon/eh_blackhole.gdshader"
const PIPELINE_SCRIPT := "res://agent/views/visuals/event_horizon/EventHorizonPipeline.gd"
const BEAM_SHADER := "res://agent/views/visuals/event_horizon/eh_beam.gdshader"
const AUDIO_SCRIPT := "res://agent/views/visuals/event_horizon/EventHorizonAudio.gd"


static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.EVENT_HORIZON)
	assert(effect != null)
	assert(effect.get_script() == EventHorizon)
	assert(effect is EventHorizon)
	effect.free()
	pass


static func showing_the_overlay_actually_shows_it_test() -> void:
	# The override must hand the show/hide over to the base contract: when `super` was
	# nested inside the hide branch, the overlay stayed invisible and the whole film never
	# reached the screen.
	var effect := VisualControl.create_effect(VisualControl.Type.EVENT_HORIZON)
	effect.set_visual_visible(true, false)
	assert(effect.visible)
	effect.set_visual_visible(false, false)
	assert(not effect.visible)
	effect.free()
	pass


static func preview_registers_effect_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.gd")
	assert(source.contains("VisualControl.Type.EVENT_HORIZON"))
	pass


static func stop_keeps_completion_film_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("film_pending = true"))
	assert(effect_source.contains("func on_agent_end(_session_id: int, _error_message: String) -> void:"))
	assert(effect_source.contains("var stop_requested := _error_message.strip_edges().begins_with(\"Stop\")"))
	assert(effect_source.contains("snapshot_refresh_pending = not stop_requested and snapshot_ready"))
	assert(effect_source.contains("if snapshot_refresh_pending:"))
	assert(effect_source.contains("capture_snapshot(true)"))
	assert(effect_source.contains("params.exposure = 1.05"))
	assert(not effect_source.contains("flash_k"))
	assert(not effect_source.contains("activation_exposure"))
	assert(not effect_source.contains("func start_clock()"))
	var end_start := effect_source.find("func on_agent_end(_session_id: int, _error_message: String) -> void:")
	var end_end := effect_source.find("## Agent events never drive", end_start)
	assert(end_start >= 0 and end_end > end_start)
	var end_block := effect_source.substr(end_start, end_end - end_start)
	assert(not end_block.contains("reset_instant()"))
	assert(effect_source.contains("pipeline.visible = pipeline_was_visible and view_wanted"))
	assert(effect_source.contains("view_wanted = false"))
	var preview_source := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.gd")
	assert(preview_source.contains("AgentEvents.events.session_stop.emit(session_id, \"Stop.\")"))
	assert(not preview_source.contains("AgentEvents.events.agent_end.emit(session_id, \"Stop.\")"))
	pass


static func completion_film_waits_for_the_swallow_test() -> void:
	# The film runs to the end before the overlay is hidden: swallowing the page takes the
	# whole timeline, so the host must wait for the completion coroutine instead of fading
	# the effect out on the spot.
	var control_source := FileAccess.get_file_as_string("res://agent/views/visuals/VisualControl.gd")
	assert(control_source.contains("await effect.on_agent_end(session_id, error_message)"))
	var stop_start := control_source.find("func on_session_stop(session_id: int, error_message: String) -> void:")
	var stop_end := control_source.find("func on_turn_start", stop_start)
	assert(stop_start >= 0 and stop_end > stop_start)
	var stop_block := control_source.substr(stop_start, stop_end - stop_start)
	var hide_index := stop_block.find("effect.set_visual_visible(false, true)")
	var await_index := stop_block.find("await effect.on_agent_end")
	assert(await_index >= 0 and hide_index > await_index)
	pass


static func render_quality_paths_are_bounded_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("scaler.sample(dt)"))
	var pipeline_source := FileAccess.get_file_as_string(PIPELINE_SCRIPT)
	assert(pipeline_source.contains("var universe_active := false"))
	assert(pipeline_source.contains("uni_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED"))
	assert(pipeline_source.contains("set_universe_active(effect_params.uni > 0.002)"))
	assert(pipeline_source.contains("if universe_active:"))
	var debris_source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	assert(debris_source.contains("beam_cap = maxi(1600, tier.particles * 2)"))
	pass


static func no_audio_remains_test() -> void:
	assert(not FileAccess.file_exists(AUDIO_SCRIPT))
	var source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(not source.contains("EventHorizonAudio"))
	assert(not source.contains("audio."))
	assert(not source.contains("sound_enabled"))
	assert(not source.contains("KEY_M"))
	pass


static func torn_pieces_keep_page_colours_test() -> void:
	var source := FileAccess.get_file_as_string(SHARD_SHADER)
	assert(source.contains("COLOR = vec4(tex.rgb * m, tex.a * m)"))
	assert(not source.contains("vec3(1.0, 0.42, 0.1)"))
	assert(not source.contains("red = vec3(1.0, g * g"))
	pass


static func shake_continues_into_flight_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# The piece must leave from its shaken position instead of snapping back home.
	assert(source.contains("body[\"fly_start\"] = body[\"screen\"]"))
	assert(source.contains("body[\"fly_start\"] if body.has(\"fly_start\")"))
	pass


static func pieces_shrink_into_golden_rim_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# The flying quad is scaled down by its remaining distance to the shadow…
	assert(source.contains("body[\"scale\"] = pow(clampf(shrink, 0.0, 1.0), 0.85)"))
	assert(source.contains("var outside := maxf(radius - shadow_px, 0.0)"))
	# …and hands over to golden light exactly at the rim, orbiting just outside it.
	assert(source.contains("shadow_px * (1.02 + pow(randf(), 1.6) * 2.6)"))
	assert(source.contains("Color(1.0, 0.5, 0.14)"))
	assert(source.contains("var pull := shadow_px * (2.2 + params.consume * 4.5) * (1.0 + 26.0 * collapse)"))
	pass


static func sparks_scatter_on_random_velocities_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# Fireworks, not orbits: every spark gets its own chaotic burst velocity and is drawn
	# along that velocity, so the field never settles into a rotating ring.
	assert(source.contains("var spin_sign := 1.0 if randf() < 0.62 else -1.0"))
	assert(source.contains("var burst := randf_range(120.0, 620.0)"))
	assert(source.contains("beam_vel[index] = direction * burst"))
	assert(source.contains("var direction := velocity / speed if speed > 0.5 else Vector2(1.0, 0.0)"))
	assert(source.contains("var length := clampf(beam_scale * 2.0 + speed * 0.075, 3.0, 92.0)"))
	# The swarm keeps filling the whole frame instead of hugging the photon ring.
	assert(source.contains("shadow_px * (1.02 + pow(randf(), 1.25) * 7.0)"))
	assert(source.contains("ambient_accum += dt * (14.0 + 2600.0 * pow(ring_energy, 2.0)) * (1.0 - collapse * 2.8)"))
	pass


static func pieces_stop_at_the_rim_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	assert(source.contains("var rim := maxf(shadow_px * 1.02, 6.0)"))
	assert(source.contains("radius = maxf(radius, rim)"))
	assert(source.contains("if state == St.FLY and (screen - bh_pos).length() <= shadow_px * 1.005:"))
	pass


static func rays_are_spindle_shaped_test() -> void:
	var source := FileAccess.get_file_as_string(BEAM_SHADER)
	# Longitudinally the ray is a spindle: zero at both tips, widest in the middle.
	assert(source.contains("float taper = sin(x * PI);"))
	assert(source.contains("float cross_section = max(pow(taper, 0.6), 0.06);"))
	assert(source.contains("float along = pow(taper, 0.9);"))
	pass


static func ring_grows_gradually_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# A ring density envelope eases toward the accretion climax and drives both the alpha
	# and the spawn rate, so the golden light goes from a few faint arcs to a dense ring.
	assert(source.contains("var ring_energy := 0.0"))
	assert(source.contains("ring_energy += (ring_target - ring_energy) * (1.0 - exp(-dt / 1.1))"))
	assert(source.contains("ambient_accum += dt * (14.0 + 2600.0 * pow(ring_energy, 2.0)) * (1.0 - collapse * 2.8)"))
	assert(source.contains("fade *= clampf(pow(ring_energy, 1.5) * 1.25, 0.02, 1.0)"))
	# Absorbed pieces queue their rays with staggered delays instead of spawning a block.
	assert(source.contains("var pending_rays: Array[Dictionary] = []"))
	assert(source.contains("pending_rays.append({"))
	assert(source.contains("var spread := lerpf(1.6, 0.35, ring_energy)"))
	pass


static func tremble_accelerates_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	assert(source.contains("func _update_shake(body: Dictionary, dt: float) -> void:"))
	# The rate and the amplitude both ramp steeply: a faint sway first, then a violent shake.
	assert(source.contains("var phase := float(body.get(\"shake_phase\", 0.0)) + dt * (0.6 + 7.5 * pow(energy, 2.2))"))
	assert(source.contains("var amp: float = pow(energy, 1.9) * (2.2 + 8.5 * force) * boost"))
	assert(source.contains("var sway := Vector2("))
	assert(source.contains("_update_shake(body, dt)"))
	# The tremble must never ease off before the element is released.
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(not effect_source.contains("{\"tremor\": 0.35}"))
	assert(effect_source.contains("master.set_value(params, {\"tremor\": 1.0}, 3.4)"))
	pass


static func camera_framing_test() -> void:
	var landscape := EventHorizonCamera.observatory_framing(16.0 / 9.0)
	assert(float(landscape["shift_x"]) > 0.0)
	var portrait := EventHorizonCamera.observatory_framing(9.0 / 16.0)
	assert(float(portrait["shift_y"]) > 0.0)
	var camera := EventHorizonCamera.new()
	camera.set_viewport(1280.0, 720.0)
	camera.set_lens(0.3)
	camera.orbit(29.0, 0.0, 0.0)
	assert(camera.shadow_radius_px() > 1.0)
	var projected := camera.project(Vector3.ZERO)
	assert(projected["front"])
	assert((projected["screen"] as Vector2).distance_to(Vector2(640.0, 360.0)) < 1.0)
	pass


static func timeline_tween_and_pause_test() -> void:
	var params := EventHorizonParams.new()
	var timeline := EventHorizonTimeline.new()
	timeline.property_tween(params, {"disk_bright": 2.0}, 1.0, 0.0, "linear")
	timeline.set_time(0.5)
	assert(is_equal_approx(params.disk_bright, 1.5))
	timeline.set_time(1.0)
	assert(is_equal_approx(params.disk_bright, 2.0))
	var paused := [false]
	timeline.pause_at(1.2, func() -> void: paused[0] = true)
	timeline.set_time(1.25)
	assert(paused[0])
	assert(timeline.is_paused())
	timeline.resume()
	assert(not timeline.is_paused())
	pass


static func gravity_field_pulls_inward_test() -> void:
	var params := EventHorizonParams.new()
	params.gravity = 1.0
	params.swirl = 1.0
	var camera := EventHorizonCamera.new()
	camera.set_viewport(1280.0, 720.0)
	camera.set_lens(0.3)
	camera.orbit(29.0, 0.13, 0.0)
	var field := EventHorizonPhysics.GravityField.new()
	field.set_frame(params, camera)
	field.accel(10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0)
	assert(field.ax < 0.0)
	field.accel(-10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0)
	assert(field.ax > 0.0)
	pass


static func embers_are_short_and_thick_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# Sparks are drawn along their velocity with a real width, not as long thin orbit arcs.
	assert(source.contains("var width := 1.1 + beam_scale * 0.85"))
	assert(source.contains("beam_tail[index] = randf_range(0.045, 0.12)"))
	pass


static func disk_breaks_into_filaments_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/event_horizon/eh_blackhole.gdshader")
	assert(source.contains("float streamers = textureLod"))
	assert(source.contains("float burst = u_burst"))
	assert(source.contains("float tongue = pow"))
	assert(source.contains("uniform float u_burst"))
	pass



static func swarm_grows_then_collapses_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# The swarm is fed continuously, then the feed stops and every spark is reeled in.
	assert(source.contains("var collapse := 0.0"))
	assert(source.contains("collapse = clampf((params.consume - 0.45) / 0.55, 0.0, 1.0)"))
	assert(source.contains("if collapse < 0.35 and params.bh > 0.5:"))
	assert(source.contains("var pull := shadow_px * (2.2 + params.consume * 4.5) * (1.0 + 26.0 * collapse)"))
	assert(source.contains("velocity = velocity.lerp(unit * minf(velocity.dot(unit), 60.0)"))
	pass



static func sparks_fall_inside_the_shadow_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# The sparks are swallowed at the singularity, not at the rim: they must be visible
	# falling across the black disc instead of vanishing at its edge.
	assert(source.contains("if distance < shadow_px * 0.04 or beam_life[index] >= beam_max_life[index]:"))
	assert(source.contains("var radius_fade := clampf((point.distance_to(bh_pos) / shadow_px) / 0.14, 0.0, 1.0)"))
	assert(not source.contains("if distance < shadow_px * 0.995"))
	pass



static func observatory_is_a_backdrop_not_a_lid_test() -> void:
	var final_source := FileAccess.get_file_as_string(FINAL_SHADER)
	# The overlay is premultiplied and only as opaque as the hole's own drawing: wherever the
	# observatory has nothing to show, the live page keeps its pixels, its text and its icons.
	assert(final_source.contains("render_mode blend_premul_alpha, unshaded;"))
	assert(final_source.contains("float cover = clamp(texture(world_tex, UV).a, 0.0, 1.0);"))
	assert(final_source.contains("cover = max(cover, clamp(lum * 2.4, 0.0, 1.0));"))
	assert(final_source.contains("float alpha = mix(cover, 1.0, clamp(u_fullscreen, 0.0, 1.0)) * clamp(u_cover, 0.0, 1.0);"))
	assert(final_source.contains("COLOR = vec4(col * alpha, alpha);"))
	assert(not final_source.contains("float observable ="))
	var pipeline_source := FileAccess.get_file_as_string(PIPELINE_SCRIPT)
	assert(pipeline_source.contains("func set_fullscreen(target: float, dt: float) -> void:"))
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("pipeline.set_fullscreen(0.0 if phase < Phase.ACCRETING else 1.0, dt)"))
	pass


static func no_sky_no_stars_and_no_pointer_motion_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	# No star field veil and no painted sky: the app page behind the overlay is the background.
	assert(not effect_source.contains("eh_stars.gdshader"))
	assert(not effect_source.contains("build_stars"))
	assert(not FileAccess.file_exists("res://agent/views/visuals/event_horizon/eh_stars.gdshader"))
	# The observatory is a fixed backdrop: nothing follows the pointer any more.
	assert(not effect_source.contains("func _input(event: InputEvent) -> void:"))
	assert(not effect_source.contains("mouse_position"))
	assert(not effect_source.contains("var parallax"))
	var bh_source := FileAccess.get_file_as_string(BLACKHOLE_SHADER)
	assert(not bh_source.contains("uniform sampler2D sky_tex"))
	assert(not bh_source.contains("eh_star_field("))
	# The shadow is a solid disc, never a hole-shaped window onto the page behind it.
	assert(bh_source.contains("COLOR = vec4(col, max(fg, absorbed));"))
	var pipeline_source := FileAccess.get_file_as_string(PIPELINE_SCRIPT)
	assert(not pipeline_source.contains("sky_a_texture"))
	assert(not pipeline_source.contains("u_sky_gain"))
	pass


static func painted_on_the_shared_overlay_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	# Like every other effect, the observatory is painted on the one shared overlay above the
	# interface and may cover what is behind it: no scene surgery, no reparenting into the
	# app, no per-effect hook in the host scenes.
	assert(not effect_source.contains("visual_backdrop"))
	assert(not effect_source.contains("reparent("))
	assert(not effect_source.contains("find_backdrop_host"))
	var app_scene := FileAccess.get_file_as_string("res://agent/Agent.tscn")
	assert(not app_scene.contains("visual_backdrop"))
	var preview_scene := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.tscn")
	assert(not preview_scene.contains("visual_backdrop"))
	pass


static func page_matter_stays_in_front_of_the_hole_test() -> void:
	var debris_source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# The interface is the front layer: text and icons leave the page over the black hole,
	# never behind it, so nothing of the app vanishes into the shadow.
	assert(debris_source.contains("front_color_node.points = piece_points"))
	assert(not debris_source.contains("back_color_node.points = piece_points"))
	var final_source := FileAccess.get_file_as_string("res://agent/views/visuals/event_horizon/eh_final.gdshader")
	assert(not final_source.contains("float debris_shadow = smoothstep(0.97, 1.07,"))
	assert(final_source.contains("vec4 front = texture(debris_front_tex, UV);"))
	pass


static func page_reads_in_front_while_it_waits_test() -> void:
	var debris_source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# A control that is still trembling is drawn as its own snapshot quad in the front
	# layer, on top of the black hole, from the first frame of the film.
	assert(debris_source.contains("if state != St.HOME and state != St.FLY:"))
	assert(debris_source.contains("var burn := 0.0"))
	assert(debris_source.contains("if state == St.FLY:\n\t\t\tburn = clampf("))
	pass


static func snapshot_refreshes_with_the_answer_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	# Normal completion refreshes after the overlay is hidden, so the page never flashes
	# between the agent event and the start of the film.
	assert(effect_source.contains("if not snapshot_ready:"))
	assert(effect_source.contains("var snapshot_refresh_pending := false"))
	assert(effect_source.contains("snapshot_ready = false"))
	assert(not effect_source.contains("snapshot_stale"))
	pass


static func pieces_dissolve_instead_of_popping_test() -> void:
	var debris_source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# What reaches the photon ring is a dissolving smear of page pixels, not an intact icon.
	assert(debris_source.contains("burn = clampf(1.0 - ((screen - bh_pos).length() / shadow_px - 1.0) / 2.4, 0.0, 1.0)"))
	assert(debris_source.contains("var color := Color(alpha, 0.0, float(body[\"seed\"]), burn * burn)"))
	assert(debris_source.contains("var tidal := clampf(1.0 - (radius - shadow_px) / (shadow_px * 2.2), 0.0, 1.0)"))
	pass


static func idle_params_test() -> void:
	var params := EventHorizonParams.new()
	assert(is_equal_approx(params.disk_bright, 1.0))
	assert(is_equal_approx(params.gravity, 0.0))
	params.gravity = 2.0
	params.reset()
	assert(is_equal_approx(params.gravity, 0.0))
	pass
