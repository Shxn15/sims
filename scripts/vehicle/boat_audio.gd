class_name BoatAudio
extends Node3D
## Motor- und Wassergeräusche eines gefahrenen Boots: Motor-Schleife (Jetski hell und knatternd,
## Yacht tief brummend), Tonhöhe nach Gas und Tempo, Gischt-Rauschen nach Tempo, Horn.

var jetski := true
var _engine: AudioStreamPlayer3D
var _spray: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _running := false
var _load := 0.0


func _ready() -> void:
	_engine = _make("jetski_engine" if jetski else "boat_engine", 14.0 if jetski else 22.0)
	_spray = _make("water_splash", 12.0)
	_horn = _make("horn" if jetski else "ship_horn", 24.0)


func _make(sound_name: String, unit: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = CarAudio.loop_stream(sound_name)
	p.unit_size = unit
	p.max_distance = 160.0
	p.volume_db = -80.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	add_child(p)
	return p


func set_running(on: bool) -> void:
	if on == _running:
		return
	_running = on
	for p in [_engine, _spray]:
		if on:
			if p.stream:
				p.play(randf() * 0.4)
		else:
			p.stop()


func set_horn(on: bool) -> void:
	if on and not _horn.playing and _horn.stream:
		_horn.volume_db = -2.0
		_horn.play()
	elif not on and _horn.playing:
		_horn.stop()


func update_sound(throttle: float, speed: float, wet: float, delta: float) -> void:
	if not _running:
		return
	_load = move_toward(_load, absf(throttle), delta * 3.0)
	var top := 22.0 if jetski else 16.0
	var s := clampf(speed / top, 0.0, 1.0)
	_engine.pitch_scale = (0.75 if jetski else 0.7) + _load * 0.35 + s * (0.7 if jetski else 0.45)
	_engine.volume_db = linear_to_db(0.35 + 0.65 * maxf(_load, s * 0.8)) - (4.0 if jetski else 2.0)
	var spray := s * wet
	_spray.volume_db = linear_to_db(maxf(spray * 0.9, 0.0001)) - 4.0
	_spray.pitch_scale = 0.8 + s * 0.5
