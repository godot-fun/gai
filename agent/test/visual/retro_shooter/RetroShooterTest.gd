static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.RETRO_SHOOTER)
	assert(effect is RetroShooter)
	effect.free()
	pass


static func agent_events_drive_combat_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	effect.on_message_update(1, "A streamed response fires the cannons.", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_tool_execution_start(1, "call-1", "read_file", {})
	assert(effect.running)
	assert(effect.shot_charge > 0.0)
	assert(effect.enemies.size() == 1)
	assert(StringUtils.is_not_blank(str(effect.enemies[0]["label"])))
	effect.free()
	pass


static func explosion_is_particle_bounded_test() -> void:
	var effect := RetroShooter.new()
	effect.explode(Vector2.ZERO, Color.WHITE, RetroShooter.MAX_PARTICLES + 50)
	assert(effect.particles.size() == RetroShooter.MAX_PARTICLES)
	effect.free()
	pass


static func enemy_tokens_are_owned_by_effect_test() -> void:
	var effect := RetroShooter.new()
	var tokens: Array = Array(LocalTokenizer.split("你好 retro shooter"))
	effect.enemy_tokens[17] = tokens
	assert(effect.enemy_tokens[17].pop_front() == "你")
	assert(effect.enemy_tokens[17].pop_front() == "好")
	assert(effect.enemy_tokens[17].pop_front() == "retro")
	assert(effect.enemy_tokens[17].pop_front() == "shooter")
	effect.free()
	pass


static func bullet_only_disappears_on_hit_or_at_horizon_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.enemies.append({"id": "miss", "label": "蚊子", "x": 0.8, "depth": 0.5, "drift": 0.0, "color": Color.WHITE, "hit": 0.0})
	effect.bullets.append({"x": 120.0, "y": 500.0})
	effect.update_bullets(0.1)
	assert(effect.bullets.size() == 1)
	assert(effect.enemies.size() == 1)
	effect.bullets[0]["y"] = effect.size.y * 0.5 + 1.0
	effect.update_bullets(0.1)
	assert(effect.bullets.is_empty())
	assert(effect.enemies.size() == 1)
	effect.free()
	pass


static func swept_bullet_hit_destroys_enemy_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	var enemy := {"id": "hit", "label": "蚊子", "x": 0.5, "depth": 0.5, "drift": 0.0, "color": Color.WHITE, "hit": 0.0}
	effect.enemies.append(enemy)
	var position := effect.enemy_position(enemy)
	effect.bullets.append({"x": position.x, "y": position.y + 50.0})
	effect.update_bullets(0.1)
	assert(effect.bullets.is_empty())
	assert(effect.enemies.is_empty())
	effect.free()
	pass


static func missed_enemy_continues_until_fully_offscreen_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.enemies.append({"id": "escaping", "label": "蚊子", "x": 0.5, "depth": 0.9, "drift": 0.0, "color": Color.WHITE, "hit": 0.0})
	effect.update_enemies(0.1)
	assert(effect.enemies.size() == 1)
	assert(float(effect.enemies[0]["depth"]) > 0.9)
	for frame in range(120):
		effect.update_enemies(0.1)
	assert(effect.enemies.is_empty())
	effect.free()
	pass


static func ship_keeps_aiming_at_surviving_enemy_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	var enemy := {"id": "target", "label": "蚊子", "x": 0.72, "depth": 0.5, "drift": 0.0, "color": Color.WHITE, "hit": 0.0}
	effect.enemies.append(enemy)
	effect.retarget_ship()
	assert(is_equal_approx(effect.ship_target_x, effect.enemy_position(enemy).x / effect.size.x))
	enemy["depth"] = 0.8
	effect.update_ship(0.1)
	assert(is_equal_approx(effect.ship_target_x, effect.enemy_position(enemy).x / effect.size.x))
	effect.enemies.clear()
	effect.retarget_ship()
	assert(is_equal_approx(effect.ship_target_x, 0.5))
	effect.free()
	pass


static func ambient_enemies_are_frequent_but_bounded_test() -> void:
	var effect := RetroShooter.new()
	for index in RetroShooter.MAX_ENEMIES + 4:
		effect.append_enemy("ambient-%d" % index, "字", 0.5)
	assert(effect.enemies.size() == RetroShooter.MAX_ENEMIES)
	effect.free()
	pass


static func bullets_shrink_toward_the_distance_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	var near_scale := effect.bullet_perspective_scale(effect.size.y * RetroShooter.SHIP_Y_SHARE)
	var horizon_scale := effect.bullet_perspective_scale(effect.size.y * 0.5)
	var far_scale := effect.bullet_perspective_scale(effect.size.y * 0.1)
	assert(is_equal_approx(near_scale, 1.0))
	assert(near_scale > horizon_scale)
	assert(horizon_scale > far_scale)
	assert(far_scale > 0.0)
	effect.free()
	pass


static func ship_is_anchored_near_bottom_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.ship_position.y, effect.size.y * 0.9))
	assert(effect.ship_position.y + 45.0 < effect.size.y)
	effect.free()
	pass


