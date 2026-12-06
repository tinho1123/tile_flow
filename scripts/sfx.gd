class_name Sfx
extends Node
## Efeitos sonoros e música sintetizados por código (sem arquivos de áudio).

const RATE := 22050

var sound_on := true
var music_on := true
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _music := AudioStreamPlayer.new()
var _music_task := -1
var _music_data := PackedByteArray()


func _ready() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music.volume_db = -9.0
	add_child(_music)
	_streams["pop"] = _make(_pop, 0.16)
	_streams["land"] = _make(_land, 0.12)
	_streams["reject"] = _make(_reject, 0.22)
	_streams["warn"] = _make(_warn, 0.3)
	_streams["win"] = _make(_win, 1.9)
	_streams["lose"] = _make(_lose, 1.3)
	_streams["start"] = _make(_start_sweep, 0.7)
	_streams["coin"] = _make(_coin, 0.35)
	_streams["magic"] = _make(_magic, 0.8)
	for i in 3:
		_streams["ding%d" % i] = _make(_ding.bind([1046.5, 1318.5, 1568.0][i]), 0.5)
	for i in 4:
		_streams["done%d" % i] = _make(_done.bind(pow(2.0, [0, 2, 4, 7][i] / 12.0)), 0.9)
	_music_task = WorkerThreadPool.add_task(_render_music)


func play(name: String, pitch := 1.0, volume_db := 0.0) -> void:
	if not sound_on or not _streams.has(name):
		return
	var player: AudioStreamPlayer = _players[0]
	for p in _players:
		if not p.playing:
			player = p
			break
	player.stream = _streams[name]
	player.pitch_scale = pitch
	player.volume_db = volume_db
	player.play()


func set_music(on: bool) -> void:
	music_on = on
	if on and _music.stream != null:
		if not _music.playing:
			_music.play()
	else:
		_music.stop()


func _process(_delta: float) -> void:
	if _music_task != -1 and WorkerThreadPool.is_task_completed(_music_task):
		WorkerThreadPool.wait_for_task_completion(_music_task)
		_music_task = -1
		var st := AudioStreamWAV.new()
		st.format = AudioStreamWAV.FORMAT_16_BITS
		st.mix_rate = RATE
		st.data = _music_data
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = _music_data.size() / 2
		_music.stream = st
		set_music(music_on)


func _make(fn: Callable, seconds: float) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(n * 2)
	var fade := int(RATE * 0.01)
	for i in n:
		var v: float = clampf(fn.call(float(i) / RATE), -1.0, 1.0)
		if i > n - fade:
			v *= float(n - i) / fade
		data.encode_s16(i * 2, int(v * 30000))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.data = data
	return st


# --------------------------------------------------------------- timbres

static func _tone(t: float, f: float, decay: float) -> float:
	return sin(TAU * f * t) * exp(-t * decay)


static func _bell(t: float, f: float, decay: float) -> float:
	return _tone(t, f, decay) + _tone(t, f * 2.0, decay * 1.6) * 0.4 + _tone(t, f * 3.01, decay * 2.4) * 0.18


static func _noise(t: float) -> float:
	return sin(t * 91234.7 + sin(t * 3711.3) * 40.0)


## "Bloop" de bolha: seno com a frequência subindo rápido.
func _pop(t: float) -> float:
	var phase := TAU * (380.0 * t + 900.0 * (t + (exp(-t * 40.0) - 1.0) / 40.0))
	return sin(phase) * exp(-t * 26.0) * 0.7 + _noise(t) * exp(-t * 250.0) * 0.15


func _land(t: float) -> float:
	return (_tone(t, 220.0, 45.0) * 0.6 + _noise(t) * exp(-t * 160.0) * 0.25 + _tone(t, 1800.0, 90.0) * 0.12)


func _ding(t: float, f: float) -> float:
	return _bell(t, f, 9.0) * 0.32


func _done(t: float, k: float) -> float:
	var notes := [1046.5, 1318.5, 1568.0, 2093.0]
	var v := 0.0
	for i in notes.size():
		var s := t - i * 0.06
		if s > 0.0:
			v += _bell(s, notes[i] * k, 6.0) * 0.18
	# brilho
	v += _noise(t) * exp(-t * 30.0) * 0.04 * sin(TAU * 7000.0 * t)
	return v


func _coin(t: float) -> float:
	var v := _bell(t, 1975.5, 14.0) * 0.22
	if t > 0.07:
		v += _bell(t - 0.07, 2637.0, 10.0) * 0.22
	return v


## Brilho mágico subindo (boosters).
func _magic(t: float) -> float:
	var f := 600.0 + 1800.0 * t
	return (sin(TAU * f * t) * 0.5 + sin(TAU * f * 1.5 * t) * 0.25) * exp(-t * 4.0) * 0.25 * (0.6 + 0.4 * sin(TAU * 18.0 * t))


func _reject(t: float) -> float:
	var wob := sin(TAU * 18.0 * t) * 10.0
	return (sin(TAU * (160.0 + wob) * t) + sin(TAU * (120.0 + wob) * t) * 0.6) * exp(-t * 12.0) * 0.35


func _warn(t: float) -> float:
	var v := _tone(t, 880.0, 30.0) * 0.3
	if t > 0.13:
		v += _tone(t - 0.13, 880.0, 30.0) * 0.3
	return v


