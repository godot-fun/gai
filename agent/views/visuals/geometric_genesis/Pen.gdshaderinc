// Each pen splits in two. Make the pen travel and the hot tips exact
// inverses, including the three separate rings of the ellipses.
float pen_count(float kind) {
	if (kind == ELLIPSE || kind == PARABOLA) {
		return 2.0;
	}
	return kind == LISSAJOUS ? 4.0 : form.x-form.y;
}

float pen_travel(float g, float lane) {
	float order = mix(abs(lane),0.5+0.5*lane,step(0.0,cue.w));
	float start = 0.047 + (0.036+0.071*abs(cue.w))*order;
	return (g-start)/(0.221-0.037*abs(cue.w));
}

float pen_phase(float progress) {
	bool reverse = entrance.x == STAR || entrance.x == WEAVE || entrance.x == ROSETTE || entrance.x == PARABOLA;
	return reverse ? 1.0-progress : progress;
}

bool projected() {
	float m = sculpture.x;
	return m != QUARTZ && m != ASTER && m != LOTUS && m != SATURN && m != FROST &&
			m != NAUTILUS && m != ICOSAHEDRON && m != ORRERY && m != DIAMOND &&
			m != PINECONE && m != SAIL && m != DANDELION &&
			m != COMPASS_ROSE && m != SUNFLOWER && m != PINWHEEL;
}

// Reconstruct a 16-bit position at the centre of a pen's row.
// A fractional column interpolates along this particular path.
uniform sampler2D paths : filter_linear, repeat_disable;
uniform float intervals;
uniform int pen_rows;

vec3 pen_at(float u, float lane) {
	vec2 size = vec2(textureSize(paths,0));
	float row = round(clamp(lane*0.5+0.5,0.0,1.0)*float(pen_rows-1));
	vec2 uv = (vec2(clamp(u,0.0,1.0)*intervals,row)+0.5)/size;
	vec3 hi = textureLod(paths,uv,0.0).rgb;
	vec3 lo = textureLod(paths,uv+vec2(0.5,0.0),0.0).rgb;
	return (hi+lo/255.0-0.5)*4.0;
}

vec3 attachment(int index) {
	int width = textureSize(paths,0).x/2;
	ivec2 pixel = ivec2(index%width,index/width+pen_rows);
	vec3 hi = texelFetch(paths,pixel,0).rgb;
	vec3 lo = texelFetch(paths,pixel+ivec2(width,0),0).rgb;
	return (hi+lo/255.0-0.5)*4.0;
}
