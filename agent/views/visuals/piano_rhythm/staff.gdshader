shader_type canvas_item;
render_mode unshaded;

#include "staff.gdshaderinc"

varying vec4 profile;
varying float band_y;
varying vec3 silk;

void vertex() {
	float u = UV.x;
	Staff staff = staff_at(u);
	float top = min(staff.y - 3.0 * staff.space, staff.counterpoint - 24.0 * unit);
	float bottom = max(staff.y + 3.0 * staff.space, staff.counterpoint + 24.0 * unit);
	band_y = mix(top - 50.0 * unit, bottom + 50.0 * unit, UV.y);
	VERTEX = vec2(u * span.x, band_y);
	profile = vec4(staff.y, staff.space, staff.counterpoint, staff.energy);
	silk = spectrum(u);
}

void fragment() {
	float u = UV.x;
	float y = band_y - profile.x;
	float space = max(profile.y, 0.001);
	float intensity = profile.w;
	float threads = y / space;
	float line_id = clamp(floor(threads + 0.5), -2.0, 2.0);
	float dist = abs(y - space * line_id);
	float aa = max(fwidth(band_y - profile.x), 1.0);
	float glint = pow(0.5 + 0.5 * sin(u * 17.0 - 2.2 * motion + threads * 0.64), 5.0);
	float weight = 0.75 + 0.18 * cos(u * 23.0 + motion + line_id * 0.72);
	float core = bell(dist / (0.51 * aa + 0.33 * unit));
	float sheen = bell(dist / (aa + 2.9 * unit));
	float haze = bell(y / (2.1 * space + 10.0 * unit));
	float light = (0.31 + glint * 0.36 + intensity * 0.45 + swell * 0.11) * weight;
	float score = core * light + sheen * light * 0.26 + haze * (0.054 + intensity * 0.088);
	vec3 pearl = mix(silk, vec3(1.0), daylight ? 0.0 : 0.26 + 0.32 * core + 0.24 * intensity);
	vec3 ink = mix(silk, pearl, 0.3 + core * 0.7);

	// Each turn of the accompanying ribbon separates into illuminated hair-thin fibres.
	float counter = band_y - profile.z;
	float aperture = 0.5 + 0.5 * sin(u * 12.7 - motion * 0.82);
	float radius = unit * (6.0 + 32.0 * aperture) * (1.0 - 0.86 * resolve);
	float k = counter / radius;
	float fold = 0.72 * sin(k * 2.85 + 2.0 * motion - u * 29.0);
	float turn = k * 6.3 + fold;
	float freq = fwidth(turn);
	float fibre = abs(fract(turn) - 0.5) / max(0.001, freq);
	float weave = (bell(fibre * 1.65) * (1.0 - smoothstep(0.25, 0.83, freq)) + 0.13) * bell(k * 1.29);
	float edge = (counter - 0.78 * radius * sin(u * 15.0 - motion)) / unit;
	float arc = bell(edge * 1.14) + 0.19 * bell(edge * 0.19);
	float sparks = pow(0.5 + 0.5 * cos(u * 28.0 - 2.8 * motion + k * 1.55), 6.0);
	float veil = (weave * (0.19 + sparks * 0.19) + arc * (0.38 + sparks * 0.46) + 0.034 * bell(k * 0.70));
	vec3 warm = mix(gold, silk, 0.34 + 0.32 * cos(u * 8.0 + motion * 0.3));
	if (!daylight) {
		warm = mix(warm, vec3(1.0, 0.93, 0.78), 0.28 * arc);
	}
	float alpha = score + veil;
	vec3 tint = (ink * score + warm * veil) / max(alpha, 0.001);
	float reveal = smoothstep(0.06, 0.56, clock - abs(u - 0.5) * 0.58);
	float boundary = abs(u - 0.5) - (0.66 - 0.79 * resolve);
	float fade = reveal * smoothstep(0.0, 26.0 * unit, band_y) * (1.0 - smoothstep(-0.04, 0.06, boundary));
	float fold_light = bell(boundary * 14.5) * resolve;
	alpha += fold_light * haze * 0.72;
	tint = mix(tint, finale, min(1.0, 2.0 * fold_light));
	COLOR = vec4(tint, COLOR.a * fade * min(0.94, alpha * (daylight ? 1.24 : 1.0)));
}
