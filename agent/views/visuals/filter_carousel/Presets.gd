extends RefCounted

## One screen process per entry. Mode numbers stay stable when the deck is edited.
## Grain and corner falloff are finishing controls, never alternate colourways.
enum Family { DARKROOM, PRINT, SIGNAL, FORM, OPTICS, MATERIAL, NATURE, CRAFT }

const PRESETS: Array[Dictionary] = [
	{"name": "Venetian Noir", "mode": 1, "family": Family.DARKROOM, "grain": 0.078, "vignette": 0.22},
	{"name": "Silver Collodion", "mode": 94, "family": Family.DARKROOM, "grain": 0.065, "vignette": 0.085},
	{"name": "Halation Burn", "mode": 57, "family": Family.DARKROOM, "grain": 0.06, "vignette": 0.09},

	{"name": "Palette Knife", "mode": 31, "family": Family.PRINT, "grain": 0.026, "vignette": 0.06},
	{"name": "Mineral Wash", "mode": 32, "family": Family.PRINT, "grain": 0.065, "vignette": 0.03},
	{"name": "Broken Pencil", "mode": 56, "family": Family.PRINT, "grain": 0.065, "vignette": 0.05},
	{"name": "Gilt Intaglio", "mode": 95, "family": Family.PRINT, "grain": 0.03, "vignette": 0.12},

	{"name": "Curved CRT", "mode": 8, "family": Family.SIGNAL, "grain": 0.036, "vignette": 0.19},
	{"name": "Phosphor Type", "mode": 43, "family": Family.SIGNAL, "grain": 0.022, "vignette": 0.15},
	{"name": "Vector Scope", "mode": 96, "family": Family.SIGNAL, "grain": 0.017, "vignette": 0.09},
	{"name": "Pixel Sort", "mode": 41, "family": Family.SIGNAL, "grain": 0.026, "vignette": 0.08},

	{"name": "Paper Ridges", "mode": 76, "family": Family.FORM, "grain": 0.038, "vignette": 0.055},
	{"name": "Isometric Relief", "mode": 77, "family": Family.FORM, "grain": 0.01, "vignette": 0.08},
	{"name": "Mirror Cut", "mode": 28, "family": Family.FORM, "grain": 0.015, "vignette": 0.13},
	{"name": "Logarithmic Spiral", "mode": 84, "family": Family.FORM, "grain": 0.022, "vignette": 0.075},
	{"name": "Topographic Relief", "mode": 65, "family": Family.FORM, "grain": 0.04, "vignette": 0.06},

	{"name": "Lagoon Caustics", "mode": 97, "family": Family.OPTICS, "grain": 0.014, "vignette": 0.11},
	{"name": "Fluted Glass", "mode": 59, "family": Family.OPTICS, "grain": 0.018, "vignette": 0.07},
	{"name": "Fresnel Lens", "mode": 60, "family": Family.OPTICS, "grain": 0.015, "vignette": 0.11},

	{"name": "Stained Glass", "mode": 78, "family": Family.MATERIAL, "grain": 0.026, "vignette": 0.1},
	{"name": "Gilded Jade", "mode": 80, "family": Family.MATERIAL, "grain": 0.03, "vignette": 0.085},
	{"name": "Silk Brocade", "mode": 99, "family": Family.MATERIAL, "grain": 0.026, "vignette": 0.11},
	{"name": "Liquid Chrome", "mode": 61, "family": Family.MATERIAL, "grain": 0.012, "vignette": 0.065},
	{"name": "Silver Grating", "mode": 93, "family": Family.MATERIAL, "grain": 0.024, "vignette": 0.09},

	{"name": "Frost Ferns", "mode": 100, "family": Family.NATURE, "grain": 0.024, "vignette": 0.084},
	{"name": "Basalt Rift", "mode": 101, "family": Family.NATURE, "grain": 0.022, "vignette": 0.074},
	{"name": "Coral Labyrinth", "mode": 102, "family": Family.NATURE, "grain": 0.015, "vignette": 0.068},

	{"name": "Cable Knit", "mode": 103, "family": Family.CRAFT, "grain": 0.033, "vignette": 0.088},
	{"name": "Combed Marble", "mode": 104, "family": Family.CRAFT, "grain": 0.033, "vignette": 0.057},
	{"name": "Offset Rosette", "mode": 105, "family": Family.PRINT, "grain": 0.045, "vignette": 0.038},
	{"name": "Circuit Traces", "mode": 106, "family": Family.SIGNAL, "grain": 0.013, "vignette": 0.115},

	{"name": "Porcelain Gyroid", "mode": 107, "family": Family.FORM, "grain": 0.013, "vignette": 0.052},
	{"name": "Crown Cut", "mode": 108, "family": Family.OPTICS, "grain": 0.012, "vignette": 0.062},
	{"name": "Thin Film", "mode": 109, "family": Family.OPTICS, "grain": 0.011, "vignette": 0.095},
	{"name": "Aurora Veil", "mode": 110, "family": Family.OPTICS, "grain": 0.021, "vignette": 0.11},
	{"name": "Cloisonne Fans", "mode": 111, "family": Family.CRAFT, "grain": 0.017, "vignette": 0.075},
]
