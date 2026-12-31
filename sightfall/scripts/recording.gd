class_name Recording
## The player's own audio file for a song, and how it lines up with the sheet.
## Lining up is stored as taps: [place, second in the audio]. A place is the bar
## as played, counted from 0, and the part of it that has gone by: 2.5 is the
## middle of the third bar. Between taps time runs evenly, so a band that
## speeds up is followed. Taps are found by the game (see Matcher) or made by
## the player.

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


## Why an audio file can't be used, or "".
static func problem(from: String) -> String:
	var ext := from.get_extension().to_lower()
	if ext in APPLE:
		return "Songs from Apple come as M4A files, which can't be used here. Turn it into an MP3 first, for example in iTunes with File, Convert, Create MP3 Version."
	if ext not in EXT:
		return "Use an MP3, OGG or WAV file for the recording."
	if load_file(from) == null:
		return "That audio file could not be read."
	return ""


## Copies an audio file next to a song. Returns an error text, or "".
static func attach(song: Dictionary, from: String) -> String:
	var why := problem(from)
	if why:
		return why
	var ext := from.get_extension().to_lower()
	for e in EXT:
		var old: String = song.dir.path_join("recording." + e)
		if FileAccess.file_exists(old) and old != from:
			DirAccess.remove_absolute(old)
	if DirAccess.copy_absolute(from, song.dir.path_join("recording." + ext)) != OK:
		return "The recording could not be copied into the song folder."
	song["taps"] = []
	song["found"] = false
	for k in ["tapped", "ear"]:
		song.erase(k)
	App.save_song(song)
	return ""


## What the player should know of a recording in which the song was found, and
## what to do if the piano is off.
static func remarks(chart: Dictionary, r: Dictionary, if_off: String) -> String:
	var bar := func(t: float): return chart.bars[bar_at(chart, t)].n
	var out := []
	if r.key:
		out.append("The recording is %d half step%s %s than the sheet, so the piano will clash with it." % [absi(r.key), "" if absi(r.key) == 1 else "s", "higher" if r.key > 0 else "lower"])
	var first := first_bar({"taps": r.taps, "found": true}, chart)
	if first > 0:
		out.append("The recording comes in at bar %s of the sheet, so the song will start there." % chart.bars[first].n)
	if r.end < chart.length:
		out.append("The recording ends at bar %s." % bar.call(r.end))
	if r.doubt:
		var parts := []
		for d in r.doubt:
			if parts and d[0] <= parts[-1][1] + 0.01:
				parts[-1][1] = maxf(parts[-1][1], d[1])
			else:
				parts.append([d[0], d[1]])
		var list := parts.slice(0, 3).map(func(d): return "%s to %s" % [bar.call(d[0]), bar.call(d[1])])
		out.append("The game is not sure of bars %s, so listen there. If the piano is off, %s." % [" and ".join(list), if_off])
	return " ".join(out)


static func bar_at(chart: Dictionary, t: float) -> int:
	var bar := 0
	while bar + 1 < chart.bars.size() and chart.bars[bar + 1].t <= t + 0.01:
		bar += 1
	return bar


## Pairs of [score second, audio second], in order.
static func sync(song: Dictionary, chart: Dictionary) -> Array:
	var out := []
	for tap in song.get("taps", []):
		if tap[0] >= chart.bars.size():
			continue
		var t := time_of(chart, tap[0])
		if out.is_empty() or (t > out[-1][0] and tap[1] > out[-1][1]):
			out.append([t, float(tap[1])])
	return out if song.get("found", false) else _smooth(out)


## Whether the game has yet to look for this song in its recording by itself:
## nobody has tapped much of it, and it has not tried as well as it can now.
static func is_unheard(song: Dictionary) -> bool:
	var found: bool = song.get("found", false)
	if path(song) == "" or int(song.get("ear", 1 if found else 0)) >= (Matcher.FINE_EAR if found else Matcher.EAR):
		return false
	return found or song.get("taps", []).size() < song.get("bars", []).size() / 4


