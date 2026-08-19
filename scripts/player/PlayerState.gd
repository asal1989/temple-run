extends Node
class_name PlayerState
## The runner's movement state machine.
##
## State names deliberately mirror the animation set in
## `data/design_reference.md` (run / jump / slide / fall / death), so Phase 11
## can bind an AnimationPlayer straight to `state_changed` without a
## translation table.
##
## This node holds *what* state the player is in and how long they have been in
## it. It does not apply physics — PlayerController reads the state and decides
## the velocity. Keeping the two apart is what stops PlayerController turning
## into the monolith the project brief warns against.

enum State { RUN, JUMP, FALL, SLIDE, DEAD }

signal state_changed(new_state: State, previous_state: State)

var current: State = State.RUN
var _elapsed: float = 0.0


func _process(delta: float) -> void:
	_elapsed += delta


## Seconds spent in the current state.
func time_in_state() -> float:
	return _elapsed


func change_to(next: State) -> void:
	if next == current:
		return
	var previous: State = current
	current = next
	_elapsed = 0.0
	state_changed.emit(current, previous)


func is_airborne() -> bool:
	return current == State.JUMP or current == State.FALL


func is_sliding() -> bool:
	return current == State.SLIDE


func is_dead() -> bool:
	return current == State.DEAD


## True while the player may still steer. Phase 5 flips this off on death.
func accepts_input() -> bool:
	return current != State.DEAD


func state_name() -> String:
	return State.keys()[current]
