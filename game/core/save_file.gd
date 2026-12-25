class_name SaveFile
extends RefCounted
## Reading and writing the small ConfigFiles in user:// (progress, settings, tuning) so that nothing the player has earned
## can be lost to a bad moment.
##
## Writing: into "<file>.tmp", read back, then renamed over the old file, so an app that is killed half way leaves either
## the old save or the new one, never half of one. The save before it stays as "<file>.bak".
## Reading: a file that cannot be parsed, or that ends early, is put aside as "<file>.damaged" and the backup takes its
## place at once, so the next save builds on it. Sections and keys this build does not know (a newer version wrote them)
## are kept when it saves.

const HEAD := "file"               # first section of the file: {keys: how many values follow}

## What the last open() found: "" (the file, or a newer one whose writing was finished but for the rename), "missing",
## "restored" (the file was damaged or gone, this is the backup: the state one save earlier) or "lost" (nothing readable).
## The next open() or store() of any file overwrites it: read it at once.
static var last := ""


## The contents of `path`, of its backup, or an empty ConfigFile. Never null.
static func open(path: String) -> ConfigFile:
	last = ""
	var cf := _read(path)
	return cf if cf != null else _mend(path)


## The file itself is no good: puts it aside and the newest whole copy in its place. Sets `last`. Never null.
static func _mend(path: String) -> ConfigFile:
	var had := FileAccess.file_exists(path)
	if had:
		DirAccess.rename_absolute(path, path + ".damaged")
		push_warning("%s is damaged: put aside as %s.damaged" % [path, path.get_file()])
	# A finished .tmp is the newest there is: the app died between writing it and renaming it.
	var cf := _read(path + ".tmp", true)
	if cf != null:
		DirAccess.rename_absolute(path + ".tmp", path)
		return cf
	cf = _read(path + ".bak")
	if cf != null:
		last = "restored"
		if DirAccess.copy_absolute(path + ".bak", path + ".tmp") == OK:
			DirAccess.rename_absolute(path + ".tmp", path)
		return cf
	last = "lost" if had else "missing"
	return ConfigFile.new()


## Writes `values`, {section: {key: value}}, over what the file holds. `owned` sections are replaced as a whole.
## Returns an Error code; on an error the old file is untouched.
static func store(path: String, values: Dictionary, owned: Array[String] = []) -> int:
	var cf := _read(path)
	var good := cf != null
	if not good:                       # damaged since it was read
		cf = _mend(path)
	for section: String in owned:
		if cf.has_section(section):
			cf.erase_section(section)
	for section: String in values:
		for key: String in values[section]:
			cf.set_value(section, key, values[section][key])
	var out := ConfigFile.new()        # sections are written in the order they were first set
	out.set_value(HEAD, "keys", _count(cf))
	for section in cf.get_sections():
		if section != HEAD:
			for key in cf.get_section_keys(section):
				out.set_value(section, key, cf.get_value(section, key))
	var text := out.encode_to_text()
	if good and FileAccess.get_file_as_string(path) == text:
		return OK                      # nothing new: no write, and the backup stays an older state
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.flush()
	var err := f.get_error()
	f.close()
	if err != OK or FileAccess.get_file_as_string(path + ".tmp") != text:      # disk full
		DirAccess.remove_absolute(path + ".tmp")
		return err if err != OK else ERR_FILE_CANT_WRITE
	if good:
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(path + ".tmp", path)


## Removes a file and everything that belongs to it.
static func remove(path: String) -> int:
	var err := DirAccess.remove_absolute(path) if FileAccess.file_exists(path) else OK
	for ext: String in [".tmp", ".bak", ".damaged"]:
		if FileAccess.file_exists(path + ext):
			DirAccess.remove_absolute(path + ext)
	return err


## The file, or null when it is missing, cannot be parsed or stops early. Files older than SaveFile have no count;
## `strict` asks for it.
static func _read(path: String, strict: bool = false) -> ConfigFile:
	if not FileAccess.file_exists(path):
		return null
	var cf := ConfigFile.new()
	if cf.parse(FileAccess.get_file_as_string(path)) != OK or cf.get_sections().is_empty():
		return null
	if not cf.has_section(HEAD):
		return null if strict else cf
	var keys: Variant = cf.get_value(HEAD, "keys", -1)
	return cf if keys is int and keys == _count(cf) else null


static func _count(cf: ConfigFile) -> int:
	var n := 0
	for s in cf.get_sections():
		if s != HEAD:
			n += cf.get_section_keys(s).size()
	return n
