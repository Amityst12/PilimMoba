class_name Microphone
extends RefCounted
## Records a short line and cleans it up: no rumble, no silence around it, and the same loudness for everybody.

const RATE: int = 24000

var level: float = 0.0  # How loud it is right now, 0 to 1.
var seconds: float = 0.0
var stand_in: AudioStreamPlayback  # Tests play a file here instead of opening the real microphone.

var _heard := PackedFloat32Array()
var _rate: float = 48000.0


func start() -> bool:
	_heard.clear()
	level = 0.0
	seconds = 0.0
	if stand_in:
		_rate = AudioServer.get_mix_rate()
		return true
	if AudioServer.set_input_device_active(true) != OK:
		return false
	_rate = AudioServer.get_input_mix_rate()
	AudioServer.get_input_frames(AudioServer.get_input_frames_available())  # Heard before the start.
	return true


## Call this every frame while recording.
func listen(delta: float) -> void:
	var frames: PackedVector2Array
	if stand_in:
		frames = stand_in.mix_audio(1.0, int(_rate * delta))
		frames.resize(int(_rate * delta))  # Silence after its end.
	else:
		frames = AudioServer.get_input_frames(AudioServer.get_input_frames_available())
	level *= 0.8
	for frame: Vector2 in frames:
		var value: float = (frame.x + frame.y) * 0.5
		_heard.append(value)
		level = maxf(level, absf(value))
	seconds = _heard.size() / _rate


## The finished clip, or null when there was nothing to hear.
func stop() -> AudioStreamWAV:
	if stand_in == null:
		AudioServer.set_input_device_active(false)
	return polish(_heard, _rate)


static func polish(raw: PackedFloat32Array, rate: float) -> AudioStreamWAV:
	# Down to 24 kHz: everything above that range is taken away first, then the rumble below a voice.
	var step: float = rate / RATE
	var soften: float = clampf(1.0 - exp(-TAU * 9500.0 / rate), 0.0, 1.0)
	var first: float = 0.0
	var second: float = 0.0
	for i: int in range(raw.size()):
		first += soften * (raw[i] - first)
		second += soften * (first - second)
		raw[i] = second
	var sound := PackedFloat32Array()
	sound.resize(maxi(0, int((raw.size() - 1) / step)))
	var before: float = 0.0
	var clean: float = 0.0
	for i: int in range(sound.size()):
		var at: float = i * step
		var value: float = lerpf(raw[int(at)], raw[int(at) + 1], at - floorf(at))
		clean = 0.979 * (clean + value - before)
		before = value
		sound[i] = clean

	# Loudness in steps of 20 ms tells the voice from the room.
	var window: int = RATE / 50
	var loud := PackedFloat32Array()
	for start: int in range(0, sound.size() - window, window):
		var power: float = 0.0
		for i: int in range(start, start + window):
			power += sound[i] * sound[i]
		loud.append(sqrt(power / window))
	if loud.size() < 5:
		return null
	var sorted: PackedFloat32Array = loud.duplicate()
	sorted.sort()
	var top: float = sorted[int(sorted.size() * 0.95)]
	if top < 0.002:
		return null
	var gate: float = clampf(sorted[int(sorted.size() * 0.1)] * 2.5, top * 0.08, top * 0.4)
	var from: int = 0
	while loud[from] < gate:
		from += 1
	var upto: int = loud.size() - 1
	while loud[upto] < gate:
		upto -= 1
	var power: float = 0.0
	var voiced: int = 0
	for i: int in range(from, upto + 1):
		if loud[i] >= gate:
			power += loud[i] * loud[i]
			voiced += 1
	var gain: float = minf(0.17 / sqrt(power / voiced), 40.0)

	from = maxi(0, from * window - RATE / 16)
	upto = mini(sound.size(), (upto + 1) * window + RATE / 7)
	var data := PackedByteArray()
	data.resize((upto - from) * 2)
	for i: int in range(upto - from):
		var value: float = sound[from + i] * gain
		if absf(value) > 0.6:  # Shouting is rounded off instead of cut.
			value = signf(value) * (0.6 + 0.36 * tanh((absf(value) - 0.6) / 0.36))
		value *= minf(1.0, minf(i / 120.0, (upto - from - i) / 960.0))
		data.encode_s16(i * 2, int(value * 32767.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = data
	return clip
