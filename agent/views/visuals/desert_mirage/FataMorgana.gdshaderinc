// A distant skyline can reach the observer by more than one route.
// The high branch stretches and folds as the inversion passes through it.
// Below the critical angle an inverted image hangs in the clear air.
vec2 skyline_geometry(float x) {
	float swell = heat_front(vec2(x,0.08));
	float lift = suspension + 0.134*sin(clock.x*0.71) + 0.077*sin(clock.x*1.13 + x*3.1);
	float height = (0.027 + 0.062*lift + 0.049*swell)*smoothstep(0.17,0.975,clock.z);
	height *= 1.0 - 0.60*smoothstep(0.187,0.647,abs(x));
	return vec2(height,0.996 - 0.079*lift + 0.037*swell);
}

// A crosswind erodes the moving boundary into long translucent ribbons.
// Slower billows carry the small striations. The thin highlights can persist
// after the main image has almost vanished into the sky.
vec3 layers_at(vec2 p) {
	vec2 drift = vec2(-clock.y*0.092,-rise*0.019);
	vec2 q = p + drift;
	float swell = cells(q*vec2(4.4,8.7)).b - 0.5;
	q += vec2(0.049,0.034)*swell;
	float fogbank = fog(q*vec2(5.2,21.0)) - 0.5;
	q.y += 0.017*fogbank;
	float torn = fog((q + 0.19*drift)*vec2(11.0,84.0)) - 0.5;
	float thread = cells(q*vec2(19.0,292.0) + 1.4*torn).r - 0.5;
	return vec3(swell, fogbank, torn + 0.44*thread);
}

vec3 skyline(vec3 sky, vec2 p, float pixel) {
	if (abs(midnight - TRANSIT) < 1.64) {
		vec2 roof = skyline_geometry(CROWN.x);
		sky += shooting_star(p - vec2(CROWN.x,roof.x + CROWN.y*roof.y),pixel);
	}
	float x = p.x;
	float scatter = bell((x - key_light().x)*3.2);
	vec3 mist = mix(vec3(0.791,0.298,0.153), vec3(1.0,0.761,0.357),scatter);
	mist = mix(mist,vec3(0.14,0.539,0.831),night);
	if (abs(x) < 0.735 && p.y < 0.483) {
		vec2 geom = skyline_geometry(x);
		vec3 turbulence_field = layers_at(p);
		float billow = turbulence_field.x;
		float bank = turbulence_field.y;
		float silk = turbulence_field.z;
		float swell = heat_front(p);
		float edge = (1.0 - smoothstep(0.421,0.719,abs(x)))*(1.0 - smoothstep(0.362,0.479,p.y));
		float height = geom.x + (0.011 + 0.025*swell)*bank;
		float u = p.y - height;
		float foot = exp(-abs(u)*39.0);
		float hot = 0.45 + 0.36*activity.x + 0.72*swell;
		float shear = (0.028*bank + 0.015*silk)*exp(-abs(u)*11.0)*hot;
		// The derivative of this ray mapping changes sign twice. A thin
		// strip of the skyline is inverted between the two turning points.
		float seam = 0.031 + 0.087*swell + 0.025*billow + 0.013*bank;
		float width = 0.013 + 0.023*swell + 0.008*activity.x;
		float slope = u - seam;
		float fold = bell(0.84*slope/width)*hot;
		float z = (u - 1.72*slope*fold)/geom.y;
		float window = smoothstep(0.0,0.137,u);
		float break_up = 0.87*bank + 0.43*silk + 0.19*billow;
		float signal = 0.797 + 0.313*window - 1.17*swell + break_up;
		float show = 0.073 + 0.897*smoothstep(0.005,0.828,signal);
		float resolve = smoothstep(0.23,0.946,clock.z + break_up*0.35);
		float film = show*resolve;
		// A second, elevated ray slips through the thinning layer. Only
		// disjointed parts of the image survive along this path.
		float echo = (1.0-show)*smoothstep(-0.22,0.39,silk-0.66*bank);
		if (echo > 0.006 && u > 0.009) {
			vec2 upper = vec2(x - 0.022*swell + 0.046*silk,(u - 0.012 - 0.041*swell - 0.017*bank)*0.91);
			if (upper.y > 0.0) {
				sky = architecture(sky,upper,pixel*2.4,0.37*echo*resolve);
			}
		}
		if (u < 0.0) {
			float span = max(0.012,height*0.81);
			float t = -u/span;
			z = t*(0.19 + 0.108*suspension + 0.061*swell)*(1.22 - 0.38*t);
			shear += t*(0.015*bank + 0.045*silk + 0.023*billow);
			film = (1.0 - smoothstep(0.33,1.02,t))*(0.62 + 0.46*silk)*resolve;
			film *= 0.29 + 0.71*show;
		}
		if (film > 0.0 && z >= 0.0 && z < 0.282) {
			sky = architecture(sky,vec2(x+shear,z),pixel,film);
			// Warm lamps outlive the disappearing masonry.
			if (swell > 0.003 && u > 0.0 && z < 0.19) {
				vec4 windows = city_mask(vec2(x+shear,z),pixel);
				float lanterns = windows.b*(1.0 - smoothstep(0.36,0.56,windows.g));
				float trace = bell(length((vec2(x+shear,z)-vec2(0.072,0.091))*68.0));
				sky += vec3(1.0,0.62,0.191)*swell*(1.0-show)*(0.71*lanterns + 0.57*trace);
			}
		}
		vec3 gold = mix(vec3(0.869,0.365,0.115),vec3(1.0,0.794,0.426),scatter);
		gold = mix(gold,vec3(0.211,0.736,1.0),night);
		float haze = (0.36 + 0.19*bank)*foot + 0.178*fold + 0.064*bell((p.y-0.16)*8.4)*swell;
		sky = mix(sky,gold,haze*edge);
		float fringe = exp(-abs(u + 0.42*shear)*238.0)*(0.39 + 0.47*scatter + 0.36*silk);
		float glints = smoothstep(0.134,0.37,silk + 0.27*bank);
		float lace = (0.19*fold + 0.076*foot + 0.147*echo*swell*window)*glints;
		sky += gold*(fringe+lace)*edge;
	}
	return mix(sky,mist,0.61*exp(-p.y*34.0));
}
