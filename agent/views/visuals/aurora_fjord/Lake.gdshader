shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float split;
uniform float detail;
uniform float water_span;
uniform sampler2D landscape : repeat_disable, filter_linear;
uniform sampler2D waves : repeat_enable, filter_linear;

#include "res://agent/views/visuals/aurora_fjord/FjordCommon.gdshaderinc"
#include "res://agent/views/visuals/aurora_fjord/Mist.gdshaderinc"

// Each band specifies spatial frequency, heading and a two-dimensional offset.
// The six wavelengths share one small, seamless spectrum.
const vec4 BANDS[6] = {
	vec4(0.44, 0.25, 0.00, 0.00), vec4(0.98, 2.74, 0.33, 0.42),
	vec4(2.21, 0.06, 0.55, 0.63), vec4(4.53, -0.23, 0.83, 0.35),
	vec4(9.21, 0.24, 0.24, 0.68), vec4(15.73, -2.96, 0.12, 0.96)
};
const float CARRIER = 90.0; // Approximately 14 cycles per tile in Waves.gdshader.
const float FOCAL_LENGTH = 1.29;
const float EYE_HEIGHT = 0.14;

varying flat vec3 motion[6];
varying flat vec2 moon;
varying flat vec3 light_dir;
varying flat float wave_time;

// The packet moves at half the phase velocity of deep water waves. A
// rotation of the two quadrature components makes crests pass through it.
// The phase and the incident light direction are common to the whole lake.
void vertex() {
	moon = moon_position();
	light_dir = normalize(vec3((moon.x-0.5)*view_aspect,EYE_HEIGHT+shore_line-moon.y,FOCAL_LENGTH));
	wave_time = mix(time_s,wind,0.28);
	for (int i = 0; i < BANDS.length(); i++) {
		float phase = 1.08*sqrt(BANDS[i].x)*wave_time;
		motion[i] = vec3(cos(phase),-sin(phase),fract(phase/CARRIER));
	}
}

// Fade each band before its ripples become narrower than two pixels.
// On the far side of the lake whole rows can skip the shortest waves.
vec2 packet(vec2 p, float footprint, int i) {
	vec4 band = BANDS[i];
	float coverage = 1.0-smoothstep(1.15,3.12,CARRIER*band.x*footprint);
	if (coverage <= 0.0) return vec2(0.0);
	vec2 axis = vec2(sin(band.y),cos(band.y));
	mat2 frame = mat2(vec2(axis.y,-axis.x),axis);
	vec2 q = p*frame*band.x + band.zw + vec2(0.0,motion[i].z);
	vec4 pair = textureLod(waves,q,0.0)-0.5;
	vec2 slope = pair.xy*motion[i].x + pair.zw*motion[i].y;
	return frame*slope*coverage;
}

// Reflect the direction to the eye in a height field, then reproject into
// the same landscape that supplies the view above the waterline.
vec2 mirror(vec3 eye, vec3 n, vec2 flat_uv, float aspect) {
	vec3 r = reflect(-eye,n);
	vec2 offset = r.xy/r.z - vec2(-eye.x,eye.y)/(-eye.z);
	return flat_uv + offset*vec2(0.625/aspect,-FOCAL_LENGTH);
}

// Average squared color as a low-cost approximation to linear radiance.
// Only rays near the bright disc need a third sample at the centre.
vec3 reflection(vec2 uv, vec2 blur, float glare) {
	vec2 span = blur*mix(0.7071,1.0,glare);
	vec3 a = textureLod(landscape,uv+span,0.0).rgb;
	vec3 b = textureLod(landscape,uv-span,0.0).rgb;
	vec3 energy = 0.5*(a*a+b*b);
	if (glare > 0.0) {
		vec3 center = textureLod(landscape,uv,0.0).rgb;
		energy = mix(energy,center*center,0.268*glare);
	}
	return sqrt(energy);
}

// Glints come from facets whose normal bisects the incident and viewing
// directions. Integrate over the pixel to keep narrow glints from flashing.
float glitter(vec2 miss, vec2 area, float roughness) {
	const float radius = 0.021;
	// The unresolved short waves spread the highlights farther across
	// the crests than along them. Preserve energy as the spot widens.
	const vec2 ripple_variance = vec2(0.000045,0.00022);
	vec2 variance = radius*radius + area*area + ripple_variance*roughness;
	float peak = radius*radius*inversesqrt(variance.x*variance.y);
	return peak*exp(-dot(miss,miss/variance));
}

// At grazing angles the water reflects more of the sky. The skylight
// retains its color while the rocks and trees pick up the deep blue.
vec3 water_color(vec3 radiance, float cos_incidence, float reflected_y) {
	float fresnel = 0.02+0.98*pow(1.0-clamp(cos_incidence,0.0,1.0),5.0);
	vec3 deep = dawn ? vec3(0.074,0.165,0.253) : vec3(0.005,0.031,0.064);
	float sky = 1.0-smoothstep(0.27,0.47,reflected_y);
	vec3 water = radiance*mix(vec3(0.77,0.91,1.0),vec3(0.92,0.99,1.0),sky);
	return mix(deep,water,0.47+0.46*sqrt(fresnel)+0.171*sky);
}

