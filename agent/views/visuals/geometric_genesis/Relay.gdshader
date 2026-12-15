shader_type canvas_item;
render_mode unshaded;
#include "Harmonics.gdshaderinc"
#include "Construction.gdshaderinc"

uniform ivec3 group_ends;
uniform vec4 last_form;
uniform vec3 last_lobes;
uniform vec3 last_dye : source_color;
uniform bool has_previous;

varying vec2 point;
varying vec4 tint;
varying float length_px;
varying float star;
varying float jewel;

float scatter(float x) {
	return fract(52.982 * fract(x * 0.06711056 + 0.113));
}

// Carry the outgoing filaments through the incoming construction. Bow the
// trajectory into the direction of rotation. Both endpoints stay attached.
vec3 passage(vec3 a, vec3 b, vec3 c, float depart, float settle, vec3 drift) {
	vec3 sweep = vec3(entrance.y*vec2(-a.y,a.x)*0.91 + a.xy*0.42, drift.z);
	float bend = smoothstep(0.027,0.66,depart);
	vec3 flow = has_previous ? mix(sweep,drift,bend) : drift;
	vec3 p = mix(a, b, depart) + flow * (4.0*depart*(1.0-depart));
	p = mix(p, c, settle) - 0.52*drift * (4.0*settle*(1.0-settle));
	return p;
}

void vertex() {
	float id = float(INSTANCE_ID) + 1.0;
	float g = activity.x;
	float a = scatter(19.7*id);
	float b = scatter(47.2*id);
	float c = scatter(13.1*id);
	float d = scatter(81.32*id);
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
	if (INSTANCE_ID < group_ends.x) {
		float launch = 0.016 + 0.097*d;
		vec3 source = vec3(polar(t)*0.12, 0.0);
		if (has_previous) {
			source = filament_at(t, lane, last_form, last_lobes, 1.0);
			source = depart(source, vec4(entrance.xyz,launch));
			source *= 1.0 - 0.86*smoothstep(0.043,0.32,launch);
		}
		vec3 target = thread_at(t, lane);
		vec3 guide = construction(t, lane, min(g, 0.38));
		vec2 radial = normalize(guide.xy + vec2(0.0001));
		vec2 tangent = entrance.y*vec2(-radial.y, radial.x);
		vec3 drift = vec3(tangent*(0.15 + c*0.46) + radial*(0.045 + d*d*0.34), 0.46*c);
		float land = 0.248 + 0.115*b;
		float spark = 0.328 + 0.087*c;
		float catch_up = 0.522 + 0.170*d;
		float leave = smoothstep(launch, land, g);
		float join = smoothstep(spark, catch_up, g);
		float cast = has_previous ? bell((g-0.129)*14.5) : 0.0;
		float earlier = g - 0.003 - (0.012 + 0.015*cast)*c*c;
		p = passage(source, guide, target, leave, join, drift);
		past = passage(source, guide, target, smoothstep(launch,land,earlier), smoothstep(spark,catch_up,earlier), drift);
		pigment = mix(last_dye, metal, smoothstep(0.0, 0.75, leave));
		pigment = mix(pigment, dye, smoothstep(0.7, 1.0, leave));
		pigment = mix(pigment, pearl(), (0.25 + 0.51*c)*(1.0-0.78*cast));
		opacity = smoothstep(launch - 0.013, launch + 0.064, g)*(1.0 - smoothstep(catch_up-0.15,catch_up,g));
		opacity *= (0.18 + 0.61*c*c + 0.14*p.z) * (0.34 + 0.66*abs(1.0 - 2.0*leave + 2.0*join));
		opacity *= (1.0 + 0.45*cast);
		star = smoothstep(0.96, 1.0, d)*bell((g-land)*21.0) + 0.84*cast*smoothstep(0.95,1.0,a);
		size = 0.47 + 0.51*c*c + 0.93*star + 0.23*cast;
	} else if (INSTANCE_ID < group_ends.y) {
		// Spray leaves the actual surface. Tangential momentum turns it
		// into an arc on the spinning rings and jets on the pointed figures.
		float kind = entrance.x;
		float n = form.x-form.y;
		float spoke = t*n;
		float twist = (0.82*c-0.36);
		if (kind == STAR || kind == WEAVE || kind == RADIAL) {
			t = mix(t,TAU*floor(0.5+spoke/TAU)/n,0.81*d);
			twist *= 0.49;
		} else if (kind == SPIRAL) {
			twist += 1.53;
		} else if (kind == ELLIPSE || kind == NESTED) {
			twist += 0.85*sign(lane);
		} else {
			twist += 0.68*sin(spoke);
		}
		vec3 q = thread_at(t,lane);
		float r = length(q.xy);
		float start = 0.51 + 0.102*b + 0.102*(r-0.51);
		float age = clamp((g - start)*3.22, 0.0, 1.0);
		float travel = age*(2.0-age);
		float speed = 0.39 + 0.68*d;
		float spin = twist*entrance.y;
		vec2 ray = normalize(q.xy + vec2(0.0001));
		ray = rotate_by(ray,spin*travel);
		float reach = r + speed*travel;
		vec2 velocity = speed*ray + spin*reach*vec2(-ray.y,ray.x);
		p = vec3(ray*reach,q.z);
		past = p - vec3(velocity,0.0)*(0.014+0.087*d*d)*(1.0-age);
		opacity = smoothstep(0.0,0.092,age)*(1.0-smoothstep(0.18, 0.72, age));
		opacity *= (0.43 + 0.63*d)*(1.0-smoothstep(1.08,1.43,length(p.xy)));
		pigment = mix(c > 0.42 ? dye : metal, pearl(), 0.39+0.32*b);
		star = smoothstep(0.96,1.0,c)*0.71;
		size = 0.51 + 0.62*b + 0.78*star;
	} else if (INSTANCE_ID < group_ends.z) {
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
		float u = clamp(pen_travel(g,nib_lane), 0.0, 1.0);
		float phi = (mod(arm,n)+0.5 + 0.5*side*pen_phase(u))/n;
		if (entrance.x == SPIRAL) {
			phi = u;
			arm = index*n;
		}
		if (entrance.x == ELLIPSE) {
			n *= 3.0;
		}
		p = construction(TAU*phi,nib_lane,g);
		past = p;
		star = 1.0;
		size = 2.56 + 2.12*bell((g - 0.274)*22.0);
		opacity = step(arm+0.5,n)*smoothstep(0.044,0.14,g)*(1.0-smoothstep(0.257,0.395,g));
		pigment = mix(metal,pearl(),0.75);
	} else {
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
		p = construction(turn*TAU,edge,g);
		past = p;
		star = 1.0;
		jewel = 1.0;
		float peak = 0.305 + 0.026*sin(TAU*tip/count + entrance.z*TAU);
		float light = bell((g-peak)*24.0);
		size = 2.67 + 2.17*light;
		opacity = step(tip+0.5,count)*smoothstep(0.176,0.27,g)*(1.0-smoothstep(0.319,0.392,g));
		opacity *= (0.38+0.62*light)*min(1.0,8.0/count);
		pigment = mix(metal,pearl(),0.56 + 0.32*light);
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
