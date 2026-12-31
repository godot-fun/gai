// At grazing incidence a lower ray skirts the turbulent layer that
// obscures the direct view. It intercepts the same skyline at a different
// height. For a moment the observer sees only the inverted city.
vec3 inferior_image(vec3 sky, vec2 p, vec2 ray, float pixel) {
	float front = heat_front(vec2(ray.x,0.126));
	float depth = -p.y;
	if (front < 0.17 || depth > 0.219 || abs(ray.x) > 0.709) {
		return sky;
	}
	vec2 gust = vec2(-0.098*clock.y,0.018*rise);
	float lens = cells(vec2(5.18,27.6)*(p+gust)).r-0.5;
	float salt = cells((p+0.41*gust)*vec2(17.0,168.0)+2.34*lens).a-0.5;
	float strand = cells((p+0.18*gust)*vec2(19.1,457.0)+2.1*salt).g-0.5;
	float height = 0.051 + 0.021*suspension + 0.017*lens;
	float x = 0.967*ray.x + 0.011*lens + 0.019*salt + 0.007*strand;
	float z = (ray.y-height)*(1.13 + 0.073*lens) + 0.005*strand;
	if (z <= 0.0 || z > 0.278) {
		return sky;
	}
	float path = smoothstep(0.19,0.86,front);
	float beam = smoothstep(-0.58,0.097,0.46*lens + 0.52*salt + 0.26*strand);
	float edge = smoothstep(0.0,0.017,z)*(1.0-smoothstep(0.135,0.212,depth));
	vec3 tinted = architecture(sky,vec2(x,z),pixel*2.01,1.0);
	return mix(sky,tinted,edge*path*(0.33+0.64*beam));
}

// Project salt polygons onto the dry lake bed. Only the rippling boundary
// moves. The crust remains fixed under the passing specular image.
vec2 salt_pan(vec2 p,float depth,float pixel) {
	float h = max(depth,0.037);
	vec2 q = vec2(5.16*p.x,3.61)/h;
	q += 0.58*(cells(q*0.64).rg-0.5) + 0.121*(cells(q*4.31).ba-0.5);
	vec2 id = floor(q);
	vec2 local = fract(q);
	vec2 dist = vec2(5.0);
	float tint = 0.0;
	for (int i=0; i<9; i++) {
		vec2 off = vec2(float(i%3),float(i/3))-1.0;
		vec4 seed = cells(id+off);
		vec2 v = local - off - 0.5 - 0.845*(seed.rg-0.5);
		float d = dot(v,v);
		if (d < dist.x) {
			tint = seed.b;
			dist = vec2(d,dist.x);
		} else {
			dist.y = min(dist.y,d);
		}
	}
	float a = min(1.4,pixel*(3.61+2.56*abs(p.x))/(h*h));
	float speckle = cells(q*vec2(3.27,2.36)).a;
	float ridge = (1.0-smoothstep(0.0,0.073 + a,dist.y-dist.x))/(1.0 + 13.0*a);
	ridge *= 0.31 + 1.15*speckle;
	return vec2(ridge,tint)*(1.0-smoothstep(0.18,0.81,a));
}

