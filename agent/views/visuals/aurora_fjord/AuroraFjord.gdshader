shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D mountains : repeat_disable, filter_linear;
uniform float radiance;
uniform float pulse;
uniform float detail;
uniform float ember;
uniform int star_count;
uniform vec4 tool_stars[8]; // origin, flight progress (negative while held), error

#include "res://agent/views/visuals/aurora_fjord/FjordCommon.gdshaderinc"
#include "res://agent/views/visuals/aurora_fjord/Mist.gdshaderinc"
#include "res://agent/views/visuals/aurora_fjord/Moonlight.gdshaderinc"

varying flat vec2 lunar_position;
varying vec2 peak_uv;

void vertex() {
	lunar_position = moon_position();
	peak_uv = mountain_uv(UV*vec2(1.0,shore_line));
}

float cloud_noise(vec2 p) {
	return 0.56 * noise2(p) + 0.29 * noise2(p * 2.17 + 13.0) + 0.15 * noise2(p * 4.73);
}

float glint(vec2 d) {
	d = abs(d);
	return exp(-dot(d,d) * 0.45) + 0.6 * exp(-min(d.x,d.y) * 2.0 - max(d.x,d.y) * 0.24);
}

float faint_stars(vec2 p, float frequency, float pixel) {
	vec2 grid = p*frequency;
	vec4 seed = cell_seeds(floor(grid));
	if (seed.r < 0.45) return 0.0;
	vec2 d = (fract(grid)-0.08-0.84*seed.gb)/frequency;
	float radius = max(0.46*pixel,0.00029);
	float power = smoothstep(0.45,1.0,seed.r);
	return exp(-dot(d,d)/(radius*radius))*power;
}

vec3 star_field(vec2 p, float pixel, vec3 sky, float moon_r) {
	float transmission = star_visibility(p.y,sky,moon_r);
	if (transmission <= 0.0) return vec3(0.0);
	vec3 light = vec3(0.39,0.51,0.64)*faint_stars(p+0.34,61.0,pixel);
	// A complex of luminous dust and dim, unresolved stars lies behind
	// the high curtain. The dust lanes are darkest near the galactic plane.
	vec2 band = vec2(p.x,p.y + p.x*0.348 - 0.46);
	if (abs(band.y) < 0.29) {
		vec2 axis = band*vec2(7.0,17.0);
		float plume = noise2(axis);
		float knot = noise2(2.29*axis+0.87*plume);
		float wisp = noise2(5.31*axis+vec2(0.47,plume));
		float dust = noise2(12.48*axis+plume+knot+0.5);
		float grain = noise2(26.1*axis+2.1*wisp);
		float v = band.y+0.087*(plume-0.5)+0.042*(knot-0.5)+0.021*(wisp-0.5);
		float centre = exp(-v*v*129.0);
		float gap = v+0.026*(dust-0.5)+0.021*(grain-0.5);
		float rift = exp(-gap*gap*1040.0) * smoothstep(0.22,0.65,0.63*knot+0.37*wisp);
		float density = 0.54*plume+0.56*knot+0.41*wisp+0.32*dust+0.28*grain;
		float gas = centre*(1.0-0.93*rift)*density*density;
		vec3 cloud = mix(vec3(0.053,0.074,0.125),vec3(0.142,0.101,0.067),centre*knot);
		light += gas*cloud;
		light += (0.29*centre+0.58*gas)*faint_stars(p-0.81,145.0,pixel);
	}
	// Keep the wings in the panorama even when the display resolves the core.
	light += (1.43-detail)*star_cores(p,pixel);
	return light*transmission;
}

