// Details resolved during atmospheric and surface passes only. All samples
// are in the rotating body's coordinates, including those above the surface.
uniform float skim = 0.0;
#include "res://agent/views/visuals/solar_system/shaders/tiger_stripes.gdshaderinc"

// A jittered circular bowl with a low central peak, collapsed wall and lip.
// Keeping the outer talus inside its cell gives a continuous height at every edge.
float crater_layer(vec2 uv) {
	vec2 cell = floor(uv);
	vec3 h = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	vec3 key = fract((h.xxy + h.yzz) * h.zyx);
	float radius = 0.10 + 0.245 * key.z;
	vec2 centre = 0.5 + (key.xy - 0.5) * (0.98 - 2.64 * radius);
	float d = length(fract(uv) - centre) / radius;
	float peak = 0.22 * (1.0 - smoothstep(0.04, 0.29, d));
	float bowl = smoothstep(0.42, 0.99, d) - 1.0;
	float lip = 0.32 * (1.0 - smoothstep(0.0, 0.22, abs(d - 0.97)));
	return (peak + bowl + lip) * (0.25 + 0.75 * key.z);
}

// The same broad height field moves the mesh silhouette and shades the relief.
float relief_height(vec3 p) {
	vec3 w = p * p;
	w = w * w;
	w /= dot(w, vec3(1.0));
	float offset = 0.319 * float(max(satellite_type, 0));
	vec3 q = p * 3.3 + offset;
	float hills = dot(w, vec3(textureLod(convection, q.zy, 0.0).r,
			textureLod(convection, q.xz, 0.0).r, textureLod(convection, q.xy, 0.0).r));
	if (rocky) {
		vec3 site = p * 12.85 + offset * 3.46;
		float bowl = dot(w, vec3(crater_layer(site.zy), crater_layer(site.xz), crater_layer(site.xy)));
		if (satellite_type >= 0) {
			vec3 a = p * (6.18 + 0.48 * offset) + 0.21 + offset;
			float basin = dot(w, vec3(crater_layer(a.zy), crater_layer(a.xz), crater_layer(a.xy)));
			float relief = (0.0095 * basin + 0.0058 * bowl) * smoothstep(0.11, 0.59, hills);
			if (satellite_type == 5) {
				float d = fault_distance(p);
				float trench = 1.0 - smoothstep(0.002, 0.012, d);
				float walls = 1.0 - smoothstep(0.0, 0.023, abs(d - 0.019));
				float crack = 0.008 * walls * hills - 0.011 * trench;
				return 0.005 * (hills - 0.5) + mix(relief * 0.59, crack, polar_cap(p));
			}
			if (satellite_type == 1 || satellite_type == 2) {
				return 0.0033 * (hills - 0.5) + 0.032 * relief;
			}
			return 0.0047 * (hills - 0.5) + (satellite_type == 3 ? 0.51 : 1.0) * relief;
		}
		return 0.00145 * (hills - 0.5) + 0.0037 * bowl;
	}
	// A winding, terraced rift cuts through the ochre highlands.
	float drift = dot(p.xz, vec2(0.8, 0.6));
	float bed = dot(p.xz, vec2(0.6, -0.8)) - 0.592;
	bed += 0.036 * sin(drift * 11.0 - 0.23) + 0.010 * sin(drift * 38.0 - 1.76);
	float edge = abs(bed + 0.016 * (hills - 0.5));
	float gorge = 1.0 - smoothstep(0.006, 0.015, edge);
	gorge += 0.54 * (1.0 - smoothstep(0.017, 0.026, edge));
	float ridges = 1.0 - abs(2.0 * hills - 1.0);
	return 0.0023 * (ridges * ridges - 0.40) - 0.0053 * gorge * smoothstep(0.51, 0.82, p.y);
}

float small_relief(vec3 p) {
	vec3 w = p * p;
	float ground = relief_height(p);
	float highland = surface(convection, p * 11.6 + 0.17, w);
	float rocks = surface(convection, p * 35.3, w);
	if (rocky && satellite_type != 1 && satellite_type != 2) {
		vec3 site = p * 34.7 + 0.18 + float(max(satellite_type, 0)) * 0.66;
		float small = dot(w, vec3(crater_layer(site.zy), crater_layer(site.zx), crater_layer(site.xy)));
		ground += (satellite_type == 0 || satellite_type == 4 ? 0.0028 : 0.00135) * small;
	}
	float faults = 1.0 - abs(highland - 0.50) * 2.0;
	return ground + 0.00056 * faults * faults + 0.00034 * rocks;
}

