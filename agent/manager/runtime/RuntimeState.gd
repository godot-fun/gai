class_name RuntimeState
extends RefCounted


## Set by request_stop() so the agent loop stops before starting another tool or turn.
var stop_requested: bool = false

## Cleared at turn_start. Keyed by stream kind so interleaved reasoning and content
## deltas keep appending to their respective Thinking and Agent entries.
var step_entries: Dictionary[String, ChatEntry] = {}

## Shared by the AI client and tools for this run. Cancelling interrupts in-flight work.
var cancel_scope: CancelScope = CancelScope.new()
