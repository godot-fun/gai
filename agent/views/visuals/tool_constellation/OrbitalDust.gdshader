shader_type canvas_item;
render_mode unshaded;

uniform vec2 axes;
uniform vec4 spread;
uniform vec4 radii;
uniform vec3 basis_x[4];
uniform vec3 basis_y[4];
uniform float perspective;
uniform float clock;
uniform float orbit_time;
uniform vec2 pan;
uniform float density;
uniform float kick;
uniform vec4 cold : source_color;
uniform vec4 warm : source_color;
varying float intensity;
varying float heat;
varying float bloom;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	int layer = int(seed.w);
	float open = spread[layer];
	float radius = radii[layer];
	float phase = seed.x*6.283185 + orbit_time*(0.09 + 0.18*seed.y)/radius;
	float side = seed.z*2.0-1.0;
	float scatter = side*side*side;
	float wave = sin(phase*3.0-clock*0.23+seed.w);
	float drift = scatter*(0.022+0.13*wave*wave);
	vec3 u = basis_x[layer];
	vec3 v = basis_y[layer];
	vec3 orbit = u*cos(phase) + v*sin(phase);
	vec3 point = orbit*(radius+drift) + cross(u,v)*scatter*0.06*sin(seed.y*725.0);
	point *= open;
	float lens = 1.0/(1.0-point.z*perspective);
	vec2 center = point.xy*axes*lens + pan*(lens-1.0);
	float depth = smoothstep(-0.8,0.9,point.z);
	float glint = pow(0.5 + 0.5*sin(clock*(1.3+seed.z)+seed.x*430.0), 5.0);
	float bright = pow(seed.y, 9.0);
	bloom = smoothstep(0.52,0.9,point.z)*pow(seed.z,7.0);
	float size = (1.6+2.1*bright+glint)*density*lens*(0.56+0.84*depth);
	vec2 tangent = normalize((v*cos(phase)-u*sin(phase)).xy*axes);
	vec2 d = VERTEX*size*(1.0+3.3*bloom);
	d.x *= 1.0 + kick * 3.9 * depth*(1.0-0.78*bloom);
	VERTEX = center + mat2(tangent,vec2(-tangent.y,tangent.x))*d;
	intensity = (1.0-0.3*kick)*open*(0.27+0.64*depth)*(0.42+0.72*glint+0.4*bright+kick*0.08);
	heat = smoothstep(0.88,0.99,seed.z);
}

void fragment() {
	vec2 d = UV*2.0-1.0;
	float a = max(0.0,1.0-dot(d,d));
	COLOR = vec4(mix(cold.rgb,warm.rgb,heat),COLOR.a*a*a*intensity*(1.0-bloom*0.8));
}
