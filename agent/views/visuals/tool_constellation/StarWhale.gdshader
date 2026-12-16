shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform float clock;
uniform float eclipse;
uniform vec3 glance;
uniform vec4 comet;
varying vec3 star_ray;
uniform float pulse;
uniform float presence;
uniform bool daylight;
varying float part;
varying vec3 rest;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031,0.1030,0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x+q.y)*q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.0),f.x),f.y);
}

void vertex() {
	rest = VERTEX;
	star_ray = (VIEW_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz;
	float nose = smoothstep(0.12,0.49,VERTEX.x);
	VERTEX.y -= nose * 0.054 * glance.y;
	VERTEX.z += nose * 0.038 * glance.z;
	VERTEX.y *= 1.0+0.026*sin(clock*1.72);
	part = UV2.x;
	float along = clamp((0.49-VERTEX.x)/0.89,0.0,1.2);
	float wave = clock*2.75 - along*5.6;
	float tail = smoothstep(0.3,1.2,along);
	float angle = -0.35*tail*cos(wave);
	VERTEX.y += (0.012+0.147*tail)*sin(wave);
	VERTEX.z += 0.046*sin(clock*1.22-along*3.0)*tail;
	VERTEX.x += 0.032*tail*pow(abs(sin(wave)),2.0);
	NORMAL.xy = mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)))*NORMAL.xy;
	if (part > 0.5 && part < 1.5) {
		float lift = sin(1.84*clock-1.6*UV.x);
		VERTEX.y += UV.x*(0.076*lift-0.016);
		VERTEX.x -= UV.x*0.032*lift;
		NORMAL.z -= UV2.y*lift*UV.x*0.4*NORMAL.y;
	}
}

float stars(vec2 uv) {
	vec2 cell = floor(uv);
	float seed = hash(cell);
	vec2 p = fract(uv)-0.18-0.64*vec2(hash(cell+2.4),hash(cell+3.6));
	float r = length(p);
	return smoothstep(0.45,0.95,seed)*exp(-r*r*62.0)*(0.72+0.28*sin(seed*151.0+clock*2.4));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	n *= dot(n,VIEW) < 0.0 ? -1.0 : 1.0;
	float rim = pow(max(0.0,1.0-abs(dot(n,normalize(VIEW)))),2.2);
	float key = max(0.0,dot(n,normalize(star_ray-VERTEX+vec3(0.0001))));
	float light = max(dot(n,normalize(vec3(0.41,0.81,0.35))),0.0);
	float u = UV.x;
	float v = abs(UV.y-0.5)*2.0;
	float t = clock*0.17;
	vec2 p = vec2(rest.x,rest.y+abs(rest.z)*0.25);
	float swirl = noise(p*8.0+t)+noise(p*17.0-t)*0.55+noise(p*39.0+t)*0.23;
	float bands = 0.5+0.5*sin(64.0*p.y+6.0*swirl+3.0*t);
	float ripple = pow(bands,8.0);
	float glints = stars(p*47.0)+0.42*stars(p*109.0);
	vec3 night = vec3(0.012,0.032,0.115);
	vec3 ocean = vec3(0.045,0.28,0.68);
	vec3 glow = vec3(0.31,0.97,1.0);
	vec3 amber = vec3(1.0,0.79,0.39);
	if (daylight) {
		night = vec3(0.035,0.13,0.32);
		ocean = vec3(0.14,0.55,0.68);
		glow = vec3(0.64,0.97,1.0);
	}
	vec3 col = mix(night,ocean,clamp(0.37*light+0.44*swirl-0.15,0.0,1.0));
	col += vec3(0.21,0.045,0.42)*max(0.0,1.0-swirl);
	col += glow*(0.32*ripple*swirl+0.22*light*light);
	float crest = pow(0.5+0.5*cos(p.x*9.0+t*10.0),14.0);
	col += (0.24+pulse*0.54)*crest*glow;
	if (part < 0.5) {
		float mouth = 0.61 - 0.29*smoothstep(0.0,0.27,u);
		float jaw = 1.0-smoothstep(0.31,0.68,u);
		float throat = (1.0-smoothstep(mouth-0.03,mouth,v))*jaw;
		float seam = exp(-abs(v-mouth)*105.0)*(1.0-smoothstep(0.18,0.295,u));
		float grooves = 0.5+0.5*cos(98.0*v/(mouth+0.45));
		col = mix(col, mix(vec3(0.055,0.33,0.54), glow,0.25+0.56*grooves),throat*0.93);
		col += amber*seam;
		float eye = length(vec2((u-0.246)*2.65,v-0.422));
		col *= 0.25+0.75*smoothstep(0.028,0.06,eye);
		col += amber*(2.2*exp(-eye*64.0)+0.56*exp(-abs(eye-0.039)*190.0));
		col += glow*pow(1.0-smoothstep(0.0,0.11,u),2.0)*0.34;
	} else {
		float veins = pow(0.5+0.5*cos(66.0*v+u*9.0),5.0);
		col += glow*veins*(0.23+0.52*u);
		col = mix(col,amber,smoothstep(0.78,1.0,u)*0.82);
	}
	col += glints*mix(glow,amber,step(0.55,hash(floor(p*47.0))))*1.65;
	col += glow*(rim*1.36 + 0.15*light) + amber*key*key*0.10;
	float running_light = exp(-abs(0.49-rest.x-fract(clock*0.54)*1.3)*19.0);
	col += amber*pulse*running_light*(0.43+0.36*bands);
	// Moving light glances across the nearest scales as the jet passes.
	vec3 ray = (VIEW_MATRIX*vec4(comet.xyz,1.0)).xyz - VERTEX;
	float incidence = max(0.0,dot(n,normalize(ray+vec3(0.0001))));
	col += amber*comet.w*(0.24+incidence+rim)*exp(-6.5*length(ray));
	float border = presence*1.6 - (0.62-rest.x*0.97) - 0.21*swirl;
	if (border < 0.0) {
		discard;
	}
	col += (amber+0.4*glow)*exp(-abs(border)*22.0);
	if (daylight) {
		col *= vec3(0.85,0.88,0.93)*(1.0-0.6*rim);
	}
	// The body itself silhouettes the sun. The last sliver of backlight
	// follows the moving normal at the dorsal ridge and tips of the flukes.
	vec3 silhouette = night*0.42+0.13*col + 0.46*glints*glow;
	vec3 sunset = daylight ? vec3(0.16,0.75,1.0) : vec3(1.0,0.54,0.095);
	silhouette += sunset*(1.95*rim*rim+0.21*key*key)+vec3(0.21,0.09,0.04)*rim;
	ALBEDO = mix(col, silhouette, eclipse);
}
