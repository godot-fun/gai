shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D bounds : repeat_disable, filter_linear;

#include "res://agent/views/visuals/aurora_fjord/HeightField.gdshaderinc"
#include "res://agent/views/visuals/aurora_fjord/FjordCommon.gdshaderinc"

// All rays test the same depths. Only refine the first intersection so
// adjacent rays agree on the visible crest and the snow line.
float ray_depth(float x, float h) {
	int rows = textureSize(bounds,0).y;
	float dz = 1.0 / float(rows*4*BLOCK_SIZE);
	for (int row=0; row<rows; row++) {
		vec4 limits = textureLod(bounds,vec2(x,(float(row)+0.5)/float(rows)),0.0);
		if (all(lessThan(limits,vec4(h)))) continue;
		for (int i=0; i<4; i++) {
			if (limits[i] < h) continue;
			int start = (row*4+i)*BLOCK_SIZE;
			for (int j=1; j<=BLOCK_SIZE; j++) {
				float z = float(start+j)*dz;
				if (altitude(vec2(x,z)) < h) continue;
				float last = z-dz;
				for (int k=0; k<5; k++) {
					float mid = 0.5*(last+z);
					if (altitude(vec2(x,mid)) < h) last = mid;
					else z = mid;
				}
				return z;
			}
		}
	}
	return -1.0;
}

vec3 surface_normal(vec2 p, vec2 step_size) {
	float x = altitude(p + vec2(step_size.x,0.0)) - altitude(p - vec2(step_size.x,0.0));
	float z = altitude(p + vec2(0.0,step_size.y)) - altitude(p - vec2(0.0,step_size.y));
	vec2 slope = RIDGE_HEIGHT * vec2(x,z) / (2.0 * step_size * vec2(1.0,RIDGE_DEPTH));
	return normalize(vec3(-slope.x, 1.0, -slope.y));
}

// Trace toward the moon from this surface point. A wide penumbra at long
// distances softens shadows cast across the valley by a neighbouring ridge.
float visibility(vec2 p, float h, vec3 light) {
	float reach = 0.0018;
	float shade = 1.0;
	for (int i=0; i<11; i++) {
		vec2 sample_p = p + light.xz * reach / vec2(1.0, RIDGE_DEPTH);
		float horizon = (altitude(sample_p) - h) * RIDGE_HEIGHT / reach;
		shade = min(shade, smoothstep(-0.055, 0.22, light.y - horizon));
		reach *= 1.58;
	}
	return shade;
}

// Fold layers through the 3D surface. Bedding sticks out of the snow on
// steep faces while fractured ledges catch narrow, windblown ribbons of ice.
vec2 strata(vec2 p, float h) {
	vec2 rock = vec2(p.x + 0.082*p.y, h*RIDGE_HEIGHT - 0.22*p.x + 0.10*p.y);
	rock.y += 0.052*noise2(rock*7.1) + 0.006*noise2(rock*64.0);
	rock.x += 0.009*noise2(rock*53.0);
	float faults = noise2(rock*vec2(106.0,392.0));
	float seams = noise2(rock*vec2(329.0,1179.0) - 5.8);
	float chips = noise2(rock*vec2(1334.0,879.0));
	return vec2(faults-0.5, 0.57*seams+0.43*chips-0.5);
}

// The three material channels hold reflected light, distance haze and emission.
// Snow collects in sheltered gullies and on gently sloping terraces.
vec3 mountain(vec2 p, float h) {
	vec2 delta = 1.0 / vec2(textureSize(elevation,0));
	vec3 normal = surface_normal(p,delta);
	vec3 shelf = surface_normal(p,delta*4.0);
	vec3 face = surface_normal(p,delta*12.0);
	vec3 light = normalize(vec3(0.73 - p.x, 0.208 + 0.27*abs(0.73-p.x), -0.136));
	float direct = visibility(p,h,light);
	float incidence = dot(normal,light);
	float sun = max(0.0, incidence) * direct;
	float open = 0.25*face.y + 0.54*shelf.y + 0.21*normal.y;
	float hollow = 0.5 - textureLod(elevation,p,0.0).b;
	vec2 bed = strata(p,h);
	float wind_drift = noise2(p * vec2(102.0,47.0) + 11.1) - 0.5;
	float exposure = 0.37*(h-0.40) + 0.30*hollow + 0.16*wind_drift;
	float cover = 0.53*normal.y + 0.47*open + exposure + 0.25*bed.x + 0.37*bed.y;
	float snow = smoothstep(0.484,0.637,cover) * smoothstep(0.20,0.414,h+0.125*wind_drift);
	float sky = 0.64*open + 0.36*normal.y;
	float fill = 0.58 + 0.42*max(0.0,dot(face,light));
	float rock = (0.024 + 0.083 * sky + 0.135 * sun) * (1.0 + 0.57*bed.x + 0.85*bed.y);
	float ice = 0.169 + 0.231*sky + 0.49*sun + 0.115*max(0.0,incidence);
	float value = mix(rock,ice,snow) * (0.57 + 0.43*fill) * (1.0 + 0.41*bed.y);
	float fog = 0.34*p.y*p.y + 0.28*p.y*(1.0-h);
	return vec3(value,fog,0.0);
}

