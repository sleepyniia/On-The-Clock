extends RefCounted
## Opening-screen music.
## 1) If you drop your own song at  assets/music/intro.ogg  (or .mp3 / .wav)  the game plays that.
## 2) Otherwise this builds a gentle music-box loop in code, so the title screen is never silent.

const RATE := 22050
const BPM := 88.0
const BEATS := 16
const LOOP_FILES := ["res://assets/music/intro.ogg", "res://assets/music/intro.mp3", "res://assets/music/intro.wav",
	"res://assets/intro.ogg", "res://assets/intro.mp3", "res://assets/intro.wav"]

# C - Am - F - G, four beats each (MIDI note numbers)
const CHORDS := [[48, 60, 64, 67], [45, 57, 60, 64], [41, 53, 57, 60], [43, 55, 59, 62]]
# a tiny melody, one entry per beat (0 = rest), in the same key
const MELODY := [76, 0, 79, 76, 72, 0, 76, 0, 77, 0, 76, 72, 74, 0, 71, 0]


## The song to play: a user file if one exists, otherwise the generated loop.
static func load_intro() -> AudioStream:
	for p in LOOP_FILES:
		var s: AudioStream = null
		if ResourceLoader.exists(p):
			s = load(p)                      # imported by the editor (normal case, and in exported builds)
		elif p.ends_with(".mp3") or p.ends_with(".ogg"):
			s = _load_raw(p)                 # dropped in but not imported yet (e.g. run straight from play.bat)
		if s:
			_make_loop(s)
			return s
	return make_loop()


static func _load_raw(p: String) -> AudioStream:
	var path := ProjectSettings.globalize_path(p)
	if not FileAccess.file_exists(path):
		return null
	if p.ends_with(".mp3"):
		return AudioStreamMP3.load_from_file(path)
	return AudioStreamOggVorbis.load_from_file(path)


static func _make_loop(s: AudioStream) -> void:
	if s is AudioStreamOggVorbis or s is AudioStreamMP3:
		s.loop = true
	elif s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD


static func _hz(note: int) -> float:
	return 440.0 * pow(2.0, float(note - 69) / 12.0)


## Adds one decaying music-box note into `buf` starting at `start` (wraps around the end so the loop is seamless).
static func _bell(buf: PackedFloat32Array, start: int, note: int, vol: float, ring: float) -> void:
	var f := _hz(note)
	var n := int(RATE * ring)
	var total := buf.size()
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t / 0.004) * exp(-t * 3.2)
		var v := (sin(TAU * f * t) + 0.38 * sin(TAU * f * 2.0 * t) * exp(-t * 3.0) + 0.14 * sin(TAU * f * 3.01 * t) * exp(-t * 6.0)) * env * vol
		var idx := (start + i) % total
		buf[idx] += v


