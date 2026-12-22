shader_type spatial;
render_mode ambient_light_disabled;

#include "res://agent/views/visuals/black_rubiks_cube/StudioRig.gdshaderinc"

varying vec3 axis_x;
varying vec3 axis_y;
varying vec3 key_response;

void vertex() {
	// Spring wire carries 0.75 in the finish channel. UV.x follows the
	// helix centreline. Compress the pitch, keeping the wire section round.
	if (abs(COLOR.a - 0.75) < 0.02) {
		float compression = length(MODEL_MATRIX[1].xyz) / length(MODEL_MATRIX[0].xyz);
		VERTEX.y = UV.x + (VERTEX.y - UV.x) / compression;
		NORMAL.y *= compression;
		NORMAL = normalize(NORMAL);
	}
	axis_x = normalize(MODELVIEW_MATRIX[0].xyz);
	axis_y = normalize(MODELVIEW_MATRIX[1].xyz);
}

float softbox(float d, float half_width, float edge) {
	return 1.0 - smoothstep(half_width - edge, half_width + edge, abs(d));
}

float noise(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// In Compatibility, material inputs use sRGB, but light() accumulates
// radiance in linear space. Subtract the fill after decoding both terms.
vec3 linear_light(vec3 value) {
	return OUTPUT_IS_SRGB ? mix(value / 12.92, pow((value + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), value)) : value;
}

// Use the same coordinates as the cutter. Each successive groove has a
// slightly different depth. Filter out the finest cuts at viewing distance.
float brush(vec2 uv, float lathed, float aa) {
	float run = mix(uv.x, length(uv), lathed);
	float line = run * 231.0;
	float i = floor(line);
	float a = noise(vec2(i, 7.0));
	float b = noise(vec2(i + 1.0, 7.0));
	float cut = mix(a, b, smoothstep(0.1, 0.9, fract(line))) - 0.5;
	float fine = noise(floor(uv * 617.0)) - 0.5;
	float slide = run * 84.0 + 0.13 * sin(uv.y * 21.0);
	float coarse = mix(noise(vec2(floor(slide), 45.0)), noise(vec2(floor(slide) + 1.0, 45.0)), fract(slide)) - 0.5;
	return 0.112 * cut * (1.0 - smoothstep(0.0014, 0.006, aa))
		+ fine * 0.092 * (1.0 - smoothstep(0.00085, 0.003, aa))
		+ coarse * 0.066 * (1.0 - smoothstep(0.004, 0.016, aa));
}

// A common studio with finite-distance panels. Adjacent metal faces reflect
// the same strips while each tooth catches the light at its own angle.
void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 r = normalize(reflect(-VIEW, n) + 0.28 * world + vec3(light_shift, 0.0));
	vec3 stock = COLOR.rgb;
	float strength = max(stock.r, stock.b);
	float wall = smoothstep(-0.65, 0.85, r.y - 0.46 * r.x);
	float shade = smoothstep(-0.05, 0.46, r.z + 0.31 * r.y);
	float strip = softbox(r.x + 0.38 * r.y + 0.40, 0.106, 0.09);
	float lid = softbox(r.y - 0.56 * r.x - 0.41, 0.19, 0.18);
	float bounce = softbox(r.z - 0.39 * r.y + 0.23, 0.13, 0.092);
	float blade = softbox(r.y + 0.29 * r.x + 0.42, 0.041, 0.036);
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 4.0);
	float aa = max(length(fwidth(UV)), 0.0001);
	float lathed = 1.0 - smoothstep(0.04, 0.24, abs(COLOR.a - 0.5));
	float edge_cut = 1.0 - smoothstep(0.02, 0.25, COLOR.a);
	float grain = brush(UV, lathed, aa);
	// Polished end faces fan the light out along the circular tool path.
	vec3 half_plane = normalize(VIEW + vec3(vec2(-0.62, 0.76) - light_shift, 0.31));
	vec2 light = vec2(dot(half_plane, axis_x), dot(half_plane, axis_y));
	vec2 radial = UV / max(length(UV), 0.0001);
	float fan = abs(dot(light / max(0.07, length(light)), radial));
	float turn = lathed * (0.16 + 0.42 * pow(clamp(fan, 0.0, 1.0), 5.0));
	float silver = softbox(0.39 * r.x - r.y + 0.17, 0.036, 0.035);
	vec3 card = normalize(VIEW + vec3(vec2(0.36, 0.78) - light_shift, 0.43));
	vec2 axis = vec2(dot(card, axis_x), dot(card, axis_y));
	float reflection = 0.38 * pow(1.0 - clamp(abs(dot(axis / max(0.1, length(axis)), radial)), 0.0, 1.0), 5.0) * lathed;
	float room = 0.135 + 0.18 * wall + 0.075 * shade;
	float lights = 0.42 * strip + 0.39 * lid + 0.63 * bounce + 0.22 * blade + 0.23 * rim + 0.18 * silver;
	vec3 sheen = vec3(0.83, 0.91, 1.0) * (0.12 * strip + 0.17 * bounce) + vec3(0.97, 0.66, 0.44) * blade * 0.18;
	float cross_light = softbox(r.x - r.y * 0.54 - 0.42, 0.061, 0.057);
	float sky = smoothstep(-0.55, 0.79, 0.76 * r.z - 0.39 * r.x + 0.19 * r.y);
	vec3 fill = vec3(0.10, 0.127, 0.157) * (0.52 + 0.48 * sky) * (1.0 - smoothstep(0.095, 0.38, strength));
	float copper = smoothstep(0.01, 0.29, stock.r - stock.b);
	float glint = lathed * pow(clamp(fan, 0.0, 1.0), 21.0);
	vec3 alloy = mix(stock * vec3(0.959, 0.984, 1.024), stock * vec3(0.931, 0.974, 1.11), copper);
	float sweep = 0.48 + 0.52 * sin(4.3 * r.y - 2.3 * r.x);
	vec3 brushed = alloy * (0.78 + 0.22 * strength) * (1.0 + grain);
	ALBEDO = brushed;
	vec3 metal = brushed * ((room + lights) * 0.65 + turn * 0.63 + 0.093 * edge_cut) + sheen * strength;
	metal += vec3(0.90, 0.947, 1.0) * strength * (0.153 * glint + 0.093 * silver + 0.24 * reflection);
	metal += vec3(1.0, 0.58, 0.29) * strength * sweep * (0.089 + 0.092 * copper) * (wall + 0.15);
	metal *= mix(1.0, 0.864 + 0.18 * sweep, lathed);
	metal += cross_light * (vec3(0.096, 0.085, 0.067) * strength + 0.19 * brushed);
	// A long black flag breaks up broad reflections on bars and blades.
	// The narrow return along its lip is brightest on the bevels.
	float flag = r.y + r.x * 0.52 + 0.16;
	float cutout = softbox(flag, 0.095, 0.069);
	float highlight = softbox(flag + 0.102, 0.023, 0.022);
	metal *= 1.0 - 0.35 * cutout;
	metal += mix(vec3(0.72, 0.828, 1.0), vec3(1.0, 0.76, 0.55), copper) * strength
		* (highlight * 0.28 + edge_cut * 0.15 * silver);
	// Brush breakup moves with the stock. Only the small crest left by
	// the cutting tool turns the white edge of the bank into a glint.
	float cutter = mix(UV.x, length(UV), lathed);
	float grooves = sin(548.0 * cutter + 3.4 * grain);
	float finish = 1.0 - smoothstep(0.0031, 0.012, aa);
	float gleam = softbox(r.x + 0.51 * r.y - 0.18 - 0.04 * grain, 0.023, 0.021);
	float roll = pow(max(0.0, dot(n, half_plane)), 48.0);
	vec3 lamp = mix(vec3(0.75, 0.87, 1.0), vec3(1.0, 0.81, 0.54), copper);
	metal *= 1.0 + 0.059 * grooves * finish * (0.55 + turn + 0.4 * flag);
	metal += lamp * strength * (0.35 * gleam + 0.63 * roll) * (0.57 + 0.7 * edge_cut + 0.48 * turn);
	metal *= 0.739 + 0.19 * wall + 0.092 * sweep;
	vec3 reflected = reflect(-VIEW, n);
	float cone = smoothstep(0.016, 0.32, length(fwidth(reflected)));
	float roughness = mix(0.52 - 0.28 * edge_cut, 0.92, cone);
	vec3 light_box = studio_return(reflected, world, roughness, vec3(0.0));
	metal += light_box * mix(brushed, vec3(strength), 0.32) * (0.37 + 0.30 * edge_cut + 0.12 * glint);
	// Retain colour in the specular peaks, especially on nickel and brass.
	float peak = max(metal.r, max(metal.g, metal.b));
	metal /= 1.0 + 0.78 * max(peak - 0.8, 0.0);
	// The reflected strip stays visible on edges facing the rim light.
	// Only the contribution from the overhead key can be occluded.
	EMISSION = metal * (0.36 + 0.42 * rim) + fill;
	key_response = linear_light(metal + fill) - linear_light(EMISSION);
	// The reflected camera looks through the smoked glass from behind.
	// Rear faces see the pale bounce under the train, not the front key.
	if (INV_VIEW_MATRIX[2].z < 0.0) {
		EMISSION = metal * 0.74 + brushed * (0.32 + 0.32 * turn) + fill;
		key_response = vec3(0.0);
	}
}

// Leave the actual occluders to the engine's shadow pass, including the
// moving rod, its bearing and the light falling through the spokes.
void light() {
	vec3 source = mat3(INV_VIEW_MATRIX) * LIGHT;
	if (source.y > 0.45 && source.z > 0.0) {
		SPECULAR_LIGHT += key_response * ATTENUATION;
	}
	float diffuse = max(dot(NORMAL, LIGHT), 0.0);
	float spec = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), 56.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * (0.015 * diffuse) * ATTENUATION;
	SPECULAR_LIGHT += LIGHT_COLOR * (0.065 * spec) * ATTENUATION * ALBEDO;
}
