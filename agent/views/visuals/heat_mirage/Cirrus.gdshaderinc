// Project the ray through a bank of evolving, sunlit cumulus. Offsetting
// successive slices in the lattice keeps the volume periodic in all axes.
float volume_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 u = fract(p);
	u = u*u*(3.0 - 2.0*u);
	vec2 slice = vec2(37.0,17.0);
	vec2 uv = i.xy + u.xy + vec2(0.5) + i.z*slice;
	float a = textureLod(turbulence, uv/128.0, 0.0).r;
	float b = textureLod(turbulence, (uv + slice)/128.0, 0.0).r;
	return mix(a, b, u.z);
}

vec3 cloud_grid(vec3 q) {
	vec3 wind = vec3(clock.y*0.046 - clock.x*0.041, clock.x*0.018, clock.x*0.03);
	return q*vec3(5.9,10.25,7.2) - wind + vec3(3.2,12.4,5.7);
}

float cloud_mass(vec3 p) {
	float big = volume_noise(p);
	p = p*2.16 + vec3(8.3,0.25,clock.x*0.046);
	float mid = volume_noise(p);
	p = p*2.21 - vec3(0.9,clock.x*0.078,5.1);
	return 0.54*big + 0.30*mid + 0.16*volume_noise(p);
}

// Broad cover is sculpted in the plane of the sky. The central opening
// leaves a clear sightline to the sun even as the volume rolls through it.
float cover(vec3 p) {
	float x = p.x + 0.08;
	float bank = smoothstep(0.135,0.62,abs(x));
	float altitude = 0.176 + 0.144*abs(x) + 0.033*sin(x*8.7 + 2.31);
	float h = (p.y - altitude) / (0.068 + 0.098*bank);
	h *= h < 0.0 ? 1.17 : 0.81;
	float z = (p.z - 0.202)*5.2;
	return 0.348 + 0.265*(1.0 - bank) + 0.239*h*h + 0.208*z*z;
}

float extinction(vec3 pos) {
	return max(0.0, cloud_mass(cloud_grid(pos)) - cover(pos));
}

vec3 clouds(vec3 background, vec2 p, vec2 sun, float disc) {
	if (p.y < 0.057 || p.y > 0.64) {
		return background;
	}
	float x = p.x + 0.08;
	float flank = smoothstep(0.14,0.72,abs(x));
	vec3 to_light = normalize(vec3(sun - p, 0.215));
	float rim = bell((length(sun - p) - mix(RADIUS,MOON_RADIUS,night))*5.6);
	float seed = fract(52.982*fract(dot(floor(p*2950.0),vec2(0.06711056,0.00583715))));
	vec3 start = vec3(p,0.0);
	vec3 step_ray = vec3(x*0.087, (p.y - 0.12)*0.11, 0.412) / 36.0;
	vec3 pos = start + step_ray*(0.22 + 0.56*seed);
	vec3 color = vec3(0.0);
	float transmittance = 1.0;
	for (int i=0; i<36; i++) {
		float boundary = cover(pos);
		if (boundary < 0.893) {
			vec3 grid = cloud_grid(pos);
			float body = cloud_mass(grid) - boundary;
			if (body > -0.082) {
				// Resolve the high-frequency erosion only on the lit skin.
				vec3 fine = grid*9.65 + vec3(clock.x*0.14, 7.5, -clock.x*0.13);
				body += 0.113*(volume_noise(fine) - 0.5) + 0.057*(volume_noise(fine*2.31) - 0.5);
				float density = max(0.0, body);
				if (density > 0.0) {
					// Non-uniform shadow steps capture a thin lining and the
					// softer occlusion of the optically thick parts behind it.
					float occlusion = extinction(pos + to_light*0.012)
						+ 1.7*extinction(pos + to_light*0.039)
						+ 2.9*extinction(pos + to_light*0.092)
						+ 3.7*extinction(pos + to_light*0.174);
					float light = exp(-occlusion*4.45 - density*2.8);
					float scatter = exp(-occlusion*1.52);
					float low = bell((p.y - 0.166)*6.2);
					vec3 shadow = mix(vec3(0.082,0.126,0.248),vec3(0.472,0.144,0.243),low);
					vec3 rose = mix(vec3(0.49,0.255,0.414), vec3(0.972,0.264,0.163),low);
					if (light_theme) {
						shadow = mix(vec3(0.42,0.54,0.73),vec3(0.885,0.494,0.394),low);
						rose = vec3(1.0,0.67,0.57);
					}
					vec3 lit = mix(shadow,rose,0.84*scatter);
					lit += vec3(1.0,0.626,0.214)*light*(0.59 + rim*0.52 + 0.19*low);
					lit += vec3(1.0,0.427,0.105)*(rim*0.36 + 0.058)*exp(-2.0*density);
					vec3 moonlit = mix(vec3(0.019,0.018,0.097),vec3(0.236,0.222,0.539),scatter);
					moonlit += vec3(0.018,0.201,0.342)*low + vec3(0.217,0.687,0.965)*light*(0.41 + rim*0.53);
					moonlit += (light_theme ? vec3(0.16,0.136,0.25) : vec3(0.01,0.022,0.058));
					lit = mix(lit,moonlit,night);
					float opacity = 1.0 - exp(-density*3.37);
					color += transmittance*opacity*lit;
					transmittance *= 1.0 - opacity;
					if (transmittance < 0.012) {
						break;
					}
				}
			}
		}
		pos += step_ray;
	}
	color += transmittance*background;
	float foggy = smoothstep(0.066,0.155,p.y)*(1.0 - smoothstep(0.52,0.64,p.y));
	return mix(background,color,foggy*(0.81+0.19*flank)*(1.0-0.4*disc)*(1.0-0.27*night));
}

