shader_type canvas_item;
render_mode blend_premul_alpha;

// Grow only the opaque dog silhouette, leaving the translucent ground shadow soft.
varying vec4 tint;
const vec3 PAPER = vec3(1.0,0.984,0.938);
const float INK_ALPHA = 0.68;

void vertex() {
	tint = COLOR;
}

// Put the sticker between the opaque ink and the translucent shadow.
// Resolve coverage before averaging the supersamples at a paw's edge.
vec3 over_paper(vec4 sample_color) {
	return sample_color.a < INK_ALPHA ? PAPER : sample_color.rgb;
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	float edge = 0.0;
	float radius = clamp(1.0 / (96.0 * TEXTURE_PIXEL_SIZE.x), 2.7, 12.0);
	if (texel.a < 1.0) {
		// Keep the arc between taps under two source pixels. Integrate
		// coverage around the ring so narrow tips don't grow spikes.
		int taps = max(12,int(ceil(PI*radius)));
		float angle = TAU / float(taps);
		vec2 step_dir = vec2(cos(angle),sin(angle));
		mat2 turn = mat2(step_dir,vec2(-step_dir.y,step_dir.x));
		vec2 dir = vec2(1.0,0.0);
		for (int i = 0; i < taps; i++) {
			float alpha = texture(TEXTURE, UV + dir*TEXTURE_PIXEL_SIZE*radius).a;
			edge += smoothstep(INK_ALPHA,0.98,alpha);
			dir = turn*dir;
		}
		edge = smoothstep(0.0,2.7,edge);
		// Fill the space around tiny particles inside the ring.
		float core = 0.0;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * TAU / 8.0;
			vec2 offset = vec2(cos(a),sin(a)) * TEXTURE_PIXEL_SIZE * radius * 0.48;
			core = max(core,texture(TEXTURE,UV+offset).a);
		}
		edge = max(edge,smoothstep(INK_ALPHA,0.98,core));
	}
	if (edge > 0.0) {
		vec2 xy = UV / TEXTURE_PIXEL_SIZE - 0.5;
		ivec2 base = ivec2(floor(xy));
		vec2 f = fract(xy);
		vec3 a = over_paper(texelFetch(TEXTURE,base,0));
		vec3 b = over_paper(texelFetch(TEXTURE,base+ivec2(1,0),0));
		vec3 c = over_paper(texelFetch(TEXTURE,base+ivec2(0,1),0));
		vec3 d = over_paper(texelFetch(TEXTURE,base+ivec2(1,1),0));
		vec3 backed = mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
		texel = mix(texel,vec4(backed,1.0),edge);
	}
	COLOR = texel * vec4(tint.rgb*tint.a,tint.a);
}