vec3 lake_color(vec2 screen, float depth, float aspect, float pixel, out float moon_distance) {
	// Project onto the lake plane. The derivative of its distance gives
	// the length of a pixel on the water, independent of the display size.
	float t = wave_time;
	float inv_z = 1.0/(0.47+0.90*depth);
	float x = (screen.x-0.5)*aspect;
	vec2 p = vec2(x,1.59)*inv_z;
	float footprint = 1.59*0.90*inv_z*inv_z*pixel/(1.0-shore_line);

	// Gusts move across the surface more slowly than the individual crests.
	vec2 breeze = p*vec2(1.8,2.3)-vec2(0.045,0.11)*t;
	float gust = smoothstep(0.204,0.782,0.67*noise2(breeze)+0.33*noise2(breeze*vec2(2.1,4.5)+0.13*t));
	vec2 heave = vec2(sin(dot(p,vec2(4.1,6.9))+0.65*t),cos(9.4*p.x-5.1*p.y+0.73*t));
	p += 0.0039*heave;

	vec2 long_waves = packet(p,footprint,0);
	vec2 counterwave = packet(p,footprint,1);
	vec2 chop = packet(p,footprint,2);
	vec2 ripples = packet(p,footprint,3);
	vec2 short_waves = packet(p,footprint,4);
	vec2 fine = packet(p,footprint,5);
	vec2 swell = 0.0021*heave + 0.023*long_waves + 0.029*counterwave + 0.033*chop;
	vec2 detail_waves = 0.034*ripples+0.028*short_waves+0.017*fine;
	float distance_fade = smoothstep(0.0,0.044,depth)*mix(0.35,1.0,smoothstep(0.0,0.57,depth));
	float strength = distance_fade*(0.264+1.208*gust)*(1.0-0.17*mist);
	vec2 slope = strength*(swell+(0.64+0.72*gust)*detail_waves);

	float elevation = depth*(0.735-0.08*depth);
	vec3 eye = normalize(vec3(-x,EYE_HEIGHT+elevation,-FOCAL_LENGTH));
	vec2 plane_uv = vec2(screen.x,shore_line-elevation);
	vec3 normal = normalize(vec3(-slope.x,1.0,-slope.y));
	vec2 reflected = mirror(eye,normal,plane_uv,aspect);
	float blur = 0.0017+0.0081*strength;
	vec2 celestial = (reflected-moon)*vec2(aspect,1.0);
	moon_distance = length(celestial);
	float glare = 1.0-smoothstep(0.012,0.11,moon_distance);
	vec2 spread = vec2(0.105,1.0)*blur + vec2(0.019,0.026)*glare;
	vec3 radiance = reflection(reflected/vec2(1.0,shore_line),spread/vec2(aspect,shore_line),glare);
	vec3 lake = water_color(radiance,dot(eye,normal),reflected.y);
	lake *= 1.0 + 6.3*slope.y + 0.147*(fine.y+short_waves.y)*strength;

	// The short waves break the disc into a trail of glints. The smoother
	// underlying slope carries the wider glow along the same path.
	vec2 capillary = 1.44*swell+0.126*chop+0.158*ripples+0.133*short_waves+0.076*fine;
	float roughness = smoothstep(0.53,0.95,depth);
	vec2 facets = slope+capillary*(0.79+0.45*gust+0.41*roughness);
	vec3 half_vector = eye+light_dir;
	vec2 glint_offset = half_vector.xz+half_vector.y*facets;
	// Take derivatives before restricting the highlight to a narrow strip.
	vec2 area = 0.324*fwidth(glint_offset);
	float dx = abs(screen.x-moon.x)*aspect;
	if (dx < 0.24) {
		float sparkle = glitter(glint_offset,area,roughness);
		vec2 miss = half_vector.xz+half_vector.y*slope;
		float envelope = exp(-dot(miss,miss)/(0.074*0.074));
		float fade = smoothstep(0.09,0.33,depth)*(1.0-smoothstep(0.15,0.24,dx));
		vec3 silver = dawn ? vec3(1.0,0.80,0.47) : vec3(0.88,0.958,1.0);
		lake *= 1.0-0.07*glare;
		lake += silver*fade*(1.0-0.64*lake)*(0.046*envelope+(1.0-0.09*mist)*sparkle);
	}

	// Reuse the warm excess from the actual village windows. Small
	// facets stretch their reflections down from the far shore.
	float village = (reflected.x-0.5)*ridge_span()-(VILLAGE_CENTER.x-0.5);
	if (!dawn && abs(village) < 0.10 && depth < 0.25) {
		vec2 sample_uv = vec2(reflected.x+0.002*counterwave.x,shore_line-elevation*0.61-slope.y*2.31);
		vec3 houses = textureLod(landscape,sample_uv/vec2(1.0,shore_line),0.0).rgb;
		float lights = max(0.0,radiance.r-1.06*radiance.g);
		float flicker = max(0.0,houses.r-1.06*houses.g);
		lake += WARM*(1.54*lights+0.83*flicker);
	}
	return lake;
}

