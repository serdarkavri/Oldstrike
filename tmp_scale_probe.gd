extends SceneTree


func _init() -> void:
	var packed := load("res://assets/characters/arms.glb") as PackedScene
	var inst := packed.instantiate()
	_walk(inst, 0)
	quit()


func _walk(node: Node, depth: int) -> void:
	if node is Node3D:
		var n := node as Node3D
		print("  ".repeat(depth), n.name, " scale=", n.scale, " pos=", n.position)
	for child in node.get_children():
		_walk(child, depth + 1)
