extends Node
var t0 := 0
var samples: Array = []
var late: Node
func _ready() -> void:
	process_priority = -100000
func _process(_d: float) -> void:
	t0 = Time.get_ticks_usec()
