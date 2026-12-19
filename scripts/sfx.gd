extends RefCounted
## Tiny procedural sound generator, so every sound hook makes noise with no asset files.
## To use your own sound, drop assets/sfx/<name>.wav (or .ogg/.mp3) and it overrides these.
## Names: shutter, ding, buzz, squeak, lock, pop

const RATE := 22050


static func _duration(name: String) -> float:
	match name:
		"shutter": return 0.18
		"ding": return 0.55
		"buzz": return 0.32
		"squeak": return 0.22
		"lock": return 0.08
		"tick": return 0.04
		"blip": return 0.055
		"chime": return 0.6
		"boom": return 0.55
		_: return 0.12


static func _sample(name: String, t: float, p: float) -> float:
	match name:
		"shutter":
			var v := (randf() * 2.0 - 1.0) * exp(-t * 90.0) * 0.8
			v += sin(TAU * 170.0 * t) * exp(-t * 45.0) * 0.4
			if t > 0.07:
				v += (randf() * 2.0 - 1.0) * exp(-(t - 0.07) * 100.0) * 0.6
			return v
		"ding":
			return sin(TAU * 988.0 * t) * exp(-t * 6.0) * 0.5 + sin(TAU * 1976.0 * t) * exp(-t * 9.0) * 0.25
		"buzz":
			var env := 1.0 if p < 0.8 else (1.0 - p) / 0.2
			return (1.0 if sin(TAU * 110.0 * t) > 0.0 else -1.0) * 0.32 * env
		"squeak":
			var ph := TAU * (700.0 * t + 1400.0 * t * t / (2.0 * 0.22))
			return sin(ph) * sin(PI * p) * 0.5
		"lock":
			return sin(TAU * 1400.0 * t) * exp(-t * 40.0) * 0.5
		"tick":
			return sin(TAU * 1800.0 * t) * exp(-t * 140.0) * 0.28
		"chime":
			# soft bell: a gentle attack, then a ringing fundamental with two quieter overtones
			var att := minf(1.0, t / 0.006)
			return att * (sin(TAU * 880.0 * t) * exp(-t * 4.5) * 0.34 + sin(TAU * 1320.0 * t) * exp(-t * 6.5) * 0.16 + sin(TAU * 2200.0 * t) * exp(-t * 10.0) * 0.07)
		"boom":
			# a round, soft firework thump (pitch sweeps down) with a faint crackle on top
			var att2 := minf(1.0, t / 0.004)
			return att2 * (sin(TAU * (135.0 * t - 85.0 * t * t)) * exp(-t * 6.5) * 0.5 + (randf() * 2.0 - 1.0) * exp(-t * 16.0) * 0.18)
		"blip":
			# a soft, rounded "bloop": low sine with a gentle octave, quick fade in and out
			var env := sin(PI * p)
			return (sin(TAU * 330.0 * t) + 0.3 * sin(TAU * 660.0 * t)) * env * env * 0.32
		_:  # pop
			var ph := TAU * (600.0 * t - 2000.0 * t * t)
			return sin(ph) * exp(-t * 30.0) * 0.6 + (randf() * 2.0 - 1.0) * exp(-t * 80.0) * 0.2


## Seamless looping tone for the flash capacitor. Play it with pitch_scale 0.6 .. 4 to make it whine upward.
static func make_whine() -> AudioStreamWAV:
	var n := 2205  # 0.1s, exactly 20 cycles of the base tone (200 Hz)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var ph := TAU * float(i) / float(n)
		var v := (sin(ph * 20.0) + 0.35 * sin(ph * 40.0) + 0.15 * sin(ph * 60.0)) * 0.4
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w


static func make(name: String) -> AudioStreamWAV:
	var n := int(RATE * _duration(name))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := _sample(name, float(i) / RATE, float(i) / n)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
