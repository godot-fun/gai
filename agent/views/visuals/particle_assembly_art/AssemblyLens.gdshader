shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D light_map : filter_linear, repeat_disable;
uniform bool dark;
uniform float reading;
uniform float editing;
uniform float lens;
uniform float zoom;
uniform vec2 view_size;
uniform vec2 center;
uniform vec4 bounds;
uniform float brightness;

void fragment() {
	vec2 point = UV * view_size;
	vec2 edge = min(point-bounds.xy,bounds.zw-point);
	if (min(edge.x,edge.y)<=0.0) {
		discard;
	}
	float opacity = mix(1.0,0.56,reading)*mix(1.0,0.38,editing);
	opacity *= smoothstep(0.0,22.0,min(edge.x,edge.y));
	vec4 pixel = texture(light_map, UV);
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
