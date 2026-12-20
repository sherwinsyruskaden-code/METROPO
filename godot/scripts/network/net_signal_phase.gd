class_name NetSignalPhase
extends RefCounted
## A static phase: the signal groups that may be green together. Definition
## only; there is no duration, ordering logic or controller in Phase 2.

var id: String = ""
var name: String = ""
var green_group_ids: Array[String] = []
