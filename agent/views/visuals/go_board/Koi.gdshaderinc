// The fish move on the opposite banks of a circular current under the stone.
// Unwrap the arc into distance from the snout and signed width. A travelling
// body wave builds towards the tail, with a much smaller counterstroke at the head.
float filament(float d, float width, float aa) {
	return (1.0-smoothstep(width*0.33,width+aa,abs(d)))*min(1.0,width/aa+0.18);
}

float fin(vec2 p, float aa) {
	float t = clamp(p.x,0.0,1.0);
	float fan = sqrt(max(0.0,t*(1.0-t)));
	float bend = t*t*0.58;
	float d = abs(p.y-t+bend)-fan*0.64;
	float mask = smoothstep(-aa,aa,min(min(p.x,1.0-p.x),-d));
	float stripe = sin(33.0*(p.y+bend)/(0.26+t));
	return mask*(0.41+stripe*0.13+0.33*smoothstep(0.0,0.92,t)+0.38*filament(d,0.05,aa));
}

vec3 carp(vec3 jade, vec2 pos, vec2 radial, float radius, float time, float turn, float pixel, bool amber, bool day) {
	float len = amber ? 3.64 : 3.44;
	float arc = atan(dot(pos,vec2(radial.y,-radial.x)),dot(pos,radial));
	float u = arc*radius/len;
	if (u < -0.08 || u > 1.80) { return jade; }
	float oscillation = time*3.57 + (amber ? 0.0 : 2.2);
	float swing = sin(oscillation-4.56*u);
	float bend = swing*(0.012+0.086*u*u)+0.018*sin(1.39*time+2.35*u);
	float v = (length(pos)-radius)/len-bend;
	float aa = max(0.0013,pixel/len);
	float y = abs(v);
	float waist = 0.036+0.114*exp(-pow(abs((u-0.31)/0.37),2.0));
	float head = sqrt(max(0.0,1.0-pow(clamp(1.0-u/0.18,0.0,1.0),2.0)));
	float width = waist*head;
	float body = smoothstep(-aa,aa,min(min(u,1.015-u),width-y));
	float edge = filament(width-y,0.007,aa);
	float gill = filament(u+3.4*v*v-0.26,0.006,aa);
	float eye = length(vec2(u-0.096,y-0.084));
	float barb = filament(y-(0.065+u*0.64+0.05*sin(19.0*u)),0.004,aa);
	barb *= smoothstep(0.016,0.04,u)*(1.0-smoothstep(0.10,0.23,u));

	// Offset every other row of scales. Keep the tips translucent as if
	// they were brushed onto the translucent back of a piece of jade.
	vec2 scales = vec2((u-0.2)*15.0,v*18.0);
	scales.x += 0.5*mod(floor(scales.y+0.5),2.0);
	vec2 cell = fract(scales+0.5)-0.5;
	float arclet = filament(cell.x+cell.y*cell.y*1.18-0.18,0.080,aa*15.0);
	float shell = arclet*smoothstep(0.225,0.33,u)*(1.0-smoothstep(0.74,0.94,u));
	float spine = filament(y,0.007,aa)*smoothstep(0.26,0.51,u);
	float flash = 0.50+0.50*sin(19.0*u+1.7*time+v*9.0);
	float pigment = 0.39+0.11*flash+0.17*smoothstep(0.05,0.17,y);
	pigment += 0.39*edge+0.19*gill+0.22*shell+0.24*spine;
	pigment *= smoothstep(0.008,0.011+aa,eye);
	pigment += 0.61*filament(eye-0.016,0.004,aa);
	float breath = sin(oscillation+v*2.4);
	float fins = fin(vec2((u-0.235)/0.27,(y-0.119)/(0.19+0.03*breath)),aa*4.0);
	fins = max(fins,fin(vec2((u-0.62)/0.20,(y-0.066)/0.13),aa*5.2)*0.77);
	float tail = clamp((u-0.93)/0.58,0.0,1.0);
	float lateral = y/(0.043+0.14*tail);
	float lobes = 0.57+0.44*smoothstep(0.0,0.88,lateral);
	float veil = min(min(u-0.93,0.93+0.58*lobes-u),0.044+0.152*tail*tail-y);
	float silk_fin = smoothstep(-aa,aa,veil)*(0.38+0.17*cos(23.0*lateral)+0.43*filament(veil,0.007,aa));
	float pattern = max(barb*0.82,mix(max(fins,silk_fin),pigment,body));
	float softness = exp(-max(y-width,0.0)*14.0)*smoothstep(-0.08,0.08,u)*(1.0-smoothstep(0.92,1.62,u));
	float trail = filament(y-0.22-0.035*sin(7.0*u+time),0.004,aa);
	trail *= smoothstep(0.3,0.95,u)*(1.0-smoothstep(1.15,1.79,u));
	float brilliance = (pattern+0.108*softness+0.39*trail)*(0.29+turn*0.63);
	vec3 metallic = amber ? vec3(1.0,0.69,0.22) : vec3(0.68,0.94,0.96);
	if (day) { metallic = amber ? vec3(0.78,0.30,0.046) : vec3(0.013,0.33,0.40); }
	return mix(jade,metallic,min(brilliance,0.97));
}

vec3 undercurrent(vec3 jade, vec2 p, vec3 view, float time, float ending, bool day) {
	vec2 pos = p-view.xz*0.42;
	float reach = length(pos);
	float pixel = max(0.002,length(fwidth(pos))*0.47);
	if (reach<0.41 || reach>6.8 || (time<0.9 && ending<0.0)) { return jade; }
	float turn = smoothstep(0.0,0.88,ending);
	float angle = time*0.34+turn*0.85-1.37;
	vec2 radial = vec2(cos(angle),sin(angle));
	float radius = mix(3.84+0.63*sin(0.47*time),2.15,turn);
	vec3 result = carp(jade,pos,radial,radius,time,turn,pixel,true,day);
	result = carp(result,pos,-radial,radius-0.25*(1.0-turn),time,turn,pixel,false,day);
	return mix(jade,result,max(smoothstep(0.9,3.3,time),turn));
}
