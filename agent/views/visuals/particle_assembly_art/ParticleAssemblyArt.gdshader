shader_type canvas_item;
render_mode unshaded, blend_add;

uniform vec4 accent_color : source_color;
uniform vec4 state_color : source_color;
uniform float activity;
uniform float morph;
uniform float event_flash;
uniform float clock;
uniform float scale_px;
uniform vec2 viewport_size;
uniform vec2 origin;
uniform float lens;
uniform float dive;
uniform float planet;
uniform float nebula;
uniform float camera_scale;
uniform float celebration;
uniform bool volume;
uniform float flow_time;
uniform vec3 spectrum;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// One star per selected cell. The seed stays fixed as the field drifts.
float stardust(vec2 pixels, float spacing) {
	vec2 grid = pixels / spacing;
	vec2 id = floor(grid);
	float seed = hash21(id);
	vec2 offset = 0.18 + 0.64 * vec2(hash21(id + 3.1), hash21(id + 7.9));
	vec2 d = (fract(grid) - offset) * spacing;
	float twinkle = 0.6 + 0.4 * sin(seed * 241.0 + clock * (0.5 + seed));
	float r2 = dot(d, d);
	return smoothstep(0.74, 1.0, seed) * twinkle * (exp(-r2 * 0.85) + 0.075 * exp(-r2 * 0.08));
}

// Integrate a thin tilted sheet of dust along the view ray. The visible
// gaps between arms come from their optical depth, not a screen-space blur.
vec3 dust_cloud(vec2 p, float tilt, float rotation) {
	vec3 light = vec3(0.0);
	float transmission = 1.0;
	float c = cos(tilt);
	float s = sin(tilt);
	for (int i=0;i<5;i++) {
		float z = (float(i)-2.0)*0.12;
		vec3 q = vec3(p.x,c*p.y+s*z,c*z-s*p.y);
		float radius = max(length(q.xy),0.008);
		float angle = atan(q.y,q.x+0.0001)-rotation;
		float noise = sin(q.y*13.0+2.7*sin(q.x*6.7+0.23*clock)) + 0.64*cos(q.z*23.0+q.x*16.0);
		float spiral = 3.0*(angle+2.8*log(0.08+radius))+0.85*noise;
		float ridge = 0.5 + 0.5*cos(spiral);
		float sigma = 0.13+0.08*ridge;
		float density = (0.18+0.74*ridge*ridge)*exp(-q.z*q.z/(sigma*sigma)-0.88*radius*radius);
		density *= (1.0-smoothstep(0.92,1.52,radius));
		vec3 color = mix(vec3(1.0,0.45,0.22),vec3(0.55,0.18,0.89),smoothstep(0.12,0.71,radius));
		color = mix(color,vec3(0.12,0.35,0.93),smoothstep(0.59,1.06,radius));
		light += color*transmission*density*0.142;
		transmission *= 1.0-0.46*density;
	}
	return light;
}

