shader_type canvas_item;
render_mode unshaded;
#include "Harmonics.gdshaderinc"
#include "Sculpture.gdshaderinc"
#include "Pen.gdshaderinc"
#include "Particles.gdshaderinc"

uniform float reveal;
uniform float opacity = 1.0;
varying vec2 offset;
varying vec4 ink;
varying float sparkle;
varying float cloud;

// Use the same local basis as the solid, including any camera roll
// applied on subsequent visits to a model.
vec3 point_on_frame(int id, vec3 p) {
	vec3 x = texelFetch(poses,ivec2(0,id),0).xyz;
	vec3 y = texelFetch(poses,ivec2(1,id),0).xyz;
	vec3 z = texelFetch(poses,ivec2(2,id),0).xyz;
	vec3 pos = mat3(x,y,z)*p + texelFetch(poses,ivec2(3,id),0).xyz;
	return stage_view(pos);
}

void vertex() {
	float id = float(INSTANCE_ID) + 1.0;
	vec4 noise = dust_sample(id);
	float a = noise.x;
	float b = noise.y;
	float c = noise.z;
	float d = noise.w;
	float t = dust_phase(noise);
	float depth = sin(t + id);
	vec2 p;
	float visibility = 1.0;
	float warm = step(0.68, c);
	bool galaxy = sculpture.x == GALAXY;
	bool flowing = INSTANCE_ID >= dust_count && !galaxy;
	vec2 wake = vec2(0.0);
	float progress = jet_progress(noise,sculpture.x);
	vec3 point = vec3(0.0);
	if (!galaxy && (flowing || INSTANCE_ID < bound_motes)) {
		point = attachment(first_mote+INSTANCE_ID);
	}
	if (galaxy) {
		float travel = clamp((activity.x-0.266)/0.464,0.0,1.0);
		float spread = 0.5 + 0.5*cos(b*PI);
		float rise = smoothstep(0.21*spread,0.612+0.291*spread,travel);
		float swirl = smoothstep(0.023,0.913,smoothstep(0.01,0.267,parting.w));
		float phase = floor(5.0*a)*TAU/5.0 - spread*4.177 + 0.294*motion + 0.129*sculpture.z;
		phase += 3.61*(1.0-rise)-3.2*swirl*spread + (c-0.5)*(0.31 + 1.9*d*d*d);
		vec3 disc = vec3(polar(phase)*(0.057+0.887*spread)*rise, (d-0.5)*(0.119+0.132*c));
		// The last sphere is the nucleus. Normalize its scale without
		// duplicating the orbit, tilt and release functions on the GPU.
		int hub = int(sculpture.y)-1;
		float core = length(texelFetch(poses,ivec2(0,hub),0).xyz);
		disc = point_on_frame(hub,disc/max(0.001,core));
		p = disc.xy;
		depth = disc.z;
		warm = smoothstep(0.43,0.95,b);
		visibility = rise*(0.35+0.47*c+0.24*depth);
	} else if (flowing) {
		// Put each trail on an actual piece of the sculpture. On a jet
		// the u coordinate is flight time along a ballistic arc.
		float width = 0.011 + 0.024*d*d;
		float plume = sin(progress*PI);
		vec3 q = point;
		if (sculpture.x == SPOOL) {
			// The first rule spans both rims. Its three basis vectors
			// contain the live radius, height and tilt of the hourglass.
			float fall = 2.0*progress-1.0;
			float r = 0.013 + 0.52*pow(abs(fall),2.46);
			if (d > 0.48) {
				float spread = sqrt(progress);
				fall = 0.93 - 0.29*(1.0-spread) - 0.14*c;
				r = spread*0.848;
			}
			vec2 sand = polar(TAU*b+motion*0.72)*r*c;
			q = point_on_frame(0,vec3(sand.x,fall,sand.y));
			width *= 0.31;
			warm = 0.74 + 0.26*c;
		} else if (sculpture.x == FOUNTAIN || sculpture.x == BINARY) {
			bool water = sculpture.x == FOUNTAIN;
			int lane = int(floor(b*(water ? 24.0 : 32.0)));
			if (water) {
				width += 0.081*pow(progress,7.0);
				warm = 0.14*c;
				plume = 0.43+0.57*progress;
			} else {
				float beat = 0.5+0.5*cos(10.7*progress-4.63*motion+float(lane%2));
				plume *= 0.31+0.93*beat*beat;
				width += 0.031*d;
				warm = smoothstep(0.487,0.747,c);
			}
		} else if (sculpture.x == COMET) {
			int jet = 11+int(floor(b*29.0));
			vec2 along = texelFetch(poses,ivec2(0,jet),0).xy;
			wake = normalize(along+vec2(1e-6))*(1.18+3.61*d);
			width += progress*(0.051+0.097*d*d);
			plume = (0.762+0.641*c)*(1.0-smoothstep(0.127,1.0,progress));
			warm = 0.61*pow(b,4.0);
		} else if (sculpture.x == FLAME) {
			wake = vec2(0.21*sin(t),-1.314);
			width += progress*0.097;
			warm = 0.237+0.68*b;
		} else {
			vec3 beam = point;
			q = beam*(0.36+1.07*progress);
			wake = normalize(beam.xy+vec2(1e-6))*(0.76+2.37*d);
			plume *= 1.0-smoothstep(0.86,1.21,length(q.xy));
			warm = 0.234+c*0.43;
		}
		p = q.xy + polar(TAU*d+1.71*t)*width*(c-0.5);
		depth = q.z;
		visibility = smoothstep(0.393,0.653,activity.x)*plume*(0.911+0.48*depth);
	} else if (INSTANCE_ID < bound_motes) {
		depth = point.z;
		p = point.xy + polar(6.28*c + motion*0.82) * (0.011 + 0.085*d*d*d);
		float pen = 1.86*(activity.x - 0.378) - 0.35*d;
		visibility = smoothstep(-0.05, 0.05, pen);
		visibility *= 0.45 + 0.18*depth + 0.23*activity.y + 0.44*bell(9.0*pen);
	} else {
		// Two translucent rings of construction dust in the compass plane.
		float orbit = mix(0.36, 1.43, b) + 0.062*sin(1.1*seconds + 7.0*d);
		p = polar(a*TAU + seconds*(0.021 + 0.053*d)) * orbit;
		visibility = (1.0 - smoothstep(0.97, 1.44, orbit)) * smoothstep(0.1, 0.72, activity.x);
	}
	// At ignition the pens cast suspended sparks from their six tips.
	if (reveal < 1.0) {
		float age = max(0.0, reveal - 0.59*b*b);
		float open = 1.0 - pow(1.0 - age, 2.24);
		float turn = (floor(6.0*a) + 1.46*open)*TAU/6.0;
		vec2 tip = polar(turn + (d - 0.5)*age*0.63)*(0.848*open + age*(c-0.36)*0.64);
		float lift_off = smoothstep(0.04, 0.33, age) * (0.39 + 0.62*b);
		float handoff = smoothstep(0.42, 0.82, reveal);
		p = mix(tip, p, handoff);
		visibility = mix(lift_off, visibility, handoff);
	}
	visibility *= mix(1.0, smoothstep(0.31, 0.44, length(p)), inspection);
	// Each spark lifts from its actual position as the light crosses it.
	float gap = wave_radius/radius - length(p);
	float lift = smoothstep(0.0, 0.87, gap);
	float streak = smoothstep(0.0, 0.48, gap) * (1.0 - smoothstep(0.69, 1.65, gap));
	vec2 ray = normalize(p + vec2(1e-5));
	p += ray * max(gap, 0.0) * (0.26 + 0.79*c);
	p += vec2(-ray.y, ray.x) * (b - 0.5) * 0.25 * lift;
	float flicker = pow(0.5 + 0.5*sin(seconds*(1.45 + c*2.35) + id), 4.0);
	float strength = opacity * (0.28 + 0.72*flicker) * visibility;
	float pin = step(galaxy ? 0.993 : (flowing ? 0.979 : 0.94), d);
	sparkle = pin * (0.3 + 0.7*flicker);
	float px = clamp(radius / 355.0, 0.8, 1.7) * stroke_scale;
	float size = (0.38 + 0.52*d + 0.55*pin + 0.38*activity.w + 0.65*streak) * px;
	cloud = 0.0;
	if (galaxy) {
		if (INSTANCE_ID < 2770) {
			cloud = 1.0;
			pin = 0.0;
			sparkle = 0.0;
			size = radius*(0.016 + 0.037*c + 0.071*pow(b,6.0));
			strength = opacity*visibility*(0.071+0.081*b)*(0.71+0.29*flicker);
		} else {
			size *= 2.46-1.11*a;
			strength *= 1.88;
			sparkle *= 1.56;
		}
	}
	if (flowing) {
		size *= 1.36+0.527*b;
		strength *= 1.27;
		sparkle *= 1.63;
	}
	offset = (UV - 0.5) * (6.0 + 16.0*pin);
	vec2 trail = ray * dot(ray, offset) * (5.0*c + 1.0) * streak;
	trail += wake*dot(wake,offset)/max(1.0,length(wake));
	VERTEX = p * radius + (offset + trail) * size;
	vec3 color = mix(mix(dye, metal, warm), finish_color, lift);
	if (galaxy) {
		vec3 nebula = mix(dye,shadow,0.23+0.74*c);
		color = mix(mix(nebula,pearl(),0.23+0.66*c*(1.0-cloud)),metal,0.76*warm);
	}
	float gleam = strength + (0.36 + 0.32*c)*visibility*streak;
	ink = vec4(mix(color, pearl(), 0.48*flicker), gleam * (1.0 - smoothstep(0.73, 1.0, finish)));
}

void fragment() {
	float r = dot(offset, offset);
	float star = bell(offset.x*1.8)*bell(offset.y*0.29) + bell(offset.y*1.8)*bell(offset.x*0.29);
	float spot = exp2(-r*mix(1.72,1.19,cloud)) + sparkle * (0.39*star + 0.19*exp2(-0.12*r));
	COLOR = vec4(ink.rgb, min(1.0, spot*ink.a));
}
