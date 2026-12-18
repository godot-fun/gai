shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform vec4 source_shadow : source_color;
uniform vec4 source_mid : source_color;
uniform vec4 source_highlight : source_color;
uniform vec4 target_shadow : source_color;
uniform vec4 target_mid : source_color;
uniform vec4 target_highlight : source_color;
uniform float lens_focus;
uniform float dive;
uniform vec3 dive_focus;
uniform vec3 pointer;
uniform vec2 pointer_velocity;
uniform float release;
uniform float celebration;
uniform float stop_fade;
uniform float layer_count;
uniform float camera_scale;
uniform float link_energy;
uniform float scan;
uniform bool dark;
uniform float scale_px;
uniform float flash;
uniform float warmth;
uniform float handover;
uniform vec2 handoff_point;

varying vec4 sparkle;
varying float flare;
varying float focus;
varying float star;

#include "res://agent/views/visuals/particle_assembly_art/AssemblyPath.gdshaderinc"
#include "res://agent/views/visuals/particle_assembly_art/AssemblyOptics.gdshaderinc"
uniform sampler2D dynamics : filter_nearest, repeat_disable;
uniform bool simulated;
uniform bool depth_pass;
uniform bool depth_active;
uniform sampler2D depth_map : filter_linear, repeat_disable;
uniform vec4 map_rect;
varying float proximity;

