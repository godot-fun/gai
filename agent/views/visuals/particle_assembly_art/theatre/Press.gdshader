shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "Dust.gdshaderinc"

vec2 block(vec2 extent, vec4 s) {
	vec2 p = (s.xy*2.0-1.0)*extent;
	if (s.z<0.5) { p.x = sign(p.x)*extent.x; }
	else { p.y = sign(p.y)*extent.y; }
	return p;
}

// A single continuous tool path. Finished grooves stay where the cutter
// went; only the ejected chips move with the tangent and gravity.
vec2 cut_at(float u) {
	float a = TAU*(1.0-sat(u))*9.0;
	float r = 157.0+81.0*cos(16.0*a/9.0);
	vec2 p = polar(a)*r + polar(-a*7.0/9.0)*39.0;
	float phase = -0.27;
	return vec2(600.0,384.0)+spin(p,phase)*vec2(1.19,0.81);
}

Grain engraving(int i, int j, vec4 s, vec4 h) {
	float progress = smoothstep(0.22,4.57,seconds);
	vec2 head = cut_at(progress);
	float cut = smoothstep(0.0,0.34,seconds)*(1.0-smoothstep(4.52,4.95,seconds));
	if (j<258) {
		vec2 q = block(vec2(377.0,249.0),s);
		if (j<125) { q = (s.xy-0.5)*vec2(754.0,498.0); }
		vec2 p = q + vec2(-0.21*q.y,0.0);
		if (j>228) { p += h.y*vec2(-2.0,21.0); }
		float reflection = bell((p.x-head.x)*0.011)*bell((p.y-head.y)*0.013)*cut;
		vec3 col = j<125 ? LAPIS : (j>228 ? AZURE : GOLD);
		return grain(vec2(600.0,384.0)+p+scatter(h),col,(0.18+0.19*s.z+0.41*reflection)*(j<125 ? 0.33 : 1.0),0.78+1.01*s.w);
	}
	if (j<660) {
		float u = s.x;
		if (u>progress) { return hidden(); }
		vec2 p = cut_at(u);
		vec2 tangent = normalize(cut_at(u+0.0001)-p+vec2(0.00001));
		float bright = bell((progress-u)*34.0);
		float etch = 0.41+0.59*sq(s.y);
		vec3 color = mix(mix(JADE,AZURE,smoothstep(0.0,237.0,length(p-vec2(600.0,384.0)))),IVORY,0.78*bright);
		if (j>587) {
			p += 4.9*normal_of(tangent);
			color = GOLD;
		}
		float shine = smoothstep(4.43,5.54,seconds);
		float heat = bell((length(p-vec2(600.0,384.0))-303.0*shine)/44.0);
		return grain(p+scatter(h)*1.07,color,(0.32+0.73*bright+0.71*heat)*etch,0.78+1.41*s.w);
	}
	vec2 bit = head + vec2(0.0,-129.0-214.0*(1.0-cut));
	if (j<815) {
		float r = mix(14.0,42.0,smoothstep(0.0,0.39,s.x));
		if (s.x>0.63) { r *= 0.71; }
		float angle = s.y*TAU;
		vec2 p = bit+vec2(r*cos(angle),-s.x*163.0+0.24*r*sin(angle));
		float stripe = step(0.81,cos(s.x*71.0));
		float light = 0.37+0.46*bell((cos(angle)+0.5)*6.0);
		return grain(p,stripe>0.5 ? GOLD : AZURE,light*cut,0.72+s.z);
	}
	if (j<863) {
		if (i==832) { return spark(head,IVORY,cut*2.0,7.8); }
		return filament(bit,head,4.2,JADE,0.58*cut,s);
	}
	float age = fract(s.y+seconds*(1.36+0.44*h.z));
	float path = max(0.0,progress-0.029*age);
	vec2 source = cut_at(path);
	vec2 v = polar(PI+PI*s.x)*(53.0+173.0*h.z);
	vec2 p = source+v*age+vec2(0.0,152.0*sq(age));
	return grain(p,mix(IVORY,BRASS,age),cut*sq(1.0-age)*(0.28+s.w),0.62+1.27*h.y);
}

