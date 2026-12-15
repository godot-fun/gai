shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float aperture;
uniform float opacity;
uniform float field;
uniform bool night;

void fragment() {
	vec4 raw = texture(TEXTURE, UV);
	float iris = smoothstep(aperture, aperture + 0.061, length(UV - 0.5)*field);
	float light = max(raw.r, max(raw.g, raw.b));
	float coverage = night ? (0.64 + 0.34*light) : (0.86 - 0.12*light);
	COLOR = raw * (coverage * iris * opacity);
}
