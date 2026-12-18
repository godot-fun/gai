// The same deformation is evaluated for the source, destination and simulation.
const int TREE = 17;
const int PHOENIX = 18;
const int BINARY = 19;
const int CITY = 20;
const int KLEIN = 21;
const int KOI = 22;
const int DUNES = 23;
const int CRYSTAL = 24;
const int GLOBE = 25;
const int DNA = 26;
const int GEAR = 27;
const int IMAGE = 28;
const int ERROR = 29;
const int COMPLETE = 30;
const int NEURAL = 31;
const int PROJECTION = 32;

vec4 animate_rig(vec4 p, int id, int mode, inout vec3 tangent) {
	if (mode == TREE) {
		float h = p.y+0.8;
		float wind = sin(1.54*clock-2.4*h+1.6*p.z);
		p.x += 0.037*wind*h*h;
		p.z += 0.018*h*cos(clock*2.4+p.x*7.0);
		p.w *= 0.70+0.66*smoothstep(0.52,1.0,sin(h*7.0-flow_time*3.1+p.z*5.0));
	} else if (mode == PHOENIX) {
		float span = abs(p.x);
		int sample_id = id%1500;
		if (sample_id<900) {
			float feather = float(sample_id/50);
			float beat = 2.84*clock - 0.84*span - 0.017*feather;
			float tilt = 0.24*sin(beat) + 0.043*sin(beat*2.0);
			p.xz = turn(p.xz, sign(p.x)*(0.28+tilt));
			p.xy = turn(p.xy, sign(p.x)*tilt);
			p.w *= 0.8+0.47*pow(0.5+0.5*sin(span*9.0-flow_time*4.7),4.0);
		} else if (sample_id<1299) {
			float flutter = 4.7*clock + p.y*6.5 + p.x*4.0;
			p.x += 0.097*p.y*sin(flutter);
			p.z += 0.136*p.y*cos(flutter);
		}
		p.y += 0.064*sin(clock*2.84);
	} else if (mode == BINARY) {
		if (id>=1760) {
			float u = float((id-1760)%155)/154.0;
			p.w *= 0.63 + 1.82*pow(0.5+0.5*sin(u*14.0-flow_time*5.8),8.0);
			tangent.xy = vec2(-p.y,p.x-0.59)*0.07;
		} else {
			p.w *= 0.94+0.2*cos(8.0*p.y+6.1*p.z+flow_time*2.5);
		}
	} else if (mode == CITY) {
		if (id<2700) {
			float building = float(id/180);
			float pulse = sin(8.5*p.y + building*0.6 - flow_time*3.8);
			p.w *= 0.65+0.50*smoothstep(0.51,1.0,pulse);
			if (id%45>=34) {
				p.w *= 0.66+1.18*step(0.2,sin(float(id)*2.04+clock*1.2));
			}
		} else {
			p.w *= 0.52+1.63*smoothstep(0.48,1.0,cos(p.x*9.0+p.z*2.42-flow_time*4.0));
			tangent.x=0.029;
		}
	} else if (mode == KLEIN) {
		float u = float(id%200)/200.0;
		float band = float(id/200);
		float crest = cos(TAU*u*3.0+band*0.53-flow_time*2.9);
		p.w *= 0.63+0.84*smoothstep(0.51,1.0,crest);
		p.xyz *= 1.0 + 0.031*sin(clock*1.4 + p.z*5.0);
	} else if (mode == KOI) {
		int k = id%1500;
		float t = k<1100 ? float(k)/1099.0 : (k<1350 ? 1.0+0.2*float(k-1100)/249.0 : 0.36);
		float phase = 4.3*clock - 7.0*t + float(id/1500)*1.4;
		p.xy *= 1.0+0.176*sin(phase)*t*t;
		p.z += 0.082*sin(phase)*t;
		p.w *= 0.94+0.29*cos(phase+7.0*t);
	} else if (mode == DUNES) {
		float a = 4.3*p.x-1.9*p.z+1.17*clock;
		float b = 2.45*p.x+2.9*p.z-1.52*clock;
		p.y += 0.14*sin(a)+0.17*cos(b);
		tangent = vec3(0.023,0.023*(1.026*cos(3.8*p.x+1.8*p.z)+0.272*sin(7.0*p.z-2.8*p.x)+0.602*cos(a)-0.417*sin(b)),0.0);
		p.w *= 0.66+0.8*smoothstep(-0.12,0.42,p.y);
	} else if (mode == CRYSTAL) {
		float ray = cos(8.0*p.x+4.2*p.y-flow_time*3.2+p.z*2.3);
		p.w *= 0.75+1.22*pow(0.5+0.5*ray,12.0);
		p.y += (0.049+0.032*p.y)*sin(clock*1.76+float(id/600)*0.87);
	} else if (mode == GLOBE) {
		if (id>=2640) {
			float t = float((id-2640)%30)/29.0;
			float phase = fract(flow_time*0.48 + float((id-2640)/30)*0.386);
			p.w *= 0.51 + 2.66*exp(-106.0*(phase-t)*(phase-t));
		} else if (id>=2530) {
			p.w *= 0.82+0.32*sin(clock*2.38+float(id));
		} else if (id>=2290) {
			p.xz = turn(p.xz,-flow_time*0.13);
		}
	} else if (mode == DNA) {
		float wave = 7.0*p.x-flow_time*4.7;
		p.yz = turn(p.yz,0.14*sin(wave*0.35));
		if (id<2160) {
			tangent = 0.012*vec3(1.0,-6.0*p.z,6.0*p.y);
			p.w *= 0.68+0.60*pow(0.5+0.5*cos(wave),4.0);
		} else {
			float row = float((id-2160)%30)/29.0;
			p.w *= 0.63 + 1.26*pow(0.5+0.5*cos(wave-row*2.5),7.0);
		}
	} else if (mode == NEURAL) {
		p.w *= 0.62 + 1.04*pow(0.5+0.5*cos(6.2*p.x+6.8*p.y+3.1*p.z-flow_time*4.2),7.0);
	}
	return p;
}

