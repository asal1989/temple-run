extends RefCounted
class_name GameConfig
## Global tuning values shared by every gameplay system.
##
## A `class_name` rather than an autoload, on purpose: constants on a named
## class resolve at parse time, so they can be used as `@export` defaults
## (`@export var length: float = GameConfig.SEGMENT_LENGTH`). Autoload
## singletons only exist at runtime and would fail there. Runtime *state*
## belongs in the GameManager autoload added in Phase 9 — this file stays
## data-only so no system depends on another to read a tuning number.

# --- Lanes -------------------------------------------------------------------

const LANE_COUNT: int = 3
## Index of the middle lane. Lanes are 0 = left, 1 = centre, 2 = right.
const LANE_CENTER: int = 1
## Distance in metres between the centre of two neighbouring lanes.
const LANE_WIDTH: float = 2.4

# --- Track -------------------------------------------------------------------

## Length in metres of one track segment along -Z.
const SEGMENT_LENGTH: float = 24.0
## Walkable width of the runnable path in metres.
const TRACK_WIDTH: float = 9.0

# --- Player ------------------------------------------------------------------

## Metres per second the player runs at the start of a run.
const BASE_FORWARD_SPEED: float = 12.0
## Downward acceleration. Higher than real gravity so jumps feel snappy (Phase 3).
const GRAVITY: float = 28.0

# --- Collision layer bitmasks (mirrors [layer_names] in project.godot) --------

const MASK_WORLD: int = 1 << 0
const MASK_PLAYER: int = 1 << 1
const MASK_OBSTACLE: int = 1 << 2
const MASK_COLLECTIBLE: int = 1 << 3
const MASK_ENEMY: int = 1 << 4
const MASK_CAMERA_BLOCKER: int = 1 << 5


## Converts a lane index into its world X position.
static func lane_to_x(lane: int) -> float:
	return float(lane - LANE_CENTER) * LANE_WIDTH


## Clamps an arbitrary integer to a valid lane index.
static func clamp_lane(lane: int) -> int:
	return clampi(lane, 0, LANE_COUNT - 1)
