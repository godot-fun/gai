shader_type canvas_item;
render_mode unshaded;
uniform bool daylight;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	vec4 face = texture(TEXTURE, UV);
	// The offscreen pass supplies a transparent border around the animated silhouette.
	float outer = 0.0;
	if (face.a < 0.999) {
		vec2 spoke = vec2(1.0,0.0);
		mat2 turn = mat2(vec2(-0.73737,0.67549),vec2(-0.67549,-0.73737));
		for (int i = 0; i < 16; i++) {
			float t = float(i) / 16.0;
			outer += texture(TEXTURE,UV+spoke*(0.003+t*t*0.058)).a*(1.0-0.74*t);
			spoke = turn*spoke;
		}
	}
	vec3 light = daylight ? vec3(0.11,0.42,0.68) : vec3(0.18,0.82,1.0);
	float a = min(1.0,outer*0.068)*(1.0-face.a);
	COLOR = vec4((face.rgb+light*a)/max(0.001,face.a+a),opacity*(face.a+a));
}
