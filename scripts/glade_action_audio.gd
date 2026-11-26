extends AudioStreamPlayer2D

const MIX_RATE := 22050
const MIN_CUE_GAP_MS := 280
const REPEAT_GAP_MS := 950
const CUES: Array[StringName] = [&"clover_nibble", &"meal", &"leaf_rustle", &"mushroom_tap", &"tree_shake", &"flute"]
const FLUTE_NOTE_SECONDS := 0.25
const FLUTE_NOTES := [
	523.25, 659.25, 783.99, 659.25, 587.33, 659.25, 783.99, 0.0,
	659.25, 783.99, 1046.50, 783.99, 659.25, 587.33, 523.25, 0.0,
	392.00, 523.25, 659.25, 783.99, 880.00, 783.99, 659.25, 0.0,
	523.25, 587.33, 659.25, 783.99, 659.25, 587.33, 523.25, 0.0,
	659.25, 783.99, 659.25, 523.25, 587.33, 659.25, 783.99, 523.25,
]

static var _streams: Dictionary[StringName, AudioStreamWAV] = {}

var _last_play_ms := -MIN_CUE_GAP_MS
var _last_cue_ms: Dictionary[StringName, int] = {}
var flute_player: AudioStreamPlayer2D

func _ready() -> void:
	bus = &"SFX"
	max_polyphony = 1
	max_distance = 440.0
	attenuation = 1.4
	flute_player = AudioStreamPlayer2D.new()
	flute_player.name = "FlutePlayer"
	flute_player.bus = bus
	flute_player.max_polyphony = 1
	flute_player.max_distance = max_distance
	flute_player.attenuation = attenuation
	add_child(flute_player)
	for cue in CUES:
		if not _streams.has(cue):
			_streams[cue] = _make_cue(cue)

func play_cue(cue: StringName, world_position: Vector2) -> bool:
	if not can_process() or not _streams.has(cue):
		return false
	var player := flute_player if cue == &"flute" else self
	if player.playing:
		return false
	var now := Time.get_ticks_msec()
	if now - _last_play_ms < MIN_CUE_GAP_MS or now - _last_cue_ms.get(cue, -REPEAT_GAP_MS) < REPEAT_GAP_MS:
		return false
	_last_play_ms = now
	_last_cue_ms[cue] = now
	player.stream = _streams[cue]
	player.global_position = world_position
	player.play()
	return true

func on_prop_interaction(prop_kind: StringName, source: StringName, world_position: Vector2) -> void:
	if prop_kind == &"tree" and source == &"visitor":
		play_cue(&"tree_shake", world_position)
	elif prop_kind == &"tree" and source == &"resident":
		play_cue(&"leaf_rustle", world_position)
	elif prop_kind == &"mushroom":
		play_cue(&"mushroom_tap", world_position)

static func _make_cue(cue: StringName) -> AudioStreamWAV:
	var sample_count := roundi((FLUTE_NOTE_SECONDS * FLUTE_NOTES.size() if cue == &"flute" else 0.22) * MIX_RATE)
	var pcm := PackedByteArray()
	pcm.resize(sample_count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 259 + CUES.find(cue)
	var filtered_noise := 0.0
	for sample in sample_count:
		var seconds := float(sample) / MIX_RATE
		filtered_noise = lerpf(filtered_noise, rng.randf_range(-1.0, 1.0), 0.23)
		var wave := 0.0
		match cue:
			&"clover_nibble":
				wave = filtered_noise * 0.46 * (_pulse(seconds, 0.0, 0.055) + _pulse(seconds, 0.075, 0.06))
			&"meal":
				wave = (filtered_noise * 0.47 + sin(seconds * TAU * 140.0) * 0.09) * _pulse(seconds, 0.0, 0.12)
			&"leaf_rustle":
				wave = filtered_noise * 0.5 * (_pulse(seconds, 0.0, 0.13) + _pulse(seconds, 0.08, 0.13) * 0.7)
			&"mushroom_tap":
				var impact := sin(seconds * TAU * 234.0) + sin(seconds * TAU * 367.0) * 0.3
				wave = impact * 0.23 * _pulse(seconds, 0.0, 0.09)
			&"tree_shake":
				var creak := sin(seconds * TAU * 205.0) + sin(seconds * TAU * 293.0) * 0.24
				wave = (creak * 0.11 + filtered_noise * 0.09) * _pulse(seconds, 0.0, 0.22)
			&"flute":
				var note_index := mini(floori(seconds / FLUTE_NOTE_SECONDS), FLUTE_NOTES.size() - 1)
				var note_phase := fposmod(seconds, FLUTE_NOTE_SECONDS)
				var envelope := minf(1.0, note_phase / 0.025) * pow(1.0 - note_phase / FLUTE_NOTE_SECONDS, 1.6)
				var frequency: float = FLUTE_NOTES[note_index]
				if frequency > 0.0:
					wave = (sin(seconds * TAU * frequency) + sin(seconds * TAU * frequency * 2.0) * 0.22) * envelope * 0.16
		pcm.encode_s16(sample * 2, roundi(clampf(wave, -1.0, 1.0) * 32767.0))
	var cue_stream := AudioStreamWAV.new()
	cue_stream.format = AudioStreamWAV.FORMAT_16_BITS
	cue_stream.mix_rate = MIX_RATE
	cue_stream.data = pcm
	return cue_stream

static func _pulse(seconds: float, start: float, duration: float) -> float:
	var phase := (seconds - start) / duration
	if phase <= 0.0 or phase >= 1.0:
		return 0.0
	return smoothstep(0.0, 0.14, phase) * pow(1.0 - phase, 2.0)
