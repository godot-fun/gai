// The streaks in the inverted image are wind-sheared layers, not reflected
// geometry. Only part of the sky reaches the eye at a shallow angle.
vec3 flats(vec3 image, vec2 p, float heat) {
	float depth = -p.y;
	float x = p.x - SUN.x;
	vec2 q = vec2(p.x - clock.y*0.035, depth);
	float bands = cells(q * vec2(8.0,153.0)).g;
	float grain = cells(q * vec2(36.0,642.0)).a;
	float glitter = cells(q * vec2(122.0,830.0) + clock.x*0.9).r;
	float broken = 0.54*bands + 0.32*grain + 0.14*glitter;
	float column = bell(x * 5.5);
	vec3 shadow = light_theme ? vec3(0.98,0.74,0.59) : vec3(0.115,0.095,0.172);
	vec3 salt = mix(shadow, vec3(1.0,0.47,0.145), bell(depth*9.0)*(0.32 + 0.68*column));
	salt += vec3(0.96,0.395,0.099)*column*broken;
	salt += vec3(0.82,0.32,0.084)*bell((depth - 0.185)*22.0)*bell(x*2.1)*broken;
	float split = smoothstep(0.0, 0.115, depth);
	float sink = smoothstep(0.052, 0.218, depth + 0.115*(broken - 0.5));
	vec3 color = mix(image, salt, min(1.0, sink + 0.53*split*broken));
	float glints = smoothstep(0.64,0.84,broken);
	color += vec3(1.0,0.75,0.36)*(1.0 + heat)*glints*column*split;
	return color;
}

vec3 inversion(vec2 p, float billow) {
	float sun = bell((p.x - SUN.x)*3.6);
	vec2 q = vec2(p.x - clock.y*0.076, p.y);
	float drift = cells(q*vec2(8.0, 32.0)).r - 0.5;
	float seam = p.y + drift*0.022 + billow*0.0065;
	float gap = cells(q*vec2(5.0, 62.0)).b;
	float streaks = cells(q*vec2(12.0, 291.0) + drift*2.0).g;
	float thin = smoothstep(0.43,0.78,streaks)*bell(seam*52.0);
	float scatter = bell(seam*93.0)*(0.23 + gap) + 0.25*bell(p.y*30.0);
	float sparkle = thin*0.56 + scatter*0.42;
	return vec3(1.0,0.655,0.26)*sparkle*(0.26 + 1.03*sun);
}

uniform sampler2D wayfarer : repeat_disable, filter_linear;

vec3 travellers(vec3 color, vec2 pos, float pixel) {
	vec2 uv = (pos*1000.0 + vec2(112.0, 111.0)) / vec2(224.0, 128.0);
	if (all(greaterThan(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)))) {
		vec2 delta = vec2(0.25/0.224, 0.25/0.128)*pixel;
		vec4 plate = 0.25*(textureLod(wayfarer, uv + delta, 0.0) + textureLod(wayfarer, uv - delta, 0.0)
			+ textureLod(wayfarer, uv + vec2(delta.x, -delta.y), 0.0) + textureLod(wayfarer, uv - vec2(delta.x, -delta.y), 0.0));
		float sun = textureLod(wayfarer, uv + vec2(0.004, -0.006), 0.0).a;
		vec3 shade = light_theme ? vec3(0.23,0.15,0.21) : vec3(0.031,0.022,0.050);
		vec3 copper = vec3(0.93,0.32,0.046);
		color = mix(color, shade, plate.a) + copper*(plate.r + 0.53*max(0.0, plate.a - sun));
	}
	return color;
}

// Sharp sunlit crests with a long, shadowed slip face on the near side.
vec3 sand(vec3 scene, vec2 p, float pixel, float camp_x) {
	float x = p.x;
	float sun = bell((x - SUN.x)*2.9);
	float edge = min(1.0, abs(x + 0.07)*1.48);
	float h = -p.y;
	float wave = fog(vec2(x*7.0, 61.73));
	float hill = 0.207 - 0.159*edge + 0.028*sin(x*12.0) + 0.042*wave;
	float middle = 0.308 - 0.210*edge + 0.040*sin(9.0*x + 0.85) + 0.012*wave;
	float dx = x - camp_x;
	hill += 0.085*bell((dx + 0.037)*7.02);
	float crest = 0.348 - 0.18*bell(dx*4.4) - 0.175*bell((x - 0.69)*3.6);
	crest += 0.021*sin(11.0*x) + 0.005*wave;
	crest = mix(0.170 + dx*dx, crest, smoothstep(0.08,0.245,abs(dx)));
	float d = h - crest;
	float g = h - middle;
	float breeze = clock.y*0.031;
	float plume = fog(vec2(8.3*(x - breeze), 71.0*d + 13.0*h));
	float blow = 0.44*plume + 0.76*wave;
	float salt = cells(p*vec2(391.0,702.0)).a;
	vec3 gold = vec3(1.0,0.44,0.09);
	vec3 distant = light_theme ? vec3(0.76,0.405,0.315) : vec3(0.29,0.107,0.134);
	vec3 shade = light_theme ? vec3(0.85,0.565,0.455) : vec3(0.053,0.044,0.097);
	float far_mask = smoothstep(hill - pixel, hill + pixel, h + 0.0007*salt);
	vec3 rear = distant + gold*(0.13 + 0.29*sun)*blow;
	rear += gold*0.26*exp(-abs(h - hill)*212.0);
	scene = mix(scene, rear, 0.86*far_mask);
	vec3 slip = mix(shade, distant, 0.82*exp(-abs(g)*17.0));
	slip += gold*(0.26*exp(-abs(g)*123.0) + 0.28*sun)*blow;
	scene = mix(scene, slip, smoothstep(-pixel,pixel,g));
	scene += gold*0.36*bell(g*74.0)*plume;
	scene += gold*0.164*bell(dx*5.0)*bell((h - 0.118)*20.0);
	scene = travellers(scene, vec2(dx, h - 0.1713), pixel);
	vec3 ground = shade + gold*(0.22 + 0.43*sun)*exp(-abs(d)*55.0)*plume;
	ground += gold*0.68*exp(-abs(d)*486.0)*blow;
	ground += vec3(0.105,0.061,0.032)*salt*exp(-abs(d)*25.0);
	float striation = sin(387.0*d + 37.0*wave + 42.0*x + 1.4*plume);
	ground += gold*(0.044 + 0.036*striation)*exp(-abs(d)*23.0);
	float shadow = bell((dx - 0.046)*67.0) + bell((dx + 0.03)*54.0) + bell((dx + 0.08)*41.0);
	ground *= 1.0 - 0.69*shadow*bell(d*215.0);
	scene = mix(scene, ground, smoothstep(-pixel,pixel,d + 0.001*salt));
	scene += gold*0.56*bell((d + 0.005)*98.0)*plume*plume;
	return scene;
}
