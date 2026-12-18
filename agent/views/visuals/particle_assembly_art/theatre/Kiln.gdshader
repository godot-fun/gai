shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "Dust.gdshaderinc"

// A gather expands from the end of a rotating blowpipe. Two layers turn
// at different radii. The furnace colours recede from the free end first.
Grain glass(int j, vec4 s, vec4 h) {
	float heat = smoothstep(0.0,1.39,seconds);
	float breath = smoothstep(0.89,3.36,seconds);
	float finish = smoothstep(2.83,4.81,seconds);
	float turn = seconds*1.22+0.48*heat;
	float axis = 0.31+0.11*sin(seconds*1.19)-0.41*finish;
	vec2 origin = vec2(522.0-118.0*breath,313.0-19.0*heat+44.0*finish);
	float length = 137.0+328.0*breath;
	if (j<99) {
		float a = TAU*s.y+turn;
		vec2 p = vec2(9.0-s.x*649.0,cos(a)*16.0);
		float light = 0.13+0.39*bell((cos(a)-0.78)*8.0);
		vec3 col = s.x<0.09 ? IVORY : AZURE;
		if (j<24) {
			float v = fract(s.x+seconds*0.81);
			p = vec2(-438.0+v*(480.0+0.43*length),cos(a)*7.1);
			light = v*0.49*smoothstep(0.6,1.26,seconds)*(1.0-smoothstep(2.5,3.6,seconds));
			col = ICE;
		}
		return grain(origin+spin(p,axis),col,light,0.81+s.z);
	}
	if (j>=887) {
		float life = fract(s.x+seconds*0.36);
		float fire = 1.0-smoothstep(1.88,3.87,seconds);
		vec2 p = vec2(603.0+scatter(h).x*(53.0+91.0*life)+sin(life*13.0+s.y*TAU)*53.0*life,559.0-422.0*life);
		p += scatter(h)*31.0*life;
		return grain(p,mix(GOLD,SCARLET,life),fire*0.39*sq(1.0-life)*heat,0.73+1.74*s.w);
	}
	float u = s.x;
	float a = TAU*s.y+turn;
	float stripe = floor(24.0*s.y);
	if (j<306) { a = (stripe+h.y*0.11)*TAU/24.0+turn; }
	a += (2.0+5.1*finish)*u;
	float base = max(0.0,sin(u*PI));
	float lobe = pow(base,0.66);
	float tube = (1.0-smoothstep(0.11,0.56,u))*(1.0+0.19*cos(16.0*PI*u));
	float neck = 18.0*tube;
	float profile = (63.0+135.0*breath)*lobe;
	float bottle = (43.0+156.0*smoothstep(0.15,0.69,u))*pow(base,0.55);
	float rad = neck+mix(profile,bottle,0.85*finish);
	rad *= 1.0+0.048*finish*cos(a*12.0-u*5.0);
	if (j<240) { rad *= 0.83; }
	float z = sin(a)*rad;
	float sag = 36.0*heat*u*(1.0-finish);
	vec2 p = vec2(length*u+0.098*z,rad*cos(a)+sag);
	p = origin+spin(p,axis)+scatter(h)*0.78;
	float cool = smoothstep(2.71,4.61,seconds+u*0.93+0.23*cos(a*2.0));
	float glint = bell((cos(a)+0.68+0.21*sin(6.0*u))*11.0)+0.64*bell((cos(a)-0.87)*19.0);
	float rim = bell(z/22.0);
	vec3 molten = mix(SCARLET,IVORY,0.43+0.33*sin(9.0*u-2.3*seconds)+0.18*cos(5.0*a));
	vec3 clear = mix(AZURE,JADE,0.51+0.42*cos(a+6.0*u));
	vec3 tint = mix(molten,clear,cool);
	float window = bell((u-0.56-0.12*cos(a))*43.0);
	float lum = (mix(0.22,0.091,cool)+0.65*rim+0.84*glint+0.69*window*cool)*(0.47+h.w);
	if (j<306) {
		tint = mix(molten,(j<240 ? JADE : GOLD),cool);
		lum = (0.33+0.59*glint+0.26*rim)*(0.89+0.46*sin(a));
		if (j>=240) { lum *= 1.43; }
	}
	float shade = (0.74+0.46*sin(a))*(0.64+0.36*breath);
	float power = lum*shade*(0.56+0.44*heat)*(0.69+0.31*smoothstep(0.0,0.32,u));
	return grain(p,mix(tint,PEARL,sat(0.72*glint+cool*0.19*rim)),power,0.71+1.33*s.z);
}

