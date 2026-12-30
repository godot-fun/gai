shader_type spatial;
render_mode unshaded, cull_back;

uniform float phase;
uniform float pitch;
uniform bool daylight;
uniform vec3 tint : source_color;
uniform vec3 impact;
uniform vec3 echo;
uniform float reveal;
uniform sampler2D layout_map : filter_nearest, repeat_disable;

#include "res://agent/views/visuals/go_board/Silk.gdshaderinc"
#include "res://agent/views/visuals/go_board/Koi.gdshaderinc"

varying vec3 point;
varying vec3 surface_normal;

void vertex() {
	point = VERTEX;
	surface_normal = NORMAL;
}

float stroke(float d, float width) {
	float aa = max(fwidth(d)*0.62,0.00012);
	return (1.0 - smoothstep(max(0.0,width-aa),width+aa,abs(d))) * min(1.0,width/aa+0.32);
}

float ridge(vec2 q) {
	return silk(q)*0.49+silk(q*2.06)*0.28+silk(q*4.17)*0.14+silk(q*8.55)*0.09;
}

float wave(vec2 p, vec3 hit) {
	float age = 1.0-hit.z;
	float r = length(p-hit.xy);
	float crest = r-0.23*age*(2.0-age);
	return (exp(-abs(crest)*170.0) + 0.42*exp(-abs(crest+0.018)*250.0)
		+ 0.6*exp(-abs(crest)*32.0)) * hit.z*hit.z;
}

// Evaluate nearby occluders in board space. A ray reflected towards the
// viewer intersects the virtual ellipsoid under each point of the goban.
vec3 reflections(vec2 p, vec3 view, vec3 color) {
	vec2 origin = round(p);
	float occlusion = 0.0;
	float shine = 0.0;
	float shade = 0.0;
	float energy = 0.0;
	vec3 ray = normalize(vec3(-view.x,view.y*2.34,-view.z));
	for (int i=-1;i<=1;i++) {
		for (int j=-1;j<=1;j++) {
			vec2 pos = origin+vec2(float(i),float(j));
			ivec2 texel = ivec2(pos)+ivec2(9);
			if (min(texel.x,texel.y)<0 || max(texel.x,texel.y)>18) {
				continue;
			}
			vec4 piece = texelFetch(layout_map, texel, 0);
			if (piece.b != 0.0) {
				vec2 delta = p-pos;
				float r = length(delta);
				float pulse = 0.62+0.38*sin(phase*5.0-r*6.0);
				float ray_distance = min(abs(delta.x),abs(delta.y));
				if (piece.b > 0.0) {
					energy += 0.66*exp(-abs(r-0.503)*7.6);
					energy += pulse*exp(-ray_distance*22.0)*(1.0-smoothstep(0.41,1.0,r));
				} else {
					energy += pulse*exp(-r*r*7.1)+0.53*exp(-abs(r-0.27)*27.0);
				}
			}
			if (piece.w < 0.0) {
				vec2 offset = (p-pos)*2.1;
				float r = length(offset);
				float opacity = -piece.w;
				float core = 1.0-smoothstep(0.88,1.01,r);
				float arc = 0.52+0.48*cos(4.0*atan(offset.y,offset.x)-phase*3.2);
				float edge = exp(-abs(r-0.97)*14.0);
				vec3 mist = daylight ? vec3(0.31,0.50,0.42) : vec3(0.63,0.96,0.91);
				vec3 rim = daylight ? vec3(0.66,0.30,0.06) : vec3(1.0,0.78,0.35);
				color = mix(color,mist,core*opacity*0.42);
				color = mix(color,rim,edge*(0.50+arc)*opacity);
			}
			if (piece.w < 0.001) {
				continue;
			}
			float lift = piece.g;
			vec2 dp = p-pos;
			float distance_to_stone = length(dp);
			float contact = exp(-6.4*distance_to_stone*distance_to_stone-5.0*lift);
			float cast = length(dp-vec2(0.126,0.145)*(1.0+2.0*lift));
			float shadow = (1.0-smoothstep(0.29,0.562+lift*0.32,cast))/(1.0+lift*3.2);
			occlusion += (contact*1.6 + shadow*0.81)*piece.a;
			vec3 v = vec3(-dp.x,(0.203+lift)*2.34,-dp.y);
			float t = max(dot(v,ray),0.0);
			float miss = length(v-ray*t);
			float image = 1.0-smoothstep(0.23,0.55+0.15*lift,miss);
			float weight = image * piece.a * exp(-0.84*distance_to_stone-2.2*lift);
			shine += weight*piece.r;
			shade += weight*(1.0-piece.r);
		}
	}
	color *= exp(-occlusion*(daylight ? 0.59 : 0.93));
	color *= 1.0-min(0.55,shade*0.58);
	vec3 aura = daylight ? vec3(0.94,0.41,0.038) : vec3(1.0,0.76,0.28);
	color = mix(color,aura,1.0-exp(-energy*1.2));
	return color + vec3(0.96,0.98,0.93)*shine*(daylight ? 0.096 : 0.19);
}

