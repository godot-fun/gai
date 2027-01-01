shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/desert_mirage/Atmosphere.gdshaderinc"

// Bake the sandstone at grazing incidence once. A single texture then
// supplies depth, sun visibility and ambient light to both mirage paths.
float terrain(vec2 p) {
	float wall = smoothstep(0.184,0.827,abs(p.x + 0.082));
	float belt = 0.68*bell((p.y - 0.154)*11.6) + 0.871*bell((p.y - 0.395)*9.48)
		+ bell((p.y - 0.675)*6.55);
	vec2 q = p*vec2(4.12,6.7) + vec2(29.2,12.7);
	q += (cells(q*0.54).gb - 0.5)*0.417;
	float base = cells(q).r;
	float mass = 0.46*base + 0.32*(1.0 - abs(2.0*cells(2.18*q).g - 1.0));
	float cliff = 0.093*smoothstep(0.42,0.61,mass) + 0.102*cells(4.74*q).b;
	float stone = 0.051*cells(10.7*q).a + 0.025*cells(27.15*q).r + 0.013*cells(51.0*q).g;
	return (0.038 + 0.238*wall)*belt*(0.108 + mass + cliff + stone) - 0.014;
}

vec3 sunlight(vec2 p, float height) {
	vec2 dx = vec2(0.0012,0.0);
	vec2 dz = dx.yx;
	vec3 n = normalize(vec3(terrain(p-dx) - terrain(p+dx),2.0*dx.x,terrain(p-dz) - terrain(p+dz)));
	vec3 sun = normalize(vec3(-0.082 - p.x,0.247,0.52));
	float direct = max(0.0,dot(n,sun));
	float shadow = 1.0;
	float occlusion = 0.0;
	for (int i=1; i<=22; i++) {
		float distance_to_sample = 0.003*float(i) + 0.00125*float(i*i);
		float slope = (height - terrain(p + distance_to_sample*sun.xz))/distance_to_sample;
		shadow = min(shadow,smoothstep(-0.11,0.29,sun.y + slope));
		occlusion += clamp(slope,-0.7,0.7);
	}
	float ambient = clamp(0.25 + 0.62*n.y + 0.019*occlusion,0.0,1.0);
	return vec3(p.y, direct*(0.132 + 0.868*shadow),ambient);
}

void fragment() {
	vec2 p = (UV - vec2(0.5,0.0))*vec2(3.2,0.30);
	vec4 result = vec4(0.0);
	float limit = 0.036 + 0.275*smoothstep(0.184,0.827,abs(p.x + 0.082));
	if (p.y < limit) {
		float near = 0.0;
		for (int i=1; i<=148; i++) {
			float far = float(i)*0.0055;
			if (terrain(vec2(p.x,far)) >= p.y) {
				for (int j=0; j<6; j++) {
					float mid = (far + near)*0.5;
					if (terrain(vec2(p.x,mid)) > p.y) {
						far = mid;
					} else {
						near = mid;
					}
				}
				result = vec4(sunlight(vec2(p.x,far),p.y),1.0);
				break;
			}
			near = far;
		}
	}
	COLOR = result;
}
