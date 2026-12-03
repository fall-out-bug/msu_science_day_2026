extends Node

signal listening_started
signal listening_finished

const ReceiverAudio := preload("res://receiver_audio.gd")
const AIR := preload("res://assets/audio/night-air.ogg")
const THEME := preload("res://assets/audio/night-theme.ogg")
const MOUNT := preload("res://assets/audio/eyepiece-in.ogg")
const DRIVE := preload("res://assets/audio/terrace-drive.wav")
const RELEASE := preload("res://assets/audio/eyepiece-out.ogg")
const TURN := preload("res://assets/audio/focus-turn.ogg")
const LOCK := preload("res://assets/audio/focus-lock.ogg")
const SPECTRUM := preload("res://assets/audio/ic5332-id38-nocturne.wav")
const ETUDE := preload("res://assets/audio/ngc5023-edge-on-fm-room.wav")
const TURN_INTERVAL_MSEC := 90

var _air: AudioStreamPlayer
var _theme: AudioStreamPlayer
var _mount: AudioStreamPlayer
var _turn: AudioStreamPlayer
var _drive: AudioStreamPlayer
var _drive_speed := 0.0
var _lock: AudioStreamPlayer
var _listening: AudioStreamPlayer
var _receiver: ReceiverAudio
var _outdoor_mix := 0.0
var _outdoor_fade: Tween
var _sound_fade: Tween
var _view_fade: Tween
var _listening_fade: Tween
var _receiver_fade: Tween
var _muted := false
var _at_eyepiece := false
var _sound := 0.0
var _eyepiece_mix := 0.0
var _listening_mix := 0.0
var _receiver_mix := 0.0
var _listening_active := false
var _receiver_active := false
var _last_turn_msec := -TURN_INTERVAL_MSEC


func _ready() -> void:
	_air = _loop_player("RoomAir", AIR)
	_theme = _loop_player("Theme", THEME)
	_mount = _player("EyepieceMount", MOUNT)
	_turn = _player("FocusTurn", TURN)
	var motor := DRIVE.duplicate() as AudioStreamWAV
	motor.loop_mode = AudioStreamWAV.LOOP_FORWARD
	motor.loop_end = roundi(motor.get_length() * motor.mix_rate)
	_drive = _player("TerraceDrive", motor)
	_lock = _player("FocusLock", LOCK)
	_listening = _player("Listening", SPECTRUM)
	_listening.finished.connect(stop_listening)
	_receiver = ReceiverAudio.new()
	_receiver.name = "Receiver"
	add_child(_receiver)
	_eyepiece_mix = float(_at_eyepiece)
	_apply_mix()
	_air.play()
	_theme.play()
	if _muted:
		_finish_mute()
	else:
		_fade_sound(1.0, 0.95)


func set_drive_speed(value: float) -> void:
	_drive_speed = value
	_drive.pitch_scale = 0.65 + 0.35 * value
	_drive.volume_db = linear_to_db(maxf(_sound * value * 0.20, 0.0001))
	if value <= 0.0 or _muted:
		_drive.stop()
	elif not _drive.playing:
		_drive.play()


func set_outdoors(active: bool) -> void:
	if _outdoor_fade:
		_outdoor_fade.kill()
	_outdoor_fade = create_tween().set_trans(Tween.TRANS_SINE)
	_outdoor_fade.tween_method(_set_outdoor_mix, _outdoor_mix, float(active), 0.8)


func _set_outdoor_mix(value: float) -> void:
	_outdoor_mix = value
	_apply_mix()


func set_eyepiece(active: bool) -> void:
	if _at_eyepiece == active:
		return
	_at_eyepiece = active
	if not is_node_ready():
		return
	if _view_fade != null:
		_view_fade.kill()
	_view_fade = create_tween().set_trans(Tween.TRANS_SINE)
	_view_fade.tween_method(_set_eyepiece_mix, _eyepiece_mix, float(active), 0.7)
	if not active:
		stop_listening()
	if _muted:
		return
	_turn.stop()
	_lock.stop()
	_mount.stream = MOUNT if active else RELEASE
	_mount.play()


func focus_tick() -> void:
	if _muted or not _at_eyepiece or not is_node_ready() or _listening_active or _receiver_active:
		return
	var now := Time.get_ticks_msec()
	if now - _last_turn_msec < TURN_INTERVAL_MSEC:
		return
	_last_turn_msec = now
	_turn.play()


func focus_found() -> void:
	if _muted or not _at_eyepiece or not is_node_ready() or _listening_active or _receiver_active:
		return
	_turn.stop()
	_lock.play()