vec3 meteor(vec2 d, float progress, vec3 tint) {
	float t = max(0.0, progress);
	vec2 dir = vec2(-0.88, 0.475);
	vec2 head = d - dir * 0.54 * t * t;
	if (abs(head.x) > 0.36 || abs(head.y) > 0.22) return vec3(0.0);
	float tail = -dot(head,dir);
	float width = abs(dot(head, vec2(dir.y,-dir.x)));
	float streak = exp(-width * 1200.0 - max(0.0,tail) * 20.0)
		* smoothstep(-0.002, 0.001, tail) * (1.0 - smoothstep(0.0, 0.005, tail - 0.54*t*t));
	float core = glint(head * 435.0) + 0.38 * exp(-length(head) * 90.0);
	float power = progress < 0.0 ? 0.86 + 0.22 * sin(5.0*time_s) : 1.6;
	return tint * (power * core + streak * smoothstep(0.0, 0.18, t)) * (1.0 - smoothstep(0.6, 1.0, t));
}

vec3 shooting_stars(vec2 uv, vec2 aspect) {
	vec3 light = vec3(0.0);
	for (int i = 0; i < star_count; i++) {
		vec4 star = tool_stars[i];
		light += meteor((uv - star.xy) * aspect, star.z, mix(ICE, vec3(1.0, 0.32, 0.14), star.w));
	}
	if (pulse > 0.0 && ember < 0.01) {
		// A staggered pair follows the leading edge of the final brightening.
		float run = (1.0 - pulse) * 1.47;
		light += meteor((uv - vec2(0.54,0.048)) * aspect, run, ICE) * smoothstep(0.0,0.21,run);
		float late = max(0.0, run - 0.34);
		light += meteor((uv - vec2(0.84,0.08)) * aspect, late, vec3(1.0,0.86,0.63)) * smoothstep(0.0,0.22,late);
	}
	float cycle = time_s * 0.105;
	float flight = fract(cycle) * 6.4;
	if (flight < 1.0) {
		vec2 start = vec2(0.32 + 0.62 * hash(vec2(floor(cycle), 19)), 0.035);
		light += meteor((uv-start) * aspect, flight, ICE) * smoothstep(0.0, 0.2, flight);
	}
	return light;
}

// A moving eddy twists the low edge of the arc. Fade the displacement to
// zero before the next cell so each fold can evolve independently.
vec2 shear(vec2 p, float t) {
	const float spacing = 1.16;
	float front = (p.x-0.071*t+0.078*sin(0.42*t))/spacing;
	float id = floor(front+0.5);
	vec4 seed = cell_seeds(vec2(id,47.0));
	float phase = TAU*seed.x;
	vec2 q = vec2(spacing*(front-id),p.y-0.228);
	q.x += 0.072*sin(0.36*t+phase);
	q.y -= 0.064*sin(0.42*t+phase);
	float r2 = dot(q,q);
	float angle = (1.55+0.65*sin(0.48*t+phase))*exp(-(26.0+12.0*seed.b)*r2);
	angle *= 1.0-smoothstep(0.13,0.224,r2);
	float s = sin(angle);
	float c = cos(angle);
	return p+mat2(vec2(c-1.0,s),vec2(-s,c-1.0))*q;
}

// XY are heights above two nearby edges of the same luminous sheet.
// Z measures the second curtain. W follows the arc around the folds.
vec4 curtain_folds(vec2 p, float t) {
	vec2 q = shear(p,t);
	float drift = 0.058*sin(5.21*q.x-0.41*t)+0.021*sin(11.0*q.x+0.36*t);
	float u = q.x+drift;
	float front = 4.64*q.x+0.266*t+1.76+2.49*drift;
	float arch = 0.211+0.094*sin(front)+0.035*sin(9.56*u+0.49*t);
	float billow = 10.4*u-0.55*t+0.77*sin(5.63*q.x+0.49*t);
	float v = arch-q.y+0.021*sin(billow);

	// Displace each side of the arc in opposite directions. Narrow folds
	// open and close as the long swell overtakes the smaller pleats.
	float sweep = 0.05+0.033*cos(6.1*u-0.41*t);
	float s = u-sweep*v*inversesqrt(0.0051+v*v);
	float curl = 14.0*s+0.45*t-0.88*sin(5.76*u-0.47*t);
	float pleat = 27.35*s-0.37*t+0.96*sin(curl);
	float lobe = 0.54+0.44*sin(6.1*u+0.52*t);
	float kink = 0.006*sin(51.0*s+0.82*t+1.53*sin(pleat));
	float foot = v+0.043*sin(curl)+0.014*sin(pleat)+kink;
	float inner = v+0.042*sin(curl+1.12*lobe)+0.010*sin(pleat+1.9*lobe)-0.017+lobe*kink;
	float gap = 0.068+0.071*sin(5.42*p.x-0.49*t)+0.029*cos(8.7*u+0.51*t);
	float branch = 0.61*v+0.39*(0.244-p.y)+gap
		+ 0.036*sin(curl+1.07)-0.032*cos(7.9*s-0.38*t)+0.011*cos(28.0*s-0.43*t);
	return vec4(foot,inner,branch,s);
}

