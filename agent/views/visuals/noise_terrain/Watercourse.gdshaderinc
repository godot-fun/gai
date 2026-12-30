#include "Valley.gdshaderinc"

// All particles start on the same surveyed lip as the sheet. Unit time is
// the drop to the cloud deck. The mesh continues well below that altitude.
const float DROP = 0.25;

vec2 brink(float channel) {
	return from_survey(vec2(channel,1.41421356-abs(channel)));
}

// A negative height is water only within the sheltered catchment.
// Exposed foothills descend below the river into the cloud deck.
float water_depth(vec2 lip) {
	vec4 bed = textureLod(relief,survey_uv(lip),0.0);
	return max(0.0,-unpack_height(bed.rg))*step(BASIN_SHELTER,bed.a);
}

vec3 streamline(vec2 lip, float channel, float t) {
	float speed = grain(vec2(channel*54.0,8.6));
	vec2 xz = landform(lip);
	xz += vec2(0.7071)*t*(0.072+0.045*speed);
	float drift = grain(vec2(channel*24.0,3.8*t-elapsed*1.47));
	xz += vec2(1,-1)*t*t*(channel*0.065+0.012*(drift-0.5));
	return vec3(xz.x,0.001-DROP*t*t,xz.y);
}

float current() {
	return elapsed*0.84 + flow*0.33;
}
