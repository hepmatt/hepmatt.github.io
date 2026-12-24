class_name Recording
## The player's own audio file for a song, and how it lines up with the sheet.
## Lining up is stored as taps: [bar number as played, second in the audio].
## Between taps time runs evenly, so a band that speeds up is followed.

const EXT := ["mp3", "ogg", "wav"]
const APPLE := ["m4a", "m4p", "aac"]


static func path(song: Dictionary) -> String:
	for e in EXT:
		var p: String = song.dir.path_join("recording." + e)
		if song.dir != "" and FileAccess.file_exists(p):
			return p
	return ""


static func stream(song: Dictionary) -> AudioStream:
	var p := path(song)
	return load_file(p) if p != "" else null


static func load_file(p: String) -> AudioStream:
	var s: AudioStream
	match p.get_extension().to_lower():
		"mp3":
			s = AudioStreamMP3.load_from_file(p)
		"ogg":
			s = AudioStreamOggVorbis.load_from_file(p)
		"wav":
			s = AudioStreamWAV.load_from_file(p)
	return s if s and s.get_length() > 0 else null


## Copies an audio file next to a song. Returns an error text, or "".
static func attach(song: Dictionary, from: String) -> String:
	var ext := from.get_extension().to_lower()
	if ext in APPLE:
		return "Songs from Apple come as M4A files, which can't be used here. Turn it into an MP3 first, for example in iTunes with File, Convert, Create MP3 Version."
	if ext not in EXT:
		return "Use an MP3, OGG or WAV file for the recording."
	if load_file(from) == null:
		return "That audio file could not be read."
	for e in EXT:
		var old: String = song.dir.path_join("recording." + e)
		if FileAccess.file_exists(old) and old != from:
			DirAccess.remove_absolute(old)
	if DirAccess.copy_absolute(from, song.dir.path_join("recording." + ext)) != OK:
		return "The recording could not be copied into the song folder."
	song["taps"] = []
	App.save_song(song)
	return ""


## Pairs of [score second, audio second], in order.
static func sync(song: Dictionary, chart: Dictionary) -> Array:
	var out := []
	for tap in song.get("taps", []):
		var bar := int(tap[0])
		if bar < chart.bars.size() and (out.is_empty() or (chart.bars[bar].t > out[-1][0] and tap[1] > out[-1][1])):
			out.append([chart.bars[bar].t, float(tap[1])])
	return _smooth(out)


## People tap a little early or late, so each tap leans on its neighbors.
static func _smooth(taps: Array) -> Array:
	if taps.size() < 4:
		return taps
	var out := []
	for i in taps.size():
		var lo := maxi(0, i - 3)
		var hi := mini(taps.size() - 1, i + 3)
		var line := _fit_line(taps.slice(lo, hi + 1))
		out.append([taps[i][0], line[0] + line[1] * taps[i][0]])
	return out


static func _fit_line(p: Array) -> Array:
	var mx := 0.0
	var my := 0.0
	for q in p:
		mx += q[0] / p.size()
		my += q[1] / p.size()
	var up := 0.0
	var down := 0.0
	for q in p:
		up += (q[0] - mx) * (q[1] - my)
		down += (q[0] - mx) * (q[0] - mx)
	var slope := up / down if down > 0 else 1.0
	return [my - slope * mx, slope]


static func to_audio(s: Array, t: float) -> float:
	return _map(s, t, 0, 1)


static func to_score(s: Array, t: float) -> float:
	return _map(s, t, 1, 0)


static func _map(s: Array, t: float, from: int, to: int) -> float:
	if s.is_empty():
		return t
	if s.size() == 1:
		return t - s[0][from] + s[0][to]
	var i := 0
	while i < s.size() - 2 and s[i + 1][from] <= t:
		i += 1
	var a: Array = s[i]
	var b: Array = s[i + 1]
	# Beyond the taps, use the average speed of the nearest few.
	if t < s[0][from]:
		b = s[mini(8, s.size() - 1)]
	elif t > s[-1][from]:
		a = s[maxi(0, s.size() - 9)]
		b = s[-1]
		return b[to] + (t - b[from]) * (b[to] - a[to]) / (b[from] - a[from])
	return a[to] + (t - a[from]) * (b[to] - a[to]) / (b[from] - a[from])


## Slowing a recording also lowers it, so this bus raises it back.
static func bus(rate: float) -> StringName:
	if is_equal_approx(rate, 1.0):
		return &"Master"
	var i := AudioServer.get_bus_index("Recording")
	if i < 0:
		i = AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, "Recording")
		var fx := AudioEffectPitchShift.new()
		fx.fft_size = AudioEffectPitchShift.FFT_SIZE_2048
		fx.oversampling = 8
		AudioServer.add_bus_effect(i, fx)
	AudioServer.get_bus_effect(i, 0).pitch_scale = 1.0 / rate
	return &"Recording"
