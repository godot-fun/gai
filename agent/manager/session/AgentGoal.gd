class_name AgentGoal
extends RefCounted

## Persistent-mode state of one session (see [GoalManager]).

## `active`, `complete`, or `blocked`. Empty outside a goal run.
var status: String = ""
## Consecutive empty replies. Codex blocks the goal after three.
var empty_replies: int = 0


func deep_clone() -> AgentGoal:
	var cloned := AgentGoal.new()
	cloned.status = status
	cloned.empty_replies = empty_replies
	return cloned