// Foothills overlap on opposite sides of the valley. Uneven tree lines
// follow the slopes without closing the mountain pass in the distance.
float foothill(float x, float tier) {
	float offset = x + 4.68*tier;
	float a = noise2(vec2(offset*8.7,17.4))-0.5;
	float b = noise2(vec2(offset*17.3,6.0))-0.5;
	float c = noise2(vec2(offset*56.1,3.5))-0.5;
	float slope = abs(x - 0.50 + 0.12*sin(5.6*offset));
	if (tier>1.5) return 0.085 + 0.504*slope + 0.155*a + 0.097*b + 0.041*c;
	if (tier>0.5) return 0.051 + 0.33*slope + 0.125*a + 0.064*b + 0.024*c;
	return 0.004 + 0.052*slope + 0.019*a + 0.022*b + 0.010*c;
}

// Each tier has its own clearings and wet, shadowed stands. The ground
// falls away behind the crowns. Overlap adjacent cells to avoid cutting a
// bough off at the edge of its tree's cell.
vec4 firs(vec4 ground, vec2 v, float tier) {
	float depth = foothill(v.x,tier)-v.y;
	float size = 0.047 - 0.010*tier;
	if (depth < -1.65*size) return ground;
	vec2 world = v * vec2(1.0,RIDGE_HEIGHT) + tier*1.74;
	float stand = noise2(world*vec2(96.0,136.0));
	float broad = noise2(world*vec2(14.5,31.0)+0.37*stand);
	float clearing = noise2(world*vec2(37.0,32.0) + 0.63*stand + 1.19*broad);
	float shade = (0.51 + 0.60*broad) * (0.57 + 0.62*stand);
	float open = smoothstep(0.55,0.89,0.73*clearing + 0.27*stand) * (tier < 0.5 ? 0.46 : 1.0);
	float haze = (0.013 + 0.094*tier + 0.097*smoothstep(0.0,0.113,depth)) * (0.61 + 0.60*broad);
	float soil = (0.017 + 0.025*tier + (0.06+0.147*tier)*open) * shade;
	float distance_to_row = 0.032 + 0.095*tier - 0.023*smoothstep(0.0,0.17,depth);
	vec4 forest = vec4(soil,haze,0.0,distance_to_row);

	float freq = 2.52 / (size*RIDGE_HEIGHT);
	float row = floor(depth/(size*0.47));
	float grain = noise2(world * vec2(1460.0,952.0));
	// Low scrub interrupts the outline between taller trees.
	float undergrowth = (grain+stand-0.68)*size*0.34;
	ground = mix(ground,forest,smoothstep(-0.004,0.005,depth+undergrowth));
	for (int i=0; i<5; i++) {
		float layer = row + float(i);
		if (layer < 0.0) continue;
		float x = v.x*freq + 6.82*layer + tier*56.8;
		for (int j=-1; j<=1; j++) {
			float cell = floor(x)+float(j);
			vec4 seed = cell_seeds(vec2(cell,layer+tier*73.0));
			float y = (layer + seed.w*0.86)*0.47 - depth/size;
			float top = (0.45 + 0.91*seed.r*seed.r) * (0.94+0.31*stand-0.62*open);
			if (y < 0.0 || y >= top) continue;
			float h = y/top;
			float d = x-cell-0.13-0.74*seed.g + (0.5-seed.r)*h*0.24;
			float width = (0.80 - 0.73*h) * (0.57+0.62*seed.b) * (0.56+0.86*grain);
			float branch = fract((h+0.17*abs(d))*(6.0+4.0*seed.w));
			width *= 0.72+0.37*branch;
			float cover = smoothstep(-0.12,0.14,width-abs(d)) * smoothstep(0.0,0.19,h);
			float dust = smoothstep(0.46,0.97,0.71*grain+0.27*h+0.26*d+0.21*open+0.24*branch);
			float needles = (0.009 + 0.009*tier + 0.041*seed.b*h + dust*(0.067+0.059*tier))*shade;
			ground = mix(ground,vec4(needles,haze*0.85,0.0,distance_to_row),cover);
		}
	}
	return ground;
}

