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
uniform float lift = 0.0;
uniform float phase = 0.0;
uniform float activity = 0.0;
uniform float pulse = 0.0;
uniform float scale_opacity = 0.0;
uniform vec4 accent : source_color;
uniform bool light_theme;

const vec3 SILVER = vec3(0.87, 0.94, 1.0);
const vec3 GOLD = vec3(1.0, 0.81, 0.53);

uniform sampler2D detail_sheet : filter_linear, repeat_disable;
uniform vec2 page_pixels;
uniform vec4 sheet_rect;
uniform vec4 body_rect;
uniform float detail_weight = 0.0;

// Four bilinear taps integrate the footprint of a screen pixel over a
// 2x glyph tile. Reject cached ink if a transient UI covers the source.
vec3 detailed_type(vec3 resolved, vec2 point) {
	vec2 cell = point - sheet_rect.xy;
	vec2 gap = min(min(point - body_rect.xy, body_rect.zw - point), min(cell, sheet_rect.zw - cell));
	float border = min(gap.x, gap.y);
	if (border <= 0.0) {
		return resolved;
	}
	vec2 pos = cell / sheet_rect.zw;
	vec2 span = 0.194 / (zoom_scale * sheet_rect.zw);
	vec2 cross_step = vec2(-span.x, span.y);
	vec3 full = texture(detail_sheet, pos + span).rgb + texture(detail_sheet, pos - span).rgb
		+ texture(detail_sheet, pos + cross_step).rgb + texture(detail_sheet, pos - cross_step).rgb;
	vec3 sharper = full * 0.25;
	float mismatch = visual_peak(abs(sharper - resolved));
	float blend = smoothstep(0.0, 3.0, border) * (1.0 - smoothstep(0.58, 0.89, mismatch));
	return mix(resolved, sharper, blend * detail_weight);
}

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
	if (detail_weight > 0.0) {
		resolved = detailed_type(resolved, uv * page_pixels);
	}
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

#include "res://agent/views/visuals/reading_loupe/Coating.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/Studio.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/Caustics.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/Metal.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/Iris.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/Engraving.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/Housing.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/InternalReflection.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/GlassEdge.gdshaderinc"
#include "res://agent/views/visuals/reading_loupe/Optics.gdshaderinc"

void vertex() {
	float nz = sqrt(1.0 - dot(tilt, tilt));
	float height = page_depth();
	page_calibration = calibrate_page(nz, height);
	// Pack the nine gains in three slots, leaving room for the canvas
	// renderer's other varyings on a GL 3.3 device.
	for (int group = 0; group < 3; group++) {
		vec3 gain;
		for (int j = 0; j < 3; j++) {
			int i = group * 3 + j;
			float density;
			fan[i] = trace_fan(float(i) * 0.25 - 1.0, nz, height, density);
			gain[j] = density;
		}
		flux[group] = gain;
	}
}

