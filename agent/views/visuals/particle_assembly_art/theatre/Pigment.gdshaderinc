// The arrow arrives at the near surface when seconds is 1.2. Passage
// compresses the front lobe and draws a perforated trumpet from the rear.
Grain needle(int j, vec4 s, vec4 h) {
	float age = seconds-1.2;
	vec2 tip = vec2(447.0+768.0*age,311.0+27.0*age*age);
	float side = s.y<0.5 ? -1.0 : 1.0;
	if (linked) {
		if (arrow.y<=0.0) { return hidden(); }
		tip = arrow;
		if (j<34) { return filament(tip-vec2(213.0,0.0),tip,4.2,GOLD,0.62,s); }
		if (j<48) { return filament(tip,tip+vec2(-31.0,side*11.0),6.0,ICE,0.82,s); }
		if (j<63) {
			vec2 feather = tip-vec2(213.0-42.0*s.z,0.0);
			return filament(feather,feather+vec2(-15.0,side*9.0),4.7,ROSE,0.42,s);
		}
	} else if (j<62) {
		float width = 13.5*pow(max(0.0,1.0-pow(s.x,4.0)),0.58);
		float y = width*cos(s.y*TAU);
		vec2 p = tip + vec2((s.x-1.0)*97.0,y);
		return grain(p,s.x>0.16 ? GOLD : BRASS,0.22+0.63*bell((y+7.1)/2.5),0.78+0.83*h.z);
	}
	return grain(tip-vec2(95.0+362.0*s.x,0.0)+scatter(h)*vec2(5.0,7.0+9.0*s.x),IVORY,0.26*(1.0-s.x),0.62+0.93*s.z);
}

Grain pigment(int j, vec4 s, vec4 h) {
	float t = seconds-1.2;
	float u = sat(t/0.41);
	float age = max(0.0,t-0.29);
	float hit = smoothstep(0.0,0.39,t);
	float push = 1.0-exp(-2.7*age);
	float a = TAU*s.x;
	vec2 axis = polar(a);
	if (j>=883) { return needle(j-883,s,h); }
	if (j<377) {
		float lat = s.y*2.0-1.0;
		float r = sqrt(max(0.0,1.0-lat*lat));
		float side = smoothstep(-0.37,0.42,lat+0.17*sin(a*5.0+t));
		float ripples = sin(7.0*a+16.0*lat-5.0*age)+0.53*cos(12.0*a+7.0*lat);
		float ring = 152.0*r + (hit*19.0+2.8)*ripples*r + u*19.0;
		float scatter_time = max(0.0,age-(0.66+0.36*h.y));
		vec2 p = vec2(599.0+lat*152.0,311.0+axis.y*ring);
		p.x += hit*(64.0*exp(-r*3.5)+27.0*r) + 57.0*push;
		p.y += 27.0*age*age + 0.24*axis.x*ring;
		p += scatter(h)*(1.45+scatter_time*89.0);
		vec3 col = mix(SCARLET,AZURE,side);
		float shine = 0.72*bell((axis.x-0.21)*6.0) + 0.48*bell((axis.y+0.46)*8.0)*bell((lat+0.51)*7.2);
		float light = (0.16+shine+0.11*sq(ripples))*(0.47+h.w);
		float hole = smoothstep(0.04,0.29,r-0.57*push+0.11*ripples*hit);
		return grain(p,mix(col,IVORY,shine*0.51),light*mix(1.0,hole,hit)*(1.0-smoothstep(1.23,2.33,age)),0.91+1.33*s.w);
	}
	if (j<736) {
		bool right = (j%3)!=0;
		float delay = right ? 0.32 : 0.0;
		float dt = max(0.0,t-delay);
		float growth = 1.0-exp(-3.55*dt);
		float v = j<439 ? (1.0-0.012*s.z) : s.z;
		float finger = pow(0.5+0.5*cos(17.0*a+1.36*sin(5.0*a)+0.34*dt),5.0);
		float swirl = sin(8.0*a+2.0*v-2.0*dt)+0.54*sin(19.0*a-0.61*v);
		float radius = 18.0+growth*(37.0+sq(v)*(144.0+36.0*swirl+52.0*finger));
		float dx = growth*(308.0+77.0*finger+24.0*swirl)*v;
		float depth = radius*axis.x;
		float x = right ? (735.0+dx+0.22*depth) : (448.0-0.73*dx+0.25*depth);
		float y = 311.0+radius*axis.y + 33.0*sq(dt) + 0.12*depth;
		vec2 p = vec2(x,y)+scatter(h)*(1.13+24.0*sq(max(0.0,dt-1.1)));
		float tear = 1.0-smoothstep(0.27,0.79,swirl*0.23+0.27*cos(27.0*v+11.0*a)+dt-0.63);
		float gloss = pow(0.5+0.5*cos(27.0*a-4.0*v+3.0*dt),6.0);
		float power = (0.16+0.35*gloss+0.26*finger+0.58*float(j<439))*smoothstep(0.0,0.27,dt);
		vec3 col = right ? mix(AZURE,JADE,v) : mix(SCARLET,GOLD,v);
		return grain(p,mix(col,PEARL,0.57*gloss),power*tear,0.77+1.41*s.w);
	}
	float side = j%2==0 ? 1.0 : -1.0;
	vec4 group = dice(j+407);
	float dt = max(0.0,t-(side>0.0 ? 0.41 : 0.11)-0.65*group.x);
	float phi = group.y*TAU;
	vec2 pos = vec2(600.0+side*(171.0+dt*(91.0+251.0*group.y)),311.0);
	pos.y += sin(phi)*(79.0+dt*233.0)+dt*dt*79.0;
	float size = 1.8+sq(group.w)*6.0;
	vec3 color = side>0.0 ? JADE : ROSE;
	return pearl(pos,vec2(size),color,s,1.23*smoothstep(0.0,0.18,dt)*(1.0-smoothstep(1.32,2.18,dt)));
}

