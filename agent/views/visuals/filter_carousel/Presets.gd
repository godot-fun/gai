extends RefCounted

## One screen process per entry. Mode numbers stay stable when the deck is edited.
## Ink maps the screen midtones. Use less of a dense surface than a diffuse one.
enum Family { DARKROOM, PRINT, SIGNAL, FORM, OPTICS, MATERIAL, NATURE, CRAFT }

const PRESETS: Array[Dictionary] = [
	{"name": "Venetian Noir", "mode": 1, "family": Family.DARKROOM, "ink": Color("ffd893"), "surface": 0.40, "grain": 0.078, "vignette": 0.22},
	{"name": "Silver Collodion", "mode": 94, "family": Family.DARKROOM, "ink": Color("a8dafe"), "surface": 0.45, "grain": 0.065, "vignette": 0.085},
	{"name": "Halation Burn", "mode": 57, "family": Family.DARKROOM, "ink": Color("ff8540"), "surface": 0.34, "grain": 0.06, "vignette": 0.09},

	{"name": "Palette Knife", "mode": 31, "family": Family.PRINT, "ink": Color("ff9455"), "surface": 0.38, "grain": 0.026, "vignette": 0.06},
	{"name": "Mineral Wash", "mode": 32, "family": Family.PRINT, "ink": Color("61e2ce"), "surface": 0.46, "grain": 0.065, "vignette": 0.03},
	{"name": "Broken Pencil", "mode": 56, "family": Family.PRINT, "ink": Color("ffb188"), "surface": 0.36, "grain": 0.065, "vignette": 0.05},
	{"name": "Gilt Intaglio", "mode": 95, "family": Family.PRINT, "ink": Color("ffb841"), "surface": 0.28, "grain": 0.03, "vignette": 0.12},

	{"name": "Curved CRT", "mode": 8, "family": Family.SIGNAL, "ink": Color("45e4ff"), "surface": 0.56, "grain": 0.036, "vignette": 0.19},
	{"name": "Phosphor Type", "mode": 43, "family": Family.SIGNAL, "ink": Color("48ff86"), "surface": 0.34, "grain": 0.022, "vignette": 0.15},
	{"name": "Vector Scope", "mode": 96, "family": Family.SIGNAL, "ink": Color("40fff4"), "surface": 0.30, "grain": 0.017, "vignette": 0.09},
	{"name": "Pixel Sort", "mode": 41, "family": Family.SIGNAL, "ink": Color("ffc03b"), "surface": 0.38, "grain": 0.026, "vignette": 0.08},

	{"name": "Paper Ridges", "mode": 76, "family": Family.FORM, "ink": Color("ff8d65"), "surface": 0.44, "grain": 0.038, "vignette": 0.055},
	{"name": "Isometric Relief", "mode": 77, "family": Family.FORM, "ink": Color("64ceff"), "surface": 0.44, "grain": 0.01, "vignette": 0.08},
	{"name": "Mirror Cut", "mode": 28, "family": Family.FORM, "ink": Color("e690ff"), "surface": 0.40, "grain": 0.015, "vignette": 0.13},
	{"name": "Logarithmic Spiral", "mode": 84, "family": Family.FORM, "ink": Color("ff922d"), "surface": 0.36, "grain": 0.022, "vignette": 0.075},
	{"name": "Topographic Relief", "mode": 65, "family": Family.FORM, "ink": Color("91efc6"), "surface": 0.58, "grain": 0.04, "vignette": 0.06},

	{"name": "Lagoon Caustics", "mode": 97, "family": Family.OPTICS, "ink": Color("4deeed"), "surface": 0.29, "grain": 0.014, "vignette": 0.11},
	{"name": "Fluted Glass", "mode": 59, "family": Family.OPTICS, "ink": Color("84eaff"), "surface": 0.40, "grain": 0.018, "vignette": 0.07},
	{"name": "Fresnel Lens", "mode": 60, "family": Family.OPTICS, "ink": Color("bfa0ff"), "surface": 0.44, "grain": 0.015, "vignette": 0.11},

	{"name": "Stained Glass", "mode": 78, "family": Family.MATERIAL, "ink": Color("ffca64"), "surface": 0.31, "grain": 0.026, "vignette": 0.1},
	{"name": "Gilded Jade", "mode": 80, "family": Family.MATERIAL, "ink": Color("5af8b4"), "surface": 0.39, "grain": 0.03, "vignette": 0.085},
	{"name": "Silk Brocade", "mode": 99, "family": Family.MATERIAL, "ink": Color("ffd070"), "surface": 0.32, "grain": 0.026, "vignette": 0.11},
	{"name": "Liquid Chrome", "mode": 61, "family": Family.MATERIAL, "ink": Color("a8d5ff"), "surface": 0.36, "grain": 0.012, "vignette": 0.065},
	{"name": "Silver Grating", "mode": 93, "family": Family.MATERIAL, "ink": Color("95d3ff"), "surface": 0.34, "grain": 0.024, "vignette": 0.09},

	{"name": "Frost Ferns", "mode": 100, "family": Family.NATURE, "ink": Color("79deff"), "surface": 0.36, "grain": 0.024, "vignette": 0.084},
	{"name": "Basalt Rift", "mode": 101, "family": Family.NATURE, "ink": Color("ff7731"), "surface": 0.30, "grain": 0.022, "vignette": 0.074},
	{"name": "Coral Labyrinth", "mode": 102, "family": Family.NATURE, "ink": Color("ff8785"), "surface": 0.24, "grain": 0.015, "vignette": 0.068},

	{"name": "Cable Knit", "mode": 103, "family": Family.CRAFT, "ink": Color("ffb877"), "surface": 0.27, "grain": 0.033, "vignette": 0.088},
	{"name": "Combed Marble", "mode": 104, "family": Family.CRAFT, "ink": Color("64efda"), "surface": 0.22, "grain": 0.033, "vignette": 0.057},
	{"name": "Offset Rosette", "mode": 105, "family": Family.PRINT, "ink": Color("fc6497"), "surface": 0.22, "grain": 0.045, "vignette": 0.038},
	{"name": "Circuit Traces", "mode": 106, "family": Family.SIGNAL, "ink": Color("63ffd3"), "surface": 0.34, "grain": 0.013, "vignette": 0.115},

	{"name": "Porcelain Gyroid", "mode": 107, "family": Family.FORM, "ink": Color("6fc9ff"), "surface": 0.26, "grain": 0.013, "vignette": 0.052},
	{"name": "Crown Cut", "mode": 108, "family": Family.OPTICS, "ink": Color("ff7497"), "surface": 0.31, "grain": 0.012, "vignette": 0.062},
	{"name": "Thin Film", "mode": 109, "family": Family.OPTICS, "ink": Color("fe86de"), "surface": 0.24, "grain": 0.011, "vignette": 0.095},
	{"name": "Aurora Veil", "mode": 110, "family": Family.OPTICS, "ink": Color("4dfcc0"), "surface": 0.43, "grain": 0.021, "vignette": 0.11},
	{"name": "Cloisonne Fans", "mode": 111, "family": Family.CRAFT, "ink": Color("ffba6b"), "surface": 0.24, "grain": 0.017, "vignette": 0.075},
]