void illuminate_land(vec3 p, vec3 sun, inout vec3 pigment, inout float incidence) {
	float mu = dot(p, sun);
	float area = max(length(dFdx(p)), length(dFdy(p)));
	float spacing = clamp(area * 0.85, 0.00045, 0.015);
	vec3 towards = sun - p * mu;
	float h = small_relief(p);
	float left = small_relief(normalize(p - towards * spacing));
	float right = small_relief(normalize(p + towards * spacing));
	float slope = (right - left) / (2.0 * spacing);
	float ridge = relief_height(normalize(p + towards * 0.011)) - h;
	float shadow = smoothstep(-0.25, 0.18, mu - ridge / 0.011);
	float exposure = (mu - slope) * inversesqrt(1.0 + slope * slope);
	float grain = surface(convection, p * 73.1 + h * 22.0, p * p);
	float dust = surface(convection, p * 184.3 + grain * 0.17, p * p);
	float rock = clamp(0.88 + 81.0 * h + 0.48 * (grain - 0.5) + 0.36 * (dust - 0.5), 0.44, 1.28);
	float shade = 0.72 + 0.28 * shadow;
	float area_fade = 1.0 - smoothstep(0.002, 0.023, area);
	float lit = smoothstep(-0.34, 0.06, mu);
	pigment *= mix(1.0, rock * shade, skim * area_fade);
	incidence = mix(incidence, mix(mu, exposure, lit), skim * area_fade);
}

// Intersect the local sightline with progressively higher cloud decks.
// Their wind shear and different distances to the eye separate in a bank.
vec3 cloud_site(vec3 p, vec3 ray, float height) {
	float mu = max(0.0, dot(p, ray));
	float travel = sqrt(mu * mu + height * (2.0 + height)) - mu;
	return (p + ray * travel) / (1.0 + height);
}

float billows(vec3 site, float depth) {
	vec3 stream = wind_at(site, elapsed * (haze ? -0.023 : 0.012) + depth * 0.012);
	float shear = 0.11 * sin(9.0 * site.y) + 0.028 * sin(31.0 * site.y);
	stream = wind_at(stream, shear);
	vec3 w = stream * stream;
	vec3 q = stream * (storm ? vec3(3.8, 6.5, 3.8) : vec3(4.7, 5.2, 4.7));
	float roll = surface(convection, q * 0.81, w);
	float swirl = surface(convection, q * 1.52 + vec3(0.17, -0.33, 0.23) * roll, w);
	vec3 eddy = q * 2.83 + 0.33 * swirl + 0.12 * roll;
	float cells = surface(convection, eddy, w);
	float edges = surface(convection, eddy * 2.17 + cells * 0.43, w);
	return 0.31 * roll + 0.24 * swirl + 0.32 * cells + 0.22 * edges;
}

vec3 cloud_pass(vec3 p, vec3 ray, vec3 sun, vec3 base) {
	vec3 low = cloud_site(p, ray, 0.0023);
	vec3 top = cloud_site(p, ray, 0.0095);
	// A second, compact cyclone in the upper deck of Neptune. Bend the
	// high cirrus more sharply than the darker, slower-moving cloud floor.
	float eye = 0.0;
	float wall = 0.0;
	if (ice_giant && noise_gaseous) {
		vec2 centre = vec2(-0.246, 0.146);
		vec2 rel = (top.xy - centre) * vec2(1.0, 1.52);
		float d = length(rel) + 0.013 * (surface(convection, top * 7.0, top * top) - 0.5);
		float curl = 1.0 - smoothstep(0.018, 0.205, d);
		float wind = curl * (4.2 + 0.67 * sin(elapsed * 0.62));
		eye = (1.0 - smoothstep(0.021, 0.056, d)) * smoothstep(0.78, 0.92, top.z);
		wall = (1.0 - smoothstep(0.0, 0.024, abs(d - 0.064))) * smoothstep(0.78, 0.92, top.z);
		vec2 turned = mat2(vec2(cos(wind), sin(wind)), vec2(-sin(wind), cos(wind))) * rel;
		top.xy += (turned - rel) * vec2(1.0, 0.658) * smoothstep(0.78, 0.92, top.z);
		top = normalize(top);
		base = mix(base, vec3(0.03, 0.075, 0.28), eye);
	}
	float deck = billows(low, 0.0);
	float foam = billows(top, 1.0);
	float anvil = smoothstep(0.42, 0.69, foam);
	vec3 offset = normalize(top + 0.0029 * (sun - top * dot(top, sun)));
	float shade = smoothstep(0.44, 0.64, billows(offset, 1.0));
	float light = clamp(0.66 + 1.58 * (deck - 0.46) + 0.44 * (anvil - shade), 0.36, 1.36);
	vec3 sunlit = haze ? vec3(1.0, 0.87, 0.56) : vec3(0.99, 0.89, 0.75);
	if (ice_giant) {
		sunlit = vec3(0.71, 0.95, 1.0);
	}
	vec3 deep = base * light;
	float cover = smoothstep(0.53, 0.72, foam + 0.16 * (deck - 0.51));
	float strength = ice_giant ? (noise_gaseous ? 0.50 : 0.26) : 0.64;
	if (ice_giant && !noise_gaseous) {
		deep = mix(base, deep, 0.51);
	}
	return mix(deep, sunlit * (0.53 + 0.61 * anvil - 0.21 * shade), clamp((cover + 0.75 * wall) * strength * (1.0 - eye), 0.0, 1.0));
}
