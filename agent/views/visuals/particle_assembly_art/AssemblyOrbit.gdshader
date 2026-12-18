shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D symbol : filter_nearest, repeat_disable;
uniform float clock;
uniform float scale_px;
uniform vec2 orbit;
uniform float progress;
uniform float depth;
uniform int mode;
uniform vec2 anchor;
uniform int relationship;
uniform float population;
uniform float failure;
uniform vec4 tint : source_color;
uniform vec4 error_color : source_color;
uniform bool dark;
uniform float count;
uniform float point_count;
uniform bool retiring;
varying vec4 ink;

void vertex() {
	float id = float(INSTANCE_ID);
	float u = id / count;
	float seed = fract(id*0.61803399);
	float f = fract(id*0.75487766);
	float arc = sin(PI * progress);
	vec2 direction = vec2(-orbit.y,orbit.x);
	float apparent = 1.0+depth*0.26;
	vec2 center = orbit*progress + direction*arc*0.20;
	vec2 pos;
	float glow;
	if (u < 0.71) {
		float sample_id = floor(point_count*u/0.71);
		vec4 point = texelFetch(symbol,ivec2(int(sample_id),0),0);
		// Give the miniature glass, database, terminal and radar some depth.
		float tilt = mode==16 ? 0.48 : (mode==14 || mode==13 ? 0.23 : 0.078);
		point.y -= point.z*tilt;
		point.x += point.z*(0.17+0.13*sin(clock*0.81));
		pos = center + point.xy*vec2(1.0,-1.0)*0.218*progress*apparent;
		pos += direction*(f-0.5)*0.08*arc;
		if (retiring) {
			pos -= orbit*arc*(0.05+0.34*seed);
			pos += direction*arc*0.13*sin(seed*PI);
		}
		pos += vec2(cos(id),sin(id))*0.009*seed;
		glow = point.w*(0.18+0.42*seed);
	} else if (u < 0.86) {
		float angle = (u-0.71)*TAU/0.15 + clock*0.72;
		float band = 0.296;
		float cluster = 0.0;
		if (population>1.0) {
			float tick = fract(angle*min(population,12.0)/TAU);
			cluster = 1.0-smoothstep(0.034,0.11,abs(tick-0.5));
			band += cluster*0.018;
		}
		pos = center + vec2(cos(angle),sin(angle))*band*progress*apparent;
		glow = 0.21 + 0.16*cos(angle*3.0 - clock*1.6) + cluster*0.91;
	} else if (relationship>0 && u>=0.924) {
		float t = (u-0.924)/0.076;
		vec2 chord = center-anchor;
		vec2 bend = vec2(-chord.y,chord.x);
		pos = mix(anchor,center,t)+0.26*bend*sin(PI*t);
		float signal = relationship==2 ? cos(11.0*t-clock*4.3) : cos(15.0*t)*cos(clock*1.43);
		glow = (0.22+0.83*pow(0.5+0.5*signal,5.0))*sin(PI*t);
	} else {
		float v = fract((u-0.86)/(relationship>0 ? 0.064 : 0.14)+clock*(retiring ? 1.28 : -0.32));
		pos = center * (0.20 + v*0.53) + direction * sin(PI*v)*0.095;
		pos += direction*(seed-0.5)*0.032;
		glow = 0.16 + 0.75*pow(0.5+0.5*cos(v*9.0+clock*4.2),5.0);
	}
	float alpha = smoothstep(0.02,0.68,progress) * glow * COLOR.a * (0.93+0.28*depth);
	ink = vec4(mix(tint.rgb,error_color.rgb,failure), alpha);
	VERTEX = pos * scale_px + (UV-0.5)*clamp(scale_px*0.051,6.0,24.0)*apparent;
}

void fragment() {
	vec2 p = (UV-0.5)*10.0;
	float r2 = dot(p,p);
	float point = exp(-r2*1.52);
	float halo = exp(-r2*0.17)*0.115;
	if (dark) {
		COLOR = vec4((ink.rgb*(point+halo)+0.25*point)*ink.a,0.0);
	} else {
		float alpha = min(1.0,(point+halo)*ink.a*1.4);
		COLOR = vec4(ink.rgb*alpha,alpha);
	}
}
