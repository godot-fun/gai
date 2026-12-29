shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/sand_dunes/DuneField.gdshaderinc"

// Break the long analytic slopes with low-amplitude wind scour. The finest
// octave still spans several height texels to keep the normals continuous.
float scour(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y) -
	       0.5;
}
void fragment() {
	vec2 p = UV * FIELD_SIZE - FIELD_OFFSET;
	float x = p.x;
	float z = p.y;
	float a = 0.77 * x + 0.58 * z + 0.51 * sin(1.04 * z - x * 0.37) + 0.23 * sin(x * 1.7 + z * 0.28);
	float b = 0.67 * x - 0.81 * z + 0.45 * sin(x * 1.55 + z * 0.65);
	float h = 0.18 + 0.68 * (1.0 - abs(sin(a))) + 0.33 * sin(b) + 0.19 * cos(x * 0.57 + z * 1.83);
	h += 0.09 * sin(x * 1.16 - z * 2.43) + 0.09 * sin(a * 2.0);
	// Lower the basin under the near ridge so distant wave trains do not
	// poke through the sunlit flank.
	h -= 0.98 * (1.0 - smoothstep(4.65, 6.95, z)) * exp(-0.33 * (x - 0.83) * (x - 0.83));
	// Join two foreground crests to the distant dune field with smooth maxima.
	float rim = exp(-abs(sin(a)) * 18.0);
	float crest = x - crest_x(z);
	float flank = abs(crest);
	float steepness = crest < 0.0 ? 0.63 : 0.41;
	float shoulder = 1.0 - exp(-flank * 1.65);
	// Loose sand falls sharply away from the lip, then fans out at the foot.
	float dome = crest_height(z) - flank * steepness;
	dome += shoulder * (0.035 * cos(1.26 * z + 0.75 * crest) + 0.011 * sin(3.12 * z + 1.17 * crest));
	if (crest > 0.0) {
		// The sinusoidal bend dissipates towards the basin.
		dome += 0.22 * sin((6.0 - z) * 1.56) * shoulder * shoulder + 0.085 * flank * shoulder;
	}
	dome -= (1.0 - exp(-flank * 3.5)) * (0.051 + 0.021 * sin(z * 2.2 + crest * 1.4));
	dome += 0.009 * sin(crest * 2.6) * sin(z * 2.65 + crest * 1.5);
	dome += 0.004 * sin(crest * 5.8 + z * 3.1) * sin(flank * 4.0);

	float k = max(0.0, 0.55 - abs(h - dome));
	rim = mix(rim, exp(-flank * 24.0), smoothstep(-0.32, 0.32, dome - h));
	h = max(dome, h) + k * k / 2.2;
	float horn = horn_height(z) - abs(x - horn_x(z)) * 0.56;
	k = max(0.0, 0.48 - abs(h - horn));
	rim = mix(rim, exp(-abs(x - horn_x(z)) * 22.0), smoothstep(-0.28, 0.28, horn - h));
	h = max(h, horn) + k * k / 1.92;
	vec2 wind = vec2(x * 0.91 + z * 0.35, z - x * 0.38);
	float erosion = 0.019 * scour(wind * vec2(1.45, 2.32)) + 0.0053 * scour(wind * vec2(3.61, 5.5) + 11.3) +
	                0.0014 * scour(wind * vec2(9.7, 12.3));
	h += erosion * (1.0 - 0.8 * rim);
	// The third channel records exposed lips, including the distant dunes.
	COLOR = vec4(pack_height(h), rim, 1.0);
}
