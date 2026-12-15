shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "Harmonics.gdshaderinc"

// The surface stays in the opaque depth pass. Transparency is applied to its
// resolved image, so the strands keep a clean over/under at every crossing.
uniform float release;
uniform vec4 hand;
uniform vec3 lamp : source_color;
varying vec3 surface;
varying vec3 along;
varying vec3 facing;

void vertex() {
	float t = UV.x * TAU;
	float lane = UV.y * 2.0 - 1.0;
	float width = (0.27 + 0.73*smoothstep(0.275, 0.65, activity.x)) * (1.0 - 0.98*release);
	lane *= width;
	surface = thread_at(t, lane);
	vec3 tangent = thread_at(t + 0.001, lane) - thread_at(t - 0.001, lane);
	vec3 across = thread_at(t, lane + 0.01) - thread_at(t, lane - 0.01);
	along = normalize(tangent);
	facing = normalize(cross(along, across));
	VERTEX = surface * vec3(1.0, -1.0, 1.0);
}

// The subpixel limit is the average coverage of a filament. This prevents
// flicker where the surface turns nearly edge-on.
float filament(float phase, float width) {
	float grad = max(0.0001, length(vec2(dFdx(phase), dFdy(phase))));
	float d = fract(phase + 0.5) - 0.5;
	return mix(bell(d / max(0.082, grad*width)), 0.22, smoothstep(0.17, 0.49, grad));
}

