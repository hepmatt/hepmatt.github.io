class_name NameMatch
## How well the name of an audio file fits a song. Such files are called
## "Artist - Title (Official Video) [k3Jd8].mp3", "07 Title.mp3" or
## "title_live.mp3", so what stands around the title is no matter.

const SURE := 1.0  # the whole title is in the name
const NOISE := ["official", "video", "audio", "lyric", "lyrics", "music", "hd", "hq", "4k", "remaster", "remastered", "live", "version",
	"visualizer", "visualiser", "explicit", "clean", "karaoke", "instrumental", "cover", "feat", "ft", "with", "by", "the", "a", "an", "and", "from", "full", "song", "mp3", "easy", "piano", "sheet", "tab", "tabs", "chords"]
const PLAIN := {"àáâãäåā": "a", "çćč": "c", "èéêëēę": "e", "ìíîïī": "i", "ñń": "n", "òóôõöøō": "o", "ùúûüū": "u", "ýÿ": "y", "šś": "s", "žźż": "z", "ł": "l", "ß": "ss", "æ": "ae", "œ": "oe"}

static var _apart: RegEx


## 0 if it doesn't fit, and SURE or more if the whole title is there. The
## longer the title and the more of the artist, the better.
static func fit(file: String, title: String, artist := "") -> float:
	var name_ := words(file)
	var wanted := words(title)
	if name_.is_empty() or wanted.is_empty():
		return 0.0
	var all := "".join(wanted)
	var by := words(artist).filter(func(w): return w not in NOISE)
	var more := mini(all.length(), 40) / 400.0
	if by:
		more += 0.2 * by.filter(func(w): return w in name_).size() / by.size()
	if " %s " % " ".join(wanted) in " %s " % " ".join(name_) or (all.length() > 4 and all in "".join(name_)):
		return SURE + more
	# Or the name says less than the title: "greensleeves.mp3" for "Greensleeves (easy)".
	var core := name_.filter(func(w): return w not in NOISE and w not in by and not w.is_valid_int())
	var need := wanted.filter(func(w): return w not in NOISE)
	var met := need.filter(func(w): return w in core).size()
	if need and core and (met * 2 >= need.size() and core.all(func(w): return w in need) or (met > 2 and met * 4 >= need.size() * 3)):
		return 0.5 + more
	return 0.0


## The words of a name, without accents, and without what a video site puts in
## square brackets.
static func words(text: String) -> Array:
	if _apart == null:
		_apart = RegEx.create_from_string("[^\\p{L}\\p{N}]+")
	var s := text.to_lower()
	var id := RegEx.create_from_string("\\[[^\\]]*\\]\\s*$").search(s)
	if id and id.get_start() > 0:
		s = s.left(id.get_start())
	for sign in ["'", "’", "`", "´"]:
		s = s.replace(sign, "")
	for letters in PLAIN:
		for c in letters:
			s = s.replace(c, PLAIN[letters])
	return Array(_apart.sub(s, " ", true).split(" ", false))
