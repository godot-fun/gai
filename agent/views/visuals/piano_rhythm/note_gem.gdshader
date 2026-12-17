shader_type canvas_item;
render_mode unshaded;

// The engraved silhouette is still drawn by MusicNotationRenderer. Shade
// the interior of the notehead in its own frame, including the tilted rim.
instance uniform bool daylight = false;
instance uniform bool hollow = false;
instance uniform vec3 pigment = vec3(0.5, 0.9, 1.0);
uniform vec2 radius;
uniform float tilt;
varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float s = sin(tilt);
	float c = cos(tilt);
	vec2 p = vec2(local.x * c + local.y * s, local.y * c - local.x * s) / radius;
	float d = length(p);
	if (d < 1.08 && !hollow) {
		vec3 n = vec3(p, sqrt(max(0.0, 1.0 - d * d)));
		float top = dot(n, vec3(-0.42, -0.65, 0.63));
		float edge = exp2(-pow(abs(d - 0.91) * 11.0, 2.0));
		float sparkle = exp2(-66.0 * dot(p + vec2(0.28, 0.44), p + vec2(0.28, 0.44)));
		float focus = exp2(-9.2 * dot(p - vec2(0.16, 0.62), p - vec2(0.16, 0.62)));
		vec3 nacre = pigment * (daylight ? 0.67 : 0.82);
		nacre *= 0.64 + 0.47 * top;
		nacre += pigment * focus * 0.91;
		vec3 gold = daylight ? vec3(0.95, 0.64, 0.33) : vec3(1.0, 0.92, 0.63);
		nacre = mix(nacre, gold, 0.72 * edge);
		nacre = mix(nacre, vec3(1.0), min(1.0, 1.35 * sparkle + 0.32 * smoothstep(0.65, 0.91, top)));
		COLOR.rgb = nacre;
	} else if (abs(local.y) < 53.0) {
		float sheen = 0.5 + 0.5 * sin(0.134 * local.y + 0.055 * local.x);
		COLOR.rgb = mix(COLOR.rgb, pigment, 0.61 * sheen);
	}
}
