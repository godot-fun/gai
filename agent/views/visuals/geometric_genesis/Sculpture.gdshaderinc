// Six RGBA texels store one local frame and its two surface parameters.
// See GenesisParts.gd. The solid and the particle pass use this same transform.
uniform sampler2D poses : filter_nearest, repeat_disable;

const float GEM = 0.0;
const float BOX = 1.0;
const float SPHERE = 2.0;
const float TRIANGLE = 3.0;
const float LEAF = 4.0;
const float PETALS = 5.0;
const float ROD = 6.0;
const float RING = 7.0;
const float COIL = 8.0;
const float GEAR_RIM = 9.0;
const float BUTTERFLY = 10.0;
const float SURF = 11.0;
const float DISC = 12.0;
const float CHAMBER = 13.0;
const float FRAME = 14.0;
const float COLUMN = 15.0;
const float DOME = 16.0;
const float TENDRIL = 17.0;
const float FIN = 18.0;
const float CANOPY = 19.0;
const float JET = 20.0;
const float SADDLE = 21.0;
const float BOOK_LEAF = 22.0;
const float LATHE = 23.0;
const float CURTAIN = 24.0;
const float CARP = 25.0;
const float SHUTTER = 26.0;
const float STREAM = 27.0;
const float FLARE = 28.0;
const float VANE = 29.0;
const float STROKE = 30.0;
const float CRYSTAL = 0.0;
const float ENAMEL = 1.0;
const float PETAL = 2.0;
const float BRASS = 3.0;
const float OPAL = 4.0;
const float WIRE = 5.0;
const float FAN = 6.0;
const float BLADE = 7.0;
const float GEAR = 8.0;
const float WING = 9.0;
const float WAVE = 10.0;
const float PLANET = 11.0;
const float ANNULUS = 12.0;
const float STRINGS = 13.0;
const float NACRE = 14.0;
const float FACET = 15.0;
const float PAPER = 16.0;
const float BASALT = 17.0;
const float BELL = 18.0;
const float SCALES = 19.0;
const float OPTIC = 20.0;
const float AURORAL = 21.0;
const float MOON = 22.0;
const float TRAIN = 23.0;
const float EMBER = 24.0;
const float DROP = 25.0;
const float MANTLE = 26.0;

vec2 polygon(float t, float n) {
	float f = t*n;
	float a = floor(f)*TAU/n;
	return mix(polar(a),polar(a+TAU/n),fract(f));
}

vec3 box_at(vec2 uv) {
	vec2 p = rotate_by(polygon(uv.x,4.0),PI*0.25)*sqrt(2.0);
	float h = (uv.y-0.5)*3.0;
	return vec3(p*clamp(3.0-2.0*abs(h),0.0,1.0),clamp(h,-1.0,1.0));
}

vec2 contour(float t, vec2 a, vec2 b, vec2 c, vec2 d) {
	float h = 1.0-t;
	return h*h*h*a + t*(3.0*h*h*b+t*(3.0*h*c+t*d));
}

vec3 stage_view(vec3 p) {
	p.yz = rotate_by(p.yz, -tilt.y*0.221);
	p.xz = rotate_by(p.xz, -tilt.x*0.221);
	float g = activity.x;
	float pulse = 0.026*activity.w + 0.011*activity.y;
	pulse += 0.031*bell((g-0.696)*19.5) - 0.011*bell((g-0.783)*31.0);
	pulse -= 0.076*bell((finish-0.157)*12.0)*smoothstep(0.0,0.092,finish);
	pulse += 0.044*bell((finish-0.342)*13.0);
	return p*(1.0+pulse);
}