// A narrow pair of incoming jets folds back around four counter-rotating
// eddies. The carrier stream, rolled leading edge and ballistic dust have
// independent trajectories, with stable streamlines during slow motion.
Grain powder(int j, vec4 s, vec4 h) {
	float dt = seconds-1.39;
	float age = max(0.0,dt);
	float side = j%2==0 ? -1.0 : 1.0;
	float wing = h.z>0.5 ? 1.0 : -1.0;
	float u = s.x;
	float r = s.y;
	float converge = max(-dt,0.0)*348.0;
	float blow = 1.0-exp(-2.63*age);
	float fan = 1.0-exp(-1.32*age);
	float wind = 0.5+0.5*sin(15.0*u+0.27*sin(49.0*u)+3.4*dt);
	float filament_id = floor(s.z*27.0);
	float strand = filament_id/26.0;
	float twist = 0.5+0.5*sin(28.0*strand+11.0*u-4.0*age);
	float thickness = (0.12+0.88*sq(h.w))*(9.0+31.0*r);
	vec2 p;
	float light = 0.4;
	float gloss = 0.0;
	if (j<637) {
		float outflow = u*(0.062+0.938*blow);
		float a = (0.25+6.4*fan)*outflow + (strand-0.5)*1.82;
		float rad = (0.62+0.85*r)*151.0*(1.0-0.81*u)+11.0*twist;
		vec2 eddy = vec2(181.0-rad*cos(a),124.0+rad*sin(a));
		eddy.x += u*45.0*sin(3.0*age+0.71*wing);
		eddy.y += cos(a)*u*32.0;
		vec2 jet = vec2(341.0*u,9.0+31.0*strand+14.0*wind);
		p = mix(jet,eddy,blow);
		p += scatter(h)*thickness*(0.31+0.41*blow);
		gloss = (1.0-strand)*0.37+0.46*pow(twist,7.0);
		light = (0.23+0.25*wind+0.28*twist)*(0.39+r);
	} else if (j<866) {
		// Material keeps feeding the collision while the forepart curls away.
		float flow = fract(u-age*0.47);
		float profile = 1.0-smoothstep(0.01,0.59,flow);
		float crest = profile*(65.0+139.0*strand)*blow;
		p = vec2(512.0*flow+18.0*wind,11.0+24.0*strand+crest);
		p.y += (13.0*sin(flow*16.0-5.3*age)+26.0*twist)*(0.39+blow);
		p += scatter(h)*thickness*0.69;
		light = (0.28+0.72*sq(wind))*(1.0-smoothstep(0.32,1.0,flow));
		gloss = 0.34*profile;
	} else {
		float angle = 0.19+1.35*s.z;
		p = vec2(218.0*u,59.0*r)+polar(angle)*(32.0+241.0*h.y)*fan;
		p += scatter(h)*28.0;
		light = 0.42*(0.43+sq(h.w));
		gloss = 0.31;
	}
	p *= vec2(side,wing);
	p.x += side*converge;
	p += scatter(h)*(3.0+8.0*wind+23.0*sq(max(0.0,age-1.26)));
	p.x += (31.0*sin(0.024*p.y-1.8*age)+19.0*sin(0.039*p.y))*blow;
	p.y += 12.0*sq(age)+47.0*side*sq(u)*sin(age);
	p = spin(p,-0.18);
	float flare = bell(p.x/36.0)*blow;
	vec3 col = side<0.0 ? mix(SCARLET,GOLD,0.16+0.84*r) : mix(LAPIS,JADE,r);
	float fade = (1.0-smoothstep(375.0,558.0,abs(p.x)))*(1.0-smoothstep(1.94,2.99,age));
	float spark = pow(h.w,12.0)*(0.68*gloss+0.72*flare);
	return grain(vec2(600.0,317.0)+p,mix(col,IVORY,sat(spark)),fade*light*(0.57+h.x+0.46*flare),0.76+1.41*s.w);
}