## The bar to begin with, as an index: the first one, or the one where the
## recording comes in if it leaves out the start of the sheet.
static func first_bar(song: Dictionary, chart: Dictionary) -> int:
	var s := sync(song, chart)
	if s.size() < 2:
		return 0
	var from: float = s[0][0] if song.get("found", false) else to_score(s, 0.0)
	if from < 4.0:
		return 0
	return maxi(0, chart.bars.find_custom(func(b): return b.t > from - 0.3))


## The bar a run begins with, as an index, by what is chosen in the menu.
static func begins(song: Dictionary, chart: Dictionary, waits: bool) -> int:
	return first_bar(song, chart) if App.settings.recording and not waits and path(song) != "" else 0


## All the notes there are to line a recording up with.
static func chart(song: Dictionary) -> Dictionary:
	var all := App.arrange(song, "Hard", 2)
	return App.arrange(song, "Easy", 2) if all.notes.is_empty() else all  # only chords are known


## The second of the written music at which a place comes.
static func time_of(chart: Dictionary, place: float) -> float:
	var bar := int(place + 0.0001)
	var from: float = chart.bars[bar].t
	var to: float = chart.bars[bar + 1].t if bar + 1 < chart.bars.size() else chart.get("length", from)
	return from + maxf(0.0, place - bar) * maxf(0.0, to - from)


## The places at which somebody taps who taps so many times in a bar. A pickup
## is left out: they begin with the first full bar.
static func places(chart: Dictionary, in_bar: int) -> Array:
	var bars: Array = chart.sheet.bars
	var out := []
	for i in range(1 if is_pickup(chart) else 0, bars.size()):
		for k in in_bar:
			out.append(i + float(k) / in_bar)
	return out


static func is_pickup(chart: Dictionary) -> bool:
	var bars: Array = chart.sheet.bars
	return bars.size() > 1 and bars[0][1] < bars[0][2] - 0.01


## How often a bar can be tapped so that the taps are evenly spread: once, on
## every beat, and what lies between.
static func ways_to_tap(chart: Dictionary) -> Array:
	var bar: Array = chart.sheet.bars[mini(1, chart.sheet.bars.size() - 1)]
	var beats := maxi(1, roundi(bar[2] / bar[3]))
	return range(1, beats + 1).filter(func(k): return beats % k == 0)


## Which of them fits these seconds best, when the music goes about as fast as
## it is written, or as it must to fill the recording.
static func guess_way(seconds: Array, chart: Dictionary, audio_length: float) -> int:
	if seconds.size() < 3:
		return 1
	var gaps := range(1, seconds.size()).map(func(i): return seconds[i] - seconds[i - 1])
	gaps.sort()
	var at := places(chart, 1)
	var bar := (time_of(chart, at[mini(4, at.size() - 1)]) - time_of(chart, at[0])) / maxi(1, mini(4, at.size() - 1))
	bar *= clampf(audio_length / maxf(chart.length, 1.0), 0.75, 1.33)
	var best := 1
	for k in ways_to_tap(chart):
		if absf(log(bar / (gaps[gaps.size() / 2] * k))) < absf(log(bar / (gaps[gaps.size() / 2] * best))):
			best = k
	return best


## People tap a little early or late, so each tap leans on its neighbors. One
## that is far out, like a hasty first tap, has no say.
static func _smooth(taps: Array) -> Array:
	if taps.size() < 4:
		return taps
	var out := []
	for i in taps.size():
		var lo := clampi(i - 3, 0, maxi(0, taps.size() - 7))
		var hi := mini(taps.size() - 1, lo + 6)
		var near := taps.slice(lo, hi + 1)
		var line := _fit_line(near)
		if near.size() > 4:
			for q in near:
				var others := near.filter(func(o): return o != q)
				var without := _fit_line(others)
				var miss := func(o): return absf(without[0] + without[1] * o[0] - o[1])
				if miss.call(q) > 0.1 and miss.call(q) > 4.0 * others.map(miss).max():
					line = without
					break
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