void fragment() {
	float t = UV.x * TAU;
	float s = UV.y * 2.0 - 1.0;
	float k = (form.x - form.y) * t;
	float nib = pen_distance(t, s);
	vec3 n = normalize(facing);
	if (n.z < 0.0) {
		n = -n;
	}
	vec3 reflection = reflect(vec3(0.0, 0.0, -1.0), n);
	float high = smoothstep(-0.39, 0.35, surface.z);
	float diffuse = smoothstep(-0.65, 1.0, dot(n, normalize(vec3(-0.75, -0.5, 0.71))));
	float rim = pow(max(0.0, 1.0 - n.z), 3.2);
	float flute = 0.5 + 0.5*cos(5.21*s + k + 1.1*sin(0.7*motion));
	float phase = 0.5 + 0.5*cos(1.2 + s*4.27 + reflection.y*1.1 - 0.70*n.x);

	// Narrow reflected strip lights, a broad soft box and an anisotropic
	// highlight along the fibres. The gilt edges reflect the same rig.
	float key = bell(1.81 * length(reflection - normalize(vec3(-0.62, -0.34, 1.03))));
	float strip = bell((reflection.x + reflection.z*0.33 - 0.51)*14.0) + 0.48*bell((reflection.y - 0.42)*8.4);
	float edge_light = bell((reflection.y + reflection.x*0.38 + 0.5)*21.0);
	float sky = 0.5 + 0.5*dot(reflection, normalize(vec3(0.44, -0.35, -0.72)));
	float silk = bell(3.4*dot(normalize(along), normalize(vec3(1.0, 0.38, 0.23))));
	float sparkle = smoothstep(0.52, 0.93, flute)*pow(max(0.0, sin(113.0*s + 3.0*k + motion)), 8.0);
	float thread = filament(16.0*s, 0.78);
	float braid = filament(8.0*s, 0.80);
	float cord = filament(4.0*s, 0.93);
	float height = 0.64*high + 0.36*diffuse;
	vec3 snow = vec3(0.93, 0.99, 1.0);
	vec3 tint = mix(shadow, dye, smoothstep(0.16, 0.87, phase + 0.14*(height-0.5)));
	tint = mix(tint, glaze, (0.39 + 0.22*height)*(1.0-flute));
	tint = mix(tint, mix(glaze, accent, 0.64), 0.37*smoothstep(0.18, 0.97, s - reflection.y*0.55));
	vec3 bright = mix(tint, snow, 0.08 + 0.32*diffuse + 0.16*strip);
	vec3 color = tint * (0.105 + 0.28*sky + 0.17*key + 0.46*thread + 0.23*braid);
	color += tint * (0.36*rim + 0.23*silk + 0.12*cord);
	color += bright * (0.044 + 0.44*thread + 0.12*cord + 0.45*strip + 0.48*key + 0.39*edge_light);
	color += mix(glaze, snow, 0.50) * (0.48*rim + 0.12*silk + 0.12*sparkle);
	color *= (0.18 + 0.78*height) * (0.78 + 0.25*flute);
	float margin = 1.0 - abs(s);
	float thick = max(fwidth(s)*0.75, 0.002);
	float edge = 1.0 - smoothstep(0.022 - thick, 0.022 + thick, margin);
	float pair = bell((margin - 0.082) / max(0.007, thick));
	vec3 gold = mix(vec3(0.37, 0.13, 0.04), vec3(1.0, 0.76, 0.31), 0.25 + 0.72*sky + 0.11*flute);
	gold *= 0.43 + 0.95*flute;
	gold += vec3(1.0, 0.90, 0.72) * (0.38*key + 0.52*strip + 0.27*silk + 0.82*edge_light + 0.39*rim);
	float inlay = filament(2.0*s + 0.12*sin(4.0*k - motion), 0.69)*0.24;
	color = mix(color, gold, clamp(edge + pair*0.84 + inlay, 0.0, 1.0));

	// The same moving front as the dial, reflected in the crown of
	// the strip. Individual threads catch the light at different angles.
	if (activity.x > 0.42 && activity.x < 0.78 && finish < 0.32) {
		float distance = contact_at(atan(surface.y, surface.x+1e-6)).x - length(surface.xy);
		float fleck = bell(distance*32.0 + 0.92*sin(k + 5.0*s));
		float glow = bell(distance*7.2);
		float spec = 0.44*thread + 0.39*strip + 0.62*edge + 0.11;
		float light = (0.71*fleck + 0.51*glow)*spec;
		vec3 light_color = mix(mix(dye, snow, 0.42), gold, 0.68*flute);
		color += light_color*light*(1.0 - smoothstep(0.06,0.32,finish));
	}
	if (hand.w > 0.0) {
		float distance_along = dot(surface.xy, hand.xy);
		float across = dot(surface.xy, vec2(-hand.y, hand.x));
		float span = smoothstep(0.0, 0.12, hand.z - distance_along) * smoothstep(0.16, 0.32, distance_along);
		float sweep = 0.31*bell((across + 0.06)*12.0) + 0.58*bell(across*54.0);
		color += (lamp + 0.22*thread*snow) * (hand.w*span*sweep);
	}
	float gap = wave_radius / radius - length(surface.xy);
	float crest = smoothstep(0.06, 0.24, finish) * bell(10.0*gap);
	float pulse = bell(21.0 * (fract((k - 2.9*motion + 1.4*s)/TAU) - 0.5));
	color += mix(bright, snow, 0.63) * pulse * (0.15 + 0.66*activity.z);
	float gate = smoothstep(0.626, 0.764, abs(s)) * (1.0-smoothstep(0.84, 0.93, abs(s)));
	color *= 1.0 - gate * 0.72 * (1.0 - thread);
	color += gold * bell((margin - 0.324 + 0.037*cos(2.0*k - s - motion))/max(0.008, thick)) * 0.63;
	if (release > 0.0) {
		float gap_to_light = 0.962 - 0.81*release - length(surface.xy);
		float sheen = bell(10.0*gap_to_light + 0.47*sin(k + 2.0*s));
		color = mix(color, gold, 0.82*release);
		color += mix(dye, snow, 0.51)*sheen*(0.29 + 0.54*thread + 0.45*edge)*sin(PI*release);
	}
	vec3 foil = finish_color * (0.14 + 0.53*thread + 0.34*strip + 0.44*height);
	foil += snow * (0.29*edge_light + 0.45*rim + 0.23*key);
	color = mix(color, foil, smoothstep(-0.01, 0.17, gap)*0.82);
	color += snow*bell(24.0*nib)*0.76 + (snow + finish_color)*0.25*crest;
	// Roll the highlights into white while preserving saturated midtones.
	float peak = max(color.r, max(color.g, color.b));
	color *= (1.0 - 0.24 * smoothstep(0.97, 2.1, peak));
	if (nib < 0.0) {
		discard;
	}
	ALBEDO = color;
}