// Only rays at a shallow angle turn back towards the sky. A change in
// the thermal gradient can move this apparent shoreline all the way from
// the foot of the dunes to a thin silver line in the distance.
vec3 flats(vec3 image, vec2 p, float heat, float pixel) {
	float depth = -p.y;
	float x = p.x - key_light().x;
	vec2 q = vec2(p.x - clock.y*0.037, depth);
	float cell = cells(q*vec2(6.0,56.0) - vec2(0.29,0.085)*clock.x).r - 0.5;
	q.y += 0.0034*cell;
	float bands = cells(q*vec2(13.0,213.0) + vec2(0.0,clock.x*0.37)).g;
	float grain = cells(q*vec2(45.0,628.0) - vec2(0.0,clock.x*1.17)).a;
	float glitter = cells(q*vec2(106.0,968.0) + clock.x*0.86).r;
	float broken = 0.47*bands + 0.32*grain + 0.21*glitter;
	float column = bell(x*5.87);
	float shimmer = smoothstep(0.077,0.198,depth);
	float front = heat_front(vec2(p.x,-0.11));
	float lateral = smoothstep(0.077,0.752,abs(x));
	float low = fog(vec2(p.x*3.09,depth*21.4) + 0.216*cell + vec2(-clock.y*0.087,0.11*rise))-0.5;
	float reach = 0.201 - 0.063*lateral - 0.051*front + 0.016*suspension;
	float boundary = depth-reach + 0.143*low + 0.049*cell + 0.068*(broken-0.5);
	float sink = smoothstep(-0.021,0.019,boundary);
	float patches = smoothstep(-0.12,0.018,boundary);
	sink = mix(patches,sink,0.69);
	vec2 crust = vec2(0.0);
	if (boundary > -0.137) {
		crust = salt_pan(p,depth,pixel);
	}
	vec3 shadow = light_theme ? vec3(0.78,0.655,0.677) : vec3(0.017,0.094,0.172);
	vec3 salt = mix(shadow, vec3(1.0,0.413,0.119), bell(depth*8.3)*(0.25 + 0.75*column));
	salt += vec3(0.97,0.379,0.049)*column*broken;
	salt += vec3(0.84,0.269,0.058)*bell((depth - 0.188)*21.0)*bell(x*2.7)*broken;
	vec3 pool = mix(vec3(0.017,0.032,0.107),vec3(0.062,0.515,0.733),column*broken);
	pool += vec3(0.089,0.177,0.363)*bell(depth*11.0) + vec3(0.027,0.091,0.225)*broken;
	if (light_theme) {
		pool += vec3(0.226,0.187,0.305);
	}
	salt = mix(salt,pool,night);
	vec3 clay = light_theme ? vec3(0.883,0.511,0.452) : vec3(0.338,0.104,0.146);
	clay = mix(clay,light_theme ? vec3(0.374,0.411,0.659) : vec3(0.042,0.051,0.163),night);
	float dry = smoothstep(0.056,0.206,depth);
	vec3 amber = mix(vec3(1.0,0.508,0.181),vec3(0.118,0.39,0.802),night);
	vec3 solid = clay*(0.657 + 0.28*crust.y + 0.18*grain + 0.34*low);
	solid += amber*(0.119 + 0.16*glitter + 0.113*crust.y + 0.327*column);
	solid += amber*crust.x*(0.242 + 0.647*glitter + 0.281*column);
	solid += amber*0.146*bell((p.x+0.124*cell)*8.5)*smoothstep(0.3,0.68,broken);
	salt = mix(salt,solid,dry*0.87);
	vec3 tint = light_theme ? vec3(0.965,0.861,0.922) : vec3(0.885,0.817,0.997);
	vec3 color = mix(image*tint, salt, min(1.0,sink + 0.161*shimmer*broken));
	color += vec3(0.043,0.082,0.086)*grain*(1.0 - column);
	float wave = sin(q.y*537.0 + cell*4.35 + grain*1.5 + clock.x*1.64);
	float path = bell((x + 0.117*cell)/(0.050 + 0.104*depth + 0.15*glitter*depth));
	float glints = smoothstep(0.621,0.831,broken + 0.076*wave);
	float glimmer = (path*(0.25 + 0.56*shimmer) + 0.13*column)*(1.0 - 0.63*sink);
	float rim = bell(boundary*146.0)*(0.13 + broken*0.76);
	color += amber*rim*(0.19 + 0.51*column);
	color += amber*0.31*crust.x*sink*smoothstep(0.64,0.873,glitter);
	color += mix(vec3(1.0,0.749,0.348),vec3(0.537,0.889,1.0),night)*(0.79 + heat*0.79)*glints*glimmer*2.07;
	color += mix(vec3(1.0,0.489,0.106),vec3(0.126,0.68,0.98),night)*glimmer*(0.22 + 0.47*broken);
	color += vec3(0.21,0.346,0.324)*smoothstep(0.69,0.87,broken)*(1.0 - column)*shimmer;
	return color;
}

vec3 inversion(vec2 p, float billow) {
	float sun = bell((p.x - key_light().x)*3.6);
	vec2 q = vec2(p.x - clock.y*0.076, p.y);
	float drift = cells(q*vec2(8.0, 32.0)).r - 0.5;
	float seam = p.y + drift*0.022 + billow*0.0065;
	float gap = cells(q*vec2(5.0, 62.0)).b;
	float streaks = cells(q*vec2(12.0, 291.0) + drift*2.0).g;
	float thin = smoothstep(0.43,0.78,streaks)*bell(seam*52.0);
	float scatter = bell(seam*93.0)*(0.23 + gap) + 0.25*bell(p.y*30.0);
	float shimmer = cells(q*vec2(44.0,729.0) - clock.x).b;
	float sparkle = thin*0.44 + scatter*0.31 + smoothstep(0.6,0.81,shimmer)*bell(seam*78.0)*0.23;
	return airglow()*sparkle*(0.26 + 1.03*sun);
}
