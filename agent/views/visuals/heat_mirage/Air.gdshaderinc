uniform int front_count;
uniform vec4 fronts[3]; // origin, age, strength, failure

// A heat pulse races ahead of the twisting sand. Keep the optical
// displacement strongest near the ground, with a dim secondary wake.
vec3 pressure(vec2 p, float wobble, float delay) {
	vec3 crest = vec3(0.0);
	for (int i = 0; i < front_count; i++) {
		vec4 wave = fronts[i];
		float t = wave.y - delay;
		vec2 q = p - vec2(wave.x,0.011);
		float d = abs(q.x) - 1.12*t*(1.37 - 0.37*t) + wobble*0.027;
		float fade = wave.z*smoothstep(0.0,0.071,t)*(1.0 - smoothstep(0.21,1.0,t));
		float h = q.y + 0.056*sin(d*9.0) + 0.012*wobble;
		float reach = bell((d + 0.14)*3.44);
		float arc = (0.32*bell(h*146.0) + 0.18*bell(h*29.0))*reach;
		float rim = (bell(d*37.0) - 0.71*bell((d+0.052)*35.0))*bell(q.y*6.7);
		float column = bell((q.x + q.y*0.32 + 0.044*t)*11.0)*bell((q.y-0.094)*6.1);
		float lens = rim + column*(0.51*sin(33.0*q.y - 11.0*t) + 1.16*wobble);
		float light = arc*(0.62 + 0.72*wobble) + 0.094*column;
		crest += vec3(lens,light,light*wave.w)*fade;
	}
	return crest;
}

// Analytic derivatives of a smooth random index of refraction. The value
// and its first two derivatives meet at every lattice boundary. Differencing
// screen pixels here would make the strength depend on window resolution.
vec2 index_gradient(vec2 p) {
	vec2 base = (floor(p) + 0.5)/128.0;
	vec2 e = vec2(1.0/128.0,0.0);
	float a = textureLod(turbulence,base,0.0).r;
	float b = textureLod(turbulence,base+e.xy,0.0).r;
	float c = textureLod(turbulence,base+e.yx,0.0).r;
	float d = textureLod(turbulence,base+e.xx,0.0).r;
	vec2 f = fract(p);
	vec2 k = f*f*f*(10.0 + f*(6.0*f - 15.0));
	vec2 slope = 30.0*f*f*(f-1.0)*(f-1.0);
	return slope*(vec2(b-a,c-a) + k.yx*(d-c-b+a));
}

// Small-angle ray march. Each slice sees the ray bent by nearer air.
// Upwelling plumes have a hot core with a cooler rim. Their anisotropy
// changes with height, from horizontal sheets to tall, wind-sheared cells.
vec2 through_air(vec2 p, vec2 curl, float heat, float boundary, vec3 flow) {
	vec2 slope = vec2(0.0);
	vec2 path = vec2(0.0);
	// Only the weights depend on altitude. Applying a height-dependent
	// spatial frequency to the accumulated advection would stretch the
	// same eddy further on every pass, eventually aliasing into lines.
	vec2 updraft = vec2(-0.042*flow.y,-0.098*flow.z);
	vec2 crosswind = vec2(-0.128*flow.y,-0.037*flow.z);
	vec2 weight = normalize(vec2(1.0-0.87*boundary,0.14+boundary));
	mat2 basis = mat2(vec2(0.8,0.6),vec2(-0.6,0.8));
	for (int i=0; i<10; i++) {
		float j = float(i);
		float s = (j+0.5)*0.1;
		vec2 q = p*(0.68 + 0.61*s) + path;
		q += (0.027 + 0.033*s)*curl;
		vec2 plume = q + updraft*(0.68 + 0.83*s);
		vec2 layer = q + crosswind*(1.26 - 0.73*s);
		vec2 a = index_gradient(basis*(vec2(17.4,11.2)*plume) + j*vec2(19.47,35.71))*basis;
		vec2 b = index_gradient(basis*(vec2(9.8,34.7)*layer) + j*vec2(41.3,7.9) + 53.2)*basis;
		vec2 g = weight.x*vec2(1.03,0.76)*a + weight.y*vec2(0.89,1.05)*b;
		slope += 0.0057*heat*g;
		path += slope*0.10;
		basis *= mat2(vec2(0.6,-0.8),vec2(0.8,0.6));
	}
	return path;
}

