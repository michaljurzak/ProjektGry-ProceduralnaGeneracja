@tool
extends EditorScript

func _run() -> void:
	var paths := EditorInterface.get_selected_paths()
	var tres_paths: PackedStringArray = []

	for path in paths:
		if path.get_extension().to_lower() == "tres":
			tres_paths.append(path)

	if tres_paths.is_empty():
		push_warning("Select at least one .tres file in the FileSystem dock first.")
		return

	var lines: PackedStringArray = []

	for path in tres_paths:
		var res := ResourceLoader.load(path)
		if res == null:
			lines.append("=== Resource: %s (FAILED TO LOAD) ===" % path)
			lines.append("")
			continue

		lines.append("=== Resource: %s (%s) ===" % [path, res.get_class()])
		if res.get_script() != null:
			lines.append("script: %s" % res.get_script().resource_path)

		for prop in res.get_property_list():
			var usage: int = prop.get("usage", 0)
			if usage & PROPERTY_USAGE_CATEGORY or usage & PROPERTY_USAGE_GROUP or usage & PROPERTY_USAGE_SUBGROUP:
				continue
			if not (usage & PROPERTY_USAGE_EDITOR):
				continue

			var prop_name: String = prop["name"]
			if prop_name in ["script", "resource_path", "resource_name", "resource_local_to_scene"]:
				continue

			var value = res.get(prop_name)
			lines.append("  %s = %s" % [prop_name, var_to_str(value)])

		lines.append("")

	var output := "\n".join(lines).strip_edges()
	print(output)
	DisplayServer.clipboard_set(output)
	print("Copied Inspector properties for %d .tres file(s) to clipboard." % tres_paths.size())
