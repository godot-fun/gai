// A bone is a tapered volume. The cosine sample weights the lit contours
// more than the middle, without a second pass for outlines.
Grain bone(vec2 a, vec2 b, vec4 profile, vec3 color, vec3 edge, float curve, vec4 s, vec4 h) {
	float t = s.x*3.0;
	int j = min(2,int(t));
	float radius = mix(profile[j],profile[j+1],fract(t));
	vec2 axis = normalize(b-a+vec2(0.00001));
	float angle = cos(s.y*TAU);
	float inflate = act == DRIFT ? 1.40 : 1.0;
	float offset = (radius*inflate*(0.78+0.22*sqrt(s.z))*angle + 0.74*(h.y-0.5)) + curve*sin(PI*s.x);
	vec2 p = mix(a,b,s.x)+normal_of(axis)*offset;
	float power = (0.10+0.35*h.z*h.z)*(0.73+0.55*abs(angle));
	vec3 pigment = abs(angle)>0.93 || h.w>0.91 ? edge : color;
	if (act == PUPPET) {
		pigment = abs(angle)>0.8 ? IVORY : mix(BRASS,GOLD,h.y);
	} else if (act == SWORD) {
		pigment = mix(pigment,LAPIS,0.32);
	}
	return grain(p,pigment,power,0.65+0.84*s.w);
}

Grain leg(int index, int j, vec4 s, vec4 h) {
	vec2 knee = pose[2+index].xy;
	vec2 ankle = pose[2+index].zw;
	vec2 toe = index == 0 ? pose[4].xy : pose[4].zw;
	if (act == PUPPET && j<16) {
		return pearl(knee,vec2(11.5),JADE,s,0.90);
	}
	if (j<40) {
		return bone(pose[0].xy,knee,vec4(15.0,16.0,11.8,7.7),AZURE,ICE,-1.0,s,h);
	}
	if (j<66) {
		return bone(knee,ankle,vec4(7.7,9.0,5.3,4.1),JADE,IVORY,1.0,s,h);
	}
	if (j<75) {
		return bone(ankle,toe,vec4(4.5,5.8,4.1,1.6),GOLD,IVORY,-1.0,s,h);
	}
	vec2 axis = normalize(knee-ankle);
	vec2 p = mix(ankle,knee,s.x*0.21)+normal_of(axis)*sin(18.0*s.x)*5.3;
	return grain(p,GOLD,0.53,1.05);
}

Grain arm(int index, int j, vec4 s, vec4 h) {
	vec2 root = pose[0].zw + (index == 0 ? vec2(-12.0,0.0) : vec2(13.0,1.0));
	vec2 elbow = pose[5+index].xy;
	vec2 wrist = pose[5+index].zw;
	vec2 palm = index == 0 ? pose[7].xy : pose[7].zw;
	if (act == PUPPET && j<8) {
		return pearl(elbow,vec2(7.0),ICE,s,1.0);
	}
	if (j<21) {
		return bone(root,elbow,vec4(9.5,9.9,7.5,5.2),JADE,ICE,1.0,s,h);
	}
	if (j<34) {
		return bone(elbow,wrist,vec4(5.5,6.8,5.3,3.4),act==DRIFT ? AZURE : IVORY,PEARL,0.8,s,h);
	}
	if (j<38) {
		return bone(wrist,palm,vec4(3.7,4.6,4.4,4.0),IVORY,GOLD,0.0,s,h);
	}
	vec2 axis = normalize(palm-wrist);
	float finger = floor(h.y*4.0)-1.5;
	vec2 base = palm + normal_of(axis)*finger*1.83;
	vec2 end = base + spin(axis,finger*0.162)*(13.4-abs(finger));
	return bone(base,end,vec4(1.0,0.85,0.65,0.38),GOLD,PEARL,0.18,s,h);
}

Grain portrait(int j, vec4 s, vec4 h) {
	vec2 neck = pose[1].xy;
	float tilt = pose[1].z;
	if (act == DRIFT) {
		vec2 helmet = neck+spin(vec2(0.0,-25.0),tilt);
		if (j<46) {
			return pearl(helmet,vec2(37.0,39.0),ICE,s,0.57);
		}
		return pearl(helmet+spin(vec2(8.0,-1.0),tilt),vec2(28.0,23.0),GOLD,s,0.91);
	}
	if (j<39) {
		// Profile from forehead to chin, with a small gap for the eye.
		const float FRONT[10] = {0.0,11.0,17.0,20.0,19.0,23.0,19.0,19.0,16.0,9.0};
		const float BACK[10] = {0.0,-3.0,-7.0,-13.0,-16.0,-18.0,-17.0,-15.0,-13.0,-9.0};
		float v = 9.0*s.y;
		int k = min(int(v),8);
		float x = mix(mix(BACK[k],BACK[k+1],fract(v)),mix(FRONT[k],FRONT[k+1],fract(v)),s.x);
		float y = -43.0+41.0*s.y;
		bool hair = y < -32.0 || x < -10.0-0.54*y+1.5*sin(8.0*s.y);
		float eye = bell((x-14.0)/3.4)*bell((y+23.0)/1.9);
		vec3 skin = s.x>0.87 ? IVORY : GOLD;
		vec3 color = hair ? (s.x<0.08 ? ICE : LAPIS) : skin;
		float power = (hair ? 0.18 : 0.34)*(1.0-0.97*eye)*(0.4+s.w);
		return grain(neck+spin(vec2(x,y),tilt),color,power,0.72+0.64*s.z);
	}
	vec2 bun = neck+spin(vec2(-13.0,-42.0),tilt);
	if (j<50) {
		vec2 p = bun+polar(s.x*TAU)*vec2(11.0,10.4)*(j<45 ? sqrt(s.z) : 1.0);
		return grain(p,j<45 ? LAPIS : IVORY,j<45 ? 0.23 : 0.44,0.74+0.66*s.w);
	}
	if (j<54) {
		return filament(bun+spin(vec2(-18.0,-5.0),tilt),bun+spin(vec2(16.0,7.0),tilt),2.1,GOLD,0.53,s);
	}
	vec2 ear = neck+spin(vec2(-4.0,-16.0),tilt);
	return filament(ear,ear+vec2(-4.0+3.8*sin(5.6*seconds),15.0),1.35,IVORY,0.56,s);
}

