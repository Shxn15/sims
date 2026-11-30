class_name CarAudio
extends Node3D
## Motor-, Reifen-, Wind- und Hupengeräusche eines gefahrenen Autos.
## Drei Drehzahl-Schichten (mit/ohne Last) werden je nach Drehzahl und Gaspedal überblendet
## und in der Tonhöhe angepasst – so klingt Gas geben satt und Gas wegnehmen weich.

const LAYERS := [["low", 1000.0], ["mid", 2600.0], ["high", 4600.0]]

var _on: Array[AudioStreamPlayer3D] = []
var _off: Array[AudioStreamPlayer3D] = []
var _screech: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _load := 0.0
var _running := false
var _screech_level := 0.0


func _ready() -> void:
	for layer in LAYERS:
		_on.append(_make_loop("engine_%s_on" % layer[0], 14.0))
		_off.append(_make_loop("engine_%s_off" % layer[0], 14.0))
	_screech = _make_loop("tire_screech", 16.0)
	_wind = _make_loop("wind", 8.0)
	_horn = _make_loop("horn", 18.0)


static func loop_stream(sound_name: String) -> AudioStream:
	var s := Game.sound(sound_name)
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		if w.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(round(w.get_length() * w.mix_rate))
	return s


func _make_loop(sound_name: String, unit: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = loop_stream(sound_name)
	p.unit_size = unit
	p.max_distance = 120.0
	p.volume_db = -80.0
	p.attenuation_filter_cutoff_hz = 12000.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	add_child(p)
	return p


func set_running(on: bool) -> void:
	if on == _running:
		return
	_running = on
	for p in _on + _off + [_screech, _wind]:
		if on:
			if p.stream:
				p.play(randf() * 0.5)
		else:
			p.stop()


func set_horn(on: bool) -> void:
	if on and not _horn.playing and _horn.stream:
		_horn.volume_db = -2.0
		_horn.play()
	elif not on and _horn.playing:
		_horn.stop()


## rpm: Motordrehzahl, throttle 0..1, speed m/s, slip 0..1 (Reifen rutschen)
func update_sound(rpm: float, throttle: float, speed: float, slip: float, delta: float) -> void:
	if not _running:
		return
	_load = move_toward(_load, throttle, delta * 5.0)
	var w := [0.0, 0.0, 0.0]
	if rpm <= 1000.0:
		w = [1.0, 0.0, 0.0]
	elif rpm <= 2600.0:
		var t := (rpm - 1000.0) / 1600.0
		w = [cos(t * PI * 0.5), sin(t * PI * 0.5), 0.0]
	elif rpm <= 4600.0:
		var t := (rpm - 2600.0) / 2000.0
		w = [0.0, cos(t * PI * 0.5), sin(t * PI * 0.5)]
	else:
		w = [0.0, 0.0, 1.0]
	var loud := lerpf(0.55, 1.0, clampf((rpm - 800.0) / 5000.0, 0.0, 1.0))
	for i in range(3):
		var pitch := clampf(rpm / float(LAYERS[i][1]), 0.5, 2.2)
		_on[i].pitch_scale = pitch
		_off[i].pitch_scale = pitch
		var base: float = w[i] * loud
		_on[i].volume_db = linear_to_db(maxf(base * (0.12 + 0.88 * _load), 0.0001)) - 4.0
		_off[i].volume_db = linear_to_db(maxf(base * (1.0 - 0.7 * _load), 0.0001)) - 5.0
	_screech_level = move_toward(_screech_level, clampf(slip, 0.0, 1.0), delta * 6.0)
	_screech.volume_db = linear_to_db(maxf(_screech_level * 0.9, 0.0001)) - 3.0
	_screech.pitch_scale = clampf(0.85 + speed * 0.006, 0.8, 1.25)
	var wind_v := clampf(speed / 45.0, 0.0, 1.0)
	_wind.volume_db = linear_to_db(maxf(wind_v * wind_v * 0.8, 0.0001)) - 6.0
	_wind.pitch_scale = 0.8 + wind_v * 0.5
