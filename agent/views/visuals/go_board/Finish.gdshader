shader_type canvas_item;
render_mode unshaded;

uniform bool daylight;
uniform vec4 far_edge;
uniform vec4 near_edge;
varying float exposure;

void vertex() {
	// Fragment COLOR already includes the viewport's alpha. Keep the fade
	// independent so the shadow can extend beyond the solid silhouette.
	exposure = COLOR.a;
}

// Distances from four projected half-planes produce a continuous penumbra
// even at grazing angles. Soften the joins around the base's rounded corners.
float edge(vec2 p, vec2 a, vec2 b) {
	vec2 line = normalize(b-a);
	return dot(vec2(line.y,-line.x),p-a);
}

float shadow_mask(vec2 p) {
	float along = max(edge(p,far_edge.xy,far_edge.zw),edge(p,near_edge.zw,near_edge.xy));
	float across = max(edge(p,near_edge.xy,far_edge.xy),edge(p,far_edge.zw,near_edge.zw));
	float r = max(0.079-abs(along-across),0.0);
	float d = max(along,across)+r*r/0.316;
	return (1.0-smoothstep(-0.04,0.076,d))*0.53 + (1.0-smoothstep(-0.012,0.030,d))*0.47;
}

// Filter just the table's luminous details, keeping the chat behind it sharp.
void fragment() {
	vec4 base = texture(TEXTURE,UV);
	vec3 radiance = vec3(0.0);
	vec2 p = UV;
	float shadow = shadow_mask(p-vec2(0.003,0.015))*(daylight ? 0.37 : 0.66);
	if (p.x > 0.025 && p.x < 0.975 && p.y > 0.13 && p.y < 0.94) {
		for (int i=0;i<16;i++) {
			float t = float(i)+0.5;
			vec2 offset = vec2(cos(t*2.4),sin(t*2.4))*sqrt(t/16.0);
			vec4 light = texture(TEXTURE,p+offset*0.010);
			radiance += light.rgb * smoothstep(0.68,0.96,light.g);
		}
	}
	float halo = length(radiance)*0.006;
	vec3 rgb = base.rgb+(daylight ? 0.0007 : 0.0045)*radiance;
	float alpha = base.a+(1.0-base.a)*max(shadow,halo);
	COLOR = vec4(rgb/max(0.001,alpha),exposure*alpha);
}
