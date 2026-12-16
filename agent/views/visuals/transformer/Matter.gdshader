shader_type canvas_item;
render_mode unshaded, blend_add;
#include "Field.gdshaderinc"

#include "Context.gdshaderinc"
#include "Imprint.gdshaderinc"

uniform int block_size;

varying vec3 light;
varying float glint;
varying float blur;

// Position, colour, radius, defocus and sparkle travel together.
struct Grain {
	vec2 pos;
	vec3 hue;
	float size;
	float blur;
	float star;
};

Grain from_type(int id, vec4 s, vec4 f) {
	int i = id % count;
	float v = float(i)/max(1.0,float(count-1));
	float t = stamps.y;
	float clock = stamps.x;
	float seed = f.x*2.0-1.0;
	int head = (id/count)%3;
	float free = pow(s.z,6.0);
	float shift = 0.29*v + 0.29*s.w;
	float shape = smoothstep(1.06,2.55,t-shift);
	float join = smoothstep(2.85,4.21,t-shift);
	float split = bell((t-0.60-0.68*v)*4.3);
	vec3 dye = vec3(0.0);
	vec2 at = vec2(0.0);
	float r = 1.0;
	float depth = 0.0;
	float shine = pow(0.5+0.5*cos(f.x*52.0 + 2.7*clock),7.0);
	if (shape < 1.0) {
		vec3 glyph = cast_type(letter[i],s.xy);
		float emerge = 1.0-smoothstep(0.0,0.47,t-0.29*v);
		vec2 xy = glyph.xy*font_px*1.29/max(1.0,letter[i].w);
		float move = (free*(15.0 + 72.0*split) + 150.0*emerge + 23.0*shape);
		at = ports[i].xy + xy + polar(f.y*TAU+clock*0.51+v*3.0)*move;
		vec3 heat = mix(vec3(0.51,0.83,1.0),PEARL,0.24+0.76*split);
		float gain = (0.096+0.16*f.z+0.31*shine)*glyph.z*ports[i].z;
		// Each piece gets the same population. Compensate for the ink
		// density of a single mark versus an entire multi-letter word.
		float area = sq(font_px/60.0)*1.29*letter[i].z/max(1.0,letter[i].w);
		gain *= clamp(pow(area*float(count)/12.0,0.82),0.063,1.72);
		dye = heat*gain*(1.0 + split)*(1.0-0.59*free);
		r = 0.71+0.86*s.w;
	}
	if (shape > 0.0) {
		float u = fract(s.x + (0.16+0.091*f.z)*stamps.z);
		vec3 curl = plume(i,u,seed,float(head)-1.0);
		float end = sin(PI*u);
		vec3 color = tone(i,u);
		float lift = (0.16+0.84*sq(f.z))*(0.33 + 0.71*shine)*end;
		lift *= 0.65+0.48*sin(11.7*u+2.3*seed-1.8*clock);
		lift *= 0.95 + 0.24*pulse.x;
		if (join > 0.0) {
			int dst = i + int(floor(f.w*float(count-i)));
			if (inspect || s.w > 0.64) { dst = max(i,int(eye.z)); }
			float weight = sqrt(weight_at(i,dst,head));
			float stride = fract(s.x + (0.29+0.081*f.z)*stamps.z - float(i)*0.047);
			vec3 path = arc(i,dst,head,stride,seed);
			float grow = 0.5+0.5*cos(9.0*stride - 2.0*clock + float(head)*1.4 + seed*0.62);
			float fire = (0.16+0.86*weight)*(0.16 + 0.84*sq(f.z));
			fire *= (0.17+0.67*shine+0.37*sq(grow))*sin(PI*stride);
			if (i > int(eye.z)) { fire = 0.0; }
			color = mix(color, head_color(head), join);
			lift = mix(lift,fire,join);
			curl = mix(curl,path,join);
		}
		vec2 fuzzy = (f.yz*2.0-1.0)*(1.8+free*72.0) + 4.0*polar(1.92*clock+f.x*TAU);
		at = mix(at,curl.xy+fuzzy,shape);
		depth = smoothstep(55.0,184.0,abs(curl.z-22.0))*shape;
		lift *= mix(0.34,1.0,smoothstep(1.0,11.0,float(count)));
		dye = mix(dye, color*lift, shape);
		r = mix(r,(1.02+1.36*f.z)*(1.0+1.18*depth),shape);
	}
	return Grain(at,dye/(1.0+1.9*depth),r,depth,0.0);
}

