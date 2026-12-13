shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float airborne = 0.0;
void fragment() {
	vec2 p = UV - vec2(0.524,0.52);
	float soft = 1.0-smoothstep(0.14,0.475,length(p*vec2(0.91,0.89)));
	float contact = 1.0-smoothstep(0.15,0.35,length(p));
	ALBEDO = vec3(0.19,0.093,0.08);
	ALPHA = 0.205*soft*(1.0-0.42*airborne) + 0.35*contact*(1.0-airborne);
}
