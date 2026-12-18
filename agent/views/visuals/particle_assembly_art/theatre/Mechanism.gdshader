shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "Dust.gdshaderinc"
uniform bool linked;

// Signed distance to an inset with milled corners. The stock left behind
// by the travelling cutter is the final case, including the open keyway.
float inset(vec2 p, vec2 box, float r) {
	vec2 d = abs(p)-box+r;
	return min(max(d.x,d.y),0.0)+length(max(d,vec2(0.0)))-r;
}

float tooth(float local_x) {
	float peak = clamp(round((local_x-181.0)/49.0),0.0,4.0);
	float height = 13.0+26.0*(0.5+0.5*cos(peak*2.64));
	return height*(1.0-smoothstep(8.0,24.5,abs(local_x-181.0-peak*49.0)));
}

Grain stock(int j, vec4 s, vec4 h) {
	vec2 p = vec2(656.0,400.0)+(s.xy-0.5)*vec2(468.0,298.0);
	float x = 408.0+502.0*smoothstep(0.14,1.65,seconds);
	float cut_at = (p.x-408.0)/502.0;
	float travel = (x-p.x)/502.0;
	float progress = smoothstep(-0.001,0.011,travel);
	float outline = inset(p-vec2(656.0,400.0),vec2(223.0,137.0),31.0);
	float opening = inset(p-vec2(651.0,393.0),vec2(169.0,96.0),16.0);
	if (abs(p.y-447.0)<30.0 && p.x<657.0) { opening = -18.0; }
	bool offcut = outline>0.0 || opening<0.0;
	float bevel = bell(outline/3.4)+bell(opening/3.1);
	float level = 0.15+0.37*bell((s.y-0.15-0.27*s.x)/0.081)+0.095*sin(1.3*p.y);
	float light = level + (0.21+bevel*1.13)*progress;
	float sweep = bell((x-p.x)*0.21)*(1.0-smoothstep(1.48,1.66,seconds));
	float age = max(0.0,seconds-0.14-1.51*cut_at);
	vec3 color = mix(GOLD,IVORY,0.67*bevel*progress);
	if (offcut && progress>0.0) {
		float time = max(0.0,travel)*1.39+max(0.0,seconds-1.65);
		p += vec2((s.z-0.63)*273.0*time,(time*527.0-157.0*h.x)*time);
		light *= 1.0-smoothstep(0.04,0.34,time);
		color = mix(color,SCARLET,progress);
	} else if (j<86) {
		p += vec2(24.0,-15.0)*h.x;
		color = mix(BRASS,AZURE,0.43);
		light *= 0.54;
	}
	light += 1.08*sweep;
	if (j<33 && seconds>0.14 && seconds<1.97) {
		float dt = sat(age)*0.5;
		p = vec2(x,251.0+298.0*s.y)+vec2(-97.0*h.z,145.0*(h.y-0.5))*dt;
		color = mix(PEARL,JADE,h.z);
		light = 0.62*(1.0-smoothstep(1.53,1.85,seconds));
	}
	return grain(p,color,light*(0.41+h.z),0.83+1.61*s.w);
}

Grain shackle(vec4 s, vec4 h) {
	float seat = smoothstep(1.07,2.51,seconds);
	float open = smoothstep(5.07,5.89,seconds);
	float phase = s.x;
	float half_span = 131.0;
	float rise = 82.0;
	float angle = s.y*TAU;
	float span = half_span+cos(angle)*27.0;
	vec2 p;
	if (phase<0.22) {
		p = vec2(-span,rise*(1.0-phase/0.22));
	} else if (phase<0.78) {
		p = span*polar(PI+PI*(phase-0.22)/0.56);
	} else {
		p = vec2(span,rise*(phase-0.78)/0.22);
	}
	p.y += 7.0*sin(angle);
	p = vec2(656.0,207.0)+p;
	p.y -= 238.0*(1.0-seat) + 26.0*open;
	p = vec2(787.0,269.0)+spin(p-vec2(787.0,269.0),open*0.39);
	float gloss = 0.21+0.54*bell((cos(angle)+0.69)*7.0)+0.35*bell(sin(angle)*6.0);
	float flare = bell((phase-fract(0.37*seconds))*13.0);
	return grain(p,mix(AZURE,ICE,gloss),gloss*(0.56+h.x+0.63*flare)*seat,0.79+1.16*s.z);
}

