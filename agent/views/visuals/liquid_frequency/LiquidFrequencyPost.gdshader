shader_type canvas_item;
render_mode unshaded;

// One merged grading pass for the whole effect, ported from the reference's `PostFX` + `Backdrop`.
//
// The sculpture viewport hands back gamma-encoded values (the Compatibility renderer writes an
// unshaded ALBEDO straight into its LDR target, see LiquidSculpture.gdshader), so the first thing
// this pass does is decode the scene to linear, and the last thing it does is encode the result
// again. Everything between runs in linear light exactly like the reference's HDR composer — the
// only thing lost is the headroom above 1.0, which the viewport's own glow supplies instead.
//
// Unlike the reference, which fills its frame with a near-black backdrop, this pass stays
// **transparent**: the sculpture is opaque where it covers a pixel and the chat underneath shows
// through everywhere else, with only a faint cool haze behind the body so the chrome keeps a void
// to read against. Alpha comes from the scene's own coverage, so nothing here hides the interface.
//
// Order: scene decode, backdrop haze, climax shock refraction, kick-driven chromatic aberration,
// exposure flash, ACES tone map, cool-shadow grade, vignette, perceptual film grain.

uniform vec2 u_center = vec2(0.5, 0.5);
uniform float u_aspect = 1.777;
uniform float u_time = 0.0;
uniform float u_flash = 0.0;
uniform float u_ca = 0.001;
uniform float u_grain = 0.028;
uniform float u_vignette : hint_range(0.0, 1.0) = 0.85;
uniform float u_shock = -1.0;
uniform float u_shock_str = 1.0;
uniform float u_exposure = 1.0;
uniform float u_fade = 1.0;
uniform float u_energy = 0.0;
uniform float u_reveal = 1.0;
uniform vec3 u_accent : source_color = vec3(0.62, 0.74, 1.0);

// Must match LF_HDR_MAX in LiquidStudioEnv.gdshaderinc.
const float LF_HDR_MAX = 3.0;
// Peak opacity of the haze at the sculpture: low enough to read chat text and buttons through.
const float HAZE_CORE_ALPHA = 0.24;
const float HAZE_RIM_ALPHA = 0.04;

vec3 aces_fit(vec3 v) {
	v *= 0.6;
	return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), 0.0, 1.0);
}

float hash_g(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Near-black void with a soft cool core haze behind the sculpture, in linear light.
vec3 backdrop(float r_from_center) {
	vec3 col = vec3(0.004, 0.0042, 0.005);
	col += vec3(0.018, 0.021, 0.028) * exp(-r_from_center * r_from_center * 2.2) * (0.6 + u_energy * 0.5) * u_reveal;
	col += mix(vec3(0.6, 0.68, 0.85), u_accent, 0.3) * 0.03 * exp(-r_from_center * 1.4) * u_energy * u_reveal;
	col += vec3(0.8, 0.85, 1.0) * u_flash * 0.22 * exp(-r_from_center * 0.9);
	return col;
}

// Opacity of that haze: a soft core that falls off to almost nothing at the frame edges.
float backdrop_alpha(float r_from_center) {
	float core = HAZE_RIM_ALPHA + (HAZE_CORE_ALPHA - HAZE_RIM_ALPHA) * exp(-r_from_center * r_from_center * 2.4);
	return clamp(core * u_reveal + u_flash * 0.35 * exp(-r_from_center * 0.9), 0.0, 1.0);
}

void fragment() {
	vec2 uv = UV;
	vec2 d = uv - u_center;
	d.x *= u_aspect;
	float r = length(d);
	vec2 dir = d / max(r, 1e-4);
	dir.x /= u_aspect;
	vec2 suv = uv;
	if (u_shock >= 0.0) {
		float rad = 0.05 + u_shock * 1.35;
		float ring = exp(-pow((r - rad) * 13.0, 2.0)) * (1.0 - u_shock);
		suv -= dir * ring * 0.04 * u_shock_str;
	}

	// chromatic aberration: red and blue sample slightly apart
	vec2 off = (suv - 0.5) * u_ca;
	vec3 col;
	col.r = texture(TEXTURE, suv + off).r;
	col.g = texture(TEXTURE, suv).g;
	col.b = texture(TEXTURE, suv - off).b;
	float cover = texture(TEXTURE, suv).a;
	col = pow(max(col, vec3(0.0)), vec3(2.2)) * LF_HDR_MAX;

	// The haze sits behind the sculpture but over the chat, so it is added on top of the body and
	// its own opacity only counts where the scene does not already cover the pixel.
	col += backdrop(r) * (1.0 - cover * 0.7);

	col *= u_exposure * (1.0 + u_flash * 1.4);
	col = aces_fit(col);

	float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(col, col * vec3(0.93, 0.98, 1.07), (1.0 - l) * 0.55);
	col = mix(vec3(l), col, 0.9);

	vec2 vv = (uv - 0.5) * vec2(u_aspect, 1.0);
	col *= mix(1.0, smoothstep(1.2, 0.2, length(vv)), u_vignette);
	col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));

	// grain in perceptual space, after the encode
	float alpha = clamp(cover + backdrop_alpha(r) * (1.0 - cover), 0.0, 1.0) * u_fade;
	// Grain only where the overlay actually paints, so the chat underneath never looks dirty.
	float g = hash_g(uv * vec2(1931.0, 1173.0) + fract(u_time * 7.31) * 113.0) - 0.5;
	col += g * u_grain * (0.35 + (1.0 - l) * 0.65) * alpha;
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)) * u_fade, alpha);
}
