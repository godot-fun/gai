shader_type canvas_item;
render_mode unshaded;

// The strip is a ribbon sampled along the projected flight. The UV axis runs
// from the coldest tail knot to the advancing tip, in either direction.
uniform vec4 warm : source_color;
uniform vec4 pearl : source_color;
uniform float clock;
uniform float energy;

void fragment() {
	float t = UV.x;
	float y = UV.y*2.0-1.0;
	float width = 0.075+0.36*(1.0-t);
	float corkscrew = sin(t*19.0-clock*10.0)+0.62*sin(t*37.0+clock*6.0);
	float wind = sin(t*10.0+clock*7.0+y*3.7)+0.56*sin(t*15.0+clock*5.0-y*7.0);
	float d = abs(y-0.33*corkscrew*width)/width;
	float tail = smoothstep(0.0,0.44,t);
	float wisps = exp(-abs(d-1.08-0.4*wind)*8.0);
	float flow = 0.62+0.26*cos(t*32.0-clock*16.0+wind);
	float column = exp(-d*d*1.7);
	float stream = exp(-abs(y)*17.0)*t;
	float glow = (column*flow + wisps*0.38 + exp(-d*0.86)*0.26)*tail;
	glow *= 1.0-smoothstep(0.66,1.0,abs(y));
	vec3 color = mix(warm.rgb,pearl.rgb,clamp(stream+0.48*column*t,0.0,1.0));
	COLOR = vec4(color,min(1.0,glow*energy+stream*0.96)*COLOR.a);
}
