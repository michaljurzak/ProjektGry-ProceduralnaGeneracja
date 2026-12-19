@tool
extends EditorScript

func _run() -> void:
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	if nodes.is_empty():
		push_warning("Select at least one node in the Scene dock first.")
		return

	var lines: PackedStringArray = []

	for node in nodes:
		lines.append("=== Node: %s (%s) ===" % [node.name, node.get_class()])
		if node.get_script() != null:
			lines.append("script: %s" % node.get_script().resource_path)

		for prop in node.get_property_list():
			var usage: int = prop.get("usage", 0)
			# Skip categories, groups, subgroups, and non-editor properties
			if usage & PROPERTY_USAGE_CATEGORY or usage & PROPERTY_USAGE_GROUP or usage & PROPERTY_USAGE_SUBGROUP:
				continue
			if not (usage & PROPERTY_USAGE_EDITOR):
				continue

			var prop_name: String = prop["name"]
			if prop_name == "script":
				continue

			var value = node.get(prop_name)
			lines.append("  %s = %s" % [prop_name, var_to_str(value)])

		lines.append("")

	var output := "\n".join(lines).strip_edges()
	print(output)
	DisplayServer.clipboard_set(output)
	print("Copied Inspector properties for %d node(s) to clipboard." % nodes.size())
