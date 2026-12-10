shader_type canvas_item;

// Post-process "paper fire": every tool zone burns a hole through the screen with a
// white-hot rim, licking flame tongues, glowing char cracks, rising sparks and heat haze.
// One end-of-run burn front sweeps the whole surface away from the bottom edge upward.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform int zone_count = 0;
// xy = screen UV center, z = radius in viewport-height units, w = dissolve progress.
uniform vec4 zones[6];
// x = red error amount, y = noise seed, z = active, w = failed.
uniform vec4 zone_fx[6];
// x = seconds since ignition, y = seconds since completion (-1 = none), z = 1 when successful.
uniform vec4 zone_fx2[6];
uniform float end_progress = 0.0;
uniform float end_red = 0.0;
// Steady ember drift density across the whole screen while a run is active.
uniform float ambient_embers : hint_range(0.0, 1.0) = 0.0;
uniform float time = 0.0;
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
uniform vec4 bg_color : source_color = vec4(0.08, 0.08, 0.09, 1.0);
uniform vec4 ash_color : source_color = vec4(0.55, 0.5, 0.45, 1.0);
uniform vec4 scorch_color : source_color = vec4(0.04, 0.03, 0.03, 1.0);
uniform vec4 ember_color : source_color = vec4(1.0, 0.55, 0.2, 1.0);
uniform vec4 ember_core : source_color = vec4(1.0, 0.86, 0.55, 1.0);
uniform vec4 error_color : source_color = vec4(1.0, 0.3, 0.25, 1.0);

const vec2 WIND = vec2(0.87, -0.49);
const float SPARK_CELL = 24.0;
const float BURN_SPEED = 1.32;
// Char cracks only glow while the char is fresh; older ash cools to plain soot.
const float CRACK_REACH = 0.6;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}


vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}


float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}


float fbm3(vec2 p) {
	float sum = 0.0;
	float amp = 0.5;
	for (int octave = 0; octave < 3; octave++) {
		sum += value_noise(p) * amp;
		p = p * 2.03 + vec2(11.7, 5.3);
		amp *= 0.5;
	}
	return sum / 0.875;
}


// Cellular edges, warped and per-cell jittered: the angular filament network of
// dried, burnt paper rather than a regular tile grid.
float crack_field(vec2 p) {
	p += (vec2(value_noise(p * 0.53), value_noise(p * 0.47 + 7.7)) - 0.5) * 1.5;
	vec2 ip = floor(p);
	vec2 fp = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = 0.15 + hash22(ip + g) * 0.7;
			vec2 r = g + o - fp;
			float dd = dot(r, r);
			if (dd < d1) {
				d2 = d1;
				d1 = dd;
			} else if (dd < d2) {
				d2 = dd;
			}
		}
	}
	float edge = sqrt(d2) - sqrt(d1);
	float line = 1.0 - smoothstep(0.012, 0.075, edge);
	return line * (0.2 + 0.8 * hash12(ip * 3.1 + 7.0));
}


// Additive light on dark themes; on light themes the fire paints over the page instead, where
// adding light would only saturate to white. Squaring the paint amount keeps the soft glow
// subtle and the burning edge crisp.
vec3 emit(vec3 base, vec3 fire, float amount) {
	float coverage = clamp(amount, 0.0, 1.0);
	vec3 additive = base + fire * amount;
	vec3 painted = mix(base, fire, coverage * coverage);
	return mix(additive, painted, light_mode);
}


