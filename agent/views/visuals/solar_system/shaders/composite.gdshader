shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D portrait_map : filter_linear, repeat_disable;
uniform float separation = 0.0;
uniform vec2 ndc_scale;
uniform vec3 motion;
uniform vec4 sun;
uniform float glare;
uniform vec4 eruption;
uniform vec4 glint;
uniform vec4 diamond; // direction and exposure at second and third contact
varying vec4 tint;

// The transparent MSAA viewport already carries coverage in RGB. Premultiply only the
// inherited tint so the layer fades correctly without darkening translucent edges twice.
void vertex() {
	tint = vec4(COLOR.rgb * COLOR.a, COLOR.a);
}

void fragment() {
	vec4 scene = texture(TEXTURE, UV);
	if (separation > 0.0) {
		vec4 subject = texture(portrait_map, UV);
		float strength = smoothstep(0.0, 0.36, separation);
		float exposure = 1.0 - smoothstep(0.18, 1.0, separation);
		if (subject.a < 1.0) {
			// Pull the distant field out of focus while holding the subject sharp at the
			// same projection. Only sample the circular aperture during a lens change.
			vec2 aperture = TEXTURE_PIXEL_SIZE * clamp(0.012 / TEXTURE_PIXEL_SIZE.y, 5.0, 15.0);
			vec2 ray = vec2(1.0, 0.0);
			const mat2 turn = mat2(vec2(-0.73737, 0.67549), vec2(-0.67549, -0.73737));
			vec4 background = scene;
			for (int i = 1; i <= 16; i++) {
				ray = turn * ray;
				background += texture(TEXTURE, UV + aperture * ray * separation * sqrt(float(i) / 16.0));
			}
			subject += background * (exposure * (1.0 - subject.a) / 17.0);
		}
		scene = mix(scene, subject, strength);
	}
	vec2 screen = (UV * 2.0 - 1.0) * vec2(1.0, -1.0) * ndc_scale;
	if (dot(motion, motion) > 0.0000001) {
		// Screen-space velocity of a nearby fragment under translation. The
		// sky is drawn separately, so distant stars never share its exposure.
		vec2 span = (motion.xy + screen * motion.z) * vec2(0.5, -0.5) / ndc_scale;
		span /= max(1.0, length(span / TEXTURE_PIXEL_SIZE) / 7.0);
		scene *= 0.25;
		for (int i = 1; i <= 3; i++) {
			vec2 offset = span * (float(i) / 3.0);
			scene += (texture(TEXTURE, UV - offset) + texture(TEXTURE, UV + offset)) * (0.25 - 0.0625 * float(i));
		}
	}
	if (glare > 0.0) {
		vec3 ray = normalize(vec3(screen, -1.0));
		float r = length(cross(ray, sun.xyz)) / sun.w;
		vec2 aperture = (screen + sun.xy / sun.z) / sun.w;
		float aureole = exp(-r * r * 0.58);
		float line = exp(-abs(aperture.y) * 21.0 - abs(aperture.x) * 0.31);
		float fog = exp(-r * 0.54);
		vec3 glow = vec3(1.0, 0.77, 0.39) * (0.22 * aureole + 0.36 * line);
		glow += vec3(1.0, 0.55, 0.26) * fog * 0.49;
		scene.rgb += (1.0 - scene.rgb) * min(glow * glare, vec3(1.0));
	}
	if (eruption.w > 0.0 && eruption.z < -0.05) {
		vec2 offset = (screen + eruption.xy / eruption.z) / min(ndc_scale.x, ndc_scale.y);
		float r = length(offset);
		float impulse = exp(-r * 7.6);
		float core = exp(-r * r * 116.0);
		float streak = exp(-abs(offset.y) * 94.0 - abs(offset.x) * 1.9);
		vec3 bloom = vec3(1.0, 0.43, 0.13) * impulse + vec3(1.0, 0.88, 0.58) * (0.82 * core + 0.53 * streak);
		scene.rgb += (1.0 - scene.rgb) * min(vec3(1.0), bloom * eruption.w);
	}
	if (glint.w > 0.0 && glint.z < -0.05) {
		vec2 d = (screen + glint.xy / glint.z) / min(ndc_scale.x, ndc_scale.y);
		float beam = exp(-abs(d.y) * 111.0 - abs(d.x) * 2.6);
		float halo = exp(-length(d) * 6.5);
		float spikes = exp(-abs(d.x + d.y * 0.42) * 162.0 - abs(d.y) * 7.1);
		vec3 light = vec3(0.27, 0.65, 1.0) * (halo + beam + 0.42 * spikes);
		scene.rgb += (1.0 - scene.rgb) * min(light * glint.w, vec3(1.0));
	}
	if (diamond.w > 0.0 && diamond.z < 0.0) {
		vec2 xy = (screen + diamond.xy / diamond.z) / sun.w;
		float r = length(xy);
		float core = exp(-r * r * 91.0);
		float spike = exp(-abs(xy.y) * 101.0 - abs(xy.x) * 1.8);
		spike += exp(-abs(xy.x - 0.26 * xy.y) * 90.0 - abs(xy.y) * 5.0);
		float bloom = exp(-r * 4.1);
		vec3 contact = vec3(1.0, 0.73, 0.41) * bloom + vec3(0.66, 0.81, 1.0) * spike;
		contact += vec3(1.0, 0.99, 0.86) * core * 2.15;
		scene.rgb += min(contact * diamond.w, vec3(1.0)) * (1.0 - scene.rgb);
	}
	COLOR = scene * tint;
}
