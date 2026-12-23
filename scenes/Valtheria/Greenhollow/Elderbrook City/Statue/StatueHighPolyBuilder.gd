@tool
class_name StatueHighPolyBuilder
extends EditorScript
## High-poly procedural statue builder matching the 5-view weeping/hooded figure reference.
## Run via Godot Script Editor: File -> Run (Ctrl+Shift+X).
## Core mesh & material sculpting lives in StatueHighPolyCore.gd so it works both in Editor & CLI.


func _run() -> void:
	var core := preload("StatueHighPolyCore.gd").new()
	core.build(true)
	EditorInterface.get_resource_filesystem().scan()
