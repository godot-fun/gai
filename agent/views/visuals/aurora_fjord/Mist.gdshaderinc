uniform sampler2D mist_field : repeat_enable, filter_linear;
uniform float mist_time;

// Read the large eddy first, then use its velocity to turn a finer
// current through the plume. Return density, uplift and light on the edges.
vec3 vapour(vec2 p, float t) {
	vec4 flow = textureLod(mist_field,p+vec2(0.00165,-0.0013)*t,0.0)-0.5;
	vec2 q = 3.34*p+0.213*flow.ba;
	vec4 fine = textureLod(mist_field,q-vec2(0.0027,0.013)*t,0.0)-0.5;
	return vec3(flow.r+0.735*fine.r,flow.a+0.416*fine.b,flow.g+0.58*fine.g);
}

// Condensation falls off faster underneath the bank. Its upper surface
// catches more light where the density drops off toward the sky.
vec3 through_mist(vec3 scene, vec3 tint, vec3 cloud, float altitude, float amount) {
	float below = min(0.0,altitude);
	float thickness = cloud.x - 0.374*altitude*altitude - 0.44*below*below;
	float tau = amount*smoothstep(-0.438,0.492,thickness+0.112*mist);
	float lighting = 0.928+0.26*altitude+0.452*cloud.z;
	if (dawn) lighting = 0.47+0.51*lighting;
	return mix(scene,tint*lighting,1.0-exp(-tau));
}
