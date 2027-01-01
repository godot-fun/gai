shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/desert_mirage/Atmosphere.gdshaderinc"
#include "res://agent/views/visuals/desert_mirage/Air.gdshaderinc"
#include "res://agent/views/visuals/desert_mirage/Palace.gdshaderinc"
#include "res://agent/views/visuals/desert_mirage/Salt.gdshaderinc"
#include "res://agent/views/visuals/desert_mirage/Dunes.gdshaderinc"

uniform vec2 resolution;
uniform vec4 shutter; // travel of time, wind, updraft and pressure during exposure
uniform vec3 projection;
uniform sampler2D horizon : repeat_disable, filter_linear;

// A small bundle of rays resolves the footprint of a pixel after the
// refraction. It gets long and thin near a fold. The distribution follows
// that axis without blurring perpendicular details on a tower.
vec3 refract_horizon(vec2 uv, vec2 bend, vec2 trail, float height, float pixel) {
	vec2 dx = clamp(dFdx(uv),vec2(-0.013),vec2(0.013));
	vec2 dy = clamp(dFdy(uv),vec2(-0.024),vec2(0.024));
	vec3 center = vec3(0.0);
	if (height > 0.29) {
		vec2 a = 0.25*(dx + dy);
		vec2 b = 0.25*(dx - dy);
		center = 0.25*(textureLod(horizon,uv+a,0.0).rgb + textureLod(horizon,uv-a,0.0).rgb
			+ textureLod(horizon,uv+b,0.0).rgb + textureLod(horizon,uv-b,0.0).rgb);
		if (height >= 0.42) {
			return center;
		}
	}
	float hot = exp(-abs(height)*11.0);
	vec2 prism = vec2(1.0,-1.0)*bend/sky_bounds.zw;
	vec2 blur = (0.038 + 0.91*hot)*max(pixel,0.00067)/sky_bounds.zw;
	vec3 light = vec3(0.0);
	// A concentric aperture with paired samples. A weak dispersion of
	// warm and cool light is visible at steep gradients only.
	vec2 dir = vec2(0.9839,0.1787);
	for (int i=0; i<8; i++) {
		float radius2 = (float(i)+0.5)/8.0;
		vec2 v = dir*sqrt(radius2);
		float t = 0.5*fract(3.0*radius2)*(i%2==0 ? 1.0 : -1.0);
		vec2 aperture = 0.42*(v.x*dx + v.y*dy) + blur*v + trail*t;
		vec2 spectral = prism*0.063;
		vec3 r = textureLod(horizon,uv+aperture+spectral,0.0).rgb;
		vec3 b = textureLod(horizon,uv-aperture-spectral,0.0).rgb;
		light += mix(r,b,vec3(0.22,0.50,0.78));
		dir = mat2(vec2(-0.737369,0.675490),vec2(-0.675490,-0.737369))*dir;
	}
	return mix(light/8.0,center,smoothstep(0.29,0.42,height));
}

void fragment() {
	float unit = projection.z;
	float pixel = 1.0 / (unit*camera.z);
	vec2 frame = (UV*resolution - projection.xy)*vec2(1.0,-1.0)/unit;
	vec2 p = frame/camera.z + camera.xy;
	vec3 flow = vec3(clock.xy,rise);
	vec3 air = convection(p,flow);
	vec3 wave = pressure(p,air.z,0.0);
	vec2 ray = optical_path(p,air.xy,wave.x,flow);
	// A second traversal estimates the velocity of each refracted ray.
	// Limit the footprint where a ray crosses the fold. No previous
	// frame is retained, so there is no trail when the camera stops.
	vec2 trail = vec2(0.0);
	if (abs(p.y) < 0.42) {
		vec3 earlier = flow-shutter.xyz;
		vec3 before = convection(p,earlier);
		float crest = pressure(p,before.z,shutter.w).x;
		vec2 travel = ray - optical_path(p,before.xy,crest,earlier);
		travel *= inversesqrt(1.0+dot(travel,travel)*30400.0);
		trail = travel*vec2(1.0,-1.0)/sky_bounds.zw;
	}
	vec3 scene = refract_horizon(sky_uv(ray),air.xy,trail,p.y,pixel);
	if (p.y < 0.0) {
		scene = inferior_image(scene,p,ray,pixel);
		scene = flats(scene, p, activity.z, pixel);
	}
	vec3 fire = mix(vec3(1.0,0.56,0.19), vec3(1.0,0.095,0.041), min(1.0,wave.z*1.8));
	scene += fire*wave.y*(0.57 + air.z*0.22);
	scene += inversion(p, air.z);
	scene = suspended_sand(scene,p,air.xy);
	// The nearby sand moves faster than the distant shore. Record the
	// inverse depth of the visible surface for the lens, including the
	// outline of the traveller where it cuts across the reflected sky.
	float push = 1.0 + 1.51*(camera.z-1.0);
	vec2 track = vec2(1.88*camera.x,0.094*(1.0/push-1.0)+0.41*camera.y);
	vec2 foreground = frame/push + track;
	float focus_depth = 0.0;
	if (foreground.y < 0.0) {
		float left = -projection.x/(unit*push) + track.x;
		scene = sand(scene,foreground,1.0/(unit*push),max(-0.525,left+0.185),focus_depth);
	}
	float near = dust(foreground, vec2(0.062,0.018), 17.0, pixel);
	float far = dust(p, vec2(0.024,0.006), 42.0, pixel);
	float drift = 0.15 + 0.85*bell((p.y + 0.112)*5.0);
	scene += vec3(1.0,0.71,0.29)*(near + 0.48*far)*drift*(0.59 + activity.y*0.55 + wave.y);

	// Preserve highlight detail through the 8-bit compatibility framebuffer.
	scene = max(scene,vec3(0.0));
	COLOR = vec4(scene*inversesqrt(1.0+scene*scene),focus_depth);
}
