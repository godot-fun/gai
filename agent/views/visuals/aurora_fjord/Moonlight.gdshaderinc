// Both the reflected landscape and the native display use the same projected
// hemisphere. Work only on the small disc when resolving its finer detail.
uniform sampler2D lunar_surface : repeat_disable, filter_linear;
const float MOON_RADIUS = 0.0406;

float illuminated_limb(vec2 q) {
	return smoothstep(-0.92,0.39,dot(q,vec2(0.922,-0.385)));
}

vec3 moon_color(vec2 q, float pixel) {
	vec2 uv = q*0.5+0.5;
	vec3 rock = sample_surface(lunar_surface,uv,vec2(0.5*pixel)).rgb;
	float side = illuminated_limb(q);
	float rim = smoothstep(0.28,1.0,dot(q,q));
	vec3 veil = vec3(0.68,0.84,1.08)*(0.124+0.159*rim+0.10*mist);
	rock *= vec3(1.048,1.036,1.053);
	return rock + (1.0-rock)*(veil+0.133*side+0.109*rim);
}

// Extinction near the horizon and glare from the aurora hide faint stars.
float star_visibility(float y, vec3 sky, float moon_r) {
	float light = dot(sky,vec3(0.23,0.58,0.19));
	float extinction = (1.0-smoothstep(0.27,0.57,y))*smoothstep(MOON_RADIUS+0.007,0.188,moon_r);
	return extinction * (1.0-0.71*smoothstep(0.20,0.87,light))*(1.0-0.39*mist);
}

// Resolve the brightest stars with cores of roughly one display pixel.
// The same cells are visible as softer pinpoints in the reflection.
vec3 star_cores(vec2 p, float pixel) {
	vec2 grid = p*42.0;
	vec4 seed = cell_seeds(floor(grid)+31.0);
	if (seed.r < 0.38) return vec3(0.0);
	float m = (seed.r-0.38)/0.62;
	float power = m*m*m*m;
	float margin = 0.064+0.14*power;
	vec2 d = fract(grid)-mix(vec2(margin),vec2(1.0-margin),seed.gb);
	float radius = 42.0*max(0.53*pixel,0.000239+0.00027*power);
	float r2 = dot(d,d)/(radius*radius);
	if (r2 > 5.0+108.0*power) return vec3(0.0);
	float core = exp(-r2);
	float halo = power*power*0.115*exp(-0.050*r2) + 0.048*power*exp(-0.29*r2);
	float phase = 67.0*seed.g + time_s*(0.92+1.56*seed.b);
	float sparkle = 0.95+0.10*sin(phase)+0.077*sin(2.13*phase+23.0*seed.a);
	vec3 tint = mix(vec3(0.51,0.72,1.0),vec3(0.99,0.97,1.0),smoothstep(0.05,0.62,seed.a));
	tint = mix(tint,vec3(1.0,0.62,0.31),smoothstep(0.75,1.0,seed.a));
	return tint*(core+halo)*(0.29+1.37*power)*sparkle;
}