// Spectral features are evaluated by anatomical component and crossfade
// with the same particle's destination during a transition.
vec3 pigment(vec3 tint, int mode, int id, vec3 p) {
	if (mode == IMAGE && id>=1000 && id<1320) {
		return vec3(1.0,0.64,0.18);
	}
	if (mode == RADAR && id>=2400) {
		return vec3(1.0,0.66,0.16);
	}
	if (mode == BRANCH && id>=1960) {
		return vec3(0.53,1.0,0.42);
	}
	if (mode == GEAR && id>=1500) {
		return vec3(0.24,0.81,1.0);
	}
	if (mode == LENS && id%23==0) {return vec3(0.24,0.68,1.0);}
	if (mode == GLOBE) {
		if (id>=2640) {return vec3(0.26,0.70,1.0);}
		if (id>=2530) {return vec3(1.0,0.65,0.17);}
		if (id>=2290) {return vec3(0.82,0.91,1.0);}
		if (id>=1540) {return vec3(0.065,0.24,0.84);}
		return mix(vec3(0.062,0.57,0.98),vec3(0.24,1.0,0.78),0.5+p.y*0.56);
	}
	if (mode == BRAIN && id%1500>=1200) {
		return vec3(0.28,0.84,1.0);
	}
	if (mode == KOI && id>=1500) {
		return mix(vec3(0.072,0.42,0.98),vec3(0.29,1.0,0.87),smoothstep(-0.16,0.20,p.z));
	}
	if (mode == BINARY && id<1400) {
		return mix(vec3(1.0,0.27,0.12),vec3(1.0,0.81,0.25),smoothstep(-1.04,0.14,p.x));
	}
	if (mode == PHOENIX) {
		float feather = float((id%1500)/50);
		float feather_tint = smoothstep(-0.68,0.84,p.y+0.23*abs(p.x)+0.15*cos(feather*2.31));
		return mix(vec3(1.0,0.14,0.033),vec3(1.0,0.88,0.26),feather_tint);
	}
	if (mode == CITY && id<2700 && id%45>=34) {
		return vec3(1.0,0.62,0.31);
	}
	if (mode == TREE && p.y>0.14 && id%13==0) {return vec3(1.0,0.76,0.19);}
	if (mode == TREE && p.y<0.14) {
		return mix(vec3(0.94,0.53,0.18),tint,smoothstep(-0.72,0.14,p.y));
	}
	return tint;
}