void vertex() {
	int layer = INSTANCE_ID / point_count;
	int id = INSTANCE_ID % point_count;
	vec3 va;
	vec3 vb;
	ivec4 map = ivec4(texelFetch(correspondence,ivec2(id,0),0));
	vec4 a = sample_path(source_points, map.x, source_motion, va);
	vec4 b = sample_path(target_points, map.y, target_motion, vb);
	vec3 seed = random3(float(INSTANCE_ID) + 1.0);
	vec3 start = source_rotation * a.xyz;
	vec3 end = target_rotation * b.xyz;
	float t = assembly_time(random3(float(id)+1.0), start, end);
	float flight = 4.0 * t * (1.0 - t);
	vec2 tangent = mix(source_rotation * va, target_rotation * vb, t).xy;
	float silk = smoothstep(0.002,0.016,length(tangent));
	vec3 pos = trajectory(start,end,t,seed);
	float optical = mix(float(source_motion==PROJECTION), float(target_motion==PROJECTION), t);
	float locked = smoothstep(0.0, 1.0, optical);
	vec3 rigid = pos;
	float first_ink = 0.0;
	float second_ink = 0.0;
	if (source_motion == PROJECTION && t < 1.0) {
		rigid += (1.0-t) * optical_sample(source_points, map.x, layer, source_rotation, seed, source_view, a, first_ink);
	}
	if (target_motion == PROJECTION && t > 0.0) {
		rigid += t * optical_sample(target_points, map.y, layer, target_rotation, seed, target_view, b, second_ink);
	}
	vec2 velocity = (trajectory(start,end,t+0.004,seed).xy - pos.xy) * 250.0;
	vec2 spark_state = vec2(0.0,fract(flow_time*0.23+seed.x));
	if (simulated) {
		vec2 xy = decode_pair(texelFetch(dynamics,ivec2(id,0),0),3.0);
		vec2 speed = decode_pair(texelFetch(dynamics,ivec2(id,1),0),12.0);
		float z = decode_pair(texelFetch(dynamics,ivec2(id,2),0),3.0).x;
		spark_state = decode_pair(texelFetch(dynamics,ivec2(id,3),0),1.5);
		pos.xyz = vec3(xy,z);
		velocity = speed*0.44;
	}
	float phase = seed.z * TAU + flow_time * (0.42 + seed.x);
	float scatter = seed.x * seed.x;
	scatter *= scatter;
	float spread = 0.002 + scatter * mix(0.042, 0.014, silk) + pow(seed.x, 22.0)*0.16;
	float precision_line = mix(float(source_motion==BRAIN || source_motion==CITY || source_motion==CRYSTAL || source_motion==KLEIN),
		float(target_motion==BRAIN || target_motion==CITY || target_motion==CRYSTAL || target_motion==KLEIN),t);
	spread *= 1.0-0.87*precision_line;
	float plumes = mix(float(source_motion==PHOENIX && map.x%1500<1299),
		float(target_motion==PHOENIX && map.y%1500<1299),t);
	precision_line = max(precision_line, 0.62*plumes);
	spread *= 1.0-0.68*plumes;
	float planet = mix(float(source_motion==GLOBE),float(target_motion==GLOBE),t);
	float gain = mix(1.0,0.081+0.97*smoothstep(-0.2,0.25,pos.z),planet);
	spread *= 1.0-0.81*planet;
	float size_mul = 1.0;
	float drift = 0.004;
	// Repeated layers share the silhouette, with independent fine dust,
	// longer satellite excursions, traveling sparks and near-camera bokeh.
	star = 0.0;
	if (layer > 0) {
		float family = mod(float(layer-1),3.0);
		gain = 0.54 / sqrt(max(1.0,layer_count-1.0));
		size_mul = 0.55 + 0.23 * seed.y;
		if (family == 0.0) {
			spread = 0.008 + 0.051 * scatter;
			drift = 0.024;
			pos.xy += tangent * (seed.z-0.5);
		} else if (family == 1.0) {
			float wander = 0.5 + 0.5*sin(phase*0.74);
			drift = 0.045 + 0.18 * scatter * wander;
			spread = 0.044 + 0.43*scatter*wander;
			pos.z += 0.48*sin(phase)*seed.x;
			gain *= 0.69;
			if (layer == 2 && id < 32) {
				star = 1.0;
				pos.xyz = vec3(1.52*cos(phase*0.32),1.13*sin(phase*0.43),1.06);
				size_mul = 2.9 + 2.0 * seed.y;
				gain = 0.11;
			}
		} else {
			float spark = smoothstep(0.82,1.0,sin(pos.y*9.0+pos.x*4.0-flow_time*3.0));
			gain *= 0.4 + 1.85*spark;
			spread = 0.016 + 0.055*seed.y;
			pos.xy += tangent * sin(phase);
		}
	}
	if (layer > 0) {
		// A coherent inner web, a thin shell and a population of windblown dust.
		float age = fract(seed.x+spark_state.y);
		float life = smoothstep(0.0,0.18,age)*(1.0-smoothstep(0.69,1.0,age));
		if (layer%3==1) {
			pos.z += (seed.x-0.5)*0.085;
			pos.xy += tangent*(seed.y-0.5)*0.84;
			spread *= 1.0-0.74*precision_line;
			drift *= 1.0-0.77*precision_line;
			gain *= 0.71+0.40*life;
		} else if (layer%3==2) {
			gain *= (0.21+0.95*life)*(1.0-0.62*precision_line);
		} else {
			float filament = sin(pos.x*5.0+pos.y*4.1+flow_time);
			pos.xyz *= 0.971-0.076*seed.z*(0.5+0.5*filament);
			gain *= (0.52+0.75*life)*(1.0-0.47*precision_line);
		}
	}
	if (layer>0) {
		spread *= 1.0-0.71*planet;
		drift *= 1.0-0.82*planet;
	}
	if (optical > 0.0) {
		float sublayer = layer < 4 ? 0.90 : 0.21;
		float power = (layer == 0 ? 1.0 : sublayer) / sqrt(min(4.0, layer_count));
		gain = mix(gain, power, locked);
		float density = layer_count < 2.0 ? 1.31 : (layer_count < 4.0 ? 1.10 : 1.0);
		size_mul = mix(size_mul, density * ((layer < 4 ? 0.71 : 0.49) + 0.13 * seed.x), locked);
		star *= 1.0 - locked;
	}
	float turbulence = linked_strands() ? 0.12 : 1.0;
	vec2 eddy = curl_field(pos.xy,flow_time);
	pos.xy += eddy*(drift + flight*0.032*turbulence);
	pos.xy += vec2(cos(phase),sin(phase)) * (spread + flight*0.015*turbulence);
	float explosion = celebration * smoothstep(0.4,1.0,seed.x);
	pos.xy += turn(vec2(explosion*0.68,0.0),seed.z*TAU);
	pos.xy *= 1.0 + 0.012*sin(clock*1.6) + 0.018*flash;
	pos.xy += release*vec2(0.23*eddy.x, 0.16 + 0.55*seed.z + 0.16*eddy.y);
	gain *= 1.0 - smoothstep(seed.x*0.38, 1.0, release);
	gain *= 1.0 - stop_fade;
	vec2 local_pointer = pos.xy - pointer.xy;
	float distance2 = dot(local_pointer,local_pointer);
	float magnet = pointer.z * exp(-distance2*12.0);
	float hover = pointer.z * exp(-distance2*6.0)*(1.0-length(pointer_velocity));
	pos.xy += hover * local_pointer * (0.07*sin(clock*2.0 + seed.z*TAU) - 0.20);
	if (layer > 0 && seed.z > 0.9) {
		pos.xy += (turn(local_pointer,flow_time)-local_pointer)*hover*0.56;
	}
	pos.xy += magnet * (local_pointer*0.39 + vec2(-local_pointer.y,local_pointer.x)*0.26 + 0.036*pointer_velocity);
	// The particles nearest the focal point become an internal, precessing
	// spiral. Distant matter goes past the camera before its light fades.
	float interior = 0.0;
	if (dive>0.0) {
		float distance_to_hub = length(pos.xyz-dive_focus);
		float travel = smoothstep(0.35+0.29*seed.z,1.0,dive);
		float r = 0.018+0.243*seed.x;
		float a = TAU*float(id%4)*0.25 - 3.1*log(0.02+r) + flow_time*0.61 + 0.69*(seed.z-0.5);
		vec3 orbit = vec3(r*cos(a),r*sin(a),0.045*(seed.y-0.5));
		orbit.yz = turn(orbit.yz,0.93+0.089*sin(clock*1.31));
		orbit.xy = turn(orbit.xy,0.48+0.15*sin(clock*0.71));
		interior = smoothstep(0.21,0.76,dive)*(1.0-smoothstep(0.27,0.93,distance_to_hub));
		interior = mix(interior,1.0,travel);
		float retract = smoothstep(0.0,0.48,interior);
		gain *= mix(1.0,0.86,interior) * (1.0-0.38*4.0*travel*(1.0-travel));
		pos = mix(pos,dive_focus+orbit,interior);
		tangent = mix(tangent,vec2(-orbit.y,orbit.x)*0.083,retract);
		silk *= 1.0-retract;
	}
	// Keep the geometry rigid under the cursor. Hover energy still illuminates it.
	pos = mix(pos, rigid, locked);
	float depth = clamp(0.5 + 0.74 * pos.z,0.0,1.0);
	float station = mix(source_view.y, target_view.y, t);
	float turning = abs(sin(PI * station));
	depth = mix(depth, 0.5 + (depth - 0.5) * (0.23 + 0.71 * turning), locked);
	focus = smoothstep(0.32,1.35,abs(pos.z - lens_focus));
	focus *= 1.0 - 0.84 * locked;
	vec2 screen = pos.xy * vec2(1.0,-1.0) * scale_px * camera_scale / max(0.60,1.0 - pos.z*0.16*(1.0-locked));
	vec2 direction = (velocity*flight + tangent)*vec2(1.0,-1.0);
	vec2 axis = normalize(direction + vec2(0.00001,0.0));
	float stretch = min(5.0, length(velocity)*flight*1.9);
	float wave = 0.5 + 0.5 * cos(pos.x * 4.0 - pos.y * 3.0 + pos.z * 2.0 - flow_time * 2.35);
	float pulse = wave * wave * wave * wave;
	float weight = mix(mix(a.w, b.w, t),0.86,interior);
	float twinkle = 0.5 + 0.5 * sin(clock * 2.4 + seed.z * 85.0);
	flare = layer == 0 ? smoothstep(0.987, 1.0, seed.y) * twinkle : 0.0;
	float size_ratio = scale_px * camera_scale / (210.0*(1.0 + dive*dive*3.1));
	float radius = clamp(pow(size_ratio,0.66), 0.53, 2.30);
	radius *= (0.68 + 0.64 * seed.z + 0.38 * depth + 0.36 * pulse + 0.86 * flare);
	radius *= size_mul*(1.0+0.70*focus);
	vec2 local = (UV - 0.5) * 12.0 * radius;
	float thread = silk * (1.0 - flight*turbulence) * (1.0 - smoothstep(0.48, 0.74, seed.x*(1.0-0.71*precision_line)));
	local.x *= 1.0 + stretch + (layer == 0 ? 2.45+1.13*precision_line : 0.45) * thread;
	local.y *= 1.0 - 0.44 * thread;
	if (handover > 0.0) {
		float u = smoothstep(0.23*seed.z,1.0,handover);
		float arc = 4.0*u*(1.0-u);
		screen = mix(screen,handoff_point,u) + turn(vec2(scale_px*(0.11+0.38*seed.x)*arc,0.0),seed.y*TAU+u*3.4);
		gain *= 1.0-smoothstep(0.13,0.91,u);
	}
	VERTEX = screen + axis * local.x + vec2(-axis.y, axis.x) * local.y;

	float hue = smoothstep(-0.74, 0.74, pos.x * 0.64 + pos.y * 0.8 + pos.z * 0.45);
	vec3 shadow = mix(source_shadow.rgb, target_shadow.rgb, t);
	vec3 mid = mix(source_mid.rgb, target_mid.rgb, t);
	vec3 highlight = mix(source_highlight.rgb, target_highlight.rgb, t);
	vec3 tint = mix(shadow, mid, smoothstep(0.0, 0.64, hue));
	tint = mix(tint, highlight, smoothstep(0.52, 1.0, hue) * 0.92);
	gain *= clamp(size_ratio,0.24,1.0);
	float beam = scan * exp(-36.0 * abs(pos.x - 2.5*(fract(flow_time*0.52)-0.5)));
	float heat = spark_state.x*0.39 + pulse*energy*0.32 + magnet*0.38 + beam*0.65 + link_energy*0.28;
	tint = mix(tint,vec3(1.0,0.77,0.35),celebration*0.84);
	if (dark) {
		tint = mix(pigment(tint,source_motion,map.x,a.xyz),pigment(tint,target_motion,map.y,b.xyz),t);
		vec3 galaxy = mix(vec3(0.19,0.42,1.0),vec3(1.0,0.41,0.67),smoothstep(0.09,0.26,length(pos-dive_focus)));
		tint = mix(tint,galaxy,interior);
		vec3 spectrum = warmth>0.0 ? vec3(1.0,0.56,0.24) : vec3(0.21,0.72,1.0);
		tint = mix(tint,spectrum,abs(warmth)*(0.32+0.34*pulse));
		tint = mix(tint,vec3(0.91,0.98,1.0),clamp(heat,0.0,0.75));
	}
	float cue = 0.0;
	if (optical > 0.0) {
		vec3 base = tint;
		if (source_motion == PROJECTION && t < 1.0) {
			tint = mix(tint, optical_color(source_view, pos, first_ink, base, pulse), 1.0-t);
			cue += (1.0 - t) * reading_light(source_view, pos.xy, first_ink);
		}
		if (target_motion == PROJECTION && t > 0.0) {
			tint = mix(tint, optical_color(target_view, pos, second_ink, base, pulse), t);
			cue += t * reading_light(target_view, pos.xy, second_ink);
		}
	}
	float light = (0.24 + 0.58 * depth + 0.22 * pulse + flare + flash * 0.3) * weight;
	light *= (1.0 - scatter * 0.59) * (0.55 + 0.45 * twinkle + energy * 0.18);
	light *= gain*(1.0+heat*0.65)/(1.0+1.6*focus);
	if (optical > 0.0) {
		// A moving caustic shows the hidden sheets passing through the focus plane.
		float caustic = exp(-31.0 * abs(pos.z - 0.47 * cos(PI * station)));
		float accent = mix(first_ink, second_ink, t);
		float shimmer = pow(0.5 + 0.5*sin(pos.y*6.0 + pos.x*3.2 + pos.z*2.1 - clock*2.36), 10.0);
		float shine = 1.56 + turning * (0.78 + caustic * 1.65) + shimmer * (0.54 + 0.62 * accent);
		shine *= 1.0 + 0.23 * accent + 1.27 * cue;
		if (dark) {
			tint = mix(tint, vec3(1.0, 0.94, 0.75), 0.37 * cue);
		}
		shine *= 1.0 + 0.53 * (1.0 - smoothstep(0.18, 0.83, size_ratio));
		light *= mix(1.0, shine * (dark ? 1.0 : 1.39), locked);
	}
	if (flight_id == 8) {
		light *= 1.0-0.79*smoothstep(0.26,0.42,t)*(1.0-smoothstep(0.46,0.58,t));
	}
	proximity = depth;
	if (depth_active) {
		float density = textureLod(depth_map,(screen+map_rect.xy)/map_rect.zw,0.0).a;
		light *= 1.0 - 0.72*density*(1.0-depth);
	}
	sparkle = vec4(tint, light * COLOR.a / sqrt(1.0 + stretch));
}

