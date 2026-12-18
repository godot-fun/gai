// The emitting surface supplies a sample at an arbitrary point in time.
// No per-frame vertex transfers, timers or dependency on the renderer clock.
varying vec4 radiance;
varying float diffraction;
varying float diffuse;

void vertex() {
	int i = INSTANCE_ID;
	vec4 s = dice(i);
	vec4 h = dice(i+87561);
	Grain point = sample_grain(i, i%1000, s, h);
	vec2 pos = point.pos;
	float alpha = point.power * intensity * COLOR.a;
	float radius = point.radius;
	float star = point.star;
	float blink = 0.77 + 0.23*sin(6.28*h.w + seconds * (1.7+2.4*s.w));
	if (star == 0.0) {
		star = smoothstep(0.9979, 1.0, h.x)*blink;
		radius *= 1.0+1.51*star;
		alpha *= (0.69+0.47*blink+0.34*star)*exposure;
	}
	if (gather < 0.9999) {
		float q = smoothstep(0.21*s.y, 0.74+0.26*s.z, gather);
		float curl = sin(q*PI);
		pos = mix(attractor + scatter(h)*vec2(171.0,72.0), pos, q)
			+ polar(h.w*TAU+q*3.7) * curl * (16.0+95.0*h.x);
		alpha *= (0.14+0.86*q);
	}
	float scale_px = pow(max(0.001,unit),0.71);
	float size_px = max(0.63,radius*scale_px);
	float fine = min(1.0,radius*scale_px/size_px);
	// A sparse second population scatters its own pigment into nearby dust.
	// Stable indices prevent flicker; no fullscreen blur or extra viewport.
	diffuse = float(dark && h.x<scattering && star==0.0);
	if (diffuse>0.0) {
		size_px = (13.0+14.0*h.z)*scale_px;
		alpha *= 0.091;
	}
	vec2 offset = (UV-0.5) * (8.4+6.6*star) * size_px;
	VERTEX = (pos-vec2(600.0,350.0)+drift)*unit + offset;
	vec3 tint = point.pigment;
	if (!dark) {
		float warm = smoothstep(-0.28,0.23,tint.r-tint.b);
		vec3 cool_ink = mix(vec3(0.105,0.12,0.52),vec3(0.0,0.45,0.49),sat(1.35*tint.g-0.47));
		vec3 warm_ink = mix(vec3(0.77,0.05,0.20),vec3(0.66,0.35,0.04),sat(tint.g*1.74));
		tint = mix(cool_ink,warm_ink,warm)*mix(1.0,0.63,smoothstep(0.74,1.0,min(tint.r,tint.b)));
	}
	diffraction = star;
	radiance = vec4(tint, alpha * fine*fine * (1.0+0.14*pulse));
	if (alpha < 0.001 || radius < 0.001) {
		VERTEX = vec2(0.0);
	}
}

void fragment() {
	vec2 xy = (UV-0.5) * (8.4+6.6*diffraction);
	float r2 = dot(xy,xy);
	float core = exp(-1.57*r2);
	float rays = diffraction*exp(-6.4*min(abs(xy.x),abs(xy.y))-0.09*r2);
	float mist = 0.119*exp(-0.24*r2) + diffraction*0.096*exp(-0.065*r2);
	float amount = radiance.a;
	if (dark) {
		vec3 hot = mix(radiance.rgb, vec3(1.0), 0.087+0.49*diffraction);
		vec3 light = (hot*core + radiance.rgb*mist + mix(hot,IVORY,0.47)*rays)*amount;
		if (diffuse>0.0) {
			light = radiance.rgb*amount*exp(-0.53*r2);
		}
		COLOR = vec4(light,min(0.96,(core+mist+rays)*amount*0.39));
	} else {
		float ink = sat((core+mist*0.50+rays)*amount*1.48);
		COLOR = vec4(radiance.rgb*ink,ink);
	}
}