// Composite after reflection, across the waterline. The lake mist can
// obscure both the distant shore and its reflection without being mirrored.
vec3 lake_mist(vec3 scene, vec2 screen) {
	float y = (screen.y-shore_line)*clamp(1.4-0.29*view_aspect,1.0,1.28);
	if (y < -0.064 || y > 0.122) return scene;
	float t = mist_time;
	float x = (screen.x-0.5)*view_aspect;
	float dx = (screen.x-moon.x)*view_aspect;
	float silver = exp(-dx*dx*11.2);
	vec3 tint = dawn ? vec3(1.0,0.86,0.759) : mix(vec3(0.361,0.531,0.687),vec3(0.675,0.84,0.961),silver);
	if (y < 0.037) {
		vec3 bank = vapour(vec2(x*0.535-0.0088*t+0.197,-y*2.73+0.798),t*1.12);
		bank.x = 1.17*bank.x-0.03;
		float height = (0.005-y+0.016*bank.y)*(47.8-6.8*mist);
		float fade = smoothstep(-0.064,-0.033,y)*(1.0-smoothstep(0.012,0.037,y));
		scene = through_mist(scene,tint,bank,height,(0.613+0.137*mist)*fade);
	}
	// Perspective opens up the nearer plumes as they cross the water.
	if (y > -0.003) {
		float spread = 1.0/(1.0+2.05*y);
		float contact = 0.049 + 0.012*sin(6.44*x-0.133*t);
		vec3 wisp = vapour(vec2(0.716*x*spread-0.0134*t+0.306,0.91-2.16*y),t*1.59);
		wisp.x = 1.38*wisp.x-0.096;
		float height = (contact-y+0.043*wisp.y)*(35.1-2.64*mist);
		float fade = smoothstep(-0.003,0.02,y)*(1.0-smoothstep(0.076,0.122,y));
		scene = through_mist(scene,tint,wisp,height,(0.568+0.151*mist)*fade);
	}
	return scene;
}

// Two depth planes of airborne ice crystals, with a different fall speed on each.
float flurries(vec2 p, float density, float t) {
	vec2 grid = p * density - vec2(0.47,0.71) * t;
	vec2 id = floor(grid);
	vec4 seeds = cell_seeds(id);
	float h = seeds.r;
	if (h < 0.68) return 0.0;
	vec2 center = vec2(0.3 + 0.4 * seeds.a, 0.05 + 0.90 * seeds.g);
	center.x += 0.16 * sin(t * 0.93 + h * 17.0);
	vec2 d = fract(grid) - center;
	float shimmer = 0.55 + 0.45 * sin(time_s * 1.41 + h * 191.0);
	return smoothstep(0.68,0.93,h) * exp(-dot(d,d) * 1160.0) * shimmer;
}

float scene_opacity(vec2 screen, float moon_distance) {
	float center = 1.0 - smoothstep(0.16,0.53,length((screen-0.5)*vec2(1.12,1.0)));
	float focal = 1.0 - smoothstep(0.046,0.175,moon_distance);
	return mix(0.98 - 0.51*center,1.0,focal)*(dawn ? 0.83 : 1.0);
}

void fragment() {
	// Map water from the bottom edge so each row lands on a pixel centre.
	// The fractional shore position is still used for the reflected rays.
	float water_y = 1.0 + (UV.y - 1.0) * water_span / (1.0 - split);
	vec2 screen = vec2(UV.x, UV.y < split ? UV.y * shore_line / split : water_y);
	vec2 aspect = vec2(view_aspect, 1.0);
	float pixel = fwidth(screen.y);
	float depth = (screen.y - shore_line) / (1.0 - shore_line);
	float moon_distance;
	vec3 scene;
	if (UV.y >= split) {
		scene = lake_color(screen, depth, aspect.x, pixel, moon_distance);
	} else {
		moon_distance = length((screen-moon)*aspect);
		vec4 panorama = textureLod(landscape,vec2(UV.x,UV.y/split),0.0);
		// Reserve the static part of the shading for the native pass.
		scene = panorama.rgb - panorama.a * detail * snow_tint();
	}
	scene = lake_mist(scene,screen);
	vec2 air = screen * aspect;
	float snowflakes = flurries(air, 18.0, time_s * 0.60) + 0.67 * flurries(air, 8.0, time_s * 0.86);
	snowflakes *= mix(0.38,1.0,smoothstep(0.12,0.74,screen.y));
	scene += vec3(0.83,0.95,1.0) * snowflakes * (0.46 + 0.39 * mist);
	scene *= vignette(screen);
	scene += (hash(floor(FRAGCOORD.xy)) - 0.5) / 180.0;

	// Opacity follows the moon in the sky and along its reflection.
	COLOR = vec4(scene,scene_opacity(screen,moon_distance));
}
