// Each pen splits in two. Make the pen travel and the hot tips exact
// inverses, including the three separate rings of the ellipses.
float pen_count(float kind) {
	if (kind == ELLIPSE || kind == PARABOLA) {
		return 2.0;
	}
	return kind == LISSAJOUS ? 4.0 : form.x-form.y;
}

float pen_travel(float g, float lane) {
	float start = 0.06 + 0.033*abs(lane);
	return (g-start)*4.74;
}

float pen_phase(float progress) {
	bool reverse = entrance.x == STAR || entrance.x == WEAVE || entrance.x == ROSETTE || entrance.x == PARABOLA;
	return reverse ? 1.0-progress : progress;
}

// An intermediate drawing made with the incoming proof's construction.
// Every lane is a continuous space curve. The threads separate in depth
// as the figure is traced, then lift away from the finished ribbon.
vec3 construction(float t, float lane, float g) {
	float kind = entrance.x;
	float hand = entrance.y;
	float n = form.x - form.y;
	float sector = n*t/TAU;
	float step_angle = TAU/n;
	float spread = smoothstep(0.04, 0.32, g);
	float lift = smoothstep(0.33, 0.72, g);
	float turn = hand * (g - 0.33);
	float h = 0.5 + 0.5*lane;
	vec3 p;
	if (kind == STAR || kind == NESTED) {
		// Stepping over a vertex closes two separate circuits on even stars.
		float skip = kind == STAR ? 2.0 : 1.0;
		bool split = kind == STAR && mod(n,2.0) == 0.0;
		float circuit = split ? step(0.0,lane) : 0.0;
		float azimuth = (floor(sector)*skip + circuit)*step_angle - PI*0.5;
		float u = fract(sector);
		vec2 corner = mix(polar(azimuth), polar(azimuth + step_angle*skip), u);
		if (kind == STAR) {
			float width = split ? (2.0*abs(lane)-1.0) : lane;
			float r = 0.85 + 0.088*width;
			float curl = sin(PI*u) * (0.52*(1.0 - spread) - 0.48*lift);
			p = vec3(r*rotate_by(corner, turn*0.84 + width*0.056 + hand*curl), 0.14*cos(t*n) + lane*0.22);
		} else {
			float a = turn*2.54 - hand*lane*(0.22 + 0.38*entrance.z + 0.64*lift);
			p = vec3(rotate_by(corner, a)*(0.66 + 0.318*lane), 0.0);
			float hinge = 1.28*(1.0 - spread) + 1.18*lift;
			p.yz = rotate_by(p.yz, hand*hinge + lane*(0.21 + 0.72*lift));
			p.xz = rotate_by(p.xz, lane*(0.12 + 0.18*entrance.z) - 0.16*hand);
		}
	} else if (kind == RADIAL) {
		// Straighten a fan into the facets of the polygon. Each outer
		// strand joins two vertices and the inner ones trace their radii.
		float azimuth = floor(sector)*step_angle - PI*0.5;
		float u = fract(sector);
		vec2 a = polar(azimuth);
		vec2 b = polar(azimuth+step_angle);
		float reach = 1.0-abs(1.0-2.0*u);
		float depth = (1.0-h)*(1.0-h);
		vec2 facet = mix(a,b,u) - 0.5*(a+b)*reach*depth;
		float roll = 1.74*(1.0-spread) - 1.27*lift;
		float angle = 2.31*turn + hand*roll*reach + lane*(0.074 + 0.33*lift);
		p = vec3(rotate_by(facet,angle)*(0.854 + 0.101*lane), 0.27*sin(TAU*u+lane));
	} else if (kind == ROSETTE) {
		// Each petal shares a junction at the origin.
		float a = floor(sector)*step_angle - PI*0.5;
		float v = TAU * fract(sector);
		float petal = 0.5 - 0.5*cos(v);
		float r = 0.429 + 0.045*lane;
		vec2 bow = rotate_by(vec2(r*sin(v),0.0), 0.98*smoothstep(4.0,9.0,n) + 0.21*lane);
		float angle = a + turn*1.6 + lane*(0.16 + lift*0.22);
		angle += 1.84*(entrance.z - 0.5)*petal*hand;
		p = vec3(rotate_by(vec2(petal*2.0*r,bow.x),angle),bow.y);
	} else if (kind == WEAVE) {
		// At 1/n the moving chords touch their hypocycloid envelope.
		// Fan the other pens out from those cusps in both directions.
		vec2 a = polar(t - PI*0.5);
		vec2 b = polar((1.0-n)*t - PI*0.5);
		float cusp = (1.28 + 0.84*lane)/n;
		float v = mix(0.46+0.41*sin(lane*1.42), cusp, smoothstep(0.09,0.75,entrance.z));
		float fan = lane*(0.22-0.08*entrance.z)+turn*1.67;
		p = vec3(rotate_by(mix(a,b,v),fan)*0.93, 0.36*sin(n*t + lane));
	} else if (kind == ELLIPSE) {
		// Three independently turning gimbals share an axis near the start.
		float ring = sign(lane)*step(0.333,abs(lane));
		float tube = lane-0.68*ring;
		float skew = entrance.z - 0.5;
		p = vec3(0.95*cos(t), 0.88*sin(t), 0.0);
		p.yz = rotate_by(p.yz, 1.15 + 3.93*turn + ring*(0.14+0.39*skew) + tube*0.44);
		p.xy = rotate_by(p.xy, ring*(1.047+0.38*skew) + tube*0.15 + skew - turn*(1.95 + 1.31*ring));
	} else if (kind == PARABOLA) {
		float x = sin(t);
		float y = 0.57*(x*x - 1.0)*sign(cos(t));
		p = vec3(x*(0.76 + 0.13*lane), 1.25*y + lane*0.14, 0.33*cos(2.0*t));
		p.xy = rotate_by(p.xy, 2.31*turn + 0.39*lane + 2.57*(entrance.z-0.38));
	} else if (kind == ROSE) {
		float angle = mod(n, 2.0) == 1.0 ? 0.5*t : t;
		float phase = n*angle + 0.27*lane;
		p = vec3(polar(angle + lane*0.24 + turn*2.9)*cos(phase)*(0.83 + 0.11*lane), 0.24*cos(t*n + lane));
	} else if (kind == LISSAJOUS) {
		float shift = 0.78*entrance.z + 1.8*turn;
		float x = sin((n-1.0)*t + lane*0.062 + shift);
		float y = sin(n*t + lane*0.051);
		p = vec3(0.682*vec2(x,y), 0.46*cos(t + 0.43*lane + shift));
		p.xz = rotate_by(p.xz, 0.107*lane + turn*1.22);
		p.yz = rotate_by(p.yz, turn*hand*2.0);
	} else {
		float r = 0.06 + 0.89*t/TAU;
		float a = 3.5*t + 0.68*lane + 6.9*turn;
		p = vec3(r*polar(hand*a + TAU*entrance.z), 0.38*sin(t + lane));
		p.yz = rotate_by(p.yz, (0.79-entrance.z)*1.37*(1.0-lift));
	}
	p.yz = rotate_by(p.yz, 0.27*turn + 0.14*tilt.y);
	p.xz = rotate_by(p.xz, 0.24*turn - 0.12*tilt.x);
	float launch = kind == NESTED || kind == ELLIPSE || kind == WEAVE ? 1.17 : 0.34;
	float size = mix(launch, 1.0, spread) + 0.044*bell((g - 0.31)*16.0);
	p.xy *= size + lift*(kind == SPIRAL ? -0.56 : 0.30 + 0.20*h);
	p.xy = rotate_by(p.xy, hand*(lift*0.41 + (1.0 - spread)*0.38));
	return p;
}
