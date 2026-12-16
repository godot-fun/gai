shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// The disk and photosphere use an analytic ray intersection on a camera-facing
// quad. The whale and the rocky planets occlude the quad through the depth buffer.
uniform float opacity;
uniform float eclipse;
uniform float exposure;
uniform float charge;
uniform float roll_angle;
uniform float tilt;

uniform float clock;
uniform float energy;
uniform float launch;
uniform vec2 target;
uniform vec4 highlight : source_color;
uniform vec4 plasma : source_color;
uniform vec4 hot : source_color;
uniform vec4 shadow : source_color;
uniform bool daylight;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0 - 2.0*f);
	return mix(mix(hash(i), hash(i+vec2(1,0)), f.x),
			mix(hash(i+vec2(0,1)), hash(i+vec2(1)), f.x), f.y);
}

float turbulence(vec2 p) {
	mat2 step_basis = mat2(vec2(1.68,1.26), vec2(-1.26,1.68));
	float sum = 0.0;
	float weight = 0.54;
	for (int i = 0; i < 5; i++) {
		sum += weight * noise(p);
		p = step_basis*p + 13.7;
		weight *= 0.49;
	}
	return sum;
}

// The camera looks down -Z. Intersect the ray with an inclined annulus and
// compare it to the near surface of the sphere before blending any emission.
vec4 disk(vec2 p, float t, float surface_z, float face) {
	float roll = -0.28 + 0.22*sin(0.62*t)+roll_angle;
	vec2 q = mat2(vec2(cos(roll),-sin(roll)),vec2(sin(roll),cos(roll)))*p;
	float slope = 0.245 + 0.085*sin(t*1.7)+tilt;
	float z = q.y / max(0.01,slope + 0.115*q.y);
	vec2 plane = vec2(q.x*(1.0-0.115*z),z*sqrt(1.0+slope*slope));
	float d = length(plane);
	// Limit subpixel lanes before the divergent branch to suppress moire in motion.
	float pixel = clamp(fwidth(d),0.001,0.32);
	float mask = 1.0 - face*step(z,surface_z);
	if (d > 2.94 || d < 1.03 || mask < 0.001) {
		return vec4(0.0);
	}
	float phi = atan(plane.y,plane.x) - t*2.9/pow(d,1.5);
	vec2 uv = vec2(cos(phi),sin(phi));
	float field = turbulence(uv*2.1 + vec2(d*4.2,d*1.3));
	float lane = d+field*0.038;
	float flow = 0.45 + 0.33*sin(lane*37.0+field*4.0)*(1.0-smoothstep(0.03,0.16,pixel));
	flow += 0.22*sin(lane*104.0+field*6.0)*(1.0-smoothstep(0.008,0.055,pixel));
	float density = exp(-abs(lane-1.43)*4.6) + 0.35*exp(-abs(lane-1.84)*6.2);
	float width = max(0.014,pixel*0.6);
	float peaks = (exp(-abs(lane-1.28)/width) + 0.62*exp(-abs(lane-1.72)/width))*0.014/width;
	float tail = smoothstep(1.06,1.23,d)*(1.0-smoothstep(2.0,2.86,d));
	float strength = density*(0.23+flow*0.64+field*0.62)+peaks;
	float alpha = tail*mask*strength*(0.70+0.50*field+launch*0.32);
	vec3 base = mix(plasma.rgb,hot.rgb,clamp(strength*0.65,0.0,1.0));
	base = mix(base,highlight.rgb,smoothstep(0.25,0.88,-uv.x)*0.82);
	vec3 lit = daylight ? shadow.rgb : vec3(1.0);
	return vec4(mix(base,lit,smoothstep(0.94,1.8,strength)*0.85),clamp(alpha,0.0,1.0));
}

