class_name EventHorizon
extends VisualEffect

## EVENT HORIZON — a black hole that consumes the page it lives on.
##
## Godot port of the WebGL film `space/event-horizon`: an observatory black hole
## integrated per pixel through Schwarzschild space-time, the live app page measured
## and pulled in, torn into snapshot shards, tidally stretched, lensed, redshifted,
## swallowed, then a dive through the horizon into a parallel universe and a rebuild.
##
## Like every other effect in this project, the observatory is painted on the shared overlay
## above the interface and may cover whatever is behind it. It paints no sky and no star
## field: everything the hole does not draw stays transparent, so only the shadow, the disk,
## its light and the torn page pieces stand in front of the app. Nothing follows the pointer.
##
## State machine (one master timeline per sequence, the director owns time):
##   IDLE -> ACTIVATING -> DISTORTING -> FRAGMENTING -> ACCRETING -> CROSSING
##        -> blackout -> IDLE
##
## The film ends on the dive through the horizon: it fades to black and returns to the
## app interface, with no parallel-universe epilogue. A run starts the film and a run
## ending fades out of it immediately.

enum Phase { LOADING, IDLE, ACTIVATING, DISTORTING, FRAGMENTING, ACCRETING, CROSSING, PARALLEL_UNIVERSE, REBUILDING }

const BASE_ELEV := 7.5 * PI / 180.0
const QUALITY_CYCLE: Array[String] = ["auto", "low", "medium", "high", "ultra"]
var params := EventHorizonParams.new()
var camera := EventHorizonCamera.new()
var universe_camera := EventHorizonCamera.new()
var debris: EventHorizonDebris
var pipeline: EventHorizonPipeline
var timeline: EventHorizonTimeline

var phase := Phase.LOADING
var tier := "high"
var tier_spec: EventHorizonQuality.TierSpec
var quality_setting := "auto"
var scaler: EventHorizonQuality.AdaptiveScaler
var framing: Dictionary = {}
var uni_tan := 0.4
var time := 0.0
var disk_time := 0.0
var tunnel_travel := 0.0
var sky_angle := 0.0
var uni_drift := 0.0
var bh_px := Vector2.ZERO
var shadow_px := 100.0
var shake := Vector2.ZERO
var hot_pos := Vector3(8.0, 0.0, 0.0)
var last_tears := 0
## Debris physics follows the film clock (not render frames) so page matter never lags
## behind the director when a frame runs long.
var film_clock := 0.0
var last_film_clock := 0.0
var snapshot_ready := false
## The page changed since the last capture, so the next film grabs it again.
var snapshot_stale := true
## A normal completion refreshes the page after the film is hidden, so capture never exposes
## the live page for one frame immediately before the next film starts.
var snapshot_refresh_pending := false
var pending_resume := false
var ready_to_play := false
var reduced_motion := false

var site_root: Node
var excluded_nodes: Array[Node] = []
var _last_stage_size := Vector2.ZERO
var _sequence_start_us := 0
var _paused_us := 0
var _pause_mark_us := 0
var _bake_started := false
var _boot_time := 0.0
var _capture_in_flight := false
var _effects_connected := false
var _pending_destroy := false
## Fade of the very first appearance, so a second reset cannot fight the first one.
var intro_tween: Tween
var intro_pending := false
## The overlay only paints once the page snapshot exists: capturing it requires hiding the
## observatory for a frame, and doing that while it is on screen reads as a blink.
var view_wanted := false
## The film waits for the first fully rendered frames so the user sees the black hole first.
var film_pending := false
var film_pending_wait := 0.0
var _last_frame_us := 0