// The luminous lower fringe can fold back on itself, but the individual
// streamers stay roughly aligned with the local magnetic field.
vec3 near_curtain(vec2 band, float x, float t, float cyan, float pixel, float envelope) {
	float h = dot(band,vec2(0.75,0.25));
	if (h <= -0.108) return vec3(0.0);

	// Excitation sweeps along the curtain faster than the rays drift.
	// Light at higher altitudes picks up the same surge a little later.
	float z = max(0.0,h);
	float local_time = t-4.27*z;
	float u = x-0.014*t+0.012*sin(11.8*x-0.47*local_time+1.17*sin(6.0*x+0.26*t));
	u += 0.0037*sin(32.3*x-0.65*t+1.47*cos(8.4*x+0.36*t))+0.034*z*sin(6.7*x+0.29*t);
	float flow = x-0.071*local_time+0.034*sin(8.07*x-0.53*local_time);
	float pulse_wave = sin(9.7*flow-0.38*local_time+1.68*sin(4.7*x+0.41*t));
	float surge = smoothstep(-0.27,1.0,pulse_wave);
	float bundle = noise2(vec2(flow*15.7,0.29*t-z));

	// Let hardware linear filtering resolve the two finest scales. As their
	// spacing falls below a pixel, fade their squared and cubed intensities
	// to their averages to avoid a brightness change or shimmer.
	float fibre = noise2(vec2(u*55.3,t*0.51-0.9*z+17.3));
	float ray = cell_seeds(vec2(u*184.0,t*0.49+z*0.84)).r;
	float fine = cell_seeds(vec2(u*374.0,t*0.63-z*0.69)).r;
	float threads = mix(ray*ray,0.287,smoothstep(0.0013,0.0046,pixel));
	float wisps = mix(fine*fine*fine,0.181,smoothstep(0.001,0.0024,pixel));

	float energy = (0.57+0.61*surge)*(0.59+0.78*bundle);
	float strands = 0.56+0.61*threads+0.41*wisps;
	float emission = energy*strands*(0.49+0.92*fibre);
	float extinction = 6.83+6.43*(1.0-fibre)-1.78*threads-0.83*surge;

	// Combine both edges before applying the height-dependent color.
	// The band gets brighter and thinner where the edges coincide.
	vec2 edges = band+0.010*(fibre-0.5)+0.006*(bundle-0.5);
	float shaft = dot(smoothstep(vec2(-0.015),vec2(0.035),edges),vec2(0.71,0.29))*exp(-z*extinction);
	vec2 outline = exp(-abs(edges-0.009)*vec2(73.0,84.0));
	float core = dot(outline,vec2(0.74,0.46));
	float haze = exp(-abs(h)*15.3);

	vec3 mint = mix(vec3(0.064,1.0,0.38),vec3(0.012,0.648,1.0),cyan);
	float violet = smoothstep(0.028,0.220,z*(1.32-0.48*bundle));
	vec3 upper = mix(mint,vec3(0.64,0.179,1.0),violet*0.86);
	vec3 light = upper*shaft*(0.247+0.953*emission);
	float glow = (0.49+0.67*energy)*(0.84+0.32*fibre);
	light += mint*(0.224*haze+0.365*core)*glow;
	light += vec3(0.53,0.61,0.50)*0.136*core*energy;
	float level = 0.49+0.38*envelope+0.21*noise2(vec2(5.38*x,0.25*t));
	return light*level*smoothstep(-0.108,-0.031,h);
}

