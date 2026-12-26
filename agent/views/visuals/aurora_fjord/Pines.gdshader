shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/aurora_fjord/FjordCommon.gdshaderinc"

// RG contain coverage-weighted bark and snow. A is silhouette coverage.
vec4 over(vec4 behind, vec2 surface, float coverage) {
	return mix(behind, vec4(surface, 0.0, 1.0), coverage);
}

// Project fractured boulders over the snow bed. Thin, slanted facets
// remain exposed below rounded caps of snow on the upper faces.
vec4 boulders(vec4 bank, vec2 p, float width, float key, vec2 detail) {
	float u = p.x / width;
	for (int i=-1; i<=1; i++) {
		float cell = floor(u) + float(i);
		vec4 seed = cell_seeds(vec2(cell,key));
		vec2 d = vec2(u-cell-0.23-0.54*seed.x, p.y/width + 0.255 - 0.456*seed.z);
		d /= vec2(0.31 + 0.52*seed.y, 0.134 + 0.346*seed.w);
		d.y += d.x * (1.24*seed.x-0.74);
		vec2 face = abs(d + vec2(0.29,-0.37)*d.yx);
		float shape = 0.62*max(face.x,face.y) + 0.38*length(d);
		float rim = 1.0 - shape + 0.22*detail.x + 0.143*detail.y;
		if (rim < -0.041) continue;
		float plane = d.y + 0.17*d.x + 0.31*detail.x + 0.46*detail.y;
		float direct = clamp(0.23 + 0.64*plane + 0.28*d.x,0.0,1.0);
		float seam = noise2(d*vec2(4.0,8.0) + 0.23*detail.x + key);
		float granite = (0.034 + 0.171*direct)*(0.56 + 0.51*seed.x + 0.67*detail.y);
		granite *= 0.52 + 0.71*seam;
		float ice = smoothstep(0.28,0.55,plane+0.38*(seed.z-0.5));
		float snow = ice * (0.18+0.42*direct+0.11*seam) * (0.53+0.42*seed.y);
		snow += 0.12*direct*smoothstep(0.58,0.83,seam+detail.y);
		// Snow blown against the foot buries the lower facets.
		float foot = d.y + 0.21*d.x + 0.32*detail.x + 0.15*detail.y;
		float burial = smoothstep(-0.86,-0.40,foot);
		float edge = 0.0014 / width;
		bank = over(bank,vec2(granite,snow),smoothstep(-edge,edge,rim)*burial);
	}
	return bank;
}

vec4 bank_surface(vec2 p, bool west) {
	float key = west ? 20.0 : 17.0;
	float slope = west ? 0.201 - p.x*0.33 : 0.151 - p.x*0.268;
	if (p.y > slope + 0.095) return vec4(0.0);
	slope += 0.041 * (noise2(vec2(p.x*8.6,key)) - 0.5);
	float lip = slope + 0.017 * (noise2(vec2(p.x*33.0,key)) - 0.5);
	vec2 q = p + key;
	float drift = noise2(q*vec2(18.7,37.2));
	float grain = noise2(q*vec2(95.4,126.0));
	float chips = noise2(q*vec2(293.0,386.0));
	float gap = lip-p.y + 0.004*(grain-0.5);
	float cover = smoothstep(-0.0016,0.0016,gap);
	float shadow = 0.29+0.65*drift+0.16*grain+0.095*chips;
	float light = 0.366*exp(-max(0.0,gap)*53.0);
	light += 0.18*smoothstep(0.53,0.92,drift+0.34*grain);
	float snow = (0.123+light)*shadow;
	vec4 bank = vec4(0.048*shadow,snow,0.0,1.0)*cover;
	vec2 detail = vec2(grain,chips)-0.5;
	vec2 r = vec2(p.x,p.y-slope);
	bank = boulders(bank,r+vec2(0.0,0.030),0.086,key,detail);
	bank = boulders(bank,r+vec2(0.0,0.061),0.047,key+11.0,detail);
	bank = boulders(bank,r+vec2(0.0,0.108),0.141,key+20.0,detail);
	bank = boulders(bank,r+vec2(0.0,0.157),0.092,key+44.0,detail);
	bank = boulders(bank,r+vec2(0.0,0.048+0.13*p.x),0.029,key+22.0,detail);
	// Thin out the loose stones as the headland drops out of the frame.
	return bank * (1.0-smoothstep(0.594,0.623,p.x));
}

void fragment() {
	bool west = UV.x < bank_split(UV.y);
	vec2 uv = west ? UV : 1.0-UV;
	COLOR = bank_surface(vec2(uv.x*BANK_WIDTH,1.0-uv.y),west);
}
