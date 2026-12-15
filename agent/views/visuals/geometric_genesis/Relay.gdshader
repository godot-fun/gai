shader_type canvas_item;
render_mode unshaded;
#include "Harmonics.gdshaderinc"
#include "Pen.gdshaderinc"
#include "Particles.gdshaderinc"

uniform ivec3 group_ends;
uniform vec4 last_cue;
uniform vec3 source_frame;
uniform vec3 last_dye : source_color;
uniform bool has_previous;

varying vec2 point;
varying vec4 tint;
varying float length_px;
varying float star;
varying float jewel;

// Exit momentum is supplied by the old object. Approach the incoming
// guide along its own axis, then attach to the actual moving surface.
vec3 force(vec3 p, vec4 direction, float seed, float order) {
	float mode = direction.x;
	vec2 q = rotate_by(p.xy,-direction.y);
	float speed = 0.33 + 0.63*seed;
	vec2 ray = normalize(q+vec2(0.0001));
	float side = 2.0*step(0.5,order)-1.0;
	vec2 shift = vec2(-q.y,q.x);
	if (mode == SHATTER) {
		shift = ray*(0.51+0.67*order) + 0.21*shift*side;
	} else if (mode == SLIDE) {
		float row = floor((q.y+1.0)*0.5*direction.z);
		shift = vec2(2.0*mod(row,2.0)-1.0,0.21*side);
	} else if (mode == CREASE) {
		shift = vec2(0.53*side,sign(q.y)*(1.06-abs(q.x)*0.57));
	} else if (mode == UNFURL) {
		shift = 1.27*shift + ray*0.37*cos(direction.z*atan(q.y,q.x+1e-6));
	} else if (mode == BRAID) {
		shift = vec2(sin(6.28*q.y)*side,1.07*sign(q.y));
	} else if (mode == TURBINE) {
		shift = 1.41*shift + 0.27*ray;
	} else if (mode == WINGS) {
		shift = vec2(0.791*sign(q.x),-0.33-0.531*abs(q.x));
	} else if (mode == RIPPLE) {
		shift = vec2(side*0.924,-0.69*sin(q.x*direction.z+q.y));
	} else if (mode == EQUATOR) {
		shift = vec2(1.1*sign(q.x),-0.92*q.y);
	} else if (mode == ASCEND) {
		shift = vec2(1.03,0.189*side + 0.213*ray.y);
	} else if (mode == WHIRL) {
		shift = -1.86*shift + 0.43*ray;
	} else {
		shift = sign(q)*vec2(0.71,0.71);
	}
	return vec3(rotate_by(shift,direction.y)*speed,seed*0.54);
}

vec3 passage(vec3 a, vec3 b, vec3 c, vec3 launch, vec3 drift, float depart, float settle) {
	vec3 flow = mix(launch,drift,smoothstep(0.17,0.912,depart));
	vec3 p = mix(a,b,depart)+flow*(4.0*depart*(1.0-depart));
	return mix(p,c,settle)-0.73*drift*(4.0*settle*(1.0-settle));
}

