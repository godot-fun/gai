shader_type canvas_item;
render_mode unshaded;

// The foot and masthead are fixed to the rig. Between them the sheet
// fills with wind. Battens stiffen each panel across its width.
uniform vec3 wind; // time, travel, pressure
uniform float rig;
varying vec3 cloth;

void vertex() {
	float s = UV.x;
	float v = UV.y;
	float t = wind.x*2.8 + wind.y*0.95 + rig*1.73;
	float span = sin(v*3.14159265);
	float hem = 1.0 - v;
	float lift = sin(s*3.14159265);
	float x = mix(-0.62*hem - 0.148*span,0.156*hem + 0.153*span,s);
	float y = -v + (0.074*lift - 0.086*s)*hem;
	float panel = sin(3.14159265*v*7.0);
	float gust = sin(6.6*v + 2.0*s - t);
	float whip = sin(14.0*v - 3.4*s - 1.64*t);
	float camber = (0.11 + 0.11*wind.z) + 0.039*gust + 0.023*panel*panel;
	float z = lift*hem*(0.36 + camber) + span*(0.17 + 0.073*gust);
	z += (0.04*whip + 0.071*gust)*s*s*hem;
	x -= span*camber*0.45;
	y += s*hem*(0.025*gust + 0.015*whip);
	cloth = vec3(x,y,z);
	VERTEX = cloth.xy + cloth.z*vec2(-0.153,0.081);
}

float pip(float d, float width) {
	return 1.0 - smoothstep(width - 0.004,width + 0.004,abs(d));
}

void fragment() {
	vec3 normal = normalize(cross(dFdx(cloth),dFdy(cloth)));
	float light = abs(dot(normal,normalize(vec3(0.94,-0.26,0.43))));
	float heat = clamp(0.84*light + 0.47*UV.x + 0.36*UV.y - 0.176,0.0,1.0);
	vec3 red = mix(vec3(0.215,0.016,0.086),vec3(1.0,0.237,0.022),heat);
	vec3 gold = mix(vec3(0.34,0.071,0.058),vec3(1.0,0.679,0.184),heat);
	vec3 silk = mix(red,gold,step(0.5,rig)*0.77);
	silk += vec3(0.31,0.368,0.22)*pow(heat,5.0);
	float edge = min(min(UV.x,1.0-UV.x)*(1.0 - UV.y*UV.y), UV.y);
	float rib = min(fract(UV.y*7.0),1.0 - fract(UV.y*7.0));
	float hem = max(pip(edge,0.029),pip(rib,0.054));
	silk *= 1.0 - 0.58*hem;
	silk *= 0.951 + 0.049*sin(UV.x*126.0 + 5.0*cloth.z);
	float piping = max(pip(edge - 0.051,0.009),pip(edge - 0.007,0.007));
	float band = step(0.5,fract(UV.x*19.0))*pip(UV.y-0.092,0.017);
	// Compass rose stitched in gold thread on the mainsail.
	float embroidery = max(piping,band);
	if (rig < 0.5 && UV.y < 0.63) {
		vec2 q = (UV - vec2(0.52,0.362))*vec2(0.748,1.0);
		q.y += q.x*0.128;
		float r = length(q);
		float a = atan(q.y, q.x + 0.00001);
		float ray = 0.108 + 0.088*pow(abs(cos(a*4.0)),4.0);
		float jewel = pip(r,0.046) + pip(r - 0.075,0.009);
		float petals = smoothstep(0.082,0.093,r)*(1.0-smoothstep(ray-0.005,ray+0.005,r));
		embroidery = max(embroidery, max(jewel,0.84*petals));
	}
	silk = mix(silk, vec3(1.0,0.554,0.10) + vec3(0.14,0.342,0.42)*light,embroidery*0.88);
	COLOR = vec4(silk,1.0);
}
