shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;

// The ordering matches ToolFamily in ToolConstellation.gd.
const int READ = 1;
const int WRITE = 2;
const int SEARCH = 3;
const int SHELL = 4;
const int WEB = 5;
const int IMAGE = 6;
const int AUDIO = 7;
const int EDIT = 8;
const int FETCH = 9;

uniform int family;
uniform float clock;
uniform float power;
uniform float opacity;
uniform vec4 ink : source_color;
uniform bool failed;
uniform bool daylight;
varying vec3 crust;
varying vec3 sun_direction;

float hash(vec3 p) {
	p = fract(p*vec3(0.1031,0.1030,0.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec3 x = vec3(1,0,0);
	vec3 y = vec3(0,1,0);
	vec3 z = vec3(0,0,1);
	return mix(mix(mix(hash(i),hash(i+x),f.x),mix(hash(i+y),hash(i+x+y),f.x),f.y),
		mix(mix(hash(i+z),hash(i+x+z),f.x),mix(hash(i+y+z),hash(i+x+y+z),f.x),f.y),f.z);
}

float filament(float value, float width) {
	return 1.0-smoothstep(width,width+max(0.001,fwidth(value)),abs(value));
}

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 v = b-a;
	return length(p-a-v*clamp(dot(p-a,v)/dot(v,v),0.0,1.0));
}

float box(vec2 p, vec2 half_size) {
	vec2 q = abs(p)-half_size;
	return abs(length(max(q,vec2(0.0)))+min(max(q.x,q.y),0.0));
}

// Draw the mark on the planet itself so a nearer surface can occlude it.
// p is in a screen-facing tangent plane and is independent of axial spin.
float glyph(vec2 p) {
	if (failed) {
		vec2 v = abs(p);
		return segment(v,vec2(0),vec2(0.72));
	}
	if (family == READ) {
		float paper = box(p, vec2(0.76,1.0));
		float first = segment(p,vec2(-0.39,-0.28),vec2(0.39,-0.28));
		float second = segment(p,vec2(-0.39,0.29),vec2(0.14,0.29));
		return min(paper,min(first,second));
	}
	if (family == WRITE) {
		float page = box(p,vec2(0.78,1.0));
		float h = segment(p,vec2(-0.41,0.0),vec2(0.41,0.0));
		float v = segment(p,vec2(0.0,-0.41),vec2(0.0,0.41));
		return min(page,min(h,v));
	}
	if (family == EDIT) {
		vec2 pen = vec2(p.x-p.y,p.x+p.y)*0.707107;
		float shaft = box(pen-vec2(0.14,0.0),vec2(0.96,0.30));
		float tip = segment(vec2(pen.x,abs(pen.y)),vec2(-0.82,0.30),vec2(-1.31,0.0));
		float line = segment(p,vec2(0.09,0.93),vec2(0.92,0.93));
		return min(shaft,min(tip,line));
	}
	if (family == SEARCH) {
		return min(abs(length(p+0.2)-0.73),segment(p,vec2(0.32),vec2(1.04)));
	}
	if (family == SHELL) {
		float angle = segment(vec2(p.x,abs(p.y)),vec2(-0.12,0.0),vec2(-0.82,0.71));
		return min(angle,segment(p,vec2(0.04,0.68),vec2(0.92,0.68)));
	}
	if (family == FETCH) {
		float arrow = segment(p,vec2(0.0,-1.02),vec2(0.0,0.51));
		arrow = min(arrow,segment(vec2(abs(p.x),p.y),vec2(0.0,0.51),vec2(0.61,-0.10)));
		return min(arrow,segment(p,vec2(-0.84,0.94),vec2(0.84,0.94)));
	}
	if (family == WEB) {
		float globe = abs(length(p)-1.0);
		float meridian_line = abs(length(p*vec2(2.45,1.0))-1.0)*0.53;
		return min(min(globe,meridian_line),segment(p,vec2(-1,0),vec2(1,0)));
	}
	if (family == IMAGE) {
		float frame = box(p,vec2(1.0,0.79));
		float peak = min(segment(p,vec2(-0.98,0.52),vec2(-0.34,-0.17)),segment(p,vec2(-0.34,-0.17),vec2(0.65,0.78)));
		return min(min(frame,peak),length(p-vec2(0.44,-0.29))-0.075);
	}
	if (family == AUDIO) {
		float k = clamp(round(p.x*2.32),-2.0,2.0);
		float height = 0.51+0.39*sin(clock*4.2+2.7*k);
		return segment(vec2(p.x,abs(p.y)),vec2(k*0.43,0.0),vec2(k*0.43,0.14+height));
	}
	return min(segment(abs(p),vec2(0.0),vec2(0.85,0.0)),segment(abs(p),vec2(0.0),vec2(0.0,0.85)));
}

void vertex() {
	crust = NORMAL;
	// All planets receive their key light from the star at the world origin.
	sun_direction = (VIEW_MATRIX*vec4(-MODEL_MATRIX[3].xyz,0.0)).xyz;
}

void fragment() {
	vec3 p = normalize(crust);
	vec3 n = normalize(NORMAL);
	vec3 eye = normalize(VIEW);
	vec3 sun = normalize(sun_direction+vec3(0.00001));
	float edge = clamp(1.0-dot(n,eye),0.0,1.0);
	float fresnel = pow(edge,1.5);
	float light = smoothstep(-0.36,0.92,dot(n,sun));
	float specular = pow(max(0.0,dot(reflect(-sun,n),eye)),32.0);
	float latitude = asin(clamp(p.y,-1.0,1.0));
	float meridian = atan(p.z,p.x);
	float blotches = noise(p*3.6)+0.52*noise(p*9.0)+0.25*noise(p*25.0);
	vec3 hue = vec3(0.17,0.66,0.96);
	vec3 emission = vec3(0.62,0.92,1.0);
	float pattern = 0.13*blotches;
	float glow = 0.0;
	if (family == READ && !failed) {
		// Glacial faults and a scanning latitude.
		hue = vec3(0.08,0.52,0.97);
		float facet = noise(floor(p*8.0)+0.3);
		pattern = 0.21*blotches+0.58*facet;
		glow = 0.45*filament(blotches-0.76,0.018);
		glow += exp(-abs(p.y-0.88*sin(clock*2.5))*24.0);
	} else if (family == WRITE || failed) {
		hue = vec3(0.67,0.14,0.045);
		emission = vec3(1.0,0.42,0.08);
		float magma = abs(blotches - 0.84 + 0.045*sin(clock*2.6+p.x*3.1));
		pattern = 0.32*blotches;
		glow = 1.1*exp(-magma*18.0)+0.48*exp(-magma*6.0);
	} else if (family == EDIT) {
		// Crystal faces catch the light one facet at a time.
		float face = hash(floor(p*5.5));
		hue = mix(vec3(0.45,0.27,0.94),vec3(0.36,0.86,1.0),face);
		pattern = 0.14+0.85*face;
		glow = pow(max(0.0,sin(face*9.0+clock*1.7)),9.0)*0.45;
	} else if (family == SEARCH) {
		hue = vec3(0.04,0.78,0.52);
		emission = vec3(0.33,1.0,0.72);
		float pulse = 0.5+0.5*cos(p.y*14.0-clock*4.0+1.7*blotches);
		pattern = 0.25+0.35*blotches;
		glow = 0.61*pow(pulse,7.0)+0.23*pow(abs(p.y),4.0);
	} else if (family == SHELL) {
		hue = vec3(0.51,0.23,0.94);
		emission = vec3(0.91,0.64,1.0);
		pattern = 0.59*blotches;
		float bolt = abs(blotches-0.83+0.076*sin(p.y*9.0+clock*2.6));
		glow = exp(-bolt*28.0)*(0.29+0.71*pow(0.5+0.5*sin(clock*6.0+p.x*6.0),4.0));
	} else if (family == WEB) {
		// Continents, oceans and a rotating navigation grid.
		float land = smoothstep(0.83,0.91,blotches);
		hue = mix(vec3(0.06,0.23,0.97),vec3(0.03,0.9,0.76),land);
		pattern = 0.51+0.22*blotches;
		vec2 grid = sin(vec2(meridian,latitude)*vec2(6.0,7.0));
		glow = 0.37*max(filament(grid.x,0.026),filament(grid.y,0.026));
		glow += 0.52*step(0.92,hash(floor(p*22.0)))*land;
	} else if (family == FETCH) {
		hue = vec3(0.94,0.45,0.12);
		emission = vec3(1.0,0.76,0.33);
		float bands = sin(24.0*p.y+3.8*blotches);
		pattern = 0.48+0.24*bands+0.24*blotches;
		glow = 0.66*pow(0.5+0.5*bands,9.0);
	} else if (family == IMAGE) {
		hue = 0.55+0.44*cos(vec3(2.1,0.0,4.2)+blotches*5.4+edge*5.8+clock*0.61);
		emission = hue;
		pattern = 0.64;
		glow = 0.6*pow(0.5+0.5*cos(21.0*edge+2.1*blotches),4.0);
	} else if (family == AUDIO) {
		hue = vec3(0.12,0.41,0.94);
		float wave = sin(meridian*5.0-clock*3.1)*0.23+0.08*sin(meridian*11.0+clock*2.3);
		pattern = 0.31+0.32*blotches;
		glow = exp(-abs(p.y-wave)*22.0)+0.34*exp(-abs(abs(p.y-wave)-0.26)*26.0);
	}
	if (failed) {
		hue = mix(hue,ink.rgb,0.84);
		emission = ink.rgb;
	}
	vec3 rim = mix(hue,ink.rgb,0.38+0.42*power);
	vec3 base = vec3(0.009,0.024,0.062);
	vec3 col = base + hue * (0.18+light*0.69)*pattern;
	col += emission*glow*(0.39+0.46*light);
	col += rim*(0.4+0.88*light)*fresnel;
	col += vec3(1.0,0.91,0.69)*(specular*0.75+0.18*light*light*light);
	col += ink.rgb*power*(0.06+0.48*fresnel);
	// Keep the central glyph readable over spinning, high-frequency terrain.
	col = mix(col*0.38,col,smoothstep(0.13,0.42,edge));
	if (daylight) {
		col = mix(vec3(0.93,0.98,1.0),hue,0.12+0.22*pattern+0.28*glow);
		col = mix(col,ink.rgb,min(0.92,0.84*fresnel+0.24*light));
	}
	vec3 right = normalize(cross(vec3(0,1,0),eye));
	vec3 up = cross(eye,right);
	vec2 uv_mark = vec2(dot(n,right),-dot(n,up))/0.48;
	float aa = max(0.001,0.54*length(vec2(dFdx(uv_mark.x),dFdy(uv_mark.y))));
	float line_width = max(0.07,aa*0.88);
	float d = glyph(uv_mark);
	float mark = 1.0-smoothstep(line_width-aa,line_width+aa,d);
	float keyline = 1.0-smoothstep(line_width,line_width+aa*2.4,d);
	vec3 symbol = daylight ? ink.rgb*0.58 : mix(ink.rgb,vec3(1.0),0.55);
	col = mix(col,daylight ? vec3(1.0) : base,0.66*keyline);
	ALBEDO = mix(col,symbol,mark);
	ALPHA = opacity;
}
