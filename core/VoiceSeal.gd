class_name VoiceSeal
extends RefCounted
## The seal on voice lines. Only the person who approves them has the private key, in his own user folder and never in the
## game or in the repository. Every copy of the game knows the public half and believes nothing without the seal.
## `tools/make_voice_key.gd` makes a new pair.

const KEY_FILE: String = "user://voice_approver.key"
const PUBLIC: String = """-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAo3izVHE+YolU6W8JAdba
0qrbH54kosn4ZwShQSLnwcRqV/izx2/RcjFZMKeBahri6dLe46OcYcJhwhsSg8IS
eGFrAuxc5d31Q8kao8+Eatl8maRE+Mf2qTBcEkKRXoLgtqxzRPng6+VPODgGpnim
cyMp79TQBH0DGy9bMbthScV8OYYfzELp8Aw8kMCeZgKW34HHC6WFaS4Ftp1BYdWo
yI0pFexzrEp1cHLdQ1P2ArnR7D/RRrOkftKPe4fkNqfmRj3JdAxRxmQgcGcETXOo
4S7+A1G9Rn+0633Xee7pI0MnmAXkf0tmdbvOTjIuSh6aNRCFqHdFGhiinQFf4s2r
HwIDAQAB
-----END PUBLIC KEY-----
"""

static var _private: CryptoKey
static var _public: CryptoKey
static var _looked: bool = false


static func can_seal() -> bool:
	_look()
	return _private != null


## What is sealed about a line: which one it is, when it was approved and every byte of it. Empty data removes a line.
static func seal_line(key: String, time: int, data: PackedByteArray) -> PackedByteArray:
	return _seal(_line(key, time, data))


static func is_line(key: String, time: int, data: PackedByteArray, seal: PackedByteArray) -> bool:
	return _is_sealed(_line(key, time, data), seal)


## The answer to a question that somebody made up just now proves who is asking for the waiting lines.
static func answer(question: PackedByteArray) -> PackedByteArray:
	return _seal("pilim approver %s" % question.hex_encode())


static func is_answer(question: PackedByteArray, seal: PackedByteArray) -> bool:
	return question.size() == 32 and _is_sealed("pilim approver %s" % question.hex_encode(), seal)


static func fingerprint(data: PackedByteArray) -> String:
	return _digest(data).hex_encode()


static func _line(key: String, time: int, data: PackedByteArray) -> String:
	return "pilim voice %s %d %s" % [key, time, fingerprint(data) if not data.is_empty() else "removed"]


static func _digest(data: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	if not data.is_empty():
		hash.update(data)
	return hash.finish()


static func _seal(text: String) -> PackedByteArray:
	_look()
	return Crypto.new().sign(HashingContext.HASH_SHA256, _digest(text.to_utf8_buffer()), _private) if _private else PackedByteArray()


static func _is_sealed(text: String, seal: PackedByteArray) -> bool:
	_look()
	return seal.size() == 256 and _public != null and Crypto.new().verify(HashingContext.HASH_SHA256, _digest(text.to_utf8_buffer()), seal, _public)


static func _look() -> void:
	if _looked:
		return
	_looked = true
	_public = CryptoKey.new()
	var file: String = KEY_FILE
	var known: String = PUBLIC
	if OS.has_feature("editor"):  # Tests bring a pair of their own.
		var pair: String = String(NetworkManager.launch_options.get("voice-key", ""))
		known = FileAccess.get_file_as_string(pair + ".pub") if not pair.is_empty() else known
		file = pair if not pair.is_empty() else file
		if NetworkManager.launch_options.has("no-voice-key"):
			file = ""
	if _public.load_from_string(known, true) != OK:
		_public = null
		return
	if file.is_empty() or not FileAccess.file_exists(file):
		return
	var own := CryptoKey.new()
	if own.load(file) == OK and own.save_to_string(true).strip_edges() == _public.save_to_string(true).strip_edges():
		_private = own