func _ready() -> void:
	super._ready()
	reduced_motion = OS.has_feature("mobile")
	camera.set_viewport(1280.0, 720.0)
	universe_camera.set_viewport(1280.0, 720.0)
	tier = EventHorizonQuality.detect_tier()
	tier_spec = EventHorizonQuality.tiers()[tier]
	scaler = EventHorizonQuality.AdaptiveScaler.new(tier_spec)
	framing = EventHorizonCamera.observatory_framing(16.0 / 9.0)
	debris = EventHorizonDebris.new()
	debris.exclude_root = self
	debris.configure(tier_spec)
	add_child(debris)
	debris.set_stage_size(Vector2(1280.0, 720.0))
	pipeline = EventHorizonPipeline.new()
	pipeline.configure(tier_spec)
	pipeline.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(pipeline)
	pipeline.build()
	pipeline.size = size
	# Nothing is painted before the page snapshot exists: the intro fade starts on reveal.
	pipeline.visible = false
	pipeline.attach_debris(debris)
	resized.connect(on_resized)
	phase = Phase.IDLE
	reset_instant()
	pass


func fade_in_seconds() -> float:
	return 0.6


func set_visual_visible(show: bool, animated: bool) -> void:
	# Hide the render pipeline before starting the base fade. Otherwise a capture that
	# completes in the same frame can briefly restore the last visible frame.
	if not show:
		view_wanted = false
		if pipeline != null:
			pipeline.visible = false
	super.set_visual_visible(show, animated)
	if show:
		view_wanted = true
	pass


func fade_out_seconds() -> float:
	return 0.8


func _exit_tree() -> void:
	set_process(false)
	kill_timeline()
	if debris != null:
		debris.clear_all()
	pass


func on_resized() -> void:
	if pipeline == null or size.x < 2.0 or size.y < 2.0:
		return
	if size.is_equal_approx(_last_stage_size):
		return
	_last_stage_size = size
	camera.set_viewport(size.x, size.y)
	universe_camera.set_viewport(size.x, size.y)
	framing = EventHorizonCamera.observatory_framing(size.x / size.y)
	uni_tan = EventHorizonCamera.universe_tan_y(size.x / size.y)
	pipeline.resize_stage(size)
	pipeline.size = size
	debris.set_stage_size(size)
	update_camera(0.0)
	pass


func boot() -> void:
	if _bake_started:
		return
	_bake_started = true
	await pipeline.bake_textures()
	_boot_time = Time.get_ticks_msec()
	debris.set_noise_texture(pipeline.noise_texture)
	# Freeze the pristine page now, while the observatory is still alone on screen: the
	# snapshot is part of "painting finished", the film only starts afterwards.
	await capture_snapshot()
	ready_to_play = true
	_baked_ready()
	pass


func _baked_ready() -> void:
	if phase == Phase.IDLE and visible:
		pass
	pass


func capture_snapshot(force := false) -> void:
	if _capture_in_flight:
		return
	if snapshot_ready and not force:
		return
	_capture_in_flight = true
	# A forced capture invalidates the old texture: the film waits on `snapshot_ready`
	# instead of starting with the previous page.
	snapshot_ready = false
	# Step aside for exactly one drawn frame so the page itself is what gets grabbed. One
	# frame is the whole price of a fresh snapshot: the boot capture happens while nothing is
	# on screen yet, and the film's own capture is the frame right before the film starts.
	var pipeline_was_visible := pipeline.visible
	if pipeline != null:
		pipeline.visible = false
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if pipeline != null and is_instance_valid(pipeline):
		pipeline.visible = pipeline_was_visible and view_wanted
	if image != null:
		debris.set_snapshot(image)
	snapshot_ready = true
	snapshot_stale = false
	_capture_in_flight = false
	if pending_resume and timeline != null and timeline.is_paused():
		pending_resume = false
		timeline.resume()
	pass


func _ensure_boot() -> void:
	if not _bake_started:
		boot()
	pass


# ---------------------------------------------------------------- agent events

func on_agent_start(_session_id: int) -> void:
	if not _effects_connected:
		_effects_connected = true
	_ensure_boot()
	site_root = get_tree().current_scene
	excluded_nodes.clear()
	excluded_nodes.append(self)
	var ancestor := get_parent()
	while ancestor != null:
		excluded_nodes.append(ancestor)
		ancestor = ancestor.get_parent()
	reset_instant()
	# While the agent is still drawing its answer the overlay shows the observatory alone:
	# the page is not measured, torn or animated until the run is done.
	snapshot_stale = true
	film_pending = false
	film_pending_wait = 0.0
	pass


