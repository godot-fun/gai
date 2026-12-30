shader_type canvas_item;
render_mode unshaded;

uniform sampler2D relief : filter_linear, repeat_disable;
uniform float phase;
uniform bool daylight;
uniform float aspect;
uniform float room;
uniform float portrait;
uniform vec2 board_size;
uniform vec2 drift;
uniform vec3 skiff;

#include "res://agent/views/visuals/go_board/Silk.gdshaderinc"

vec4 over(vec4 under, vec3 paint, float a) {
	return mix(under,vec4(paint,1.0),clamp(a,0.0,1.0));
}

float mist(vec2 q) {
	float f = 0.0;
	float amp = 0.515;
	for (int i=0;i<5;i++) {
		f += silk(q)*amp;
		q = mat2(vec2(1.82,0.91),vec2(-0.91,1.82))*q+0.19;
		amp *= 0.51;
	}
	return f;
}

#include "res://agent/views/visuals/go_board/Pavilion.gdshaderinc"

vec4 terrain(float x, float y, float bank, float layer) {
	vec2 part = vec2(x/1.36,y);
	if (part.x>0.999 || part.y>0.933 || part.y<0.0) {
		return vec4(0.0);
	}
	return textureLod(relief,(vec2(bank,layer)+clamp(part,vec2(0.001),vec2(0.999)))/vec2(2.0,3.0),0.0);
}

