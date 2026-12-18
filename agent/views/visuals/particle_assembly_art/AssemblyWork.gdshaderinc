// Instruments have independently moving elements. Keep the outlines and
// landmarks readable while the work inside them advances with flow_time.
vec4 instrument(vec4 p, int id, int mode) {
	if (mode == SEARCH && id>=1740) {
		p.xy -= vec2(-0.16,0.12);
		p.xz = turn(p.xz, flow_time*0.63);
		p.yz = turn(p.yz, 0.32);
		p.xy = turn(p.xy, 0.29) + vec2(-0.16,0.12);
		if (id>=2640) {
			float u = float((id-2640)%90)/89.0;
			p.w *= 0.54+1.65*pow(0.5+0.5*cos(u*TAU-flow_time*4.0),10.0);
		}
	} else if (mode == PAGE) {
		if (id>=2000) {
			float row = float((id-2000)/200);
			float pen = mod(flow_time*2.4,6.8)-row;
			p.w *= 0.31 + 0.92*smoothstep(p.x-0.08,p.x+0.08,pen-0.41);
			p.z += 0.094*exp(-abs(pen-p.x-0.41)*12.0);
		} else if (p.z<0.0) {
			p.x += p.z*(0.21+0.14*sin(clock*1.38));
			p.y -= p.z*0.10*cos(clock*1.38);
		}
	} else if (mode == TERMINAL) {
		if (id>=2240 && id<2420) {
			p.w *= 0.21+0.93*smoothstep(-0.42,0.42,sin(clock*5.3));
		} else if (id>=2420) {
			float wave = cos(p.z*7.0+p.y*3.0-flow_time*4.71);
			p.w *= 0.38+0.94*smoothstep(-0.24,0.82,wave);
		}
	} else if (mode == HOURGLASS && id>=1800) {
		float cycle = fract(flow_time*0.129);
		float fill = smoothstep(0.0,0.87,cycle)*(1.0-smoothstep(0.89,1.0,cycle));
		if (id>=2760) {
			float age = fract(p.y+flow_time*0.81);
			p.y = 0.216 - (0.799-0.19*fill)*age*age;
			p.xz = turn(vec2(0.015+0.071*abs(p.y),0.0),float(id)*2.39996);
			p.w *= smoothstep(0.0,0.12,age);
		} else if (id<2280) {
			p.y -= 0.267*fill;
			p.xz *= 1.0-0.66*fill;
		} else {
			p.y += (fill-0.49)*(0.28-0.54*length(p.xz));
		}
	} else if (mode == RADAR) {
		if (id>=1800 && id<2400) {
			p.xy = turn(p.xy, -flow_time*1.7);
		} else {
			float sweep = cos(atan(p.y,p.x+0.0001)+flow_time*1.7-0.16);
			p.w *= 0.61 + (id>=2400 ? 1.74 : 0.82)*smoothstep(0.71,1.0,sweep);
		}
	} else if (mode == BRANCH) {
		float wave = cos(p.y*4.2 - flow_time*4.13);
		p.w *= 0.76 + 0.77*smoothstep(0.71,1.0,wave);
		p.z += 0.062*wave;
	} else if (mode == MEMORY) {
		float tier = float(id/1000);
		p.xz = turn(p.xz,(tier==1.0 ? -0.57 : 0.46)*flow_time);
		p.y += 0.084*sin(clock*1.87+0.98*tier);
		p.w *= 0.81+0.56*smoothstep(0.63,1.0,cos(atan(p.x,p.z)+tier*2.1-clock*3.8));
	} else if (mode == GEAR) {
		vec2 center = id<1500 ? vec2(-0.316,0.0) : (id<2250 ? vec2(0.556,0.405) : vec2(0.48,-0.508));
		float angle = flow_time*(id<1500 ? 0.414 : -0.67275);
		p.xy = center+turn(p.xy-center,angle);
	} else if (mode == IMAGE && id>=1000) {
		float progress = fract(flow_time*0.26)*2.97-1.21;
		float scanline = smoothstep(p.x-0.073,p.x+0.073,progress);
		float field = 1.0-smoothstep(1.12,1.75,progress);
		p.w *= mix(0.34,1.19,scanline)*field+0.34*(1.0-field);
		p.z += 0.11*exp(-21.0*abs(progress-p.x));
		if (id>=2760) {
			p.x += 0.037*cos(p.y*84.0+flow_time*2.38);
		}
	} else if (mode == ERROR) {
		float chip = floor(float(id)/200.0);
		float chip_pulse = 0.57+0.43*sin(clock*3.82+1.7*chip);
		if (id<1600 || id>=2700) {
			p.xy *= 1.0+chip_pulse*(id>=2700 ? 0.16 : 0.057);
			p.z += 0.124*cos(chip*7.0+flow_time);
			p.xy = turn(p.xy,0.041*chip_pulse);
		}
	} else if (mode == COMPLETE && id>=1800) {
		float arc = atan(p.y,p.x)+clock*2.6;
		p.w *= 0.86+0.41*cos(arc)+0.32*pow(0.5+0.5*cos(arc*5.0),12.0);
		p.z += 0.048*sin(arc*3.0);
	}
	return p;
}
