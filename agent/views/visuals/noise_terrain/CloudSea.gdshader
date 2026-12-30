shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

#include "Atmosphere.gdshaderinc"
#include "CloudVolume.gdshaderinc"

uniform sampler2D horizon : filter_linear, repeat_disable;

const vec2 CENTER = vec2(0.0,0.04);
const vec2 STRETCH = vec2(0.494,0.446);
const float EDGE = 1.18;
const float CREST = 0.165;
const float THICKNESS = 0.426;
const float MAX_SAMPLES = 112.0;
const int STEPS = int(MAX_SAMPLES+ceil(CREST*MAX_SAMPLES/THICKNESS));
const vec3 SCALE = vec3(0.48,0.68,0.91);

float erosion(vec3 f) {
	return (f.r-0.49)*0.116+(f.b-0.5)*0.084;
}

float height_noise(vec3 f) {
	return (f.r-0.49)*0.39 + (f.b-0.5)*0.16;
}

// The falling water entrains a faster, rising plume. Its two lobes
// echo the split in the river at the rim.
float spindrift(vec3 p, float detail) {
	vec3 v = p-vec3(-0.015,-0.251,1.32);
	float height = v.y*9.35;
	float rise = 0.135*elapsed+0.08*flow;
	vec2 lobes = vec2((p.x+0.050)*5.5,(p.x-0.116)*9.6);
	float x = min(abs(lobes.x),abs(lobes.y));
	vec3 plume = vec3(x,height,v.z*7.1);
	float shape = dot(plume,plume);
	// Even peak noise cannot lift spray past this radius.
	if (shape>=3.55) {
		return 0.0;
	}
	vec3 uv = vec3(v.xz*(1.02-0.30*height),v.y-rise)*vec3(1.40,1.53,2.16);
	vec3 foam = field(uv);
	float spray = (foam.r-0.49)*3.7+(detail-0.5)*1.46;
	return 1.0-smoothstep(-0.05,0.93,shape-spray);
}

// Banks curl around the foot of the actual terrain, leaving the
// stream clear. Wind draws the thinnest strands higher up gullies.
float land_cover(vec2 point) {
	return textureLod(horizon,survey_uv(from_survey(point)),0.0).a;
}

float foothill(vec3 p) {
	float opening = smoothstep(0.172,0.48,abs(p.x))*smoothstep(-0.66,-0.10,p.z);
	if (opening<=0.0) {
		return 0.0;
	}
	float land = land_cover(p.xz);
	return opening*smoothstep(0.004,0.26,land)*(1.0-smoothstep(0.57,0.98,land));
}

float cliff_mist(vec3 p, vec3 f, vec3 fine) {
	float height = p.y-0.014+0.291*(f.b-0.5)+0.084*(fine.r-0.5);
	height += 0.044*sin(11.9*p.x+3.4*p.z-0.196*elapsed)+0.044*(fine.b-0.5);
	float tufts = smoothstep(0.28,0.69,f.r+0.52*(fine.b-0.5));
	return tufts*(1.0-smoothstep(0.008,0.091,abs(height)));
}

