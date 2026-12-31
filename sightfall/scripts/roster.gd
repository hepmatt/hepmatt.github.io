class_name Roster
## Who plays on this computer. Everybody has a file of their own with the name,
## maybe a PIN, and all that is theirs: scores, rank, money, clothes and places,
## and how they like to play. What belongs to the computer, like the size of the
## keyboard and the volume, is the same for all and stays in the settings.
## A player is {"id", "name", "pin", "scores", "settings"}.

## The settings that belong to the player.
const MINE := ["look", "learned", "mode", "diff", "hand", "tempo", "wait", "hide_letters", "scale", "practice", "read", "by_heart"]
const LONGEST := 20  # letters in a name
const DIGITS := 4  # in a PIN


## In the order they were added. A file that can't be read is left out and left
## alone.
static func all(dir: String) -> Array:
	var out := []
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			var saved = App.read_json(dir.path_join(f)) if f.get_extension() == "json" else null
			if saved is Dictionary:
				var who := {"id": f.get_basename(), "name": "", "pin": {}, "scores": {}, "settings": {}}
				for k in who:
					if k != "id" and typeof(saved.get(k)) == typeof(who[k]):
						who[k] = saved[k]
				out.append(who)
	out.sort_custom(func(a, b): return a.id.naturalnocasecmp_to(b.id) < 0)
	return out


static func save(dir: String, who: Dictionary) -> Error:
	DirAccess.make_dir_recursive_absolute(dir)
	var data := who.duplicate()
	data.erase("id")
	return App.write_json(_file(dir, who.id), data)


## Somebody new, who has nothing yet. scores and settings: what they bring along.
static func add(dir: String, name_: String, scores := {}, settings := {}) -> Dictionary:
	var n := 1
	while FileAccess.file_exists(_file(dir, str(n))):
		n += 1
	var who := {"id": str(n), "name": name_, "pin": {}, "scores": scores, "settings": settings}
	save(dir, who)
	return who


## Into the recycle bin, so that it can be undone there.
static func remove(dir: String, who: Dictionary) -> Error:
	return OS.move_to_trash(ProjectSettings.globalize_path(_file(dir, who.id)))


static func _file(dir: String, id: String) -> String:
	return dir.path_join(id + ".json")


## Nobody has to be asked while there is one player who has a name and no PIN.
static func must_ask(everybody: Array) -> bool:
	return everybody.size() != 1 or everybody[0].name == "" or not everybody[0].pin.is_empty()


## What is wrong with a name, or "".
static func trouble(name_: String, others: Array) -> String:
	if name_ == "":
		return "Type a name first."
	if others.any(func(o): return o.name.to_lower() == name_.to_lower()):
		return "There is a player called %s already." % name_
	return ""


## The PIN keeps others from playing on somebody's money by accident or for
## fun. It is no protection from a person who opens the file.
static func lock(pin: String) -> Dictionary:
	var salt := Crypto.new().generate_random_bytes(8).hex_encode()
	return {"salt": salt, "hash": (salt + pin).sha256_text()}


static func is_pin(text: String) -> bool:
	return text.length() == DIGITS and Array(text.split("")).all(func(c): return c in "0123456789")


static func opens(who: Dictionary, pin: String) -> bool:
	return who.pin.is_empty() or (str(who.pin.get("salt", "")) + pin).sha256_text() == who.pin.get("hash")