void fragment() {
	vec2 p = (UV - 0.5) * 12.0;
	float r2 = dot(p, p);
	float core = exp(-r2 * mix(1.56,0.78,focus));
	core = mix(core, 0.34*(1.0 - smoothstep(0.8,2.9,r2)),star);
	float halo = 0.135 * exp(-r2 * 0.18) + 0.026 * exp(-r2 * 0.065);
	float rays = flare * exp(-min(abs(p.x), abs(p.y)) * 5.0 - r2 * 0.085);
	rays += flare*flare*0.55*exp(-abs(abs(p.x)*0.65-abs(p.y))*4.0-r2*0.16);
	vec3 center = mix(sparkle.rgb, vec3(1.0), 0.26 + 0.65 * flare);
	if (dark) {
		vec3 diffraction = mix(vec3(1.0,0.76,0.52),vec3(0.56,0.82,1.0),smoothstep(-2.5,2.5,p.x));
		vec3 light = (center*core + rays*diffraction + sparkle.rgb*halo) * sparkle.a;
		// A little coverage limits additive blowout on dense crossings.
		float opacity = depth_pass ? 0.88*proximity : 0.46;
		COLOR = vec4(light, min(0.88,opacity*(core+rays+halo)*sparkle.a));
	} else {
		float ink = clamp((core + rays + halo * 0.65) * sparkle.a * 1.45, 0.0, 1.0);
		COLOR = vec4(sparkle.rgb * ink, ink);
	}
}