// The stream cuts a hollow in the deck. Keep a dense bank below it as
// the wind exposes and hides individual filaments around the impact.
vec4 cloud_sample(vec3 p, float r, vec3 wind) {
	vec3 q = (p.xzy+wind)*SCALE;
	q.xy += vec2(0.18,-0.23)*q.yx;
	vec3 f = field(q);
	vec3 curl = q*3.92+vec3(wind.xy*1.4,0.26);
	vec3 fine = field(curl);
	float shape = height_noise(f)+erosion(fine);
	vec2 pool = (p.xz-vec2(-0.01,1.31))*vec2(4.0,3.4);
	float plunge = exp(-dot(pool,pool));
	vec2 apron = (p.xz-vec2(-0.01,1.37))*vec2(2.64,2.06);
	float cushion = 1.0-smoothstep(0.22,1.20,dot(apron,apron));
	float rim = smoothstep(0.34,1.18,r);
	float shoulder = smoothstep(1.12,1.56,abs(p.x))*(1.0-smoothstep(0.12,0.78,abs(p.z)));
	float slope = foothill(p);
	float curl_lift = smoothstep(0.28,0.82,f.b+0.44*(fine.b-0.5)+0.46*(f.r-0.49));
	float top = -0.108-0.151*plunge-0.078*rim*(1.0-cushion)+0.074*shoulder+(0.044+0.081*curl_lift)*slope;
	float bottom = -0.31+0.100*rim-0.20*cushion;
	float mass = top + shape*(1.0-0.66*plunge) - p.y;
	float loft = p.y-bottom+0.75*shape;
	float density = smoothstep(0.004,0.073,min(mass,loft));
	float coast = r - 1.48*shape - 0.31*(f.b-0.5) - 0.14*(fine.b-0.5);
	float edge = 1.0-smoothstep(0.42,1.08,coast);
	density *= mix(edge*edge*edge,1.0,cushion);
	float veil = slope*cliff_mist(p,f,fine);
	density += 0.088*veil;
	// The deep layer stays closed where the ridges dive below the deck.
	density += smoothstep(0.102,0.176,-p.y)*smoothstep(0.0,0.14,slope)*(1.0-plunge);
	density *= 1.0-smoothstep(0.082,CREST,p.y);
	// At the outer edge the denser lobes break into wind-stretched filaments.
	float fringe = smoothstep(0.46,0.88,r);
	if (fringe>0.0) {
		vec3 drift = field((p.xzy+wind*1.20)*vec3(0.42,1.09,1.36));
		float trail = p.y+0.186+0.19*(drift.b-0.5)+0.052*(fine.b-0.5);
		float tufts = smoothstep(0.31,0.69,drift.r+0.35*(fine.r-0.5));
		density += fringe*0.031*tufts*(1.0-smoothstep(0.004,0.068,abs(trail)));
	}
	density *= 1.0-smoothstep(0.70,EDGE,r);
	float spray = cushion>0.0 ? spindrift(p,fine.g)*cushion : 0.0;
	density += 0.23*spray;
	if (density<0.001) {
		return vec4(0.0);
	}

	// Density towards the key light determines the silver lining.
	vec3 sun = vec3(0.025,-0.027,0.026)*SCALE;
	float ahead = height_noise(field(q+sun));
	float distant = height_noise(field(q+sun*2.8));
	vec3 detail = field(curl+sun*3.92);
	float sunward = ahead+erosion(detail);
	float shadow = max(0.0,top+sunward-p.y-0.023) + max(0.0,top+distant-p.y-0.083);
	float light = exp(-shadow*15.0)*smoothstep(-0.047,0.087,shape-sunward);
	float sky = smoothstep(-0.31,-0.012,p.y-0.55*mass);
	float occlusion = (1.0-0.56*slope)*smoothstep(0.96,1.96,p.z + 0.96*abs(p.x+0.15));
	vec3 scatter = mix(vec3(0.155,0.21,0.335),vec3(0.53,0.67,0.86),sky);
	scatter *= 0.60+0.40*occlusion;
	scatter += vec3(0.725,0.45,0.218)*light*mix(0.11,0.89,occlusion);
	scatter += (vec3(0.13,0.26,0.28)+vec3(0.074,0.038,0.012)*activity.y)*plunge;
	scatter += vec3(0.20,0.20,0.195)*veil;
	scatter += vec3(0.125,0.115,0.12)*shoulder;
	scatter = mix(scatter,vec3(0.40,0.53,0.72),0.33*fringe);
	vec3 foam = vec3(0.59,0.76,0.86) + vec3(0.66,0.48,0.32)*(fine.g-0.34);
	scatter = mix(scatter,foam,smoothstep(0.07,0.94,spray));
	scatter *= 0.96+0.42*(fine.g-detail.g);
	return vec4(scatter,density);
}

// Only the thin curls over rising ground reach above lake level.
// Use a coarse survey along that short interval before the full march.
float bank_ceiling(vec3 origin, vec3 ray) {
	float flank = smoothstep(1.06,1.31,abs(origin.x))*(1.0-smoothstep(0.22,0.82,abs(origin.z)));
	float nearby = max(foothill(origin),foothill(origin+0.086*ray));
	nearby = max(nearby,foothill(origin+0.164*ray));
	return CREST*smoothstep(0.0,0.22,max(flank,nearby));
}

// Intersect the viewing ray with the elliptical footprint before any
// noise lookups. Distances are measured down from the water level.
vec2 bank_interval(vec2 origin, vec2 ray) {
	vec2 pos = (origin-CENTER)*STRETCH;
	vec2 dir = ray*STRETCH;
	float speed = dot(dir,dir);
	float mid = dot(pos,dir)/speed;
	vec2 nearest = pos-mid*dir;
	float radius = sqrt(max(0.0,(EDGE-dot(nearest,nearest))/speed));
	return vec2(mid-radius,mid+radius);
}

