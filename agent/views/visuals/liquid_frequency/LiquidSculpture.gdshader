shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_always, shadows_disabled;

// Raymarched liquid chrome, rendered inside a bounding sphere so the fragment shader can trace the
// analytic entry and exit of the field. The SDF, the studio environment and the mode blending all
// live in the two includes below; this pass only marches, shades and anti-aliases the silhouette.
//

#include "res://agent/views/visuals/liquid_frequency/LiquidStudioEnv.gdshaderinc"
#include "res://agent/views/visuals/liquid_frequency/LiquidSdf.gdshaderinc"

uniform float u_bound = 2.5;
// One screen pixel in world units at unit distance, for the silhouette anti-aliasing.
uniform float u_pixel = 0.001;
uniform float u_mode_bounce : hint_range(0.0, 1.0) = 1.0;
// Raymarch step budget; a uniform with a constant loop bound keeps one compiled shader per tier.
uniform int u_steps = 96;
uniform vec3 u_wake;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 trace_normal(vec3 p, float e) {
	const vec2 k = vec2(1.0, -1.0);
	return normalize(
		k.xyy * liquid_map(p + k.xyy * e) +
		k.yyx * liquid_map(p + k.yyx * e) +
		k.yxy * liquid_map(p + k.yxy * e) +
		k.xxx * liquid_map(p + k.xxx * e));
}

// A pair of waves advected by a continuous shear. Differentiate the shear
// as well as the phase so the reflected stripe bends around the swell.
vec3 fine_slope(vec3 p, vec3 bend, vec2 travel) {
	vec3 phase = p.yzx * vec3(2.6, 2.2, 2.9) + bend;
	vec3 q = p + 0.23 * sin(phase);
	vec3 k1 = vec3(3.2, 11.0, -5.8);
	vec3 k2 = vec3(-5.2, 17.4, 9.0);
	float f1 = dot(k1, q) - travel.x;
	float f2 = dot(k2, q) + travel.y;
	vec3 g = 0.00084 * k1 * cos(f1) + 0.00034 * k2 * sin(f2);
	g += (g * 0.23 * vec3(2.6, 2.2, 2.9) * cos(phase)).zxy;
	return g;
}

// The fine ripples travel with the same material as the broad swell.
// Pull their slope back through normalization and the transposed
// derivative of mercury_backtrace so compressed highlights tighten.
vec3 mercury_slope(vec3 n, float r, vec3 inlet, mat3 compression) {
	vec3 trace = mercury_backtrace(n, u_body_strain * n) - inlet;
	float inv_len = inversesqrt(max(dot(trace, trace), 1e-8));
	vec3 axis = trace * inv_len;
	vec3 s = u_mercury_swell;
	vec3 bend = vec3(s.x + s.z, s.y - s.x, s.z - s.y);
	vec2 travel = vec2(s.x - s.y + s.z + u_mercury_shape.x, 2.0 * (s.x - s.y) + s.z);
	vec3 g = fine_slope(axis, bend, travel);
	g = (g - axis * dot(g, axis)) * inv_len;
	g += compression * g - 1.55 * (u_body_strain * g) - u_body_shear * cross(n, g) - cross(g, u_body_shear * n);
	return (g - n * dot(n, g)) / max(r, 0.4);
}

