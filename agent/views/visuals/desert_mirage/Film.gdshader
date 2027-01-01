shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Resolve the photographic image in its own viewport. RGB holds highlight
// detail, alpha is inverse depth. No panel or glyph goes through this lens.
#include "res://agent/views/visuals/desert_mirage/Atmosphere.gdshaderinc"

uniform sampler2D plate : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec2 resolution;
uniform vec3 projection;

vec3 develop(vec3 encoded) {
	return encoded*inversesqrt(max(vec3(0.045),1.0-encoded*encoded));
}

float luma(vec3 color) {
	return dot(color,vec3(0.253,0.684,0.063));
}

// Focus moves to the observer when the inversion obscures the skyline.
// Integrate an elliptical aperture in radiance space. Reject nearer objects
// when defocusing the far field so the traveller keeps a clean silhouette.
vec3 aperture(vec2 uv, vec4 source, float focus) {
	float radius = abs(source.a-focus)*(0.00098 + 0.00291*focus)*projection.z;
	vec3 center = develop(source.rgb);
	if (radius < 0.27) {
		return center;
	}
	vec2 pupil = vec2(0.81,1.12)*radius/resolution;
	float weight = 1.0;
	vec3 exposure = center*center;
	vec2 dir = vec2(0.0,1.0);
	for (int i=0; i<18; i++) {
		vec2 shift = pupil*dir*sqrt((float(i)+0.73)/18.0);
		vec4 tap = textureLod(plate,uv+shift,0.0);
		float gate = 1.0 - smoothstep(0.06,0.43,tap.a-source.a);
		vec3 sample_rgb = develop(tap.rgb);
		exposure += gate*sample_rgb*sample_rgb;
		weight += gate;
		dir = mat2(vec2(-0.737369,0.675490),vec2(-0.675490,-0.737369))*dir;
	}
	return mix(center,sqrt(exposure/weight),smoothstep(0.27,1.48,radius));
}

// Halation lives on the dark side of a bright edge. The long horizontal
// streak is collected from highlights in the actual frame, including lamps.
vec3 diffusion(vec2 uv, vec3 original, float lod) {
	vec3 a = develop(textureLod(plate,uv,lod+1.47).rgb);
	vec3 b = develop(textureLod(plate,uv,lod+3.82).rgb);
	vec3 c = develop(textureLod(plate,uv,lod+5.81).rgb);
	vec3 warm = mix(vec3(0.142,0.051,0.022),vec3(0.027,0.066,0.129),night);
	vec3 halation = warm*max(vec3(0.0),0.39*a+0.47*b+0.14*c-original);
	halation += 0.091*max(vec3(0.0),c-0.56);
	vec3 streak = vec3(0.0);
	for (int i=1; i<=12; i++) {
		float x = float(i)/12.0;
		vec2 d = vec2((0.002+0.122*x*x)*projection.z/resolution.x,0.0);
		vec3 left = develop(textureLod(plate,uv-d,lod+0.93+2.37*x).rgb);
		vec3 right = develop(textureLod(plate,uv+d,lod+0.93+2.37*x).rgb);
		streak += max(vec3(0.0),left*left-0.72) + max(vec3(0.0),right*right-0.72);
	}
	return halation + vec3(0.0046,0.0063,0.0089)*streak;
}

// The broad lens reflections follow the projected light, including during
// a dolly. Meter the visible disc after clouds, towers and sails occlude it.
vec3 lens_light(vec2 uv, float lod) {
	vec2 source = (key_light()-camera.xy)*vec2(1.0,-1.0)*camera.z;
	float high = smoothstep(-0.096,0.082,key_light().y);
	vec2 lamp = (projection.xy + projection.z*source)/resolution;
	vec3 sample_rgb = develop(textureLod(plate,lamp,lod+5.65).rgb);
	float exposed = smoothstep(0.39,0.964,luma(sample_rgb))*high;
	vec2 plane = (uv-0.5)*resolution/projection.z;
	vec2 axis = (lamp-0.5)*resolution/projection.z;
	vec2 r = plane - axis;
	float d = length(r);
	vec3 haze = mix(vec3(1.0,0.558,0.157),vec3(0.216,0.681,1.0),night);
	float spread = bell(d*2.86);
	float beam = bell(r.y*137.0) + 0.38*bell(r.y*573.0);
	vec3 flare = haze*(0.067*spread + 0.095*bell(r.x*1.86)*beam);
	// Faint internal reflections on the opposite side of the lens.
	float arc = length((plane+axis*1.69)*vec2(1.0,0.856));
	float rim = bell((arc-0.143)*68.0);
	flare += vec3(0.78,0.27,0.084)*(0.060*bell(arc*6.44) + 0.029*rim);
	vec2 ghost = (plane+axis*2.81)*vec2(1.0,0.73);
	flare += vec3(0.014,0.054,0.058)*(1.0-smoothstep(0.013,0.041,length(ghost)));
	flare += vec3(0.15,0.062,0.026)*bell(length((plane + axis*0.79)*vec2(1.0,0.76))*54.0);
	return flare*exposed*mix(1.0,0.46,night)*(light_theme ? 0.55 : 1.0);
}

