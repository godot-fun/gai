shader_type canvas_item;
render_mode unshaded;

// Offscreen 3D is premultiplied. Only sample near the swimmer, in its projected
// frame, to avoid a full-screen blur and to keep text behind the effect intact.
uniform bool daylight;
uniform vec2 swimmer_uv;
uniform vec2 swimmer_size;
uniform float eclipse;
uniform float veil;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	vec4 face = texture(TEXTURE,UV);
	vec2 delta = (UV-swimmer_uv)/max(vec2(0.0001),swimmer_size);
	float outer = 0.0;
	if (face.a < 0.999 && dot(delta,delta)<0.48 && swimmer_size.x>0.0) {
		vec2 spoke = vec2(1.0,0.0);
		mat2 turn = mat2(vec2(-0.73737,0.67549),vec2(-0.67549,-0.73737));
		for (int i = 0; i < 16; i++) {
			float t = float(i) / 16.0;
			outer += texture(TEXTURE,UV+spoke*swimmer_size*(0.003+t*t*0.067)).a*(1.0-0.74*t);
			spoke = turn*spoke;
		}
	}
	vec3 light = daylight ? vec3(0.11,0.42,0.68) : mix(vec3(0.18,0.82,1.0),vec3(1.0,0.52,0.13),eclipse);
	float a = min(1.0,outer*0.057)*(1.0-face.a)*(1.0-smoothstep(0.48,0.67,length(delta)));
	float attenuation = 1.0 - veil*(1.0-smoothstep(0.28,0.55,length(delta)));
	COLOR = vec4((face.rgb+light*a)/max(0.001,face.a+a),opacity*(face.a+a)*attenuation);
}