// The secondary sheet opens and closes behind the active band. Its
// rippled edge is more pronounced than its softly diffusing upper veil.
vec3 middle_curtain(float h, float x, float t, float cyan) {
	if (h <= -0.087) return vec3(0.0);
	float u = x-0.037*t+0.021*sin(9.12*x-0.46*t+2.7*h);
	float bundle = noise2(vec2(17.8*u-0.31*t,0.18*t));
	float rays = cell_seeds(vec2(98.4*u+0.06*t,0.43*t+4.9)).r;
	float z = max(0.0,h);
	float curtain_glow = smoothstep(-0.029,0.018,h)*exp(-z*(10.5-3.4*bundle));
	float tail = exp(-abs(h)*30.0)*smoothstep(-0.087,-0.041,h);
	vec3 hue = mix(vec3(0.032,0.982,0.526),vec3(0.067,0.578,1.0),cyan);
	vec3 tint = mix(hue,vec3(0.54,0.16,1.0),smoothstep(0.014,0.19,h));
	return tint*(curtain_glow*(0.27+0.41*bundle+0.57*rays)+0.254*tail);
}

// Only a broad glow and one layer of rays resolve at this distance.
vec3 distant_curtain(float x, float y, float t) {
	float v = x+0.063*sin(5.74*x+0.17*t)+0.023*cos(11.63*x-0.34*t);
	float h = 0.329+0.071*sin(4.48*v-0.218*t)+0.044*cos(9.66*v+0.285*t)+0.011*sin(16.3*v-0.319*t)-y;
	if (h <= -0.063) return vec3(0.0);
	float threads = cell_seeds(vec2(77.0*x+1.27*t,0.23*t)).g;
	float rear = (0.168+0.086*cos(6.2*v+0.34*t))*(0.72+0.64*threads);
	vec3 tint = mix(vec3(0.061,0.734,0.881),vec3(0.541,0.173,1.0),smoothstep(0.002,0.141,h));
	return tint*rear*exp(-max(0.0,h)*9.2)*smoothstep(-0.063,0.012,h);
}

vec3 aurora(vec2 p, float pixel) {
	const float horizon = 0.56;
	if (p.y >= horizon) return vec3(0.0);
	// Start with an open fold above the moon. Wind integrates the changing
	// speed of the display, keeping all three layers continuous.
	float t = wind+15.23;
	float y = p.y-0.22;
	float x = (p.x-view_aspect*0.52)*(1.0-0.38*y)+0.901+0.079*y;
	x += y*y*(0.67*sin(3.3*p.x+0.24*t)+0.28*sin(6.1*p.x-0.26*t));
	vec4 sheet = curtain_folds(vec2(x,p.y),t);

	float u = mix(x,sheet.w,0.118);
	float surge = 0.5+0.5*sin(7.41*sheet.w-0.52*t+0.91*cos(4.72*x-0.32*t));
	float tone = 0.405+0.39*sin(4.39*sheet.w+0.35*t);
	float footprint = max(pixel,0.84*fwidth(u));
	vec3 lights = near_curtain(sheet.xy,u,t,tone,footprint,surge);
	float mid = 0.24+0.26*(1.0-surge);
	lights += middle_curtain(sheet.z,1.17*mix(x,sheet.w,0.093)+9.0,t*0.77,0.27+tone*0.51)*mid;
	lights += distant_curtain(x,p.y,t);

	// Ease the completion pulse in and carry it along the curved path.
	float power = 0.752+0.36*radiance;
	if (pulse > 0.0) {
		float progress = 1.0-pulse;
		float path = p.x+0.47*(sheet.w-x)+0.38*max(0.0,sheet.x);
		float d = path-progress*view_aspect;
		power += 0.72*pulse*smoothstep(0.0,0.12,progress)*exp(-d*d*9.8);
	}
	return lights * power * (1.0-smoothstep(0.43,horizon,p.y));
}

