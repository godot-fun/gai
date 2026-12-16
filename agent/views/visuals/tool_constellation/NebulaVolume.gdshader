shader_type canvas_item;
render_mode unshaded, blend_disabled;

// March the same off-axis rays as the 3D camera, from the viewing side of the
// cloud to the far side. RG packs successive Z slices of tileable value noise.
uniform sampler2D grain : repeat_enable, filter_linear;
uniform mat3 view_to_world;
uniform vec2 field_center;
uniform vec2 axes;
uniform vec2 pan;
uniform float inverse_distance;
uniform float clock;
uniform vec3 comet;
uniform float luminosity;
uniform float opening;
uniform float eclipse;
uniform bool daylight;
uniform vec4 cyan : source_color;
uniform vec4 azure : source_color;
uniform vec4 amber : source_color;

float field(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec2 texel = cell.xy + f.xy + vec2(37.0,17.0)*cell.z + 0.5;
	vec2 layers = textureLod(grain,texel/128.0,0.0).rg;
	return mix(layers.x,layers.y,f.z);
}

float fog(vec3 p) {
	mat3 m = mat3(vec3(0.0,0.8,0.6),vec3(-0.8,0.36,-0.48),vec3(-0.6,-0.48,0.64));
	float f = field(p) * 0.53;
	p = (m*p)*2.13 + 5.17;
	f += field(p)*0.27;
	p = (m*p)*2.07 + 0.84;
	f += field(p)*0.14;
	f += field(p*2.38)*0.06;
	return f;
}

void fragment() {
	vec2 lateral = (UV-field_center)/axes;
	vec3 ray = vec3(-(lateral+pan)*inverse_distance,1.0);
	vec3 origin = vec3(lateral,0.0);
	float jitter = textureLod(grain,FRAGCOORD.xy/128.0,0.0).r-0.5;
	const int STEPS = 24;
	const float DZ = 2.96 / float(STEPS);
	float ds = DZ*length(ray);
	vec3 step_world = view_to_world * ray;
	vec3 origin_world = view_to_world * origin;
	vec3 beacon = view_to_world*comet;
	float transmission = 1.0;
	vec3 scattered = vec3(0.0);
	float t = clock*0.022;
	for (int i = 0; i < STEPS; i++) {
		float z = 1.38-(float(i)+0.5+0.165*jitter)*DZ;
		vec3 p = origin_world+step_world*z;
		float r = length(p);
		// A tilted, flared disk with a hollow near the central star.
		vec3 q = vec3(p.x,0.58*p.y+0.815*p.z,0.58*p.z-0.815*p.y);
		float altitude = q.z+0.072*sin(3.2*q.x-t*1.7)+0.056*q.x;
		if (r > 1.62 || abs(altitude)>0.72) {
			continue;
		}
		float theta = -1.84*log(0.18+r)+1.28+t;
		q.xy = mat2(vec2(cos(theta),sin(theta)),vec2(-sin(theta),cos(theta))) * q.xy;
		float twist = field(q*2.6+t*0.29)-0.5;
		float h = altitude + 0.26*twist;
		float lane = q.y-0.39*twist;
		float arm = exp(-lane*lane*12.0);
		float mask = (1.0-smoothstep(0.84,1.52,r))*smoothstep(0.09,0.39,r);
		mask *= 1.0-smoothstep(1.24*opening,1.24*opening+0.31,r);
		mask *= exp(-h*h*(8.2+5.4*arm))*(0.24+arm*1.2);
		if (mask<0.006) {
			continue;
		}
		vec3 st = (q+vec3(0.11,-0.08,0.07)*twist)*vec3(5.7,8.7,6.1)+vec3(t,0.0,-0.53*t);
		float cloud = fog(st);
		float density = mask * smoothstep(0.39,0.72,cloud);
		// A light sample toward the sun gives each bank an illuminated rim
		// and a shaded interior. Accumulate extinction front-to-back.
		float sunward = field(st-q*0.54);
		float light = clamp(1.22 + 1.6*(cloud-sunward)-0.53*sunward,0.06,1.45);
		float hot = exp(-9.0*length(p-beacon))*luminosity;
		vec3 purple = daylight ? vec3(0.43,0.32,0.62) : vec3(0.37,0.16,0.77);
		vec3 tint = mix(purple,azure.rgb,smoothstep(-0.81,0.54,q.x+twist));
		tint = mix(tint,cyan.rgb,clamp(0.58*arm*light+0.33*cloud,0.0,1.0));
		tint = mix(tint,amber.rgb,clamp(0.58*smoothstep(0.17,0.52,twist+0.2*lane)+hot*1.8,0.0,1.0));
		tint *= (0.43+0.64*light)*(1.0-0.42*eclipse)+hot*1.9;
		float opacity = 1.0-exp(-density*ds*(1.46+1.4*hot));
		scattered += transmission*tint*opacity;
		transmission *= 1.0-opacity;
	}
	COLOR = vec4(scattered,1.0-transmission);
}