func play_spectrum() -> void:
	_play_listening_clip(SPECTRUM)


func play_etude() -> void:
	_play_listening_clip(ETUDE)


func stop_listening() -> void:
	if not _listening_active:
		return
	_listening_active = false
	_listening.stop()
	_fade_under_listening(0.0, 0.46)
	listening_finished.emit()


func start_receiver() -> void:
	if not is_node_ready() or _receiver_active:
		return
	stop_listening()
	_turn.stop()
	_lock.stop()
	_receiver_active = true
	_receiver.begin()
	_fade_receiver(1.0, 0.30)


func update_receiver(
	strengths: PackedFloat32Array, pans: PackedFloat32Array, found_mask: int
) -> void:
	if _receiver_active:
		_receiver.tune(strengths, pans, found_mask)


func stop_receiver() -> void:
	if not _receiver_active:
		return
	_receiver_active = false
	_fade_receiver(0.0, 0.20)
	_receiver_fade.tween_callback(_receiver.end)


func set_muted(value: bool) -> void:
	if _muted == value:
		return
	_muted = value
	if not is_node_ready():
		return
	set_drive_speed(_drive_speed)
	if value:
		_fade_sound(0.0, 0.14)
		_sound_fade.tween_callback(_finish_mute)
	else:
		_air.stream_paused = false
		_theme.stream_paused = false
		_fade_sound(1.0, 0.32)


func _finish_mute() -> void:
	_air.stream_paused = true
	_theme.stream_paused = true
	_mount.stop()
	_turn.stop()
	_lock.stop()
	stop_listening()


func _fade_sound(target: float, seconds: float) -> void:
	if _sound_fade != null:
		_sound_fade.kill()
	_sound_fade = create_tween().set_trans(Tween.TRANS_SINE)
	_sound_fade.tween_method(_set_sound, _sound, target, seconds)


func _play_listening_clip(clip: AudioStreamWAV) -> void:
	if _muted or not _at_eyepiece or not is_node_ready() or _listening_active or _receiver_active:
		return
	_turn.stop()
	_lock.stop()
	_listening_active = true
	_fade_under_listening(1.0, 0.28)
	if _listening.stream != clip:
		_listening.stream = clip
	_listening.play()
	listening_started.emit()


func _fade_under_listening(target: float, seconds: float) -> void:
	if _listening_fade != null:
		_listening_fade.kill()
	_listening_fade = create_tween().set_trans(Tween.TRANS_SINE)
	_listening_fade.tween_method(_set_listening_mix, _listening_mix, target, seconds)


func _fade_receiver(target: float, seconds: float) -> void:
	if _receiver_fade != null:
		_receiver_fade.kill()
	_receiver_fade = create_tween().set_trans(Tween.TRANS_SINE)
	_receiver_fade.tween_method(_set_receiver_mix, _receiver_mix, target, seconds)


func _player(player_name: String, clip: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.stream = clip
	add_child(player)
	return player


func _loop_player(player_name: String, clip: AudioStreamOggVorbis) -> AudioStreamPlayer:
	var looping_clip := clip.duplicate() as AudioStreamOggVorbis
	looping_clip.loop = true
	return _player(player_name, looping_clip)


func _set_sound(value: float) -> void:
	_sound = value
	_apply_mix()


func _set_eyepiece_mix(value: float) -> void:
	_eyepiece_mix = value
	_apply_mix()


func _set_listening_mix(value: float) -> void:
	_listening_mix = value
	_apply_mix()


func _set_receiver_mix(value: float) -> void:
	_receiver_mix = value
	_apply_mix()


func _apply_mix() -> void:
	var level := linear_to_db(maxf(_sound, 0.0001))
	_air.volume_db = (
		level
		+ 1.5 * _outdoor_mix
		- 6.0 * _eyepiece_mix
		- 10.0 * _listening_mix
		- 23.0 * _receiver_mix
	)
	_theme.volume_db = (
		level
		- 2.5 * _outdoor_mix
		- 5.0 * _eyepiece_mix
		- 26.0 * _listening_mix
		- 45.0 * _receiver_mix
	)
	_mount.volume_db = level - 1.0
	_turn.volume_db = level - 3.0
	_drive.volume_db = linear_to_db(maxf(_sound * _drive_speed * 0.20, 0.0001))
	_lock.volume_db = level
	_listening.volume_db = level
	_receiver.volume_db = linear_to_db(_sound * _receiver_mix)
