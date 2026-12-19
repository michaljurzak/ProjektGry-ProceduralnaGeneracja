@tool ## Dana scena wybrana > file > run = eksport relacji nodow
extends EditorScript

const COLLAPSE_INSTANCED_SCENES: bool = true
const SHOW_INSTANCED_SCENE_PATH: bool = true

func _run() -> void:
	var root: Node = get_scene()
	if root == null:
		push_warning("No active scene open in the editor.")
		return

	var lines: PackedStringArray = []
	_collect_nodes(root, root, "", lines)

	var result: String = "\n".join(lines)
	DisplayServer.clipboard_set(result)
	print("Copied scene tree to clipboard:\n" + result)

func _collect_nodes(root: Node, node: Node, prefix: String, lines: PackedStringArray) -> void:
	var current_path: String = str(node.name) if prefix.is_empty() else prefix + "/" + str(node.name)
	var is_instanced_child: bool = node != root and not node.scene_file_path.is_empty()

	if prefix.is_empty():
		lines.append("%s (%s)" % [current_path, node.get_class()])
	elif is_instanced_child and SHOW_INSTANCED_SCENE_PATH:
		lines.append("%s [%s]" % [current_path, node.scene_file_path])
	elif is_instanced_child:
		lines.append("%s (instanced)" % current_path)
	else:
		lines.append(current_path)

	if COLLAPSE_INSTANCED_SCENES and is_instanced_child:
		return

	for child: Node in node.get_children():
		_collect_nodes(root, child, current_path, lines)
