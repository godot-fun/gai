// The central [-1, 1] watershed sits inside a wider survey. The extra ground
// carries each ridge past the shoreline and down under the cloud deck.
const float SURVEY_RADIUS = 1.5;

vec2 survey_uv(vec2 xz) {
	return xz*(0.5/SURVEY_RADIUS)+0.5;
}

vec2 grid_at(vec2 uv) {
	return (uv*2.0-1.0)*SURVEY_RADIUS;
}

vec2 survey(vec2 xz) {
	return vec2(xz.x-xz.y, xz.x+xz.y) * 0.70710678;
}

vec2 from_survey(vec2 p) {
	return vec2(p.y+p.x,p.y-p.x)*0.70710678;
}
