shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "Survey.gdshaderinc"

uniform vec4 sites[3];

// Orthographic survey: x runs across the valley and y points toward the viewer.
vec2 gradient(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	float a = fract((q.x + q.y) * q.z) * TAU;
	return vec2(cos(a), sin(a));
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 w = f*f*f*(f*(f*6.0-15.0)+10.0);
	vec2 x = vec2(1, 0);
	vec2 y = vec2(0, 1);
	return mix(mix(dot(gradient(i), f), dot(gradient(i+x), f-x), w.x),
		mix(dot(gradient(i+y), f-y), dot(gradient(i+1.0), f-1.0), w.x), w.y);
}

float spur(vec2 p, vec2 center, vec2 extent) {
	return max(1.0 - length((p-center)/extent), 0.0);
}

// Signed reach of a mountain spur. Overlap broad folds at the back
// with narrower fingers pointing into the foreground cloud basin.
float finger(vec2 p, vec2 center, vec2 radii) {
	return (1.0-length((p-center)/radii))*min(radii.x,radii.y);
}

float foothills(vec2 p, vec2 bend, float rock) {
	vec2 cut = p+0.118*bend;
	cut += 0.054*vec2(noise2(p*7.6),noise2(p*8.2+6.1));
	cut += 0.018*vec2(noise2(p*20.0+3.1),noise2(p*18.0-1.1));
	float d = finger(cut,vec2(-0.10,-0.27),vec2(1.23,1.04));
	d = max(d,finger(cut,vec2(-0.96,-0.04),vec2(0.408,0.51)));
	d = max(d,finger(cut,vec2(-0.81,0.37),vec2(0.33,0.42)));
	d = max(d,finger(cut,vec2(-0.59,0.53),vec2(0.223,0.40)));
	d = max(d,finger(cut,vec2(0.75,-0.18),vec2(0.585,0.78)));
	d = max(d,finger(cut,vec2(1.035,0.26),vec2(0.255,0.414)));
	d = max(d,finger(cut,vec2(0.52,0.53),vec2(0.295,0.51)));
	d = max(d,finger(cut,vec2(-0.02,0.45),vec2(0.62,0.706)));
	d = max(d,finger(cut,vec2(-0.286,0.96),vec2(0.215,0.373)));
	d = max(d,finger(cut,vec2(0.30,0.92),vec2(0.17,0.303)));
	d += 0.031*noise2(12.7*p+4.8) + 0.125*rock;
	return d;
}

// Broken ends of two ridges reappear through the low cloud in front.
float outcrop(vec2 p, vec2 center, vec2 radii, float height) {
	vec2 local = (p-center)/radii;
	float d = length(local);
	return mix(height,-0.34,smoothstep(0.19,1.0,d));
}

