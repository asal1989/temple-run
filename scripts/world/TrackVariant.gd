extends Resource
class_name TrackVariant
## One entry in the track generator's catalogue.
##
## Kept as a Resource rather than hard-coded in TrackManager so the mix can be
## retuned, and new pieces added, without touching code — and so each world from
## `data/design_reference.md` can ship its own catalogue later.

@export var id: StringName = &"straight"
@export var scene: PackedScene

## Relative likelihood of being chosen among all currently eligible variants.
@export_range(0.0, 20.0, 0.1) var weight: float = 1.0

## Not offered until the run has covered this distance, in metres. This is the
## main difficulty dial: corners and gaps stay out of the opening stretch.
@export var min_distance: float = 0.0

## Hard cap on how many of these may appear in a row. Stops the generator
## producing a spiral staircase of corners or a boringly long straight.
@export_range(1, 10) var max_consecutive: int = 2

## How many other pieces must be placed after this one before it can appear
## again. Used to space out the expensive or distinctive pieces.
@export_range(0, 10) var cooldown: int = 0

## Marks this piece as a corner. TrackManager keeps corners apart so the track
## never asks for two turns back to back, which is unreadable at speed.
@export var is_turn: bool = false