// Original strokes for 日 月 山 川, specified in the local face of a die.
// Mirror once for the raised type. A second reversal transfers the impression.
vec2 stroke(int die, float select_stroke, float u) {
	if (die==0) {
		if (select_stroke<0.46) { return vec2(select_stroke<0.23 ? -46.0 : 46.0,122.0*u-61.0); }
		float row = floor((select_stroke-0.46)*5.5555);
		return vec2(92.0*u-46.0,(row-1.0)*57.0);
	}
	if (die==1) {
		if (select_stroke<0.22) { return vec2(-38.0-22.0*pow(u,4.0),127.0*u-60.0); }
		if (select_stroke<0.43) { return vec2(46.0,127.0*u-60.0); }
		if (select_stroke<0.5) { return vec2(46.0-27.0*u,65.0-12.0*u); }
		float row = floor((select_stroke-0.5)*6.0);
		return vec2(84.0*u-38.0,row*39.0-57.0);
	}
	if (die==2) {
		if (select_stroke<0.31) { return vec2(0.0,117.0*u-67.0); }
		if (select_stroke<0.69) { return vec2(select_stroke<0.5 ? -56.0 : 56.0,85.0*u-23.0); }
		return vec2(112.0*u-56.0,50.0);
	}
	if (select_stroke<0.35) { return vec2(-45.0-21.0*pow(u,3.0),126.0*u-60.0); }
	if (select_stroke<0.65) { return vec2(0.0,102.0*u-55.0); }
	return vec2(53.0,134.0*u-67.0);
}

Grain letterpress(int j, vec4 s, vec4 h) {
	int die = j%4;
	float id = float(die);
	float age = seconds-0.39*id;
	float align = smoothstep(0.0,1.18,age);
	float seat = smoothstep(2.48,3.26,seconds);
	float retreat = smoothstep(3.44,4.73,seconds);
	float turn = smoothstep(2.23,3.04,seconds);
	float contact = smoothstep(3.14,3.29,seconds);
	float lift = 117.0*(1.0-retreat);
	vec2 paper = vec2(600.0,358.0+lift);
	vec2 offset = vec2((id-1.5)*189.0,0.0);
	vec2 home = vec2(600.0,178.0) + offset;
	vec2 stack = vec2(176.0+277.0*float((die+1)%4),102.0+47.0*float((die*3)%5));
	vec2 p = stroke(die,s.x,s.y) + scatter(h)*vec2(3.17,2.61);
	if (j<476) {
		vec2 center = mix(stack,home,align);
		center.y -= 94.0*sin(PI*align);
		center.y += 287.0*seat-656.0*retreat;
		vec2 q = p;
		float k = 1.0-2.0*turn;
		q.x *= -1.0;
		q.y *= k;
		vec3 tint = mix(IVORY,SCARLET,smoothstep(1.1,2.39,seconds));
		float shine = 0.71*(1.0-smoothstep(0.14,0.51,turn));
		if (j>213) {
			vec2 box = block(vec2(81.0,92.0),s);
			q = vec2(box.x,box.y*abs(k));
			if (j>367) {
				q.y += 39.0*h.z;
				q.x += 11.0*h.z;
			}
			tint = j>367 ? BRASS : GOLD;
			shine = 0.49;
		}
		float tilt = (1.0-align)*0.37*sin(id*2.7+3.0);
		return grain(center+spin(q,tilt),tint,shine*(0.34+s.w),0.83+1.17*s.z);
	}
	if (j<819) {
		vec2 q = p;
		vec3 col = s.w<0.14 ? GOLD : SCARLET;
		if (j>735) {
			q = block(vec2(79.0,91.0),s)+scatter(h)*1.29;
			col = ROSE;
		}
		float fleck = 0.72+0.28*cos(q.x*0.53+q.y*1.11);
		float absorb = smoothstep(3.24,3.79,seconds);
		return grain(paper+offset+q+1.24*scatter(h)*absorb,col,0.86*contact*fleck,1.17+1.28*s.z);
	}
	if (j<952) {
		vec2 q = block(vec2(439.0,136.0),s);
		if (j<887) { q = vec2(878.0,272.0)*(s.xy-0.5); }
		return grain(paper+q+scatter(h)*2.1,IVORY,j<887 ? 0.073 : 0.39,0.91+1.23*s.z);
	}
	float dt = max(0.0,seconds-3.18);
	vec2 ink = offset+p+scatter(h)*161.0*dt;
	ink.y += dt*(dt*129.0-241.0*s.z);
	return grain(paper+ink,SCARLET,contact*(1.0-smoothstep(0.41,1.32,dt))*0.57,0.64+1.16*s.w);
}

Grain sample_grain(int i, int j, vec4 s, vec4 h) {
	if (act==0) { return engraving(i,j,s,h); }
	return letterpress(j,s,h);
}
#include "Light.gdshaderinc"