static func enemy_hit_creates_bounded_transient_impact_test() -> void:
	var effect := RetroShooter.new()
	for index in RetroShooter.MAX_IMPACTS + 3:
		effect.spawn_impact(Vector2(float(index), 20.0), Color.WHITE)
	assert(effect.impacts.size() == RetroShooter.MAX_IMPACTS)
	assert(effect.impacts[0].has("seed"))
	effect.update_impacts(RetroShooter.IMPACT_DURATION * 0.5)
	assert(effect.impacts.size() == RetroShooter.MAX_IMPACTS)
	effect.update_impacts(RetroShooter.IMPACT_DURATION * 0.5)
	assert(effect.impacts.is_empty())
	effect.free()
	pass


static func ion_explosion_arc_is_jagged_and_deterministic_test() -> void:
	var effect := RetroShooter.new()
	var first := effect.ion_arc_points(Vector2(100.0, 100.0), 40.0, 12.5, 2, 0.4)
	var second := effect.ion_arc_points(Vector2(100.0, 100.0), 40.0, 12.5, 2, 0.4)
	assert(first.size() == 9)
	assert(first == second)
	assert(not is_equal_approx(first[1].distance_to(Vector2(100.0, 100.0)), first[2].distance_to(Vector2(100.0, 100.0))))
	effect.free()
	pass


static func enemy_ship_collision_uses_particle_explosion_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ship_position = Vector2(effect.size.x * 0.5, effect.size.y * RetroShooter.SHIP_Y_SHARE)
	var enemy := {"id": "ram", "label": "撞击", "x": 0.5, "depth": 1.0, "drift": 0.0, "color": Color.ORANGE, "hit": 0.0}
	assert(effect.enemy_hits_ship(enemy))
	effect.enemies.append(enemy)
	effect.update_enemies(0.0)
	assert(effect.enemies.is_empty())
	assert(effect.impacts.is_empty())
	assert(effect.particles.size() == 72)
	assert(effect.particles.any(func(particle: Dictionary) -> bool: return bool(particle["streak"])))
	assert(is_equal_approx(effect.shake, 1.0))
	assert(is_equal_approx(effect.flash, 1.0))
	effect.free()
	pass


static func targeting_prioritizes_nearest_enemy_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.enemies.append({"id": "far", "label": "远", "x": 0.2, "depth": 0.2, "drift": 0.0, "color": Color.WHITE, "hit": 0.0})
	effect.enemies.append({"id": "near", "label": "近", "x": 0.7, "depth": 0.8, "drift": 0.0, "color": Color.WHITE, "hit": 0.0})
	effect.retarget_ship()
	assert(effect.target_enemy_id == "near")
	assert(is_equal_approx(effect.ship_target_x, effect.enemy_position(effect.enemies[1]).x / effect.size.x))
	effect.free()
	pass


static func spawn_clearance_ignores_enemies_that_left_spawn_area_test() -> void:
	var effect := RetroShooter.new()
	effect.enemies.append({"id": "far", "label": "A", "x": 0.3, "depth": 0.2, "drift": 0.0, "color": Color.WHITE, "hit": 0.0})
	effect.enemies.append({"id": "near", "label": "B", "x": 0.8, "depth": 0.7, "drift": 0.0, "color": Color.WHITE, "hit": 0.0})
	assert(is_equal_approx(effect.spawn_clearance(0.32), 0.02))
	assert(is_equal_approx(effect.spawn_clearance(0.8), 0.5))
	effect.free()
	pass


