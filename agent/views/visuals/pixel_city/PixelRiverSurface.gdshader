shader_type canvas_item;
render_mode unshaded;

// This screen is the isolated waterfront, captured before the ferry and train.
// Every tower, window and strip of sky therefore tracks its own broken reflection.
uniform sampler2D waterfront : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec2 grid;
uniform float clock;
uniform float rain;
uniform float shore;
uniform float source_x;
uniform float drift;
uniform bool night;

float hash(vec2 p) {
	vec3 p3 = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float swell(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1., 0.)), f.x),
			mix(hash(i + vec2(0., 1.)), hash(i + 1.), f.x), f.y);
}

void fragment() {
	vec2 cell = floor(SCREEN_UV * grid) + 0.5;
	float y = max(0.0, cell.y - grid.y * shore);
	float z = y / (grid.y * (1.0 - shore));
	float perspective = 0.41 + 1.65 * z;
	float x = cell.x + drift;
	float time = clock * 1.22;
	// Horizontal crests grow wider towards the near bank. Their phases move
	// continuously through the pixel grid, with a shorter cross-ripple in rain.
	float chop = swell(vec2(x * 0.162 / perspective + time, cell.y * 1.276 - time * 0.76)) - 0.5;
	float wave = swell(vec2(x * 0.047 + time * 0.46, cell.y * 0.56 + time * 0.61)) - 0.5;
	float ripple = chop + 0.86 * wave;
	float bend = (1.0 + 1.32 * rain) * (0.72 + 14.0 * z);
	float lateral = bend * (wave * 1.56 + chop);
	float vertical = (ripple + 0.27 * sin(cell.y * 1.64 + time)) * (2.45 + 48.0 * z);
	vec2 mirror = vec2(cell.x + lateral, grid.y * shore - max(0.75, y * 1.47 + vertical));
	vec3 reflection = textureLod(waterfront, mirror / grid, 0.3 + min(2.4, 5.0 * z)).rgb;
	vec3 sky = textureLod(waterfront, vec2((cell.x + lateral) / grid.x, max(0., shore - 0.13 - z * 0.63)), 4.0).rgb;
	vec3 deep = night ? vec3(0.032, 0.070, 0.184) : vec3(0.071, 0.395, 0.55);
	vec3 tint = night ? vec3(0.115, 0.242, 0.379) : vec3(0.287, 0.694, 0.76);
	vec3 water = mix(tint, deep, smoothstep(0.0, 0.95, z));
	water = mix(water, sky, max(0.0, 0.26 - z * 0.31));
	float clarity = max(0.12, 0.81 - z * 0.85) * (1.0 - 0.24 * rain);
	water = mix(water, reflection, clarity * (night ? 1.0 : 0.69));
	water += vec3(0.077, 0.086, 0.114) * ripple * (0.65 + z);
	if (night) {
		vec2 jetty = vec2(cell.x + lateral * 0.84, grid.y * shore - 2.0 - 2.7 * abs(chop));
		vec3 lamp = textureLod(waterfront, jetty / grid, 0.72 + 1.7 * z).rgb;
		water += max(vec3(0.), lamp - vec3(0.23, 0.20, 0.22)) * (1.0 - smoothstep(0., 0.48, z)) * (0.88 + ripple);
	}
	// Glints follow the celestial body instead of a repeating horizontal tile.
	float path = (cell.x - source_x + 4.0 * lateral) / (8.5 + 38.0 * z);
	float glint = exp(-path * path) * smoothstep(0.028, 0.23, z);
	float sparkle = smoothstep(0.36, 0.48, ripple);
	vec3 shine = night ? vec3(0.52, 0.88, 1.) : vec3(1., 0.943, 0.696);
	water += shine * glint * (0.08 + 0.75 * sparkle) * (1.0 - rain);
	water += shine * smoothstep(0.51, 0.65, ripple) * 0.36;
	// Expanding ellipses mark individual impacts, never a tiling sheet of rain.
	if (rain > 0.01) {
		vec2 drops = vec2((x + 1.5 * z) / 23.0, y / 7.0);
		vec2 patch_id = floor(drops);
		float life = clock * 1.63 + hash(patch_id);
		float age = fract(life);
		vec2 seed = patch_id + floor(life);
		vec2 start = vec2(hash(seed + 21.5), hash(seed + 7.14));
		vec2 delta = (fract(drops) - 0.31 - 0.38 * start) * vec2(23.0, 18.0);
		float radius = age * (2.7 + z * 5.3);
		float ring = 1.0 - smoothstep(0.27, 1.23, abs(length(delta) - radius));
		water += shine * ring * (1.0 - age) * rain * 0.69 * step(0.54, hash(seed + 4.3));
	}
	COLOR = vec4(water, 1.);
}
