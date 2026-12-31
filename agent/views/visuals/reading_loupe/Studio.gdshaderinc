// A finite spherical studio. Positions and reflected rays are in room
// coordinates. Both the specular image and the direct lighting use these
// same cards. The lower strip also feeds the transmitted bundle on the page.
const vec3 KEY_RGB = vec3(0.792, 0.943, 1.0);
const vec3 RIM_RGB = vec3(0.63, 0.80, 1.00);
const vec3 CARD_RGB = vec3(1.00, 0.79, 0.58);
const vec2 KEY_PANEL = KEY_LIGHT * 0.638;
const vec2 SIDE_PANEL = vec2(1.04, -0.18);
const vec2 WARM_PANEL = vec2(-0.18, 1.16);
const float STRIP_SINE = 0.899;

vec3 studio_origin(vec3 position) {
	vec2 carriage = (center_uv - vec2(0.5)) * vec2(0.164, 0.102);
	return vec3(carriage, (page_depth() - 0.78) * 0.083) + position * 0.055;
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

// Footprint-filtered studio radiance. RGB can exceed 1. Alpha is the
// fraction of the window occluded by the black flag on the right.
vec4 studio(vec3 hit, float blur) {
	vec2 q = hit.xy * (2.0 / (1.0 + max(hit.z, 0.0)));
	float a = dot(q, KEY_LIGHT);
	float b = dot(q, CROSS_LIGHT);
	float cut = dot(q - KEY_PANEL, KEY_LIGHT) + 0.77 + 0.195 * b * b - 0.045 * b;
	float upper = smoothstep(0.02, 0.34, hit.z);
	float span = band(b, -0.62, 0.57, 0.043 + blur);
	float panel = band(cut, 0.52, 0.855, 0.038 + blur) * span;
	float door = band(cut, 0.485, 0.935, 0.024 + blur) * band(b, -0.71, 0.69, 0.025 + blur);
	float seam = band(b + 0.10 * a, -0.24, -0.202, 0.009 + blur);
	float tube = band(cut, 0.831, 0.857, 0.008 + blur) * span;
	float split = 0.096 * (1.0 - smoothstep(0.635, 0.775, stage));
	float filament = strip(cut - 0.888 - split, 0.0055 + blur) * 0.008 / (0.008 + blur);
	float window = panel * (0.040 + 0.68 * smoothstep(0.54, 0.865, cut));
	window += 2.50 * tube + 1.48 * filament * span;
	float pin = strip(cut - 0.844, 0.023 + blur) * strip(b - 0.353, 0.066 + blur);
	window += 13.0 * pin * 0.043 / (0.043 + blur);
	window += 0.36 * strip(cut - 0.831, 0.089 + blur) * strip(b - 0.35, 0.161 + blur);
	window *= 1.0 - 0.94 * seam;

	vec2 side_uv = q - SIDE_PANEL;
	float side = 1.071 + side_uv.x - 0.176 * side_uv.y + 0.19 * side_uv.y * side_uv.y;
	float flag = band(side, 0.708, 1.016, 0.058 + blur) * band(q.y, -0.62, 0.38, 0.10 + blur);
	float rim = band(side, 1.050, 1.092, 0.017 + blur) * band(q.y, -0.79, 0.43, 0.074 + blur);
	float card = strip(dot(q - WARM_PANEL, vec2(0.24, 1.0)), 0.097 + blur) * band(q.x - WARM_PANEL.x, -0.54, 0.492, 0.10 + blur);
	vec3 ambient = mix(vec3(0.013, 0.018, 0.026), vec3(0.062, 0.078, 0.103), smoothstep(-0.63, 1.0, a));
	if (light_theme) {
		ambient = vec3(0.67, 0.72, 0.79) * (0.9 + 0.12 * a) * (1.0 - 0.88 * door);
	}
	vec3 light = ambient * (1.0 - 0.98 * flag);
	light += KEY_RGB * (window * 2.17 + 0.036 * door);
	light += RIM_RGB * (2.30 * rim + 0.062 * strip(side - 1.111, 0.099));
	light += CARD_RGB * (0.92 * card);

	// The raking lamp below the main diffuser and the reflected cards
	// across the horizon appear in the polished shoulders and the case.
	vec2 bearing = hit.xy / max(0.10, length(hit.xy));
	float key = dot(bearing, KEY_LIGHT);
	float foot = strip(hit.z - strip_point().z, 0.048 + blur) * smoothstep(0.65, 0.93, key);
	light += KEY_RGB * foot * 3.4 * 0.058 / (0.058 + blur);
	vec3 wall = vec3(0.015, 0.019, 0.026);
	wall += KEY_RGB * strip(hit.z + 0.18, 0.115 + blur) * (0.075 + 1.72 * smoothstep(0.25, 0.97, key));
	wall += RIM_RGB * strip(hit.z + 0.54, 0.068 + blur) * (0.19 + 1.22 * smoothstep(-0.24, 0.95, bearing.x));
	wall += CARD_RGB * strip(hit.z + 0.73, 0.059 + blur) * smoothstep(0.17, 0.89, bearing.y) * 1.52;
	return vec4(mix(wall, light, upper), flag * upper);
}

// Two coating layers sampled at red, green and blue wavelengths (nm).
// Apply the residual to the reflected power, never directly to the page.
vec3 film_response(float ci, float back) {
	vec3 waves = vec3(650.0, 545.0, 455.0);
	float sin2 = clamp(1.0 - ci * ci, 0.0, 1.0);
	float a = (920.0 + 121.0 * back) * sqrt(1.0 - sin2 / (1.38 * 1.38));
	float b = (524.0 - 52.0 * back) * sqrt(1.0 - sin2 / (2.05 * 2.05));
	vec3 interference = 0.60 + 0.25 * cos(TAU * a / waves) + 0.122 * cos(TAU * b / waves);
	vec3 coated = mix(vec3(0.451), interference, smoothstep(0.025, 0.52, sin2));
	return mix(coated, vec3(1.0), smoothstep(0.69, 1.0, sin2));
}

// Light returning to the viewer from inside the element. At a total
// internal reflection the exiting vector vanishes, leaving only the next
// bounce. No UI sample is taken along these paths.
vec3 return_image(vec3 point, vec3 direction, vec3 inward, float nz, float blur, out float reflection) {
	vec3 air = refract(direction, inward, IOR);
	reflection = dielectric(max(0.0, -dot(inward, direction)), max(0.0, -dot(inward, air)), 1.0 / IOR);
	vec3 outgoing = to_room(air, nz);
	float aperture_mask = 1.0 - smoothstep(GLASS - 0.012, GLASS + 0.004, length(point.xy));
	float visible = smoothstep(0.0, 0.35, outgoing.z) * aperture_mask * (1.0 - reflection);
	vec3 hit = studio_hit(outgoing, studio_origin(to_room(point, nz)));
	return studio(hit, blur).rgb * visible;
}

vec3 rear_image(GlassPath path, float nz) {
	vec3 ray = reflect(path.inside, path.back_normal);
	vec3 front = hit_cap(path.rear, ray, front_center(), FRONT_R, 1.0);
	vec3 normal = (vec3(0.0, 0.0, front_center()) - front) / FRONT_R;
	float reflected;
	vec3 first = return_image(front, ray, normal, nz, 0.034, reflected);

	// Follow one more round trip through the front and rear interfaces.
	vec3 down = reflect(ray, normal);
	vec3 rear = hit_cap(front, down, rear_center(), REAR_R, 1.0);
	vec3 back = (vec3(0.0, 0.0, rear_center()) - rear) / REAR_R;
	vec3 exit_dir = refract(down, back, IOR);
	float reflectance = dielectric(max(0.0, -dot(down, back)), max(0.0, -dot(exit_dir, back)), 1.0 / IOR);
	vec3 up = reflect(down, back);
	vec3 next = hit_cap(rear, up, front_center(), FRONT_R, 1.0);
	vec3 inward = (vec3(0.0, 0.0, front_center()) - next) / FRONT_R;
	float unused;
	vec3 second = return_image(next, up, inward, nz, 0.061, unused);
	float clear = 1.0 - smoothstep(GLASS - 0.01, GLASS, max(length(rear.xy), length(front.xy)));
	return first + second * (reflected * reflectance * clear);
}
