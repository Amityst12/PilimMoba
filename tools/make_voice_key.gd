extends SceneTree
## Makes the pair of keys for approving voice lines:
##   godot --headless --path . --script tools/make_voice_key.gd [-- file]
## The private half goes to the user folder (or to `file`) and has to stay secret; the public half is printed and belongs into
## core/VoiceSeal.gd. A key that is there already stays: with a new one, every line would have to be approved again.

func _init() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var file: String = arguments[0] if not arguments.is_empty() else "user://voice_approver.key"
	var key := CryptoKey.new()
	if FileAccess.file_exists(file):
		key.load(file)
	else:
		key = Crypto.new().generate_rsa(2048)
		key.save(file)
	if not arguments.is_empty():
		key.save(file + ".pub", true)
	print(key.save_to_string(true))
	quit()