// Buoyant pockets swell and roll out at the top as they leave the
// ground. Bend rays with the gradient of the cap. Adjacent columns get
// different lifetimes so a wave climbs one minaret at a time.
vec2 thermals(vec2 p, vec2 curl, vec3 flow) {
	float x = p.x + 0.32*p.y - flow.y*0.052 + 0.022*curl.x;
	float lane = (x+0.271)*5.34;
	vec2 lens = vec2(0.0);
	for (int i=-1; i<=1; i++) {
		float k = floor(lane) + float(i);
		vec4 seed = cells(vec2(k,32.0));
		float t = flow.z*(0.177 + 0.102*seed.y) + seed.z;
		vec4 parcel = cells(vec2(k,floor(t)));
		float age = fract(t);
		float energy = smoothstep(0.0,0.23,age)*(1.0-smoothstep(0.591,0.998,age));
		float height = age*(0.277 + 0.093*parcel.g) - 0.031;
		vec2 scale = vec2(0.031 + 0.018*seed.w,0.022 + 0.017*parcel.b)*(0.84 + 0.946*age);
		float stem = (lane-k-0.216-0.568*parcel.x)/5.34;
		vec2 q = vec2(stem,p.y-height+0.014*curl.y)/scale;
		q.x += 0.36*sin(q.y + age*4.7 + seed.x*6.28);
		float cap = q.y + 0.585*q.x*q.x;
		vec2 grad = vec2(q.x*(1.0+1.17*cap),cap);
		float density = exp(-0.818*q.x*q.x-1.35*cap*cap);
		density *= 1.0 - smoothstep(0.156,0.226,abs(stem));
		lens += grad*density*energy*(0.54+0.69*parcel.a);
	}
	return lens;
}

vec3 convection(vec2 p, vec3 flow) {
	float h = abs(p.y);
	vec2 moving = p - vec2(flow.y*0.042,flow.z*0.083);
	vec2 roll = cells(moving*vec2(6.9,9.3)).rg - 0.5;
	vec2 q = moving + vec2(0.065,0.041)*roll;
	vec2 curl = roll + 0.48*(cells(q*vec2(12.1,19.3)).ba - 0.5);
	float draft = cells(vec2(q.x*13.5,q.y*2.83)).a;
	float ceiling = 0.163 + 0.16*draft + 0.044*curl.x;
	float plume = 1.0 - smoothstep(ceiling-0.11,ceiling+0.146,h);
	float skin = bell(h*12.3);
	float glow = (0.253 + 0.747*exp(-h*6.51))*(0.47+0.89*draft);
	float gain = (0.789 + 0.574*activity.x + 0.128*activity.z + 0.683*heat_front(p))*(1.0-0.24*night);
	float heat = gain*(glow*plume + 0.141*skin);
	heat *= (p.y > 0.0 ? 1.0 : 0.64 + 0.36*skin);
	if (h > 0.49) {
		return vec3(0.0,0.0,curl.x);
	}
	vec2 offset = through_air(p,curl,heat,skin,flow);
	if (p.y > -0.117 && p.y < 0.47) {
		float cap = smoothstep(-0.117,-0.031,p.y)*(1.0-smoothstep(0.304,0.47,p.y));
		offset += thermals(p,curl,flow)*vec2(0.019,0.032)*gain*cap;
	}
	// Vortices entrained in the rising column. At grazing incidence a
	// small change of altitude can move the image by several storeys.
	vec2 eddy = p + 0.033*curl + 0.44*offset;
	vec2 fine = cells(eddy*vec2(32.0,51.0)-vec2(1.11*flow.y,3.31*flow.z)).gb-0.5;
	vec2 lace = cells((eddy+fine*0.009)*vec2(76.0,113.0)-vec2(flow.y*2.9,flow.z*6.87)).ar-0.5;
	float lift = p.y + curl.y*0.025 + offset.y*0.20;
	float shiver = cells(vec2(q.x*28.0 - 0.43*flow.y,lift*167.0 - 5.7*flow.z)).g - 0.5;
	float wisps = cells(vec2(q.x*13.8 + flow.y*0.44,lift*95.0 - 1.79*flow.z)).r - 0.5;
	offset *= inversesqrt(1.0 + dot(offset,offset)*1520.0);
	offset += heat*(vec2(0.0073,0.0046)*fine + 0.0036*lace);
	offset += heat*(vec2(0.0032,0.0096)*shiver + vec2(0.0084,0.0051)*wisps)*(0.29 + 0.86*skin);
	return vec3(offset, curl.x + fine.y*0.19);
}