func on_agent_end(_session_id: int, _error_message: String) -> void:
	var stop_requested := _error_message.strip_edges().begins_with("Stop")
	# The page has finished drawing: now run the whole film. `film_pending` waits for the
	# baked textures and the page snapshot, then plays DESTROY REALITY.
	if phase == Phase.IDLE:
		site_root = get_tree().current_scene
		excluded_nodes.clear()
		excluded_nodes.append(self)
		var ancestor := get_parent()
		while ancestor != null:
			excluded_nodes.append(ancestor)
			ancestor = ancestor.get_parent()
		debris.measure(site_root if site_root != null else get_tree().root, excluded_nodes, resting_bh())
		# The answer is on screen now: the pieces must carry its pixels, not the page as
		# it looked when the run started.
		# A manual stop and a normal completion both use the stable current snapshot for this
		# film. A normal completion refreshes it after the film is hidden; capturing it here
		# would briefly reveal the live page and look like a blink before ACTIVATING starts.
		snapshot_stale = not snapshot_ready
		snapshot_refresh_pending = not stop_requested and snapshot_ready
		film_pending = true
		film_pending_wait = 0.0
	# Ride the film out instead of restoring the page mid-accretion, then rebuild reality.
	var deadline := float(Time.get_ticks_msec()) + 46000.0
	while phase == Phase.IDLE and float(Time.get_ticks_msec()) < deadline:
		await get_tree().create_timer(0.1).timeout
	while phase != Phase.PARALLEL_UNIVERSE and phase != Phase.IDLE and float(Time.get_ticks_msec()) < deadline:
		await get_tree().create_timer(0.1).timeout
	if phase == Phase.PARALLEL_UNIVERSE:
		rebuild()
		var rebuild_deadline := float(Time.get_ticks_msec()) + 12000.0
		while phase == Phase.REBUILDING and float(Time.get_ticks_msec()) < rebuild_deadline:
			await get_tree().create_timer(0.1).timeout
	reset_instant()
	pass


## Agent events never drive the visuals: while a run is drawing, the observatory is
## completely independent of tools, streaming text, errors and token usage. Only the end
## of the run plays the film.
func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, _result: AgentToolResult) -> void:
	pass


func on_message_update(_session_id: int, _chunk: String, _stream_kind: String) -> void:
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	pass


# ---------------------------------------------------------------- input

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_SPACE, KEY_ENTER:
			if phase == Phase.IDLE:
				destroy()
			else:
				rebuild()
		KEY_R:
			rebuild()
		KEY_D:
			replay()
		KEY_Q:
			cycle_quality()
		_:
			pass
	pass


func cycle_quality() -> void:
	var index := QUALITY_CYCLE.find(quality_setting)
	quality_setting = QUALITY_CYCLE[(index + 1) % QUALITY_CYCLE.size()]
	set_quality(quality_setting)
	pass


func set_quality(value: String) -> void:
	quality_setting = value
	var target_tier := tier if value == "auto" else value
	if not EventHorizonQuality.tiers().has(target_tier):
		target_tier = "high"
	tier = target_tier
	tier_spec = EventHorizonQuality.tiers()[tier]
	scaler.reset(tier_spec)
	pipeline.configure(tier_spec)
	debris.configure(tier_spec)
	pipeline.set_dust_count(tier_spec.dust)
	pass


# ---------------------------------------------------------------- director

func resting_bh() -> Vector2:
	return Vector2((framing["shift_x"] + 1.0) * 0.5 * camera.width, (1.0 - framing["shift_y"]) * 0.5 * camera.height)


func update_camera(_dt: float) -> void:
	# A fixed observatory: the pointer never moves the hole or the disk. The camera only
	# follows the authored lens/dolly/frame of the film.
	var half := minf(atan(framing["tan_y"]) * params.fov_mul, 80.0 * PI / 180.0)
	camera.set_lens(tan(half), float(framing["shift_x"]) * params.frame, float(framing["shift_y"]) * params.frame)
	camera.orbit(maxf(0.2, float(framing["dist"]) * params.dolly), BASE_ELEV + params.elev_add, 0.0)
	bh_px = camera.target_screen()
	shadow_px = camera.shadow_radius_px()
	# The magnetic hot spot wanders around the disk on its own clock (radius clamped to 3..11 r_s).
	var angle := time * 0.11
	hot_pos = Vector3(cos(angle) * 7.6, 0.0, sin(angle) * 7.6)
	params.hot = 0.55 if phase == Phase.IDLE else 0.2
	pass


