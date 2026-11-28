class_name Note
extends RefCounted
## One note in a level's chart: the moment it should be hit and what hits it.
##
## Minimal placeholder until the GDScript chart loader exists. input_id is a
## Variant so the same class works for keyboard levels (an int lane, 0-3) and
## gesture levels (a String sign name such as "Open_Palm"). It must match the
## input_id that InputRouter emits for the matching input.

## When the note should be hit, in song seconds (same clock as Conductor.song_time()).
var time: float = 0.0

## What hits this note: an int lane or a String sign name.
var input_id: Variant = null

## Set by HitJudge once the note has been hit or missed, so it is only judged once.
var judged: bool = false


# Lets notes be built in one line, e.g. Note.new(4.0, 2) or Note.new(4.0, "open_palm").
# Sign names are stored lowercase so they match the chart format ("open_palm")
# whatever case they were written in; MediaPipe reports "Open_Palm". Int lanes
# are stored unchanged.
func _init(note_time: float = 0.0, note_input_id: Variant = null) -> void:
	time = note_time
	if typeof(note_input_id) == TYPE_STRING or typeof(note_input_id) == TYPE_STRING_NAME:
		input_id = String(note_input_id).to_lower()
	else:
		input_id = note_input_id