// A winding clearing with little groups of chalets. Roofs, dark gables
// and window light all share the same local slope and perspective.
vec4 village(vec4 ground, vec2 v) {
	vec2 q = (v - VILLAGE_CENTER) * vec2(1.0,RIDGE_HEIGHT);
	if (abs(q.x) > 0.097 || abs(q.y) > 0.043) return ground;
	float road = q.x*0.127 + 0.0038*sin(q.x*118.0+0.6);
	float fringe = noise2(q*vec2(84.0,178.0));
	float clearing = exp(-pow(abs(q.x)*21.0,2.0) - pow(abs(q.y-road)*113.0,2.0));
	ground.r += clearing * 0.113 * (0.14+fringe);
	ground.b += clearing * 0.046;
	for (int i=0; i<4; i++) {
		float row = float(i);
		float scale = 121.0-row*8.0;
		float u = q.x*scale + row*26.7;
		vec4 seed = cell_seeds(vec2(floor(u),row+32.0));
		float group = noise2(vec2(floor(u)*0.49,row+27.0));
		if (abs(q.x)+0.026*seed.y > 0.078-0.005*row || seed.x+0.54*group < 0.708) continue;
		float offset = 0.0047*(1.57-row) + 0.0053*(seed.y-0.5);
		float dx = fract(u)-0.5 + 0.22*(seed.w-0.5);
		float centre = q.x - dx/scale;
		float level = centre*0.127 + 0.0038*sin(centre*118.0+0.6);
		vec2 b = vec2(dx,(q.y-level-offset)*scale);
		b.x *= seed.w > 0.5 ? -1.0 : 1.0;
		b /= 0.74 + 0.36*seed.z;
		float apron = exp(-4.7*b.x*b.x - 49.0*(b.y+0.067)*(b.y+0.067));
		ground.r += 0.15*apron;
		ground.b += 0.087*apron*seed.y;
		float apex = abs(b.x+0.12);
		float roof = 0.39 - 0.93*min(0.19,apex);
		if (abs(b.x) < 0.326 && b.y > -0.053 && b.y < roof) {
			ground = vec4(b.x < 0.04 ? 0.067 : 0.022,0.04,0.0,0.107);
			if (b.y > roof-0.066 || (b.y > 0.17 && b.x > 0.033)) ground.r = 0.33 + seed.w*0.29;
		}
		vec2 pane = vec2(b.x+0.131,b.y-0.056);
		float window = exp(-dot(pane,pane)*117.0);
		if (seed.w > 0.53) {
			pane.x -= 0.29;
			window += 0.76 * exp(-dot(pane,pane)*161.0);
		}
		ground.b += (0.46+0.81*seed.y) * (window+0.145*exp(-dot(b,b)*9.6));
	}
	return ground;
}

void fragment() {
	vec2 v = vec2(UV.x, 1.0 - UV.y);
	float z = ray_depth(v.x, v.y);
	vec4 result = vec4(0.0);
	if (z >= 0.0) {
		// Leave the nearest quarter of the depth range for the wooded foothills.
		vec4 surface = vec4(mountain(vec2(v.x,z),v.y),0.26+0.74*z);
		if (v.y < 0.59) {
			surface = firs(surface,v,2.0);
			surface = firs(surface,v,1.0);
			surface = village(surface,v);
			surface = firs(surface,v,0.0);
		}
		// The village is inside the silhouette. Split coverage over BA so
		// the same bilinear lookup also carries depth and window light.
		// Round first so the two 8-bit weights always sum to full coverage.
		float path = min(surface.a,max(0.0,1.0-surface.b));
		path = round(path*255.0)/255.0;
		result = vec4(surface.rg,path+surface.b,1.0-path);
	}
	COLOR = result;
}
