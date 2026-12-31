shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

#include "res://agent/views/visuals/reading_loupe/LensGeometry.gdshaderinc"

uniform vec2 radius_uv = vec2(0.30);
uniform vec2 center_uv = vec2(0.4, 0.6);
uniform vec2 focus_uv = vec2(0.4, 0.6);
uniform float dial_turn = 0.0;
uniform float motion = 0.0;
uniform float aperture = 0.0;
uniform float tool_light = 0.0;
uniform float completion = 0.0;
uniform float thinking = 0.0;
uniform vec4 reading_line = vec4(0.0);
uniform float guidance = 0.0;
uniform float resting = 0.0;
uniform bool returning;
uniform float zoom_scale : hint_range(1.0, 1.75) = 1.0;
uniform float lift = 0.0;
uniform float phase = 0.0;
uniform float activity = 0.0;
uniform float pulse = 0.0;
uniform float scale_opacity = 0.0;
uniform vec4 accent : source_color;
uniform bool light_theme;

const vec3 SILVER = vec3(0.87, 0.94, 1.0);
const vec3 GOLD = vec3(1.0, 0.81, 0.53);

// A Gaussian strip in local lens coordinates.
float strip(float d, float width) {
	float x = d / width;
	return exp2(-x * x);
}

float band(float x, float start, float end, float aa) {
	return smoothstep(start - aa, start + aa, x) * (1.0 - smoothstep(end - aa, end + aa, x));
}

// Reconstruct the centre of a text stroke with the five strongest taps of a
// separable cubic filter. Group each central pair into one hardware linear read.
vec3 typeset(vec2 uv, vec2 pixel) {
	vec2 coord = uv / pixel - 0.5;
	vec2 base = floor(coord);
	vec2 t = coord - base;
	vec2 a = -0.5 * t * (1.0 - t) * (1.0 - t);
	vec2 d = -0.5 * t * t * (1.0 - t);
	vec2 c = t * t * (2.0 - 1.5 * t) + 0.5 * t;
	vec2 mid = 1.0 - a - d;
	vec2 sample_pos = (base + 0.5 + c / mid) * pixel;
	vec2 lo = (base - 0.5) * pixel;
	vec2 hi = (base + 2.5) * pixel;
	vec3 center = textureLod(ui, sample_pos, 0.0).rgb;
	vec3 x0 = textureLod(ui, vec2(lo.x, sample_pos.y), 0.0).rgb;
	vec3 x1 = textureLod(ui, vec2(hi.x, sample_pos.y), 0.0).rgb;
	vec3 y0 = textureLod(ui, vec2(sample_pos.x, lo.y), 0.0).rgb;
	vec3 y1 = textureLod(ui, vec2(sample_pos.x, hi.y), 0.0).rgb;
	vec3 detail = ((x0 - center) * a.x + (x1 - center) * d.x) * mid.y
		+ ((y0 - center) * a.y + (y1 - center) * d.y) * mid.x;
	// Limit the sharpening to the range already present in the five samples.
	// A light glyph cannot leave a dark halo, or vice versa on white paper.
	vec3 low = min(min(x0, x1), min(y0, y1));
	vec3 high = max(max(x0, x1), max(y0, y1));
	vec3 contrast = center - (x0 + x1 + y0 + y1) * 0.25;
	detail += 0.24 * contrast * smoothstep(1.0, 1.38, zoom_scale);
	// Symmetric cone of light while the wheel travels to the witness mark.
	// Reduce the circle of confusion to a point before the focus flash.
	vec3 resolved = clamp(center + detail, min(low, center), max(high, center));
	if (stage < 0.775 && guidance < 1.0) {
		float defocus = (1.0 - smoothstep(0.42, 0.775, stage)) * (1.0 - guidance);
		vec2 offset = pixel * vec2(0.82, 0.43) * defocus;
		vec2 ortho = pixel * vec2(-0.43, 0.82) * defocus;
		vec3 cone = textureLod(ui, uv + offset, 0.0).rgb + textureLod(ui, uv - offset, 0.0).rgb
			+ textureLod(ui, uv + ortho, 0.0).rgb + textureLod(ui, uv - ortho, 0.0).rgb;
		return mix(resolved, cone * 0.25, 0.84 * smoothstep(0.0, 0.74, defocus));
	}
	return resolved;
}

#include "res://agent/views/visuals/reading_loupe/Studio.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/Caustics.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/Iris.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/Housing.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/Optics.gdshaderinc"

void vertex() {
	float nz = sqrt(1.0 - dot(tilt, tilt));
	float height = page_depth();
	page_calibration = calibrate_page(nz, height);
	fan_left = trace_fan(-1.0, nz, height);
	fan_mid_left = trace_fan(-0.5, nz, height);
	fan_center = trace_fan(0.0, nz, height);
	fan_mid_right = trace_fan(0.5, nz, height);
	fan_right = trace_fan(1.0, nz, height);
}