func update_universe_camera(dt: float) -> void:
	var travel := params.uni_travel
	var uni_pos := Vector3(sin(time * 0.05) * 7.0 + (1.0 - travel) * 18.0, 6.0 + sin(time * 0.07) * 3.0, 300.0 * (1.0 - travel) - uni_drift)
	var uni_target := Vector3(sin(time * 0.031) * 25.0, 22.0 + sin(time * 0.043) * 8.0, -900.0)
	universe_camera.set_lens(uni_tan * (1.0 + (1.0 - travel) * 0.35))
	universe_camera.aim(uni_pos, uni_target, (1.0 - travel) * 0.18 + sin(time * 0.06) * 0.02)
	pass


func _process(delta: float) -> void:
	# Wall-clock frame time: some platforms report a fixed 1/60 delta while the frame
	# itself takes much longer, which used to run the whole film in slow motion.
	var now_us := Time.get_ticks_usec()
	var real_delta := (float(now_us - _last_frame_us) / 1000000.0) if _last_frame_us > 0 else delta
	_last_frame_us = now_us
	var dt := clampf(real_delta, 0.0, 0.2)
	if not _bake_started:
		_ensure_boot()
	if _pending_destroy and snapshot_ready:
		_pending_destroy = false
		destroy()
	if film_pending:
		if ready_to_play and snapshot_ready and visible:
			film_pending_wait += dt
			if film_pending_wait >= 0.8:
				film_pending = false
				film_pending_wait = 0.0
				destroy()
		else:
			film_pending_wait = 0.0
	# One place decides whether the observatory is on screen. It stays dark until the page
	# snapshot is done, and it steps aside while a snapshot is being taken, so the overlay
	# never blinks off in the middle of a fade-in or of the film.
	if pipeline != null:
		pipeline.visible = view_wanted and snapshot_ready and not _capture_in_flight
		if intro_pending and pipeline.visible:
			run_intro_fade()
	if not visible and phase == Phase.IDLE:
		return
	if phase == Phase.IDLE:
		# Nothing that happens in the app may leak into the idle observatory: no flashes,
		# no shake, no exposure changes. The film owns those values while it runs.
		params.flash = 0.0
		params.flash_cool = 0.0
		params.kick = 0.0
		params.shake = 0.0
		params.fade = 0.0
		params.ca = 0.0
		params.tremor = 0.0
		params.pull = 0.0
		params.ripple = 0.0
		params.waves = 0.0
		params.implode = 0.0
		params.streak = 0.0
		params.bloom = 1.0
		params.grain = 1.0
		params.vignette = 1.0
	time += dt
	disk_time += dt * params.disk_speed
	tunnel_travel += dt * params.tunnel_speed
	sky_angle += dt * 0.013
	if timeline != null:
		if timeline.is_paused():
			if pending_resume and snapshot_ready:
				pending_resume = false
				timeline.resume()
		else:
			# Advance the master timeline with the same delta the debris physics uses.
			# Driving it from wall-clock time lets the film outrun the falling page on
			# slow frames, and the debris then appears to hover outside the hole while
			# the phases rush past it.
			timeline.advance(dt)
	update_camera(dt)
	if params.uni > 0.001:
		update_universe_camera(dt)
	# screen shake (coherent noise, never random per frame)
	var amp := 0.0 if reduced_motion else (params.shake + params.kick) * 9.0
	shake = Vector2(
		(sin(time * 37.1) * 0.55 + sin(time * 61.7 + 1.3) * 0.3 + sin(time * 17.3 + 4.1) * 0.15) * amp,
		(sin(time * 41.3 + 2.1) * 0.55 + sin(time * 57.9 + 0.4) * 0.3 + sin(time * 13.7 + 2.9) * 0.15) * amp
	)
	if pipeline != null:
		# Keep the app visible (transparent cut-out) until every piece has been pulled out;
		# only then does the film take over the whole screen.
		pipeline.set_fullscreen(0.0 if phase < Phase.ACCRETING else 1.0, dt)
		if pipeline.final_material != null:
			pipeline.set_shake(shake)
	if debris != null and camera != null:
		var debris_dt := dt
		if timeline != null and not timeline.is_paused():
			film_clock = timeline.time
			debris_dt = clampf(film_clock - last_film_clock, 0.0, 0.18)
			last_film_clock = film_clock
			if debris_dt <= 0.0001:
				debris_dt = dt
		debris.update(debris_dt, params, camera, bh_px, shadow_px)
		debris.render_frame(params, camera, bh_px, shadow_px)
		last_tears = debris.shatter_events
	if pipeline != null:
		var bh_uv := Vector2(bh_px.x / maxf(size.x, 1.0), bh_px.y / maxf(size.y, 1.0))
		pipeline.render_frame(params, camera, universe_camera, bh_uv, shadow_px, hot_pos, time, disk_time, tunnel_travel, sky_angle, dt)
		if quality_setting == "auto" and scaler.sample(dt):
			pipeline.set_world_scale(scaler.scale)
	pass


