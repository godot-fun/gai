shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "Dust.gdshaderinc"
#include "Threads.gdshaderinc"
uniform vec4 bounds;
uniform vec4 boxes[8];
uniform vec4 traits[8];
uniform vec4 beads[64];
uniform int card_count;
uniform float quiet;
uniform float seal;
uniform int crossing_index;
uniform vec4 span_ends;
uniform vec4 contact;

Grain border(int i, vec4 s, vec4 h) {
	int index = i%max(1,card_count);
	vec4 box = boxes[index];
	vec4 info = traits[index];
	float r = info.x;
	float side = s.y>0.5 ? 1.0 : -1.0;
	float x = mix(box.x,box.z,s.x);
	float d = min(x-box.x,box.z-x);
	float dy = r-sqrt(max(0.0,r*r-sq(max(0.0,r-d))));
	float wave = info.z*sin(0.084*d-11.0*seconds)*bell(d/174.0);
	float lead = fract(0.21*seconds+float(index)*0.31);
	float fire = bell((s.x-lead)*16.0);
	float y = box.y-2.4+dy+0.65*scatter(h).x-3.7*wave;
	vec3 col = mix(AZURE,IVORY,0.71*fire+0.21);
	float light = 0.079+0.26*fire+0.16*abs(wave);
	if (s.z<0.34) {
		float vertical = min(123.0,box.w-box.y);
		y = box.y+r+s.x*(vertical-r);
		x = (side>0.0 ? box.z+1.0 : box.x-1.0) + scatter(h).x;
		light *= 1.0-smoothstep(0.13,1.0,s.x);
	}
	if (info.y>0.5 && s.z<0.75) {
		float knot = floor(s.x*28.0);
		float strand = floor(s.y*5.0);
		x = side>0.0 ? box.z-1.0-strand*1.85 : box.x+1.0+strand*1.85;
		y = box.y+r+5.0*knot;
		if (y>box.w-r) { return hidden(); }
		float v = abs(strand-2.0)+abs(mod(knot,8.0)-4.0);
		col = v==3.0 ? IVORY : (v<3.0 ? JADE : LAPIS);
		light = 0.23+0.41*fire;
	}
	float margin = smoothstep(0.0,0.24,min(s.x,1.0-s.x));
	light *= (1.0-0.97*margin*quiet)*(0.48+0.52*s.w)*info.w;
	return grain(vec2(x,y),col,light,0.71+0.76*s.z);
}

Grain bridge(int i, vec4 s, vec4 h) {
	int n = i%max(1,card_count-1);
	vec4 above = boxes[n];
	vec4 below = boxes[n+1];
	float gap = below.y-above.w;
	if (n==crossing_index) {
		float t = s.x;
		vec2 a = span_ends.xy;
		vec2 b = span_ends.zw;
		vec2 p = mix(a,b,t);
		p.y = mix(a.y,b.y,1.0-(1.0-t)*sq(1.0-t));
		float k = t<contact.x ? t/max(0.001,contact.x) : (1.0-t)/max(0.001,1.0-contact.x);
		p.y += contact.y*k;
		float glint = contact.z*bell((t-contact.x)*16.0);
		float wave = sin(1.1-t*9.0+seconds*3.1);
		float shine = 0.15+0.24*contact.w+glint+0.19*sq(wave);
		return grain(p+scatter(h)*0.72,mix(ICE,GOLD,glint),shine,0.65+0.55*s.y+glint);
	}
	if (gap<0.0 || gap>290.0) { return hidden(); }
	float side = n%2==0 ? 1.0 : -1.0;
	float x0 = side>0.0 ? above.z-23.0 : above.x+23.0;
	float x1 = side>0.0 ? below.z-118.0 : below.x+118.0;
	vec2 a = vec2(x0,above.w+1.3);
	vec2 b = vec2(x1,below.y-1.8);
	float t = s.x;
	float u = fract(seconds*0.54+float(n)*0.37);
	float bow = 0.38*min(gap,34.0)+7.4*traits[n+1].z;
	vec2 p = mix(a,b,t)+vec2(0.0,bow*sin(PI*t))+scatter(h)*0.72;
	float pulse_here = bell((t-u)/0.052);
	return grain(p,mix(JADE,IVORY,pulse_here),0.14+0.46*pulse_here,0.69+0.38*s.y+0.69*pulse_here);
}

