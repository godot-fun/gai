shader_type spatial;
render_mode unshaded, fog_disabled;

#include "Valley.gdshaderinc"

uniform sampler2D horizon_map : filter_linear, repeat_disable;
uniform vec2 anchorage;
uniform vec3 survey_wave = vec3(1.0); // scan progress, result progress, result polarity
varying vec3 world;
varying float sun;
varying float base_height;
varying float exposure;
uniform int tiles = 24;

void vertex() {
	vec2 cell = vec2(float(INSTANCE_ID % tiles),float(INSTANCE_ID / tiles));
	vec2 uv = (cell+UV)/float(tiles);
	vec2 xz = grid_at(uv);
	vec4 field = textureLod(relief,uv,0.0);
	// Flatten the unused apron before rasterization. Nearly edge-on
	// triangles otherwise extrapolate relief outside the mesh at MSAA samples.
	base_height = max(-0.242,unpack_height(field.rg));
	exposure = 1.0-field.a;
	sun = textureLod(horizon_map,uv,0.0).b;
	float h = field.a>=BASIN_SHELTER ? max(0.0,base_height) : base_height;
	vec2 p = survey(xz);
	// Follow the hollow cut by falling water below the surrounding bank.
	float hollow = smoothstep(0.87,1.16,p.y)*(1.0-smoothstep(0.20,0.42,abs(p.x)));
	h += min(0.0,h+0.10)*hollow*1.20;
	h *= h>0.0 ? lift(p) : 1.0;
	world = vec3(xz.x,h,xz.y);
	vec2 point = landform(xz)+drift(xz,h);
	VERTEX = vec3(point.x,h,point.y);
}

float stroke(float d, float width) {
	float aa = max(0.0001, fwidth(d)*0.65);
	return 1.0 - smoothstep(width-aa,width+aa,abs(d));
}

// Trace the reflected view in the shared relief. Ripples perturb the ray,
// so distant rock is broken into longer streaks than the near shore.
float reflected_ridge(vec2 xz, vec3 eye, float ripple) {
	vec3 ray = vec3(-eye.x,eye.y,-eye.z);
	ray.y += 0.47*ripple;
	ray.xz += vec2(0.12,-0.12)*ripple;
	float horizon = -1.0;
	float t = 0.018;
	for (int i=0; i<19; i++) {
		vec2 at = xz+t*ray.xz;
		float delta = (elevation(at)-t*ray.y)/t;
		horizon = max(horizon,delta);
		t = t*1.20+0.006;
	}
	return smoothstep(-0.07,0.10,horizon);
}

vec3 lake(vec2 p,vec3 eye) {
	float t = flow*1.5+elapsed*0.12;
	float depth = clamp(-base_height*8.0,0.0,1.0);
	float wave = grain(p*vec2(48,214)+vec2(t,-t*1.8));
	float swell = grain(p*vec2(16,94)-vec2(t*0.6,t));
	float ripple = 0.65*wave + 0.35*swell;
	float mountain = reflected_ridge(world.xz,eye,ripple-0.5);
	vec3 water = mix(vec3(0.19,0.77,0.64),vec3(0.012,0.34,0.45),sqrt(depth));
	water *= 0.75+0.31*sun;
	water = mix(water,vec3(0.033,0.19,0.29),mountain*depth*0.74);
	water += vec3(0.12,0.22,0.24)*(ripple-0.44);
	float sparkle = smoothstep(0.73,0.91,ripple);
	float path = exp(-abs(p.x - 0.19 + (swell-0.5)*0.32)*6.5);
	water += vec3(1.0,0.61,0.24)*path*(0.18+sparkle*1.8)*(1.1-0.68*mountain);
	water += sparkle * vec3(0.29,0.43,0.4);
	water += vec3(0.41,0.67,0.57)*(1.0-smoothstep(0.0,0.016,-base_height+wave*0.006));
	float stream = sin(24.0*p.y - elapsed*5.4 + 2.8*swell);
	float glints = smoothstep(0.57,0.79,ripple)*(0.61+0.39*stream);
	water += activity.y*vec3(1.0,0.72,0.28)*(glints + 0.33*exp(-depth*3.5));
	// Distort the red sail's reflection and the rings around the hull.
	vec2 local = (p-anchorage)*vec2(span,1.0);
	float radius = length(local*vec2(0.64,1.0));
	float rings = 0.5+0.5*sin(radius*191.0-elapsed*3.6+1.2*swell);
	water += vec3(0.20,0.38,0.32)*rings*rings*exp(-radius*15.0);
	float image = abs(local.x + (wave-0.5)*0.081);
	float mask = (1.0-smoothstep(0.013,0.061,image))*smoothstep(-0.016,0.04,local.y);
	mask *= (1.0-smoothstep(0.025,0.27,local.y))*(1.0-smoothstep(0.41,0.72,ripple));
	water = mix(water,vec3(0.87,0.20,0.065),mask*0.83);
	float rapid = smoothstep(1.00,1.32,p.y)*smoothstep(-0.025,0.046,-base_height);
	float foam = grain(vec2(p.x*102.0,p.y*44.0-3.0*t)+ripple*0.5);
	water += vec3(0.48,0.63,0.59)*smoothstep(0.46,0.82,foam)*rapid;
	water += vec3(0.3,0.7,0.52)*max(0.0,activity.w)*glints;
	return water;
}