func start_clock() -> void:
	_sequence_start_us = Time.get_ticks_usec()
	_paused_us = 0
	_pause_mark_us = 0
	pass


func kill_timeline() -> void:
	if timeline != null:
		timeline.kill()
	timeline = null
	pending_resume = false
	pass


func reset_instant() -> void:
	kill_timeline()
	if debris != null:
		debris.clear_all()
	params.reset()
	params.cover = 0.0
	uni_drift = 0.0
	phase = Phase.IDLE
	begin_intro()
	pass


## Materialises the observatory once: the overlay cross-fades with the page instead of
## popping a black disc onto it. The fade only starts when the surface is really on screen,
## so the first visible frame is already part of the fade.
func begin_intro() -> void:
	if intro_tween != null and intro_tween.is_valid():
		intro_tween.kill()
	params.cover = 0.0
	intro_pending = true
	if pipeline != null and pipeline.visible:
		run_intro_fade()
	pass


func run_intro_fade() -> void:
	intro_pending = false
	if not is_inside_tree():
		params.cover = 1.0
		return
	intro_tween = create_tween()
	intro_tween.tween_property(params, "cover", 1.0, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	pass


## DESTROY REALITY — the 26 second film.
func destroy() -> void:
	if phase != Phase.IDLE:
		return
	if site_root == null:
		site_root = get_tree().current_scene
	if not snapshot_ready or snapshot_stale:
		_pending_destroy = true
		_ensure_boot()
		if not _capture_in_flight:
			capture_snapshot(true)
		return
	_pending_destroy = false
	kill_timeline()
	params.reset([&"exposure"])
	params.exposure = 1.0
	debris.begin_destroy(site_root if site_root != null else get_tree().root, excluded_nodes, resting_bh())
	phase = Phase.ACTIVATING
	var master := EventHorizonTimeline.new()
	timeline = master
	start_clock()
	film_clock = 0.0
	last_film_clock = 0.0
	var at := func(when: float, callback: Callable) -> void: master.call_at(when, callback)
	# Both a manual stop and a normal event completion enter the film softly. The page
	# snapshot and the black-hole transition provide enough visual feedback; an extra
	# white flash here is perceived as a rendering glitch rather than an authored beat.
	var flash_k := 0.0
	var activation_exposure := 1.05

	# ---- ACTIVATING: the hole wakes up
	master.set_value(params, {"ripple": 1.0, "ripple_r": 0.0}, 0.0)
	master.property_tween(params, {"ripple_r": 1.7}, 2.4, 0.0, "power2.out")
	master.property_tween(params, {"ripple": 0.0}, 2.4, 0.0, "power1.in")
	master.property_tween(params, {"flash": 0.2 * flash_k}, 0.06, 0.0)
	master.property_tween(params, {"flash": 0.0}, 0.9, 0.06, "power2.out")
	master.property_tween(params, {"shake": 0.55}, 0.08, 0.0)
	master.property_tween(params, {"shake": 0.1}, 0.8, 0.08)
	master.property_tween(params, {"exposure": activation_exposure}, 0.12, 0.0)
	master.property_tween(params, {"exposure": 1.05}, 1.4, 0.12)
	master.property_tween(params, {"disk_speed": 2.4, "disk_bright": 1.28, "ring_boost": 1.5, "waves": 0.7}, 3.0, 0.0, "power2.in")
	master.pause_at(0.6, func() -> void:
		if not snapshot_ready:
			pending_resume = true
		else:
			master.resume()
	)
	# The page starts with a barely perceptible shiver that slowly winds up: the ease-in
	# keeps the tremor near zero for the first second, then accelerates into a violent shake.
	master.set_value(params, {"tremor": 0.04, "pull": 0.02}, 0.35)
	master.property_tween(params, {"tremor": 1.0}, 2.7, 0.35, "power2.in")
	master.property_tween(params, {"pull": 1.0}, 2.3, 0.35, "power1.in")
	master.property_tween(params, {"shake": 0.26}, 2.4, 0.6, "power1.in")

	# ---- DISTORTING: elements are released into the field
	at.call(3.0, func() -> void:
		phase = Phase.DISTORTING
		debris.begin_release()
	)
	master.property_tween(params, {"gravity": 1.0, "swirl": 1.0}, 1.0, 3.0, "power1.out")
	master.property_tween(params, {"tidal": 1.0}, 3.0, 3.0, "power1.inOut")
	master.property_tween(params, {"drag": 0.6}, 4.0, 3.0)
	# The tremble must not ease off again: every element keeps winding up at full strength
	# until it is pulled loose by the release schedule.
	master.set_value(params, {"tremor": 1.0}, 3.4)
	master.property_tween(params, {"disk_speed": 3.2, "disk_bright": 1.45, "beaming": 0.9}, 5.0, 3.0)

	# ---- FRAGMENTING: tidal disruption, lensing of the debris
	at.call(5.4, func() -> void: phase = Phase.FRAGMENTING)
	master.property_tween(params, {"lens_mask": 1.0}, 0.6, 3.0)
	master.property_tween(params, {"warp": 1.0}, 2.6, 4.4, "power2.inOut")
	master.property_tween(params, {"gravity": 2.4}, 2.4, 4.2, "power1.in")
	for boom_time: float in [5.6, 6.7, 7.6, 8.4, 9.1, 9.7, 10.2, 10.6, 11.0]:
		master.property_tween(params, {"kick": 0.4}, 0.05, boom_time)
		master.property_tween(params, {"kick": 0.0}, 0.55, boom_time + 0.05, "power2.out")

	# ---- ACCRETING: everything left is swallowed
	at.call(8.0, func() -> void: phase = Phase.ACCRETING)
	master.property_tween(params, {"consume": 0.35}, 2.0, 5.4, "power1.in")
	master.property_tween(params, {"consume": 1.0}, 3.2, 8.0, "power2.in")
	master.property_tween(params, {"shake": 0.42, "waves": 1.0}, 3.0, 8.0)
	at.call(10.9, func() -> void: debris.force_finish())
	at.call(11.4, func() -> void: debris.drain(0.7))
	at.call(11.9, func() -> void: debris.finalize())

	# ---- the silence after
	master.property_tween(params, {"shake": 0.0, "tremor": 0.0, "pull": 0.0, "waves": 0.15}, 0.35, 11.9)
	master.property_tween(params, {"disk_speed": 1.5}, 1.0, 11.9)
	master.property_tween(params, {"lens_mask": 0.0, "consume": 0.0, "gravity": 0.0, "warp": 0.0, "tidal": 0.0}, 0.4, 12.2)

	# ---- CROSSING: the dive through the horizon
	at.call(12.2, func() -> void: phase = Phase.CROSSING)
	master.property_tween(params, {"dolly": 0.42, "frame": 0.0, "elev_add": 3.5 * PI / 180.0, "disk_bright": 1.25, "ring_boost": 2.0, "exposure": 0.92}, 3.3, 12.2, "sine.inOut")
	master.property_tween(params, {"dolly": 0.03}, 1.3, 15.5, "expo.in")
	master.property_tween(params, {"fov_mul": 1.9}, 1.3, 15.5, "power2.in")
	master.property_tween(params, {"streak": 1.0, "ca": 1.0}, 1.3, 15.5, "power3.in")
	master.property_tween(params, {"shake": 0.5}, 1.1, 15.6, "power2.in")
	master.property_tween(params, {"tunnel": 1.0}, 0.45, 16.45, "power1.out")
	master.property_tween(params, {"flash": 0.5 * flash_k}, 0.05, 16.6)
	master.property_tween(params, {"flash": 0.0}, 0.7, 16.65)
	master.property_tween(params, {"bh": 0.0, "streak": 0.0}, 0.5, 16.65)
	master.property_tween(params, {"shake": 0.16}, 0.6, 16.7)
	master.set_value(params, {"tunnel_speed": 14.0}, 16.5)
	master.property_tween(params, {"tunnel_speed": 6.0}, 3.0, 16.5, "power1.out")
	master.property_tween(params, {"hue": 1.0}, 3.4, 16.6, "sine.inOut")
	master.property_tween(params, {"ca": 0.35}, 1.0, 16.7)

	# ---- BLACKOUT: reality is gone. The film no longer opens onto a parallel universe
	# scene: the tunnel rushes on, the frame fades to black, and the page comes back.
	master.property_tween(params, {"tunnel_speed": 12.0}, 2.4, 17.2, "power1.in")
	master.property_tween(params, {"fade": 1.0}, 1.2, 19.0, "power2.in")
	master.property_tween(params, {"ca": 0.18, "shake": 0.0}, 1.2, 19.0)
	master.call_at(20.7, func() -> void: finish_film())
	pass


## REBUILD REALITY — with no parallel-universe epilogue left, the rebuild is simply a
## short fade to black that hands the page back to the user.
func rebuild() -> void:
	if phase == Phase.IDLE:
		finish_film()
		return
	# Accelerate the end of the fall: every remaining body is released and the field is
	# pushed to its maximum so nothing is left hanging in front of the disk when the
	# overlay fades. This is what turns "pieces fly around" into "pieces are swallowed".
	kill_timeline()
	params.consume = maxf(params.consume, 1.0)
	params.gravity = maxf(params.gravity, 2.4)
	params.tidal = maxf(params.tidal, 1.0)
	params.warp = maxf(params.warp, 0.6)
	params.lens_mask = 0.0
	if debris != null:
		debris.force_finish()
	var waited := 0.0
	while debris != null and (debris.count > 0 or debris.particles_alive > 0) and waited < 2.8:
		await get_tree().process_frame
		waited += get_process_delta_time()
	if debris != null:
		debris.finalize()
	var fade := create_tween()
	fade.tween_property(params, "fade", 1.0, 0.5)
	await fade.finished
	finish_film()
	pass


## Ends any running sequence: black out, restore every measured page control and hide
## the overlay so the app interface is usable again.
func finish_film() -> void:
	kill_timeline()
	_pending_destroy = false
	phase = Phase.IDLE
	uni_drift = 0.0
	if debris != null:
		debris.clear_all()
	params.reset()
	params.fade = 1.0
	set_visual_visible(false, false)
	if snapshot_refresh_pending:
		snapshot_refresh_pending = false
		capture_snapshot(true)
	pass


## DEMO REPLAY — one click plays the whole film from a clean observatory.
func replay() -> void:
	reset_instant()
	var master := EventHorizonTimeline.new()
	timeline = master
	start_clock()
	film_clock = 0.0
	last_film_clock = 0.0
	master.call_at(1.7, func() -> void: pass)
	master.call_at(3.0, func() -> void:
		kill_timeline()
		destroy()
	)
	pass


# ---------------------------------------------------------------- drawing helpers
