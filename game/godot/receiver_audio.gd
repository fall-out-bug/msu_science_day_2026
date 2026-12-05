extends AudioStreamPlayer

# Each part has one stream for each ear, all on the same native transport.
const TRACKS := [
	preload("res://assets/audio/receiver/pedal-l.ogg"),
	preload("res://assets/audio/receiver/pedal-r.ogg"),
	preload("res://assets/audio/receiver/answer-l.ogg"),
	preload("res://assets/audio/receiver/answer-r.ogg"),
	preload("res://assets/audio/receiver/upper-l.ogg"),
	preload("res://assets/audio/receiver/upper-r.ogg"),
]
const LOCKED_PANS := [-0.21, 0.23, 0.06]
const VOICE_COUNT := 3

var _mix := AudioStreamSynchronized.new()
var _gains := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _targets := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


func _ready() -> void:
	_mix.stream_count = TRACKS.size()
	for index in range(TRACKS.size()):
		var clip := TRACKS[index].duplicate() as AudioStreamOggVorbis
		clip.loop = true
		_mix.set_sync_stream(index, clip)
		_mix.set_sync_stream_volume(index, -INF)
	stream = _mix
	set_process(false)


func begin() -> void:
	stop()
	AudioServer.lock()
	for voice in range(VOICE_COUNT):
		_gains[voice] = Vector2.ZERO
		_targets[voice] = Vector2.ZERO
		_mix.set_sync_stream_volume(2 * voice, -INF)
		_mix.set_sync_stream_volume(2 * voice + 1, -INF)
	AudioServer.unlock()
	play()
	set_process(true)


func end() -> void:
	stop()
	set_process(false)


func tune(strengths: PackedFloat32Array, pans: PackedFloat32Array, found_mask: int) -> void:
	if strengths.size() != VOICE_COUNT or pans.size() != VOICE_COUNT:
		return
	for voice in range(VOICE_COUNT):
		var found := (found_mask & (1 << voice)) != 0
		var gain := 1.0 if found else 0.85 * pow(clampf(strengths[voice], 0.0, 1.0), 1.35)
		var pan: float = LOCKED_PANS[voice] if found else 0.84 * clampf(pans[voice], -1.0, 1.0)
		_targets[voice] = gain * Vector2(sqrt(0.5 * (1.0 - pan)), sqrt(0.5 * (1.0 + pan)))


func _process(delta: float) -> void:
	var fraction := 1.0 - exp(-delta / 0.065)
	AudioServer.lock()
	for voice in range(VOICE_COUNT):
		var gain := _gains[voice].lerp(_targets[voice], fraction)
		_gains[voice] = gain
		_mix.set_sync_stream_volume(2 * voice, linear_to_db(gain.x))
		_mix.set_sync_stream_volume(2 * voice + 1, linear_to_db(gain.y))
	AudioServer.unlock()
