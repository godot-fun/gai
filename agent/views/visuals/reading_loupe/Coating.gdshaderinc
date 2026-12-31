// Complex reflection amplitudes at 630, 543 and 458 nm. The two field
// polarizations propagate separately. No reflected colour is added to ink.
struct Film {
	vec3 s_re;
	vec3 s_im;
	vec3 p_re;
	vec3 p_im;
};

vec2 admittance(float index, float sin2) {
	float cosine = sqrt(max(0.0000001, 1.0 - sin2 / (index * index)));
	return index * vec2(cosine, 1.0 / cosine);
}

// Add one interface to the stack using the round-trip phase in the layer
// under it. With complex amplitude z the sum is (r + z) / (1 + r*z).
void thin_layer(inout vec3 re, inout vec3 im, float r, vec3 c, vec3 s) {
	vec3 x = c * re - s * im;
	vec3 y = s * re + c * im;
	vec3 a = 1.0 + r * x;
	vec3 b = r * y;
	vec3 inv = 1.0 / (a * a + b * b);
	re = ((r + x) * a + y * b) * inv;
	im = (1.0 - r * r) * y * inv;
}

void deposit(inout Film film, vec2 outer, vec2 inner, float thickness) {
	vec3 delay = (2.0 * TAU * thickness * inner.x) / vec3(630.0, 543.0, 458.0);
	vec3 c = cos(delay);
	vec3 s = sin(delay);
	vec2 f = (outer - inner) / (outer + inner);
	thin_layer(film.s_re, film.s_im, f.x, c, s);
	thin_layer(film.p_re, film.p_im, f.y, c, s);
}

// Four lossless layers on optical glass, thicknesses in nm. Evaluate
// from the air side even on exit by reciprocity. A ray with no air-side
// solution is totally reflected, irrespective of the phase of the film.
vec3 coating(float cosine, float scale) {
	if (cosine <= 0.0001) {
		return vec3(1.0);
	}
	float sin2 = clamp(1.0 - cosine * cosine, 0.0, 1.0);
	vec2 base = admittance(IOR, sin2);
	vec2 bond = admittance(1.963, sin2);
	vec2 low = admittance(1.46, sin2);
	vec2 high = admittance(1.83, sin2);
	vec2 crown = admittance(1.38, sin2);
	vec2 f = (bond - base) / (bond + base);
	Film stack = Film(vec3(f.x), vec3(0.0), vec3(f.y), vec3(0.0));
	deposit(stack, low, bond, 11.02 * scale);
	deposit(stack, high, low, 47.08 * scale);
	deposit(stack, crown, high, 157.89 * scale);
	deposit(stack, admittance(1.0, sin2), crown, 88.87 * scale);
	vec3 s = stack.s_re * stack.s_re + stack.s_im * stack.s_im;
	vec3 p = stack.p_re * stack.p_re + stack.p_im * stack.p_im;
	return min(vec3(1.0), 0.5 * (s + p));
}