// Close to each position, the four coordinates also steer branching arms.
// The hot core and the cooler tips travel with that position at every depth.
Grain branch(int id, vec4 s, vec4 f) {
	int i = id % count;
	vec4 e = hidden[i];
	vec3 point = knot(i);
	int limb = int(s.z*20.0);
	vec4 root = seed4(i*28+limb+1901);
	float angular = TAU*root.y + 0.36*stamps.x + e.w;
	float u = pow(s.x,1.31);
	float fork = smoothstep(0.14,0.98,u);
	float turn = sin(6.7*u + 4.1*e.x + 0.27*stamps.x);
	float split = 1.34*(floor(f.x*4.0)*0.33-0.5)*fork;
	float theta = angular + 0.58*turn + 0.38*e.y + split;
	float extent = 83.0 + 97.0*root.z + e.z*42.0;
	float reach = u*extent*(0.78+0.42*sparse()+0.49*float(count==1));
	float fuzz = (s.w-0.5)*(2.1+17.0*fork);
	vec2 tip = polar(theta)*vec2(1.15,0.84)*reach;
	vec2 pos = point.xy + tip + vec2(fuzz,5.0*(f.y-0.5)) + 26.0*pow(f.z,6.0)*polar(TAU*s.y);
	float hot = 0.5 + 0.5*cos(9.12*u-2.1*stamps.z+root.w*4.0);
	float depth = smoothstep(-216.0,180.0,point.z);
	float glow = (0.11 + 0.42*sq(f.w) + 0.52*pow(hot,6.0))*sin(PI*u);
	glow *= (0.33 + 0.74*depth)*clearance(pos)*float(i<=int(eye.z));
	vec3 dye = mix(tone(i,0.49),head_color(limb%3),u*0.76);
	return Grain(pos,dye*glow,0.99+1.34*f.x,1.0-depth,0.0);
}

// A particle has an address on the sheet for the entire exposure. A few
// grains escape the folds on shallow trajectories and rack out of focus.
Grain in_space(vec4 s, vec4 f) {
	float t = stamps.x;
	float glimmer = 0.0;
	float spread = s.y;
	float band = f.x*2.0-1.0;
	float zeta = sign(band)*sq(band);
	float a = fract(s.x + 0.008*stamps.z + 0.008*cos(floor(spread*10.0) + 0.87*t))*TAU;
	float v = 0.5-0.5*cos(PI*spread);
	float stream = fract(f.y + 0.09*stamps.z);
	float mist = pow(f.z,8.0);
	float edge = smoothstep(0.01,0.15,min(a/TAU,1.0-a/TAU));
	vec3 at = manifold(a,v,zeta,0.0);
	vec3 random_dir = vec3(s.zw, f.w)*2.0-1.0;
	vec3 p = at + random_dir * (2.0 + 8.0*sq(band) + (113.0+78.0*v)*mist);
	p.xy += (4.0 + mist*35.0)*polar(t*0.28+f.y*TAU+2.56*spread);
	vec3 pos = project(p);
	vec3 dye = pigment(a, v, zeta, at.z);
	float focus = 69.0 + 82.0*sin(0.66*t) + 43.0*eye.y;
	float coc = abs(focus - p.z);
	float defocus = smoothstep(89.0, 354.0, coc);
	float pulse_pos = 0.5 + 0.5*sin(a*3.0 - stamps.z*1.64 + v*4.11 + band*2.0);
	float vein = sq(sq(pulse_pos));
	float flash = pow(0.5+0.5*cos(27.0*s.z + t*(1.57 + f.y*0.96)),8.0);
	float rough = 0.14+0.86*pow(f.w,3.0);
	float value = (0.26 + 0.54*vein + 0.57*flash)*rough;
	value *= 0.78 + 0.28*pulse.x + 0.27*pulse.y;
	value *= 0.70 + 0.48*smoothstep(-193.0,192.0,at.z);
	float radius = 0.92 + 1.13*sq(f.w) + 0.58*vein;
	if (s.z > 0.99925) {
		glimmer = 0.10+0.53*flash;
		radius = 6.0 + 19.0*flash + 3.0*f.y;
		value = (0.33 + 1.1*flash)*(0.4 + f.y);
		dye = mix(dye, PEARL, 0.46);
	}
	radius *= 1.0 + (1.6 + 2.6*mist)*defocus;
	value /= 1.0 + defocus*(2.3+4.2*mist);
	value *= mix(edge,1.0,choose());
	return Grain(pos.xy, dye*value*(1.0-0.41*cycle.y)*clearance(pos.xy), radius, defocus, glimmer);
}

