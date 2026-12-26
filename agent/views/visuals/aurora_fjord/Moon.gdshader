shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D terrain : repeat_disable, filter_linear;

float height_at(vec2 uv) {
	return textureLod(terrain,uv,0.0).r;
}

vec3 lunar_ground(vec3 n) {
	vec2 p = 2.0*n.xy/(1.0+n.z);
	vec2 uv = p/4.2+0.5;
	vec3 material = textureLod(terrain,uv,0.0).rgb;
	vec2 texel = 1.0/vec2(textureSize(terrain,0));
	vec2 slope = vec2(height_at(uv+vec2(texel.x,0.0))-height_at(uv-vec2(texel.x,0.0)),
		height_at(uv+vec2(0.0,texel.y))-height_at(uv-vec2(0.0,texel.y)));
	float scale = 1.0+0.25*dot(p,p);
	slope *= 0.022*scale/(8.4*texel);
	vec3 dx = vec3(1.0,0.0,-0.5*p.x) - 0.5*p.x*n;
	vec3 dy = vec3(0.0,1.0,-0.5*p.y) - 0.5*p.y*n;
	vec3 normal = normalize(n - slope.x*dx - slope.y*dy);
	vec3 sun = normalize(vec3(0.418,-0.173,0.892));
	float direct = dot(n,sun);
	float incidence = max(0.0,dot(normal,sun));
	// Trace the light across the surrounding relief. A crater's far rim can
	// catch the sun while its floor remains shaded at the terminator.
	vec2 ray = vec2(dot(sun,dx),dot(sun,dy));
	float visibility = smoothstep(-0.058,0.042,direct);
	float step_size = 0.006;
	for (int i=0; i<8; i++) {
		vec2 sample_uv = uv + ray * (step_size*scale/4.2);
		float horizon = (height_at(sample_uv)-material.r)*0.022/step_size - 0.5*step_size;
		visibility = min(visibility,smoothstep(-0.073,0.066,direct-horizon));
		step_size *= 1.55;
	}

	// Diffuse backscatter on powdered rock gives a softer falloff than a
	// matte sphere. Earthshine keeps a trace of relief on the dark crescent.
	float scatter = min(1.15, 2.0*incidence/(incidence+max(0.09,normal.z)));
	float flux = (0.14+0.61*scatter+0.25*incidence) * visibility;
	float albedo = material.g + 0.91*(material.b-0.25);
	float light = sqrt(0.013+0.987*flux)*albedo;
	vec3 earth = vec3(0.043,0.061,0.084)*(0.45+0.68*albedo);
	vec3 tint = mix(vec3(0.90,0.942,0.997),vec3(1.0,0.988,0.958),smoothstep(0.44,0.82,albedo));
	return earth + tint*light;
}

void fragment() {
	vec2 q = 2.0*UV-1.0;
	vec3 n = normalize(vec3(q,sqrt(max(0.0,1.0-dot(q,q)))));
	COLOR = vec4(lunar_ground(n),1.0);
}
