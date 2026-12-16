// Three successive banks of 14 sites. Reuse positions cyclically for short
// inputs. The bank selects the head, not the direction of the causal edge.
uniform vec4 links[105];

float influence(int src, int dest, int head) {
	int a = min(src%count,dest%count);
	int b = max(src%count,dest%count);
	return links[b*(b+1)/2+a][head];
}

vec3 nucleus(int id) {
	vec4 k = rand4(id+162);
	vec4 e = encoding[id%count];
	float z = 69.4 + float(id)*1.37 + 1.9*(k.x-0.5);
	float phase = 0.16*clock.y + 0.048*z + 0.16*e.x;
	float a = float(id)*2.39996+phase+0.51*k.z + 0.37*signature.w;
	float r = 5.1 + 10.4*square(k.y) + e.z*0.86 + 1.4*sin(phase+k.y*TAU);
	vec2 at = radial(a)*r*vec2(1.32,0.94);
	return along(z,at);
}

vec3 nerve_color(int id) {
	float k = rand4(id+267).z;
	float v = 0.5+0.43*encoding[id%count].y;
	vec3 cold = mix(OCEAN,ICE,0.26+v*0.56);
	vec3 hot = mix(FIRE,SUN,0.17+0.61*k);
	return mix(cold,hot,smoothstep(0.18,0.36,k));
}

float spark_time(int i) {
	return (0.5+0.5*sin(clock.y*2.18+float(i)*1.374+signature.x*3.22))*(1.0+0.26*activity);
}

// Every strand has a thick root, several divisions, and terminal branches.
// Fine deviations vanish at the root so the cluster travels as one volume.
vec3 dendrite(int id,int limb,vec4 f,float u) {
	vec4 root = rand4(id*41+limb+76);
	vec4 branch = rand4(id*119+limb*7+int(f.w*5.0)+771);
	float phase = root.z*TAU+0.51*clock.y + u*2.69;
	float angle = float(limb)*2.39996 + 0.44*root.x + 0.094*clock.y;
	float bend = sin(phase)*0.68 + 0.31*cos(1.9*u+root.x*5.3+0.46*clock.y);
	float fork = (branch.y-0.5)*smoothstep(0.19,0.76,u);
	float twitch = (f.y-0.5)*smoothstep(0.37,1.0,u);
	float fine = sin(8.8*u+phase)*0.092 + cos(16.7*u+phase)*0.038;
	angle += bend + fork*1.58 + twitch*0.86 + fine + 0.035*(f.x-0.5);
	float r = (2.38+3.43*root.w)*(0.82+0.24*f.z)*u;
	float z = r*(root.y-0.5)*2.33+0.55*u*cos(phase);
	return vec3(radial(angle)*r,z);
}
