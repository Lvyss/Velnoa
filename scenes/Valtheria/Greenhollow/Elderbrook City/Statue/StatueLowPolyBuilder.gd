@tool
class_name StatueLowPolyBuilder
extends EditorScript
## Game-ready ~30k-triangle low-poly statue builder + 2048x2048 high-poly PBR baker.
## Run via Godot Script Editor: File -> Run (Ctrl+Shift+X).
## Core mesh, QEM decimation, and high-poly baking logic lives in StatueLowPolyCore.gd.


func _run() -> void:
	var core := preload("StatueLowPolyCore.gd").new()
	core.build(true)
	EditorInterface.get_resource_filesystem().scan()