// The two optical marks meet at three and nine o'clock, on the same
// frame the engraved wheel stops. Their light stays out of the reading zone.
vec3 focus_marks(vec2 n, float r, float aa, float lock) {
	float converge = smoothstep(0.51, 0.78, stage);
	float gate = band(stage, 0.655, 0.854, 0.13);
	float angle = asin(clamp(abs(n.y), 0.0, 1.0));
	float separation = (1.0 - converge) * 0.91;
	float trail = band(angle - separation, 0.0, 0.24, 0.022);
	float tick = strip(angle - separation, max(0.005, aa * 1.8));
	float track = strip(r - 0.885, max(aa * 1.36, 0.003)) * trail;
	float dot_light = tick * band(r, 0.855, 0.927, aa);
	float glint = strip(angle - separation, 0.066) * strip(r - 0.888, 0.027);
	vec3 marker = (0.63 * accent.rgb + 0.37 * SILVER) * (track + dot_light + glint * 0.41);
	vec3 spark = SILVER * lock * strip(angle, 0.018) * strip(r - 0.90, 0.065);
	return marker * gate + spark;
}

void fragment() {
	vec2 p = (SCREEN_UV - center_uv) / radius_uv;
	float distance_on_page = length(p);
	if (distance_on_page > 1.41) {
		discard;
	}
	float aa = 0.62 * SCREEN_PIXEL_SIZE.y / radius_uv.y;
	float nz = sqrt(1.0 - dot(tilt, tilt));
	vec2 local = plane(p, nz, 0.0);
	float r = length(local);
	vec2 n = local / max(r, 0.0001);
	float lock = returning ? 0.0 : strip(stage - 0.795, 0.055);
	float opacity = smoothstep(0.045, 0.205, stage);
	vec4 result = vec4(0.0);
	if (r > 1.0 - aa) {
		float rear = length(plane(p, nz, BARREL_DEPTH));
		result = ground(p, p / distance_on_page, distance_on_page, rear, aa, SCREEN_UV, lock);
		if (rear < 1.0 + aa) {
			float depth = clamp((r - 1.0) / max(0.0001, r - rear), 0.0, 1.0);
			vec3 wall = barrel(n, depth, aa);
			result = mix(result, vec4(wall, 1.0), 1.0 - smoothstep(1.0 - aa, 1.0 + aa, rear));
		}
	}
	if (r < 1.0 + aa) {
		vec2 light = vec2(cos(phase), sin(phase));
		float gleam = smoothstep(0.87, 1.0, dot(n, light)) * (0.52 * activity + 0.83 * pulse);
		float bearing = acos(clamp(-n.y, -1.0, 1.0));
		float sweep = strip(bearing - (1.0 - smoothstep(0.769, 0.99, stage)) * 1.57, 0.18);
		if (!returning) {
			gleam += sweep * band(stage, 0.858, 0.94, 0.059) * 1.24;
		}
		vec3 color = vec3(0.0);
		if (r < GLASS + aa) {
			color = glass(p, local, n, r, nz, gleam, lock, SCREEN_PIXEL_SIZE, aa);
		}
		if (r > GLASS - aa) {
			vec3 metal = housing(n, r, aa, gleam, FRAGCOORD.xy);
			color = mix(color, metal, smoothstep(GLASS - aa, GLASS + aa, r));
		}
		if (r > 0.76) {
			if (!returning && stage > 0.49 && stage < 0.99) {
				vec3 marks = focus_marks(n, r, aa, lock);
				if (light_theme) {
					// A dark hairline keeps the registration legible against white.
					color *= 1.0 - min(0.76, 1.6 * visual_peak(marks));
				}
				color += marks;
			}
			float along = length(n - light);
			float flare = strip(along, 0.083) * strip(r - GLASS, 0.013)
				+ strip(along, 0.014) * strip(r - GLASS, 0.048);
			color += mix(accent.rgb, SILVER, 0.65) * flare * (0.18 * activity + 0.76 * pulse);
			float clasp = strip(PI - bearing - 1.56 * completion, 0.125);
			color += mix(GOLD, SILVER, 0.6) * clasp * strip(r - 0.93, 0.017) * smoothstep(0.0, 0.28, completion);
		}
		result = mix(result, vec4(color, 1.0), 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r));
	}
	result.a *= opacity;
	if (stage < 0.25) {
		// A single reflection picks out the front edge before the case arrives.
		float arc = strip(r - 0.988, max(0.006, 1.8 * aa)) + 0.24 * strip(r - 0.988, 0.055);
		float beam = smoothstep(0.55, 1.0, dot(n, KEY_LIGHT)) * band(stage, 0.087, 0.153, 0.086);
		result = mix(result, vec4(mix(accent.rgb, SILVER, 0.81), 1.0), min(1.0, arc * beam));
	}
	COLOR.rgb = result.rgb;
	COLOR.a *= result.a;
}
