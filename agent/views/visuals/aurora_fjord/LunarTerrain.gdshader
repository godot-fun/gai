shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/aurora_fjord/FjordCommon.gdshaderinc"

// A stereographic chart keeps craters circular on the ground. Projection
// onto the visible hemisphere will foreshorten them near the limb.
float basin(vec3 n, vec2 centre, float radius) {
	vec3 origin = vec3(centre,sqrt(1.0-dot(centre,centre)));
	return length(n-origin)/radius;
}

// Bowl, raised rim and central uplift of a single impact.
float excavation(float r) {
	float wall = 1.0-smoothstep(0.46,1.02,r);
	float lip = 1.0-smoothstep(0.015,0.27,abs(r-0.97));
	float peak = 1.0-smoothstep(0.014,0.32,r);
	return -wall + 0.47*lip + 0.40*peak;
}

// Successive generations of impacts. Large craters have fewer survivors,
// particularly where lava has filled the older basins.
vec2 impacts(vec2 p, float frequency, float density) {
	vec2 cell = p*frequency;
	vec2 tile = floor(cell);
	vec2 local = fract(cell);
	vec2 result = vec2(0.0);
	for (int i=-1; i<=1; i++) {
		for (int j=-1; j<=1; j++) {
			vec2 offset = vec2(float(i),float(j));
			vec4 seed = cell_seeds(tile+offset+frequency);
			if (seed.a > density) continue;
			float radius = 0.093 + 0.333*seed.z*seed.z;
			float r = length(local-offset-0.1-0.8*seed.xy)/radius;
			if (r > 1.54) continue;
			float floor_height = excavation(r);
			result.x += radius*floor_height/frequency;
			result.y += 0.154*floor_height + 0.036*(1.0-smoothstep(0.6,1.48,r));
		}
	}
	return result;
}

// Young bright ejecta radiate from a few impacts. Use a direction vector
// rather than a wrapped angle, so there is no seam in a fan of rays.
vec2 ejecta(vec2 p, vec2 centre, float radius, float spread) {
	vec2 delta = p-centre;
	float d = length(delta);
	vec2 axis = delta/max(d,0.0001);
	float fan = noise2(17.0*axis + centre*83.0 + p*2.9);
	float streak = noise2(46.0*axis + p*3.2);
	float r = d/radius;
	float rays = pow(0.56*fan+0.44*streak,4.0);
	float fade = (0.56+0.44*noise2(p*31.0)) * exp(-d/spread);
	float fresh = 1.0-smoothstep(0.81,2.16,r);
	return vec2(radius*excavation(r),1.41*rays*fade+0.18*fresh+0.24*excavation(r));
}

void fragment() {
	vec2 p = (UV-0.5)*4.2;
	float r2 = 0.25*dot(p,p);
	vec3 n = vec3(p,1.0-r2)/(1.0+r2);
	// The broad basalt plains on the near side are connected by narrower
	// straits. Their outlines are displaced at progressively finer scales.
	float broad = noise2(p*7.3+12.0);
	float hills = noise2(p*17.0+2.4);
	float rough = noise2(p*44.1);
	float grain = noise2(p*122.0);
	float regolith = noise2(p*241.0);
	vec2 warp = vec2(broad,noise2(p*6.1-1.8))-0.5;
	warp += 0.43*(vec2(hills,noise2(p*18.1+13.6))-0.5);
	vec3 q = normalize(n + vec3(0.164*warp,0.0));
	float west = basin(q,vec2(-0.293,-0.512),0.305);
	west = min(west,basin(q,vec2(-0.598,-0.315),0.254));
	west = min(west,basin(q,vec2(-0.740,-0.121),0.248));
	west = min(west,basin(q,vec2(-0.629,0.087),0.174));
	west = min(west,basin(q,vec2(-0.37,0.237),0.204));
	west = min(west,basin(q,vec2(-0.565,0.425),0.154));
	float east = basin(q,vec2(0.238,-0.435),0.187);
	east = min(east,basin(q,vec2(0.456,-0.149),0.213));
	east = min(east,basin(q,vec2(0.810,-0.311),0.133));
	east = min(east,basin(q,vec2(0.762,0.047),0.17));
	east = min(east,basin(q,vec2(0.523,0.252),0.127));
	// Smaller flooding events break up the boundaries of the older seas.
	west = min(west,basin(q,vec2(-0.392,-0.085),0.106));
	west = min(west,basin(q,vec2(-0.154,0.131),0.091));
	east = min(east,basin(q,vec2(0.628,0.091),0.117));
	east = min(east,basin(q,vec2(0.352,-0.095),0.139));
	west = min(west,basin(q,vec2(-0.34,-0.275),0.155));
	west = min(west,basin(q,vec2(-0.55,-0.06),0.196));
	float edge = min(west,east);
	edge = min(edge,basin(q,vec2(0.022,-0.071),0.084));
	edge += 0.31*(hills-0.5) + 0.29*(rough-0.5) + 0.21*(grain-0.5) + 0.12*(regolith-0.5);
	float mare = 1.0-smoothstep(0.73,1.19,edge);
	// Spilled basalt overlaps in broad, gently folded flows.
	float lava = noise2(p*vec2(3.7,5.9)+warp*0.46-1.5);
	float flow = noise2(p*vec2(13.1,23.2)+warp*1.45);
	float seams = abs(noise2(p*vec2(15.1,36.1)+warp*0.49)-0.5);
	float folds = 1.0-smoothstep(0.005,0.098,seams);
	float highland = 1.0 - 0.72*mare;
	vec2 scars = impacts(p,5.0,0.24) + impacts(p,10.0,0.49) + impacts(p,23.0,0.79);
	scars *= highland;
	scars += ejecta(p,vec2(-0.145,0.807),0.038,0.47);
	scars += ejecta(p,vec2(-0.333,-0.186),0.034,0.275);
	scars += ejecta(p,vec2(-0.925,-0.51),0.026,0.14);
	scars += ejecta(p,vec2(0.083,-1.066),0.029,0.17);
	float rock = 0.45*(hills-0.5)+0.40*(rough-0.5)+0.28*(grain-0.5)+0.21*(regolith-0.5);
	float mountain = 1.0-smoothstep(0.0,0.24,abs(edge-1.12));
	float height = 0.56 - 0.11*mare + 0.058*mountain + 0.203*rock*highland + 5.7*scars.x;
	height += mare*(0.041*lava+0.018*flow+0.012*folds);
	float basalt = 0.19+0.146*(lava-0.36)+0.136*(flow-0.47)+0.08*(hills-0.46);
	float soil = 0.761 - basalt*mare + 0.106*(broad-0.5);
	soil += mare*(0.036*folds - 0.09*smoothstep(0.61,0.97,lava));
	soil += 0.371*rock*(0.47+0.53*highland) + 0.038*mountain;
	COLOR = vec4(height,soil,scars.y+0.25,mare);
}
