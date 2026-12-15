shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "Harmonics.gdshaderinc"
#include "Sculpture.gdshaderinc"

// The front and back of every piece participate in the same opaque
// depth pass. Veil applies transparency to the resolved sculpture.
uniform float release;
uniform vec4 hand;
uniform vec3 lamp : source_color;
varying vec3 surface;
varying vec4 detail;
varying float striking;
varying float tag;

void vertex() {
	tag = float(INSTANCE_ID);
	vec4 mark;
	vec4 p = sculpture_at(UV,INSTANCE_ID,mark);
	detail = mark;
	surface = p.xyz;
	striking = p.w;
	VERTEX = surface * vec3(1.0,-1.0,1.0);
}

// The average coverage of fine grooves prevents grazing reflections
// from aliasing when a facet turns edge-on.
float groove(float phase, float width) {
	float grad = max(0.00001, length(vec2(dFdx(phase),dFdy(phase))));
	float d = fract(phase + 0.5) - 0.5;
	return mix(bell(d/max(0.044,grad*width)),0.109,smoothstep(0.23,0.68,grad));
}

float line_at(float d, float width) {
	return bell(d/max(0.0001,length(vec2(dFdx(d),dFdy(d)))*width));
}

void fragment() {
	vec3 n = normalize(cross(dFdx(surface),dFdy(surface)) + vec3(1e-12));
	if (n.z < 0.0) {
		n = -n;
	}
	float style = detail.x;
	float hue = detail.y;
	float u = detail.z;
	float v = detail.w;
	vec2 xy = 2.0*UV-1.0;
	float local = sin(7.23*tag);
	float time = motion*0.51;
	vec3 snow = vec3(0.94,0.99,1.0);
	float warm = 0.0;
	float edge = 0.0;
	float thread = 0.0;
	float fire = 0.0;
	float value = 1.0;
	float brush = 0.5;
	float prism = 0.0;
	if (style == CRYSTAL) {
		// Successive pavilion and crown cuts refract different strips
		// of the light box. A pair of gold rules lies below the girdle.
		float face = fract(u);
		float joint = min(abs(v-0.333333),abs(v-0.583333));
		float line = v + (face-0.5)*(0.24+0.077*local);
		float plane = abs(face-0.5) - abs(v-0.46)*2.38;
		edge = 0.88*groove(u,1.18) + 0.62*line_at(joint,0.98);
		thread = 0.31*groove(6.0*u,0.61) + 0.56*line_at(plane,0.88);
		warm = 0.92*line_at(joint-0.019,0.99) + 0.49*groove(u,0.89);
		brush = 0.5 + 0.5*cos(line*28.3 + tag + 0.412*n.x);
		prism = 0.48 + 0.43*step(0.0,plane) + 0.26*cos(floor(u)*2.14);
		float ray = 0.56 + local*0.061 + 0.178*sin(time + tag);
		fire = 0.48*bell(28.0*(line-ray)) + 0.31*bell(29.0*(v-0.338));
		fire += 0.26*line_at(line-1.34*ray,1.15);
		value *= 0.73 + 0.19*step(0.0,plane) + 0.31*brush;
	} else if (style == ENAMEL) {
		// The six faces of a box have matching recessed escutcheons.
		vec2 panel = vec2(fract(u*4.0)*2.0 - 1.0, (v-0.5)*3.0);
		if (abs(panel.y) > 1.0) {
			panel = box_at(UV).xy;
		}
		vec2 f = abs(panel);
		float rim = max(f.x,f.y);
		float border = max(rim,0.588*(f.x+f.y));
		float fine = dot(f,vec2(1.0));
		edge = line_at(1.0-rim,1.48) + line_at(0.785-border,0.61)*0.37;
		warm = line_at(0.876-border,1.15) + 0.57*line_at(0.743-border,0.54);
		warm += 0.86*line_at(0.187-fine,0.97);
		thread = 0.14*groove(fine*8.0,0.72) + 0.42*line_at(0.52-fine,0.96);
		brush = 0.5 + 0.5*cos(4.2*panel.x + 3.03*panel.y + time + 0.81*tag);
		value *= 0.52 + 0.40*brush + 0.27*smoothstep(0.66,0.82,border);
		fire = 0.34*bell(12.0*(border - 0.91)) + 0.76*bell(8.7*fine);
		prism = smoothstep(-0.5,0.41,panel.x+panel.y);
	} else if (style == PETAL) {
		// Fine veins curve out from a raised midrib into a scalloped lip.
		float x = abs(xy.x);
		float vein = 14.0*(pow(v,0.86)-0.216*x+0.028*sin(4.0*x));
		float line = x - 0.060*sin(7.0*v + tag);
		edge = 0.84*line_at(1.0-x,1.44) + 0.49*line_at(x,1.42);
		thread = 0.61*groove(u*21.0 + 0.54*sin(v*4.0 + 2.2*u),0.74);
		thread += 0.49*groove(vein,0.76)*smoothstep(0.2,0.91,x);
		brush = 0.5 + 0.5*cos(11.0*x - 1.4*v + 0.37*tag + time);
		warm = line_at(0.94-line,1.13)*0.84 + line_at(0.023-x,1.12)*0.62;
		fire = 0.28*pow(v,3.5) + 0.148*bell(12.0*x) + 0.13*bell((v-0.78)*7.0);
		value = 0.23 + 0.46*pow(v,0.71) + 0.31*brush;
		prism = v*0.82 - 0.28*hue - 0.14*x;
	} else if (style == BLADE) {
		float x = 1.0-u;
		float rim = min(x*min(v,1.0-v),u);
		float facet = v - u*0.26;
		edge = line_at(rim,1.46);
		warm = line_at(rim-0.041,0.97) + 0.55*line_at(rim-0.059,0.76);
		thread = groove(14.0*rim,0.63)*0.69 + 0.22*groove(27.0*v,0.67);
		brush = 0.5+0.5*cos(14.0*facet + 3.7*u - time + local);
		prism = smoothstep(-0.02,0.83,facet);
		fire = 0.37*bell((facet-0.69-0.22*sin(time))*14.0) + 0.32*bell(16.0*rim);
		value = 0.61 + 0.43*brush;
	} else if (style == GEAR) {
		float ring = abs(v-0.25);
		float phase = fract(u);
		edge = 0.72*groove(v*4.0 - 0.25,0.84);
		warm = 1.0 - 0.83*smoothstep(0.009,0.046,0.102-ring);
		warm += 0.71*line_at(ring-0.068,1.1) + 0.91*line_at(ring-0.041,0.71);
		thread = 0.63*groove(42.0*v,0.74);
		fire = 0.41*groove(2.0*u,0.93)*bell(ring*21.0) + 0.44*line_at(ring-0.11,0.78);
		brush = 0.5 + 0.5*cos((u + phase*0.29)*3.5 + time);
		value = 0.68;
		prism = hue;
	} else if (style == WING) {
		float x = u*9.0;
		float eye = length(vec2((u-0.47)*2.68, v-0.704));
		float spot = length(vec2((fract(x)-0.5)*1.24,v*10.0-9.108));
		float cell = v + 0.031*cos(x*TAU);
		edge = 0.67*groove(x,1.15) + 0.71*line_at(1.0-v,1.31);
		thread = 0.58*groove(x*6.0 + 0.23*sin(4.1*v+u),0.72);
		thread += 0.26*groove(cell*9.0 + sin(u*12.2),0.62);
		warm = 0.46*groove(x,1.06) + 0.68*line_at(cell-0.821,1.11);
		warm += 0.97*line_at(eye-0.128,1.36) + 0.77*line_at(eye-0.094,0.86);
		warm += 0.88*(1.0-smoothstep(0.122,0.193,spot));
		brush = 0.5 + 0.5*cos(18.0*u + 5.6*sin(v*PI) + time);
		value = (0.41 + 0.51*brush + 0.29*cell)*(1.0 - 0.65*smoothstep(0.794,0.843,cell));
		value *= smoothstep(0.075,0.142,eye);
		prism = 0.62 + 0.49*sin(5.1*v - 2.9*u) + 0.52*brush;
		fire = 0.18*bell(16.0*(v-0.5)) + 0.71*bell(19.0*eye);
		fire += 0.52*bell((cell-0.778)*51.0);
	} else if (style == WAVE) {
		float rise = sin(5.1*u + 8.7*v - 2.6*time);
		edge = 0.73*groove(UV.y,1.01);
		thread = 0.54*groove(4.0*UV.y,0.72) + 0.63*groove(27.0*u,0.69);
		warm = 0.91*line_at(UV.y-0.84,0.89)*smoothstep(-0.68,0.51,rise);
		warm += 0.39*groove(9.0*u,0.63);
		brush = 0.5+0.5*rise;
		prism = 0.81*brush - 0.18*v;
		value = 0.513+0.657*brush;
		fire = 0.58*pow(brush,5.0)*groove(18.0*u,0.84);
		fire += 0.274*groove(1.5*u-v*0.413-0.331*time,2.16);
	} else if (style == PLANET) {
		if (sculpture.x == SATURN || sculpture.x == SOLSTICE) {
			n = normalize(surface + vec3(1e-8));
		}
		float phi = u*TAU;
		float latitude = (v-0.5)*PI;
		float storm = sin(4.0*phi + 5.1*latitude + 1.35*sin(7.0*phi-latitude*7.0));
		float cloud = sin(5.0*phi + 2.7*sin(3.0*phi+8.0*latitude)+sin(17.0*latitude));
		float height = latitude + 0.021*storm + 0.027*cloud;
		float band = 17.0*height + 0.36*sin(31.1*height + time);
		float current = 0.5+0.5*sin(band);
		thread = 0.33*groove(1.28*band,0.68) + 0.27*groove(43.0*height,0.53);
		warm = 0.46*line_at(height+0.42,0.77) + 0.58*line_at(height-0.217,0.82);
		brush = 0.5 + 0.5*storm;
		prism = 0.58*current - 0.041 + 0.23*cloud;
		value = 0.46 + 0.42*current + 0.167*cloud;
		fire = 0.38*pow(1.0-max(0.0,n.z),2.14);
	} else if (style == ANNULUS) {
		float segments = 33.0+hue*7.0;
		float cut = 0.5 + 0.5*sin(u*TAU*segments);
		thread = 0.69*groove(v*4.0,0.66) + 0.17*groove(segments*u,0.53);
		edge = 0.48*groove(v,0.94);
		warm = 0.74*step(0.5,mod(hue,2.0));
		brush = 0.5 + 0.5*sin(29.0*v - u*TAU + 0.71*hue);
		prism = 0.57*brush;
		fire = 0.37*cut*pow(brush,4.0);
		value = 0.33 + 0.67*brush;
	} else if (style == STRINGS) {
		float pole = abs(2.0*v-1.0);
		edge = 0.48*groove(u,0.93);
		warm = 0.91*line_at(pole-0.924,1.17) + 0.56*line_at(pole-0.867,0.78);
		thread = 0.62*groove(u*3.0,0.81);
		brush = 0.5 + 0.5*cos(14.0*v + 1.04*tag - 2.2*time);
		value = 0.49 + 0.36*brush;
		prism = 0.41*pole - 0.31*hue;
		fire = 0.42*bell((v-fract(motion*0.37+tag*0.061))*18.0);
	} else if (style == NACRE) {
		float fold = sin(u*TAU*12.0 + 1.43*sin(PI*v));
		float line = v + 0.11*fold;
		edge = 0.68*groove(v,0.98);
		thread = 0.45*groove(8.0*v,0.67) + 0.49*groove(42.0*u + 0.39*sin(PI*v),0.73);
		warm = 0.73*line_at(0.93-v,1.15) + 0.41*line_at(0.094-v,0.76);
		warm += 0.36*groove(12.0*u,0.71);
		brush = 0.5 + 0.5*sin(line*5.0 + 2.0*time + 4.0*u*TAU);
		value = (0.48 + 0.39*brush + 0.27*sin(PI*v))*(0.56 + 0.44*hue);
		prism = 0.38*sin(9.1*hue + 5.2*u + time) + 0.14*fold;
		fire = 0.167*pow(brush,4.0);
	} else if (style == FACET) {
		float x = abs(fract(u)*2.0-1.0);
		float mark = abs(v-0.438) + 0.9*x;
		float nail = length(vec2(x-0.84,v-0.706));
		edge = 1.08*groove(v,1.21) + 0.71*groove(u,0.92);
		warm = 0.93*line_at(0.841-v,1.09) + 0.66*line_at(0.134-v,0.75);
		warm += 0.94*line_at(0.168-mark,0.96) + 0.93*bell(21.0*nail);
		thread = 0.32*groove(v*9.0,0.69) + 0.44*groove(u*17.0,0.81)*step(0.82,v);
		brush = 0.5 + 0.5*cos(4.2*fract(u)+v*3.42+tag*0.8+time);
		value = 0.59 + 0.38*brush;
		fire = 0.28*bell(3.1*mark) + 0.31*bell(9.0*v);
		prism = hue*0.81;
	} else if (style == PAPER) {
		float f = min(v,1.0-v);
		float seam = min(f*(1.0-u),u);
		edge = 0.84*line_at(seam,1.22);
		warm = 0.66*line_at(0.062-u,1.17) + 0.56*line_at(0.124-f,0.91);
		thread = 0.47*groove(v*5.0,0.68) + 0.16*groove(u*18.0,0.67);
		brush = 0.5 + 0.5*cos(11.8*u + 4.93*v + time);
		value = 0.68+0.38*brush;
		prism = hue*1.13 - 0.147 + 0.23*u;
		fire = 0.31*pow(u,3.0) + 0.18*bell(21.0*seam);
	} else if (style == BASALT) {
		float lid = 1.0-smoothstep(0.165,0.169,v);
		float height = 0.5-(v-0.5)*1.5;
		edge = 0.628*groove(u,0.987) + 0.98*line_at(height-1.0,1.17);
		warm = 0.751*line_at(0.923-height,0.813) + 0.52*line_at(0.859-height,0.759);
		warm += 0.67*line_at(v-0.107,0.78);
		thread = 0.416*groove(u*3.0,0.58)*(1.0-lid);
		brush = 0.5 + 0.5*cos(18.2*v + 2.5*fract(u) + time);
		value = 0.53*height + 0.21 + 0.38*lid;
		fire = 0.251*lid + 0.18*bell((height-0.94)*17.0);
		prism = 0.77*hue - 0.21;
	} else if (style == BELL) {
		float x = abs(2.0*u-1.0);
		float rim = 1.0-v;
		float stripe = x - 0.29*sin(v*PI*1.22);
		edge = 0.86*line_at(1.0-x,1.62) + 0.66*line_at(rim,1.36);
		warm = 0.71*line_at(0.081-rim,1.14) + 0.53*line_at(0.78-stripe,0.81);
		thread = 0.527*groove(8.0*u - 0.31*sin(4.2*v),0.72) + 0.27*groove(14.0*rim,0.61);
		brush = 0.5 + 0.5*cos(11.0*stripe + 4.1*v + time);
		value = 0.54+0.42*brush;
		prism = 0.67*x + 0.157*v;
		fire = 0.392*bell((v-0.92)*16.0)+0.46*bell((v-fract(time*0.42))*9.0);
	} else if (style == FAN) {
		float radial = v*0.73+0.27;
		float angle = 2.32*(u-0.5);
		vec2 page = vec2(sin(angle),cos(angle))*radial;
		float sun = length(page-vec2(0.34,0.696));
		float hill = 0.32+0.177*cos(5.46*page.x)+0.143*cos(8.11*page.x+0.62);
		hill += 0.029*cos(21.7*page.x) + 0.018*sin(31.4*page.x+0.89);
		float slope = page.y-hill;
		float line = 6.4*v + 0.51*sin(14.0*u+6.31*v);
		thread = 0.43*groove(slope*17.0,0.763) + 0.34*groove(12.0*v,0.66);
		edge = 0.72*groove(v,1.13) + 0.31*line_at(0.796-v,0.69);
		warm = 0.92*line_at(slope,1.36) + 0.91*line_at(v-0.936,1.19);
		warm += 0.84*(1.0-smoothstep(0.112,0.116,sun))+0.91*line_at(sun-0.129,0.87);
		warm += 0.72*line_at(v-0.122,1.27);
		brush = 0.5+0.5*cos(3.9*line+time);
		prism = smoothstep(-0.011,0.026,slope)*0.79 - 0.17;
		value = 0.51 + 0.397*prism + 0.21*brush;
		fire = bell(11.3*sun)*0.53+0.127*groove(line,1.23);
	} else if (style == MANTLE) {
		float span = u+0.391*abs(v-0.5);
		float neck = length(vec2((u-0.183)*2.7,v-0.167));
		float row = (u-0.224*v*v)*18.0;
		float point = length(vec2((fract(row)-0.5)*0.876,fract(v*9.0+0.5*floor(row))-0.5));
		float shoulder = smoothstep(0.139,0.317,u)*(1.0-smoothstep(0.49,0.67,u));
		edge = line_at(0.023-v,1.23)+0.61*line_at(0.932-v,1.21);
		thread = 0.33*groove(18.0*span+0.4*sin(7.0*v),0.713);
		thread += 0.96*bell(5.7*point)*shoulder;
		warm = 0.87*line_at(0.05-v,0.911)+0.539*line_at(neck-0.092,1.26);
		warm += 0.83*smoothstep(0.39,0.71,shoulder)*bell(6.33*point);
		brush = 0.5+0.5*cos(13.7*span-1.346*time+0.416*cos(4.0*v));
		prism = 0.233+0.41*brush+0.14*shoulder;
		value = 0.412+0.339*brush;
		fire = 0.617*bell((v-0.11)*8.661)*shoulder+0.28*bell((v-0.876)*21.0);
	} else if (style == DROP) {
		float phase = v*14.37+0.227*sin(TAU*3.0*u+tag)-2.163*motion;
		float bead = 0.5+0.5*cos(4.71*v-1.721*motion+tag);
		edge = 0.43*groove(phase,0.778);
		thread = 0.51*groove(7.0*u-0.31*cos(PI*v),0.776);
		brush = 0.51+0.48*bead;
		warm = 0.84*step(0.963,hue);
		value = 0.72+0.37*bead;
		prism = 0.23+0.37*bead;
		fire = 0.29+0.71*pow(bead,4.0);
	} else if (style == EMBER) {
		float stream = 5.0*u+0.412*sin(9.3*v+1.77*tag-1.892*motion);
		float flame = 0.5+0.5*cos(2.71*stream-1.37*motion+7.0*v);
		thread = 0.61*groove(stream,0.83)+0.31*groove(3.0*stream,0.621);
		brush = 0.19+0.4*flame+0.34*(1.0-v);
		prism = brush*0.93;
		warm = 0.17+0.441*brush;
		value = 0.6+0.61*hue;
		fire = 0.73*brush+0.42*bell(5.7*(v-0.76));
	} else if (style == TRAIN) {
		float d = length(vec2(xy.x*1.017,(v-0.781)*6.31));
		float pool = length(vec2(xy.x*1.457,(v-0.803)*9.58));
		float spine = abs(xy.x);
		thread = 0.73*groove(27.0*(v-0.147*spine),0.582)+0.59*groove(11.0*u,0.76);
		edge = 0.69*line_at(d-0.669,1.29)+0.38*line_at(spine-0.911,0.677);
		warm = 0.82*line_at(spine,1.16)*(1.0-smoothstep(0.59,0.69,v));
		warm += 0.87*(1.0-smoothstep(0.067,0.081,abs(d-0.611)));
		brush = 0.51+0.39*cos(d*9.0+time+local);
		value = (0.36+0.457*brush)*smoothstep(0.169,0.379,pool);
		prism = 0.61+0.51*cos(d*6.61)-0.24*spine;
		fire = 0.43*bell((d-0.48)*17.31);
	} else if (style == AURORAL) {
		float hiss = 0.5 + 0.5*cos(17.0*u + 1.72*sin(28.0*u+time*0.86) - time);
		float height = 1.0-v;
		float phase = 137.0*u + 2.74*sin(u*TAU*8.0+time);
		thread = 0.83*groove(phase,0.776) + 0.19*groove(phase*2.41,0.81);
		edge = line_at(v-0.086,1.34)*0.81 + 0.51*line_at(v-0.029,1.12);
		brush = 0.332 + hiss*0.637;
		value = 0.53+0.42*hiss;
		prism = 0.69*hue - 0.98*v + 0.517*hiss;
		fire = (0.317+0.99*brush)*bell((v-0.13)*7.67) + 0.38*height;
	} else if (style == MOON) {
		float phi = u*TAU;
		float mare = sin(7.0*phi+2.91*sin(v*14.0))+sin(5.0*phi-v*28.0);
		float ridge = sin(45.0*phi+4.18*sin(69.0*v)+0.37*mare);
		brush = clamp(0.57+0.184*mare+0.156*ridge,0.09,0.99);
		value = 0.83+0.22*brush;
		thread = 0.217*groove(1.37*mare+ridge,0.71);
		prism = 0.318*brush;
		warm = 0.731*step(0.99,hue);
	} else if (style == SCALES) {
		vec2 q = vec2(u*18.0, v*19.0);
		float x = fract(q.x+0.5*floor(q.y))-0.5;
		float scale = length(vec2(x,0.81*fract(q.y)));
		float marking = cos(4.0*PI*u+8.27*v)+0.565*sin(27.3*v+0.49*sin(TAU*u*6.0));
		edge = 0.56*line_at(scale-0.54,1.08);
		thread = 0.41*groove(3.0*scale,0.823);
		warm = 0.71*line_at(scale-0.62,0.8) + 0.41*smoothstep(0.49,0.72,marking);
		brush = 0.5+0.5*cos(8.37*scale+1.25*marking+time);
		prism = 0.92*smoothstep(-0.4,-0.1,marking);
		value = 0.637 + 0.326*prism;
		fire = 0.272*brush+0.241*bell(7.1*(v-0.27));
	} else if (style == OPTIC) {
		float radius_lens = length(surface.xy);
		float angle = atan(surface.y,surface.x+1e-7);
		float spokes = 0.61*cos(83.0*angle) + 0.317*sin(147.0*angle+4.29*radius_lens);
		thread = hue*0.87*groove(17.0*angle+0.074*spokes,0.684);
		edge = hue*line_at(0.168-radius_lens,1.37);
		prism = 0.65+0.41*spokes;
		brush = 0.65+0.32*cos(22.0*radius_lens+spokes+time);
		fire = hue*brush*0.967;
		value = 0.038 + 0.73*hue;
	} else if (style == OPAL) {
		float lat = UV.y*PI - PI*0.5;
		float phi = UV.x*TAU + 0.36*time;
		float band = 6.0*lat + 1.06*sin(phi*3.0 + lat*4.0 + time);
		thread = 0.41*groove(band,0.68);
		brush = 0.5 + 0.5*cos(2.8*band - time);
		fire = 0.31*brush;
		prism = 0.5 + 0.5*cos(3.3*lat + 1.2*sin(phi*4.0));
		warm = 0.73*step(0.93,hue);
	} else {
		thread = 0.51*groove(u*7.0,0.65);
		edge = 0.37*groove(v,0.88);
		brush = 0.5 + 0.5*cos(28.0*u + 3.0*v + time);
		warm = style == BRASS ? 1.0 : 0.16;
		fire = 0.26*groove(v*7.0 + motion*0.61,0.68);
		prism = hue;
	}

	vec3 reflected = reflect(vec3(0.0,0.0,-1.0),n);
	float depth = smoothstep(-0.56,0.58,surface.z);
	float diffuse = smoothstep(-0.75,0.92,dot(n,normalize(vec3(-0.76,-0.83,0.72))));
	float rim = pow(1.0 - clamp(n.z,0.0,1.0),2.81);
	float key = bell(2.39*length(reflected - normalize(vec3(-0.62,-0.34,0.94))));
	float wall = reflected.x + reflected.z*0.34 + 0.29*surface.x - 0.49;
	float strip = bell(wall*13.0) + 0.38*bell(wall*4.2);
	float canopy = reflected.y + reflected.x*0.4 + surface.y*0.57 + 0.45;
	float glint = bell(canopy*19.3) + 0.32*bell((canopy-0.141)*47.0);
	float bottom = bell(5.4*(reflected.y-0.62-0.31*surface.y));
	float sky = 0.5 + 0.5*dot(reflected,normalize(vec3(0.43,-0.46,-0.74)));
	float specular = 0.41*strip + 0.48*key + 0.51*glint + 0.29*bottom;
	float shade = 0.29 + 0.48*depth + 0.23*diffuse;
	float color_shift = 0.12*local + 0.38*prism + 0.24*hue + 0.21*diffuse;
	color_shift += 0.16*brush - 0.14*reflected.y + 0.105*sin(time + surface.z*4.0 + tag);
	vec3 tint = mix(shadow,glaze,smoothstep(0.16,0.58,color_shift));
	tint = mix(tint,dye,smoothstep(0.37,0.76,color_shift));
	tint = mix(tint,accent,0.32*smoothstep(0.787,1.112,color_shift));
	if (style == PLANET) {
		float dusk = 0.5 - 0.5*dot(n,normalize(vec3(-0.81,-0.65,0.34)));
		if (sculpture.x == SATURN) {
			tint = mix(tint, mix(vec3(0.132,0.427,0.949),dye,brush), 0.391);
			shade *= 1.4;
			fire *= 1.427;
		}
		tint = mix(tint,shadow,0.843*dusk);
		float shade_line = abs(v-0.443);
		shade *= (1.0 - 0.77*dusk)*(0.49 + 0.51*smoothstep(0.018,0.097,shade_line));
		specular *= 0.347;
		edge += 0.38*pow(1.0-max(0.0,n.z),1.91);
	} else if (style == ANNULUS) {
		float offset = length(surface.xy+vec2(-0.476,-0.302));
		shade *= 0.23 + 0.77*smoothstep(0.18,0.47,offset);
	}
	vec3 shine = mix(tint,snow,0.42+0.33*diffuse);
	vec3 color = tint*(0.21 + 0.36*sky + 0.25*diffuse + 0.25*rim + 0.16*brush)*value;
	color += mix(tint,snow,0.23)*(0.29*thread + 0.51*rim + 0.73*fire);
	color += shine*(specular*(0.43+0.58*brush) + 0.61*edge);
	color *= shade;
	vec3 gold = mix(vec3(0.36,0.103,0.039),vec3(1.0,0.73,0.29),0.24 + 0.48*sky + 0.28*brush);
	gold *= 0.43 + 0.61*diffuse + 0.33*thread + 0.21*rim;
	gold += vec3(1.0,0.88,0.68)*(0.84*specular + 0.42*edge + 0.23*fire);
	color = mix(color,gold*(0.35+0.75*shade),clamp(warm,0.0,1.0));

	if (style == TRAIN) {
		float ocellus = length(vec2(xy.x,(v-0.78)*6.31));
		vec3 plume = mix(vec3(0.016,0.2,0.57),vec3(0.027,0.98,0.547),smoothstep(0.38,0.61,ocellus));
		color = mix(color,plume*(0.17+value+0.146*thread),0.531*(1.0-warm));
	} else if (style == MOON) {
		float phase = hue*TAU + motion*0.426;
		float amount = dot(n,vec3(sin(phase),0.0,cos(phase)));
		float phase_light = smoothstep(-0.047,0.092,amount);
		if (hue > 0.99) {
			phase_light = 0.986;
		}
		color = mix(shadow*0.54, mix(color,mix(snow,gold,0.23)*brush,0.56),phase_light);
		color += shine*(0.26*rim+0.121*bell(24.7*amount));
	} else if (style == AURORAL) {
		vec3 glow = mix(vec3(0.027,0.87,0.316),vec3(0.131,0.863,1.0),smoothstep(0.0,0.39,v));
		glow = mix(glow,vec3(0.64,0.183,0.997),smoothstep(0.217,0.792,v+0.131*brush));
		color = mix(color,glow*(0.316+0.39*brush+0.57*thread+0.81*fire),0.724);
		color *= 1.0-smoothstep(0.471,1.0,v);
	}

	// Moving tools, assembling parts and departing facets catch the
	// same travelling light as the instruments behind the sculpture.
	float r = length(surface.xy);
	float beat = striking + 0.64*sin(PI*release);
	color += (shine*0.46 + gold*0.37)*beat*(0.28+edge+0.31*thread);
	if (activity.x > 0.42 && activity.x < 0.78 && finish < 0.32) {
		float d = contact_at(surface.xy).x;
		color += shine*(0.64*bell(d*29.0) + 0.39*bell(d*7.1))*(0.19 + edge + 0.46*thread + 0.61*specular);
	}
	if (hand.w > 0.0) {
		float reach = dot(surface.xy,hand.xy);
		float across = dot(surface.xy,vec2(-hand.y,hand.x));
		float span = smoothstep(0.0,0.12,hand.z-reach)*smoothstep(0.16,0.32,reach);
		float sweep = 0.31*bell((across+0.06)*12.0) + 0.58*bell(across*54.0);
		color += (lamp + 0.22*thread*snow) * (hand.w*span*sweep);
	}
	float gap = wave_radius/radius - r;
	float crest = smoothstep(0.06,0.24,finish) * bell(10.0*gap);
	float flash = bell(12.0*(fract(0.39*tag + v*0.51 + u*0.21 - 0.28*motion) - 0.5));
	color += shine*flash*(0.081 + 0.49*activity.z)*(0.31+edge+thread);
	color = mix(color,gold,0.49*release);
	vec3 foil = finish_color*(0.16 + 0.46*thread + 0.38*brush + 0.43*shade) + snow*(specular + 0.49*edge);
	color = mix(color,foil,smoothstep(-0.01,0.17,gap)*0.86);
	color += (snow+finish_color)*0.25*crest;
	if (style == AURORAL) {
		color *= (1.0-smoothstep(0.57,1.0,v))*smoothstep(0.0,0.097,min(u,1.0-u));
	}
	if (style == SCALES && sculpture.x == KOI) {
		float patchwork = sin(12.17*v+2.31*cos(TAU*u))+0.56*cos(21.0*v-4.19*sin(TAU*u));
		float porcelain = smoothstep(0.344,0.496,patchwork);
		vec3 pearl_white = vec3(1.0,0.96,0.893)*(0.419+0.571*shade+0.18*thread);
		color = mix(color,pearl_white,porcelain*0.752);
		color += vec3(0.214,0.027,0.006)*(1.0-porcelain);
	}
	float peak = max(color.r,max(color.g,color.b));
	color *= 1.0 - 0.21*smoothstep(0.97,2.01,peak);
	ALBEDO = color;
}
