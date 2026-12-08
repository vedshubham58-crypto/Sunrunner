extends Node
var early: Node
var samples: Array = []
func _ready() -> void:
	process_priority = 100000
func _process(_d: float) -> void:
	samples.append(Time.get_ticks_usec() - early.t0)
