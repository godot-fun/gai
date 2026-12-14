shader_type spatial;
render_mode unshaded, cull_front;
uniform bool foreleg = false;
uniform bool thigh = false;
uniform bool tail = false;
uniform bool tongue = false;
uniform bool ear = false;
uniform bool head = false;
uniform bool dark_coat = false;
uniform float unfurled;
uniform vec3 ink : source_color = vec3(0.26,0.105,0.065);
varying float highlight;

void vertex() {
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	float sun = smoothstep(-0.54, 0.88, dot(n.xy, vec2(-0.48, 0.82)));
	// A fine, warm stroke on the lit edge, a heavier one under the form.
	// Keep a full stroke when shrinking the preview to a desktop icon.
	float detail = smoothstep(220.0, 650.0, VIEWPORT_SIZE.x);
	highlight = sun*sun*(0.46 + 0.54*detail);
	float width = mix(0.063, 0.034, sun) - detail*(0.005 + 0.003*sun);
	if (tongue) {
		width = min(0.014, 0.16*length(MODEL_MATRIX[0].xyz));
	} else if (tail) {
		// Hide the rim inside the coil, then restore it around the free tip.
		width *= 0.83 * smoothstep(0.015, 0.13, UV.x) * (1.0 - (1.0-unfurled)*smoothstep(0.79, 1.0, UV.x));
	}
	vec3 offset = n * width;
	offset.z -= 0.012;
	if (ear) {
		// Keep the inverted hull behind the concave ear bowl.
		offset.z -= 0.075;
	} else if (foreleg) {
		// Let the pad outline take over when the paw points at the camera.
		offset.xy *= 1.0 - 0.85*smoothstep(0.44,0.78,-normalize(MODELVIEW_MATRIX[1].xyz).z);
		offset.z -= 0.24 * smoothstep(-0.86, -0.48, VERTEX.y);
	} else if (thigh) {
		offset.z -= 0.28 * smoothstep(-0.54, 0.35, VERTEX.y);
	} else if (tail) {
		offset.z -= 0.09 * (1.0-unfurled) * smoothstep(0.54, 0.86, UV.x);
	} else if (!tongue) {
		// Recess the stroke at overlaps. The lower jaw needs extra space
		// to clear the chest when bending over a page or carrying a letter.
		offset.z -= 0.093 * smoothstep(0.25, 0.72, VERTEX.y);
		if (head) {
			offset.z -= 0.12 * smoothstep(0.21, 0.65, -VERTEX.y);
		}
	}
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX,1.0) + vec4(offset,0.0));
}
void fragment() {
	ALBEDO = dark_coat ? mix(vec3(0.074,0.048,0.087),vec3(0.225,0.214,0.32),highlight) : mix(ink,vec3(0.50,0.205,0.093),highlight);
}
