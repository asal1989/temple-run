extends Node
## Autoloaded as `SaveManager`. Owns the one JSON file that survives between
## sessions.
##
## Deliberately dumb: it does not know what a mission or an upgrade level
## means, it only stores a Dictionary and writes it atomically. Every other
## system - ScoreManager, CoinManager, MissionManager, CharacterManager - reads
## its own slice out of `data` and writes back into it; SaveManager just
## guarantees that slice reaches disk safely.
##
## ## Atomic write
##
## Writing straight over the save file risks a half-written file if the app is
## killed mid-write - common on Android, where the OS can terminate a
## backgrounded process with no warning. The write instead goes to a temp file
## and is renamed over the real one; a rename is a single filesystem operation,
## so the save file is either the old version or the new one, never a
## truncated mix of both.

signal loaded
signal saved

const SAVE_PATH := "user://save.json"
const TEMP_PATH := "user://save.json.tmp"
const SAVE_VERSION := 1

## Values used the first time the game ever runs, or if the save file is
## unreadable. Kept in one place so every system's "what if this is new" logic
## reads the same defaults.
const DEFAULTS := {
	"version": SAVE_VERSION,
	"coins": 0,
	"gems": 0,
	"high_score": 0,
	"best_distance": 0.0,
	"characters": {"unlocked": ["explorer"], "selected": "explorer"},
	"upgrades": {"speed": 0, "coin_magnet": 0, "shield_duration": 0,
		"jump_power": 0, "score_multiplier": 0},
	"missions": {},
	"daily_reward": {"streak": 0, "last_claimed_unix": 0},
	"settings": {"music_volume": 0.8, "sfx_volume": 1.0, "show_touch_buttons": true},
}

var data: Dictionary = {}
## True once a load has been attempted, so nothing accidentally saves the
## in-memory defaults over a real file that just has not loaded yet.
var _ready_to_save: bool = false
## Batches saves that happen in the same frame - a mission and the coin total
## it just completed both changing at once should still hit disk once.
var _save_queued: bool = false


func _ready() -> void:
	load_data()


# --- public API -----------------------------------------------------------

func load_data() -> void:
	data = DEFAULTS.duplicate(true)
	_ready_to_save = true

	if not FileAccess.file_exists(SAVE_PATH):
		loaded.emit()
		return

	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("SaveManager: could not open %s (%s); using defaults." %
			[SAVE_PATH, error_string(FileAccess.get_open_error())])
		loaded.emit()
		return

	var text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("SaveManager: save file was not valid JSON; using defaults.")
		loaded.emit()
		return

	_merge_with_defaults(parsed)
	loaded.emit()


## Merges the loaded dictionary onto a fresh copy of the defaults, key by key,
## rather than trusting the file wholesale. A save from an older version that
## predates a new field would otherwise leave that field missing entirely and
## crash the first system that reads it.
func _merge_with_defaults(loaded_data: Dictionary) -> void:
	for key in DEFAULTS.keys():
		if not loaded_data.has(key):
			continue
		var default_value: Variant = DEFAULTS[key]
		var loaded_value: Variant = loaded_data[key]
		if typeof(default_value) == TYPE_DICTIONARY and typeof(loaded_value) == TYPE_DICTIONARY:
			var merged: Dictionary = default_value.duplicate(true)
			for sub_key in loaded_value.keys():
				# A sub-key the template does not define - "missions" and
				# "powerup_stock" are keyed by ids only known at runtime, not
				# fixed at compile time - has nothing to coerce against.
				# Coercing it against a missing (Nil) default previously threw
				# every one of those values away on the very next load, which
				# is how a completed mission's stored {"completed": true}
				# turned into a bare null the moment the game restarted.
				if default_value.has(sub_key):
					merged[sub_key] = _coerce(default_value[sub_key], loaded_value[sub_key])
				else:
					merged[sub_key] = loaded_value[sub_key]
			data[key] = merged
		else:
			data[key] = _coerce(default_value, loaded_value)


## JSON has no int type - every number round-trips through JSON.parse_string()
## as a float, so a strict typeof() match would silently discard every saved
## int field (coins, high_score, every upgrade level) back to its default on
## the very next load. Numbers are coerced to the default's type; anything
## else still has to match exactly, so a genuinely corrupted field (a string
## where an array belongs) still falls back to the default instead of
## propagating a bad value into gameplay.
func _coerce(default_value: Variant, loaded_value: Variant) -> Variant:
	var d_type: int = typeof(default_value)
	var l_type: int = typeof(loaded_value)
	if d_type == l_type:
		return loaded_value
	var numeric := [TYPE_INT, TYPE_FLOAT]
	if d_type in numeric and l_type in numeric:
		return int(loaded_value) if d_type == TYPE_INT else float(loaded_value)
	return default_value


## Requests a save on the next idle frame. Prefer this over save_now() for
## anything triggered by gameplay, so rapid-fire changes coalesce into one
## write instead of one per change.
func request_save() -> void:
	if _save_queued:
		return
	_save_queued = true
	# A one-shot connection to the tree's own frame signal rather than
	# call_deferred(): functionally the same "run this once, soon" batching,
	# but tied to a signal that is simple to wait on from a test, whereas the
	# engine's internal deferred-call queue gave no observable way to confirm
	# it had actually flushed.
	get_tree().process_frame.connect(_flush_save, CONNECT_ONE_SHOT)


func _flush_save() -> void:
	_save_queued = false
	save_now()


func save_now() -> void:
	if not _ready_to_save:
		push_warning("SaveManager: save_now() called before load_data(); refusing to overwrite.")
		return

	data["version"] = SAVE_VERSION
	var json_text: String = JSON.stringify(data, "\t")

	var temp := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if temp == null:
		push_error("SaveManager: could not open temp file (%s)." %
			error_string(FileAccess.get_open_error()))
		return
	temp.store_string(json_text)
	temp.flush()
	temp.close()

	var err: Error = DirAccess.rename_absolute(
		ProjectSettings.globalize_path(TEMP_PATH), ProjectSettings.globalize_path(SAVE_PATH))
	if err != OK:
		push_error("SaveManager: rename to %s failed (%s)." % [SAVE_PATH, error_string(err)])
		return
	saved.emit()


## Wipes all progress back to defaults and saves immediately. Used by a
## Settings screen "reset progress" action, never called automatically.
func reset_all() -> void:
	data = DEFAULTS.duplicate(true)
	save_now()
