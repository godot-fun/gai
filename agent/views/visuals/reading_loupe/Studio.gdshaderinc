// A finite studio with a spherical room and planar emitters. Positions and reflected rays are in room
// coordinates. Both the specular image and the direct lighting use these
// same cards. The lower strip also feeds the transmitted bundle on the page.
const vec3 KEY_RGB = vec3(0.908, 0.966, 1.0);
const vec3 RIM_RGB = vec3(0.75, 0.858, 1.00);
const vec3 CARD_RGB = vec3(1.00, 0.79, 0.58);
const vec2 KEY_PANEL = KEY_LIGHT * 0.638;
const vec2 SIDE_PANEL = vec2(1.04, -0.18);
const vec2 WARM_PANEL = vec2(-0.18, 1.16);
const float STRIP_SINE = 0.899;

// The housing and studio are stationary when only the focus cam turns.
// The glass moves along the tilted optical axis inside the housing.
vec3 case_origin(vec3 position) {
	vec2 carriage = (center_uv - vec2(0.5)) * vec2(0.164, 0.102);
	return vec3(carriage, (barrel_height() - 0.78) * 0.087) + position * 0.087;
}

vec3 studio_origin(vec3 position) {
	vec3 axis = vec3(tilt, sqrt(1.0 - dot(tilt, tilt)));
	return case_origin(position + axis * cell_extension());
}

// Stereographic coordinates on the upper hemisphere.
vec3 lamp_point(vec2 q) {
	float d = dot(q, q) * 0.25;
	return vec3(q, 1.0 - d) / (1.0 + d);
}

vec3 strip_point() {
	return vec3(KEY_LIGHT * STRIP_SINE, sqrt(1.0 - STRIP_SINE * STRIP_SINE));
}

vec2 key_axis() {
	return normalize(strip_point().xy - studio_origin(vec3(0.0)).xy);
}

vec3 studio_hit(vec3 ray, vec3 origin) {
	float t = dot(ray, origin);
	return origin + ray * (sqrt(max(0.0, 1.0 - dot(origin, origin) + t * t)) - t);
}

// Store linear radiance until the material has been shaded. The shoulder
// leaves ordinary levels alone and retains detail in overexposed lights.
vec3 expose(vec3 power) {
	vec3 high = max(vec3(0.0), power - 0.62);
	return sqrt(max(vec3(0.0), power - high + high / (1.0 + high / 0.38)));
}

// Add a highlight without remapping the underlying UI, including white ink.
vec3 add_light(vec3 base, vec3 extra) {
	vec3 room = max(1.0 - base, vec3(0.0001));
	vec3 k = max(extra, vec3(0.0)) / room;
	return base + room * (1.0 - 1.0 / (1.0 + k * (1.0 + 0.62 * k)));
}

vec3 page_bounce(vec2 p) {
	// Only the broad colour of the surface can appear in the metal.
	vec2 uv = center_uv + radius_uv * p;
	vec3 diffuse = textureLod(ui, uv, 5.2).rgb;
	return diffuse * diffuse;
}

// Project a reflection onto a finite emitter facing the centre of the
// room. Local x follows its long axis, y runs towards the lower barn door.
vec2 panel_uv(vec3 ray, vec3 origin, vec3 lamp, vec3 along) {
	float cosine = dot(ray, lamp);
	if (cosine <= 0.43) {
		return vec2(2.0);
	}
	vec3 p = origin + ray * ((1.0 - dot(origin, lamp)) / cosine) - lamp;
	return vec2(dot(p, along), dot(p, cross(along, lamp)));
}

