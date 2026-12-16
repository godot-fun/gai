shader_type canvas_item;
render_mode unshaded;

uniform vec2 axes;
uniform vec4 spread;
uniform vec4 radii;
uniform vec3 basis_x[4];
uniform vec3 basis_y[4];
uniform float perspective;
uniform float clock;
uniform float completion;
uniform float orbit_time;
uniform vec2 pan;
uniform float density;
uniform float kick;
uniform float gathering;
uniform vec3 swimmer;
uniform vec3 heading;
uniform float span;
uniform float release;
uniform vec3 contact_point;
uniform float contact_phase;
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
	point *= open*(1.0-0.062*gathering);

	// Divert nearby grains around the whale and let them curl back behind it.
	float wake = 0.0;
	if (span>0.001) {
		vec3 delta = (point-swimmer)/span;
		float along = dot(delta,heading);
		vec3 across = delta - heading*clamp(along,-0.86,0.38);
		float d = length(across);
		wake = (1.0-smoothstep(0.07,0.32,d))*(1.0-smoothstep(0.55,1.1,-along));
		vec3 side_axis = across/max(d,0.001);
		float turbulence = sin(12.0*along+clock*2.75)*smoothstep(0.08,0.52,-along);
		point += (side_axis+cross(heading,side_axis)*0.75*turbulence)*span*0.124*wake;
	}

	// Displace only the grains intersecting the expanding shell. The near
	// and far rims meet it at different times even when they overlap on screen.
	float resonance = 0.0;
	if (contact_phase > 0.0 && contact_phase < 1.0) {
		vec3 delta = point - contact_point;
		float distance_3d = length(delta);
		float front = 0.87*contact_phase*(2.0-contact_phase);
		float band = (distance_3d-front)/(0.035+0.095*contact_phase);
		resonance = exp(-band*band)*smoothstep(0.0,0.08,contact_phase)*(1.0-contact_phase);
		point += delta/max(0.001,distance_3d)*resonance*(0.02+0.049*seed.y);
	}

	// A shell of ejected sparks turns into the belts. On exit the same seeds
	// spiral inward before escaping along their own 3D rays.
	float azimuth = seed.x*6.283185 + seed.w + 0.37*min(clock,3.0);
	float latitude = seed.y*1.92-0.96;
	vec3 ray = vec3(vec2(cos(azimuth),sin(azimuth))*sqrt(1.0-latitude*latitude),latitude);
	float birth = 1.0-exp(-2.35*clock);
	float start = 0.22+seed.w*0.42+seed.z*0.25;
	float forming = 1.0-smoothstep(start,start+1.35,clock);
	float exit_time = smoothstep(0.62,1.0,completion);
	float gather = smoothstep(0.0,0.41,completion)*(1.0-smoothstep(0.42,0.65,completion));
	float twist = phase + 5.5*completion + radius*3.14 + 0.55*seed.y;
	vec3 curl = vec3(cos(twist),sin(twist)*0.68,sin(twist)*0.6)*(0.36+0.19*seed.z);
	vec3 cloud = ray*(0.16+0.58*seed.z)*birth;
	point += cloud*forming*(1.0-open)*(1.0-smoothstep(0.0,0.3,completion));
	point += curl*gather*(1.0-open);
	point += ray*(0.41+seed.z*1.52)*(1.0-pow(1.0-exit_time,2.5));
	float flash = max(exit_time,forming*birth*(1.0-open)*(1.0-smoothstep(0.45,1.55,clock)));
	float sparks = max(0.6*gather,flash);
	float visibility = max(open,max(forming*birth,gather)*(1.0-smoothstep(0.45,0.62,completion)));
	visibility = max(visibility,smoothstep(0.0,0.14,exit_time));
	float lens = 1.0/(1.0-point.z*perspective);
	vec2 center = point.xy*axes*lens + pan*(lens-1.0);
	float depth = smoothstep(-0.8,0.9,point.z);
	float glint = pow(0.5 + 0.5*sin(clock*(1.3+seed.z)+seed.x*430.0), 5.0);
	float bright = pow(seed.y, 9.0);
	bloom = smoothstep(0.52,0.9,point.z)*pow(seed.z,7.0);
	float size = (1.6+2.1*bright+glint)*density*min(lens,1.4)*(0.56+0.84*depth);
	size *= 1.0-0.28*flash+1.1*resonance;
	vec2 tangent = normalize((v*cos(phase)-u*sin(phase)).xy*axes);
	if (flash > 0.001 && dot(center,center) > 0.001) {
		tangent = normalize(center);
	}
	vec2 d = VERTEX*size*(1.0+3.3*bloom);
	d.x *= 1.0+flash*seed.y*(5.0+32.0*exit_time)*(1.0-exit_time);
	d.x *= 1.0 + kick * 3.9 * depth*(1.0-0.78*bloom);
	VERTEX = center + mat2(tangent,vec2(-tangent.y,tangent.x))*d;
	intensity = (1.0-0.3*kick)*(1.0-0.44*flash)*visibility*(0.27+0.64*depth+sparks*0.6)*(0.42+0.72*glint+0.4*bright+kick*0.08);
	intensity += visibility*(resonance*0.85 + wake*0.71 + release*0.39);
	heat = max(smoothstep(0.88,0.99,seed.z),max(smoothstep(0.15,0.68,completion),smoothstep(0.08,0.64,resonance)));
	heat = max(heat, max(0.54*wake, 0.7*release));
}

void fragment() {
	vec2 d = UV*2.0-1.0;
	float a = max(0.0,1.0-dot(d,d));
	COLOR = vec4(mix(cold.rgb,warm.rgb,heat),COLOR.a*a*a*intensity*(1.0-bloom*0.8));
}
