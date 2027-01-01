shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/desert_mirage/Atmosphere.gdshaderinc"
#include "res://agent/views/visuals/desert_mirage/Palace.gdshaderinc"
#include "res://agent/views/visuals/desert_mirage/Nightfall.gdshaderinc"
#include "res://agent/views/visuals/desert_mirage/Cirrus.gdshaderinc"
#include "res://agent/views/visuals/desert_mirage/Sunset.gdshaderinc"
#include "res://agent/views/visuals/desert_mirage/Passage.gdshaderinc"
#include "res://agent/views/visuals/desert_mirage/FataMorgana.gdshaderinc"

void fragment() {
	vec2 p = sky_bounds.xy + UV*vec2(1.0,-1.0)*sky_bounds.zw;
	float pixel = fwidth(p.x);
	vec3 sky = daylight(p,pixel);
	// Depth parallax, from the far cliffs to the flock in front of the city.
	sky = mountains(sky,p-vec2(0.43*camera.x,0.0),pixel);
	sky = passage(sky,p-vec2(0.21*camera.x,0.0),pixel);
	sky = skyline(sky,p,pixel);
	sky = mix(sky, vec3(0.056,0.024,0.079), flock(p+vec2(0.32*camera.x,0.0),pixel)*(0.94-0.41*night));
	COLOR = vec4(sky,1.0);
}