static func ion_explosion_scales_with_enemy_depth_test() -> void:
	var effect := RetroShooter.new()
	effect.spawn_impact(Vector2.ZERO, Color.WHITE, 0.6)
	effect.spawn_impact(Vector2.ZERO, Color.WHITE, 1.2)
	assert(is_equal_approx(float(effect.impacts[0]["scale"]), 0.6))
	assert(is_equal_approx(float(effect.impacts[1]["scale"]), 1.2))
	effect.free()
	pass


static func consecutive_hits_build_combo_test() -> void:
	var effect := RetroShooter.new()
	effect.register_combo_hit()
	assert(effect.combo == 1)
	effect.register_combo_hit()
	assert(effect.combo == 2)
	effect.combo_timer = 0.0
	effect.register_combo_hit()
	assert(effect.combo == 1)
	effect.free()
	pass


static func ship_recovery_blinks_without_hiding_ship_permanently_test() -> void:
	var effect := RetroShooter.new()
	effect.ship_recovery = RetroShooter.SHIP_RECOVERY_DURATION
	var first_state := effect.should_draw_ship()
	effect.ship_recovery -= 1.0 / 24.0
	assert(effect.should_draw_ship() != first_state)
	effect.ship_recovery = 0.0
	assert(effect.should_draw_ship())
	effect.free()
	pass


static func bullets_always_fire_straight_up_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ship_position = Vector2(640.0, 648.0)
	effect.enemies.append({"id": "far-left", "label": "远", "x": 0.2, "depth": 0.2, "drift": 0.0, "color": Color.WHITE, "hit": 0.0})
	effect.enemies.append({"id": "near-right", "label": "近", "x": 0.75, "depth": 0.8, "drift": 0.0, "color": Color.WHITE, "hit": 0.0})
	effect.append_straight_bullet(effect.ship_position)
	var velocity := Vector2(float(effect.bullets[0]["vx"]), float(effect.bullets[0]["vy"]))
	assert(velocity.is_equal_approx(Vector2.UP * RetroShooter.BULLET_SPEED))
	assert(effect.bullets[0]["target_id"] == "near-right")
	effect.free()
	pass


static func straight_bullet_never_changes_horizontal_position_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ship_position = Vector2(640.0, 648.0)
	effect.append_straight_bullet(effect.ship_position)
	var original_x := float(effect.bullets[0]["x"])
	for frame in range(10):
		effect.update_bullets(1.0 / 60.0)
		assert(is_equal_approx(float(effect.bullets[0]["x"]), original_x))
	effect.free()
	pass


static func ship_moves_toward_target_at_constant_speed_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ship_position = Vector2(300.0, 648.0)
	effect.enemies.append({"id": "target", "label": "目标", "x": 0.8, "depth": 1.0, "drift": 0.0, "color": Color.WHITE, "hit": 0.0})
	var first_x := effect.ship_position.x
	effect.update_ship(0.1)
	var first_distance := effect.ship_position.x - first_x
	var second_x := effect.ship_position.x
	effect.update_ship(0.1)
	var second_distance := effect.ship_position.x - second_x
	assert(is_equal_approx(first_distance, RetroShooter.SHIP_MOVE_SPEED * 0.1))
	assert(is_equal_approx(second_distance, first_distance))
	effect.free()
	pass


static func firing_is_rate_limited_and_alternates_cannons_test() -> void:
	var effect := RetroShooter.new()
	effect.ship_position = Vector2(500.0, 600.0)
	effect.shoot()
	assert(effect.bullets.size() == 1)
	assert(is_equal_approx(float(effect.bullets[0]["x"]), 491.0))
	assert(is_equal_approx(effect.shot_cooldown, RetroShooter.FIRE_INTERVAL))
	effect.shoot()
	assert(effect.bullets.size() == 2)
	assert(is_equal_approx(float(effect.bullets[1]["x"]), 509.0))
	effect.free()
	pass