void vertex() {
	int id = INSTANCE_ID*block_size + int(VERTEX.x);
	vec4 s = seed4(id+639);
	vec4 f = seed4(id+470004);
	float turn = smoothstep(5.72,7.32,stamps.y-0.31*f.z);
	Grain p;
	if (turn < 1.0) {
		p = from_type(id,s,f);
	}
	if (turn > 0.0) {
		Grain sky = in_space(s,f);
		if (turn == 1.0) {
			p = sky;
		} else {
			float flight_arc = sin(turn*PI);
			p.pos = mix(p.pos,sky.pos,turn) + flight_arc*vec2(123.0*(f.y-0.5), -130.0*s.z);
			p.hue = mix(p.hue,sky.hue,turn);
			p.size = mix(p.size,sky.size,turn);
			p.blur = mix(p.blur,sky.blur,turn);
			p.star = sky.star*turn;
		}
	}
	if (network > 0.0) {
		Grain cell = branch(id,s,f);
		float presence = smoothstep(0.07,1.0,network);
		p.pos = mix(p.pos,cell.pos,presence);
		p.hue = mix(p.hue,cell.hue,presence);
		p.size = mix(p.size,cell.size,presence);
		p.blur = mix(p.blur,cell.blur,presence);
		p.star *= 1.0-presence;
	}
	if (stamps.w > 0.0) {
		if (reply.z > 0.0) {
			vec3 type = cast_type(reply,s.xy);
			float place = type.x/reply.z + 0.5;
			float end = smoothstep(0.015,0.44,stamps.w-0.11*place-0.093*f.z);
			float width = min(139.0/reply.w,1208.0/reply.z);
			vec2 final_pos = vec2(800.0,437.0)+type.xy*width;
			float loose = pow(f.y,6.0);
			final_pos += polar(f.w*TAU+stamps.x)*(1.0+loose*(9.0+57.0*s.w));
			p.pos = mix(p.pos,final_pos,end);
			p.pos.y += sin(end*PI)*(116.0*sin(s.x*6.28+f.z)+70.0);
			float spark = (0.16+0.74*f.x)*type.z*(1.0-0.63*loose);
			spark *= clamp(reply.z/reply.w*0.088,0.12,0.68);
			p.hue = mix(p.hue,mix(GOLD,PEARL,f.w)*spark,end);
			p.blur *= 1.0-end;
			p.size = mix(p.size,0.88+f.w*0.85,end);
			p.star *= 1.0-end;
		} else {
			p.hue *= 1.0-closing();
		}
	}
	light = p.hue;
	glint = p.star;
	blur = p.blur;
	VERTEX = p.pos + (UV*2.0-1.0)*max(p.size,1.08/px);
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = dot(p,p);
	float spot = exp(-4.7*d) + blur*0.12*exp(-49.0*sq(d-0.43));
	if (glint > 0.0) {
		float flare = bell(p.y*46.0)*bell(p.x*2.65) + bell(p.x*56.0)*bell(p.y*4.24);
		spot = 0.108*spot + 0.38*exp(-32.0*d) + exp(-217.0*d) + flare*glint;
	}
	COLOR = vec4(light*spot,1.0);
}
