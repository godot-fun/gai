shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D light_map : filter_linear, repeat_disable;
uniform sampler2D underlay : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D regions : filter_linear, repeat_disable;
uniform bool guard;
uniform bool dark;
uniform float reading;
uniform float editing;
uniform float lens;
uniform float zoom;
uniform vec2 view_size;
uniform vec2 center;
uniform vec4 bounds;
uniform float brightness;

float stroke(vec2 p) {
	vec3 s = textureLod(underlay,p,0.0).rgb;
	float l = dot(s,vec3(0.25,0.62,0.13));
	return smoothstep(0.20,0.60,dark ? l : 1.0-l);
}

void fragment() {
	vec2 uv = UV;
	vec2 point = UV * view_size;
	vec2 edge = min(point-bounds.xy,bounds.zw-point);
	if (min(edge.x,edge.y)<=0.0) {
		discard;
	}
	float opacity = mix(1.0,0.56,reading)*mix(1.0,0.38,editing);
	opacity *= smoothstep(0.0,22.0,min(edge.x,edge.y));
	if (guard) {
		vec2 d = SCREEN_PIXEL_SIZE;
		float weight = texture(regions,uv).r;
		// The screen is sampled only for contrast. No chat colors or text
		// enter any light, temporal or simulation buffer.
		float glyph = stroke(SCREEN_UV);
		if (weight > 0.01 || glyph > 0.01) {
			vec2 a = d*vec2(1.0,1.0);
			vec2 b = d*vec2(1.0,-1.0);
			float near = max(max(stroke(SCREEN_UV+a),stroke(SCREEN_UV-a)),max(stroke(SCREEN_UV+b),stroke(SCREEN_UV-b)));
			float far = max(max(stroke(SCREEN_UV+3.0*a),stroke(SCREEN_UV-3.0*a)),max(stroke(SCREEN_UV+3.0*b),stroke(SCREEN_UV-3.0*b)));
			glyph = max(glyph,max(near*0.91,far*0.52));
			float dx = stroke(SCREEN_UV+vec2(3.0*d.x,0.0))-stroke(SCREEN_UV-vec2(3.0*d.x,0.0));
			float dy = stroke(SCREEN_UV+vec2(0.0,3.0*d.y))-stroke(SCREEN_UV-vec2(0.0,3.0*d.y));
			uv += vec2(dx,dy)*d*1.5;
		}
		opacity *= (1.0-weight) * (1.0-0.93*glyph);
	}
	vec4 pixel = texture(light_map,uv);
	float radius = length((UV-center)*view_size)/max(1.0,zoom);
	opacity *= mix(1.0,smoothstep(0.228,0.271,radius),lens);
	if (dark) {
		// Preserve hue across dense overlaps and roll the shoulder off gently.
		vec3 c = pixel.rgb * brightness;
		float peak = max(c.r,max(c.g,c.b));
		float tone = min(peak,0.62)+0.38*(1.0-exp(-max(0.0,peak-0.62)/0.38));
		c *= tone/max(0.0001,peak);
		pixel = vec4(c,0.27*tone);
	}
	COLOR = pixel * (opacity*COLOR.a);
}