// Die-cut fretwork and a small four-petal flower in each corner.
float inlay(vec2 p) {
	vec2 c = 0.5-abs(p);
	float frame = stroke(min(c.x,c.y)-0.025,0.00084);
	vec2 k = c-0.029;
	float along = max(k.x,k.y);
	float across = min(k.x,k.y);
	float cut = stroke(across-0.009,0.00125) * step(along,0.070);
	cut = max(cut,stroke(abs(across-0.009)+abs(along-0.070),0.0042));
	float loop = max(abs(k.x),abs(k.y));
	cut = max(cut,stroke(loop-0.010,0.00125));
	float petal = length(abs(k)-vec2(0.0026))-0.002;
	cut = max(cut,stroke(petal,0.0013));
	float mid = min(abs(p.x),abs(p.y));
	cut = max(cut,stroke(abs(min(c.x,c.y)-0.025)+mid-0.008,0.001));
	return max(frame*0.78,cut);
}

// Miniature gilded mountain ranges engraved into the recessed side wall.
vec3 frieze(vec2 p, vec3 gold, vec3 ink, float grain) {
	float y = p.y;
	float x = p.x;
	float relief = 0.032 + 0.010*sin(29.0*x+1.7) + 0.004*sin(62.0*x);
	relief += 0.015*(ridge(vec2(x*44.0,2.6))-0.5);
	float far = 0.033+0.008*sin(x*41.0+1.2)+0.009*(silk(vec2(x*88.0,6.2))-0.5);
	float elevation = min(y-relief,0.054-y);
	float bands = stroke(y-0.018,0.0014)+stroke(y-0.057,0.0012);
	float slope = stroke(y-relief,0.00096);
	float depth = smoothstep(0.020,0.023,y)*(1.0-smoothstep(0.053,0.057,y));
	float trees = smoothstep(0.0,0.002,y-far)*0.13 + stroke(y-far,0.0008)*0.33;
	float leaf = smoothstep(0.13,0.76,grain);
	float scene = (slope*0.76+0.23*smoothstep(0.0,0.005,elevation)+trees)*depth;
	return ink*(0.43+0.33*grain) + gold*(bands*0.95 + scene*(0.55+0.45*leaf));
}

