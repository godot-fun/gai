shader_type canvas_item;
render_mode unshaded;

uniform sampler2D desktop : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform vec2 hud;

float contrast(vec3 delta) {
	vec3 v = abs(delta);
	return max(v.r,max(v.g,v.b));
}

// Restore the original pixels under letters and UI details. A wider field
// of local contrast softens the board between strokes and across whole lines.
void fragment() {
	vec3 base = textureLod(desktop, SCREEN_UV, 0.0).rgb;
	vec3 local = textureLod(desktop, SCREEN_UV, 2.0).rgb;
	vec3 area = textureLod(desktop, SCREEN_UV, 4.6).rgb;
	float letter = smoothstep(0.015,0.115,contrast(base-local));
	float halo = smoothstep(0.012,0.109,contrast(local-area));
	float density = 0.0;
	for (int i=0; i<8; i++) {
		float a = 0.785398*float(i);
		vec2 q = SCREEN_UV+vec2(cos(a),sin(a))*vec2(13.0,8.5)*SCREEN_PIXEL_SIZE;
		density += contrast(textureLod(desktop,q,2.7).rgb-area);
	}
	float field = smoothstep(0.046,0.67,density);
	float restore = max(letter,mix(0.76*halo,0.79+0.21*halo,field));
	// Fade the entire caption if a line of chat runs through it.
	vec2 pixel = fwidth(UV);
	float band = 1.0-smoothstep(0.58,1.6,abs(UV.y-hud.x)/hud.y);
	band *= 1.0-smoothstep(0.22,0.42,abs(UV.x-0.5));
	if (band > 0.0) {
		vec2 center = SCREEN_UV+(vec2(0.5,hud.x)-UV)*SCREEN_PIXEL_SIZE/pixel;
		float overlap = 0.0;
		for (int i=-5; i<=5; i++) {
			vec2 pos = center+vec2(float(i)*1.4*hud.y/pixel.y,0.0)*SCREEN_PIXEL_SIZE;
			vec3 delta = abs(textureLod(desktop,pos,3.3).rgb-textureLod(desktop,pos,5.2).rgb);
			overlap = max(overlap,contrast(delta));
		}
		restore = max(restore,band*smoothstep(0.025,0.074,overlap));
	}
	COLOR = vec4(base,restore);
}