Grain jacket(int j, vec4 s, vec4 h) {
	vec2 hip = pose[0].xy;
	vec2 shoulder = pose[0].zw;
	vec2 belt = mix(hip,shoulder,0.21);
	if (j<72) {
		float width = act == DRIFT ? 27.0 : 18.0;
		return bone(hip,shoulder,vec4(width,14.9,18.3,width+1.0),AZURE,ICE,-1.0,s,h);
	}
	if (j<79) {
		return bone(belt-vec2(16.0,-1.0),belt+vec2(16.0,-3.0),vec4(3.1,4.1,4.1,3.2),GOLD,IVORY,2.0,s,h);
	}
	if (j<94) {
		float side = j<87 ? -1.0 : 1.0;
		return bone(shoulder+vec2(side*13.0,0.0),belt-vec2(side*11.0,0.0),vec4(3.0,2.4,1.8,1.4),
			side<0.0 ? GOLD : ICE,IVORY,side*3.0,s,h);
	}
	return bone(shoulder,pose[1].xy+vec2(3.0,-8.0),vec4(10.4,7.7,6.9,9.0),GOLD,IVORY,0.0,s,h);
}

Grain skirt(vec4 s, vec4 h) {
	float air = pose[8].w;
	float t = TAU*pose[9].x;
	float u = s.x;
	float v = s.y;
	float wave = sin(t+5.0*v+u*1.93);
	float fold = cos(v*44.0-sin(u*4.0-t)+0.3*wave);
	float x = (v-0.5)*(38.0+u*(56.0+54.0*air))-(39.0+62.0*air)*sq(u)+10.0*u*sin(3.0*u-t);
	float y = u*(85.0+18.0*sin(4.0*v+1.1)-air*20.0)-sq(u)*19.0*(1.0-v)+sq(u)*(wave*11.0+7.0*fold);
	bool edge = v<0.031 || v>0.967 || u>0.97;
	vec3 col = edge ? GOLD : (fold>0.68 ? ICE : (v>0.53 ? AZURE : LAPIS));
	vec2 p = pose[0].xy+vec2(2.0+x,-12.0+y)+scatter(h);
	return grain(p,col,(0.03+0.16*h.w+0.07*fold*fold+0.19*float(edge))*(1.0-0.47*u),0.79+0.84*s.z);
}

// Lag increases towards the free end. Interleaved highlights turn over
// with the silk surface, travelling independently of the knots at its roots.
Grain train(bool top, vec4 s, vec4 h) {
	float t = pose[9].x*TAU;
	vec2 root = top ? pose[5].zw : pose[0].xy-vec2(7.0,12.0);
	float lean = top ? pose[1].w/20.0 : 0.0;
	float len = top ? 389.0 : 326.0;
	float lift = top ? 14.0*pose[8].w : -89.0*pose[8].w-22.0;
	if (act == SWORD || act == BOW) {
		root = top ? pose[1].xy : root;
		len *= top ? 0.85 : 0.70;
		lift += top ? -14.0 : 19.0;
	}
	float u = s.x;
	float v = sqrt(u);
	float sway = sin(8.8*u-2.0*t);
	float a = (top ? 37.0 : 53.0)*v;
	float x = -u*len + v*19.0*sin(5.0*u-t) + sin(u*PI)*lean*12.0;
	float y = (top ? -36.0 : 2.0)*u + (top ? 23.0 : 115.0)*sin(PI*u) + a*sway + v*17.0*sin(15.0*u-t+0.5)+lift*u;
	float width = (top ? 26.0 : 42.0)*pow(max(0.002,sin(pow(u,1.4)*PI)),0.62)+3.1;
	float fold = cos(1.3*TAU*u+t+(top ? 0.0 : 1.8));
	float line = sq(sq(0.5+0.5*cos(16.0*u-t*2.0)));
	float cross_section = (floor(s.y*37.0)+0.34*h.x)/18.0-1.0;
	float d = cross_section*width;
	x += 0.49*d*sin(7.0*u+t);
	y += d*(0.48+0.52*fold) + 0.11*width*sin(6.5*cross_section+u*8.0-t);
	float shine = 0.48+0.48*abs(fold)+0.41*line;
	bool edge = abs(cross_section)>0.93;
	vec3 color = top ? (cross_section<0.27 ? SCARLET : ROSE) : (cross_section<0.06 ? LAPIS : JADE);
	if (edge) { color = top ? IVORY : ICE; }
	float lum = (0.016+0.17*sq(s.z)+0.087*line+0.14*float(edge))*shine*(0.6+0.4*abs(cross_section));
	vec2 noise = scatter(h) * (h.z<0.13 ? 3.0+u*13.0 : 0.84);
	return grain(root+vec2(x,y)+noise,color,lum*(1.0-smoothstep(0.71,1.0,u)),0.72+0.88*s.w);
}
