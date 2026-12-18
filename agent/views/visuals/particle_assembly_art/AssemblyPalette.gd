extends RefCounted

enum Spectrum { AURORA, GLACIER, NEBULA, SOLAR, QUANTUM, MOONLIGHT, ABYSS, SUPERNOVA }
const RAMPS := [
	[0x7553ff, 0x16afff, 0x79ffda],
	[0x3553ca, 0x5acaff, 0xd9fbff],
	[0x7955ff, 0xec60cb, 0xffc095],
	[0xcf3154, 0xff882b, 0xffeb9c],
	[0x1369ae, 0x0bdca1, 0xadfff2],
	[0x52689d, 0xa0b8dd, 0xf2f5ff],
	[0x363fba, 0x097bcb, 0x33fbe3],
	[0x9568ff, 0xff87ab, 0xffdf79],
]


## Blend pigment and accent in OKLab once per shape/theme, not per particle.
static func to_lab(color: Color) -> Vector3:
	var linear := color.srgb_to_linear()
	var rgb := Vector3(linear.r, linear.g, linear.b)
	var l := pow(rgb.dot(Vector3(0.412222, 0.536333, 0.051446)), 1.0 / 3.0)
	var m := pow(rgb.dot(Vector3(0.211903, 0.680700, 0.107397)), 1.0 / 3.0)
	var s := pow(rgb.dot(Vector3(0.088302, 0.281719, 0.629979)), 1.0 / 3.0)
	return Vector3(0.210454 * l + 0.793618 * m - 0.004072 * s, 1.977998 * l - 2.428592 * m + 0.450594 * s, 0.025904 * l + 0.782772 * m - 0.808676 * s)


static func from_lab(lab: Vector3) -> Color:
	var l := lab.x + 0.396338 * lab.y + 0.215804 * lab.z
	var m := lab.x - 0.105561 * lab.y - 0.063854 * lab.z
	var s := lab.x - 0.089484 * lab.y - 1.291486 * lab.z
	var lms := Vector3(l * l * l, m * m * m, s * s * s)
	var red := lms.dot(Vector3(4.076742, -3.307712, 0.230970))
	var green := lms.dot(Vector3(-1.268438, 2.609757, -0.341319))
	var blue := lms.dot(Vector3(-0.004196, -0.703419, 1.707615))
	return Color(red, green, blue).clamp().linear_to_srgb()


static func swatch(spectrum: Spectrum, stop: int, accent: Color) -> Color:
	var rgb: int = RAMPS[spectrum][stop]
	var pigment := Color.hex((rgb << 8) | 255)
	var tint := 0.28 if stop == 1 else 0.12
	var mixed := from_lab(to_lab(pigment).lerp(to_lab(accent), tint))
	return VisualColor.appearance_color(mixed, 0.0, 1.0, 1.32)
