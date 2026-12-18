shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "Dust.gdshaderinc"

// An open, sewn book. Lift the fore edge first, then let the crease roll
// towards the spine. The ornament shares the exact same curved surface.
vec2 sheet(float u, float v, float page) {
	float delay = max(page,0.0)*0.34;
	float turning = smoothstep(delay,delay+1.21,seconds+0.24-0.22*(1.0-u));
	if (page<0.0) { turning = page==-1.0 ? 1.0 : 0.0; }
	float curl = sin(PI*turning);
	float a = PI*turning - 0.51*curl*(1.0-u) + (v-0.5)*0.31*curl;
	float extent = 363.0*u*(0.91+0.17*v);
	float x = extent*cos(a);
	float z = extent*sin(a)+sin(PI*u)*(84.0+57.0*curl);
	float y = 183.0+350.0*v + (v-0.51)*31.0*u - x*0.092 - 0.392*z;
	return vec2(600.0+x+(v-0.5)*68.0+0.077*z,y);
}

Grain paper(int j, vec4 s, vec4 h) {
	float id = j<343 ? (j%2==0 ? -1.0 : -2.0) : float(j%4);
	float u = s.x;
	float v = s.y;
	bool bound = id<0.0;
	float delay = max(id,0.0)*0.34;
	float turn = smoothstep(delay,delay+1.39,seconds+0.16);
	float air = bound ? 0.0 : sin(PI*turn);
	float depth = bound ? 41.0*sq(h.w) : 1.38*(4.0-id);
	float brightness = 0.088+0.19*air;
	vec3 tint = bound ? LAPIS : mix(JADE,ICE,h.x);
	if (s.z<0.33) {
		if (h.z<0.37) {
			u = 1.0-0.008*h.y;
		} else {
			v = (h.w>0.5 ? 0.0 : 1.0)+0.008*(s.w-0.5);
		}
		tint = bound ? mix(GOLD,SCARLET,s.w) : mix(IVORY,ICE,h.y);
		brightness = 0.29+0.38*air;
		if (bound && h.x<0.32) {
			depth = 43.0;
			tint = IVORY;
			brightness = 0.71;
		}
	} else if (s.z<0.77 && (!bound || h.x<0.45)) {
		float line = floor(s.y*15.0);
		float width = mod(line,5.0)==4.0 ? 0.43 : 0.72;
		u = 0.12+s.x*width + 0.045*float(mod(line,5.0)==0.0);
		v = 0.15+0.049*line+0.009*s.w;
		if (u<0.61 && line<7.0) { return hidden(); }
		if (fract(s.x*13.0+line*0.36)<0.15) { return hidden(); }
		tint = line==0.0 ? IVORY : mix(ICE,AZURE,h.z);
		brightness = bound ? 0.18 : 0.24+0.27*air;
		if (bound) { depth = 0.0; }
	} else if (bound) {
		tint = u<0.064 ? GOLD : LAPIS;
	}
	vec2 p = sheet(u,v,id)+vec2(-0.17,1.0)*depth*u;
	p += scatter(h)*vec2(1.0,0.68);
	return grain(p,tint,(0.44+s.w)*brightness,0.73+0.97*s.w);
}

// Opposite gilded frontispieces, a sun and a crescent with tiny stars.
Grain illumination(int j, vec4 s, vec4 h) {
	float page = j%2==0 ? -1.0 : -2.0;
	float a = TAU*s.x;
	vec2 local;
	vec3 col = page==-1.0 ? IVORY : ICE;
	float shine = 0.39;
	if (j<76) {
		float radius = 0.119+0.031*floor(1.99*s.y)+0.014*cos(12.0*a);
		local = polar(a)*radius;
		col = s.y>0.5 ? GOLD : JADE;
	} else {
		local = 0.099*sqrt(s.y)*polar(a);
		if (page==-2.0 && length(local-vec2(0.047,-0.027))<0.088) { return hidden(); }
		shine = 0.19+0.36*h.z;
	}
	vec2 p = sheet(0.39+local.x,0.289+local.y,page);
	return grain(p+scatter(h)*0.98,col,shine,0.81+0.95*s.w);
}

vec2 unbind(float u) {
	vec2 p = sheet(0.0,u,-1.0);
	p.x += 7.1*sin(22.0*PI*u);
	p.y -= 3.0*cos(22.0*PI*u);
	float local = smoothstep(1.25+(1.0-u)*0.76,2.98+(1.0-u)*0.76,seconds);
	vec2 end = vec2(1224.0*u-12.0,531.0);
	float sag = sin(PI*local);
	vec2 line = mix(p,end,local);
	line.y -= (241.0+93.0*sin(7.0*u+4.0*local))*sag;
	line.x += (139.0*sin(6.0*u-3.0*local)-44.0)*sag;
	return line;
}

Grain sample_grain(int i, int j, vec4 s, vec4 h) {
	if (j<817) {
		if (seconds>3.21) { return hidden(); }
		Grain page;
		if (j<663) { page = paper(j,s,h); }
		else { page = illumination(j-663,s,h); }
		float shed = smoothstep(1.52+h.x*0.94,3.19,seconds);
		page.pos += vec2((h.y-0.5)*453.0,377.0*sq(shed)-81.0*h.w)*shed;
		page.power *= (1.0-shed)*(1.0-0.5*smoothstep(1.53,2.54,seconds));
		return page;
	}
	float tip = 1.0-smoothstep(1.31,3.91,seconds);
	if (i==999) { return spark(unbind(tip),IVORY,1.43,4.37); }
	float u = s.x;
	float near = bell((u-tip)*35.0);
	float dust = sin(PI*tip);
	vec2 offset = scatter(h)*(s.z<0.81 ? 1.24 : 4.0+89.0*dust);
	vec3 tint = mix(GOLD,ICE,smoothstep(2.83,3.97,seconds));
	float glow = 0.13+near*0.74;
	return grain(unbind(u)+offset,tint,glow*(0.31+h.w),0.67+1.37*s.w);
}
#include "Light.gdshaderinc"
