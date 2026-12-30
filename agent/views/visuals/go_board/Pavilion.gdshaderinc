// Five floors, recessed window bays, kicked-up eaves and a bronze finial.
// Tower coordinates are measured upwards from the terrace in units of its height.
float slab(vec2 p, vec2 half_extent, float aa) {
	vec2 d = abs(p)-half_extent;
	return 1.0-smoothstep(-aa,aa,max(d.x,d.y));
}

vec4 pavilion(vec4 sky, vec2 p, float aa, float time, bool day) {
	if (abs(p.x)>0.39 || p.y< -0.024 || p.y>1.09) {
		return sky;
	}
	float x = abs(p.x);
	vec3 wood = day ? vec3(0.12,0.24,0.24) : vec3(0.042,0.082,0.093);
	vec3 tile = day ? vec3(0.15,0.32,0.31) : vec3(0.034,0.13,0.15);
	vec3 metal = day ? vec3(0.65,0.32,0.093) : vec3(1.0,0.77,0.41);
	vec3 flame = day ? vec3(1.0,0.74,0.35) : vec3(1.0,0.57,0.19);
	vec3 bronze = mix(wood,metal,0.42);
	vec4 result = over(sky,wood,slab(p-vec2(0,0.012),vec2(0.228,0.019),aa));
	result = over(result,metal,slab(p-vec2(0,0.030),vec2(0.225,0.0025),aa));
	result = over(result,wood,slab(p-vec2(0,0.040),vec2(0.206,0.01),aa));
	float stairs = slab(p-vec2(0,0.017),vec2(0.048-0.3*p.y,0.033),aa);
	result = over(result,bronze,stairs*(0.71+0.27*cos(p.y*580.0)));
	for (int i=0;i<5;i++) {
		float level = float(i);
		float base = 0.048+level*0.147;
		float w = 0.151-0.017*level;
		float h = p.y-base;
		if (h < -0.033 || h > (i==4 ? 0.267 : 0.187)) { continue; }
		float roof_span = 1.43*w+0.021;
		float distance = x/roof_span;
		float bay = p.x/w;
		float sun = smoothstep(-1.0,1.0,-bay);
		vec3 wall = wood+vec3(0.12,0.06,0.024)*sun;
		float timber = slab(vec2(p.x,h-0.063),vec2(w,0.067),aa);
		result = over(result,wall,timber);
		if (i<4) {
			float support = slab(vec2(p.x,h-0.132),vec2(w*0.92,0.026),aa);
			result = over(result,wood*(0.71+0.3*sun),support);
		}
		float slats = abs(fract((bay+0.125)*4.0)-0.5);
		float lamps = slab(vec2(p.x,h-0.052),vec2(w*0.89,0.029),aa);
		float flicker = 0.77 + 0.15*sin(time*1.6+level*5.9+floor(bay*4.0)*7.3);
		result = over(result,flame,lamps*flicker*(1.0-smoothstep(0.21,0.43,slats)));
		float lattice = smoothstep(0.2,0.4,slats)*smoothstep(0.049,0.066,h);
		lattice = max(lattice,1.0-smoothstep(0.001,0.002+aa,abs(h-0.065)));
		result = over(result,wood,lamps*lattice*0.78);
		float pillars = slab(vec2(x-w*0.95,h-0.052),vec2(0.005,0.051),aa);
		result = over(result,bronze,pillars*(0.41+0.59*sun));
		float spill = exp(-abs(h-0.052)*24.0)*exp(-x*6.0);
		result = over(result,flame,spill*0.34);
		// Balustrade and brackets cantilevered beyond the wall.
		float deck = slab(vec2(p.x,h-0.006),vec2(w*1.19,0.006),aa);
		float post = slab(vec2(p.x,h-0.018),vec2(w*1.165,0.013),aa);
		result = over(result,wood,deck);
		result = over(result,bronze,post*(1.0-smoothstep(0.076,0.15,abs(fract(bay*5.3+0.5)-0.5))));
		float rail = slab(vec2(p.x,h-0.026),vec2(w*1.14,0.0018),aa);
		float sill = slab(vec2(p.x,h-0.008),vec2(w*1.19,0.0021),aa);
		result = over(result,metal,max(rail,sill)*0.74);
		// A heavier main slope and a fine highlighted ridgeline at each hip.
		float brim = 0.083+0.056*pow(min(distance,1.2),3.8);
		float apex = (i==4 ? 0.151 : 0.077)*pow(max(0.0,1.0-distance),1.75);
		float top = brim+0.013+apex;
		float roof = 1.0-smoothstep(-aa,aa,max(x-roof_span,max(brim-h,h-top)));
		float ribs = 0.5+0.5*cos(p.x*301.0/(1.15-1.84*h));
		float rise = clamp((h-brim)/max(0.001,top-brim),0.0,1.0);
		vec3 glaze = tile*(0.54+0.43*sun+0.28*ribs+0.36*rise);
		result = over(result,glaze,roof);
		float edge = 1.0-smoothstep(0.0,aa+0.0045,abs(top-h));
		result = over(result,metal,edge*step(x,roof_span)*(0.59+0.35*sun));
		float trim = slab(vec2(p.x,h-brim+0.002),vec2(roof_span,0.0018),aa);
		result = over(result,bronze,trim);
		float swing = sin(time*1.46+level*0.6)*0.091;
		vec2 hanging = vec2(p.x+sign(p.x)*(-roof_span*0.93)+(0.13-h)*swing,h-0.074);
		result = over(result,wood,slab(hanging-vec2(0,0.007),vec2(0.0014,0.042),aa));
		result = over(result,flame,0.63*exp(-length(hanging)*34.0));
		float lantern = length(hanging*vec2(1.0,0.74));
		result = over(result,flame,1.0-smoothstep(0.006,0.010+aa,lantern));
		result = over(result,metal+vec3(0.12),1.0-smoothstep(0.002,0.007+aa,lantern));
	}
	result = over(result,metal,slab(p-vec2(0,0.946),vec2(0.004,0.074),aa));
	for (int i=0;i<4;i++) {
		float j = float(i);
		result = over(result,metal,slab(p-vec2(0,0.897+0.023*j),vec2(0.020-0.004*j,0.004),aa));
	}
	float finial = length(p-vec2(0.0,1.023));
	result = over(result,flame,0.58*exp(-finial*52.0));
	result = over(result,metal,1.0-smoothstep(0.005,0.010+aa,finial));
	return mix(sky,result,(1.0-smoothstep(0.30,0.39,x))*smoothstep(-0.02,0.0,p.y));
}
