shader_type canvas_item;

uniform float tiles;
uniform float inner_radius;
uniform float thickness;

varying vec2 local;
varying vec4 modulation;

void vertex() {
	local = VERTEX;
	modulation = COLOR;
}

void fragment() {
	// Recover polar coordinates instead of interpolating across the diagonal
	// of each wedge. The angular gradient stays continuous across tile seams.
	float radius = length(local);
	vec2 radial = local / radius;
	vec2 tangent = vec2(-radial.y, radial.x);
	float turns = atan(local.y, local.x) / TAU;
	vec2 uv = vec2((radius - inner_radius) / thickness, fract(turns * tiles));
	vec2 scale = vec2(1.0 / thickness, tiles / (TAU * radius));
	vec2 x = dFdx(local);
	vec2 y = dFdy(local);
	vec2 dx = vec2(dot(x, radial), dot(x, tangent)) * scale;
	vec2 dy = vec2(dot(y, radial), dot(y, tangent)) * scale;
	vec2 sx = dx / TEXTURE_PIXEL_SIZE;
	vec2 sy = dy / TEXTURE_PIXEL_SIZE;
	float footprint = max(dot(sx, sx), dot(sy, sy));

	// Keep native-size text sharp and filter subpixel chart strokes at a distance.
	if (footprint > 1.0) {
		float spread = 0.25 * smoothstep(1.0, 3.0, footprint);
		vec2 a = (dx + dy) * spread;
		vec2 b = (dx - dy) * spread;
		vec4 tile = textureLod(TEXTURE, uv + a, 0.0) + textureLod(TEXTURE, uv - a, 0.0);
		tile += textureLod(TEXTURE, uv + b, 0.0) + textureLod(TEXTURE, uv - b, 0.0);
		COLOR = tile * 0.25 * modulation;
	} else {
		COLOR = textureLod(TEXTURE, uv, 0.0) * modulation;
	}
}
