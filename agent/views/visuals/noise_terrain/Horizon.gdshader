shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "Valley.gdshaderinc"

// Average the mass around each point once, using a disk of survey taps.
// Valleys collect vapour, projecting ridges part it. Store the fraction
// alongside the lighting so the cloud sea follows the foothills.
float land_cover(vec2 xz) {
	float sum = 0.0;
	const int SAMPLES = 24;
	for (int i=0; i<SAMPLES; i++) {
		float angle = float(i)*2.39996323;
		float radius = 0.164*sqrt((float(i)+0.5)/float(SAMPLES));
		vec2 tap = xz+vec2(cos(angle),sin(angle))*radius;
		vec4 terrain = textureLod(relief,survey_uv(tap),0.0);
		// The sheltered lake bed is not an opening in the mountain.
		float height = unpack_height(terrain.rg);
		sum += max(smoothstep(-0.27,0.099,height),smoothstep(0.54,0.96,terrain.a));
	}
	float outside = smoothstep(SURVEY_RADIUS-0.068,SURVEY_RADIUS-0.002,max(abs(xz.x),abs(xz.y)));
	return (1.0-outside)*sum/float(SAMPLES);
}

// Lowest point along each vertical column from which the sun is visible.
// A single bake replaces the shadow march at every sample in the atmosphere.
void fragment() {
	vec2 xz = grid_at(UV);
	float horizon = 0.0;
	float ground = max(0.0,elevation(xz));
	float slope = 0.0;
	float t = 0.004;
	for (int i=0; i<56; i++) {
		vec2 tap = xz+vec2(0.24,-0.971)*t;
		if (max(abs(tap.x),abs(tap.y))>SURVEY_RADIUS) {
			break;
		}
		float h = elevation(tap);
		horizon = max(horizon,h-t*0.68);
		if (t>=0.012) {
			slope = max(slope,(h-ground)/t);
		}
		t = t*1.061+0.005;
	}
	float cloud = grain(xz*vec2(18,10)/SURVEY_RADIUS)*0.26+grain(xz*vec2(7,5)/SURVEY_RADIUS)*0.74;
	COLOR = vec4(horizon,cloud,1.0-smoothstep(0.42,0.86,slope),land_cover(xz));
}
