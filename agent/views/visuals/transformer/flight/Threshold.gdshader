shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D page : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float em;
uniform vec4 focus; // actual glyph position on page, moving position on the film
uniform vec4 gate; // interior, entry or return, glow, aspect
uniform float time;
uniform bool night;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	vec2 uv = UV;
	vec2 ratio = vec2(gate.w,1.0);
	vec2 p = (uv-focus.zw)*ratio;
	float depth = gate.x;
	float side = gate.y;
	float d = length(p);
	float halo = gate.z;
	vec3 rgb = texture(TEXTURE,uv).rgb;
	vec3 image = rgb;
	float alpha = 1.0;
	if (depth < 0.99999) {
		float sideSign = mix(-1.0,1.0,side);
		float spin = depth*(0.082+0.22*depth)*sideSign;
		vec2 rot = vec2(cos(spin),sin(spin));
		vec2 q = mat2(rot,vec2(-rot.y,rot.x))*p;
		float power = depth*depth;
		float zoom = mix(1.0,5.81,power)*(1.0+0.79*depth);
		float barrel = 1.0 + depth*(0.24*d + q.x*0.21*sideSign);
		vec2 pageUV = SCREEN_UV + focus.xy-uv+q*barrel/(zoom*ratio);
		vec2 rim = min(pageUV,1.0-pageUV);
		// Continue the edge colour out of frame. With the insertion point
		// near a corner the tilted page may extend past the viewport.
		float edge = min(rim.x,rim.y);
		float blur = 4.8 * (1.0-smoothstep(-0.036,0.022,edge)) * smoothstep(0.0,0.12,depth);
		// Pull focus onto a single line. A fast reply may already be
		// streaming below it, while the reader is still leaving the page.
		float defocus = abs(pageUV.y-focus.y)/max(0.006,em);
		float focal_plane = smoothstep(0.77,2.44,defocus)*halo;
		float rack = focal_plane*(1.0-smoothstep(0.08,0.62,depth));
		// Bring the transcript back into focus before the spark leaves it.
		rack *= mix(1.0,smoothstep(0.0,0.142,depth),side);
		float lod = log2(max(1.0,em/SCREEN_PIXEL_SIZE.y));
		blur += rack*clamp(lod*0.95,2.35,4.5)*mix(1.0,0.73,side);
		vec3 surface = textureLod(page,pageUV,depth*2.65+blur).rgb;
		surface *= 1.0-rack*(night ? 0.31 : 0.058);
		float band = 0.025*depth*sin(26.0*d-11.0*time+3.0*p.x);
		float radius = depth*depth*(1.0+0.24*gate.w);
		float mask = smoothstep(-0.094-0.19*depth,0.066+0.07*depth,radius - d + band);
		mask *= smoothstep(0.016,0.21,depth);
		mask = mix(mask,1.0,smoothstep(0.72,1.0,depth));
		float dim = 1.0 - depth*(0.59+0.35*smoothstep(0.0,0.74,d));
		float aura = exp(-d*d*270.0);
		float curve = exp(-pow(abs(d-radius)/(0.004+0.1*depth),2.0))*depth;
		vec3 dye = mix(vec3(0.11,0.72,1.0),vec3(1.0,0.58,0.15),side);
		float pulse = 0.038*exp(-d*4.8)+0.27*aura+0.63*exp(-d*d*6700.0);
		pulse += 0.56*exp(-abs(p.y)*930.0)*exp(-abs(p.x)*22.0);
		vec3 flare = dye*(pulse*halo+curve*0.47)*(1.0-smoothstep(0.46,0.91,depth));
		vec3 point = rgb*exp(-d*d*35.0)*smoothstep(0.05,0.28,depth);
		surface *= dim;
		if (night) {
			surface += point;
		} else {
			// On paper the glint becomes coloured ink just before landing.
			float part = smoothstep(0.07,0.24,depth);
			surface *= (1.0-0.65*depth)*(1.0-0.71*aura*part);
			surface += point*part;
			vec3 ink = dye*0.59*(1.0-surface);
			flare = mix(ink*aura*halo,flare,part);
		}
		image = mix(surface,rgb,mask)+flare;
		alpha = smoothstep(0.0,0.05,depth+halo);
	}
	COLOR = vec4(image,opacity*alpha);
}
