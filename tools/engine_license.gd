extends SceneTree
## Prints the Godot Engine's license and those of the parts it is made of, for the package (make_package.sh).


func _initialize() -> void:
	print("BEGIN LICENSE\nHaven is made with the Godot Engine.\n\n", Engine.get_license_text())
	for part: Dictionary in Engine.get_copyright_info():
		print("\n", part.name)
		for p: Dictionary in part.parts:
			for c: String in p.copyright:
				print("  (c) ", c)
			print("  License: ", p.license)
	var texts := Engine.get_license_info()
	for id: String in texts:
		print("\n--- ", id, " ---\n", texts[id])
	print("END LICENSE")
	quit()