// Beds turn with the spur, then split into dark clefts and moss-covered ledges.
vec3 bedrock(vec2 p, float h, vec3 n, float rock, float key, float direct) {
	float strike = atan(p.x,p.y+0.26);
	vec2 wall = vec2(strike+0.094*h,h+0.067*grain(p*11.0));
	float vein = grain(wall*vec2(35.0,12.0)+rock);
	wall += (vein-0.5)*vec2(0.016,0.033)+rock*vec2(0.035,0.02);
	float grit = grain(wall*253.0);
	float shear = grain(wall*vec2(64.0,21.0)+0.57*vein);
	float slab = grain(wall*vec2(31.0,59.0)+2.1*rock+0.55*grit);
	vec2 fault = vec2(wall.x+0.013*slab,wall.y);
	float crack = abs(grain(fault*vec2(142.0,29.0)+rock)-0.46)*2.0;
	float light = clamp(0.65+0.31*key+0.26*n.y,0.25,1.0);
	float stratum = 0.31*vein+0.21*slab+0.33*shear+0.15*grit;
	vec3 slate = mix(vec3(0.039,0.081,0.144),vec3(0.335,0.414,0.54),stratum);
	float ledge = n.y+0.28*rock+0.23*(grit-0.5);
	float moss = smoothstep(0.27,0.84,ledge);
	float trail = smoothstep(-0.10,0.086,h+0.12*vein-0.065);
	moss = max(moss,0.93*trail*smoothstep(0.43,0.78,shear+0.23*crack));
	vec3 lichen = mix(vec3(0.022,0.137,0.134),vec3(0.255,0.39,0.143),grit*sun);
	slate = mix(slate,lichen,moss);
	slate *= light*(0.61+0.38*grit+0.38*slab+0.34*crack);
	slate += vec3(0.35,0.216,0.103)*direct*(0.41+0.43*grit+0.32*crack);
	float bounce = 1.0-smoothstep(-0.17,0.17,h);
	return mix(slate,vec3(0.27,0.40,0.57),0.53*bounce*bounce);
}

vec3 alpine(vec2 p, float h, float rock) {
	vec2 xz = world.xz;
	vec2 dx = vec2(0.0026,0);
	float left = elevation(xz-dx);
	float right = elevation(xz+dx);
	float back = elevation(xz-dx.yx);
	float front = elevation(xz+dx.yx);
	vec3 n = normalize(vec3(left-right,2.0*dx.x,back-front));
	float cavity = clamp(0.77 + 30.0*(4.0*elevation(xz)-left-right-back-front),0.18,1.0);
	float key = dot(n,normalize(vec3(0.24,0.64,-0.971)));
	float direct = smoothstep(-0.05,0.68,key)*sun;
	float snow_line = base_height + 0.18*n.y + 0.13*rock + 0.045*grain(p*75.0);
	float snow = smoothstep(0.50,0.57,snow_line);
	float cliff = smoothstep(0.08,0.31,base_height + 0.2*(0.55-n.y));
	vec3 shade = mix(vec3(0.025,0.20,0.20),vec3(0.16,0.19,0.31),cliff);
	vec3 lit = mix(vec3(0.49,0.64,0.37),vec3(0.81,0.49,0.32),cliff);
	shade = mix(shade,vec3(0.57,0.70,0.88),snow);
	lit = mix(lit,vec3(1.22,0.99,0.79),snow);
	vec3 color = mix(shade*(0.56+0.47*n.y+0.19*key),lit,direct);
	if (exposure>0.01) {
		color = mix(color,bedrock(p,h,n,rock,key,direct),smoothstep(0.0,0.48,exposure));
	}
	color *= (0.67+0.4*cavity);
	color += vec3(0.97,0.50,0.19) * (1.0-smoothstep(0.005,0.035,h))*(0.23+0.57*sun)*(1.0-smoothstep(0.04,0.30,exposure));
	return color;
}

void fragment() {
	vec2 p = survey(world.xz);
	float h = world.y;
	float footprint = min(0.066,fwidth(base_height)*0.65);
	if (base_height < -0.224+footprint && h<0.0) {
		discard;
	}
	float rock = textureLod(relief,survey_uv(world.xz),0.0).b-0.5;
	bool water = base_height<=0.0 && 1.0-exposure>=BASIN_SHELTER;
	vec3 color = water ? lake(p,INV_VIEW_MATRIX[2].xyz) : alpine(p,h,rock);
	float haze = (1.0-smoothstep(-1.48,0.46,p.y))*0.68;
	color = mix(color,vec3(0.62,0.68,0.84)+vec3(0.35,0.07,-0.14)*sun,haze);
	if (h>=0.0 && min(survey_wave.x,survey_wave.y) < 1.0) {
		// A moving survey front crosses the relief, revealing elevation contours
		// in its wake. The result follows on its own clock, even for instant tools.
		float distance_to_source = length(vec3(p.x,p.y-0.24,h*0.64));
		float sweep = distance_to_source - survey_wave.x*2.10;
		float trail = exp(-abs(sweep+0.13)*5.8);
		float contours = abs(fract(h*17.0)-0.5);
		float dh = max(0.001,fwidth(h)*17.0);
		float isolines = (1.0-smoothstep(0.0,dh,contours))*(1.0-smoothstep(0.16,0.8,dh));
		float scan = 0.69*stroke(sweep,0.004) + 0.35*exp(-abs(sweep)*36.0);
		scan += trail*(0.72*isolines+0.045);
		color += vec3(1.0,0.70,0.31)*scan;
		float echo = distance_to_source - survey_wave.y*1.88;
		vec3 signal_color = survey_wave.z < 0.0 ? vec3(1.0,0.19,0.065) : vec3(0.31,1.0,0.77);
		float return_wave = 0.85*stroke(echo,0.005)+0.46*exp(-abs(echo)*21.0);
		color += signal_color*return_wave;
	}
	color += vec3(0.19,0.12,0.058)*activity.z*sun;
	ALBEDO = color;
}
