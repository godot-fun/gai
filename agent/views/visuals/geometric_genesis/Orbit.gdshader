shader_type canvas_item;
render_mode unshaded;
#include "Harmonics.gdshaderinc"

uniform bool foreground;
uniform vec4 last_cue;
uniform vec3 last_dye : source_color;
uniform float reveal;

// Slice a tilted circular orbit at the compass plane. The far half is
// painted under the silk, the near half above it, with a pearl at each pole.
void fragment() {
	float px = clamp(radius / 340.0, 0.74, 1.68) * stroke_scale;
	float change = smoothstep(0.05,0.76,activity.x);
	float axis = mix(sin(2.41*last_cue.y),sin(2.41*cue.y),change);
	float slant = mix(last_cue.w,cue.w,change);
	float angle = -0.174 + 0.316*axis + 0.148*sin(0.32*motion) + 0.093*tilt.x;
	float rise = 0.462 + 0.297*slant + 0.071*cos(0.41*motion) + 0.05*tilt.y + 0.09*inspection;
	float open = smoothstep(0.36, 1.0, reveal);
	vec2 p = (UV - 0.5)*vec2(2.56, 2.06)*radius;
	vec2 axes = vec2(1.185, rise) * radius * (0.16 + 0.84*open);
	vec2 local = rotate_by(p, -angle);
	vec2 q = local / axes;
	float distance_to_arc = (length(q) - 1.0)*length(q)/max(0.00001, length(q/axes));
	float near_side = smoothstep(-0.02, 0.02, q.y);
	float depth = foreground ? near_side : 1.0 - near_side;
	float orbit = atan(q.y, q.x + 0.000001);
	float turn = 0.63*motion - 1.03 + 0.6*finish;
	float variation = 0.5 + 0.5*sin(3.0*orbit - motion);
	float d = distance_to_arc / px;
	float glint = 0.31 + 0.69*variation;
	float rule = (0.15 + 0.29*glint) * bell(d*1.52);
	float inlay = smoothstep(0.61, 0.78, variation) * 0.31*bell((d - 4.7)*1.82);
	float ticks = pow(0.5 + 0.5*cos(112.0*orbit), 9.0) * bell((d + 3.0)*1.3);
	float alpha = depth * (rule + inlay + 0.26*ticks) * (foreground ? 1.0 : 0.71);
	vec3 hue = mix(metal, finish_color, smoothstep(0.02, 0.45, finish));
	vec3 ink = mix(hue, pearl(), 0.28*variation)*alpha;
	for (int i = 0; i < 2; i++) {
		float phase = turn + float(i)*PI;
		float lead = fract((phase - orbit) / TAU);
		float arc = bell(lead*9.2) * depth * (bell(1.12*d) + 0.17*bell(0.135*d));
		vec3 tint = i == 0 ? hue : mix(mix(last_dye, dye, smoothstep(0.0, 0.62, activity.x)), accent, 0.42);
		ink += mix(tint, pearl(), 0.24)*arc;
		alpha += arc;

		vec2 tip = polar(phase);
		vec2 offset = p - rotate_by(tip*axes, angle);
		float show = smoothstep(-0.045, 0.045, tip.y);
		float visibility = foreground ? show : 1.0 - show;
		float size = (i == 0 ? 8.3 : 5.4) * px * (1.0 + 0.18*tip.y + 0.14*activity.w);
		vec2 uv = offset / size;
		float r = length(uv);
		if (r < 8.0 && visibility > 0.0) {
			vec3 n = vec3(uv, sqrt(max(0.0, 1.0-r*r)));
			float limb = pow(1.0 - n.z, 1.2);
			float spec = bell(length(uv + vec2(0.34, 0.44)) * 4.6);
			float caustic = bell(length(uv - vec2(0.32, 0.49)) * 2.57);
			float line = bell((r - 0.93)*size);
			float disc = 1.0 - smoothstep(1.0-0.92/size, 1.0+0.92/size, r);
			vec3 core = tint * (0.19 + 0.72*limb + 0.64*caustic + 0.3*n.z);
			core += vec3(0.96, 0.99, 1.0) * (0.91*spec + 0.36*line + 0.29*caustic);
			float flare = bell(uv.y*size*0.9)*bell(uv.x*0.26) + bell(uv.x*size*0.86)*bell(uv.y*0.42);
			float glow = (0.21*bell(r*0.39) + 0.55*flare + 0.29*line) * visibility;
			ink = mix(ink, core, visibility*disc) + glow*tint;
			alpha = mix(alpha, 1.0, visibility*disc) + glow;
		}
	}
	float border = 1.0 - smoothstep(0.462, 0.5, max(abs(UV.x-0.5), abs(UV.y-0.5)));
	float fade = (0.82-0.13*axis) * open * border * (1.0 - smoothstep(0.20, 0.62, finish));
	COLOR = vec4(ink / max(0.001, alpha), min(1.0, alpha)*fade);
}
