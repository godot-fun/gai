shader_type canvas_item;
render_mode blend_disabled;

uniform sampler2D field_tex : repeat_disable, filter_linear;
uniform sampler2D meter_tex : repeat_disable, filter_linear;
uniform bool daylight;
uniform float seconds;
uniform float response;
uniform float failure;

// Black iron, indigo, alizarin, vermilion, amber, gold.
vec3 iron(float t) {
	vec3 c = mix(vec3(0.003, 0.006, 0.036), vec3(0.055, 0.029, 0.26), smoothstep(0.0, 0.18, t));
	c = mix(c, vec3(0.325, 0.034, 0.465), smoothstep(0.12, 0.34, t));
	c = mix(c, vec3(0.76, 0.052, 0.32), smoothstep(0.27, 0.52, t));
	c = mix(c, vec3(1.0, 0.26, 0.046), smoothstep(0.45, 0.68, t));
	c = mix(c, vec3(1.0, 0.70, 0.035), smoothstep(0.60, 0.82, t));
	return mix(c, vec3(1.0, 0.923, 0.587), smoothstep(0.78, 1.0, t));
}

vec3 ice(float t) {
	vec3 c = mix(vec3(0.982, 0.986, 1.0), vec3(0.75, 0.905, 1.0), smoothstep(0.0, 0.19, t));
	c = mix(c, vec3(0.50, 0.59, 1.0), smoothstep(0.13, 0.32, t));
	c = mix(c, vec3(0.75, 0.29, 0.824), smoothstep(0.26, 0.47, t));
	c = mix(c, vec3(1.0, 0.265, 0.214), smoothstep(0.39, 0.66, t));
	c = mix(c, vec3(1.0, 0.65, 0.05), smoothstep(0.57, 0.81, t));
	return mix(c, vec3(1.0, 0.965, 0.65), smoothstep(0.74, 0.96, t));
}

vec4 halo(vec2 uv, vec2 cell, vec2 step_uv) {
	vec2 a = cell * step_uv;
	vec2 b = cell * vec2(-step_uv.y, step_uv.x);
	return 0.25 * (texture(field_tex, uv + a) + texture(field_tex, uv - a)
		+ texture(field_tex, uv + b) + texture(field_tex, uv - b));
}

void fragment() {
	vec2 cell = 1.0 / vec2(textureSize(field_tex, 0));
	vec4 field = texture(field_tex, UV);
	vec4 near = halo(UV, cell, vec2(1.25, 0.0));
	vec4 mid = halo(UV, cell, vec2(1.65, 1.65));
	vec4 far = halo(UV, cell, vec2(4.1, -1.2));
	vec2 y = vec2(0.0, cell.y);
	float detail = 0.228 * field.a
		+ 0.316 * (texture(field_tex, UV - y * 1.385).a + texture(field_tex, UV + y * 1.385).a)
		+ 0.070 * (texture(field_tex, UV - y * 3.23).a + texture(field_tex, UV + y * 3.23).a);
	float plume = dot(vec4(field.b, near.b, mid.b, far.b), vec4(0.39, 0.31, 0.2, 0.10));
	// A page scroll can warm thousands of pixels simultaneously. Meter both
	// reservoirs to avoid a full-frame flash while preserving small sources.
	vec2 ambient = texture(meter_tex, vec2(0.5)).rg;
	float load = dot(ambient, vec2(0.9, 1.1));
	float heat = (field.r * 0.86 + plume * 1.03) / (1.0 + 10.8 * max(0.0, load - 0.031));
	vec2 p = (UV - 0.5) * vec2(cell.y / cell.x, 1.0);
	vec2 flow = p * 5.0 + 0.32 * sin(p.yx * 8.0 + seconds * vec2(0.21, -0.32));
	float air = sin(flow.x + 0.53 * seconds) * cos(flow.y - 0.3 * seconds);
	float body = dot(vec3(field.g, near.g, mid.g), vec3(0.4, 0.35, 0.25));
	float base = 0.082 + 0.032 * air - 0.048 * dot(p, p);
	base += 0.077 * smoothstep(0.025, 0.32, body);
	base += (0.135 + response * 0.085) * smoothstep(0.001, 0.25, detail);
	// A little less resting contrast on bright paper avoids blue shadows
	// behind thin strokes. Transient sources still use the full ramp.
	base *= daylight ? 0.76 : 1.0;
	float t = base + (0.958 - base) * (1.0 - exp(-1.85 * heat));
	t += failure * 0.10 * smoothstep(0.04, 0.35, heat);
	// Leave headroom for the glyphs, including the gaps within a stroke.
	float protect = smoothstep(0.003, 0.095, detail);
	t = clamp(t, 0.0, 0.961);
	float exposed = mix(t, min(t, 0.30 + 0.216 * t), protect);
	vec3 color = daylight ? ice(t) : iron(exposed);
	if (daylight) {
		color = mix(color, vec3(1.0, 0.86, 0.9), 0.52 * protect * smoothstep(0.19, 0.42, t));
	}
	COLOR = vec4(color, t);
}
