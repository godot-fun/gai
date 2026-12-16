shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// Treat the chat as a foreground occluder. Preserve the glyphs and a fine
// margin around them. Leave a lower-intensity image between dense rows so
// the silhouette remains connected when the conversation fills the window.
uniform sampler2D page : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool night;
uniform bool live;
uniform vec4 crop = vec4(0.0,0.0,1.0,1.0);
uniform vec2 phase = vec2(-1.0,0.0);
uniform vec2 source;
uniform vec3 shot = vec3(0.0,0.0,1.0);
uniform bool anchored;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

vec3 foreground(vec2 uv, float level) {
	vec4 p = textureLod(page,uv,level);
	return night ? p.rgb : max(vec3(0.0),vec3(p.a)-p.rgb);
}

float luminance(vec3 c) {
	return dot(c,vec3(0.25,0.64,0.11));
}

float spark(float x) { return exp(-x*x); }

// A spark leaves the actual typeset character and splits into three
// strands on its way to the aperture. The origin can be outside the stage.
vec3 ignition(vec2 p, vec2 center, float t) {
	vec2 a = anchored ? source : center;
	vec2 axis = center - a;
	float span = max(1.0,length(axis));
	vec2 dir = span > 1.0 ? axis/span : vec2(1.0,0.0);
	vec2 dist = p-a;
	float x = dot(dist,dir);
	float y = dot(dist,vec2(-dir.y,dir.x));
	float u = clamp(x/span,0.0,1.0);
	float travel = smoothstep(0.02,0.69,t);
	float curl = sin(PI*u);
	float bend = min(115.0,span*0.22);
	float h = y-curl*bend*(0.73+0.36*cos(5.8*u));
	float scatter = sin(PI*travel);
	float lead = x-travel*span;
	float tail = smoothstep(-26.0,1.0,x)*(1.0-smoothstep(-0.1,12.0,lead));
	float light = 0.0;
	if (anchored && span>1.0) {
		float plume = spark(h/18.0)*0.083;
		for(int i=0; i<3; i++){
			float lift = sin(9.0*u-6.73*t+float(i)*2.094)*curl;
			float off = h - lift*(9.0+12.0*float(i));
			plume += 0.93*spark(off/1.31)+0.23*spark(off/5.2);
		}
		light += plume*tail*spark(lead/135.0)*(1.0-smoothstep(0.58,1.1,t));
	}
	float speed = 0.71+scatter*0.58;
	float radius = length(vec2(lead,h));
	light += (1.79*spark(radius/6.1)+0.61*spark(radius/25.0)+0.23*spark(radius/90.0))*speed;
	light += 0.76*spark(h/1.5)*spark(lead/72.0);
	float launch = length(p-center);
	float wave = smoothstep(0.48,1.36,t);
	light += spark((launch-449.0*wave)/(2.6+17.0*wave))*sin(PI*wave)*0.23;
	light += (1.13*spark((p.y-center.y)/1.8)*spark((p.x-center.x)/288.0)+0.41*spark(launch/129.0))*spark((t-0.63)*6.28);
	vec3 color = mix(vec3(1.0,0.46,0.116),vec3(0.28,0.81,1.0),wave);
	return (color*light+0.32*light*light)*(1.0-smoothstep(0.63,1.46,t));
}

void fragment() {
	vec2 frame = UV*crop.zw+crop.xy;
	vec2 uv = (frame-vec2(0.5)-shot.xy)/shot.z + vec2(0.5);
	vec4 ink = texture(TEXTURE,uv);
	vec2 footprint = fwidth(uv);
	if (phase.x >= 0.0) {
		vec2 p = frame*vec2(1600.0,900.0);
		vec2 center = (vec2(0.5)+shot.xy)*vec2(1600.0,900.0)-vec2(0,44.0*shot.z);
		float r = length((p-center)*vec2(0.78,1.0))/shot.z;
		vec2 edge = min(uv,1.0-uv);
		float limit = smoothstep(0.0,0.048,min(edge.x,edge.y));
		if (shot.z < 0.51 && limit > 0.0) {
			float focus = 1.0-smoothstep(0.22,0.51,shot.z);
			// The viewport texture has no mip chain. Integrate the narrow filaments
			// over a pixel when the plate shrinks into the space beside the editor.
			vec4 sum = vec4(0.0);
			vec4 high = vec4(0.0);
			for(int i=0; i<4; i++) {
				for(int j=0; j<4; j++) {
					vec2 offset = (vec2(float(i),float(j))-1.5)*0.25;
					vec4 v = texture(TEXTURE,uv+footprint*offset);
					sum += v;
					high = max(high,v);
				}
			}
			ink = mix(ink, mix(sum*0.0625, high, 0.24), focus);
		}
		float finish = phase.y;
		float pulse = 1.0 - smoothstep(0.04,0.64,finish);
		float reveal = smoothstep(0.43,1.23,phase.x-0.00083*r);
		ink *= reveal*limit*pulse;
		if (phase.x < 1.46 || finish > 0.0) {
			float t = finish > 0.0 ? max(0.0,1.41-1.67*finish) : phase.x;
			float glow = finish > 0.0 ? (1.0-smoothstep(0.83,1.0,finish)) : 1.0;
			vec3 wake = ignition(p,center,t)*glow;
			float alpha = clamp(max(wake.x,max(wake.y,wake.z)),0.0,1.0);
			vec3 paint = night ? wake : min(wake,vec3(1.0))*vec3(0.74,0.47,0.62);
			ink = vec4(ink.rgb*(1.0-alpha)+paint, ink.a*(1.0-alpha)+alpha);
		}
	}
	if (live && ink.a > 0.0) {
		vec3 pixel = foreground(SCREEN_UV,0.0);
		vec3 fine = max(pixel,foreground(SCREEN_UV,1.15));
		float glyph = max(fine.r,max(fine.g,fine.b));
		float small = luminance(foreground(SCREEN_UV,2.38));
		float row = luminance(foreground(SCREEN_UV,3.36));
		float field = luminance(foreground(SCREEN_UV,4.63));
		float base = min(luminance(pixel),field);
		float margin = smoothstep(0.008,0.095,small-base);
		float density = smoothstep(0.009,0.105,max(row,field)-base);
		float keep = (1.0-0.80*margin)*(1.0-0.55*density);
		ink *= keep*(1.0-smoothstep(0.16,0.33,glyph));
	}
	COLOR = ink * opacity;
}
