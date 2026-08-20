extends CanvasLayer
class_name UIManager
## Owns every menu screen and which one is on top.
##
## Screens are children, all present from the start, shown/hidden rather than
## instantiated on demand - a screen holding live references to GameManager,
## ScoreManager and friends should not be built and torn down every time the
## player opens it. `push`/`pop` is a plain stack, so Settings opened from
## Pause returns to Pause, and Settings opened from the main menu returns
## there - the same screen, two different callers, no special-casing either.

signal screen_changed(screen_name: StringName)

@export var game_manager_path: NodePath
@export var score_manager_path: NodePath
@export var save_manager_path: NodePath

var _stack: Array[Control] = []
var _screens: Dictionary = {}
var game: GameManager
var score: ScoreManager


## _enter_tree(), not _ready(): notifications propagate _enter_tree() TOP DOWN
## (parent before children) but _ready() BOTTOM UP (children before parent).
## Every screen here is a child of this node and reads `game`/`score` from its
## own _ready() to wire up signals - if those fields were only set in this
## node's _ready(), every screen's _ready() would run first and see them
## still null. That silently broke HudScreen's run_ended connection: the
## screen never crashed, it just never heard about the run ending, so death
## never transitioned to the Game Over screen.
func _enter_tree() -> void:
	game = get_node_or_null(game_manager_path) as GameManager
	score = get_node_or_null(score_manager_path) as ScoreManager


func _ready() -> void:
	for child in get_children():
		if child is Control:
			_screens[StringName(child.name)] = child
			child.visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The run should not be moving under the main menu - GameManager's own
	# _ready() starts it running by default so a --quit-after smoke test still
	# works without a UI in the tree at all.
	if game != null and game._player != null:
		game._player.running = false
	push(&"MainMenu")


func has_screen(name: StringName) -> bool:
	return _screens.has(name)


func push(name: StringName) -> void:
	if not _screens.has(name):
		push_error("UIManager: no screen named '%s'." % name)
		return
	if not _stack.is_empty():
		_stack.back().visible = false
	var screen: Control = _screens[name]
	screen.visible = true
	if screen.has_method("on_shown"):
		screen.on_shown()
	_stack.append(screen)
	screen_changed.emit(name)


## Pops the top screen and shows whatever was under it. If the stack empties,
## nothing is shown - the caller (usually the HUD) is responsible for that
## being the correct end state, e.g. resuming gameplay.
func pop() -> void:
	if _stack.is_empty():
		return
	var top: Control = _stack.pop_back()
	top.visible = false
	if not _stack.is_empty():
		var screen: Control = _stack.back()
		screen.visible = true
		if screen.has_method("on_shown"):
			screen.on_shown()
		screen_changed.emit(StringName(screen.name))
	else:
		screen_changed.emit(&"")


## Clears the whole stack and shows one screen - used for "Home" buttons,
## where going back through five screens of history would be wrong.
func replace_all(name: StringName) -> void:
	for screen in _stack:
		screen.visible = false
	_stack.clear()
	push(name)


func current() -> StringName:
	return StringName(_stack.back().name) if not _stack.is_empty() else &""


func is_showing(name: StringName) -> bool:
	return not _stack.is_empty() and _stack.back().name == String(name)
