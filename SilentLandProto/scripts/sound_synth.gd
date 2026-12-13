extends Node
class_name SoundSynth

var _player: AudioStreamPlayer
var _gen: AudioStreamGenerator
var _pb: AudioStreamGeneratorPlayback
var _phase: float = 0.0
var _freq: float = 0.0
var _vol: float = 0.0
var _noise_mix: float = 0.0
var _timer: float = 0.0
const SAMPLE_RATE := 22050.0

func _ready() -> void:
	_gen = AudioStreamGenerator.new()
	_gen.mix_rate = SAMPLE_RATE
	_gen.buffer_length = 0.08
	_player = AudioStreamPlayer.new()
	_player.stream = _gen
	_player.volume_db = -8.0
	add_child(_player)
	_player.play()
	_pb = _player.get_stream_playback()

func play_tone(freq: float, duration: float, volume: float = 0.35, noise: float = 0.0) -> void:
	_freq = freq
	_timer = duration
	_vol = volume
	_noise_mix = noise

func play_click() -> void:
	play_tone(190.0, 0.06, 0.5, 0.45)

func play_explosion() -> void:
	play_tone(65.0, 0.45, 0.75, 0.85)

func play_flag() -> void:
	play_tone(520.0, 0.05, 0.25, 0.0)

func _process(delta: float) -> void:
	if _pb == null:
		return
	var frames := _pb.get_frames_available()
	if frames <= 0:
		return
	if _timer > 0.0:
		_timer = max(0.0, _timer - delta)
	var amp := _vol if _timer > 0.0 else 0.0
	for i in range(frames):
		var s := sin(_phase * TAU)
		if _noise_mix > 0.0:
			s = lerp(s, randf_range(-1.0, 1.0), _noise_mix)
		var sample := s * amp
		_pb.push_frame(Vector2(sample, sample))
		_phase = fmod(_phase + _freq / SAMPLE_RATE, 1.0)
