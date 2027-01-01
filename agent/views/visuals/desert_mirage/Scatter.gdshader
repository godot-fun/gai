shader_type canvas_item;
render_mode unshaded, blend_disabled;

// This screen is the offscreen sky. The real desktop is only ever sampled
// by DesertMirage, after both paths through the air have been resolved.
#include "res://agent/views/visuals/desert_mirage/Atmosphere.gdshaderinc"

uniform float sky_scale;
uniform sampler2D vista : hint_screen_texture, repeat_disable, filter_linear_mipmap;

// Integrate light along the projected path back to the sun. Interrupting the
// path with a mast, tower or cloud casts a moving shadow through the haze.
vec3 shafts(vec2 p, vec2 uv, float grain) {
	vec2 sun = key_light();
	float r = length(sun - p);
	if (r < 0.05 || r > 0.69 || p.y > 0.61) {
		return vec3(0.0);
	}
	vec2 dir = (p - sun) / r;
	vec2 start = sky_uv(sun + dir*min(mix(0.105,0.071,night),0.67*r));
	vec2 step_ray = (uv - start)/24.0;
	float direct = 0.0;
	float energy = 0.0;
	float lod = max(0.0,log2(0.00088*float(textureSize(vista,0).x)/sky_bounds.z));
	for (int i=0; i<24; i++) {
		vec2 sample_uv = start + step_ray*(float(i) + grain);
		vec3 c = textureLod(vista,sample_uv,lod + 0.038*float(i)).rgb;
		float light = dot(c,vec3(0.45,0.51,0.04));
		float transmission = smoothstep(0.182,0.86,light);
		direct = (direct + 0.158*smoothstep(0.72,1.0,light))*(0.59 + 0.41*transmission);
		energy += direct;
	}
	float streaks = cells(dir*17.0 + vec2(clock.x*0.081,0.0)).g;
	streaks += 0.63*cells(dir*57.3 + vec2(0.0,clock.y*0.168)).r;
	float edge = smoothstep(0.055,0.209,r)*(1.0 - smoothstep(0.23,0.626,r));
	float scatter = (energy*0.0034 + 0.12*direct)*(0.42 + 0.93*streaks);
	return mix(vec3(1.0,0.65,0.336),vec3(0.268,0.693,1.0),night)*edge*scatter*(light_theme ? 0.56 : 1.0);
}

void fragment() {
	vec2 p = sky_bounds.xy + UV*vec2(1.0,-1.0)*sky_bounds.zw;
	float noise = fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(0.06711056,0.00583715))));
	vec3 image = textureLod(vista,SCREEN_UV,0.0).rgb;
	float pixel_lod = log2(sky_scale);
	vec3 near = textureLod(vista,SCREEN_UV,1.63 + pixel_lod).rgb;
	vec3 middle = textureLod(vista,SCREEN_UV,3.55 + pixel_lod).rgb;
	vec3 far = textureLod(vista,SCREEN_UV,5.4 + pixel_lod).rgb;
	vec3 haze = max(vec3(0.0),0.27*near + 0.36*middle + 0.37*far - image);
	vec3 glow = haze*mix(vec3(0.40,0.258,0.185),vec3(0.39,0.32,0.38),night);
	glow += airglow()*smoothstep(0.65,0.96,far.g)*0.098;
	glow += shafts(p,SCREEN_UV,noise);
	image += glow*(1.0 - 0.75*image);
	COLOR = vec4(image + (noise - 0.5)/255.0,1.0);
}
