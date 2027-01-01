uniform sampler2D fleet : repeat_disable, filter_linear;

// Individual sparks separate from the wake and fall away downwind.
// Phase, height and fade are stable for the lifetime of a grain.
float spray(vec2 p, float time, float density, float pixel) {
	vec2 grid = (p - vec2(time,0.0))*density;
	vec2 base = floor(grid - 0.5);
	float glow = 0.0;
	for (int i=0; i<4; i++) {
		vec2 cell = base + vec2(float(i%2),float(i/2));
		vec4 seed = cells(cell + 42.0);
		vec2 q = grid - cell - 0.5 - 0.69*(seed.xy - 0.5);
		float radius = 0.066 + 0.117*seed.w;
		float d = length(q*vec2(0.79,1.0));
		float bright = pow(0.5 + 0.5*sin(23.0*seed.y + time*52.0),3.0);
		float tip = 1.0 - smoothstep(radius - 0.64*pixel*density,radius + 0.64*pixel*density,d);
		float mask = smoothstep(0.31,0.91,seed.z)*(1.0 - smoothstep(0.39,0.505,d));
		glow += (0.24*bell(3.9*d) + tip)*(0.28 + bright)*mask;
	}
	return glow;
}

vec3 wake(vec2 q, float pixel) {
	float x = q.x;
	if (x < -0.074 || x > 0.48 || abs(q.y) > 0.156) {
		return vec3(0.0);
	}
	float wind = clock.x*0.067 - clock.y*0.047;
	float u = max(0.0,x);
	float spread = smoothstep(0.0,0.37,u);
	float arc = 0.043*sin(18.0*u - 0.69*clock.x) - 0.26*u;
	float center = -0.017 + arc*smoothstep(0.0,0.28,u);
	float eddy = fog((q - vec2(wind*0.27,0.0))*vec2(15.0,38.0)) - 0.5;
	float y = q.y - center + spread*0.082*eddy;
	float width = 0.008 + 0.039*spread;
	float smoke = bell(y/width)*(0.64 + 1.18*eddy);
	float flicker = 0.0;
	for (int j=0; j<4; j++) {
		float n = float(j);
		float twist = sin(27.0*u - clock.x*1.54 + 1.5*n);
		float d = y + width*(twist + 0.48*sin(u*63.1 + n - clock.y));
		float breakup = cells(vec2(17.0*(x-wind*0.32),59.0*n)).g;
		flicker += (0.21*bell(d*336.0) + 0.41*bell(d*995.0))*breakup;
	}
	float motes = spray(q,wind,104.0,pixel) + 0.66*spray(q,wind*0.57,181.0,pixel);
	motes *= bell(y/(width*1.82 + 0.014));
	float gate = smoothstep(-0.062,0.049,x)*(1.0-smoothstep(0.033,0.478,x));
	float star = (0.15*smoke + 0.47*flicker + 1.75*motes)*gate;
	return vec3(1.0,0.696,0.241)*star*(0.72 + 0.68*activity.y);
}

vec3 passage(vec3 sky, vec2 p, float pixel) {
	float distance_flown = clock.x*0.016 - clock.y*0.014;
	for (int i=0; i<2; i++) {
		float x = 0.86 - mod(distance_flown + 1.129 + float(i)*0.843,1.72);
		float approach = smoothstep(0.058,0.368,-x);
		float y = 0.179 + 0.033*sin(7.4*x - 0.30) + 0.012*sin(clock.x*1.24 + 7.1*x) + 0.021*suspension;
		float size = mix(0.000325,0.00087,approach);
		float fade = (0.54 + 0.39*approach)*(1.0 - smoothstep(0.618,0.833,abs(x)));
		vec2 local = p - vec2(x,y);
		sky += fade*wake(local*0.001/size,pixel*0.001/size);
		vec2 q = local*vec2(1.0,-1.0)/size;
		float roll = 0.057*sin(clock.x*1.48 + x*5.0) - 0.049*activity.y;
		q = mat2(vec2(cos(roll),sin(roll)),vec2(-sin(roll),cos(roll)))*q;
		vec2 uv = (q + vec2(128.0,168.0))/vec2(256.0,224.0);
		if (all(greaterThan(uv,vec2(0.0))) && all(lessThan(uv,vec2(1.0)))) {
			vec2 d = 0.27*pixel/(size*vec2(256.0,224.0));
			vec4 ship = 0.25*(textureLod(fleet,uv+d,0.0) + textureLod(fleet,uv-d,0.0)
				+ textureLod(fleet,uv+vec2(d.x,-d.y),0.0) + textureLod(fleet,uv-vec2(d.x,-d.y),0.0));
			// The transparent viewport already contains premultiplied edges.
			float rim = max(0.0,ship.a - textureLod(fleet,uv + vec2(0.009,0.002),0.0).a);
			ship.rgb += mix(vec3(1.0,0.49,0.074),vec3(0.261,0.688,1.0),night)*rim*0.58;
			ship.rgb *= mix(vec3(1.0),vec3(0.837,0.774,0.913),night);
			sky = mix(sky,ship.rgb + (1.0 - ship.a)*sky,fade);
			float light = bell(length(q - vec2(11.0,37.0))*0.094);
			light += 0.89*bell(length(q - vec2(-91.0,12.0))*0.11);
			light += 0.73*bell(length(q - vec2(84.0,16.0))*0.11);
			sky += vec3(1.0,0.51,0.068)*light*fade*(0.76 + 0.44*activity.z + 0.82*night);
		}
	}
	return sky;
}
