uniform sampler2D wayfarer : repeat_disable, filter_linear;
uniform vec3 lantern; // UV and height of the staff gesture
const float CARAVAN = 1.14;
const float CAMP_HEIGHT = 0.176;
vec3 grazing_light() {
	return mix(vec3(1.0,0.464,0.101),vec3(0.211,0.571,0.966),night);
}

vec2 camp_uv(vec2 p) {
	return (p*1000.0/CARAVAN + vec2(112.0,111.0))/vec2(224.0,128.0);
}

vec3 travellers(vec3 color, vec2 pos, float pixel, inout float depth) {
	vec2 uv = camp_uv(pos);
	vec2 lamp = (uv-lantern.xy)*vec2(0.224,0.128);
	float pulse = 0.81 + 0.105*sin(clock.x*5.41) + 0.064*sin(clock.x*11.0);
	float power = pulse*(1.0 + 0.34*night + 0.81*lantern.z);
	vec3 gold = vec3(1.0,0.542,0.112);
	if (all(greaterThan(uv,vec2(0.0))) && all(lessThan(uv,vec2(1.0)))) {
		vec2 d = vec2(0.25/0.224,0.25/0.128)*pixel/CARAVAN;
		vec4 plate = 0.25*(textureLod(wayfarer,uv+d,0.0) + textureLod(wayfarer,uv-d,0.0)
			+ textureLod(wayfarer,uv+vec2(d.x,-d.y),0.0) + textureLod(wayfarer,uv-vec2(d.x,-d.y),0.0));
		depth = mix(depth,0.82,plate.a);
		float rim = max(0.0,plate.a - textureLod(wayfarer,uv + vec2(0.005,-0.006),0.0).a);
		vec3 shade = light_theme ? vec3(0.199,0.128,0.191) : vec3(0.023,0.014,0.041);
		vec3 light = vec3(1.0,0.326,0.044)*plate.r + vec3(0.041,0.36,0.497)*plate.g;
		color = mix(color,shade,plate.a) + light + grazing_light()*rim*0.71;
		float side = max(0.0,plate.a-textureLod(wayfarer,uv+vec2(0.007,-0.004),0.0).a);
		color += gold*side*power*bell(length(lamp)*27.0);
		color += vec3(1.0,0.886,0.438)*plate.b;
	}
	// The glow is larger than the silhouette atlas. Let it pass the
	// right-hand edge of the atlas as the lamp swings out on its chain.
	float halo = bell(length(lamp)*127.0) + 0.263*bell(length(lamp)*43.0);
	float glint = bell(length(lamp*vec2(28.0,679.0))) + 0.6*bell(length(lamp*vec2(851.0,65.0)));
	return color + gold*power*(halo + glint*0.286*lantern.z);
}

float cast_shadow(float x, float fall, float pixel) {
	// The ridge receives longer shadows near moonrise and sunset.
	vec2 light = key_light();
	float lean = 1.56 + 1.87*light.x;
	float elevation = 0.63 + 1.25*max(0.0,light.y);
	vec2 uv = camp_uv(vec2(x + fall*lean, -fall*elevation));
	if (any(lessThan(uv,vec2(0.0))) || any(greaterThan(uv,vec2(1.0)))) {
		return 0.0;
	}
	vec2 d = vec2(0.82,1.33)*(pixel + 0.052*fall)/0.224;
	float shade = textureLod(wayfarer,uv,0.0).a*0.28;
	shade += textureLod(wayfarer,uv+d,0.0).a*0.18 + textureLod(wayfarer,uv-d,0.0).a*0.18;
	shade += textureLod(wayfarer,uv+vec2(d.x,-d.y),0.0).a*0.18 + textureLod(wayfarer,uv-vec2(d.x,-d.y),0.0).a*0.18;
	return shade*exp(-fall*15.0)*(0.46 + 0.54*smoothstep(-0.08,0.104,light.y));
}

// Profile heights increase down the screen. The caravan has a short,
// gently sloping saddle. Wind has eroded the lee side into a long apron.
vec3 ridgelines(float x, float camp_x) {
	float offset = x + 0.072;
	float edge = 1.0 - exp(-pow(sqrt(offset*offset + 0.00084)*1.97,1.37));
	float wave = fog(vec2(x*7.0,61.73)) - 0.5;
	float dx = x - camp_x;
	float hill = 0.236 - 0.158*edge + 0.031*sin(x*12.0) + 0.037*wave;
	hill += 0.081*bell((dx + 0.037)*7.02);
	float middle = 0.319 - 0.201*edge + 0.040*sin(9.0*x + 0.85) + 0.014*wave;
	float crest = 0.329 - 0.141*bell(dx*4.23) - 0.157*bell((x - 0.684)*3.72);
	crest += 0.031*sin(9.79*x + 0.54) + 0.009*wave - 0.067*bell((x+0.94)*8.0);
	crest = mix(CAMP_HEIGHT + dx*dx/CARAVAN,crest,smoothstep(0.089,0.242,abs(dx)));
	return vec3(hill,middle,crest);
}

float sand_ripples(vec2 p, float d, float grain, float pixel) {
	vec2 q = vec2(p.x - 0.49*d, p.y - 0.28*d);
	float ripple = fog(q*vec2(10.0,15.0));
	float swell = cells(q*vec2(12.0,4.0)).r;
	float arc = 332.0*sqrt(abs(d) + 0.034)*0.69 + 99.0*q.x;
	arc += 59.0*q.y + ripple*6.1 + 5.4*swell;
	float fold = sin(arc + 0.87*sin(arc) + 0.34*grain);
	float edge = pow(0.5 + 0.5*fold,3.0);
	return mix(0.92,0.71 + 0.46*edge + 0.19*ripple,1.0-smoothstep(0.0021,0.006,pixel));
}