vec4 sculpture_at(vec2 uv, int id, out vec4 ink) {
	vec4 pole = texelFetch(poses,ivec2(0,id),0);
	vec4 seam = texelFetch(poses,ivec2(1,id),0);
	vec4 deep = texelFetch(poses,ivec2(2,id),0);
	vec4 pivot = texelFetch(poses,ivec2(3,id),0);
	vec4 a = texelFetch(poses,ivec2(4,id),0);
	vec4 b = texelFetch(poses,ivec2(5,id),0);
	vec2 st = uv;
	float u = uv.x;
	float v = uv.y;
	float kind = pole.w;
	vec3 p;
	if (kind == GEM) {
		float r = min(1.0,min(v/max(1e-6,a.y),(1.0-v)/max(1e-6,a.z)));
		vec2 q = rotate_by(polygon(u,max(3.0,a.x)),a.w)*r;
		p = vec3(q.x,2.0*v-1.0,q.y);
		st.x *= a.x;
	} else if (kind == BOX) {
		p = box_at(uv);
	} else if (kind == SPHERE) {
		st = uv*a.xy+a.zw;
		float angle = (st.y-0.5)*PI;
		p = vec3(polar(TAU*st.x)*cos(angle),sin(angle));
	} else if (kind == TRIANGLE || kind == LEAF) {
		p = vec3(u,v*(1.0-u),sin(PI*u)*sin(PI*v));
	} else if (kind == PETALS) {
		float x = u*2.0-1.0;
		float spread = pow(max(0.0,sin(PI*pow(v,1.24))),0.72);
		float arc = b.x - 0.173*sin(PI*v) + 0.043*v*v;
		arc += (0.159*x*x-0.074*abs(x))*spread + 0.053*x*v;
		p = vec3(a.y*v,x*a.x*spread,arc+0.075*a.w*v);
		p.xz = rotate_by(p.xz,a.z - 0.158*a.w*v);
		p.xy = rotate_by(p.xy,b.y*v);
	} else if (kind == ROD) {
		p = vec3(polar(u*TAU),v);
	} else if (kind == RING) {
		vec2 section = a.y*polar(v*TAU);
		p = vec3((a.x+section.x)*polar(u*TAU),section.y);
		st = uv.yx;
	} else if (kind == COIL) {
		float y = 2.0*u-1.0;
		float angle = a.x*y*a.y + 0.77*motion;
		float dist = 0.339 + 0.034*cos(5.0*y+1.37*motion);
		vec2 pos = a.w*mix(dist*polar(angle),vec2(0.56,0.0),a.z);
		vec3 normal = normalize(vec3(pos.x,0.0,pos.y)+vec3(1e-6));
		vec3 slope = vec3(0.0,0.819,0.0)-cross(vec3(0.0,1.0,0.0),normal)*a.x*dist*(1.0-a.z);
		vec2 q = polar(v*TAU)*(0.039+0.013*pow(abs(sin(u*18.0*PI)),2.0))*a.y;
		p = vec3(pos.x,y*0.819*a.y,pos.y)+q.x*normal+q.y*cross(normalize(slope),normal);
		st = uv.yx;
	} else if (kind == GEAR_RIM) {
		float az = (u+a.x)/4.0;
		vec2 edge = rotate_by(polygon(v,8.0),PI*0.125)/cos(PI*0.125);
		float tooth = smoothstep(-0.63,0.62,cos(a.y*TAU*az));
		float bump = (tooth-0.5)*0.084*smoothstep(-0.5,0.77,edge.x);
		p = vec3(polar(az*TAU)*(a.z*(0.853+0.147*edge.x)+bump),edge.y*0.045);
		st.x = az*a.y;
	} else if (kind == BUTTERFLY) {
		float t = (a.x+u)/9.0;
		vec2 base = vec2(0.025,a.y*0.086-0.061);
		if (a.z < 0.0) {
			vec2 tip = a.y < 0.5
				? contour(t,vec2(0.071,-0.206),vec2(0.576,-0.923),vec2(1.377,-0.698),vec2(0.521,-0.002))
				: contour(t,vec2(0.636,-0.083),vec2(0.956,0.201),vec2(0.363,0.793),vec2(0.077,0.294));
			float ripple = sin(t*9.0*PI);
			p = vec3(mix(base,tip,v*(1.0+0.016*ripple)),v*0.044*ripple);
			p.z += sin(PI*v)*0.123 + 0.105*sin(5.0*t+motion)*v*v;
			st.x = t;
		} else if (a.z < 3.0) {
			vec2 tip = vec2(0.454-0.143*a.z,0.765-0.126*a.z);
			p = vec3(mix(base,tip,v),0.099*sin(v*PI+motion)-0.171);
			p.x += (0.19+0.049*(2.0*u-1.0))*sin(PI*v);
		} else {
			vec2 tip = contour(u,vec2(0.019,-0.163),vec2(0.022,-0.23),vec2(0.201,-0.494),vec2(0.218,-0.451));
			p = vec3(tip,0.07+0.031*sin(u*4.0+motion))+vec3(polar(v*TAU)*0.005,0.0).xzy;
		}
	} else if (kind == SURF) {
		float x = 2.0*u-1.0;
		float y = (a.x+0.87*v)/20.87*2.0-1.0;
		float k = 3.76*x+2.4*y-1.37*motion;
		float phase = 2.4*y-2.7*x+0.86*motion;
		float h = 0.251*sin(k)+0.122*cos(phase)-0.268*x*y;
		h += 0.086*sin((2.0+a.y)*x+2.71*y+motion*0.91);
		p = vec3(0.742*x,h*a.z-0.046*sin(v*PI),0.591*y);
		st.y = 0.5+0.5*y;
	} else if (kind == DISC) {
		if (seam.w == STRINGS) {
			float az = (u-0.5)*a.x*a.z;
			float h = 0.5 + (v-0.5)*a.z;
			p = vec3(mix(polar(az-a.y),polar(az+a.y),h),2.0*h-1.0).xzy;
		} else {
			p = vec3((a.x+(v-0.5)*a.y)*polar(u*TAU*a.z+a.w),0.0).xzy;
		}
	} else if (kind == CHAMBER) {
		float chamber = (a.x+v)/36.0;
		float theta = TAU*a.y*(chamber-1.0);
		float r = 0.689*exp(0.167*theta);
		float width = r*0.498*(1.0+0.091*sin(v*PI)+0.133*smoothstep(0.972,1.0,chamber));
		p = vec3((r+width*cos(u*TAU))*polar(theta+a.z),width*sin(u*TAU));
	} else if (kind == FRAME) {
		float side = u*3.0;
		vec2 x = vec2(1.0,0.0);
		vec2 y = vec2(0.0,1.0);
		vec2 z = vec2(-1.0,-1.0);
		vec2 edge = side < 1.0 ? mix(x,y,side) : (side < 2.0 ? mix(y,z,side-1.0) : mix(z,x,side-2.0));
		p = vec3(edge*mix(a.x,a.y,v),sin(v*PI));
		st.x = side;
	} else if (kind == COLUMN) {
		float cover = clamp(3.0-6.0*abs(v-0.5),0.0,1.0);
		vec2 panel = rotate_by(polygon(u,a.x),a.y)*cover;
		p = vec3(panel.x,clamp((v-0.5)*3.0,-1.0,1.0),panel.y);
		st.x *= a.x;
	} else if (kind == DOME) {
		float theta = v*a.z;
		float scallop = 0.5-0.5*cos(u*TAU);
		float r = a.y*sin(theta)*(0.935+0.062*scallop);
		float y = -cos(theta)*a.w + 0.042*scallop*v;
		p = vec3(polar(a.x+u*TAU/12.0)*r,y).xzy;
	} else if (kind == TENDRIL) {
		float phase = a.w-5.3*u;
		float r = a.y*(0.791-0.51*b.y)*(1.0-0.596*u);
		float wave = 0.12*u*sin(phase+a.x);
		float coil = u*(1.37+0.82*b.x)+wave;
		vec2 section = polar(v*TAU)*(1.0-0.851*u)*mix(0.017,0.062,b.y);
		vec2 arm = vec2(r+0.042*cos(2.47*phase)+wave,0.09*sin(phase));
		arm += section*vec2(1.0,1.0-0.68*b.y);
		p = vec3(rotate_by(arm,a.x+coil),u*a.z+0.041).xzy;
		st = uv.yx;
	} else if (kind == FIN) {
		float f = (a.x+u)/12.0;
		float rim = smoothstep(0.746,1.0,f);
		float tip = -0.487 + 0.194*f + 0.257*f*f-0.126*rim;
		float tail = 0.363-0.643*f + 0.117*f*f+0.067*rim;
		float crest = (0.117+0.072*sin(PI*v))*exp2(-7.6*f*f);
		float beat = sin(a.y-1.74*f-0.631*v+0.079*a.z);
		float wing = 0.591*f*f*beat;
		p = vec3((0.953-0.174*beat*beat*f)*f,mix(tip,tail,v),crest+wing);
		p.z += 0.011*sin(12.0*PI*f)*sin(PI*v) + 0.138*f*(1.0-f);
		st.x = f;
	} else if (kind == CANOPY) {
		float az = mix(a.x,a.y,u);
		float r = mix(0.274,1.032,v);
		p = vec3(sin(az),-cos(az),a.z*(1.0-2.0*u))*r;
		st = vec2((a.w+u)/24.0,v);
	} else if (kind == JET) {
		vec2 tube = polar(v*TAU);
		p = vec3(u,4.0*u*(1.0-u)+a.x*tube.x,tube.y);
		st = uv.yx;
	} else if (kind == SADDLE) {
		float arc = (a.x+v)*TAU/32.0;
		vec2 chart = polar(arc)*1.224*u*a.y;
		float x = chart.x;
		float y = chart.y;
		float z = a.z*(x*x-y*y)*(1.0-a.w);
		p = vec3(x-x*x*x/3.0+x*y*y,y-y*y*y/3.0+x*x*y,z)*0.497;
		st.y = arc/TAU;
	} else if (kind == LATHE) {
		float angle = (a.x+u)*TAU/a.y;
		float y = v*2.0-1.0;
		float r = 0.287+0.334*pow(max(0.0,1.0-y*y),0.617);
		r *= 1.0-0.077*cos(u*TAU);
		if (a.z > 0.5) {
			angle += y*a.w;
			float lip = 0.113*pow(1.0-smoothstep(-1.0,-0.715,y),1.28);
			float swell = smoothstep(-0.62,0.217,y)*(1.0-smoothstep(0.217,1.0,y));
			r = 0.157 + lip + 0.341*swell + 0.117*smoothstep(0.287,0.89,y);
			r += 0.045*smoothstep(0.927,1.0,y) - 0.016*cos(u*TAU)*swell;
		}
		p = vec3(r*polar(angle),y).xzy;
	} else if (kind == BOOK_LEAF) {
		float drift = sin(PI*u)*(1.0-0.42*v);
		float curl = a.y*drift*(0.53+a.z*0.28);
		p = vec3(u*a.x,curl,0.933*(v-0.5));
	} else if (kind == CARP) {
		if (a.z == 0.0) {
			float f = (a.x+v)/20.0;
			float curve = (0.033+f*f*0.142)*sin(a.y-4.66*f);
			float amp = pow(max(0.0,sin(PI*f)),0.53);
			float r = 0.228*amp*(1.484-1.254*f)+0.052*f*f;
			p = vec3(1.083*f-0.692,curve+cos(u*TAU)*r,0.758*r*sin(u*TAU));
			st.y = f;
		} else {
			float f = (a.x+u)/8.0;
			float bend = 0.225*v*sin(a.y-4.66-1.73*v);
			vec2 tip = contour(f,vec2(0.304,0.0),vec2(0.671,0.134),vec2(0.481,0.412),vec2(0.193,0.333));
			p = vec3(0.36,0.164*sin(a.y-4.52)+a.z*f*0.062*(1.0-v),0.0);
			p.xy += vec2((tip.x+0.034)*v,bend+tip.y*v*a.z)*a.w;
			p.z = 0.106*sin(v*PI+1.73*f+a.y*0.71)*v+0.044*sin(f*PI*8.0)*sin(PI*v);
			st.x = f;
		}
	} else if (kind == SHUTTER) {
		float blade = mix(a.y,0.739,v);
		float angle = 0.79*u+0.547*(1.0-v)*(1.0-0.75*a.y);
		p = vec3(a.x*blade*polar(angle),0.027+0.046*u+0.049*(1.0-v));
	} else if (kind == STREAM) {
		float angle = v*TAU;
		float spread = (1.0-u)*(1.0+0.143*sin(27.1*u-a.y*3.16));
		float flutter = 0.172*u*sin(8.24*u-a.y*2.9+a.z);
		p = vec3(u,4.0*u*(1.0-u)+flutter+0.498*cos(angle)*spread,sin(angle)*spread);
		st = uv.yx;
	} else if (kind == STROKE) {
		float t = u*a.x;
		float r = a.w*a.x*(0.16+0.928*pow(sin(PI*t),2.0));
		vec2 nib = polar(v*TAU)*r;
		float curl = t*(1.0-t)*(0.326+0.321*sin(TAU*t+0.39*a.z));
		curl += a.y*0.098*sin(PI*t);
		p = vec3(t,nib.x+curl,nib.y+0.089*sin(TAU*t));
		st = vec2(v,t);
	} else if (kind == CURTAIN) {
		float t = (a.x+u)/64.0;
		float x = t*2.0-1.0;
		float up = smoothstep(0.48*t,0.609+0.38*t,a.y);
		float fall = smoothstep(0.331*t,0.713+0.28*t,a.z);
		float phase = x*5.73+0.923*motion+0.617*a.w;
		float rise = 0.276+0.556*(1.0-x*x)+0.083*sin(1.593*phase);
		float hem = 0.056+0.126*cos(phase)+0.091*x*x+0.064*sin(phase*2.13);
		float thickness = 0.19*cos(phase*1.53)+0.061*sin(2.79*phase);
		float drift = 0.073*sin(v*2.13+phase)+0.061*x;
		p = vec3(0.847*x+v*drift,hem-v*rise*up*(1.0-fall),thickness+0.053);
		st.x = t;
	} else if (kind == FLARE) {
		float gust = motion*3.81-6.39*v+1.16*a.y;
		float draw = pow(max(0.0,sin(PI*pow(v,0.67))),0.84);
		vec2 curl = polar(u*TAU+v*1.37)*draw;
		curl.y += 0.597*v*sin(gust+0.31*a.z);
		curl.x += 1.243*v*sin(0.661*gust)-1.07*a.x*v;
		p = vec3(curl.x,-v*(1.0-0.79*a.w),curl.y);
	} else if (kind == VANE) {
		float path = (a.x+v)/8.0;
		vec3 base = vec3(0.369,0.37,-0.054);
		vec3 sheet = vec3(0.0,0.751,0.0);
		vec3 tip = mix(sheet,vec3(0.0,0.0,0.224),a.y);
		vec3 corner = mix(base,sheet,path);
		vec3 fold = vec3(0.08,0.562,0.381);
		vec3 wound = mix(mix(base,fold,path),mix(fold,tip,path),path);
		p = mix(vec3(0.751,0.0,0.0),mix(corner,wound,a.y),u);
		p.z += 0.158*a.y*sin(u*PI)*path;
		st.y = path;
	} else {
		p = vec3(0.0);
	}
	ink = vec4(seam.w,deep.w,st);
	p = mat3(pole.xyz,seam.xyz,deep.xyz)*p + pivot.xyz;
	float strike = bell((pivot.w-0.84)*6.5)*(1.0-smoothstep(0.84,1.0,pivot.w));
	return vec4(stage_view(p),strike);
}
