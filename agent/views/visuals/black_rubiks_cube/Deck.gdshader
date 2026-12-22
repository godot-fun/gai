shader_type spatial;
render_mode unshaded, cull_disabled;

// The stationary and turning halves of an open bearing each have their own
// deck. Rotate the occluder into this deck's frame to follow its overhang.
uniform float relative_angle;
uniform float gap;
uniform bool upper;
// Face radius, ball centre radius, ball radius and angular pitch.
uniform vec4 bearing;
varying vec2 plane;
varying vec3 x_axis;
varying vec3 z_axis;

void vertex() {
	plane = VERTEX.xz;
	x_axis = normalize(MODELVIEW_MATRIX[0].xyz);
	z_axis = normalize(MODELVIEW_MATRIX[2].xyz);
}

float line(float d, float w, float aa) {
	return 1.0 - smoothstep(w - aa, w + aa, abs(d));
}

// Follow a ray reflected in the brushed deck to the actual retainer
// radius. The windows move at half the relative speed of the two decks.
vec3 reflected_cage(vec3 stock, vec3 view, vec2 p, float aa) {
	vec2 direction = -vec2(dot(view, x_axis), dot(view, z_axis));
	float a = dot(direction, direction);
	float b = dot(p, direction);
	float c = dot(p, p) - bearing.x * bearing.x;
	float discriminant = b * b - a * c;
	if (b >= 0.0 || c <= 0.0 || discriminant <= 0.0) {
		return stock;
	}
	float t = (-b - sqrt(discriminant)) / max(0.00001, a);
	float cosine = sqrt(max(0.0, 1.0 - a));
	float y = t * cosine - gap * 0.48;
	vec2 hit = p + t * direction;
	float offset = atan(hit.x, hit.y) - 0.5 * relative_angle;
	float phase = mod(offset + bearing.w * 0.5, bearing.w) - bearing.w * 0.5;
	vec2 local = vec2(phase * bearing.x, y);
	float width = aa + 0.006 + 0.043 * t;
	float edge = length(local);
	float port = 1.0 - smoothstep(bearing.z * 0.91 - width, bearing.z * 0.91 + width, edge);
	float seam = abs(phase) / bearing.w;
	float rim = line(edge - bearing.z * 0.95, 0.009, width);
	float row = 1.0 - smoothstep(0.096 - width, 0.096 + width, abs(y));
	vec3 image = vec3(0.083, 0.107, 0.146) * (1.0 - 0.59 * smoothstep(0.38, 0.50, seam));
	vec2 sphere = local / bearing.z;
	float card = 1.0 - smoothstep(0.06, 0.52, abs(sphere.x - 0.38 * sphere.y + 0.25));
	image += vec3(0.69, 0.82, 1.0) * port * (0.14 + 0.76 * card);
	image += vec3(0.91, 0.61, 0.31) * (rim + 0.43 * line(abs(y) - 0.093, 0.014, width));
	float reflection = (0.35 + 0.51 * pow(1.0 - cosine, 3.0)) * exp(-1.85 * t);
	return mix(stock, image, row * reflection * smoothstep(0.05, 0.24, gap));
}

void fragment() {
	vec2 p = plane;
	float radius = length(p);
	float aa = clamp(fwidth(radius) * 0.5, 0.002, 0.03);
	vec2 local = abs(p - round(p));
	float edge = max(local.x, local.y);
	if (FRONT_FACING == upper || edge > 0.411 || radius < 1.354) {
		discard;
	}
	float c = cos(relative_angle);
	float s = sin(relative_angle);
	vec2 cover = abs(mat2(vec2(c, s), vec2(-s, c)) * p);
	float overhang = max(cover.x, cover.y) - 1.48;
	float occlusion = smoothstep(-gap * 0.84, gap * 0.83, overhang);
	float azimuth = atan(p.y, p.x);
	vec3 half_vector = normalize(VIEW + vec3(-0.68, 0.71, 0.38));
	vec2 half_plane = vec2(dot(half_vector, x_axis), dot(half_vector, z_axis));
	// The brushed face catches the softbox along its concentric tool marks.
	float shine = pow(abs(dot(p / radius, half_plane)), 5.0);
	float rib = line(radius - 1.55, 0.018, aa) + line(radius - 1.615, 0.006, aa);
	float slots = smoothstep(0.33, 0.86, cos(azimuth * 96.0));
	vec3 color = vec3(0.23, 0.255, 0.32) * (0.68 + shine) * (0.42 + 0.58 * occlusion);
	color *= 1.0 - 0.64 * rib;
	color += vec3(0.335, 0.241, 0.157) * slots * line(radius - 1.48, 0.037, aa);
	color += vec3(0.13, 0.112, 0.105) * line(radius - 1.574, 0.005, aa);
	// Contact from the bronze washer, machined above the deck.
	float seat = length(abs(p) - vec2(1.235));
	color *= 0.42 + 0.58 * smoothstep(0.08, 0.117, seat);
	float hot = smoothstep(0.04, 0.21, gap);
	color += vec3(0.73, 0.39, 0.16) * (0.17 + 0.12 * slots) * hot * exp(-5.5 * abs(radius - 1.36));
	color = reflected_cage(color, VIEW, p, aa);
	color *= 0.75 + 0.25 * smoothstep(0.0, 0.04, 0.41 - edge);
	ALBEDO = color;
}