vec3 surface_current(vec3 p, vec3 n, float pixel) {
	float t = u_current;
	vec3 g = fine_slope(p, vec3(0.78, -0.92, 0.61) * t, vec2(2.1, 2.5) * t);
	float gain = (0.85 + u_mid * 0.48 + u_treble * 0.68 + u_charge) * (1.0 - smoothstep(0.02, 0.08, pixel));
	g *= gain;

	// The release and the impact leave different wave packets behind.
	// Their origins stay on the metal rather than following the flying bead.
	if (u_mode_w.y > 0.002) {
		vec3 radial = p - u_mercury_offset;
		float r = length(radial);
		vec3 direction = radial / max(r, 1e-4);
		vec3 inlet;
		mat3 compression;
		float surface = mercury_surface(direction, inlet, compression);
		float bath = 1.0 - smoothstep(0.05, 0.23, r - surface);
		g = mix(g, mercury_slope(direction, r, inlet, compression) * gain, bath * u_mode_w.y);
		for (int i = 0; i < 6; i++) {
			if (i >= u_drop_count) {
				break;
			}
			vec4 front = u_wavefronts[i];
			if (front.z <= 0.0) {
				continue;
			}
			// The finer capillary tail follows the geometric crest. Its
			// slope vanishes at the lip and fades as the packet widens.
			vec3 delta = direction - u_ripples[i].xyz;
			float dist = sqrt(dot(delta, delta) + 0.001);
			float s = (dist - front.x) * front.y;
			float wave = sin(6.7 * s - 0.42 * s * s) * lf_gauss(s + 0.48, 1.12);
			float slope = 0.45 * front.y * front.z * front.w;
			g -= delta / dist * (wave * slope * u_mode_w.y * bath);
		}
	}

	// Each impact leaves a leading crest and a narrower dispersive tail.
	for (int i = 0; i < 4; i++) {
		vec2 wave = u_waves[i];
		if (wave.y > 0.001 && wave.x < 1.4) {
			vec3 from = p - u_sources[i];
			float radius = length(from);
			float d = radius - 1.95 * wave.x;
			float envelope = lf_gauss(d + 0.09, 0.24 + wave.x * 0.085);
			float ripple = sin(22.0 * d - 4.4 * d * d) * envelope;
			float amplitude = wave.y * exp(-wave.x * 1.85) * smoothstep(0.0, 0.09, wave.x);
			g += from / max(radius, 0.01) * (ripple * 0.105 * amplitude);
		}
	}
	// Surface tension leaves two short ripples behind a moving pointer.
	if (u_mouse_str > 0.001) {
		vec3 path = u_wake - u_mouse_obj;
		float reach = dot(path, path);
		vec3 offset = p - u_mouse_obj;
		float progress = clamp(dot(offset, path) / max(0.001, reach), 0.0, 1.0);
		vec3 delta = offset - path * progress;
		float dist = length(delta);
		float ripple = sin(32.0 * dist - 3.2 * progress) * exp(-8.0 * dist * dist);
		g -= delta / max(dist, 0.01) * ripple * smoothstep(0.0, 0.08, reach) * u_mouse_str * 0.062;
	}
	vec3 slope = transpose(u_rot) * g;
	return normalize(n - (slope - n * dot(slope, n)));
}

// Centered differences keep opposing directions balanced on the narrow ribbons.
vec3 surface_gradient(vec3 p, float e, float value, out float curvature) {
	vec2 o = vec2(e, 0.0);
	vec3 a = vec3(liquid_map(p + o.xyy), liquid_map(p + o.yxy), liquid_map(p + o.yyx));
	vec3 b = vec3(liquid_map(p - o.xyy), liquid_map(p - o.yxy), liquid_map(p - o.yyx));
	vec3 grad = (a - b) * (0.5 / e);
	// The same six samples estimate curvature without hardware derivatives
	// jumping across a gap or an adjacent fold at the silhouette.
	vec3 change = (a - value) + (b - value);
	float inv = 1.0 / (e * e * max(0.22, length(grad)));
	// Light cards converge in the concave neck. Filter that footprint
	// more widely while keeping the convex lip and the free bead sharp.
	float bend = max(0.0, -dot(change, vec3(1.0))) * inv;
	curvature = length(change) * inv;
	curvature += bend * 1.8 * u_mode_w.y;
	return grad;
}

float trace_ao(vec3 p, vec3 n, float slope) {
	// The mapped field has a conservative step scale. Normalize it at
	// the hit so that an isolated mercury sphere does not shadow itself.
	float occ = 0.0;
	for (int i = 0; i < 4; i++) {
		float h = (0.025 + 0.042 * float(i * i)) * u_scale;
		occ += max(0.0, 1.0 - liquid_map(p + n * h) / (h * slope)) / (1.0 + float(i) * 0.25);
	}
	return exp(-0.72 * occ);
}

