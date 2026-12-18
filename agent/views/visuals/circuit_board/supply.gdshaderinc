// Match DieFlight.voltage_at for surfaces, tracks and their point lights.
// A negative radius leaves the ordinary status waves in control.
uniform float supply = 1.0;
uniform float ignition;
uniform float surge = -1.0;

float voltage_at(float radius) {
	return surge < 0.0 ? supply : supply * smoothstep(-8.0, 12.0, surge - radius);
}

float contact_flash(float radius) {
	return surge < 0.0 ? 0.0 : ignition * exp(-abs(surge - radius - 3.0) * 0.055);
}
