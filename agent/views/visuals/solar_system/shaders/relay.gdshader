shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform vec3 planet;
uniform float signal_power;
uniform float glance;
uniform vec2 ephemeris[8];
varying vec3 local;
varying float finish;

void vertex() {
	local = VERTEX;
	finish = UV2.x;
}

float groove(float d, float width) {
	float px = max(0.0001, fwidth(d));
	return (1.0 - smoothstep(width - px, width + px, abs(d))) * min(1.0, 2.0 * width / px);
}

void fragment() {
	int kind = int(finish + 0.5);
	vec3 sun = normalize(VIEW_MATRIX[3].xyz - VERTEX);
	vec3 globe = normalize((VIEW_MATRIX * vec4(planet, 1.0)).xyz - VERTEX);
	vec3 n = normalize(NORMAL);
	if (dot(n, VIEW) < 0.0) {
		n = -n;
	}
	vec3 color = vec3(0.49, 0.53, 0.60);
	vec3 specular = vec3(1.0);
	float gloss = 76.0;
	float cavity = 1.0;
	vec3 glow = vec3(0.0);
	if (kind == 0) {
		// Ceramic reflector. The seams meet at the central feed and light
		// falls away inside the bowl behind the feed's three support arms.
		float radius = length(UV);
		float angle = atan(UV.y, UV.x);
		float ribs = groove(sin(angle * 12.0) * radius, 0.037);
		float bands = groove(sin((radius + 0.031) * 14.0), 0.052);
		float bolts = groove(sin(angle * 36.0), 0.082) * groove(radius - 0.956, 0.008);
		float shadow = groove(sin(1.5 * angle) * radius, 0.019) * (1.0 - smoothstep(0.761, 0.81, radius));
		color = vec3(0.76, 0.751, 0.717) * (1.0 - 0.34 * ribs - 0.27 * bands - 0.66 * bolts);
		cavity = (0.55 + radius * 0.41 - shadow * 0.34) * smoothstep(0.034, 0.24, radius);
		specular *= 0.46;
		gloss = 48.0;
	} else if (kind == 1) {
		// Wrinkled multilayer insulation. Take slopes in screen space to
		// follow the folds across the angled sides of the instrument bay.
		vec2 q = vec2(local.x + 0.839 * local.y, local.z - 0.617 * local.y);
		float foil = texture(field, q * 0.67).r;
		float ripple = texture(field, q * 2.41 + 0.118 * foil).r;
		float seam = texture(field, 4.2 * q + vec2(0.083 * ripple, 0.27)).r;
		float r = cos(16.0 * foil + 7.5 * ripple + 4.3 * seam);
		vec3 dx = normalize(dFdx(VERTEX));
		vec3 dy = normalize(dFdy(VERTEX));
		float slope = 0.0026 / max(0.0027, length(fwidth(local)));
		n = normalize(n + slope * (dFdx(r) * dx + dFdy(r) * dy));
		color = vec3(1.0, 0.58, 0.113) * (0.11 + 0.68 * foil + 0.85 * ripple + 0.33 * r);
		glow = vec3(1.0, 0.54, 0.11) * (0.13 * r + 0.14) * (0.36 + 1.49 * seam);
		specular = vec3(1.0, 0.74, 0.30);
		gloss = 22.0;
	} else if (kind == 2) {
		float satin = texture(field, local.xz * 7.5 + local.y).r;
		color *= 0.81 + 0.42 * satin;
		specular *= 0.72 + satin * 0.51;
		gloss = 61.0;
	} else if (kind == 3) {
		color = vec3(0.068, 0.078, 0.105);
		specular *= 0.30;
	} else if (kind == 4) {
		float radius = length(UV);
		glow = vec3(0.035, 0.35, 0.71) * (0.35 + 0.41 * sin(radius * 18.0) + 0.17 * radius);
		color = vec3(0.006, 0.019, 0.052);
		gloss = 165.0;
	} else if (kind == 5) {
		// The two brass plates carry the same moving orrery. A blue
		// stone marks home. Keep the engraving stable at grazing angles.
		float radius = length(UV);
		float angle = atan(UV.y, UV.x);
		float aa = max(0.002, 0.61 * fwidth(radius));
		float dials = groove(radius - 0.91, 0.009) + groove(radius - 0.98, 0.007);
		float ticks = groove(sin(angle * 32.0), 0.17) * smoothstep(0.90, 0.92, radius);
		float north = groove(sin(angle * 4.0), 0.068) * smoothstep(0.87, 0.89, radius);
		float orbits = 0.0;
		float stones = 0.0;
		float bevel = 0.0;
		float blue = 0.0;
		float highlight = 0.0;
		float relief = 0.0;
		for (int i = 0; i < 8; i++) {
			orbits += groove(radius - length(ephemeris[i]), 0.006);
			vec2 offset = UV - ephemeris[i];
			float r = i == 2 ? 0.044 : (i == 4 || i == 5 ? 0.041 : 0.028);
			float dist = length(offset);
			float stone = 1.0 - smoothstep(r - aa, r + aa, dist);
			bevel += 1.0 - smoothstep(r + 0.009 - aa, r + 0.009 + aa, dist);
			stones += stone;
			vec2 facet = offset / r;
			relief += max(0.0, 1.0 - dot(facet, facet));
			facet += vec2(-0.23, 0.39);
			highlight += exp(-dot(facet, facet) * 8.6) * stone;
			if (i == 5) {
				vec2 ellipse = vec2(dot(offset, vec2(0.94, 0.34)), dot(offset, vec2(-0.34, 0.94)) * 3.1);
				stones += 0.84 * groove(length(ellipse) - 0.069, 0.007);
			}
			if (i == 2) {
				blue = stone;
			}
		}
		float sun = 1.0 - smoothstep(0.076 - aa, 0.076 + aa, radius);
		sun += groove(sin(angle * 8.0), 0.21) * smoothstep(0.082, 0.096, radius) * (1.0 - smoothstep(0.11, 0.15, radius));
		float sheen = pow(abs(sin(angle + 1.2 * dot(n, VIEW) - 0.7)), 5.0);
		float light_ray = dot(UV, vec2(0.62, -0.78)) + glance;
		float sweep = exp(-light_ray * light_ray * 15.0);
		float grain = texture(field, 4.1 * UV + radius * 0.56).r;
		float metal = 0.37 + 0.63 * sheen + 0.26 * grain + 0.62 * sweep;
		vec3 brass = vec3(1.0, 0.61, 0.19) * metal;
		brass += vec3(0.38, 0.39, 0.29) * sweep * sheen;
		float cut = clamp(orbits * 0.82 + dials + ticks + north + bevel, 0.0, 1.0);
		brass = mix(brass, vec3(0.17, 0.059, 0.022), cut);
		brass = mix(brass, vec3(1.0, 0.89, 0.61) * (0.73 + relief), clamp(stones + sun, 0.0, 1.0));
		brass = mix(brass, vec3(0.021, 0.50, 1.0) * (0.35 + 1.28 * relief), blue);
		color = 0.51 * brass;
		glow = brass * 0.67 + vec3(0.71, 0.47, 0.24) * sun + vec3(0.92, 0.96, 1.0) * highlight;
		glow += vec3(0.01, 0.32, 0.84) * exp(-length(UV - ephemeris[2]) * 24.0);
		specular = vec3(0.49, 0.29, 0.13) * (1.0 - cut);
		gloss = 29.0;
	} else if (kind == 6) {
		glow = vec3(0.29, 0.96, 1.0) * (0.37 + signal_power);
	}
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float edge = pow(1.0 - facing, 4.0);
	float day = max(0.0, dot(n, sun));
	float fill = max(0.0, dot(n, globe));
	float bright = pow(max(dot(n, normalize(sun + VIEW)), 0.0), gloss);
	float bounce = pow(max(dot(n, normalize(globe + VIEW)), 0.0), 6.0);
	vec3 reflection = vec3(0.09, 0.38, 0.94) * (0.59 * fill + 0.68 * bounce);
	vec3 light = vec3(1.18, 1.084, 0.95) * (day + 0.22) + vec3(0.026, 0.081, 0.16);
	vec3 lit = color * (light + reflection);
	lit += specular * (vec3(1.0, 0.91, 0.74) * bright * 1.6 + reflection * 0.42);
	lit += 0.65 * edge * (vec3(0.46, 0.55, 0.69) + 0.42 * day);
	if (kind != 0 && kind != 6) {
		// The dish shadows the centre of the bus. Cool light reflected
		// from Neptune traces the edge of the structure on the dark side.
		float shadow = (1.0 - smoothstep(0.89, 1.06, length(local.xy))) * (1.0 - smoothstep(-0.36, 0.03, local.z));
		lit *= 1.0 - 0.36 * shadow * (1.0 - edge);
		lit += vec3(0.46, 0.17, 0.02) * shadow * (kind == 1 ? 0.62 : 0.0);
	}
	lit = lit * cavity + glow;
	vec3 above = max(lit - 0.63, vec3(0.0));
	ALBEDO = min(lit, vec3(0.63)) + 0.37 * (1.0 - exp(-above / 0.37));
}