vec3 reflected_metal(vec3 p, vec3 n, vec3 rd, float pixel, float rough, vec3 studio, float ao) {
	// A cone over the reflected pixel footprint replaces a binary hit test.
	// Offset along the geometric normal to avoid a false reflection at grazing angles.
	vec3 ray = reflect(rd, n);
	float bias = max(0.0028 * u_scale, pixel * 0.68);
	vec3 start = p + n * bias;
	float travel = bias * 1.8;
	float near_t = travel;
	float nearest = 1.0;
	// In the narrowing gap, adjacent reflected rays can stop on different
	// sides of a step. Use the conservative mercury field to take longer
	// strides in open space and spend the saved steps on contact.
	float mercury = smoothstep(0.5, 1.0, u_mode_w.y);
	float stride = mix(1.18, 1.45, mercury);
	float tolerance = bias * mix(0.14, 0.005, mercury);
	float spread = min(0.16, 0.007 + rough * 1.22);
	for (int i = 0; i < 28; i++) {
		float d = liquid_map(start + ray * travel);
		float cone = bias * 0.48 + spread * travel;
		float closeness = d / cone;
		if (closeness < nearest) {
			nearest = closeness;
			near_t = travel;
		}
		if (d < tolerance) {
			break;
		}
		travel += max(d * stride, mix(cone * 0.42, bias * 0.01, mercury));
		if (travel > 2.8 * u_scale) {
			break;
		}
	}
	if (nearest >= 1.0) {
		return studio;
	}
	vec3 hit = start + ray * near_t;
	float blur = min(0.5, 0.035 + spread * (1.42 + 3.65 * near_t / u_scale));
	vec3 n2 = trace_normal(hit, min(0.016 * u_scale, bias + 0.005 * near_t));
	// The reflected footprint spreads at grazing incidence.
	float grazing = 1.0 - smoothstep(0.02, 0.38, abs(dot(n2, ray)));
	blur = min(0.5, blur + 0.026 * grazing * mercury);
	vec3 reflected = lf_chrome(n2, ray, blur, 0.77) * lf_chrome_f(n, rd);
	float amount = 1.0 - smoothstep(0.04, 1.0, nearest);
	// When the footprint exceeds the width of a ribbon the reflected
	// ray only samples part of it. Keep the surrounding studio visible.
	amount *= 1.0 - 0.76 * smoothstep(0.03, 0.18, spread * near_t / u_scale);
	return mix(studio, reflected * (0.42 + 0.58 * ao), amount * 0.94);
}