void fragment() {
	vec2 uv = UV;
	float bank = step(0.5,uv.x);
	float side = bank*2.0-1.0;
	float x = min(uv.x,1.0-uv.x)*aspect;
	float w = max(0.001,room);
	float u = x/w;
	float valley = smoothstep(0.0,0.104,abs(uv.x-0.5));
	float flank = 1.0-smoothstep(0.84,1.32,u);
	flank = mix(flank,1.0,portrait);
	vec2 board = (uv-vec2(0.5,0.44))*vec2(aspect,1.0)/board_size;
	float border = max(abs(board.x)/max(0.5,1.0+0.30*board.y),abs(board.y));
	flank *= smoothstep(0.39,0.56,border);
	if (flank < 0.001) { discard; }
	float sky = 0.179*portrait;
	float y = uv.y+sky*(1.0-smoothstep(0.20,0.72,uv.y))-0.063*portrait*smoothstep(0.47,0.76,uv.y);
	float t = phase*0.027;
	float px = max(fwidth(uv.y),0.0001);
	float grain = hash21(floor(FRAGCOORD.xy));
	vec3 gold = daylight ? vec3(0.74,0.344,0.11) : vec3(1.0,0.724,0.36);
	vec3 pearl = daylight ? vec3(1.0,0.65,0.28) : vec3(1.0,0.969,0.813);
	vec3 cloud = daylight ? vec3(0.39,0.63,0.63) : vec3(0.34,0.65,0.70);
	vec3 dark = daylight ? vec3(0.036,0.20,0.22) : vec3(0.006,0.043,0.071);
	vec3 sea = daylight ? vec3(0.23,0.47,0.42) : vec3(0.044,0.26,0.28);
	vec4 col = vec4(0.0);
	vec2 moon = vec2(uv.x*aspect-0.53*w,uv.y+sky-0.317);
	float radius = min(0.093,w*0.213);
	float d = length(moon)-radius;
	// Refold the ridges across the shore. Wind breaks the virtual image into facets.
	float water = smoothstep(0.724,0.746,y);
	float depth = max(0.0,y-0.726);
	vec2 rip = vec2(uv.x*aspect*28.0, log(0.025+depth)*18.0);
	float waves = silk(rip+vec2(0.0,t*4.7))+0.48*silk(rip*2.19-vec2(t,3.1*t))+0.28*silk(rip*4.9+t*3.2);
	waves -= 0.88;
	float top = mix(y,1.452-y*0.999+waves*0.058,water);
	float extra = waves*water*(0.042+depth*0.25);
	vec2 air = vec2(uv.x*aspect,top);
	float haze = mist(air*vec2(2.25,6.0)+vec2(t*0.45,0.13));
	float veil = mist(air*vec2(4.9,26.0)-vec2(t*0.67,haze*1.6));
	float wisp = mist(air*vec2(9.2,48.0)+vec2(t,veil*1.25));
	float luminosity = exp(-max(0.0,d)*7.0);
	float vapor = smoothstep(0.27,0.75,haze*0.38+veil*0.41+wisp*0.21);
	col = over(col,cloud,0.18*exp(-abs(top-0.41)*4.6)*(0.6+vapor));
	col = over(col,cloud,0.16*smoothstep(0.46,0.72,haze+veil*0.14)*(1.0-smoothstep(0.23,0.67,top)));
	col = over(col,gold,luminosity*(0.32+0.19*vapor));
	col = over(col,pearl,exp(-abs(d)*64.0)*0.48);
	vec2 lunar = moon/radius;
	float mineral = mist(lunar*4.8+mist(lunar*1.97));
	float craters = 0.6*mineral+0.32*mist(lunar*18.0+mineral)+0.08*grain;
	float eclipse = 1.0-smoothstep(-px,px,d);
	vec3 disc = mix(pearl,gold,clamp((daylight ? 0.49 : 0.14)+0.32*lunar.y+1.2*(craters-0.36),0.0,1.0));
	col = over(col,disc,(0.995-0.07*grain)*eclipse);
	col = over(col,pearl,0.47*(1.0-smoothstep(0.0,px*1.15,abs(d-0.012))));
	// Cloud banks pass between the ridges. The depth channel holds the
	// distance towards the camera, the blue channel isolates rock outcrops.
	for (int i=0;i<3;i++) {
		float layer = float(i);
		float q = u+extra+side*drift.x*(0.015+0.022*layer);
		float v = top+drift.y*(0.004+0.006*layer)-portrait*(0.01+bank*0.051);
		// Give peaks above the pagoda headroom on tall windows.
		v -= portrait*bank*0.05*(1.0-smoothstep(0.18,0.33,v));
		vec4 land = terrain(q,v,bank,layer);
		land.a *= valley;
		float light = smoothstep(0.13,0.88,land.r);
		float fog = (0.09+0.53*vapor)*smoothstep(0.43+0.083*layer,0.74,top);
		vec3 pigment = mix(dark,sea,0.05+light*0.85);
		pigment += cloud*(light*light*0.49+0.042*(2.0-layer));
		pigment += (grain-0.5)*0.051;
		float gold_leaf = smoothstep(0.46,0.84,land.b+0.19*grain);
		pigment = mix(pigment,gold,gold_leaf*0.65);
		float contour = clamp(fwidth(land.a),0.0,1.0)*(0.28+0.72*smoothstep(0.05,0.2,land.b));
		pigment = mix(pigment,gold,contour*(light*0.47+0.23));
		float distant = 1.0-0.5*layer;
		pigment = mix(pigment,cloud,distant*0.31);
		float strength = daylight ? 0.44+layer*0.227 : 0.46+layer*0.252;
		col = over(col,pigment,land.a*strength);
		if (i==1 && bank>0.5 && water<0.5) {
			float tower_scale = min(0.161,w*0.44)*(1.0-0.19*portrait);
			vec2 tower = vec2((0.515-q)*w,0.342-v)/tower_scale;
			col = mix(col,pavilion(col,tower,px/tower_scale,phase,daylight),0.86);
		}
		float h = 0.407+layer*0.139;
		float band = exp(-abs(top-h+0.13*(haze-0.5))*21.0);
		vec3 mist_color = mix(cloud,pearl,luminosity*0.62);
		col = over(col,mist_color,band*pow(vapor,1.65)*0.93+fog*0.42);
	}
	// Sparse gold dust catches the moving cloud crests.
	float thread = abs(fract(veil*10.0+air.y*38.0+t)-0.5);
	float gild = smoothstep(0.55,0.73,wisp)*smoothstep(0.2,0.5,vapor);
	col = over(col,gold,(1.0-smoothstep(0.0,0.13,thread))*gild*0.13);
	col *= 1.0-0.785*water;
	col = over(col,sea,water*(0.15+0.21*waves));
	float path = abs(moon.x + extra*1.23);
	float glimmer = exp(-path*14.0)*smoothstep(-0.13,0.50,waves);
	col = over(col,gold,water*glimmer*0.96);
	col = over(col,pearl,water*smoothstep(0.33,0.79,waves)*exp(-path*15.0));
	// Break the lantern's path and the hull silhouette into the same ripples.
	if (skiff.z>0.0 && uv.y>=skiff.y-2.0*skiff.z) {
		vec2 boat = (vec2(uv.x*aspect,uv.y)-skiff.xy)/skiff.z;
		if (abs(boat.x)<80.0 && boat.y<72.0) {
			float wake = smoothstep(-1.8,1.5,boat.y);
			float chop = silk(boat*vec2(0.053,0.53)+vec2(t*9.0,-t*21.0))-0.5;
			float sway = boat.x+(waves+chop*0.82)*(5.0+boat.y*0.51);
			float body = 1.0-smoothstep(28.0,39.0,abs(sway)+boat.y*1.17);
			col = over(col,dark,body*wake*exp(-boat.y*0.089)*0.86);
			float lamp = exp(-abs(sway+27.0)*0.17-boat.y*0.051);
			float dust = smoothstep(-0.11,0.43,chop+0.51*waves);
			col = over(col,gold,lamp*wake*(0.22+1.33*dust));
			col = over(col,pearl,wake*lamp*smoothstep(0.26,0.53,chop)*0.84);
		}
	}
	float reading = 1.0-smoothstep(0.0,0.074,abs(board.y-0.648)*board_size.y);
	col *= 1.0-0.76*portrait*reading*(1.0-smoothstep(0.12,0.45,abs(uv.x-0.5)));
	float fade = 1.0-smoothstep(0.84,1.01,y);
	COLOR = vec4(col.rgb/max(col.a,0.001),col.a*flank*fade*COLOR.a);
}