// Break up the silhouette at the height of the largest billows. Closer
// filaments travel faster and the lee of the waterfall stays sheltered.
float feather(vec2 p, vec2 wind, vec2 border) {
	vec2 radial = (p-CENTER)*STRETCH;
	float r = dot(radial,radial);
	float exposed = smoothstep(0.19,0.57,abs(p.x));
	float inner = mix(0.65,0.402,exposed);
	float curve = p.y-0.47;
	float fringe = max((0.090-border.x)/0.086+0.21*curve*curve,(0.104-border.y)/0.096);
	float edge = max((r-inner)/(1.11-inner),fringe);
	if (edge<=0.0) {
		return 1.0;
	}
	vec2 q = (p+wind)*vec2(0.65,0.53);
	q.y += 0.075*sin(4.2*q.x+2.7*q.y)+0.028*sin(9.5*q.x-1.8*q.y);
	vec3 f = field(vec3(q,0.71));
	vec3 wisp = field(vec3(q*vec2(2.86,2.72)+wind*0.67+f.r*0.118,0.17));
	float curl = 0.85*(f.b-0.5)+0.86*(f.r-0.49)+0.61*(wisp.r-0.49)+0.26*(wisp.b-0.5);
	float eroded = edge + curl*smoothstep(0.0,0.47,edge);
	float veil = mix(1.0-smoothstep(0.04,1.03,eroded),1.0-smoothstep(0.10,1.08,edge),0.16);
	return veil*smoothstep(0.004,0.048,border.x)*smoothstep(0.008,0.068,border.y);
}

void fragment() {
	float depth = textureLod(scene_depth,SCREEN_UV,0.0).r;
	vec3 point = surface_point(SCREEN_UV,depth,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
	vec3 eye = valley_space(INV_VIEW_MATRIX[2].xyz);
	vec3 ray = eye/eye.y;
	vec3 origin = point-ray*point.y;
	vec2 border = min(SCREEN_UV,1.0-SCREEN_UV);
	if (point.y>=CREST || origin.z < -1.65 || border.x<0.004 || border.y<0.008) {
		discard;
	}
	vec2 interval = bank_interval(origin.xz,ray.xz);
	float end = min(min(-point.y,THICKNESS),interval.y);
	float start = max(-bank_ceiling(origin,ray),interval.x);
	if (start>=end) {
		discard;
	}
	vec3 wind = vec3(-0.017,0.005,-0.003)*elapsed;
	vec2 base = origin.xz-ray.xz*0.213;
	float cover = smoothstep(0.002,0.08,land_cover(base));
	float fringe = mix(feather(origin.xz-ray.xz*0.194,wind.xy,border),1.0,cover);
	if (fringe<0.001) {
		discard;
	}

	// Keep the sample lattice anchored at the waterline. Fine billows need
	// a closer spacing on tall viewports to avoid horizontal bands.
	float dy = THICKNESS/clamp(VIEWPORT_SIZE.y*0.10,80.0,MAX_SAMPLES);
	float jitter = mix(0.37,0.63,cloud_jitter(FRAGCOORD.xy));
	float t = dy*floor(start/dy);
	vec4 sum = vec4(0.0);
	for (int i=0; i<STEPS; i++) {
		if (t>=end || sum.a>0.999) {
			break;
		}
		// Only the front fraction of the last sample can cover a strand.
		float step_size = min(dy,end-t);
		vec3 p = origin-ray*(t+step_size*jitter);
		if (p.z < -1.65) {
			break;
		}
		vec2 edge = (p.xz-CENTER)*STRETCH;
		float r = dot(edge,edge)+EDGE*smoothstep(0.50,1.65,-p.z);
		if (r<EDGE) {
			vec4 cloud = cloud_sample(p,r,wind);
			float weight = smoothstep(0.0,0.018,t-start+dy);
			float opacity = 1.0-exp(-cloud.a*step_size*84.0*weight/eye.y);
			sum += vec4(cloud.rgb,1.0)*opacity*(1.0-sum.a);
		}
		t += dy;
	}
	ALBEDO = sum.rgb/max(sum.a,0.0001);
	ALPHA = sum.a*fringe;
}