void fragment() {
	vec3 ro = CAMERA_POSITION_WORLD;
	vec3 rd = normalize(v_world - ro);
	float b = dot(ro, rd);
	float c = dot(ro, ro) - u_bound * u_bound;
	float h = b * b - c;
	if (h < 0.0) {
		discard;
	}
	h = sqrt(h);
	float t = max(-b - h, 0.0);
	float t_end = -b + h;

	float best = 1e9; // angular clearance at the nearest silhouette
	float t_best = t;
	float last_distance = 0.0;
	bool hit = false;
	for (int i = 0; i < 128; i++) {
		if (i >= u_steps) {
			break;
		}
		float d = liquid_map(ro + rd * t);
		if (d < u_pixel * 0.23 * t) {
			// Refine before differentiating the field. The last two samples
			// give the slope along the ray, without another trace.
			if (last_distance > d) {
				t += clamp(d * last_distance / max(last_distance - d, 1e-6), -u_pixel * t, u_pixel * t * 1.5);
			}
			hit = true;
			break;
		}
		float ratio = d / t;
		if (ratio < best) {
			best = ratio;
			t_best = t;
		}
		last_distance = d;
		t += d;
		if (t > t_end) {
			break;
		}
	}
	float alpha = 1.0;
	if (!hit) {
		alpha = 1.0 - smoothstep(u_pixel * 0.23, u_pixel * 0.95, best);
		if (alpha < 0.004) {
			discard;
		}
		t = t_best;
	}

	float pixel = max(u_pixel * t, 0.00001);
	vec3 p = ro + rd * t;
	float e = clamp(pixel * 0.74, mix(0.0014, 0.0024, u_mode_w.y) * u_scale, 0.007 * u_scale);
	float value = liquid_map(p);
	float curvature;
	vec3 grad = surface_gradient(p, e, value, curvature);
	float slope = clamp(length(grad), 0.22, 1.05);
	vec3 normal = normalize(grad + vec3(1e-7));
	vec3 po = (u_rot * p) / u_scale;
	vec3 n = surface_current(po, normal, pixel / u_scale);
	float NoV = clamp(dot(n, -rd), 0.0, 1.0);
	float aperture = pixel * curvature / max(NoV, 0.19);
	float rough = 0.012 + min(0.20, aperture * 0.64);
	float occ = trace_ao(p, normal, slope);
	vec3 col = lf_chrome(n, rd, rough, 0.22 + 0.78 * occ);

	if (u_mode_bounce > 0.5) {
		col = reflected_metal(p, n, rd, pixel, rough, col, occ);
	}

	// inner energy veins: charge before the burst, always alive in the singularity
	float vt = u_time * 0.6;
	float v = abs(sin(po.x * 5.0 + sin(po.y * 4.0 + vt)) * sin(po.y * 6.0 + sin(po.z * 5.0 - vt)) * sin(po.z * 5.5 + sin(po.x * 4.5 + vt * 1.3)));
	float veins = 1.0 - smoothstep(0.0, 0.025, v);
	float glow = u_charge + u_mode_w.w * (0.2 + u_energy * 0.6 + u_kick * 0.5) + u_heat * 0.3;
	vec3 e_col = mix(vec3(0.04, 0.44, 1.0), vec3(1.0, 0.41, 0.12), u_heat);
	col += e_col * veins * glow * 1.45;
	// An eclipse with a hot photon ring. Work in the view plane so the aperture
	// stays circular as the camera orbits; the outer surface still reflects the studio.
	if (u_mode_w.w > 0.001) {
		vec3 axis = normalize(ro);
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), axis));
		vec2 plane = vec2(dot(p, right), dot(p, cross(axis, right)));
		float radius = length(plane) / (u_scale * (1.0 - 0.7 * u_collapse));
		float a = atan(plane.y, plane.x);
		float phase = 3.0 * a - u_flow * 3.0 + 27.0 * radius;
		float arc = 0.5 + 0.5 * sin(phase);
		float edge = radius - (0.405 + 0.025 * u_bass + 0.045 * u_kick);
		float blur = pixel / max(0.01, u_scale * (1.0 - 0.7 * u_collapse));
		float photon = lf_strip(edge, 0.015, blur) + 0.32 * lf_strip(edge + 0.046, 0.006, blur);
		// Thin streams peel away from the same circular aperture. Integer
		// harmonics make each stream periodic across the seam in atan.
		float curl = 0.015 * sin(phase + 2.0 * a) + 0.008 * sin(9.0 * a + u_current * 2.1);
		float thread = lf_strip(edge - 0.033 + curl, 0.004, blur);
		thread += 0.40 * lf_strip(edge + 0.078 + curl * 0.35, 0.003, blur);
		vec3 plasma = mix(vec3(0.025, 0.35, 1.0), vec3(1.0, 0.45, 0.14), pow(arc, 4.0));
		vec3 eclipse = col * smoothstep(-0.025, 0.14, edge) * 0.60;
		eclipse += plasma * (photon * 3.1 + lf_gauss(edge, 0.095) * (0.19 + arc * 0.39)) * (1.0 + u_energy + u_kick);
		eclipse += mix(plasma, vec3(0.68, 0.89, 1.0), 0.51) * thread * (0.25 + 0.94 * arc);
		eclipse += vec3(0.004, 0.009, 0.03) + e_col * u_charge * 0.65;
		col = mix(col, eclipse, u_mode_w.w);
	}
	col += vec3(1.0, 0.93, 0.86) * (u_heat * 1.2 + u_charge * 0.5) * pow(1.0 - NoV, 3.0);

	// The Compatibility renderer writes unshaded ALBEDO straight into an LDR target, so the linear
	// value is gamma encoded here and decoded again by the grading pass.
	ALBEDO = pow(clamp(col / LF_HDR_MAX, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
	// The proxy sphere only bounds the march. A particle crossing an opening
	// in the ribbons must see the depth of the metal beyond the opening.
	vec4 clip = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	DEPTH = clip.z / clip.w * 0.5 + 0.5;
#else
	DEPTH = clip.z / clip.w;
#endif
	ALPHA = alpha;
}
