uniform sampler2D plate : filter_linear, repeat_disable;
uniform vec4 word;
uniform vec4 letters[14];

// Rotate the printed plane in the eye's reference frame. A light fibre
// attached to a stroke must stay with the stroke through a bank.
vec3 turn_type(vec2 p,float t,float lift) {
	float spin = 0.19*sin(t*1.82)+0.089*cos(t*3.51);
	float angle = 0.46*sin(t*2.07+1.4)+0.14*sin(t*3.17);
	vec3 at = vec3(twist(p,-spin*lift),0.0);
	at.xz = twist(at.xz,angle*lift);
	at.yz = twist(at.yz,0.29*cos(t*2.32)*lift);
	return at;
}

float stroke(vec4 rect,vec2 seed) {
	vec2 p = rect.xy + (seed-0.5)*rect.zw;
	return textureLod(plate,p/vec2(textureSize(plate,0)),0.0).a;
}

vec3 glyph(vec4 rect, vec2 seed) {
	float a = 0.0;
	for (int i=0; i<5; i++) {
		a = stroke(rect,seed);
		if (a > 0.3 || i == 4) { break; }
		seed = fract(seed+vec2(0.754877666,0.56984029));
	}
	return vec3((seed-0.5)*vec2(rect.z/max(1.0,rect.w),-1.0),a);
}