// Near grazing incidence two rays can reach the viewer, one upright and
// one turned back by the hot layer. The lower branch compresses in depth.
vec2 optical_path(vec2 p, vec2 bend, float front, vec3 flow) {
	p += bend;
	p.y += front * 0.017;
	p.x += front * 0.008;
	if (p.y < 0.0) {
		float depth = -p.y;
		vec2 gust = vec2(flow.y, flow.x);
		vec2 pocket = cells(p*vec2(13.0, 43.0) + gust*vec2(-0.45, 0.39)).rg - 0.5;
		vec2 q = p + pocket*vec2(0.018,0.0027);
		vec2 bands = cells(q*vec2(23.0, 208.0) + gust*vec2(-1.14, 0.91)).ba - 0.5;
		vec2 fine = cells(q*vec2(51.0, 638.0) + gust*vec2(-2.4, 2.6)).rg - 0.5;
		vec2 ripple = 0.88*pocket + bands*0.59 + fine*0.32;
		float drift = smoothstep(0.014,0.152,depth);
		p.y = depth*(1.43 + depth*4.46 + 0.117*suspension);
		p += ripple*vec2(0.021,0.019)*(0.28 + 0.91*drift + 0.52*activity.y);
	}
	return p;
}

// Dust lifted from the flats makes even empty hot air visible. Sample
// overlapping sheets at different depths. Edge-on filaments catch the low
// sun and drift faster than the broad, cooler body of a plume.
vec3 suspended_sand(vec3 scene, vec2 p, vec2 bend) {
	if (p.y < -0.186 || p.y > 0.324) {
		return scene;
	}
	float heat = heat_front(p);
	float reach = 0.078 + 0.071*heat + 0.028*activity.x;
	vec2 q = p + 0.67*bend;
	vec2 gust = vec2(0.065*clock.y,0.068*rise);
	vec2 roll = cells((q-gust)*vec2(7.6,8.4)).rg-0.5;
	q += vec2(0.066,0.023)*roll;
	float scatter = 0.0;
	float mantle = 0.0;
	for (int i=0; i<8; i++) {
		float z = (float(i)+0.5)*0.125;
		vec2 sheet = q - gust*(0.36 + 0.88*z);
		sheet.x += p.y*(0.39 + 0.47*z);
		vec2 fluid = sheet*vec2(14.9,7.94) + vec2(14.3,5.8)*float(i);
		vec2 eddy = cells(fluid).ba - 0.5;
		vec2 warped = fluid*2.41 + 1.72*eddy + vec2(0.0,0.181*rise);
		float fine = cells(warped).g-0.5;
		float edge = cells(warped*2.19 + 0.76*fine).a-0.5;
		float v = eddy.x + 0.52*fine + 0.243*edge;
		float h = (q.y + z*0.091 - 0.032 - 0.071*eddy.y)/reach;
		float layer = smoothstep(0.096,0.64,v)*bell(h*1.6);
		scatter += layer*(0.71 + 1.12*fine + 0.44*edge);
		mantle += layer;
	}
	float light = bell((p.x-key_light().x)*2.02);
	float amount = (0.54 + 0.814*heat + 0.32*activity.y)*bell((p.y+0.012)*7.41);
	amount *= smoothstep(-0.186,-0.114,p.y)*(1.0-smoothstep(0.236,0.324,p.y));
	vec3 ochre = mix(vec3(0.92,0.42,0.161),vec3(0.118,0.496,0.785),night);
	vec3 flash = mix(vec3(1.0,0.742,0.375),vec3(0.341,0.86,1.0),night);
	vec3 air = mix(ochre,flash,0.72*light);
	float veil = 1.0 - exp(-mantle*amount*0.21);
	return mix(scene,air,veil) + flash*scatter*amount*(0.079 + 0.069*light);
}

// Sunlit grains drift downwind and lift off the dunes at different depths.
float dust(vec2 p, vec2 velocity, float density, float pixel) {
	vec2 grid = (p - velocity*clock.yx)*density;
	vec4 seed = cells(floor(grid) + 7.0);
	vec2 local = fract(grid) - 0.5 - (seed.xy - 0.5)*0.68;
	float phase = seed.z*54.0 + clock.x*(0.6 + seed.w);
	local.y -= 0.095*sin(phase);
	float d = length(local*vec2(0.87,1.0)) / density;
	float size = 0.00044 + 0.00093*seed.w;
	float grain = 1.0 - smoothstep(max(size - pixel,0.0), size + pixel, d);
	float lift = 0.56 + 0.44*cos(phase*2.3);
	return (grain + 0.28*bell(d*196.0))*lift*smoothstep(0.55,1.0,seed.z);
}
