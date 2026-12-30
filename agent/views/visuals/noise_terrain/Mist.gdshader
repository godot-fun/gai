shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

#include "Atmosphere.gdshaderinc"
#include "CloudVolume.gdshaderinc"

uniform sampler2D horizon : filter_linear, repeat_disable;

// A shallow bank follows a curved path across the slope. Intersect it
// once per ray and keep the quadratic for the falloff inside the chord.
vec3 bank(vec3 origin, vec3 ray, vec3 center, vec3 extent, float bend, inout vec2 bounds) {
	float phase = 0.096*elapsed;
	float x = origin.x+ray.x*center.z;
	float wave = sin(4.2*x+1.3*center.z-phase);
	center.y -= (0.028*wave+0.035*sin(8.8*x+3.7*center.z-phase*1.5))*bend;
	center.z += 0.086*wave*bend;
	vec3 pos = (origin-center)/extent;
	vec3 dir = ray/extent;
	float speed = dot(dir,dir);
	float mid = -dot(pos,dir)/speed;
	vec3 closest = pos+mid*dir;
	float d2 = dot(closest,closest);
	if (d2<1.0) {
		float radius = sqrt((1.0-d2)/speed);
		bounds = vec2(min(bounds.x,mid-radius),max(bounds.y,mid+radius));
	}
	return vec3(mid,speed,d2);
}

float radius_sq(vec3 chord, float z) {
	float d = z-chord.x;
	return chord.z+d*d*chord.y;
}

void fragment() {
	float depth = textureLod(scene_depth,SCREEN_UV,0.0).r;
	vec3 point = surface_point(SCREEN_UV,depth,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
	vec3 ray = valley_space(INV_VIEW_MATRIX[2].xyz);
	ray /= ray.z;
	vec3 origin = point-ray*point.z;
	// Skip the clear sky above the highest bank and the underside of the island.
	if (point.y>0.66 || origin.y < -0.36 || origin.y>1.04) {
		discard;
	}

	vec2 bounds = vec2(1.0,-1.0);
	float passage = 0.27*sin(0.095*elapsed-1.20);
	vec3 high = bank(origin,ray,vec3(-0.425+passage,0.519,-0.060),vec3(0.98,0.068,0.141),-0.78,bounds);
	vec3 left = bank(origin,ray,vec3(-0.87,0.348,0.074),vec3(0.96,0.13,0.267),1.0,bounds);
	vec3 right = bank(origin,ray,vec3(0.98,0.307,0.275),vec3(0.83,0.142,0.28),1.0,bounds);
	vec3 saddle = bank(origin,ray,vec3(0.34,0.475,-0.36),vec3(1.09,0.102,0.26),1.0,bounds);
	vec3 basin = bank(origin,ray,vec3(-0.41,0.222,0.28),vec3(0.72,0.110,0.25),1.0,bounds);
	vec3 flank = bank(origin,ray,vec3(origin.x<0.0 ? -1.40 : 1.40,0.119,0.209),vec3(0.510,0.166,0.419),0.38,bounds);
	// Meet the rising curls of the cloud sea above the lake, stopping at solid rock.
	float back = max(max(point.z,bounds.x),-origin.y/ray.y);
	if (bounds.y<=back) {
		discard;
	}

	// A world-aligned lattice covers the full span from the near cliffs
	// to the saddle. Empty gaps between banks cost no texture reads.
	const int STEPS = 96;
	const float DZ = 0.015;
	vec3 wind = vec3(-0.032,0.003,-0.001)*elapsed;
	float jitter = cloud_jitter(FRAGCOORD.xy);
	float lattice = ceil(bounds.y/DZ)*DZ;
	vec4 sum = vec4(0.0);
	for (int i=0; i<STEPS; i++) {
		float start = lattice-float(i)*DZ;
		if (start<=back) {
			break;
		}
		float step_size = min(DZ,start-back);
		float z = start-step_size*mix(0.24,0.76,jitter);
		vec3 p = origin+ray*z;
		float ridge = min(radius_sq(left,z),radius_sq(right,z));
		float pass_cloud = 1.0-smoothstep(0.05,1.0,radius_sq(saddle,z));
		float highland = 1.0-smoothstep(0.05,1.0,radius_sq(high,z));
		float shoulder = 1.0-smoothstep(0.05,1.0,radius_sq(flank,z));
		float low = 1.0-smoothstep(0.05,1.0,radius_sq(basin,z));
		float mask = max(1.0-smoothstep(0.05,1.0,ridge),max(0.85*shoulder,0.70*low));
		mask = max(mask,max(highland*0.71,pass_cloud*0.83));
		if (mask<0.001) {
			continue;
		}
		// The sheared fine layer breaks the crests into threads. The larger
		// field carries those threads together over the ridge.
		vec3 q = (p.xzy+wind)*vec3(0.52,0.52,1.90);
		q.z += 0.063*sin(10.0*q.x+3.7*q.y)-0.52*q.y;
		q.y -= 0.157*q.x;
		vec3 f = field(q);
		vec3 fine = field(q*3.36+vec3(wind.x*0.42,0.12,0.37)+0.30*(f.brg-0.5));
		float curl = 0.94*(f.r-0.49)+0.52*(f.b-0.5)+0.46*(fine.r-0.49)+0.22*(fine.b-0.5);
		float density = mask*(0.043+0.235*shoulder+0.051*highland+1.21*smoothstep(0.084,0.345,0.104*mask+curl));
		vec2 uv = survey_uv(from_survey(p.xz));
		float shadow = textureLod(horizon,uv,0.0).r;
		float sun = smoothstep(-0.11,0.11,p.y-shadow)*(1.0-smoothstep(1.03,1.72,abs(p.x)));
		float ahead = field(q+vec3(0.016,-0.018,0.047)).r;
		float lining = smoothstep(-0.10,0.23,f.r-ahead+0.23*(fine.g-0.5));
		float light = clamp(0.084+0.84*curl+0.24*(1.0-mask)+0.465*lining,0.0,1.0);
		vec3 scatter = mix(vec3(0.31,0.44,0.68),vec3(0.89,0.97,1.0),light);
		scatter += vec3(0.34,0.132,-0.036)*sun*(0.63+0.58*lining);
		scatter *= 1.0-0.11*pass_cloud-0.115*shoulder;
		float opacity = 1.0-exp(-density*step_size*9.5);
		sum += vec4(scatter,1.0)*opacity*(1.0-sum.a);
	}
	vec2 edge = min(SCREEN_UV,1.0-SCREEN_UV);
	ALBEDO = sum.rgb/max(sum.a,0.0001);
	ALPHA = sum.a*smoothstep(0.007,0.108,edge.x)*smoothstep(0.018,0.100,edge.y);
}