// A radial cross-section sampled at its actual angular velocity. Fingers
// use exactly the same profile as the outer wall, even as the neck narrows.
float pot_radius(float u, float rise, float pinch, float touch) {
	float blank = 169.0*pow(max(0.0,1.0-sq(u)),0.47);
	float body = 108.0+67.0*sin(PI*pow(u,1.12))-26.0*bell((u-0.13)/0.13);
	float neck = 89.0*smoothstep(0.49,0.85,u)-41.0*smoothstep(0.87,1.0,u);
	float rim = 12.0*bell((u-0.985)/0.024);
	float thumb = 9.0*bell((touch-u)/0.069)*(1.0-smoothstep(3.69,4.38,seconds));
	return mix(blank,body+rim-neck*pinch,rise)-thumb;
}

vec2 wall(float u, float radius, float a, float height) {
	return vec2(600.0+radius*cos(a),543.0-height*u+0.224*radius*sin(a));
}

Grain clay(int j, vec4 s, vec4 h) {
	float rise = smoothstep(0.23,2.16,seconds);
	float pinch = smoothstep(1.62,3.54,seconds);
	float touch = 0.25+0.65*smoothstep(0.47,3.36,seconds);
	float glaze = smoothstep(3.61,5.07,seconds);
	float height = 104.0+301.0*rise;
	float spin_speed = 4.4*seconds-2.1*glaze;
	float a = TAU*s.y+spin_speed;
	if (j<182) {
		float r = j<90 ? 311.0+scatter(h).x : 309.0*sqrt(s.x);
		vec2 p = vec2(600.0+r*cos(a),552.0+0.214*r*sin(a)+(j<47 ? 27.0 : 0.0));
		float mark = smoothstep(0.61,1.0,cos(0.176*r));
		float light = j<90 ? (0.23+0.14*s.z) : 0.038+0.21*mark;
		return grain(p,j<47 ? LAPIS : IVORY,light,0.72+1.14*s.w);
	}
	if (j<317) {
		float side = j%2==0 ? -1.0 : 1.0;
		float leave = smoothstep(3.61,4.48,seconds);
		float finger = floor(4.0*s.x);
		float u = touch+(finger-1.5)*0.053;
		float r = pot_radius(u,rise,pinch,touch);
		vec2 tip = vec2(600.0+(r+7.0)*side,543.0-height*u+0.11*side*height*(1.0-rise));
		vec2 root = vec2(600.0+(r+117.0)*side,511.0-height*touch+10.1*finger);
		vec2 p = mix(tip,root,s.y);
		float width = 5.6+4.9*s.y;
		p.y += -19.0*sin(s.y*PI)+width*cos(TAU*s.z);
		if (j<226) {
			p = mix(root,root+vec2(209.0*side,-115.0),s.y);
			p.y += 26.0*sin(TAU*s.z);
		}
		p += vec2(side*294.0,-71.0)*leave;
		return grain(p,mix(GOLD,ICE,s.y),0.29*(1.0-leave)*(0.51+s.w),0.84+1.12*h.z);
	}
	float u = s.x;
	if (j<398) { u = 0.997+0.002*h.y; }
	if (j>=398 && j<459) {
		u = 0.55+0.45*s.x;
		a = PI+PI*s.y;
	}
	float r = pot_radius(u,rise,pinch,touch);
	if (j>=398 && j<459) { r = max(0.0,r-11.0*rise); }
	float groove = 0.5+0.5*sin(193.0*u+0.11*a);
	r += groove*1.94;
	vec2 p = wall(u,r,a,height)+scatter(h)*0.91;
	float light = 0.23+0.31*sq(groove)+0.64*bell((cos(a)+0.211)*7.1)+0.51*bell(sin(a)*6.0);
	float shade = 0.74+0.26*sin(a);
	if (sin(a)<0.0 && u<0.95) { shade *= 0.24; }
	if (j<398) { light *= 1.16*rise; }
	if (j>=398 && j<459 && u<0.86) { return hidden(); }
	float lotus = 0.42+0.154*pow(abs(sin(6.0*(a-0.34*u))),0.67);
	float etch = max(bell((u-lotus)*119.0),bell((u-lotus+0.137)*141.0));
	etch = max(etch,bell((u-0.68)*103.0)+bell((u-0.24)*94.0));
	vec3 col = mix(BRASS,IVORY,0.14+0.41*groove);
	vec3 fired = mix(LAPIS,JADE,0.56+0.31*sin(11.0*u+0.5)+0.28*groove);
	float glaze_front = smoothstep(0.0,0.27,glaze*1.34+u-1.0);
	col = mix(col,mix(fired,IVORY,sat(etch*1.87)),glaze_front);
	if (j<398) { col = IVORY; }
	return grain(p,col,light*shade*(1.0+1.59*etch*glaze_front)*(0.47+h.x),0.83+1.19*s.w);
}

Grain sample_grain(int i, int j, vec4 s, vec4 h) {
	if (act==0) { return glass(j,s,h); }
	return clay(j,s,h);
}
#include "Light.gdshaderinc"
