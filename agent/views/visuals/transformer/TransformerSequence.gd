extends RefCounted

## A miniature, deterministic decoder for illustration. It has no trained parameters
## or access to a provider's tensors. Only the stream can supply a word for the exit.
## The same pieces, vectors and causal weights drive all views of the sequence.
const CAPACITY := 14
const HEADS := 3
const LAYERS := 6
const BINS := 48
# A triangular row contains one query and all the keys it can read.
const PAIRS := CAPACITY * (CAPACITY + 1) >> 1
const INPUT_LIMIT := 512
const PIECE_LIMIT := 24

var pieces: Array[String] = []
var spaces := PackedByteArray()
var truncated := false
var embeddings := PackedVector4Array()
var attention := PackedVector4Array()
var links := PackedVector4Array()
var history := PackedVector4Array()
var layers := PackedVector4Array()
var entropy := 0.0
var context := Vector4.ZERO
var spectrum := PackedFloat32Array()
var position := 0
var emitted := 0
var query := -1


func _init() -> void:
	spaces.resize(CAPACITY)
	embeddings.resize(CAPACITY)
	attention.resize(CAPACITY)
	links.resize(PAIRS)
	history.resize(CAPACITY * LAYERS)
	layers.resize(LAYERS)
	spectrum.resize(BINS)
	pass


## After sending a multi-screen prompt the chat is scrolled to its end.
## Give the camera the final window, keeping the words in reading order.
## The overview still opens on the first window with its trailing ellipsis.
static func departure_window(prompt: String) -> String:
	if prompt.length() <= CAPACITY:
		return prompt
	var tail := prompt.right(INPUT_LIMIT)
	var parts := LocalTokenizer.split(tail, true)
	var remaining := CAPACITY
	for i in range(parts.size() - 1, -1, -1):
		if not parts[i].strip_edges().is_empty():
			remaining -= 1
			if remaining == 0:
				return "".join(parts.slice(i))
	return tail


## Whitespace separates words in the opening title without consuming a slot.
func reset(prompt: String) -> void:
	pieces.clear()
	spaces.fill(0)
	truncated = prompt.length() > INPUT_LIMIT
	position = 0
	emitted = 0
	var separated := false
	for piece in LocalTokenizer.split(prompt.left(INPUT_LIMIT), true):
		if piece.strip_edges().is_empty():
			separated = true
			continue
		if pieces.size() == CAPACITY:
			truncated = true
			break
		spaces[pieces.size()] = int(separated)
		pieces.append(piece.left(PIECE_LIMIT))
		separated = false
	# An image-only turn still has a position at which to start decoding.
	if pieces.is_empty():
		pieces.append("…")
	rebuild()
	pass


## A stream boundary can split a word. A continuation replaces its partial
## spelling in place, so the window still contains the original text in order.
func append_batch(batch: PackedStringArray, continuation: bool) -> void:
	if batch.is_empty():
		return
	if continuation and emitted > 0:
		pieces.pop_back()
		emitted -= 1
	for piece in batch:
		if pieces.size() == CAPACITY:
			pieces.pop_front()
			position += 1
		pieces.append(piece.left(PIECE_LIMIT))
	emitted = mini(emitted + batch.size(), CAPACITY)
	rebuild()
	pass


## Repeated pieces share an embedding. Position is applied separately to Q and K.
func rebuild() -> void:
	embeddings.fill(Vector4.ZERO)
	for i in pieces.size():
		var key := LocalTokenizer.stable_token_id(pieces[i])
		embeddings[i] = vector_for(key)
	mix_context()
	focus(pieces.size() - 1)
	pass


static func vector_for(key: int) -> Vector4:
	var t := float(key)
	return Vector4(sin(t * 0.517), cos(t * 1.291), sin(t * 2.137), cos(t * 3.719)).normalized()


static func rotate_pair(v: Vector4, radians: float) -> Vector4:
	var a := Vector2(v.x, v.y).rotated(radians)
	var b := Vector2(v.z, v.w).rotated(radians * 0.17)
	return Vector4(a.x, a.y, b.x, b.y)


static func row(index: int) -> int:
	return index * (index + 1) >> 1


## Each depth reads only the previous depth. Keep the first attention map for
## the strands and all six residuals so a change of focus needs no new prefill.
func mix_context() -> void:
	links.fill(Vector4.ZERO)
	history.fill(Vector4.ZERO)
	var states := embeddings.duplicate()
	var keys := PackedVector4Array()
	var scores := PackedFloat32Array()
	keys.resize(CAPACITY)
	scores.resize(CAPACITY)
	for depth in LAYERS:
		var mixed := states.duplicate()
		for head in HEADS:
			var rate := 0.51 + head * 0.83 + depth * 0.09
			for i in pieces.size():
				keys[i] = rotate_pair(states[i], (position + i) * rate)
			for target in pieces.size():
				var q := rotate_pair(keys[target], 1.2 * head + 0.32 * depth)
				var total := 0.0
				for i in target + 1:
					scores[i] = exp(2.8 * q.dot(keys[i]))
					total += scores[i]
				var value := Vector4.ZERO
				for i in target + 1:
					var weight := scores[i] / total
					if depth == 0:
						links[row(target) + i][head] = weight
					value += states[i] * weight
				# Rotate each head's values onto a different pair of axes.
				# Reapplying the same projection would wash out earlier differences.
				if (depth + head) % 3 == 1:
					value = Vector4(value.y, value.w, -value.x, -value.z)
				elif (depth + head) % 3 == 2:
					value = Vector4(value.z, -value.x, value.w, -value.y)
				mixed[target] += rotate_pair(value, 1.3 * head - depth * 0.56) * (0.94 if depth == 0 else 0.41)
		for i in pieces.size():
			var state := mixed[i].normalized()
			var wide := rotate_pair(state, 0.81 + depth * 0.58)
			var update := Vector4(tanh(wide.z * 2.0), tanh(wide.x), tanh(wide.w), tanh(wide.y * 2.0))
			states[i] = (state + 0.51 * update).normalized()
			history[i * LAYERS + depth] = states[i]
	pass


## Anonymous scores shape the light before any reply arrives. They never
## identify or substitute a word for the real response.
func focus(index: int) -> void:
	query = clampi(index, 0, pieces.size() - 1)
	attention.fill(Vector4.ZERO)
	# Carry a low-frequency trace of the entire visible prefix through the
	# projection, even when two queries land near the same last-layer state.
	var trace := Vector4.ZERO
	for i in query + 1:
		attention[i] = links[row(query) + i]
		trace += rotate_pair(embeddings[i], (position + i) * 2.41) + embeddings[i] * 0.53
	trace /= sqrt(query + 1)
	context = Vector4(tanh(trace.x), tanh(trace.y), tanh(trace.z), tanh(trace.w))
	for i in LAYERS:
		layers[i] = history[query * LAYERS + i]
	var mass := 0.0
	for i in BINS:
		spectrum[i] = exp(4.0 * layers[-1].dot(vector_for(137 + 37 * i)))
		mass += spectrum[i]
	entropy = 0.0
	for i in BINS:
		spectrum[i] /= mass
		entropy -= spectrum[i] * log(spectrum[i])
	entropy /= log(BINS)
	pass