// A small sample of the same record is always present just above the input.
// Its shape contracts while the user is reading, and tightens on completion.
Grain selvedge(int j, int i, vec4 s, vec4 h) {
	float v = s.x;
	float width = min((bounds.z-bounds.x)*0.57,411.0);
	float x = 0.5*(bounds.x+bounds.z)+width*(v-0.5);
	float y = bounds.w-15.0;
	float lift = smoothstep(0.0,1.04,seconds);
	float pull = history[0].x==7.0 ? history[0].y : 0.0;
	float breathing = (0.61+0.39*sin(seconds*3.2))*(history[0].x==1.0 ? 1.0 : 0.37);
	int rows = clamp(row_count,1,7);
	int lane = i%rows;
	vec4 row = history[lane];
	float strand = (float(lane)-0.5*float(rows-1))*(1.0+1.47*(1.0-pull));
	vec3 color = thread_color(row);
	float opacity = smoothstep(-0.03,0.03,row.y-v);
	float wave = sin(6.7*v-3.1*seconds+float(lane)*0.79);
	float shimmer = bell((v-fract(0.36*seconds+0.07*float(lane)))*14.0);
	if (j<845) {
		y += strand+(1.0-pull)*wave*(1.6+breathing*4.0);
		y -= 11.0*(1.0-lift);
		y += 0.7*scatter(h).y;
		if (lane%2==1) { opacity = smoothstep(-0.03,0.03,row.y-1.0+v); }
		if (row.z<0.0) { y -= sin(PI*row.y)*11.0*sin(PI*v); }
	} else if (shuttle_count>0) {
		vec4 shaft = shuttles[i%max(1,shuttle_count)];
		float u = mod(shaft.y,2.0)<1.0 ? shaft.z : 1.0-shaft.z;
		x = 0.5*(bounds.x+bounds.z)+width*(u-0.5)+(v-0.5)*23.0;
		y += 2.6*(shaft.y-0.5*float(rows-1)) + scatter(h).y*1.13;
		if (shaft.w<0.0) { y -= 15.0*sin(PI*u); }
		color = shaft.w<0.0 ? SCARLET : dye(shaft.x);
		shimmer = 1.0;
		opacity = 0.77;
	} else { return hidden(); }
	float reach = smoothstep(0.0,0.21,min(v,1.0-v));
	float ink = (0.092+0.24*shimmer)*opacity*reach*lift;
	return grain(vec2(x,y),color,ink*(1.0-quiet),0.69+0.68*s.y);
}

// Compact finishing sampler. Each diamond belongs to one retained pick,
// in chronological order. An empty centre marks an unfilled row. A repaired
// row has a gold stitch crossing the opening.
Grain signature_band(int i, vec4 s, vec4 h) {
	int count = max(row_count,1);
	float width = min(0.54*(bounds.z-bounds.x),min(498.0,43.0*float(count)));
	float stride = width/float(count);
	float size = min(1.0,min(0.026*(bounds.w-bounds.y),stride*0.46)/16.0);
	float u = s.x;
	float t = u*float(count);
	int id = min(count-1,int(t));
	vec4 row = history[count-1-id];
	float x = 2.0*fract(t)-1.0;
	float y = 0.0;
	float light = 0.42;
	vec3 color = thread_color(row);
	if (s.z<0.19) {
		y = (s.y>0.5 ? 1.0 : -1.0)*(15.6+3.0*s.w);
		color = s.w>0.42 ? IVORY : JADE;
		light = 0.26;
	} else if (s.z<0.59) {
		float ring = (1.0-abs(x))*(s.z<0.4 ? 13.0 : 8.0);
		y = (s.y>0.5 ? 1.0 : -1.0)*ring;
		if (s.z<0.32) { color = GOLD; }
	} else {
		float petal = 0.5+0.5*cos(x*PI*float(2+int(row.w)%4));
		y = (s.y-0.5)*21.0*petal*(1.0-abs(x));
		light = row.y*(0.26+0.33*petal);
		if (row.w>=32.0 && s.y>0.66) { y = x*8.1; color = IVORY; }
	}
	float close = smoothstep(0.0,0.83,seal);
	float mid = 0.5*(bounds.x+bounds.z);
	float fold = smoothstep(0.0,0.28,seal);
	float edge = min(49.0,0.076*(bounds.w-bounds.y));
	vec2 p = vec2(mid+width*(u-0.5),bounds.w-edge+y*size*fold);
	p.y += 6.0*(1.0-close)*sin(10.0*u-6.0*seal)+13.0*(1.0-fold);
	float hot = bell((u-close)*14.0);
	float fade = smoothstep(-0.09,0.032,close-u)*fold;
	return grain(p+scatter(h)*0.53,mix(color,IVORY,hot),fade*light*(0.64+h.x+hot)*(1.0-quiet),0.81+0.88*h.y);
}

Grain sample_grain(int i, int j, vec4 s, vec4 h) {
	Grain p;
	if (seal>0.0 && j>=64) {
		p = signature_band(i,s,h);
	} else if (j<64) {
		vec4 bead = beads[j];
		if (i>=1000) { return hidden(); }
		p = spark(bead.xy,mix(ICE,GOLD,bead.z),bead.w*(0.57+bead.z),1.27+s.y*0.57+bead.z*0.92);
	} else if (j<461 && card_count>0) {
		p = border(i,s,h);
	} else if (j<588 && card_count>1) {
		p = bridge(i,s,h);
	} else if (j>=588 && row_count>0) {
		p = selvedge(j,i,s,h);
	} else { return hidden(); }
	if (p.pos.y>bounds.w-1.5 || p.pos.y<bounds.y) { return hidden(); }
	p.pos += vec2(600.0,350.0);
	return p;
}
#include "Light.gdshaderinc"
