// Shared elevation and materials for the direct and grazing optical paths.
uniform sampler2D city : repeat_disable, filter_linear;
uniform vec2 city_span;
uniform float midnight; // seconds relative to the highest point of the moon
const float TRANSIT = 2.14;

vec4 city_mask(vec2 p, float pixel) {
	vec2 uv = vec2(0.5, 1.0) + p*vec2(1.0,-1.0)/city_span;
	vec2 offset = 0.266*pixel/city_span;
	return 0.25*(textureLod(city,uv + offset,0.0) + textureLod(city,uv - offset,0.0)
		+ textureLod(city,uv + vec2(offset.x,-offset.y),0.0) + textureLod(city,uv - vec2(offset.x,-offset.y),0.0));
}

// Glazed tiles reflect the cool zenith. Gilded ribs and scallops pick up
// the low sun. Latitude runs from the gallery to the tip of the dome.
vec3 enamel(vec2 uv, float depth) {
	float u = clamp(2.0*uv.x - 1.0,-1.0,1.0);
	float v = uv.y;
	float a = asin(u);
	vec3 normal = normalize(vec3(u,1.54*sin(v*3.96 - 0.72),sqrt(max(0.0,1.0-u*u))));
	vec3 light = normalize(vec3(-0.89,0.34,-0.49 + 0.2*sin(0.37*clock.x)));
	vec3 half_vector = normalize(light + vec3(0.0,0.0,1.0));
	float bevel = pow(abs(cos(a*9.0)),0.62);
	float specular = pow(max(0.0,dot(half_vector,normal)),26.0);
	float rim = smoothstep(-0.21,0.71,dot(normal,light));
	float cool = (0.22 + 0.78*max(normal.y,0.0))*(0.58 - 0.31*u);
	vec3 jade = mix(vec3(0.016,0.061,0.141),vec3(0.027,0.569,0.674),cool*(light_theme ? 1.16 : 0.96));
	jade *= 0.81 + bevel*0.23;
	jade += airglow()*(rim*0.44 + specular*0.84);
	jade += night*vec3(0.081,0.235,0.318)*cool;
	float feather = 0.097 + 0.28*pow(abs(u),6.0) + 0.65*pow(v,4.0);
	float seam = 1.0 - smoothstep(0.105-feather,0.105+feather,abs(sin(a*9.0)));
	float lattice = 0.084 + 0.062*abs(sin(a*13.0));
	float trim = bell((v - lattice)*85.0) + bell((v - 0.042)*104.0);
	float jewel = pow(abs(cos(a*13.0)),7.0)*bell((v - 0.177)*67.0);
	vec3 gilt = vec3(1.0,0.654,0.256)*(0.41 + 0.42*rim - 0.16*u) + 0.24*specular;
	vec3 roof = mix(jade,gilt,clamp(0.76*seam + trim + jewel*1.4,0.0,1.0));
	return mix(mix(vec3(0.49,0.261,0.221),vec3(0.098,0.232,0.337),night),roof,smoothstep(0.12,0.77,depth));
}

const vec2 CROWN = vec2(0.072,0.266);

vec3 architecture(vec3 sky, vec2 p, float pixel, float fold) {
	vec4 plate = city_mask(p, pixel);
	float depth = clamp(plate.r/max(0.001, plate.a), 0.0, 1.0);
	float scatter = bell((p.x - key_light().x)*4.0);
	vec3 umbra = light_theme ? vec3(0.20,0.15,0.25) : vec3(0.012,0.034,0.113);
	umbra += accent.rgb*0.036;
	vec3 body = mix(sky, umbra, 0.28 + depth*0.791);
	body += mix(vec3(0.46,0.119,0.041),vec3(0.081,0.384,0.533),night)*scatter*(0.76 - depth*0.64);
	// After the transit the light runs from the dome to the outer arcade.
	float transit = midnight - TRANSIT;
	float wave = bell((length((p-CROWN)*vec2(1.0,0.73)) - transit*0.35)*27.0);
	vec2 paint = plate.gb / max(plate.a,0.001);
	if (paint.x > 0.548) {
		vec2 glaze_uv = vec2(depth,paint.y);
		depth = clamp((paint.x - 0.56)/0.43,0.0,1.0);
		vec3 roof = enamel(glaze_uv,depth);
		body = mix(sky,roof,clamp(depth*0.99 + 0.15,0.0,1.0));
		body += wave*vec3(0.93,0.447,0.157)*(0.42 + roof.r);
	} else {
		body += mix(vec3(0.98,0.474,0.133),vec3(0.388,0.742,0.929),night)*paint.x*(0.54 + scatter*0.72);
		float window = cells(floor(p*vec2(193.0,83.0))).r;
		float flicker = 0.94 + 0.18*sin(clock.x*2.3 + window*32.0);
		float lamp = flicker*(0.39 + 1.58*night + 0.52*activity.z + 0.64*smoothstep(window-0.14,window+0.14,suspension));
		body += vec3(1.0,0.697,0.212)*(paint.y*(lamp + 3.2*wave) + 1.24*wave*paint.x);
		body += vec3(0.306,0.132,0.022)*wave*(0.43 + 0.57*depth);
	}
	// Sunlight focuses in the rose window. The glow strengthens as the
	// displaced lower branch pulls away from the foot of the arcade.
	vec2 core = p - vec2(0.072,0.091);
	float rosette = bell(length(core)*84.0) + 0.36*bell(length(core)*35.0);
	rosette += bell(length(core*vec2(26.0,651.0)))*0.38;
	body += vec3(1.0,0.573,0.114)*rosette*(0.27 + 0.61*suspension + 0.67*night + 1.15*wave);
	sky = mix(sky, body, plate.a*fold);
	vec2 crown = p - CROWN;
	float moon = 1.0 - smoothstep(0.0063-pixel,0.0063+pixel,length(crown));
	moon *= smoothstep(0.0052-pixel,0.0052+pixel,length(crown-vec2(0.0023,0.0023)));
	sky = mix(sky,vec3(1.0,0.665,0.157),moon*fold);
	vec2 glint = crown - vec2(0.0038,0.0045);
	float flare = 0.66*bell(length(glint)*187.0) + 0.57*bell(length(glint*vec2(26.0, 898.0)));
	float flash = 0.23 + 0.80*pow(0.5 + 0.5*cos(clock.x*1.34 - 2.6), 8.0);
	sky += vec3(1.0,0.64,0.24)*flare*(flash + 2.71*bell(transit*6.2))*fold;
	return sky;
}
