// Coordinates shared by the direct view and the reflected panorama.
uniform float shore_line;
uniform float view_aspect;
uniform bool dawn;
uniform float time_s;
uniform float wind;
uniform float mist;
uniform sampler2D noise_grid : repeat_enable, filter_linear;

const float RIDGE_HEIGHT = 0.26;
const float RIDGE_DEPTH = 0.48;
const vec2 VILLAGE_CENTER = vec2(0.775,0.089);
const vec3 WARM = vec3(1.0, 0.56, 0.21);
const vec3 ICE = vec3(0.54, 0.87, 1.0);

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

// NoiseGrid places the origin one quarter of the way into the texture so
// drifting negative coordinates sample the same cells across the seam.
vec4 cell_seeds(vec2 id) {
	vec2 side = vec2(textureSize(noise_grid, 0));
	return textureLod(noise_grid, (id + 0.5) / side + 0.25, 0.0);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return cell_seeds(i + f).r;
}

vec2 moon_position() {
	return vec2(0.731 + 0.028 * sin(time_s * 0.036), 0.308 + 0.024 * cos(time_s * 0.049));
}

float ridge_span() {
	return mix(0.82, 1.0, smoothstep(0.55, 1.35, view_aspect));
}

// Generated surfaces have no mip chain. Integrate across the pixel only
// when a small window compresses multiple branches or ridges into one pixel.
vec4 sample_surface(sampler2D field, vec2 uv, vec2 footprint) {
	vec2 span = footprint * vec2(textureSize(field,0));
	if (max(span.x,span.y) <= 1.5) return textureLod(field,uv,0.0);
	vec2 step_uv = footprint * 0.25;
	vec2 diag = vec2(step_uv.x,-step_uv.y);
	return 0.25 * (textureLod(field,uv+step_uv,0.0) + textureLod(field,uv-step_uv,0.0)
		+ textureLod(field,uv+diag,0.0) + textureLod(field,uv-diag,0.0));
}

// Keep the direct projection, its reflection and the high-resolution
// resolve in the same coordinates.
vec2 mountain_uv(vec2 uv) {
	float height = clamp(view_aspect*RIDGE_HEIGHT,0.253,0.545);
	return vec2(0.5+(uv.x-0.5)*ridge_span(),1.0+(uv.y-shore_line)/height);
}

// The two weights add to the silhouette coverage. Any excess is
// emission from a window on fully covered ground.
float ground_cover(vec4 land) {
	return min(1.0,land.b+land.a);
}

// Difference between lit snow and bare rock in the two palettes.
vec3 snow_tint() {
	return dawn ? vec3(0.896,0.825,0.729)*1.22 : vec3(0.512,0.739,0.935);
}

float vignette(vec2 screen) {
	return 1.0-0.36*dot(screen-0.5,screen-0.5);
}

// Store the two triangular shores in opposite corners of the same surface.
// The east shore is rotated 180 degrees. The gap along the diagonal keeps
// linear filtering and the small wind displacement inside each grove.
const float BANK_WIDTH = 0.8125;

float bank_split(float y) {
	return 0.16 + 0.80*y;
}