// The main diffuser has a bright spill where the fabric meets the lower
// rail. Two recessed emitters and a narrow black flag break up its image.
float softbox(vec2 uv, float blur, out float door) {
	float u = uv.x + 0.105 * uv.y;
	float v = uv.y - 0.105 * uv.x;
	float b = 0.013 + blur;
	float frame = band(u, -0.545, 0.538, b * 1.61);
	door = frame * band(v, -0.241, 0.152, b);
	float silk = band(v, -0.229, 0.089, 0.045 + blur) * band(u, -0.50, 0.50, 0.039 + blur);
	float light = silk * (0.156 + 2.38 * smoothstep(-0.213, 0.108, v));
	float spot = strip(u - 0.263, 0.10 + blur);
	float diffusion = 0.029 + 0.045 * abs(u + 0.15) + blur;
	light += strip(v - 0.065, diffusion) * (1.11 + 2.65 * spot) * frame;
	float edge = band(v, 0.055, 0.087, b) * band(u, -0.471, 0.474, 0.024 + blur);
	light += edge * (3.27 + 6.9 * spot);
	float core = strip(u - 0.253, 0.051 + blur) * strip(v - 0.074, 0.016 + blur);
	light += core * 53.0 * 0.018 / (0.018 + blur);
	light += strip(v - 0.111, 0.0038 + blur) * band(u, 0.02, 0.475, b) * 0.014 / (0.007 + blur);
	// A thin clear gap between the diffuser and its rail. The segment
	// is feathered to its solid angle once the seam is subpixel.
	float rail = strip(v - 0.098, 0.0043 + blur) * band(u, -0.431, 0.434, 0.054 + blur);
	light += rail * (4.7 + 27.5 * spot) * 0.0043 / (0.0043 + blur);
	float catch_light = strip(u + 0.361, 0.024 + blur) * strip(v - 0.059, 0.010 + blur);
	light += 9.2 * catch_light * 0.011 / (0.011 + blur);
	float flag = band(u - 0.31 * v, -0.242, -0.187, 0.008 + blur);
	return light * (1.0 - 0.94 * flag);
}

// HDR incident radiance and the coverage of the negative fill. The cards
// and metal see the same window, rim light and warm bounce reflector.
vec4 studio(vec3 ray, vec3 origin, float blur) {
	vec3 hit = studio_hit(ray, origin);
	float d = dot(hit.xy, KEY_LIGHT);
	float upper = smoothstep(-0.09, 0.38, hit.z);
	float door;
	vec2 key_uv = panel_uv(ray, origin, lamp_point(KEY_PANEL), vec3(CROSS_LIGHT, 0.0));
	float key = softbox(key_uv, blur, door);
	vec3 side = lamp_point(SIDE_PANEL);
	vec2 q = panel_uv(ray, origin, side, vec3(normalize(vec2(-side.y, side.x)), 0.0));
	float line = q.y + 0.047 * q.x;
	float flag = band(line, -0.32, -0.063, 0.067 + blur) * band(q.x, -0.395, 0.41, 0.07 + blur);
	float rim = band(line, -0.017, 0.040, 0.016 + blur) * band(q.x, -0.525, 0.432, 0.063 + blur);
	float kicker = strip(line - 0.017, 0.036 + blur) * strip(q.x - 0.29, 0.094 + blur);
	vec3 warm = lamp_point(WARM_PANEL);
	vec2 w = panel_uv(ray, origin, warm, vec3(normalize(vec2(warm.y, -warm.x)), 0.0));
	float card = band(w.x, -0.57, 0.48, 0.07 + blur) * band(w.y - 0.12 * w.x, -0.087, 0.096, 0.081 + blur);
	float key_bearing = d / max(0.10, length(hit.xy));
	float foot = strip(hit.z - strip_point().z, 0.043 + blur) * smoothstep(0.73, 0.963, key_bearing);
	vec3 ambient = light_theme ? vec3(0.65, 0.71, 0.76) : vec3(0.032, 0.039, 0.047);
	ambient *= (1.0 + d * 0.58) * (1.0 - 0.90 * door) * (1.0 - 0.97 * flag);
	vec3 light = ambient + KEY_RGB * (key * 2.1 + foot * 3.3 * 0.06 / (0.06 + blur));
	light += RIM_RGB * (3.43 * rim + 8.5 * kicker) + CARD_RGB * (card * 1.95);
	vec3 wall = vec3(0.012, 0.014, 0.018);
	wall += KEY_RGB * strip(hit.z + 0.15, 0.093 + blur) * (0.03 + 1.85 * smoothstep(0.56, 0.98, key_bearing));
	wall += RIM_RGB * strip(hit.z + 0.54, 0.042 + blur) * (0.039 + 1.20 * smoothstep(-0.08, 0.68, hit.x));
	wall += CARD_RGB * strip(hit.z + 0.72, 0.03 + blur) * smoothstep(0.11, 0.67, hit.y) * 0.73;
	// A bright page reveals the unlit frame of the softbox through
	// negative fill. The emitter remains open in the centre of the flag.
	float frame = door * (1.0 - smoothstep(0.33, 3.2, key));
	float surround = band(key_uv.y, -0.255, 0.17, 0.122 + blur)
		* band(key_uv.x, -0.537, 0.542, 0.105 + blur);
	float fill = max(flag, (0.32 * frame + 0.41 * surround) * (1.0 - smoothstep(2.9, 12.8, key)));
	return vec4(mix(wall, light, upper), fill * upper);
}