// Forward scattering in thin cloud is whitest close to the bright limb.
// The broad blue component extends into the sky past the wisps of ice.
vec3 moonlight(vec3 sky, vec2 d, float pixel) {
	float r = length(d);
	if (r >= 0.46) return sky;
	float radius = dawn ? 0.038 : MOON_RADIUS;
	float disc = 1.0-smoothstep(radius-pixel*0.62,radius+pixel*0.62,r);
	vec3 body = vec3(1.0,0.97,0.84);
	if (disc > 0.0 && !dawn) body = moon_color(d/radius,pixel/radius);
	if (disc >= 1.0) return body;

	float edge = max(r-radius,0.0);
	float side = dawn ? 1.0 : illuminated_limb(d/max(radius,r));
	float bloom = exp(-edge*135.0);
	float halo = 1.0/(1.0 + 13.0*edge + 239.0*edge*edge);
	float haze = 1.0/(1.0+80.0*r*r);
	vec2 air = d*vec2(9.0,34.0) - vec2(0.029*time_s,0.0);
	float ice = cloud_noise(air+2.7*noise2(air*0.43));
	float cloud = 0.99 + 0.62*(ice-0.395) + 0.23*mist;
	vec3 diffusion = dawn ? vec3(1.0,0.59,0.29) : vec3(0.365,0.65,1.0);
	vec3 pearl = dawn ? vec3(1.0,0.84,0.55) : vec3(0.74,0.90,1.0);
	vec3 flux = diffusion * (0.36*haze*cloud);
	flux += pearl * (0.47*halo*cloud*(0.62+0.38*side));
	flux += vec3(1.0,0.974,0.89)*0.26*bloom*(0.1+0.9*side);
	vec3 light = sky + max(vec3(0.0),1.0-sky)*flux*(1.0-smoothstep(0.26,0.46,r));
	return mix(light,body,disc);
}

vec3 atmosphere(vec2 uv, vec2 aspect, float pixel, vec2 moon) {
	float horizon = smoothstep(-0.18, 0.65, uv.y);
	vec3 night = mix(vec3(0.009, 0.025, 0.103), vec3(0.064, 0.22, 0.34), horizon);
	night += vec3(0.35, 0.17, 0.26) * pow(horizon, 3.0);
	vec3 morning = mix(vec3(0.105, 0.19, 0.50), vec3(1.0,0.67,0.49), horizon);
	vec3 color = dawn ? morning : night;
	vec2 p = uv * aspect;
	vec3 lights = aurora(p, pixel);
	color += lights * (dawn ? 0.60 : 1.0) * (1.0 - 0.21 * mist);
	color = color / (1.0 + max(color - 0.67, vec3(0.0)) * 0.78);
	vec2 offset = (uv-moon)*aspect;
	if (!dawn) color += star_field(p,pixel,color,length(offset));
	color += shooting_stars(uv,aspect);
	color += vec3(0.44, 0.08, 0.04) * ember * horizon;
	color = moonlight(color, offset, pixel);
	// The distant high clouds drift more slowly than the mist by the shore.
	if (p.y <= 0.30) return color;
	vec2 air = vec2(p.x*0.52-mist_time*0.00196,3.11*(1.0-p.y)+0.089*p.x);
	vec2 cloud = textureLod(mist_field,air,0.0).rg;
	float cirrus = 0.44+0.89*(cloud.r-0.5)+0.14*(cloud.g-0.5);
	float altitude = smoothstep(0.30,0.46,p.y);
	vec3 cloud_color = dawn ? vec3(1.0,0.77,0.60) : vec3(0.51,0.50,0.76);
	color = mix(color, cloud_color, altitude * smoothstep(0.5,0.86,cirrus) * (0.23 + mist * 0.24));
	return color;
}

