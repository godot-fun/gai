// An intermediate drawing made with the incoming proof's construction.
// Every lane is a continuous space curve. The threads separate in depth
// as the figure is traced, then pass through the forming solid.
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

// The familiar compass constructions are projected onto the incoming
// sculpture's axes. The same chart feeds the luminous tip, both stroke
// edges and the flying flecks, keeping them registered as it unfolds.
vec3 drawing_at(float t, float lane, float g) {
	float model = sculpture.x;
	float u = t/TAU;
	float v = 0.5+0.49999*lane;
	float side = lane < 0.0 ? -1.0 : 1.0;
	float turn = (g-0.314)*entrance.y;
	float x = cos(t);
	float y = sin(t);
	vec3 pos;
	if (model == CUBES || model == HYPERCUBE) {
		// Square cross sections advance from the back face to the front.
		float a = (floor(4.0*u)+0.5)*PI*0.5;
		vec2 edge = mix(polar(a),polar(a+PI*0.5),fract(4.0*u));
		if (model == HYPERCUBE) {
			edge *= 0.43+0.396*step(0.36,abs(lane));
			edge = rotate_by(edge,0.261+lane*0.389+turn);
		} else {
			edge *= 0.741+0.041*cos(lane*PI);
		}
		pos = vec3(edge,0.457*lane);
		pos.xz = rotate_by(pos.xz,0.527+turn*3.51);
		pos.yz = rotate_by(pos.yz,0.471+0.312*lane+turn*0.713);
	} else if (model == HELIX) {
		float pitch = (u-0.5)*TAU*1.72;
		float phi = pitch+turn*4.12+0.776*lane;
		vec2 pt = polar(phi)*side*(0.33+0.185*abs(lane));
		pos = vec3(pt.x,(u-0.5)*1.673,pt.y);
		pos.xy = rotate_by(pos.xy,0.392+0.527*turn);
	} else if (model == ESCAPEMENT) {
		float cogs = 0.5+0.5*cos(t*12.0);
		float r = 0.587+0.22*lane+0.099*smoothstep(0.294,0.714,cogs);
		pos = vec3(r*polar(t+2.479*turn+0.151*lane),0.322*lane);
	} else if (model == MONARCH) {
		// Analytic butterfly curve. Its cusps become the two wing roots.
		float arc = 0.223*(exp(x)-1.963*cos(4.0*t)+0.126*lane);
		pos = vec3(y*arc,-x*arc,0.49*abs(y)*lane);
		pos.xy *= vec2(1.227-0.131*lane,0.941+0.121*lane);
		pos.y += 0.11;
		pos.xz = rotate_by(pos.xz,0.27*lane-1.39*turn);
	} else if (model == TIDE || model == AURORA) {
		float phase = 4.27*x+1.513*lane+turn*8.23;
		float wave = 0.337*sin(phase)+0.091*cos(3.0*x-2.0*lane);
		float drift = model == AURORA ? 0.173*sin(9.0*x+lane) : 0.0;
		pos = vec3(0.778*x,0.373*lane+wave+drift,0.51*y);
		pos.xy = rotate_by(pos.xy,model == AURORA ? -0.457 : 0.183);
	} else if (model == SPOOL || model == VESSEL) {
		float waist = sqrt(0.047+0.4*x*x);
		if (model == VESSEL) {
			waist = 0.171+0.457*bell((x-0.329)*2.38)+0.119*x*x;
		}
		float a = lane*PI+2.719*turn+0.41*y+1.21*x;
		pos = vec3(waist*polar(a),x*0.791).xzy;
		pos.yz = rotate_by(pos.yz,-0.289+turn);
	} else if (model == CRANE || model == KITE) {
		float tri = abs(x);
		float h = (1.0-tri)*sign(y);
		float span = model == KITE ? 0.787 : 0.967;
		pos = vec3(x*span,h*(0.688+0.167*lane),0.481*tri);
		pos.y += model == CRANE ? -0.291*tri+0.257*lane*tri : -0.156+0.214*tri;
		pos.xz = rotate_by(pos.xz,turn+0.213*lane);
		pos.xy = rotate_by(pos.xy,model == KITE ? -0.267 : -0.13);
	} else if (model == CAUSEWAY) {
		float band = floor(v*7.0);
		float a = floor(u*6.0)*TAU/6.0;
		float radius_cell = 0.253+0.153*fract(v*7.0);
		vec2 cell = mix(polar(a),polar(a+TAU/6.0),fract(u*6.0));
		vec2 center = 0.552*polar((band+0.5)*TAU/6.0)*step(0.5,band);
		pos = vec3(center+cell*radius_cell,0.31*sin(band+turn*8.61));
		pos.yz = rotate_by(pos.yz,0.491+turn);
	} else if (model == MEDUSA || model == LANTERN) {
		float r = cos(PI*(u-0.5));
		float angle = TAU*v+2.64*turn+0.471*r;
		float height = (u-0.5)*1.612;
		if (model == MEDUSA) {
			r = sqrt(max(0.0,1.0-(u-1.0)*(u-1.0)));
			height = 1.219*u-0.721+0.082*cos(12.0*angle)*u;
		}
		pos = vec3(0.764*r*polar(angle),height).xzy;
		pos.yz = rotate_by(pos.yz,0.39+1.41*turn);
	} else if (model == CYPRESS || model == BLOSSOM) {
		// Opening each vein from a common stem keeps the forks attached.
		float cell = floor(v*8.0);
		float band = fract(v*8.0)-0.5;
		float stem = u*4.31;
		float a = mod(cell,2.0)*2.0-1.0;
		float b = mod(floor(cell*0.5),2.0)*2.0-1.0;
		float c = floor(cell*0.25)*2.0-1.0;
		float sway = 0.176*band + 1.16*turn;
		vec2 joint = vec2(0.063*band,0.794);
		joint.y -= 0.476*clamp(stem,0.0,1.0);
		float phi = 0.631*a+sway-PI*0.5;
		joint += 0.433*polar(phi)*clamp(stem-1.0,0.0,1.0);
		joint += 0.367*polar(phi+0.661*b)*clamp(stem-2.0,0.0,1.0);
		joint += 0.393*polar(phi+0.517*b+0.513*c)*clamp((stem-3.0)/1.31,0.0,1.0);
		if (model == BLOSSOM) {
			joint = rotate_by(joint,0.83);
			joint.y = 0.776*joint.y+0.171*sin(joint.x*6.2);
		}
		pos = vec3(joint,0.31*lane);
	} else if (model == STAIRS || model == PAGODA || model == ARCADE) {
		float slices = model == STAIRS ? 9.0 : 5.0;
		float level = floor(v*slices)/(slices-1.0);
		float az = floor(u*4.0)*PI*0.5;
		vec2 plane = mix(polar(az),polar(az+PI*0.5),fract(4.0*u));
		float span = 0.493 + 0.117*fract(v*slices);
		if (model == PAGODA) {
			span *= 0.617 + 0.688*level;
		}
		plane = rotate_by(plane,model == STAIRS ? 2.871*level+turn : 0.0);
		pos = vec3(plane*span,1.264*(level-0.5)).xzy;
		pos.yz = rotate_by(pos.yz,-0.381+turn*0.618);
		if (model == ARCADE) {
			pos.xy = rotate_by(pos.xy,1.571);
			pos.xz = rotate_by(pos.xz,0.457+turn);
		}
	} else if (model == WINDOW || model == IRIS) {
		float n = model == WINDOW ? 12.0 : 9.0;
		float ring = 0.674 + 0.207*lane;
		float cut = cos(n*t+lane*2.14);
		float ray = model == IRIS ? 0.092*cut : 0.157*cut;
		float a = t + turn*1.147 + (model == IRIS ? 0.581*lane : 0.0);
		pos = vec3(polar(a)*(ring+ray),0.193*cut);
	} else if (model == MANTA || model == DRAGONFLY || model == KOI) {
		float span = 0.88*x;
		float curve = 0.61*abs(x) - 0.29;
		pos = vec3(span,0.361*y*lane+curve,0.51*y);
		if (model == KOI) {
			pos.y += 0.371*sin(4.37*span+6.0*turn)-curve;
			pos.xy = rotate_by(pos.xy,0.557);
		} else if (model == DRAGONFLY) {
			pos.y = 0.661*span*sin(lane+1.13*side)+0.22*lane*y;
			pos.xy = rotate_by(pos.xy,-0.413);
		} else {
			pos.y = -pos.y;
		}
	} else if (model == FLOCK) {
		float origin = floor(v*7.0)/6.0 - 0.5;
		float wing = abs(x);
		float wing_span = 0.796*(1.0-abs(origin));
		pos = vec3(wing_span*x,0.271-0.446*wing+origin+0.061*y,0.17*y);
		pos.xy = rotate_by(pos.xy,0.286+turn);
	} else if (model == SOLSTICE || model == BINARY || model == PHASES) {
		float count = model == PHASES ? 7.0 : 2.0;
		float orbit = floor(count*v)/(count-1.0);
		float spread = fract(v*count);
		float r = 0.428+0.157*spread;
		vec2 center = vec2(0.354*side,0.0);
		if (model == PHASES) {
			center = 0.712*polar(orbit*TAU*6.0/7.0);
			r = 0.127+0.137*spread;
		} else if (model == SOLSTICE) {
			r += 0.199;
			center *= 0.329;
		}
		pos = vec3(center+r*vec2(x,y),0.317*lane);
		pos.xy = rotate_by(pos.xy,model == BINARY ? 0.748 : -0.119);
	} else if (model == FOLDING_FAN || model == PEACOCK) {
		// Curves of constant radius pivot on the same foot as the ribs.
		float fan = model == PEACOCK ? 1.741 : 1.071;
		float a = PI*0.5+fan*x;
		float r = 0.249+v*(0.943-0.431*x*x);
		pos = vec3(r*polar(a)*vec2(1.0,-1.0)+vec2(0,0.451),y*0.326);
		pos.xy = rotate_by(pos.xy,turn+(model == PEACOCK ? 0.0 : -0.274));
	} else if (model == GALAXY || model == TUNNEL) {
		float w = (0.113+0.769*u)*(0.94+0.119*lane);
		if (model == GALAXY) {
			float arm = floor(v*5.0);
			pos = vec3(w*polar(arm*TAU/5.0-5.4*u+turn*2.69+lane*1.74),0.191*lane);
			pos.yz = rotate_by(pos.yz,0.697);
			pos.xy = rotate_by(pos.xy,-0.413);
		} else {
			float az = floor(u*6.0)*TAU/6.0;
			vec2 edge = mix(polar(az),polar(az+TAU/6.0),fract(u*6.0));
			pos = vec3(rotate_by(edge,1.467*v+turn*3.73)*(0.129+0.82*v),0.571*lane);
		}
	} else if (model == LYRE || model == PENDULUM || model == CHIMES) {
		float dist = 0.626*lane;
		float h = 0.641*y;
		if (model == LYRE) {
			pos = vec3(dist*(0.79-0.24*y)+0.04*x,h-0.311*lane*lane+0.091,0.146*x);
		} else {
			float hit = 0.367*sin(0.617*lane*TAU+turn*9.41);
			float off = model == CHIMES ? 0.54*abs(lane) : 0.0;
			if (model == CHIMES) {
				hit = 0.181*cos(5.0*lane+turn*4.1);
				dist = 0.313*(floor(5.0*v)-2.0)+0.147*(fract(5.0*v)-0.5);
			}
			pos = vec3(dist+hit*(0.41+0.413*y),h-off*(0.46+0.5*y),0.451*x);
			pos.xy = rotate_by(pos.xy,-0.186+turn);
		}
	} else if (model == CROWN) {
		float cut = 4.0*abs(fract(t*8.0/TAU+0.5)-0.5)-1.0;
		pos = vec3(vec2(x,y)*0.736,0.369*lane+0.237*cut*v*v).xzy;
		pos.yz = rotate_by(pos.yz,-0.471-1.12*turn);
		pos.xy = rotate_by(pos.xy,-0.13);
	} else if (model == SIERPINSKI || model == SUMMITS) {
		// Three sub-triangles form a gasket, or a sequence of ridges.
		float unit = floor(3.0*v);
		float phase = (floor(3.0*u)/3.0-0.25)*TAU;
		vec2 edge = mix(polar(phase),polar(phase+TAU/3.0),fract(3.0*u));
		float reach = 0.221+0.261*fract(3.0*v);
		vec2 center = 0.451*polar(unit*TAU/3.0-PI*0.5);
		if (model == SUMMITS) {
			center = vec2((unit-1.0)*0.414,0.213*abs(unit-1.0));
			edge.y *= 1.374;
			center.y += 0.317*fract(3.0*v)-0.026;
		}
		pos = vec3(edge*reach+center,0.219*fract(3.0*v));
		pos.xy = rotate_by(pos.xy,1.69*turn);
	} else if (model == FOUNTAIN || model == BRIDGE) {
		float s = 0.5-0.5*x;
		float arch = 4.0*s*(1.0-s);
		if (model == FOUNTAIN) {
			vec2 ring = polar(v*TAU)*0.851*s;
			pos = vec3(ring.x,0.516-(1.147+0.268*sin(v*TAU*5.0))*arch,ring.y);
			pos.yz = rotate_by(pos.yz,-0.311+turn);
			pos.xz = rotate_by(pos.xz,2.621*turn);
		} else {
			float wave = 0.46-abs(x);
			pos = vec3(0.763*x,0.13+1.264*wave*abs(wave)-0.316*lane,0.33*lane);
			pos.y -= 0.212*cos(2.1*x*PI+PI);
			pos.xy = rotate_by(pos.xy,turn-0.171);
		}
	} else if (model == BOOK) {
		float az = floor(4.0*u)*0.5*PI;
		vec2 edge = mix(polar(az),polar(az+0.5*PI),fract(4.0*u));
		edge = rotate_by(edge,PI*0.25);
		pos = vec3((0.386+0.547*edge.x)*side,0.72*edge.y,0.097*lane);
		pos.xz = rotate_by(pos.xz,-0.963*lane+2.64*turn);
		pos.xy = rotate_by(pos.xy,-0.314);
	} else if (model == MAZE) {
		float step_index = floor(7.0*v);
		vec2 cell = vec2(0.679*x,0.213*(step_index-3.0));
		cell.y += 0.147*step(0.0,sin(x*11.0+step_index));
		cell.y += fract(7.0*v)*0.077;
		pos = vec3(cell,0.22*y);
		pos.xyz = vec3(rotate_by(pos.xy,0.679+turn*2.417),pos.z);
		pos.yz = rotate_by(pos.yz,0.461+turn);
	} else if (model == PLUME || model == FLAME) {
		float height = 2.0*u-1.0;
		float vane = pow(max(0.0,sin(PI*u)),0.61);
		float sweep = 0.117*sin(3.11*height+6.44*turn);
		pos = vec3(0.326*lane*vane+sweep,0.912*height,0.191*lane);
		if (model == PLUME) {
			pos.xy = rotate_by(pos.xy,0.657);
		} else {
			pos.x += 0.331*lane*sin(3.0*u-1.1*lane);
			pos.y *= 0.819+0.187*cos(4.27*lane);
		}
	} else if (model == DODECAHEDRON || model == MOBILE) {
		float az = floor(5.0*u)*TAU/5.0;
		vec2 ridge = mix(polar(az),polar(az+TAU/5.0),fract(5.0*u));
		if (model == DODECAHEDRON) {
			float h = 0.391+0.471*abs(lane);
			pos = vec3(rotate_by(ridge,PI*0.163*side+turn)*h,0.419*side);
			pos.yz = rotate_by(pos.yz,-0.481+0.713*turn);
			pos.xy = rotate_by(pos.xy,0.71);
		} else {
			float j = floor(v*4.0);
			pos = vec3(ridge*(0.224+0.121*fract(4.0*v)),0.0);
			pos.xy += vec2(0.464*sin(j*3.77+5.63*turn+1.13),0.427*(j-1.5));
			pos.xy = rotate_by(pos.xy,0.127);
		}
	} else if (model == ENNEPER) {
		float r = 0.319+0.893*v;
		vec2 curve = vec2(x,y)*r-vec2(cos(3.0*t),-sin(3.0*t))*r*r*r/3.0;
		pos = vec3(curve,r*r*cos(2.0*t))*0.519;
		pos.yz = rotate_by(pos.yz,0.814+turn*2.63);
		pos.xy = rotate_by(pos.xy,0.571-turn);
	} else if (model == COMET) {
		float band = 0.63+lane*0.267;
		vec2 curve = vec2(-0.719+1.56*x*x,0.677*x*band);
		curve.x += 0.261*lane;
		pos = vec3(rotate_by(curve,-0.684),0.317*y);
	} else if (model == SUPERNOVA) {
		float az = t+0.132*lane+3.141*turn;
		float reach = pow(abs(cos(6.0*t)),5.0);
		float r = 0.323+0.125*lane+0.504*reach;
		pos = vec3(r*polar(az),0.723*lane);
	} else {
		return construction(t,lane,g);
	}
	pos.yz = rotate_by(pos.yz,turn*0.713+0.167*tilt.y);
	pos.xz = rotate_by(pos.xz,-turn*1.36-0.119*tilt.x);
	float sweep = smoothstep(0.009,0.27,g);
	pos.xy *= 0.469+0.516*sweep+0.037*bell((g-0.301)*21.0);
	return pos;
}