Grain tumblers(int j, float key_x, vec4 s, vec4 h) {
	float id = float(j%5);
	float delay = 1.56+0.23*id;
	float fit = smoothstep(delay,delay+0.58,seconds);
	float click = max(0.0,seconds-4.96);
	float x = 537.0+id*49.0;
	float tooth_at_pin = tooth(x-key_x)*smoothstep(-8.0,5.0,422.0-(x-key_x));
	float target = tooth(x-356.0);
	float vibration = 5.0*sin(click*37.0-id*0.83)*exp(-click*7.0)*smoothstep(0.0,0.082,click);
	float gap = target-tooth_at_pin;
	float joint = 372.0+gap+vibration;
	float base = 439.0-tooth_at_pin+vibration;
	float lift = 391.0*(1.0-fit);
	float z = cos(TAU*s.y);
	vec3 color = mix(AZURE,ICE,0.34+0.57*bell(z*4.0));
	vec2 p;
	if (j<98) {
		p = vec2(x+z*13.0,mix(joint,base,s.x)+3.4*sin(TAU*s.y));
		if (s.x<0.06 || s.x>0.94) { color = IVORY; }
	} else if (j<157) {
		p = vec2(x+z*13.0,joint-4.0-31.0*s.x+3.4*sin(TAU*s.y));
		color = mix(GOLD,IVORY,0.37+0.51*z);
	} else {
		float coil = 5.0*TAU*s.x;
		p = vec2(x+14.0*cos(coil),mix(304.0,joint-35.0,s.x)+3.5*sin(coil));
		color = s.y<0.38 ? AZURE : ICE;
	}
	p.y -= lift;
	float light = (0.24+0.23*abs(z)+0.32*bell((z+0.56)*6.0))*smoothstep(0.0,0.26,fit);
	return grain(p+scatter(h)*0.79,color,light,0.71+1.05*s.z);
}

Grain key(int j, float x, vec4 s, vec4 h) {
	float turn = smoothstep(4.89,5.35,seconds);
	float open = smoothstep(5.07,5.89,seconds);
	float radius = 69.0+13.0*cos(s.y*TAU);
	vec2 p;
	vec3 color = GOLD;
	float shine = 0.35+0.46*bell((s.y-0.37)*9.0);
	if (j<78) {
		if (linked && seconds>=5.51) { return hidden(); }
		p = vec2(-60.0,0.0)+polar(s.x*TAU)*radius;
		p.y *= 1.0-turn*0.54;
		if (cos(s.y*TAU)<-0.82) { color = IVORY; }
	} else {
		float u = 420.0*s.x;
		float lift = tooth(u);
		float top = -13.0-lift*(1.0-open*0.43);
		p = vec2(u,mix(top,15.0,s.y));
		if (s.y<0.12 || s.y>0.89) { color = IVORY; }
		if (s.y>0.67 && s.y<0.77) { color = BRASS; }
	}
	float arrive = smoothstep(2.64,3.43,seconds);
	vec2 pos = vec2(x,451.0)+p;
	if (linked) {
		// Pick up the 36 degree key from the orthographic question reveal.
		// Let it swing clear while the blank is cut, then meet the first pin.
		float clear = smoothstep(0.51,1.83,seconds);
		float insert = smoothstep(2.54,4.33,seconds);
		vec2 center = mix(vec2(451.0,182.0),vec2(161.0,485.0),clear);
		center = mix(center,vec2(x-60.0,451.0),insert);
		float angle = mix(mix(0.62832,-1.38,clear),0.0,insert);
		float scale = mix(mix(1.29,0.84,clear),1.0,insert);
		vec2 profile = p+vec2(60.0,0.0);
		float roll = PI*smoothstep(1.57,2.18,seconds);
		profile.y = -profile.y*cos(roll) + (h.x-0.5)*11.0*sin(roll);
		pos = center+spin(profile,angle)*scale;
		color = mix(j<78 ? AZURE : JADE,color,smoothstep(0.51,2.69,seconds));
		arrive = 1.0;
	}
	return grain(pos+scatter(h)*0.46,color,shine*arrive,0.76+1.18*s.z);
}

Grain lock(int j, vec4 s, vec4 h) {
	float key_x = 356.0-371.0*(1.0-smoothstep(2.87,4.97,seconds));
	if (j<345) { return stock(j,s,h); }
	if (j<509) { return shackle(s,h); }
	if (j<732) { return tumblers(j-509,key_x,s,h); }
	if (j<918) { return key(j-732,key_x,s,h); }
	if (j<965) {
		float seat = smoothstep(1.28,2.09,seconds);
		float y = s.y>0.5 ? 486.0 : 372.0;
		vec2 p = vec2(472.0-549.0*(1.0-seat)+351.0*s.x,y+2.6*scatter(h).x);
		float click = smoothstep(4.88,5.04,seconds)*(1.0-smoothstep(5.04,5.62,seconds));
		return grain(p,mix(ICE,IVORY,click),seat*(0.24+0.12*s.z+0.71*click),0.68+0.93*s.w);
	}
	float age = max(0.0,seconds-5.05-0.13*h.w);
	vec2 p = vec2(541.0+215.0*s.x,373.0)+scatter(h)*vec2(49.0,169.0)*age;
	p.y += age*(age*194.0-131.0);
	return grain(p,IVORY,0.59*smoothstep(0.0,0.12,age)*(1.0-smoothstep(0.34,1.05,age)),0.71+s.w);
}

#include "Escapement.gdshaderinc"
Grain sample_grain(int i, int j, vec4 s, vec4 h) {
	if (act==0) {
		Grain part = lock(j,s,h);
		part.pos.y += 49.0;
		if (linked && (j<732 || j>=918)) { part.power *= smoothstep(0.49,1.36,seconds); }
		return part;
	}
	return escapement(i,j,s,h);
}
#include "Light.gdshaderinc"