// Rising embers. Each grid cell owns one looping spark; only cells that can reach this
// pixel are tested, and the dot is stretched vertically into a motion streak.
// The layer returns a color plus its own coverage so both the additive (dark) and the
// painted (light) composition keep the sparks legible.
vec3 spark_layer(vec2 p, float density, float red, out float coverage) {
	vec3 sum = vec3(0.0);
	coverage = 0.0;
	vec2 cell = floor(p / SPARK_CELL);
	for (int j = 0; j < 2; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 id = cell + vec2(float(i), float(j));
			if (hash12(id + 13.0) > density) {
				continue;
			}
			vec2 rnd = hash22(id + 3.7);
			float speed = 30.0 + 82.0 * rnd.x;
			float cycle = 0.8 + 0.7 * rnd.y;
			float phase = fract(time / cycle + hash12(id + 9.1));
			vec2 origin = (id + 0.15 + hash22(id + 1.9) * 0.7) * SPARK_CELL;
			vec2 drift = WIND * (10.0 + 22.0 * hash12(id + 5.3));
			vec2 pos = origin + drift * phase + vec2(sin(phase * 6.0 + rnd.x * 6.28) * 5.0, -speed * phase * cycle);
			vec2 local = p - pos;
			local.y *= 0.45;
			float dist = length(local);
			float radius = mix(1.9, 0.4, phase);
			float core = smoothstep(radius, 0.0, dist);
			float halo = exp(-dist * dist / max(radius * radius * 3.2, 0.06));
			float life = 1.0 - phase;
			vec3 col = mix(ember_core.rgb, ember_color.rgb, smoothstep(0.0, 0.22, phase));
			col = mix(col, mix(error_color.rgb, ember_color.rgb, 0.1), red * 0.7);
			col = mix(col, ash_color.rgb * 0.8, smoothstep(0.7, 1.0, phase));
			float weight = (core * 1.05 + halo * 0.22) * life * life * life;
			sum += col * weight;
			coverage += weight;
		}
	}
	return sum / max(coverage, 1e-4);
}