void fragment() {
	vec2 pixels = UV * viewport_size - origin;
	vec2 p = pixels / max(scale_px, 1.0);
	float r2 = dot(p, p);
	float radius = sqrt(r2);
	float fade = 1.0 - smoothstep(0.36, 0.5, max(abs(UV.x - 0.5), abs(UV.y - 0.5)));
	float bend = lens*0.089/max(0.043,r2);
	vec2 shifted = pixels*(1.0-bend)*(1.0-0.49*dive);
	float dust = stardust(shifted + vec2(clock * 2.0, 8.0 * sin(clock * 0.25)), 21.0);
	dust += 0.38 * stardust(shifted - vec2(clock * 3.0, 0.0), 13.0);

	// Wisps flow across the negative space on either side of the sculpture.
	float phase = 2.4 * p.x + 0.42 * clock;
	float y = p.y + p.x * (0.23 + 0.18*sin(clock*0.21)) + 0.18 * sin(phase);
	float width = 0.18 + 0.12 * cos(phase + 0.3 * clock);
	float filament = exp(-abs(y) / width) * smoothstep(0.35, 1.2, abs(p.x)) * exp(-0.55 * r2);
	float haze = sin(phase + 12.0*y) + 0.5*cos(23.0*y + clock*0.46 + 1.4*sin(phase));
	float sheen = 0.5 + 0.5 * cos(29.0 * y + haze + 2.0 * sin(phase * 1.2));
	float transition_wave = exp(-26.0*abs(radius-1.29*morph))*sin(PI*morph);
	transition_wave *= smoothstep(-0.33,0.93,cos(3.0*atan(p.y,p.x+0.0001)-clock*0.36));
	float air = exp(-2.8 * r2) * (0.064 + 0.055 * activity + event_flash * 0.08);
	float glow = air + filament * (0.09 + sheen * 0.074) + transition_wave * 0.085;
	vec3 tint = mix(accent_color.rgb, state_color.rgb, smoothstep(-0.85, 0.85, p.x));
	vec3 color = mix(tint,spectrum,0.53);
	color = mix(color,vec3(0.70,0.84,1.0),0.28);
	float d = radius / max(0.1,camera_scale);
	vec3 emission = color * (glow + dust * 0.41);
	if (lens > 0.0) {
		float rim = exp(-85.0*abs(d - 0.278)) + 0.24*exp(-19.0*abs(d - 0.28));
		float tilt = 0.22 + 0.08*sin(clock*0.4);
		float axis = p.x*cos(tilt)-p.y*sin(tilt);
		float jet = exp(-45.0*abs(axis)-1.63*d)*smoothstep(0.29,0.53,d);
		float shadow = smoothstep(0.254,0.302,d);
		float split = exp(-173.0*abs(d-0.306))*0.089;
		emission += vec3(0.98,0.46,0.15)*lens*shadow*split;
		emission *= mix(1.0,smoothstep(0.24,0.32,d),lens);
		emission += lens*(vec3(1.0,0.43,0.15)*rim*0.64 + vec3(0.53,0.7,1.0)*jet*0.31);
	}
	if (planet > 0.0) {
		float distance_to_limb = abs(d-0.817);
		float sunlight = 0.54+0.42*dot(normalize(p+vec2(0.0001)),vec2(0.56,-0.81));
		float limb = exp(-distance_to_limb*94.0)+0.29*exp(-distance_to_limb*19.0);
		float water = smoothstep(0.0,0.81,d)*(1.0-smoothstep(0.81,0.82,d));
		emission += planet * (vec3(0.17,0.64,1.0)*sunlight*limb*0.69+vec3(0.0,0.06,0.15)*water);
	}
	if (nebula > 0.0) {
		if (volume && d<1.69) {
			vec2 xy = vec2(0.8916*p.x-0.4529*p.y, -0.4529*p.x-0.8916*p.y);
			emission += nebula*dust_cloud(xy/max(camera_scale,0.1),0.71+0.24*sin(clock*0.37),0.16*flow_time);
		}
		float a = atan(p.y,p.x + 0.0001);
		float fog = 0.5 + 0.5*cos(3.0*a - 7.0*log(0.12+d) + clock*0.58 + sin(p.x*11.0));
		emission += nebula * vec3(0.48,0.19,0.67)*exp(-d*d*2.4)*(0.056+fog*0.14);
	}
	if (dive > 0.0) {
		float beam = exp(-abs(p.y)*44.0)*exp(-radius*2.7);
		float pulse = 4.0*dive*(1.0-dive);
		float core = exp(-radius*7.6)+0.41*beam;
		core += pulse*(0.13*exp(-abs(radius-0.39)*26.0)+0.38*exp(-radius*3.1));
		emission += vec3(0.43,0.82,1.0)*dive*core*0.94;
	}
	float burst = exp(-d*5.0) + exp(-abs(p.y)*74.0 - 1.6*d)*0.66;
	emission += celebration * vec3(1.0,0.66,0.26)*burst;
	COLOR = vec4(emission,COLOR.a*fade);
}
