// Three meshing wheels share a pitch. The minute arbor turns the next
// wheel in reverse at the ratio of their actual tooth counts.
vec2 project_dial(vec2 p, float z) {
	float angle = 0.56*(1.0-smoothstep(2.7,5.7,seconds));
	vec2 face = spin(p,-0.27+0.16*sin(0.64*seconds));
	return vec2(600.0,363.0)+vec2(face.x+z*0.43, face.y*cos(angle)-z*sin(angle+0.45));
}

Grain wheel(int id, vec4 s, vec4 h) {
	float start = 0.22+0.63*float(id);
	float fit = smoothstep(start,start+1.43,seconds);
	float t = max(0.0,seconds-3.48);
	float running = t-0.21*(1.0-exp(-4.7*t));
	float teeth = id==0 ? 30.0 : (id==1 ? 18.0 : 12.0);
	float radius = teeth*3.33;
	float phase = id==0 ? 0.0 : PI;
	float theta = (id==0 ? 1.0 : -1.0)*running*0.78*30.0/teeth+phase/teeth;
	float a = TAU*s.x;
	float tooth_edge = smoothstep(-0.68,0.44,cos(a*teeth));
	vec2 center = id==0 ? vec2(-33.0,18.0) : (id==1 ? vec2(126.8,18.0) : vec2(-33.0,-121.86));
	float dist = radius+(tooth_edge-0.5)*14.0;
	float r = dist;
	vec3 col = id==0 ? GOLD : (id==1 ? JADE : BRASS);
	float lum = 0.31;
	if (s.z<0.34) {
		r -= s.y*11.5;
	} else if (s.z<0.50) {
		r = radius*0.79+s.y*3.8;
		col = mix(col,IVORY,0.76);
	} else if (s.z<0.72) {
		r = mix(0.19,0.83,s.y)*radius;
		a = floor(s.x*6.0)*TAU/6.0+0.05*scatter(h).y+0.21*s.y;
	} else if (s.z<0.86) {
		r = radius*0.19+4.0*s.y;
		col = IVORY;
	} else {
		r = 7.7+4.1*s.y;
		col = s.z>0.956 ? ROSE : AZURE;
	}
	float z = 12.0+(1.0-fit)*(318.0+47.0*float(id));
	if (linked && id==0) {
		z = 12.0*fit;
		theta += 1.8*(1.0-fit);
	}
	vec2 p = center + polar(a+theta)*r;
	if (linked && id==0) {
		p = mix(vec2(-33.0,18.0),p,0.16+0.84*fit);
		lum *= smoothstep(0.27,0.83,seconds);
	} else {
		p.x += (float(id)-0.95)*(1.0-fit)*329.0;
	}
	float edge = 0.58+0.46*sq(cos(a+theta-0.5));
	if (s.z<0.14) { z += 13.0*s.w; }
	if (s.z<0.036) { col = PEARL; }
	vec2 pos = project_dial(p,z)+scatter(h)*0.81;
	return grain(pos,col,(lum+0.39*h.w)*edge*(0.51+0.49*fit),0.72+1.02*s.w);
}

Grain escapement(int i, int j, vec4 s, vec4 h) {
	if (j<501) { return wheel(j<232 ? 0 : (j<388 ? 1 : 2),s,h); }
	float angle = TAU*s.x;
	if (j<726) {
		float r = j<591 ? 254.0 : (j<653 ? 227.0 : 265.0);
		float z = (j<653 ? 0.0 : -28.0*s.z)-24.0;
		float fade = 0.46+0.54*smoothstep(0.0,0.89,seconds);
		if (j>708) {
			r *= sqrt(h.x);
			fade *= 0.32;
		}
		vec2 pos = project_dial(polar(angle)*r,z) + scatter(h)*(j<591 ? 3.1 : 1.43);
		float shine = 0.21+0.62*bell((cos(angle+seconds*0.71)+0.15)*6.0);
		vec3 col = j<653 ? GOLD : AZURE;
		return grain(pos,col,shine*fade*(0.53+s.y),0.77+1.16*s.w);
	}
	if (j<806) {
		float tick = floor(s.x*60.0);
		angle = tick*TAU/60.0;
		bool hour = mod(tick,5.0)==0.0;
		vec2 pos = polar(angle)*(212.0-(hour ? 22.0 : 8.0)*s.y);
		return grain(project_dial(pos,11.0)+scatter(h)*1.32,hour ? IVORY : JADE,0.49,0.74+s.z);
	}
	if (j<888) {
		float id = floor(s.x*4.0);
		float age = seconds-2.29-0.26*id;
		float fit = smoothstep(0.0,0.67,age);
		float turn = smoothstep(0.61,1.14,age);
		vec2 pos = polar(0.785+id*PI*0.5)*240.0;
		vec2 head = j<865 ? polar(TAU*s.z)*12.1*sqrt(s.y) : polar(0.074+turn*TAU*1.67)*21.0*(s.y-0.5);
		float shine = j<865 ? 0.24 : 0.62;
		return grain(project_dial(pos+head,24.0+253.0*(1.0-fit)),j<865 ? AZURE : PEARL,shine*smoothstep(0.0,0.3,age),0.79+0.74*h.x);
	}
	float set_time = j<942 ? 3.22 : 3.61;
	float fit = smoothstep(set_time,set_time+1.03,seconds);
	float beat = max(0.0,seconds-4.53)*4.0;
	float tick = floor(beat)+smoothstep(0.0,0.28,fract(beat));
	float heading = j<942 ? -2.51+0.017*tick : -1.02+TAU*tick/60.0;
	float length = j<942 ? 155.0 : 213.0;
	vec2 p = polar(heading)*((s.x-0.18)*length);
	p += normal_of(polar(heading))*cos(TAU*s.y)*(j<942 ? 5.3 : 2.6);
	if (j>=981) { p = polar(angle)*15.3*sqrt(s.y); }
	vec2 pos = project_dial(p,32.0+(1.0-fit)*296.0);
	vec3 color = j<942 ? ICE : (j<981 ? SCARLET : IVORY);
	if (i==952) { return spark(pos,IVORY,fit*0.71,3.7); }
	return grain(pos,color,0.49*smoothstep(0.0,0.18,fit),0.69+0.92*s.w);
}
