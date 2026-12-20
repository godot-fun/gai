// The dragon and the foreground veil see the very same moving cloud banks.
// Their finer filaments travel faster than the slowly undulating background.
uniform sampler2D vapor : repeat_enable, filter_linear;
uniform vec4 weather; // viewport, time, reciprocal design scale
uniform vec4 wind; // dragon head in screen pixels, radius, strength
uniform vec4 cloud_bank; // centre in screen pixels, density, light within the bank
// x = 0 in flight, 1 for a glimpse of the face, 2 for a rolling back.
// yzw carry yaw, gaze and blink, or the phase and height of a swell.
uniform vec4 glimpse;
uniform vec4 eddies; // two points on the silhouette where cloud folds over the scales
const float GLANCE = 1.0;
const float CREST = 2.0;

vec3 cloud_field(vec2 point) {
	vec2 p = (point - weather.xy * 0.5) * weather.w;
	float t = weather.z;
	// Part the bank at the snout. Two curled edges pass on either side.
	vec2 d = (point - wind.xy) / max(wind.z, 1.0);
	float gust = exp2(-dot(d, d) * 0.87) * wind.w;
	p -= (d * 66.0 + vec2(d.y, -d.x) * 45.0) * gust;
	vec2 drift = vec2(0.021, -0.004) * t;
	float roll = textureLod(vapor, p * vec2(0.00063, 0.00104) - drift, 0.0).r - 0.5;
	vec2 bent = p + vec2(104.0, 104.0) * roll;
	bent.y += 48.0 * sin(p.x * 0.005 + p.y * 0.007 - t * 0.39);
	vec2 flow = bent * vec2(0.00078, 0.00221) - drift * 2.25;
	float cloud = textureLod(vapor, flow, 0.0).r;
	float thread = textureLod(vapor, 2.75 * flow + vec2(t * 0.053, cloud * 0.23), 0.0).r;
	float bank = 0.5 + 0.5 * cos(bent.y * 0.017 + roll * 3.8 - t * 0.23);
	float density = 0.53 * cloud + 0.34 * bank + 0.13 * thread + roll * 0.39 - 0.15 * gust;
	float cover = smoothstep(0.435, 0.74, density);
	float billow = 0.0;
	vec2 local = (point - cloud_bank.xy) * weather.w;
	if (cloud_bank.z > 0.0 && abs(local.x) < 634.0 && abs(local.y) < 416.0) {
		// The denser bank stays at the bend, even as the dragon flies on
		// behind it. Let wind shear the wisps across its silver lining.
		vec2 q = local / vec2(313.0, 147.0);
		float fold = 0.0;
		vec2 swirl = vec2(0.0);
		if (glimpse.x > 0.0) {
			vec4 gaps = (point.xyxy - eddies) * weather.w;
			vec4 r = gaps / vec4(157.0, 103.0, 157.0, 103.0);
			vec2 weight = exp2(-1.35 * vec2(dot(r.xy, r.xy), dot(r.zw, r.zw)));
			fold = max(weight.x, weight.y);
			vec2 trail = weight.x * gaps.xy - weight.y * gaps.zw;
			swirl = vec2(-trail.y, trail.x);
		}
		if (glimpse.x == CREST) {
			// The bank slopes up on both flanks of the arch. Curl the wisps
			// back over the scales as the swell breaks through its surface.
			q.x *= 0.79;
			q.y += 0.33 * glimpse.z * sin(2.7 * q.x + glimpse.y);
		}
		float curl = exp2(-1.75 * dot(q, q)) * (0.32 + 0.38 * cloud_bank.w);
		vec2 spun = local + curl * vec2(-local.y, local.x) + swirl;
		spun.y += 20.0 * sin(0.014 * local.x - t * 0.53 + 2.3 * roll) + 44.0 * roll;
		vec2 wisps = spun * vec2(0.00086, 0.00139) + cloud_bank.xy / weather.xy - drift;
		float puff = textureLod(vapor, wisps, 0.0).r;
		float silk = textureLod(vapor, wisps * 2.67 + 0.08 * puff - drift, 0.0).r;
		q.y += 0.22 * sin(local.x * 0.014 + roll * 2.2 - 0.57 * t) + 0.27 * roll;
		float depth = 1.13 - dot(q, q) * 0.79 + (puff - 0.5) * 1.86 + (silk - 0.5) * 0.91;
		if (glimpse.x > 0.0) {
			depth = max(depth, fold * (1.66 + (silk - 0.5) * 1.62 + roll * 0.95) - 0.5);
		}
		billow = cloud_bank.z * smoothstep(-0.36, 1.31, depth);
		thread = mix(thread, 0.57 * puff + 0.43 * silk, billow);
		cover = max(cover, billow * 0.88);
	}
	return vec3(cover, thread, billow);
}
