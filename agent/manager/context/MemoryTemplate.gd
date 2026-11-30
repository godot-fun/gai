class_name MemoryTemplate
extends RefCounted

## The blank memory files a fresh install starts from, written once by [MemoryManager] and owned by the user
## and the maintenance agent afterwards.
##
## They are code rather than shipped files: memory is per-machine user data, so the app dir must not carry a
## copy that a clone, an upgrade, or a git merge could overwrite or leak. Every template declares the same
## front matter the generated index reads, so it is valid memory the moment it is written, and its body is
## the skeleton it keeps — headings and fields, no content.

const USER := """---
name: user
description: Records stable identity, communication, working preferences, principles, and safety boundaries. Read for personalization, judgment, or a safety boundary; replace an entry only when a new statement supersedes it.
---

# User

> Stable facts and rules about the user. Replace an entry when a new statement supersedes it. The current task belongs in `focus.md`.

## Memory Metadata

- Updated:
- Source:
- Confidence:

## Basic Information

- Name:
- Identity:
- Primary responsibilities:
- Current environment:

## Communication

- Preferred language:
- Communication style:

## Working Preferences

## Principles

## Safety Boundaries
"""

const FOCUS := """---
name: focus
description: Records the current task, stage, next action, and blockers by workspace. Read when continuing or resuming work, and update only the section matching the current workspace.
---

# Focus

> Current work grouped by workspace. Update only the matching workspace section; never use another workspace's section as the current task.

<!-- One section per workspace:
## Workspace: C:/absolute/path

- Updated:
- Current task:
- Current stage:
- Known conditions:
- Currently validating:
- Next step:
- Blockers:
-->
"""

const GOALS := """---
name: goals
description: Records goals that still hold across tasks, with priority, status, and completion criteria. Read when planning or choosing what matters; replace an entry when the goal changes, and move it to Completed when it is done.
---

# Goals

> Goals that still hold across tasks. Store status, priority, and completion criteria. The next step of the active task belongs in `focus.md`. A deadline, when one exists, is a `Due` field on the goal.

## Long-Term Goals

## Current Goals

<!-- Example:
### Goal Name
- Status: In progress
- Priority: High
- Completion criteria:
- Due:
- Updated: YYYY-MM-DD
- Source: User / file path / URL
- Confidence: Confirmed / Inferred / Unverified
-->

## Paused Goals

## Completed Goals
"""

const EXPERIENCES := """---
name: experiences
description: Records events that already happened, with their outcome. Read when a similar situation has occurred before. Append a new entry; do not rewrite older entries. When a lesson becomes a standing rule, move that rule to user.md and leave a pointer here.
---

# Experiences

> What already happened. Append a new entry and leave older entries unchanged. Do not store conversation transcripts. When a lesson becomes a standing rule, write the rule in `user.md` and leave only a pointer in the entry.

<!-- Example:
## YYYY-MM-DD: Event Name

- Context:
- What happened:
- Outcome:
- Related files:
- Rule:
- Updated: YYYY-MM-DD
- Source: User / file path / URL
- Confidence: Confirmed / Inferred / Unverified
-->
"""

const RELATIONSHIPS := """---
name: relationships
description: Records people, teams, and organizations that still matter across tasks. Read when a task involves a known person, role, or collaboration; replace an entry when the relationship changes.
---

# Relationships

> People, teams, and organizations that still matter across tasks. Replace an entry when a new statement supersedes it.

## People

<!-- Example:
### Name
- Identity:
- Relationship to me:
- Communication preferences:
- Related projects:
- Updated: YYYY-MM-DD
- Source: User / file path / URL
- Confidence: Confirmed / Inferred / Unverified
-->

## Teams and Organizations

<!-- Use the same Updated / Source / Confidence fields for each entry. -->
"""

## File name → the blank file a fresh install writes. The order is load-bearing — it is both the order they
## are written in
## and the order the generated index lists them in — so it runs from what shapes every turn to what is read
## for a narrower situation: who the user is and how to talk to them, what the task is now, what outlives the
## task, the lessons already learned, and finally the people and teams a task may involve.
## Global memory is loaded before workspace memory so stable identity and rules establish the baseline
## before project-specific context is applied.
const GLOBAL_FILE_ORDER: Array[String] = [
	"user.md",
	"goals.md",
	"relationships.md",
]

const WORKSPACE_FILE_ORDER: Array[String] = [
	"focus.md",
	"experiences.md",
]

## Explicit semantic order used when files are written and shown in the memory index.
## Keep this separate from [constant FILES]: Dictionary iteration order is not a sorting contract.
const FILE_ORDER: Array[String] = GLOBAL_FILE_ORDER + WORKSPACE_FILE_ORDER

const FILES: Dictionary[String, String] = {
	"user.md": USER,
	"goals.md": GOALS,
	"relationships.md": RELATIONSHIPS,
	"focus.md": FOCUS,
	"experiences.md": EXPERIENCES,
}