// Height follows the projected terrain. Use the distance of the first
// visible surface to cut off each bank at the intervening ridges.
vec3 valley_cloud(vec3 scene, float x, float h, float depth, float dx) {
	if (h >= 0.663 || depth <= 0.048) return scene;
	float t = mist_time;
	float slope = abs(x-0.52);
	float u = (x-0.5)*clamp(view_aspect*0.56,0.79,1.58)+0.5;
	float back_light = exp(-dx*dx*19.0);
	vec3 tint = dawn ? vec3(1.0,0.833,0.717) : mix(vec3(0.363,0.559,0.75),vec3(0.613,0.773,0.929),back_light);
	// The higher layer passes behind even the most distant treeline.
	if (h > 0.105 && depth > 0.272) {
		float level = 0.237+0.415*slope+0.038*sin(16.44*x-0.071*t);
		vec3 mass = vapour(vec2(1.496*u-0.0065*t+0.17,0.72*h+0.51),t*0.85);
		float height = (h-level-0.072*mass.y)*10.82;
		float bank = smoothstep(0.272,0.455,depth)*smoothstep(0.105,0.175,h)*(1.0-smoothstep(0.56,0.663,h));
		scene = through_mist(scene,tint,mass,height,(0.757+0.357*mist)*bank);
	}
	// The lower current runs through the woods and scatters the window light.
	if (h < 0.366) {
		float level = 0.066+0.229*slope+0.022*cos(25.4*x-0.12*t);
		vec3 pool = vapour(vec2(1.123*u-0.0089*t+0.51,0.79*h-0.364),t*1.14);
		float height = (h-level-0.069*pool.y)*(11.73-1.45*mist);
		float bank = smoothstep(0.048,0.205,depth)*(1.0-smoothstep(0.26,0.366,h));
		if (!dawn) {
			vec2 street = (vec2(x,h)-VILLAGE_CENTER)*vec2(19.8,12.2);
			tint = mix(tint,vec3(1.0,0.703,0.4),0.66*exp(-dot(street,street)));
		}
		scene = through_mist(scene,tint,pool,height,(0.944+0.393*mist)*bank);
	}
	return scene;
}

void fragment() {
	vec2 uv = UV * vec2(1.0, shore_line);
	vec2 aspect = vec2(view_aspect, 1.0);
	float pixel = fwidth(uv.y);
	vec2 footprint = fwidth(peak_uv);
	vec4 land = vec4(0.0);
	if (peak_uv.y >= 0.0) land = sample_surface(mountains, peak_uv, footprint);
	// An uncovered ray crosses the entire valley. BA stores complementary
	// depth weights on land, plus light from the windows in B.
	float path = 1.0-land.a;
	land.a = ground_cover(land);
	land.b = max(land.b-path,0.0);
	vec3 scene = vec3(0.0);
	if (land.a < 1.0) scene = atmosphere(uv, aspect, pixel, lunar_position);
	float relief = 0.0;
	if (land.a > 0.0) {
		// Recover the material at partially covered silhouette pixels.
		land.rgb /= land.a;
		// Mountain channels describe reflectance, atmospheric depth and lights.
		vec3 shadow = dawn ? vec3(0.104,0.142,0.218) : vec3(0.008,0.021,0.045);
		vec3 haze_color = dawn ? vec3(0.98,0.76,0.65) : vec3(0.24,0.34,0.51);
		float distance_fog = land.g * (1.0 + 0.5*mist);
		vec3 snow = mix(shadow + snow_tint()*land.r,haze_color,distance_fog);
		relief = land.a * land.r * (1.0-distance_fog);
		float windows = land.b * (1.14 + 0.22*sin(uv.x*172.0 + time_s));
		snow += WARM * windows * (dawn ? 0.42 : 1.0);
		scene = mix(scene,snow,land.a);
	}
	scene = valley_cloud(scene,peak_uv.x,1.0-peak_uv.y,path,uv.x-lunar_position.x);
	// The reflection reads RGB. A identifies the contribution of the slopes.
	COLOR = vec4(scene,relief);
}
