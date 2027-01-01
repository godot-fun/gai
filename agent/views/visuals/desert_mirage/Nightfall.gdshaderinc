// Once a night a star grazes the crescent on the roof. Its broken trail
// lingers in the same sky texture as the clouds, so the salt catches it.
vec3 shooting_star(vec2 p, float pixel) {
	float time = midnight - TRANSIT;
	if (time < -1.63 || time > 0.96) {
		return vec3(0.0);
	}
	vec2 axis = vec2(0.878,0.479);
	float u = dot(p,axis);
	float v = dot(p,vec2(-axis.y,axis.x)) - 0.132*u*u;
	float head = max(0.0,-time*0.401);
	float s = u - head;
	if (s < -0.053 || s > 0.41 || abs(v) > 0.055) {
		return vec3(0.0);
	}
	float approach = smoothstep(-1.63,-1.08,time);
	float tail = (1.0 - smoothstep(0.0,0.386,s))*smoothstep(-0.003,0.001,s);
	float split = smoothstep(0.0,0.196,s + 0.36*max(0.0,time));
	float wind = cells(vec2(86.0*u,1.44*clock.x)).r - 0.5;
	float wake = v + (0.00135*wind + 0.0011*sin(59.0*u - 2.4*clock.x))*split;
	float width = 0.00078 + split*0.00088;
	float core = max(width,0.82*pixel);
	float trail = bell(wake/core)*width/core + 0.33*bell(wake/(4.6*core));
	trail *= tail*(1.0 - smoothstep(-0.04,0.83,time))*(0.72 + 0.48*wind);
	// Tiny fragments shed progressively and fall below the main streak.
	float grains = 0.0;
	for (int i=0; i<3; i++) {
		float n = float(i);
		float fragments = (u + time*(0.078 + 0.03*n))*143.0;
		vec4 seed = cells(vec2(floor(fragments),31.0*n));
		float drift = v + s*(0.015 + 0.057*seed.y);
		float trail_x = (fract(fragments)-0.5 + 0.38*(seed.z-0.5))/143.0;
		float shard = length(vec2(trail_x*0.65,drift));
		float radius = max(0.68*pixel,0.00046 + 0.00052*seed.x);
		grains += bell(shard/radius)*smoothstep(0.19,0.74,seed.w);
	}
	grains *= 0.769*tail*smoothstep(0.0,0.05,s)*(1.0 - smoothstep(0.0,0.48,time));
	float d = length(vec2(s,v));
	float point = 1.47*bell(d*368.0) + 0.69*bell(d*106.0) + 0.279*bell(d*38.0);
	point += 0.51*(bell(length(vec2(s*52.0,v*1290.0))) + bell(length(vec2(s*1071.0,v*78.0))));
	vec3 hue = mix(vec3(1.0,0.611,0.161),vec3(0.164,0.677,1.0),smoothstep(0.0,0.22,s));
	return approach*(hue*trail + vec3(1.0,0.695,0.256)*grains + vec3(1.0,0.914,0.611)*point*(1.0 - smoothstep(0.0,0.24,time)));
}

// Integrate the four nearest cells. The cutoff is inside the nearest
// omitted point, so even a bright diffraction spike crosses cell boundaries
// smoothly. Subpixel stars retain integrated energy as the window shrinks.
float stars(vec2 p, float density, float threshold, float pixel) {
	vec2 grid = p*density;
	vec2 base = floor(grid - 0.5);
	float light = 0.0;
	for (int i=0; i<4; i++) {
		vec2 cell = base + vec2(float(i%2),float(i/2));
		vec4 seed = cells(cell + density);
		if (seed.x > threshold) {
			vec2 q = grid - cell - 0.5 - 0.68*(seed.yz - 0.5);
			float d = length(q);
			float radius = 0.00034*density + 0.0134*sqrt(density)*pow(seed.w,5.0);
			float scale = max(radius,0.68*density*pixel);
			float disc = bell(d/scale)*radius/scale;
			float glow = 0.234*bell(d/(3.13*scale));
			float spark = 0.0;
			if (seed.w > 0.905 && density < 50.0) {
				spark = bell(length(q*vec2(0.186,1.68))/scale) + bell(length(q*vec2(1.73,0.192))/scale);
			}
			float pulse = 0.77 + 0.23*sin(clock.x*(0.89 + 1.61*seed.y) + 19.0*seed.z);
			float window = 1.0 - smoothstep(0.369,0.646,d);
			light += (disc + glow + 0.51*spark)*pulse*(0.39 + 0.61*seed.w)*window;
		}
	}
	return light;
}