vec3 slope_color(float d, float slope, float grain, float ripple, float exposure) {
	float face = smoothstep(-0.076,0.83,slope);
	float dist = abs(d);
	float sun = face*exp(-dist*(10.6 + 21.3*(1.0-face)));
	vec3 umbra = light_theme ? vec3(0.736,0.471,0.456) : vec3(0.036,0.032,0.093);
	vec3 shade = light_theme ? vec3(0.978,0.537,0.318) : vec3(0.388,0.129,0.126);
	vec3 shade_light = vec3(1.0,0.413,0.066)*(light_theme ? 0.57 : 0.89);
	umbra = mix(umbra,light_theme ? vec3(0.438,0.376,0.523) : vec3(0.015,0.022,0.074),night);
	shade = mix(shade,light_theme ? vec3(0.498,0.576,0.771) : vec3(0.065,0.128,0.321),night);
	shade_light = mix(shade_light,vec3(0.111,0.413,0.636),night);
	vec3 hill = mix(umbra,shade,exp(-dist*19.0)*(0.614 + 0.21*face));
	hill += (0.21 + 0.69*ripple)*shade_light*sun;
	hill += grazing_light()*exp(-dist*257.0)*(0.47 + 0.34*face);
	hill *= 0.735 + 0.195*ripple + 0.187*(grain-0.5);
	hill += vec3(0.109,0.069,0.052)*grain*exp(-dist*24.0);
	return hill*exposure;
}

// Wind lifts a thin sheet of sand from each sunlit lip. The narrow
// filaments travel faster than the broad envelope of suspended dust.
float spindrift(float x, float d, float strength) {
	float drift = x - clock.y*0.061;
	float wave = fog(vec2(7.6*drift,31.0*d + 0.37*clock.x));
	float height = 0.013 + 0.017*wave + 0.016*activity.y;
	float q = (d+height*(wave-0.16))/height;
	float plume = fog(vec2(14.0*(drift-clock.y*0.073),q*4.6 + 3.8*wave));
	float filaments = cells(vec2(24.3*drift - clock.y*4.4,16.0*q + 5.0*plume)).g;
	float spray = (0.25 + 0.79*wave)*smoothstep(0.27,0.89,0.67*plume + 0.33*filaments);
	return strength*spray*bell(q*1.58)*(0.38 + 0.88*activity.y + 0.32*activity.z);
}

vec3 sand(vec3 scene, vec2 p, float pixel, float camp_x, out float depth) {
	float x = p.x;
	float dx = x - camp_x;
	float h = -p.y;
	float sun = bell((x - key_light().x)*2.9);
	float grain = cells(p*vec2(793.0,982.0)).a;
	vec3 contour = ridgelines(x,camp_x);
	vec3 d = vec3(h) - contour;
	vec3 slope = (ridgelines(x+0.002,camp_x) - ridgelines(x-0.002,camp_x))*250.0;
	slope *= 2.0*smoothstep(-0.098,0.098,key_light().x-x) - 1.0;
	float mask = smoothstep(-pixel,pixel,d.x + 0.0007*grain);
	depth = 0.27*mask + 0.12*smoothstep(0.03,0.17,h);
	vec3 haze = light_theme ? vec3(0.98,0.633,0.498) : vec3(0.46,0.154,0.138);
	haze = mix(haze,light_theme ? vec3(0.386,0.373,0.628) : vec3(0.085,0.145,0.334),night);
	vec3 rear = mix(slope_color(d.x,slope.x,grain,1.0,0.91),haze,0.63);
	rear += grazing_light()*(0.07 + 0.27*sun + 0.18*exp(-abs(d.x)*161.0));
	scene = mix(scene,rear,0.92*mask);
	float ripple = sand_ripples(p,d.y,grain,pixel);
	vec3 middle = mix(slope_color(d.y,slope.y,grain,ripple,0.87),haze,0.28);
	middle += grazing_light()*(0.06 + 0.33*sun)*exp(-abs(d.y)*6.3);
	float middle_cover = smoothstep(-pixel,pixel,d.y);
	scene = mix(scene,middle,middle_cover);
	depth = mix(depth,0.58,middle_cover);
	scene += grazing_light()*spindrift(x,d.y,0.98);
	scene += grazing_light()*0.16*bell(dx*5.0)*bell((h - 0.118)*20.0);
	scene = travellers(scene,vec2(dx,h - CAMP_HEIGHT - 0.0016),pixel,depth);
	if (d.z > -pixel*2.0) {
		float pattern = sand_ripples(p,d.z,grain,pixel);
		vec3 ground = slope_color(d.z,slope.z,grain,pattern,0.81);
		float shade = cast_shadow(dx,max(0.0,d.z),pixel);
		ground *= 1.0 - 0.72*shade;
		float lamp_x = (lantern.x-0.5)*0.224*CARAVAN;
		float pool = bell((dx-lamp_x)*18.4)*bell(d.z*26.0)*(0.4+0.89*grain);
		ground += vec3(1.0,0.355,0.054)*pool*(0.071+0.179*lantern.z)*(1.0-0.73*shade);
		float coverage = smoothstep(-pixel,pixel,d.z + 0.0009*grain);
		scene = mix(scene,ground,coverage);
		depth = mix(depth,0.82 + 0.18*smoothstep(0.0,0.126,d.z),coverage);
	}
	scene += grazing_light()*spindrift(x,d.z,0.83);
	return scene;
}