// The two optical marks meet at three and nine o'clock, on the same
// frame the engraved wheel stops. Their light stays out of the reading zone.
vec3 focus_marks(vec2 n, float r, float aa, float lock) {
	float converge = smoothstep(0.51, 0.78, stage);
	float gate = band(stage, 0.655, 0.854, 0.13);
	float angle = asin(clamp(abs(n.y), 0.0, 1.0));
	float separation = (1.0 - converge) * 0.91;
	float trail = band(angle - separation, 0.0, 0.24, 0.022);
	float tick = strip(angle - separation, max(0.0028, aa * 1.40));
	float track = strip(r - 0.885, max(aa * 1.36, 0.003)) * trail;
	float dot_light = tick * (0.50 * band(r, 0.861, 0.912, aa) + 0.49 * strip(r - 0.886, 0.012));
	float glint = strip(angle - separation, 0.048) * strip(r - 0.888, 0.021);
	vec3 marker = mix(accent.rgb, KEY_RGB, 0.56) * (track * 0.58 + dot_light + glint * 0.27);
	float star = 2.04 * strip(angle, max(aa * 1.7, 0.0057)) * strip(r - 0.884, 0.010);
	star += 0.61 * strip(angle, 0.011) * strip(r - 0.896, 0.032);
	star += 0.19 * strip(angle, 0.057) * strip(r - 0.886, 0.008);
	vec3 spark = KEY_RGB * lock * star * (0.95 + 0.24 * dot(n, key_axis()));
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
	// Resolve the tooth tips into the silhouette only at sufficient scale.
	float crown = 1.0;
	if (r > 0.98 && aa < 0.003) {
		crown -= 0.0011 * (1.0 - knurl(n, aa).x) * (1.0 - smoothstep(0.0007, 0.003, aa));
	}
	if (r > crown - aa) {
		float rear = length(plane(p, nz, BARREL_DEPTH));
		result = ground(p, p / distance_on_page, distance_on_page, rear, aa, SCREEN_UV, lock);
		if (rear < crown + aa) {
			float depth = clamp((r - crown) / max(0.0001, r - rear), 0.0, 1.0);
			vec2 wall_n = normalize(plane(p, nz, BARREL_DEPTH * depth));
			vec3 wall = barrel(wall_n, depth, nz, aa, page_bounce(p));
			float bottom = 1.0 - 0.0011 * (1.0 - knurl(wall_n, aa).x) * (1.0 - smoothstep(0.0007, 0.003, aa));
			result = mix(result, vec4(wall, 1.0), 1.0 - smoothstep(bottom - aa, bottom + aa, rear));
		}
	}
	if (r < crown + aa) {
		vec2 light = vec2(cos(phase), sin(phase));
		float gleam = smoothstep(0.87, 1.0, dot(n, light)) * (0.52 * activity + 0.83 * pulse);
		float bearing = acos(clamp(-n.y, -1.0, 1.0));
		float sweep = strip(bearing - (1.0 - smoothstep(0.769, 0.99, stage)) * 1.57, 0.18);
		if (!returning) {
			gleam += sweep * band(stage, 0.858, 0.94, 0.059) * 1.24;
		}
		vec3 color = vec3(0.0);
		if (r < GLASS + aa) {
			color = glass(p, n, r, nz, gleam, lock, SCREEN_PIXEL_SIZE, aa);
		}
		if (r > GLASS - aa) {
			vec3 metal = housing(p, n, r, nz, aa, gleam, page_bounce(p));
			color = mix(color, metal, smoothstep(GLASS - aa, GLASS + aa, r));
		}
		if (r > 0.76) {
			if (!returning && stage > 0.49 && stage < 0.99) {
				vec3 marks = focus_marks(n, r, aa, lock);
				if (light_theme) {
					// A dark hairline keeps the registration legible against white.
					color *= 1.0 - min(0.65, 1.27 * visual_peak(marks));
				}
				color = add_light(color, marks);
			}
			float along = length(n - light);
			float flare = strip(along, 0.083) * strip(r - GLASS, 0.013)
				+ strip(along, 0.014) * strip(r - GLASS, 0.048);
			color = add_light(color, mix(accent.rgb, SILVER, 0.76) * flare * (0.14 * activity + 0.69 * pulse));
			float clasp = strip(PI - bearing - 1.56 * completion, 0.125);
			color = add_light(color, mix(CARD_RGB, SILVER, 0.6) * clasp * strip(r - 0.93, 0.013) * smoothstep(0.0, 0.28, completion));
		}
		result = mix(result, vec4(color, 1.0), 1.0 - smoothstep(crown - aa, crown + aa, r));
	}
	result.a *= opacity;
	if (stage < 0.25) {
		// A single reflection picks out the front edge before the case arrives.
		float arc = strip(r - 0.988, max(0.006, 1.8 * aa)) + 0.24 * strip(r - 0.988, 0.055);
		float beam = smoothstep(0.55, 1.0, dot(n, key_axis())) * band(stage, 0.087, 0.153, 0.086);
		result = mix(result, vec4(mix(accent.rgb, SILVER, 0.81), 1.0), min(1.0, arc * beam));
	}
	COLOR.rgb = result.rgb;
	COLOR.a *= result.a;
}