static func make_loop() -> AudioStreamWAV:
	var beat := 60.0 / BPM
	var total := int(RATE * beat * BEATS)
	var buf := PackedFloat32Array()
	buf.resize(total)
	for bar in 4:
		var chord: Array = CHORDS[bar]
		var bar_start := int(RATE * beat * bar * 4.0)
		# soft pad under the bar: the triad, slow swell in and out
		for k in [1, 2, 3]:
			var f := _hz(int(chord[k]) - 12)
			var pn := int(RATE * beat * 4.4)
			for i in pn:
				var u := float(i) / float(pn)
				var env := sin(PI * minf(u * 1.12, 1.0))
				buf[(bar_start + i) % total] += sin(TAU * f * float(i) / RATE) * env * 0.035
		# bass note on the downbeat
		_bell(buf, bar_start, int(chord[0]), 0.16, 1.6)
		# gentle arpeggio on every half beat
		var order := [1, 2, 3, 2, 1, 3, 2, 3]
		for e in 8:
			_bell(buf, bar_start + int(RATE * beat * 0.5 * e), int(chord[order[e]]) + 12, 0.075, 1.1)
	# the tune, a touch brighter than the arpeggio
	for b in BEATS:
		var mn: int = MELODY[b]
		if mn > 0:
			_bell(buf, int(RATE * beat * b), mn, 0.15, 1.5)
	# normalise gently so it never clips, then write 16-bit
	var peak := 0.001
	for v in buf:
		peak = maxf(peak, absf(v))
	var gain := 0.8 / peak
	var data := PackedByteArray()
	data.resize(total * 2)
	for i in total:
		data.encode_s16(i * 2, int(clampf(buf[i] * gain, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = total
	return w


# =====================================================================================================
# Gameplay track: slower, calmer and purely instrumental. A soft felt-piano melody over a warm pad,
# in a different key and tune from the opening song, with lots of space so it never fights the sound effects.
# Your own song: assets/music/gameplay.ogg (or .mp3 / .wav).
# =====================================================================================================

const PLAY_FILES := ["res://assets/music/gameplay.ogg", "res://assets/music/gameplay.mp3", "res://assets/music/gameplay.wav",
	"res://assets/gameplay.ogg", "res://assets/gameplay.mp3", "res://assets/gameplay.wav"]
const PLAY_BPM := 58.0
const PLAY_BARS := 8
# F - Dm - Bb - C  (twice), two beats of sustain per chord tone bar = 4 beats each
const PLAY_CHORDS := [[41, 57, 60, 65], [38, 57, 62, 65], [46, 58, 62, 65], [48, 60, 64, 67]]
# one melody note per bar position (beat in the bar, MIDI note, length in beats); 0 = nothing. Gentle and stepwise.
const PLAY_MELODY := [
	[[0.0, 77, 2.0], [2.0, 74, 1.0], [3.0, 72, 1.0]],      # F: a-d-c
	[[0.0, 74, 2.0], [2.5, 77, 1.5]],                       # Dm
	[[0.0, 79, 2.0], [2.0, 77, 1.0], [3.0, 74, 1.0]],      # Bb
	[[0.0, 76, 3.0]],                                       # C: let it ring
	[[0.0, 72, 2.0], [2.0, 74, 1.0], [3.0, 77, 1.0]],      # F
	[[0.0, 81, 2.0], [2.5, 77, 1.5]],                       # Dm
	[[0.0, 79, 1.5], [1.5, 77, 1.5], [3.0, 74, 1.0]],      # Bb
	[[0.0, 72, 4.0]],                                       # C: home
]


static func load_gameplay() -> AudioStream:
	for p in PLAY_FILES:
		var s: AudioStream = null
		if ResourceLoader.exists(p):
			s = load(p)
		elif p.ends_with(".mp3") or p.ends_with(".ogg"):
			s = _load_raw(p)
		if s:
			_make_loop(s)
			return s
	return make_play_loop()


## Felt piano: warm sine body, a soft second harmonic, a slow hammer-less attack and a long gentle fade.
static func _piano(buf: PackedFloat32Array, start: int, note: int, vol: float, hold: float) -> void:
	var f := _hz(note)
	var n := int(RATE * (hold + 1.6))
	var total := buf.size()
	for i in n:
		var t := float(i) / RATE
		var att := minf(1.0, t / 0.02)
		var env := att * exp(-t * (1.1 if t < hold else 3.4))
		var v := (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t) * exp(-t * 2.0) + 0.1 * sin(TAU * f * 3.0 * t) * exp(-t * 4.0)) * env * vol
		buf[(start + i) % total] += v


static func make_play_loop() -> AudioStreamWAV:
	var beat := 60.0 / PLAY_BPM
	var total := int(RATE * beat * 4.0 * PLAY_BARS)
	var buf := PackedFloat32Array()
	buf.resize(total)
	for bar in PLAY_BARS:
		var chord: Array = PLAY_CHORDS[bar % 4]
		var bar_start := int(RATE * beat * 4.0 * bar)
		var pn := int(RATE * beat * 4.6)
		# warm pad: all chord tones, slow swell, slightly detuned pair for width
		# (the swell envelope is the same for every tone, so it is computed once per bar, and the detuned pair is
		#  generated with a single sin() using the sum-to-product identity: sin(a)+sin(b) = 2 sin((a+b)/2) cos((a-b)/2))
		var swell := PackedFloat32Array()
		swell.resize(pn)
		for i in pn:
			swell[i] = pow(sin(PI * minf(float(i) / float(pn) * 1.15, 1.0)), 1.5) * 0.04
		for k in [1, 2, 3]:
			var f := _hz(int(chord[k]))
			var w_mid := TAU * f * 1.002 / RATE
			var w_beat := TAU * f * 0.002 / RATE
			for i in pn:
				buf[(bar_start + i) % total] += sin(w_mid * float(i)) * cos(w_beat * float(i)) * swell[i]
		# low root, held
		_piano(buf, bar_start, int(chord[0]), 0.2, 3.0)
		# very soft rolled chord on beat 1 and an echo on beat 3
		for k in [1, 2, 3]:
			_piano(buf, bar_start + int(RATE * beat * 0.12 * k), int(chord[k]), 0.07, 1.8)
		_piano(buf, bar_start + int(RATE * beat * 2.0), int(chord[2]), 0.045, 1.4)
		# the tune
		for m in PLAY_MELODY[bar]:
			_piano(buf, bar_start + int(RATE * beat * float(m[0])), int(m[1]), 0.13, float(m[2]) * beat)
	var peak := 0.001
	for v in buf:
		peak = maxf(peak, absf(v))
	var gain := 0.7 / peak   # a little quieter than the opening song
	var data := PackedByteArray()
	data.resize(total * 2)
	for i in total:
		data.encode_s16(i * 2, int(clampf(buf[i] * gain, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = total
	return w