// Keep the compass proof legible at the pause. On either side of it,
// use the sculpture's own frame to open the pen and fold the drawing.
// Pen tips, strokes, and the particle bridge all sample this path.
vec3 score_at(float t, float lane, float g) {
	vec3 guide = drawing_at(t,lane,g);
	float mode = cue.x;
	float axis = cue.y;
	float n = cue.z;
	float seed = 1.0-smoothstep(0.045,0.291,g);
	float lift = smoothstep(0.332,0.589,g+0.026*lane);
	if (seed+lift < 1e-5) {
		return guide;
	}
	vec2 q = rotate_by(guide.xy,-axis);
	float v = 0.5+0.5*lane;
	float a = atan(q.y,q.x+1e-6);
	float turn = entrance.y;
	float fold = seed+lift;
	float roll = (lift-seed)*turn;
	float radius_here = length(q);
	vec3 hinge;
	if (mode == SHATTER) {
		// Needles grow along a cleavage axis, passing through a prism.
		vec2 xy = vec2(q.x*(1.0+0.14*lift),q.y*(0.24+0.37*abs(lane)));
		xy.y += 0.21*lane*sin(PI*q.x);
		hinge = vec3(xy,0.61*q.y);
	} else if (mode == SLIDE) {
		// First see the stack edge-on. Fan out the parallel planes.
		hinge = vec3(q.x,0.57*lane+0.16*q.y,0.67*q.y);
		hinge.xz = rotate_by(hinge.xz,roll*0.88 + lane*0.34);
	} else if (mode == CREASE) {
		float pleat = abs(fract(n*a/TAU+0.5)-0.5);
		hinge = vec3(q.x*(1.0-0.54*pleat),0.37*q.y,0.36*abs(q.y));
		hinge.xy = rotate_by(hinge.xy,(pleat+0.21*lane)*roll);
	} else if (mode == UNFURL) {
		float cup = 0.5+0.5*cos(n*a+1.57*lane);
		hinge = vec3(q*(0.16+0.51*cup),0.51*radius_here);
		hinge.xy = rotate_by(hinge.xy,1.37*roll+0.76*cup);
	} else if (mode == BRAID) {
		float phase = t + lane*PI*1.67 + roll;
		hinge = vec3(0.456*cos(phase),lane*0.811 + 0.081*sin(t),0.39*sin(phase));
	} else if (mode == TURBINE) {
		float r = 0.37 + 0.48*v;
		hinge = vec3(r*polar(t+(2.0*v-0.51)*roll*2.87),lane*0.3);
		hinge.xy += 0.11*polar((n-1.0)*t+1.8*roll);
	} else if (mode == WINGS) {
		float x = sin(t);
		hinge = vec3(x*(0.716+0.163*lane),0.52*lane*abs(x)-0.38*x*x,0.49*x);
		hinge.xz = rotate_by(hinge.xz,roll*0.61);
	} else if (mode == RIPPLE) {
		float x = 0.809*sin(t);
		float y = 0.26*cos(3.97*x-lane+roll*2.0);
		hinge = vec3(x,0.39*lane+y,0.413*cos(t));
	} else if (mode == EQUATOR) {
		hinge = vec3(polar(t)*(0.804+0.129*lane),0.0);
		hinge.yz = rotate_by(hinge.yz,1.22+0.36*lane+0.17*roll);
	} else if (mode == ASCEND) {
		hinge = vec3(-0.69*cos(t),lane*(0.076+0.64*sin(0.5*t)),0.27*sin(t));
		hinge.y += 0.163*sin(t*n+lane*3.19);
	} else if (mode == WHIRL) {
		float spin = roll*(2.81-1.19*radius_here)+0.91*lane;
		hinge = vec3(rotate_by(q,spin)*(0.46+0.41*v),0.43*lane);
	} else {
		hinge = vec3(q.x*(0.87-0.51*lane),0.63*lane,0.47*q.y);
		hinge.yz = rotate_by(hinge.yz,1.19*roll);
	}
	hinge.xy = rotate_by(hinge.xy,axis);
	float press = clamp(seed*0.938+lift*0.971,0.0,1.0);
	return mix(guide,hinge,press);
}
