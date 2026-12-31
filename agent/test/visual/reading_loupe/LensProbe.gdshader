shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/reading_loupe/LensGeometry.gdshaderinc"

// Read back the actual GPU path independently of the studio and UI.
// Upper row: reflectance from air and from glass, then glass thickness.
// Lower row: lateral deflection inside and after the glass, then landing.
void fragment() {
	float x = GLASS * UV.x;
	float cosine = 1.0 - UV.x;
	vec3 incoming = vec3(sqrt(1.0 - cosine * cosine), 0.0, -cosine);
	vec3 transmitted = refract(incoming, vec3(0.0, 0.0, 1.0), IOR);
	vec3 front = vec3(x, 0.0, front_center() + sqrt(FRONT_R * FRONT_R - x * x));
	GlassPath path = through_glass(front, vec3(0.0, 0.0, -1.0), IOR);
	vec3 material = vec3(front_fresnel(cosine), dielectric(cosine, -transmitted.z, 1.0 / IOR), front.z - path.rear.z);
	vec3 ray = vec3(-path.inside.x, -path.outgoing.x, hit_page(path, 1.0, 0.78).x);
	COLOR = vec4(UV.y < 0.5 ? material : ray, 1.0);
}
