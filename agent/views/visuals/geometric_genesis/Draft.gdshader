shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "Harmonics.gdshaderinc"
#include "Construction.gdshaderinc"
#include "Sculpture.gdshaderinc"
#include "Particles.gdshaderinc"

uniform float intervals;
uniform int pen_rows;
uniform int mote_slots;
uniform vec4 owner_shape;
uniform bool plotting;

// Ink already describes the new construction while the particles are
// still leaving the previous sculpture. Only one pose buffer is live.
vec3 anchor_at(int index) {
	bool relay = index < first_mote;
	int slot = relay ? index : index-first_mote;
	float id = float(slot)+1.0;
	vec4 r = relay ? relay_sample(id) : dust_sample(id);
	vec2 uv = relay ? r.xy : vec2(0.5+0.5*cos(dust_phase(r)),r.y);
	int part = int(floor(r.z*owner_shape.y));
	if (!relay && slot >= dust_count) {
		float progress = jet_progress(r,owner_shape.x);
		if (owner_shape.x == FOUNTAIN) {
			part = 2*int(floor(r.y*24.0));
			uv = vec2(progress,r.z);
		} else if (owner_shape.x == BINARY) {
			part = 2*int(floor(r.y*32.0))+2;
			uv = vec2(progress,r.z);
		} else if (owner_shape.x == COMET) {
			part = 11+int(floor(r.y*29.0));
			uv = vec2(progress,r.z);
		} else if (owner_shape.x == FLAME) {
			part = int(floor(33.0*r.y));
			uv = vec2(r.z,progress);
		} else if (owner_shape.x == SUPERNOVA) {
			part = 1+int(floor(r.y*64.0));
			uv = vec2(0.49,1.0);
		}
	}
	vec4 ink;
	return sculpture_at(uv,part,ink).xyz;
}

// The top rows store continuous pen paths. The remaining texels hold
// discrete attachments. Split xyz across two RGB8 panels for the GL
// Compatibility renderer. Linear filtering still interpolates correctly.
void fragment() {
	int width = int(1.0/SCREEN_PIXEL_SIZE.x+0.5)/2;
	ivec2 pixel = ivec2(FRAGCOORD.xy);
	int col = pixel.x%width;
	vec3 p = vec3(0.0);
	if (pixel.y < pen_rows) {
		if (plotting) {
			float u = min(float(col)/intervals,1.0);
			float lane = float(pixel.y)*2.0/float(pen_rows-1)-1.0;
			p = score_at(TAU*u,lane,activity.x);
		}
	} else {
		int index = col+(pixel.y-pen_rows)*width;
		int slot = index-first_mote;
		bool attached = slot < 0 ? plotting : (slot < mote_slots && (slot < bound_motes || slot >= dust_count));
		if (attached && owner_shape.y > 0.0) {
			p = anchor_at(index);
		}
	}
	vec3 point = clamp(p*0.25+0.5,0.0,1.0)*255.0;
	vec3 bytes = pixel.x<width ? floor(point) : round(fract(point)*255.0);
	COLOR = vec4(bytes/255.0,1.0);
}