void fragment() {
	vec3 view = normalize(CAMERA_POSITION_WORLD-point);
	vec3 n = normalize(surface_normal);
	vec2 p = point.xz;
	float grain = hash21(floor(p*2900.0)+floor(point.y*3000.0));
	vec3 ink = daylight ? vec3(0.105,0.24,0.23) : vec3(0.012,0.062,0.076);
	vec3 warm = vec3(1.0,0.76,0.40);
	vec3 patina = vec3(0.39,0.20,0.056);
	float beam = 0.5+0.5*cos(p.x*12.0+p.y*4.2+0.52*sin(phase*0.31)+view.x*6.0);
	vec3 gold = mix(patina,warm,0.32+0.50*beam+0.10*grain);
	vec3 reflection = reflect(-view,n);
	float glint = pow(max(0.0,dot(reflection,normalize(vec3(-0.42,0.68,-0.55)))),15.0);
	gold += vec3(1.0,0.91,0.68)*glint*(daylight ? 0.17 : 0.49);
	if (daylight) { gold *= vec3(0.97,0.86,0.73); }
	float h = -point.y;
	vec3 color;
	if (h > 0.00001) {
		float polish = pow(1.0-abs(dot(view,n)),2.0);
		vec3 wall = frieze(UV,gold,ink,grain);
		float lip = max(1.0-smoothstep(0.0035,0.005,h),stroke(h-0.011,0.0014));
		lip += stroke(h-0.063,0.0017) + 0.63*stroke(h-0.070,0.0011);
		float groove = 0.5+0.5*sin(h*770.0);
		vec3 alloy = gold*(0.77+0.18*groove+0.26*polish);
		color = mix(wall,alloy,clamp(lip,0.0,1.0));
		color += 0.18*polish*vec3(0.66,0.89,0.95);
	} else {
		vec2 q = p*vec2(3.0,4.0);
		vec2 warp = vec2(ridge(q+1.7),ridge(q*1.57+8.0));
		float veins = ridge(q*2.3+warp*2.8);
		float silkiness = ridge(q*4.0 + warp*3.0 + veins*1.8);
		float vein = exp(-abs(veins-0.59)*54.0)*smoothstep(0.36,0.74,silkiness);
		float cloudy = 0.38*veins+0.24*silkiness+0.38*warp.x;
		float light = clamp(0.38-0.42*p.y-0.29*p.x+1.26*(cloudy-0.43)+0.17*beam,0.0,1.0);
		vec3 obsidian = mix(ink,vec3(0.071,0.35,0.33),light);
		vec3 ivory = mix(vec3(0.58,0.78,0.69),vec3(0.985,0.942,0.81),light);
		color = daylight ? ivory : obsidian;
		color += (grain-0.5)*0.033 + 0.026*tint + 0.082*vein*gold;
		color += (daylight ? vec3(0.025) : vec3(0.055,0.067,0.08))*glint;
		vec2 c = p/pitch;
		color = undercurrent(color,c,view,phase,reveal,daylight);
		float edge = max(abs(c.x),abs(c.y));
		vec2 wire = c-round(c);
		float grid = max(stroke(wire.x,0.017),stroke(wire.y,0.017))*(1.0-smoothstep(9.0,9.024,edge));
		float outer = stroke(edge-9.0,0.025);
		float star = length(c-clamp(round(c/6.0),vec2(-1.0),vec2(1.0))*6.0);
		float dots = 1.0-smoothstep(0.082,0.108,star);
		float pulse = wave(p,impact)+wave(p,echo);
		float front = phase*1.26-0.07-length(p);
		float sweep = (c.x+c.y+18.0)/36.0*0.58-reveal+0.07;
		float gleam = exp(-abs(front)*55.0)+exp(-abs(sweep)*42.0);
		vec3 wire_color = daylight ? vec3(0.22,0.21,0.11) : mix(warm,vec3(0.91,1.0,0.90),0.34);
		float lines = max(grid*(0.52+0.095*beam),outer*0.74);
		color = mix(color,wire_color,max(lines,dots)*smoothstep(-0.09,0.02,front));
		color += (daylight ? -patina : warm)*(0.58*pulse+gleam*(0.19+0.6*lines));
		color = mix(color,gold*1.14,inlay(p));
		color = reflections(c,view,color);
	}
	ALBEDO = color;
}
