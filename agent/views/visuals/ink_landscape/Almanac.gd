extends RefCounted

## A low-precision ephemeris for the paintings. A sample belongs to the whole
## leaf including its reflection and high-resolution print. Times are UTC.
enum {
	SPRING_BEGINS, RAIN_WATER, INSECTS, SPRING_EQUINOX, CLEAR_BRIGHT, GRAIN_RAIN,
	SUMMER_BEGINS, GRAIN_BUDS, GRAIN_IN_EAR, SUMMER_SOLSTICE, MINOR_HEAT, MAJOR_HEAT,
	AUTUMN_BEGINS, END_OF_HEAT, WHITE_DEW, AUTUMN_EQUINOX, COLD_DEW, FROST,
	WINTER_BEGINS, LIGHT_SNOW, HEAVY_SNOW, WINTER_SOLSTICE, MINOR_COLD, MAJOR_COLD,
}

const TERMS := [
	"立春", "雨水", "驚蟄", "春分", "清明", "穀雨", "立夏", "小滿", "芒種", "夏至", "小暑", "大暑",
	"立秋", "處暑", "白露", "秋分", "寒露", "霜降", "立冬", "小雪", "大雪", "冬至", "小寒", "大寒",
]
const J2000 := 946728000.0
const DAY := 86400.0

# Warmth, humidity and haze are artistic choices for each interval, independent
# of the actual weather. The much smaller daily change is continuous.
const AIR: Array[Vector3] = [
	Vector3(-0.34, 0.34, 0.36), Vector3(-0.14, 0.89, 0.73), Vector3(0.01, 0.79, 0.66),
	Vector3(0.12, 0.54, 0.37), Vector3(0.23, 0.96, 0.91), Vector3(0.34, 0.82, 0.49),
	Vector3(0.36, 0.47, 0.27), Vector3(0.49, 0.64, 0.44), Vector3(0.72, 0.79, 0.48),
	Vector3(0.82, 0.35, 0.29), Vector3(0.92, 0.23, 0.42), Vector3(0.96, 0.27, 0.88),
	Vector3(0.78, 0.38, 0.31), Vector3(0.59, 0.29, 0.21), Vector3(0.23, 0.52, 0.53),
	Vector3(0.35, 0.25, 0.23), Vector3(-0.24, 0.46, 0.43), Vector3(-0.36, 0.34, 0.23),
	Vector3(-0.55, 0.62, 0.48), Vector3(-0.68, 0.74, 0.57), Vector3(-0.82, 0.97, 0.92),
	Vector3(-0.86, 0.41, 0.43), Vector3(-0.96, 0.34, 0.22), Vector3(-1.0, 0.48, 0.53),
]

var term := 0
var phase := 0.5
var climate := AIR[0]


func _init(utc: float = Time.get_unix_time_from_system()) -> void:
	sample(utc)
	pass


## Solar longitude increases from the vernal equinox. The first entry
## in this table (立春) is the crossing of 315 degrees.
static func solar_longitude(days: float) -> float:
	var longitude := 280.459 + 0.98564736 * days
	var anomaly := deg_to_rad(357.529 + 0.98560028 * days)
	return fposmod(longitude + 1.915 * sin(anomaly) + 0.020 * sin(2.0 * anomaly), 360.0)


## Elongation of the Moon in turns, including the leading perturbations of
## the lunar orbit. The illuminated edge reverses after opposition.
static func lunar_phase(days: float) -> float:
	var elongation := deg_to_rad(297.85019 + 12.19074912 * days)
	var lunar := deg_to_rad(134.9634 + 13.06499295 * days)
	var solar := deg_to_rad(357.5291 + 0.98560028 * days)
	var latitude := deg_to_rad(93.2721 + 13.22935024 * days)
	var longitude := 218.31645 + 13.17639648 * days
	longitude += 6.289 * sin(lunar) + 1.274 * sin(2.0 * elongation - lunar) + 0.658 * sin(2.0 * elongation)
	longitude += 0.214 * sin(2.0 * lunar) - 0.186 * sin(solar) - 0.114 * sin(2.0 * latitude)
	longitude += 0.059 * sin(2.0 * elongation - 2.0 * lunar) + 0.057 * sin(2.0 * elongation - solar - lunar)
	longitude += 0.053 * sin(2.0 * elongation + lunar) + 0.046 * sin(2.0 * elongation - solar)
	return fposmod(longitude - solar_longitude(days), 360.0) / 360.0


func sample(utc: float) -> void:
	var days := (utc - J2000) / DAY
	var cycle := fposmod(solar_longitude(days) - 315.0, 360.0) / 15.0
	term = floori(cycle)
	phase = lunar_phase(days)
	climate = AIR[term].lerp(AIR[(term + 1) % TERMS.size()], smoothstep(0.55, 1.0, cycle - term))
	pass


func set_term(index: int) -> void:
	term = posmod(index, TERMS.size())
	climate = AIR[term]
	pass


func light_fraction() -> float:
	return 0.5 - 0.5 * cos(TAU * phase)