static func bullet_fades_before_reaching_horizon_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	var horizon := effect.size.y * 0.5
	assert(is_equal_approx(effect.bullet_visibility(horizon, 1.0), 0.0))
	assert(effect.bullet_visibility(horizon + RetroShooter.BULLET_HORIZON_FADE_DISTANCE * 0.5, 1.0) < 1.0)
	assert(is_equal_approx(effect.bullet_visibility(horizon + RetroShooter.BULLET_HORIZON_FADE_DISTANCE, 1.0), 1.0))
	assert(effect.bullet_visibility(horizon + 200.0, 0.01) < 1.0)
	effect.free()
	pass


static func bullets_are_bounded_test() -> void:
	var effect := RetroShooter.new()
	for index in RetroShooter.MAX_BULLETS + 5:
		effect.append_straight_bullet(Vector2(float(index), 600.0))
	assert(effect.bullets.size() == RetroShooter.MAX_BULLETS)
	effect.free()
	pass


static func manual_direction_overrides_automatic_targeting_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ship_position = Vector2(640.0, 648.0)
	effect.ship_target_x = 0.2
	var start := effect.ship_position
	effect.update_ship_motion(0.1, Vector2.RIGHT)
	assert(effect.manual_control_active)
	assert(effect.ship_position.x > start.x)
	assert(is_equal_approx(effect.ship_position.y, start.y))
	assert(effect.can_fire_at_target())
	var released_position := effect.ship_position
	effect.update_ship_motion(0.1, Vector2.ZERO)
	assert(effect.manual_control_active)
	assert(effect.ship_position.is_equal_approx(released_position))
	assert(is_equal_approx(effect.manual_control_cooldown, RetroShooter.AUTO_CONTROL_DELAY - 0.1))
	effect.update_ship_motion(RetroShooter.AUTO_CONTROL_DELAY - 0.1, Vector2.ZERO)
	assert(not effect.manual_control_active)
	assert(effect.ship_position.x < released_position.x)
	effect.free()
	pass


static func repeated_manual_input_resets_auto_control_delay_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ship_position = Vector2(640.0, 648.0)
	effect.update_ship_motion(0.1, Vector2.LEFT)
	effect.update_ship_motion(2.0, Vector2.ZERO)
	assert(is_equal_approx(effect.manual_control_cooldown, 1.0))
	effect.update_ship_motion(0.1, Vector2.RIGHT)
	assert(is_equal_approx(effect.manual_control_cooldown, RetroShooter.AUTO_CONTROL_DELAY))
	effect.free()
	pass


static func auto_control_delay_uses_real_delta_when_movement_is_capped_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ship_position = Vector2(640.0, 648.0)
	effect.update_ship_motion(0.05, Vector2.RIGHT, 0.2)
	for frame in range(14):
		effect.update_ship_motion(0.05, Vector2.ZERO, 0.2)
	assert(effect.manual_control_active)
	effect.update_ship_motion(0.05, Vector2.ZERO, 0.2)
	assert(not effect.manual_control_active)
	effect.free()
	pass


static func ending_salvo_stays_below_horizon_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ship_position = Vector2(640.0, 648.0)
	effect.fire_salvo(5)
	assert(effect.bullets.size() == 5)
	for bullet: Dictionary in effect.bullets:
		assert(float(bullet["y"]) >= effect.size.y * 0.5 + 24.0)
	effect.free()
	pass


static func manual_control_stays_inside_combat_area_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ship_position = Vector2(10.0, 710.0)
	effect.update_ship_motion(1.0, Vector2(-1.0, 1.0))
	assert(is_equal_approx(effect.ship_position.x, RetroShooter.SHIP_EDGE_MARGIN))
	assert(is_equal_approx(effect.ship_position.y, effect.size.y - RetroShooter.SHIP_BOTTOM_MARGIN))
	effect.ship_position = Vector2(640.0, 400.0)
	effect.update_ship_motion(1.0, Vector2.UP)
	assert(is_equal_approx(effect.ship_position.y, effect.size.y * 0.5 + RetroShooter.SHIP_HORIZON_MARGIN))
	effect.free()
	pass