void vertex() {
	float id = float(INSTANCE_ID) + 1.0;
	float g = activity.x;
	vec4 noise = relay_sample(id);
	float a = noise.x;
	float b = noise.y;
	float c = noise.z;
	float d = noise.w;
	float t = TAU*a;
	float lane = 2.0*b-1.0;
	float px = clamp(radius/339.0, 0.85, 1.86)*stroke_scale;
	vec3 p;
	vec3 past;
	float size;
	float opacity;
	vec3 pigment;
	star = 0.0;
	jewel = 0.0;
	// Pick coordinates once. Godot inlines shader functions, so sampling
	// after dispatch also keeps the compiled vertex program compact.
	if (INSTANCE_ID >= group_ends.y && INSTANCE_ID < group_ends.z) {
		// One pair of hot nibs traces each portion of the guide.
		float n = pen_count(entrance.x);
		float index = float(INSTANCE_ID - group_ends.y);
		float arm = floor(index*0.5);
		float side = mod(index, 2.0)*2.0-1.0;
		float nib_lane = 0.0;
		if (entrance.x == ELLIPSE) {
			nib_lane = (floor(arm/n)-1.0)*0.68;
		} else if (entrance.x == STAR && mod(n,2.0) == 0.0 && index >= n) {
			nib_lane = -0.0001;
		}
		if (projected()) {
			nib_lane = -1.0+2.0*arm/max(n-1.0,1.0);
			if (entrance.x == ELLIPSE) {
				nib_lane = -1.0+2.0*arm/(n*3.0-1.0);
			}
		}
		float u = clamp(pen_travel(g,nib_lane), 0.0, 1.0);
		float phi = (mod(arm,n)+0.5 + 0.5*side*pen_phase(u))/n;
		if (entrance.x == SPIRAL) {
			phi = u;
			arm = index*n;
		}
		if (entrance.x == ELLIPSE) {
			n *= 3.0;
		}
		t = TAU*phi;
		lane = nib_lane;
		star = 1.0;
		size = 2.56 + 2.12*bell((g - 0.274)*22.0);
		opacity = step(arm+0.5,n)*smoothstep(0.044,0.14,g)*(1.0-smoothstep(0.257,0.395,g));
		pigment = mix(metal,pearl(),0.75);
	} else if (INSTANCE_ID >= group_ends.z) {
		// A travelling highlight reaches the extremities just before the
		// drawing folds. Even stars alternate between two disjoint circuits.
		float n = form.x - form.y;
		float k = entrance.x;
		float tip = float(INSTANCE_ID - group_ends.z);
		float count = n;
		float edge = 1.0;
		float turn = tip/n;
		if (k == STAR && mod(n, 2.0) == 0.0) {
			turn = floor(tip*0.5)/n;
			edge = mod(tip,2.0)*2.0-1.0;
		} else if (k == ROSETTE) {
			turn = (tip+0.5)/n;
		} else if (k == ELLIPSE) {
			count = 6.0;
			turn = mod(tip,2.0)*0.5;
			edge = 0.68*(floor(tip*0.5)-1.0);
		} else if (k == PARABOLA) {
			count = 4.0;
			turn = tip*0.25;
		} else if (k == ROSE && mod(n,2.0) == 0.0) {
			count = n*2.0;
			turn = tip/count;
		} else if (k == LISSAJOUS) {
			turn = (tip+0.25)/n;
		} else if (k == SPIRAL) {
			count = 3.0;
			turn = 1.0 - tip/3.5;
		}
		if (projected()) {
			float layer = floor(tip*0.5);
			count = 8.0;
			edge = layer*2.0/3.0-1.0;
			turn = mod(tip,2.0)*0.5;
			if (sculpture.x == PHASES || sculpture.x == CAUSEWAY) {
				count = 7.0;
				edge = (tip+0.76)*2.0/count-1.0;
				turn = (tip+0.5)/6.0;
			} else if (sculpture.x == GALAXY || sculpture.x == TUNNEL || sculpture.x == FOUNTAIN) {
				count = sculpture.x == GALAXY ? 5.0 : 6.0;
				edge = 2.0*(tip+0.45)/count-1.0;
				turn = sculpture.x == GALAXY ? 1.0 : (sculpture.x == FOUNTAIN ? 0.5 : tip/count);
			} else if (sculpture.x == SIERPINSKI || sculpture.x == SUMMITS) {
				count = 3.0;
				edge = (tip+0.87)*2.0/3.0-1.0;
				turn = tip/3.0;
			} else if (sculpture.x == SPOOL || sculpture.x == VESSEL || sculpture.x == PLUME || sculpture.x == FLAME) {
				turn = mod(tip,2.0)*0.5+0.074;
			} else {
				turn += 0.124*layer;
			}
		}
		t = turn*TAU;
		lane = edge;
		star = 1.0;
		jewel = 1.0;
		float peak = 0.305 + 0.026*sin(TAU*tip/count + entrance.z*TAU);
		float light = bell((g-peak)*24.0);
		size = 2.67 + 2.17*light;
		opacity = step(tip+0.5,count)*smoothstep(0.176,0.27,g)*(1.0-smoothstep(0.319,0.392,g));
		opacity *= (0.38+0.62*light)*min(1.0,8.0/count);
		pigment = mix(metal,pearl(),0.56 + 0.32*light);
	}
	if (INSTANCE_ID < group_ends.x || INSTANCE_ID >= group_ends.y) {
		p = pen_at(t/TAU,lane);
		past = p;
	}
	vec3 surface = vec3(0.0);
	if (INSTANCE_ID < group_ends.y) {
		surface = attachment(INSTANCE_ID);
	}
	if (INSTANCE_ID < group_ends.x) {
		float launch = 0.009 + 0.083*d;
		vec3 source = vec3(polar(t)*0.12, 0.0);
		vec3 target = source;
		if (has_previous && g < 0.267) {
			source = vec3(surface.xy*source_frame.z+source_frame.xy,surface.z);
		}
		if (g > 0.327) {
			target = surface;
		}
		vec3 guide = p;
		vec3 drift = force(guide,cue,c,d)*0.71;
		vec3 kick = has_previous ? force(source,last_cue,c,b) : drift;
		float land = 0.198 + 0.063*b;
		float spark = 0.328 + 0.087*c;
		float catch_up = 0.522 + 0.170*d;
		float leave = smoothstep(launch, land, g);
		float join = smoothstep(spark, catch_up, g);
		float cast = has_previous ? bell((g-0.129)*14.5) : 0.0;
		float earlier = g - 0.003 - (0.012 + 0.021*cast)*c*c;
		p = passage(source,guide,target,kick,drift,leave,join);
		past = passage(source,guide,target,kick,drift,smoothstep(launch,land,earlier),smoothstep(spark,catch_up,earlier));
		pigment = mix(last_dye, metal, smoothstep(0.0, 0.75, leave));
		pigment = mix(pigment, dye, smoothstep(0.7, 1.0, leave));
		pigment = mix(pigment, pearl(), (0.25 + 0.51*c)*(1.0-0.78*cast));
		opacity = smoothstep(launch - 0.013, launch + 0.064, g)*(1.0 - smoothstep(catch_up-0.15,catch_up,g));
		opacity *= (0.25 + 0.71*c*c + 0.14*p.z) * (0.34 + 0.66*abs(1.0 - 2.0*leave + 2.0*join));
		opacity *= (1.0 + 0.45*cast);
		star = smoothstep(0.96, 1.0, d)*bell((g-land)*21.0) + 0.84*cast*smoothstep(0.95,1.0,a);
		size = 0.47 + 0.51*c*c + 0.93*star + 0.38*cast;
	} else if (INSTANCE_ID < group_ends.y) {
		// Each strike launches a short jet from one of the components.
		vec3 q = surface;
		float r = length(q.xy);
		float start = 0.51 + 0.102*b + 0.102*(r-0.51);
		float age = clamp((g - start)*3.22, 0.0, 1.0);
		float travel = age*(2.0-age);
		float speed = 0.39 + 0.68*d;
		vec2 jet = force(q,cue,c,d).xy;
		vec2 ray = normalize(q.xy + vec2(0.0001));
		vec2 velocity = (0.298*ray+jet)*speed;
		vec2 acceleration = vec2(-velocity.y,velocity.x)*entrance.y*0.48;
		p = q + vec3((velocity+acceleration*travel)*travel,0.0);
		past = p - vec3(velocity+2.0*travel*acceleration,0.0)*(0.014+0.087*d*d)*(1.0-age);
		opacity = smoothstep(0.0,0.092,age)*(1.0-smoothstep(0.18, 0.72, age));
		opacity *= (0.55 + 0.63*d)*(1.0-smoothstep(1.08,1.43,length(p.xy)));
		pigment = mix(c > 0.42 ? dye : metal, pearl(), 0.39+0.32*b);
		star = smoothstep(0.96,1.0,c)*0.71;
		size = 0.51 + 0.62*b + 0.78*star;
	}
	if (INSTANCE_ID < group_ends.y) {
		opacity *= mix(0.20,1.0,stroke_scale) * (night ? 1.0 : 0.63);
	}
	opacity *= clear_caption(p.xy);
	opacity *= smoothstep(0.113,0.223,length(p.xy)-0.18*inspection);
	opacity *= 1.0 - smoothstep(0.04,0.37,finish);
	opacity *= 1.0 - smoothstep(0.77,0.84,g);
	vec2 delta = (p.xy-past.xy)*radius;
	vec2 dir = normalize(delta + vec2(0.000001,0.0));
	if (jewel > 0.0) {
		dir = normalize(p.xy + vec2(0.00001));
	}
	float r = max(0.38, size*px);
	length_px = min(length(delta), 0.16*radius)/r;
	float extent = 3.8 + star*7.2 + jewel*7.0;
	point = (UV*2.0-1.0)*extent;
	point.x -= (1.0-UV.x)*length_px;
	vec2 offset = point.x*dir + point.y*vec2(-dir.y,dir.x);
	// A whole streak shares one opacity. Collapse invisible quads
	// before rasterization, including unused tips on low-order figures.
	VERTEX = opacity > 0.001 ? p.xy*radius + offset*r : vec2(0.0);
	tint = vec4(pigment, opacity);
}

void fragment() {
	float longitudinal = max(point.x, 0.0) + min(point.x + length_px, 0.0);
	float fade = 1.0 + clamp(point.x/max(0.01,length_px),-0.97,0.0)*smoothstep(0.0,1.0,length_px);
	float core = bell(longitudinal) * bell(1.35*point.y/(0.64+0.36*fade));
	float haze = exp2(-dot(point,point)*0.21);
	float flare = bell(point.x*1.64)*bell(point.y*0.33) + bell(point.y*1.69)*bell(point.x*0.207);
	float light = core*fade + star*(0.53*flare + 0.57*haze);
	if (jewel > 0.0) {
		float rays = bell(3.86*point.y)*bell(point.x/9.5) + bell(3.4*point.x)*bell(point.y/5.3);
		light += 0.81*rays + 0.19*bell(length(point)*0.185);
	}
	COLOR = vec4(tint.rgb, min(1.0, light*tint.a));
}