void fragment() {
	vec2 p = (UV - 0.5)*6.0;
	float r = length(p);
	float surface_z = sqrt(max(0.0,1.0-r*r));
	vec3 normal = vec3(p,surface_z);
	vec3 sun = normalize(vec3(-0.65,-0.65,0.38));
	float diffuse = max(dot(normal,sun),0.0);
	float fresnel = pow(1.0-surface_z,2.4);
	float t = clock * 0.23;
	float edge = r - 1.0;
	float aa = max(fwidth(r), 0.003);
	vec2 axis = p / max(r, 0.001);
	// Warp along the surface normal so the corona streams outwards without a polar seam.
	float curl = turbulence(2.9*p + vec2(t,-t));
	vec2 flow = axis * (6.0 + 0.85*curl - t*0.4) + p*1.8 + vec2(t,curl);
	float loops = turbulence(flow);
	float rays = turbulence(axis*26.0 + p*2.0 - t);
	float flame = max(0.0, 0.6*loops + 0.4*rays - 0.23);
	float corona = exp(-max(edge,0.0) / (0.035 + flame*flame*1.9));
	float rim = exp(-abs(edge + 0.057*(loops-0.5)) / (aa + 0.022));
	float band = exp(-abs(edge)*8.0);
	float face = 1.0-smoothstep(-aa, aa, edge);
	float arc = 0.5 + 0.5*sin(dot(axis,vec2(2.2,3.1)) + t*2.0);
	float light = rim*1.2 + band*(0.19+0.6*arc+0.48*loops) + energy*0.18*band;
	// Tangential shear winds the magnetic field into broken, slowly moving filaments.
	float spin = 1.1*surface_z - t;
	vec2 wound = mat2(vec2(cos(spin),sin(spin)),vec2(-sin(spin),cos(spin)))*p;
	float field = turbulence(wound*2.7 + vec2(1.4,0.8)*surface_z + curl*0.55 + vec2(t,0.0));
	float threads = pow(1.0-abs(sin(9.0*field+6.0*r)), 1.6);
	light += (0.11 + 0.22*threads)*smoothstep(0.1,0.95,r) + threads*0.10;
	float pole = max(dot(target,axis),0.0);
	float focus = pow(pole,15.0);
	float jet = pow(pole,160.0)*exp(-abs(edge)*2.3)*(0.46+1.6*charge+launch);
	float eruption = exp(-abs(edge-0.078)*12.0)*pow(pole,43.0)*(0.45+loops)*charge;
	light += eruption*2.8;
	light += jet * smoothstep(0.45,1.0,r);
	light += (0.07+0.19*threads)*curl + 0.3*pow(r,4.0)*loops*face;
	float flare = exp(-abs(p.y)*85.0-abs(p.x)*2.6) + exp(-abs(p.x)*85.0-abs(p.y)*4.0);
	light *= 0.45 + diffuse*0.84 + 0.28*fresnel;
	if (daylight) {
		light *= 0.81;
	}
	light += 0.38*diffuse + 0.36*fresnel + 0.33*jet;
	light += (0.24+0.45*launch)*flare + exp(-r*6.0)*0.3;
	light += pow(max(dot(normal,normalize(vec3(-0.44,-0.45,0.78))),0.0),24.0)*0.19*face;
	vec3 white = daylight ? plasma.rgb*0.72 : vec3(1.0);
	vec3 surface = mix(plasma.rgb,highlight.rgb,focus*smoothstep(0.6,1.0,r));
	vec3 body = mix(shadow.rgb, surface, smoothstep(0.09,0.98,light));
	body = mix(body, hot.rgb, smoothstep(0.64,1.16,light));
	body = mix(body, white, smoothstep(1.06,1.6,light));
	body = mix(body,shadow.rgb,0.32*surface_z*(1.0-diffuse));
	vec3 gas = mix(surface, hot.rgb, clamp(band*0.65 + rim,0.0,1.0)*(1.0-focus));
	gas = mix(gas, white, min(1.0, rim + band*arc*0.42));
	float alpha = corona*(flame*2.4+energy*0.24) + band*0.48 + rim + 0.15*exp(-max(edge,0.0));
	alpha += jet*0.78 + focus*corona;
	alpha *= 1.0-smoothstep(2.15,3.0,r);
	vec4 ring = disk(p,t,surface_z,face);
	vec3 rgb = mix(gas,body,face);
	float envelope = mix(clamp(alpha,0.0,1.0),1.0,face);
	float combined = ring.a + envelope*(1.0-ring.a);
	rgb = (ring.rgb*ring.a+rgb*envelope*(1.0-ring.a))/max(combined,0.0001);
	vec3 edge_tint = mix(highlight.rgb,white,smoothstep(0.14,0.9,light));
	rgb = mix(rgb, edge_tint, eclipse*0.8*(0.4+0.6*band));
	rgb = mix(shadow.rgb,rgb,clamp(exposure+0.67*eruption,0.0,1.0));
	ALBEDO = rgb;
	ALPHA = clamp(combined*opacity,0.0,1.0);
}