static func automatic_fire_waits_until_ship_is_aligned_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ship_position = Vector2(200.0, 648.0)
	var enemy := {"id": "target", "label": "long-target", "x": 0.75, "depth": 0.7, "drift": 0.0, "color": Color.WHITE, "hit": 0.0}
	effect.enemies.append(enemy)
	assert(not effect.can_fire_at_target())
	effect.ship_position.x = effect.enemy_position(enemy).x
	assert(effect.can_fire_at_target())
	effect.enemies.clear()
	assert(effect.can_fire_at_target())
	effect.free()
	pass


static func enemy_hit_radius_uses_actual_font_width_test() -> void:
	var effect := RetroShooter.new()
	var narrow := {"label": "i", "depth": 0.7}
	var wide := {"label": "internationalization", "depth": 0.7}
	assert(effect.enemy_hit_radius(wide) > effect.enemy_hit_radius(narrow))
	effect.free()
	pass


static func shooting_creates_muzzle_flash_and_recoil_test() -> void:
	var effect := RetroShooter.new()
	effect.ship_position = Vector2(500.0, 600.0)
	effect.shoot()
	assert(effect.muzzle_flashes.size() == 1)
	assert(is_equal_approx(effect.recoil, 1.0))
	effect.update_muzzle_flashes(RetroShooter.MUZZLE_FLASH_DURATION)
	assert(effect.muzzle_flashes.is_empty())
	effect.free()
	pass


static func enemy_spawn_and_target_lock_have_intro_timing_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.append_enemy("intro", "出现", 0.7)
	assert(is_equal_approx(float(effect.enemies[0]["spawn_age"]), 0.0))
	effect.update_enemies(0.1)
	assert(is_equal_approx(float(effect.enemies[0]["spawn_age"]), 0.1))
	effect.retarget_ship()
	assert(effect.target_enemy_id == "intro")
	assert(is_equal_approx(effect.target_lock_age, 0.0))
	effect.free()
	pass


static func grazing_bullet_sparks_without_destroying_enemy_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	var enemy := {"id": "graze", "label": "擦", "x": 0.5, "depth": 0.5, "drift": 0.0, "color": Color.ORANGE, "hit": 0.0, "spawn_age": 1.0}
	effect.enemies.append(enemy)
	var position := effect.enemy_position(enemy)
	var radius := effect.enemy_hit_radius(enemy)
	var bullet := {"grazed_ids": {}}
	effect.handle_bullet_grazes(Vector2(position.x + radius + 4.0, position.y + 30.0), Vector2(position.x + radius + 4.0, position.y - 30.0), bullet)
	assert(effect.enemies.size() == 1)
	assert(effect.particles.size() == 5)
	assert(float(effect.enemies[0]["hit"]) > 0.0)
	effect.free()
	pass


static func collision_creates_grid_shock_test() -> void:
	var effect := RetroShooter.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ship_position = Vector2(640.0, 648.0)
	effect.enemies.append({"id": "ram", "label": "撞", "x": 0.5, "depth": 1.0, "drift": 0.0, "color": Color.ORANGE, "hit": 0.0, "spawn_age": 1.0})
	effect.update_enemies(0.0)
	assert(effect.grid_shocks.size() == 1)
	effect.update_grid_shocks(RetroShooter.GRID_SHOCK_DURATION)
	assert(effect.grid_shocks.is_empty())
	effect.free()
	pass


static func ship_color_uses_theme_accent_without_hud_test() -> void:
	var effect := RetroShooter.new()
	var expected := VisualColor.appearance_color(ThemeColor.accent_theme_color())
	effect.manual_control_active = false
	assert(effect.visual_theme_color().is_equal_approx(expected))
	effect.manual_control_active = true
	effect.manual_control_cooldown = RetroShooter.AUTO_CONTROL_DELAY
	assert(effect.visual_theme_color().is_equal_approx(expected))
	effect.free()
	pass


static func sun_uses_hot_core_and_lower_shutter_bands_test() -> void:
	var effect := RetroShooter.new()
	var top := effect.sun_gradient_color(0.0)
	var bottom := effect.sun_gradient_color(1.0)
	assert(top.r > bottom.r)
	assert(top.g > bottom.g)
	assert(effect.sun_band_color(0.30).a == 0.0)
	assert(effect.sun_band_color(0.55).a > 0.0)
	assert(effect.sun_band_color(0.62).a == 0.0)
	effect.free()
	pass
