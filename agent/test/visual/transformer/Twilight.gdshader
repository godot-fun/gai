shader_type canvas_item;
render_mode unshaded;

uniform float elapsed;
uniform bool night;

float hash(vec2 p) {
	vec3 a = fract(p.xyx*vec3(0.1031,0.1030,0.0973));
	a += dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}

// A few distant grains linger in the room when the word returns.
void fragment() {
	vec2 p = (UV-0.5)*vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.0);
	float t = elapsed;
	float warm = smoothstep(21.0,24.0,t);
	vec2 q = p-vec2(0.36,-0.16);
	vec2 r = p-vec2(-0.32,0.18);
	float blue = exp(-dot(q,q)*5.4);
	float gold = exp(-dot(r,r)*7.3)*warm;
	vec3 base = vec3(0.014,0.025,0.055);
	vec3 ice = vec3(0.033,0.125,0.226)*blue;
	vec3 sun = vec3(0.156,0.083,0.034)*gold;
	vec3 color = base+ice+sun;
	if (!night) {
		color = vec3(0.973,0.978,0.985)-ice.bgr*0.59-sun.bgr*0.81;
	}
	vec2 p0 = (p+vec2(-0.002*t,0.007*t))*16.0;
	vec2 cell = floor(p0);
	float n = hash(cell);
	vec2 delta = fract(p0)-0.19-0.62*vec2(hash(cell+8.8),hash(cell-2.51));
	float spark = exp(-dot(delta,delta)*486.0)*smoothstep(0.85,1.0,n);
	float value = (0.42+0.39*cos(t*1.41+16.0*n))*spark;
	color += mix(vec3(0.42,0.72,1.0),vec3(1.0,0.64,0.32),warm)*value*(night ? 0.87 : -0.40);
	color += (hash(FRAGCOORD.xy)-0.5)*0.017;
	COLOR = vec4(color,1.0);
}
