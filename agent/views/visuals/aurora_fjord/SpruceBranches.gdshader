shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/aurora_fjord/FjordCommon.gdshaderinc"

uniform vec4 trees[14]; // Signed root position, ground level, height, lean.
uniform ivec2 branching;
uniform vec2 field_size;

varying flat vec4 foliage; // Wood or needles, light, vigor, distance along the bough.
varying flat vec2 phase;

// Bend the trunk and its attachment points together.
float crook(float t, float seed) {
	return sin(t*PI) * (0.21*sin(8.7*t+seed) + 0.067*sin(19.0*t+seed));
}

// Project branches from both halves of the crown, drawing the trunk
// between them. Each of the smaller, drooping sprays starts on a bough.
void vertex() {
	int stride = branching.x * branching.y + 1;
	int tree_id = INSTANCE_ID / stride;
	int part = INSTANCE_ID % stride - (stride / 2);
	vec4 tree = trees[tree_id];
	vec2 root = vec2(abs(tree.x),tree.y);
	vec2 stem = vec2(tree.w,1.0) * tree.z;
	vec2 start = root;
	vec2 axis = stem;
	float radius = tree.z * 0.012;
	float key = 19.0 * float(tree_id);
	phase = vec2(key,3.0);
	foliage = vec4(0.0);
	if (part != 0) {
		int index = part > 0 ? part-1 : part+stride/2;
		int limb = index / branching.y;
		int twig = index % branching.y;
		float n = float(limb);
		vec4 seed = cell_seeds(vec2(n,key + sign(float(part))));
		vec4 variety = cell_seeds(vec2(key,7.0));
		vec4 small = cell_seeds(vec2(n+key+87.0,float(twig)));
		float growth = (n + 0.86 * seed.x) * 2.0 / float(branching.x);
		float h = mix(0.134 + 0.153*variety.x,0.992,1.0-pow(1.0-growth,1.19));
		// Short bare remnants of shed branches below the living crown.
		bool bare = limb < 4 && seed.x > 0.23;
		if (bare) h = 0.054 + (0.074 + 0.159*variety.x)*seed.w;
		float crown = 1.0 - h;
		float azimuth = PI * fract(n*0.618 + 0.21*seed.y + variety.w) * sign(float(part));
		float span = (0.011 + (0.167+0.077*variety.y)*pow(crown,0.71))
			* (0.39 + 0.75*seed.z + 0.15*variety.z) * tree.z;
		float droop = -0.37 - 0.45*seed.w + 0.74*h*h - 0.13*sin(azimuth);
		if (bare) {
			span = tree.z*(0.018+0.064*seed.y*seed.y);
			droop = 0.37-0.92*seed.z;
		}
		vec2 bough = vec2(cos(azimuth),droop) * span;
		float vigor = (0.45+0.55*small.w) * (0.44+0.56*seed.z);
		float reach = 0.0;
		axis = bough;
		radius = (0.0037 + 0.013*sqrt(crown)) * tree.z;
		if (twig != 0) {
			reach = (float(twig) - 0.77*small.x) / float(branching.y-1);
			float angle = azimuth + (0.41+0.96*small.y) * (twig%2 == 0 ? 1.0 : -1.0);
			float sag = -0.071 - 1.11*small.z - 0.39*crown + 0.31*reach;
			axis = vec2(cos(angle),sag) * span * (0.51-0.26*reach) * (0.62+0.57*small.w);
			radius *= 1.11 - 0.42*reach;
		}
		start += stem*h + bough*reach;
		start.x += 0.012*tree.z*crook(h,key);
		if (bare) radius = tree.z * (twig == 0 ? 0.0022 : (twig%3 == 1 ? 0.0012 : 0.0));
		vec2 face = vec2(cos(azimuth),sin(azimuth));
		float light = (0.52 + 0.28*face.x + 0.17*face.y + 0.18*h) * (0.6+0.61*seed.x);
		foliage = vec4(bare ? -1.0 : 1.0,light,vigor,reach);
		phase = vec2(37.0*seed.y + 53.0*small.y,41.0*small.x + key);
	}
	vec2 normal = vec2(-axis.y,axis.x) * inversesqrt(max(dot(axis,axis),0.00000001));
	if (normal.y < 0.0) normal = -normal;
	if (part == 0) normal = vec2(1.0,0.0);
	vec2 p = start + axis*UV.x + normal*(2.0*UV.y-1.0)*radius;
	vec2 pos = vec2(p.x/BANK_WIDTH,1.0-p.y);
	VERTEX = (tree.x > 0.0 ? pos : 1.0-pos) * field_size;
}

// Store premultiplied needle and snow brightness. The changing sky palette
// is applied later, so switching themes needs no new geometry.
void fragment() {
	float t = UV.x;
	float y = 2.0*UV.y-1.0;
	float pixel = clamp(fwidth(y)*0.58,0.04,0.8);
	float edge;
	float green;
	float snow = 0.0;
	if (foliage.x < 0.5) {
		if (foliage.x == 0.0) y -= crook(t,phase.x);
		float grain = noise2(vec2(y*6.0,t*58.0)+phase);
		float bark = noise2(vec2(y*13.0,t*142.0)+phase);
		float width = 0.76 - 0.69*t + 0.105*grain;
		edge = width - abs(y);
		float rim = smoothstep(0.09,0.86,y/width);
		green = 0.018 + (0.044+0.15*rim)*(0.27+0.77*grain+0.55*bark);
		snow = 0.22*rim*smoothstep(0.62,0.89,0.64*grain+0.36*bark);
	} else {
		vec2 p = vec2(t,y);
		float needles = noise2(p*vec2(31.0,5.7)+phase);
		float tuft = noise2(p*vec2(8.6,2.1)+phase);
		float breadth = (0.17+0.58*tuft+0.47*needles) * (0.37+0.67*foliage.z);
		float body = breadth * (1.0-t*t*0.88) * (0.49+0.51*smoothstep(0.0,0.21,t));
		float offset = y + 0.14*sin(t*PI) + 0.17*(tuft-0.5);
		edge = body - abs(offset);
		float exposure = foliage.y * (0.54 + 0.57*foliage.w + 0.39*t);
		green = (0.024+0.106*exposure)*(0.44+0.84*needles);
		float cap = smoothstep(0.14,0.64,offset+0.67*tuft+0.23*needles-0.26);
		snow = cap * exposure * (0.38+0.65*tuft);
	}
	float cover = smoothstep(-pixel,pixel,edge);
	COLOR = vec4(green,snow,0.0,1.0) * cover;
}