void fragment() {
	vec2 viewport_px = vec2(1.0) / SCREEN_PIXEL_SIZE;
	float aspect = viewport_px.x / viewport_px.y;
	vec2 uv = SCREEN_UV;
	vec2 p = uv * viewport_px;

	// Layered burn fields, all in 0..1.
	float charred = 0.0;
	float char_depth = 0.0;
	float soot = 0.0;
	float spill = 0.0;
	float halo = 0.0;
	float rim = 0.0;
	float core = 0.0;
	float tongues = 0.0;
	float cracks = 0.0;
	float smoke = 0.0;
	float inner_heat = 0.0;
	float emission = 0.0;
	float flash = 0.0;
	float bloom = 0.0;
	float red = 0.0;
	float seed = 0.0;
	vec2 haze = vec2(0.0);

	for (int index = 0; index < 6; index++) {
		if (index >= zone_count) {
			break;
		}
		vec4 zone = zones[index];
		vec4 fx = zone_fx[index];
		vec4 stage = zone_fx2[index];
		vec2 q = (uv - zone.xy) * vec2(aspect, 1.0) / max(zone.z, 0.0001);
		float d = length(q);
		if (d > 2.1) {
			continue;
		}
		float zseed = fx.y;
		float flicker = 0.85 + 0.15 * sin(time * 7.3 + zseed * 31.0);
		// Slow turbulence makes the front breathe; finer noise keeps the edge ragged.
		float turb = fbm3(q * 2.7 + vec2(zseed * 17.3, -time * 0.42));
		float edge = fbm3(q * 6.5 + vec2(zseed * 41.0, -time * 1.1));
		float age = zone.w - (d * 0.8 + (turb - 0.5) * 0.34 + (edge - 0.5) * 0.17);
		// Some stretches of the rim run hotter than others, so the fire never looks stamped.
		float hotspot = smoothstep(0.25, 0.85, value_noise(q * 3.4 + vec2(-time * 0.9, zseed * 12.0)));
		float heat = 0.42 + 0.75 * hotspot;

		float zspill = exp(-abs(age) / 0.24);
		float zhalo = exp(-abs(age) / 0.12) * (0.55 + 0.45 * hotspot);
		float zrim = exp(-abs(age) / (0.042 + 0.022 * turb)) * heat * flicker;
		float zcore = exp(-abs(age) / 0.015) * (0.35 + 0.9 * hotspot) * flicker;
		float zchar = smoothstep(-0.012, 0.07, age);
		float ztongue = 0.0;
		float zcrack = 0.0;
		if (age < 0.06 && age > -0.32) {
			vec2 tq = q * vec2(5.4, 8.6) + vec2(zseed * 23.0, -time * 2.3);
			float tn = fbm3(tq + fbm3(tq * 1.9) * 0.35);
			ztongue = smoothstep(0.5, 0.85, tn) * smoothstep(-0.3, -0.03, age) * (1.0 - smoothstep(-0.04, 0.06, age)) * (0.5 + 0.9 * hotspot);
		}
		if (age > 0.01 && age < CRACK_REACH) {
			// Fresh char still glows; the deeper paper has already cooled to plain soot.
			float freshness = smoothstep(0.34, 0.0, age);
			zcrack = crack_field(q * 8.0 + vec2(zseed * 37.0, zseed * 11.0)) * freshness * (0.35 + 0.65 * hotspot);
		}

		if (abs(age) < 0.85) {
			vec2 sq = q * 1.9 + vec2(zseed * 5.0, time * 0.55);
			float sn = fbm3(sq + fbm3(sq * 1.7) * 0.45);
			smoke = max(smoke, smoothstep(0.46, 0.86, sn) * smoothstep(-0.9, 0.12, age) * (1.0 - smoothstep(0.0, 0.08, age)) * (0.35 + 0.65 * smoothstep(0.6, -1.1, q.y)));
		}
		if (zrim >= rim) {
			red = fx.x;
			seed = zseed;
		}
		charred = max(charred, zchar);
		char_depth = max(char_depth, smoothstep(0.0, 0.4, age));
		inner_heat = max(inner_heat, exp(-max(age, 0.0) * 5.5) * zchar);
		// Slow ember bed: warm patches still breathing inside the cooled char.
		float patina = value_noise(q * 4.5 + vec2(zseed * 9.0, -time * 0.18));
		inner_heat = max(inner_heat, smoothstep(0.52, 0.95, patina) * zchar * 0.62);
		// Soot fingers chewing outward from the burn line.
		float finger = 0.35 + 0.65 * fbm3(q * 4.2 + vec2(zseed * 19.0, -time * 0.3));
		soot = max(soot, smoothstep(-0.42, -0.02, age) * (1.0 - zchar) * finger);
		spill = max(spill, zspill);
		halo = max(halo, zhalo);
		rim = max(rim, zrim);
		core = max(core, zcore);
		tongues = max(tongues, ztongue);
		cracks = max(cracks, zcrack);
		emission = max(emission, (exp(-abs(age) / 0.3) * (0.3 + 0.4 * fx.z) + zcore * 0.5) * (0.7 + 0.3 * hotspot));
		// Heat haze refracts the living content around the front.
		haze += (q / max(d, 0.001)) * exp(-abs(age) / 0.1) * (0.35 + 0.65 * fx.z) * 3.4;

		// Ignition: a hot flash plus an expanding shock ring (x = seconds since ignition).
		float ignite_age = stage.x;
		if (ignite_age < 0.75) {
			float ring_radius = ignite_age * 3.0 + (turb - 0.5) * 0.32;
			float ring = exp(-pow((d - ring_radius) / 0.26, 2.0)) * (1.0 - smoothstep(0.0, 0.75, ignite_age));
			flash = max(flash, ring * 0.75 + exp(-ignite_age * 12.0) * smoothstep(1.3, 0.0, d) * 0.95);
			emission = max(emission, ring * 1.3 + exp(-ignite_age * 7.0) * 0.7);
		}
		// Completion: warm reformation bloom, or a red failure pulse (y = seconds since completion).
		float done_age = stage.y;
		if (done_age >= 0.0) {
			float success = stage.z;
			float settle = exp(-done_age * 4.2) * (1.0 - smoothstep(0.0, 1.1, done_age));
			float body = exp(-d * d * 1.5);
			bloom = max(bloom, settle * body * mix(0.5, 1.0, success));
			emission = max(emission, settle * body * 1.4);
			if (success < 0.5) {
				red = max(red, 1.0);
			}
		}
	}

	// End-of-run burn front: a slightly diagonal sweep from the bottom edge upward.
	if (end_progress > 0.0) {
		float depth = (1.0 - uv.y) * 0.85 + uv.x * 0.15;
		float warp = (fbm3(vec2(uv.x * 3.4, time * 0.35) + 4.0) - 0.5) * 0.26;
		float eage = end_progress * BURN_SPEED - (depth + warp);
		float eflicker = 0.85 + 0.15 * sin(time * 8.1 + uv.x * 11.0);
		float ehot = smoothstep(0.2, 0.8, value_noise(vec2(uv.x * 5.0 - time * 1.4, 2.7)));
		float eheat = 0.5 + 0.7 * ehot;
		float erim = exp(-abs(eage) / 0.05) * eheat * eflicker;
		float ecore = exp(-abs(eage) / 0.016) * (0.4 + 0.85 * ehot) * eflicker;
		float ehalo = exp(-abs(eage) / 0.12) * (0.55 + 0.45 * ehot);
		float espill = exp(-abs(eage) / 0.24);
		float echar = smoothstep(-0.012, 0.06, eage);
		if (eage < 0.05 && eage > -0.5) {
			vec2 tq = vec2(uv.x * 19.0, uv.y * 12.0) + vec2(0.0, -time * 2.8);
			float tn = fbm3(tq + fbm3(tq * 1.8) * 0.4);
			float etongue = smoothstep(0.5, 0.88, tn) * smoothstep(-0.2, -0.02, eage) * (1.0 - smoothstep(-0.03, 0.05, eage));
			tongues = max(tongues, etongue * (0.5 + 0.9 * ehot));
		}
		if (eage > 0.01 && eage < 0.2) {
			float eq_ridge = crack_field(vec2(uv.x * aspect, uv.y) * 30.0 + vec2(time * 0.06, 0.0));
			cracks = max(cracks, eq_ridge * smoothstep(0.12, 0.0, eage) * eflicker * 0.22);
		}
		if (erim >= rim) {
			red = max(red, end_red);
			seed = 17.0;
		}
		charred = max(charred, echar);
		char_depth = max(char_depth, smoothstep(0.0, 0.35, eage));
		soot = max(soot, smoothstep(-0.4, -0.02, eage) * (1.0 - echar) * (0.4 + 0.6 * ehot));
		spill = max(spill, espill);
		halo = max(halo, ehalo);
		rim = max(rim, erim);
		core = max(core, ecore);
		emission = max(emission, (exp(-abs(eage) / 0.14) + ecore * 0.5) * 0.75);
		inner_heat = max(inner_heat, exp(-max(eage, 0.0) * 5.0) * echar);
		haze += vec2(0.0, -1.0) * exp(-abs(eage) / 0.11) * 3.6;
	}

	// Ambient embers drift across the whole screen for as long as the run lasts, so the effect
	// never blinks out between tools; fire only adds to that floor.
	emission = max(emission, ambient_embers);

	// Untouched pixels skip the whole composite: only the plain screen sample is needed.
	float burn_activity = charred + soot + rim + tongues + cracks + emission + flash + bloom + smoke + halo + spill;
	vec3 result = texture(screen_texture, uv).rgb;
	if (burn_activity >= 0.002) {
		vec3 error_heat = mix(ember_core.rgb, error_color.rgb, 0.75);
		vec3 fire_mid = mix(ember_color.rgb, ember_core.rgb, 0.5);
		vec3 fire = mix(fire_mid, ember_core.rgb, clamp(core, 0.0, 1.0));
		fire = mix(fire, error_heat, red * 0.85);
		vec3 ember_tint = mix(mix(ember_color.rgb, ember_core.rgb, 0.4), error_heat, red * 0.8);

		// Wide, soft layers stay quieter on a light page; only the burning edge keeps full weight.
		float soft = mix(1.0, 0.5, light_mode);

		// Screen, refracted by the local heat gradient. Without haze the plain sample stands.
		vec3 source = result;
		if (dot(haze, haze) > 1e-4) {
			vec2 haze_uv = clamp(uv + haze * SCREEN_PIXEL_SIZE, vec2(0.0), vec2(1.0));
			source = texture(screen_texture, haze_uv).rgb;
		}
		result = source;

		// Soot stains the surviving content around the front.
		float stain = mix(1.0, 0.3, light_mode);
		if (soot > 0.002) {
			float soot_grain = 0.55 + 0.45 * value_noise(p * 0.05 + seed * 9.0);
			result = mix(result, mix(scorch_color.rgb, result * 0.45, 0.4), soot * 0.6 * soot_grain * stain);
		}

		// Smoke drifts up off the burn line and softens the page behind it.
		if (smoke > 0.002) {
			result = mix(result, mix(ash_color.rgb, result, 0.5) * 1.05, smoke * 0.15 * stain);
		}

		// Charred paper: near black, warm, with a faint ghost of what burned. The deepest
		// core thins out so the hole still reads as consumed paper, not a painted disc.
		if (charred > 0.002) {
			float char_grain = 0.6 + 0.4 * fbm3(p * 0.075 + seed * 13.0);
			vec3 char_color = mix(scorch_color.rgb, bg_color.rgb, mix(0.16, 0.02, light_mode));
			char_color = mix(char_color, source * 0.16, mix(0.34, 0.16, light_mode));
			char_color *= mix(1.0, char_grain, 0.75);
			result = mix(result, char_color, charred * mix(0.97, 0.84, char_depth) * mix(1.0, 0.93, light_mode));
		}

		// Heat still bleeding in from the burning edge, then cooling embers and fresh cracks.
		result = emit(result, ember_tint, inner_heat * 0.11);
		result = emit(result, ember_tint, cracks * 0.85);
		result = emit(result, ember_tint, char_depth * 0.04 * (0.6 + 0.4 * sin(time * 2.1 + seed * 12.0)));

		// Firelight spills onto the surviving page, then the glow stack down to the white-hot line.
		result = emit(result, mix(ember_color.rgb, error_color.rgb, red * 0.6), spill * 0.022 * soft);
		result = emit(result, mix(ember_color.rgb, error_color.rgb, red * 0.6), halo * 0.22 * soft);
		result = emit(result, fire, rim * 1.05);
		result = emit(result, mix(fire, ember_core.rgb, 0.9), core * 1.35);
		result = emit(result, mix(ember_color.rgb, error_color.rgb, red * 0.75), tongues * soft);

		// Ignition flash and completion bloom.
		result = emit(result, mix(ember_color.rgb, ember_core.rgb, 0.35), flash * 1.35);
		result = emit(result, mix(ember_core.rgb, ember_color.rgb, 0.3), bloom * 0.8 + bloom * bloom * 0.6);

		// Sparks: fire-born embers, plus a faint ambient drift while the answer streams.
		if (emission > 0.02) {
			float spark_coverage = 0.0;
			vec3 spark_color = spark_layer(p, clamp(emission, 0.0, 1.0), red, spark_coverage);
			result = emit(result, spark_color, clamp(spark_coverage, 0.0, 1.0));
		}

		// A whisper of ash lifts the deepest char so it never reads as a flat hole.
		result = mix(result, mix(result, ash_color.rgb, 0.12), charred * 0.3);
	}

	COLOR = vec4(clamp(result, 0.0, 1.0), 1.0);
}