void fragment() {
	vec2 grid = grid_at(UV);
	vec2 p = survey(grid);
	vec2 bend = vec2(noise2(3.0*p), noise2(3.0*p + 8.4));
	vec2 q = p + 0.16*bend;
	float ridge = max(0.90*spur(q, vec2(-0.29,-0.53), vec2(0.71,0.95)),
		0.78*spur(q, vec2(-0.64,-0.28), vec2(0.71,0.62)));
	ridge = max(ridge, 0.49*spur(q, vec2(0.09,-0.86), vec2(0.67,0.84)));
	ridge = max(ridge, 0.57*spur(q, vec2(0.77,-0.23), vec2(0.64,0.68)));
	ridge = max(ridge, 0.44*spur(q, vec2(-0.85,0.33), vec2(0.77,0.64)));
	ridge = max(ridge, 0.26*spur(q, vec2(0.65,0.52), vec2(0.61,0.59)));

	// Ridged multifractal. Narrow secondary ridges decay toward the floodplain.
	vec2 domain = q * 3.55 + 9.7;
	float rock = 0.0;
	float amplitude = 0.42;
	float weight = 1.0;
	for (int i=0; i<7; i++) {
		float fold = abs(noise2(domain));
		rock += (0.19-fold) * amplitude * weight;
		weight = clamp(1.24 - fold*1.72, 0.3, 1.0);
		domain = mat2(vec2(1.65,1.21), vec2(-1.21,1.65))*domain + 3.41;
		amplitude *= 0.52;
	}

	float stream = q.x + 0.25*sin(5.8*q.y - 0.98) + 0.045*sin(2.9*q.y);
	float shore = smoothstep(0.13, 0.57, abs(stream));
	float hills = 0.075 + 0.08*noise2(q*4.5) + 0.05*noise2(q*8.7);
	float height = hills + ridge * (0.82 + 1.08*rock) + 0.29*rock;
	height -= (1.0-shore) * (0.19 + 0.30*ridge) * smoothstep(-0.66,-0.05,q.y);
	height -= 0.08*smoothstep(0.91,1.39,p.y);
	// Stone sills divide the outlet into a broad chute and a side channel.
	float sill = 0.053+0.19*rock+0.034*noise2(p*24.0);
	float flank = smoothstep(0.145,0.238,abs(p.x+0.01));
	sill += flank*(0.078*noise2(p*9.1)-0.028*smoothstep(-0.25,0.0,p.x));
	float notch = min(abs(p.x+0.056)-0.093,abs(p.x-0.105)-0.028);
	float spill = smoothstep(0.875,0.995,max(grid.x,grid.y))*(1.0-smoothstep(0.40,0.65,abs(p.x)));
	height = mix(height,sill - 0.14*(1.0-smoothstep(-0.03,0.048,notch)),spill);
	// Where the basin opens to the sky, erode the mass into overlapping
	// slopes. Negative ground outside the catchment is solid rock.
	float reach = foothills(p,bend,rock);
	float slope = smoothstep(-0.195,0.198,reach);
	float keep = smoothstep(0.015,0.29,reach);
	float bench = -0.328+0.421*slope+(0.73*rock+0.046*noise2(p*18.1))*slope;
	float outer = mix(bench,max(height,0.049+rock*0.19),keep);
	float channel = smoothstep(0.66,0.91,p.y)*(1.0-smoothstep(0.178,0.30,abs(p.x+0.01)));
	float catchment = max(channel,smoothstep(0.107,0.24,reach));
	height = mix(outer,height,catchment);
	float shelter = max(keep,channel);
	float keep_shore = smoothstep(0.0,0.073,reach)*(1.0-smoothstep(0.10,0.21,reach))*(1.0-channel);
	height = mix(height,max(height,0.028+0.025*noise2(p*27.0)),keep_shore);

	// The water leaves on the original grid line. Lower only the narrow
	// throat beyond it so the jets are in free fall immediately.
	float ledge = max(grid.x,grid.y)-1.0;
	float fault = 0.041*noise2(p*12.8)+0.037*noise2(p*36.0)+0.031;
	float lip = ledge-flank*fault;
	float plunge = channel*smoothstep(0.001,0.026+0.125*flank,lip);
	height = mix(height,-0.34,plunge);
	shelter *= 1.0-channel*step(0.001,ledge);
	// Lower summits share the erosion of the main massif.
	if (abs(p.x)>0.425 && p.y>0.18) {
		vec2 ledges = p+0.087*bend+0.035*vec2(noise2(p*19.5),noise2(p*13.0+8.1));
		float peak = outcrop(ledges,vec2(-1.093,0.630),vec2(0.174,0.235),0.126);
		peak = max(peak,outcrop(ledges,vec2(-1.193,0.579),vec2(0.161,0.213),0.054));
		vec2 spur_axis = vec2(ledges.x-0.63*(ledges.y-0.72),ledges.y);
		peak = max(peak,outcrop(spur_axis,vec2(-1.02,0.727),vec2(0.138,0.281),0.051));
		peak = max(peak,outcrop(ledges,vec2(0.657,0.978),vec2(0.183,0.226),0.057));
		peak = max(peak,outcrop(ledges,vec2(0.768,0.881),vec2(0.195,0.257),0.097));
		peak = max(peak,outcrop(ledges,vec2(1.278,0.485),vec2(0.137,0.185),0.115));
		float flank_height = peak+smoothstep(-0.31,-0.15,peak)*(0.58*rock+0.04*noise2(p*27.0));
		height = max(height,flank_height);
	}

	// Set each terrace into the hillside and blend its apron back into the slope.
	for (int i=0; i<3; i++) {
		float d = distance(sites[i].xy,p)/sites[i].z;
		height = mix(sites[i].w,height,smoothstep(0.77,1.42,d));
	}
	// A submerged margin keeps even the last noise octave clear of the
	// boundary. RG encodes signed height, B rock texture, A shelter.
	float margin = smoothstep(SURVEY_RADIUS-0.060,SURVEY_RADIUS-0.005,max(abs(grid.x),abs(grid.y)));
	height = mix(height,-0.33,margin);
	shelter *= 1.0-margin;
	float h = clamp((height + 0.35) / 1.6, 0.0, 1.0) * 255.0;
	COLOR = vec4(floor(h)/255.0, fract(h), 0.5 + rock*2.4, shelter);
}