func _start_sweep(t: float) -> float:
	var notes := [523.25, 659.25, 783.99, 1046.5, 1318.5, 1568.0]
	var v := 0.0
	for i in notes.size():
		var s := t - i * 0.07
		if s > 0.0:
			v += _bell(s, notes[i], 10.0) * 0.12
	return v


func _win(t: float) -> float:
	var seq := [[0.0, 523.25], [0.12, 659.25], [0.24, 783.99], [0.36, 1046.5], [0.6, 987.77], [0.72, 1046.5], [0.9, 1318.5]]
	var v := 0.0
	for e in seq:
		var s: float = t - e[0]
		if s > 0.0:
			v += _bell(s, e[1], 3.5) * 0.17
	# acorde final
	if t > 0.9:
		var s2 := t - 0.9
		for f in [523.25, 659.25, 783.99]:
			v += _tone(s2, f, 2.0) * 0.08
	return v


func _lose(t: float) -> float:
	var seq := [[0.0, 392.0], [0.3, 369.99], [0.6, 349.23]]
	var v := 0.0
	for e in seq:
		var s: float = t - e[0]
		if s > 0.0:
			var wob := sin(TAU * 6.0 * s) * 6.0
			v += sin(TAU * (e[1] + wob) * s) * exp(-s * 3.5) * 0.25
	return v


# --------------------------------------------------------------- música

## Faixa alegre: marimba em pentatônica maior, baixo saltitante e percussão leve.
func _render_music() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var bpm := 112.0
	var beat := 60.0 / bpm
	var bars := 16
	var n := int(RATE * bars * 4 * beat)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var root := 261.63
	var steps := [0, 2, 4, 7, 9]
	var scale: Array = []
	for octave in 3:
		for st in steps:
			scale.append(root * pow(2.0, octave + st / 12.0))
	var chord_roots := [261.63, 220.0, 174.61, 196.0]  # I vi IV V
	var degree := 7
	for bar in bars:
		var bar_start := bar * 4 * beat
		var cr: float = chord_roots[bar % 4]
		# Baixo: oitavas saltitantes em colcheias nos tempos 1 e 3.
		for b in [0.0, 1.5, 2.0, 3.5]:
			var f := cr / 2.0 if fmod(b, 2.0) == 0.0 else cr
			_marimba(buf, bar_start + b * beat, f, 0.25, 0.6)
		# Percussão: bumbo no 1 e 3, palmas no 2 e 4, chimbal em colcheias.
		for b in 8:
			var tb := bar_start + b * beat / 2.0
			_hat(buf, tb, 0.05 if b % 2 == 0 else 0.03)
		for b in [0, 2]:
			_kick(buf, bar_start + b * beat)
		for b in [1, 3]:
			_clap(buf, bar_start + b * beat)
		# Melodia: frases de 4 compassos.
		var rhythm: Array = [[0, 0.5, 1, 2, 2.5, 3], [0, 1, 1.5, 2, 3], [0, 0.5, 1.5, 2, 3, 3.5], [0, 1, 2]][rng.randi_range(0, 3)]
		if bar % 4 == 3:
			rhythm = [0, 1, 2]
		for b in rhythm:
			degree = clampi(degree + rng.randi_range(-2, 2), 4, scale.size() - 2)
			if bar % 4 == 3 and b == 2:
				degree = 5
			_marimba(buf, bar_start + b * beat, scale[degree], 0.32, 1.0)
	# Eco curto.
	var delay := int(beat * 0.75 * RATE)
	for i in range(delay, n):
		buf[i] += buf[i - delay] * 0.22
	_music_data.resize(n * 2)
	for i in n:
		_music_data.encode_s16(i * 2, int(clampf(buf[i] * 1.6, -1.0, 1.0) * 30000))


func _marimba(buf: PackedFloat32Array, start: float, f: float, gain: float, length: float) -> void:
	var s := int(start * RATE)
	var len := int(length * RATE)
	for k in len:
		var p := s + k
		if p >= buf.size():
			break
		var t := float(k) / RATE
		buf[p] += (sin(TAU * f * t) * exp(-t * 7.0) + sin(TAU * f * 4.0 * t) * exp(-t * 30.0) * 0.25) * gain


func _kick(buf: PackedFloat32Array, start: float) -> void:
	var s := int(start * RATE)
	for k in int(0.18 * RATE):
		var p := s + k
		if p >= buf.size():
			break
		var t := float(k) / RATE
		var phase := TAU * (50.0 * t + 90.0 * (1.0 - exp(-t * 30.0)) / 30.0)
		buf[p] += sin(phase) * exp(-t * 18.0) * 0.45


func _clap(buf: PackedFloat32Array, start: float) -> void:
	var s := int(start * RATE)
	for k in int(0.12 * RATE):
		var p := s + k
		if p >= buf.size():
			break
		var t := float(k) / RATE
		buf[p] += _noise(t + start) * exp(-t * 35.0) * 0.12


func _hat(buf: PackedFloat32Array, start: float, gain: float) -> void:
	var s := int(start * RATE)
	for k in int(0.04 * RATE):
		var p := s + k
		if p >= buf.size():
			break
		var t := float(k) / RATE
		buf[p] += _noise(t * 3.0 + start) * sin(TAU * 8000.0 * t) * exp(-t * 90.0) * gain
