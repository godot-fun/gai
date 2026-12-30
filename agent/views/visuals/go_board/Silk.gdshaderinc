float hash21(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
	a += dot(a,a.yzx + 33.33);
	return fract((a.x+a.y)*a.z);
}

float silk(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
		mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