// Thin high-altitude trails are lit from underneath. These curl at a
// different speed from the larger clouds and cast streaks across the disc.
vec3 daylight(vec2 p, float pixel) {
	vec2 sun = orbit.xy;
	vec2 s = p - sun;
	float r = length(s);
	float z = p.y;
	float lateral = bell(s.x*1.88);
	vec3 high = light_theme ? vec3(0.222,0.533,0.791) : vec3(0.009,0.057,0.16);
	vec3 blue = light_theme ? vec3(0.314,0.707,0.847) : vec3(0.035,0.327,0.497);
	vec3 lower = light_theme ? vec3(0.997,0.68,0.453) : vec3(0.966,0.326,0.127);
	vec3 sky = mix(high, blue + 0.052*accent.rgb, bell((z - 0.261)*6.35));
	sky = mix(sky, lower, (1.0 - smoothstep(0.08,0.33,z))*(0.72 + 0.28*lateral));
	sky += vec3(1.0,0.35,0.089)*bell(r*3.42) * (0.53 + 0.11*activity.z);
	sky += vec3(0.39,0.475,0.203)*(light_theme ? 0.49 : 0.94)*lateral*bell(z*8.9);
	sky += vec3(0.92,0.365,0.093)*exp(-abs(r - RADIUS)*40.0);
	vec2 layer = p - vec2(clock.y*0.012 - 0.002*clock.x,0.0008*clock.x);
	layer.y -= 0.103*sqrt(s.x*s.x + 0.079) - 0.023*lateral;
	float strand = fog(layer*vec2(3.8,29.0) + 2.7);
	float vapour = fog(layer*vec2(6.2,114.0) + 0.77*strand);
	float silk = smoothstep(0.46,0.748,strand*0.56 + 0.44*vapour);
	sky += vec3(0.53,0.206,0.119)*silk*(0.22 + 0.65*bell((z-0.237)*6.2))*(1.0-smoothstep(0.418,0.686,z));
	vec3 disc = mix(vec3(1.0,0.433,0.05), vec3(1.0,1.015,0.849), smoothstep(-0.142,0.073,s.y));
	if (light_theme) {
		disc = mix(vec3(1.0,0.221,0.055), vec3(1.0,0.733,0.287), smoothstep(-0.135,0.11,s.y));
	}
	float sun_mask = 1.0 - smoothstep(RADIUS - pixel, RADIUS + pixel,r);
	float wisps = fog(layer*vec2(12.0,225.0) + 4.7);
	float veil = smoothstep(0.54,0.774,0.64*wisps + 0.36*vapour);
	disc = mix(disc, vec3(1.0,0.416,0.092),veil*0.59 + silk*0.29);
	disc += vec3(0.17,0.12,0.035)*exp(-abs(r-RADIUS)*279.0);
	sky = mix(sky,disc,sun_mask);
	if (night > 0.0) {
		float sunset = 4.0*night*(1.0-night);
		vec3 night_sky = nightfall(p,pixel);
		float transition = smoothstep(0.0,1.0,night + 0.64*sunset*(z-0.165));
		sky = mix(sky, night_sky, transition);
		sky += vec3(0.282,0.026,0.112)*sunset*bell((z-0.124)*8.7);
		sky += vec3(0.49,0.154,0.025)*sun_mask*sunset;
	}
	return clouds(sky,p,key_light(),mix(sun_mask,1.0-smoothstep(0.089,0.095,length(p-orbit.zw)),night));
}
