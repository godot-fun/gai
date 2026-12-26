class_name AgentGoal
extends RefCounted

## Persistent-mode state of one session (see [GoalManager]).

## `active`, `complete`, or `blocked`. Empty until a persistent-mode run starts; complete and blocked stay until the next user message.
var status: String = ""
## Consecutive replies without a tool call.
var replies_without_tools: int = 0


func deep_clone() -> AgentGoal:
	var cloned := AgentGoal.new()
	cloned.status = status
	cloned.replies_without_tools = replies_without_tools
	return cloned