// Shallow focus turns nearby suspended grains into small glowing apertures.
// Keep each particle inside its cell for the full duration of its travel.
float defocus_dust(vec2 p, float scale, float speed, float focus) {
	vec2 grid = (p-vec2(0.062*clock.y,0.017*rise)*speed)*scale;
	vec4 seed = cells(floor(grid)+vec2(scale,5.0));
	float beat = 6.283*seed.z + rise*(0.57 + seed.x);
	vec2 flutter = vec2(0.039*sin(beat),0.081*cos(1.71*beat));
	vec2 q = fract(grid)-0.5-0.514*(seed.xy-0.5)-flutter;
	float radius = (0.015 + 0.064*seed.w)*(1.0 - 0.417*focus);
	float d = length(q*vec2(1.0,0.787))/radius;
	float glint = 0.39*bell(d*0.57) + 0.67*bell((d-0.79)*2.49);
	glint += 0.37*bell(d*3.12);
	float blink = pow(0.5 + 0.5*sin(beat*2.0),2.7);
	return (0.09 + 0.79*blink)*glint*smoothstep(0.67,1.0,seed.z);
}

vec3 grade(vec3 color, vec2 frame) {
	float lum = luma(color);
	float shadow = 1.0 - smoothstep(0.064,0.57,lum);
	vec3 dye = mix(vec3(0.83,1.011,1.12),vec3(0.86,0.99,1.025),night);
	color *= mix(vec3(1.034,1.014,0.985),dye,shadow);
	color = mix(vec3(lum),color,0.974);
	// Broad toe, a steep midrange and a soft shoulder on bright skies.
	vec3 x = max(vec3(0.0),color-0.012);
	vec3 film = x*(1.458*x+0.376)/(x*(0.99*x+0.32)+0.581);
	film += (1.0 - smoothstep(0.56,1.0,film))*vec3(0.011,0.017,0.027);
	float radius = dot(frame,frame);
	float falloff = smoothstep(0.085,0.536,radius);
	return film*(1.0 - falloff*(light_theme ? 0.102 : 0.256));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float lod = log2(projection.z/1080.0);
	float thickness = heat_front(vec2(0.06,0.15));
	float rack = smoothstep(0.57,0.972,thickness);
	float focus = mix(0.04,0.823,rack);
	vec4 source = textureLod(plate,uv,0.0);
	vec3 scene = aperture(uv,source,focus);
	scene += diffusion(uv,scene,lod)*(light_theme ? 0.52 : 1.0);
	scene += lens_light(uv,lod);
	vec2 frame = (uv*resolution - projection.xy)*vec2(1.0,-1.0)/projection.z;
	vec2 near = frame/(1.0+2.4*(camera.z-1.0)) + camera.xy*2.39;
	float dust_light = defocus_dust(near,6.64,1.41,focus) + 0.41*defocus_dust(near,12.4,1.13,focus);
	float rim = 1.0 - smoothstep(0.0,0.216,frame.y);
	scene += vec3(1.0,0.615,0.163)*dust_light*rim*(0.314 + 0.254*activity.y);
	vec3 photo = grade(scene,uv-0.5);
	float salt = fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(0.06711056,0.00583715))));
	vec2 grain_uv = (floor(FRAGCOORD.xy)+0.5)/128.0;
	float dust = textureLod(turbulence,grain_uv + floor(clock.x*24.0)*vec2(43.0,17.0)/128.0,0.0).b;
	COLOR = vec4(photo + (salt-0.5)*0.009 + (dust-0.5)*0.013,1.0);
}
