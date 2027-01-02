extends SceneTree


func _initialize() -> void:
	var profiler := preload("res://scripts/war_profiler.gd").new()
	quit(await profiler.run(self))