float craters(vec2 p, float frequency) {
	vec2 cell = floor(p*frequency);
	vec4 seed = cells(cell + frequency);
	vec2 q = fract(p*frequency) - 0.5 - 0.58*(seed.xy - 0.5);
	float r = length(q)/(0.047 + 0.146*seed.z);
	float light = clamp(dot(q,vec2(3.0,2.1)),-0.65,0.65);
	float rim = bell((r-1.0)*6.3);
	float floor_light = (0.8 - 1.07*light)*bell(r*1.35);
	return ((0.31 + light)*rim - floor_light)*seed.w;
}

vec3 lunar_surface(vec2 disk) {
	vec3 n = vec3(disk,sqrt(max(0.0,1.0-dot(disk,disk))));
	vec2 atlas = vec2(atan(n.x,n.z + 0.0001), asin(clamp(n.y,-1.0,1.0)));
	atlas += vec2(0.84,1.71);
	float mare = fog(atlas*3.1 + 0.32*fog(4.61*atlas));
	float basins = smoothstep(0.481,0.671,mare + 0.14*(fog(atlas*9.0)-0.5));
	float relief = 0.349*craters(atlas,2.9) + 0.33*craters(atlas,7.3) + 0.22*craters(atlas,18.1);
	float highland = 0.776 + 0.15*fog(atlas*31.3) - 0.243*basins + relief*n.z;
	float diffuse = dot(n,normalize(vec3(0.62,0.345,0.86)));
	float light = 0.057 + 0.97*smoothstep(-0.074,0.73,diffuse);
	vec3 albedo = mix(vec3(0.067,0.264,0.46), vec3(1.0,0.979,0.832),light);
	vec3 moon = highland*albedo + vec3(0.068,0.119,0.173);
	moon += vec3(0.194,0.349,0.39)*exp(-abs(n.z)*5.81);
	return moon;
}

vec3 nightfall(vec2 p, float pixel) {
	vec2 moon = p - orbit.zw;
	float r = length(moon);
	float lower = bell(p.y*6.34);
	vec3 zenith = light_theme ? vec3(0.148,0.214,0.448) : vec3(0.004,0.008,0.068);
	vec3 valley = light_theme ? vec3(0.776,0.629,0.817) : vec3(0.069,0.366,0.566);
	vec3 sky = mix(zenith,valley,lower);
	sky += vec3(0.027,0.112,0.179)*bell((p.y-0.235)*6.94);
	sky += vec3(0.245,0.078,0.139)*bell((p.x - 0.385)*4.3)*bell((p.y - 0.106)*7.71);

	// A broad rift in the Milky Way, with a warmer core behind a broken
	// foreground dust lane. The shape continues through the reflected sky.
	float spin = 0.089*sin(clock.x*0.038);
	vec2 stars_uv = mat2(vec2(cos(spin),sin(spin)),vec2(-sin(spin),cos(spin)))*p;
	vec2 q = vec2(stars_uv.x,stars_uv.y - 0.326 + 0.39*stars_uv.x);
	float structure = fog(q*vec2(6.7,14.8)*1.32 + vec2(2.41,6.11));
	float wisps = fog(q*vec2(27.4,46.2) + structure*1.81);
	float band = q.y + 0.107*(structure-0.5) + 0.04*(wisps-0.5);
	float glow = bell(band*8.3)*(0.76*structure + 0.39*wisps);
	float lane = bell((band + 0.048*(wisps - 0.5))*37.0);
	glow *= 1.0 - 0.76*lane;
	float nebula = glow*smoothstep(0.147,0.709,0.48*structure + 0.52*wisps);
	vec3 hue = mix(vec3(0.116,0.565,0.876),vec3(0.811,0.303,0.732),smoothstep(0.16,0.78,structure));
	sky += hue*nebula;
	sky += vec3(0.759,0.712,0.971)*pow(nebula,2.0)*fog(p*141.0);
	float light = 0.86*stars(stars_uv,31.0,0.62,pixel) + 0.68*stars(stars_uv,82.0,0.74,pixel);
	light += 1.37*glow*stars(stars_uv,217.0,0.61,pixel)*(1.0-smoothstep(0.0021,0.0047,pixel));
	sky += mix(vec3(0.413,0.833,1.0),vec3(1.0,0.806,0.473),wisps)*light*smoothstep(0.06,0.216,p.y);
	// The halo and the lunar ground share a limb, including at moonrise.
	sky += vec3(0.143,0.459,0.572)*bell(r*5.96);
	sky += vec3(0.377,0.609,0.768)*exp(-abs(r-MOON_RADIUS)*69.0)*0.72;
	if (r < MOON_RADIUS + pixel) {
		vec3 lunar = lunar_surface(moon/MOON_RADIUS);
		float mask = 1.0 - smoothstep(MOON_RADIUS-pixel,MOON_RADIUS+pixel,r);
		sky = mix(sky,lunar,mask);
	}
	return min(sky,vec3(1.0));
}
