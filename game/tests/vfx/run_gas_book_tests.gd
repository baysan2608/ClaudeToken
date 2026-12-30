extends SceneTree
## The books of baked gas: the pictures fit the table, moments and loops run without a jump, all of it stays below 4.5 MB of texture memory.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_gas_book_tests.gd
## Exits with code 0 on success, 1 on failure.

const LIMIT := 4.5e6
var _fails := 0
var _checks := 0


func _initialize() -> void:
	var bytes := 0.0
	for book: String in GasBooks.SHEET:
		var s: Dictionary = GasBooks.SHEET[book]
		if not GasBooks.BAKED.has(book):
			_ok(false, book + " is not baked")
			continue
		var b: Dictionary = GasBooks.BAKED[book]
		var films: Array = [GasBooks.texture(book)]
		if book == "wisp":
			films.append(GasBooks.texture("wisp_motion"))
		for t: Texture2D in films:
			if t == null:
				_ok(false, book + " has no picture")
				continue
			bytes += t.get_width() * t.get_height() * 4.0 / 3.0            # one byte per texel, and the smaller copies
			_ok(t.get_width() % int(s.cols) == 0 and t.get_height() % int(s.rows) == 0, book + ": cells are whole texels")
		_ok(int(s.cols) * int(s.rows) == int(s.moments) * int(s.films), book + ": every cell of the sheet is used")
		_ok((b.clock as Array).size() == int(s.moments) + (1 if s.loop else 0), book + ": one time per moment")
		_ok((b.glow as Array).size() == 16 and (b.glow as Array).max() > 0.85 and (b.glow as Array).max() <= 1.0, book + ": 16 numbers of light, 0 to 1")
		_ok(float(b.reach) > 0.0 and float(b.reach) < 0.6, book + ": motion of a sensible size")
		var before := GasBooks.moment(book, 0.0)
		_ok(before == 0.0, book + " starts at moment 0")
		var steps := int(GasBooks.seconds(book) * 240.0)
		var smooth := true
		for i in range(1, steps):
			var m := GasBooks.moment(book, i / 240.0)
			smooth = smooth and m >= before and m - before < 0.9
			before = m
		_ok(smooth, book + ": time runs forward without a jump")
		_ok(before <= GasBooks.last(book) and before > GasBooks.last(book) - 1.0, book + ": the whole film is played")
		_ok(GasBooks.moment(book, GasBooks.seconds(book) + 0.001) < 0.1 if s.loop else GasBooks.moment(book, 99.0) == GasBooks.last(book), book + ": how it ends")
		for f in int(s.films):
			_ok(GasBooks.frame(book, f).has_point(Vector2(0.0, 0.0)), book + ": the point it comes from lies in the cell")
	_ok(bytes < LIMIT, "%.2f MB of textures, not above 4.5" % (bytes / 1.0e6))
	_ok(GasBooks.view(1.0) == 0 and GasBooks.view(0.0) == GasBooks.VIEWS.size() - 1, "views of a thrown flame")
	print("%d checks, %d failed, %.2f MB" % [_checks, _fails, bytes / 1.0e6])
	quit(1 if _fails else 0)


func _ok(good: bool, what: String) -> void:
	_checks += 1
	if not good:
		_fails += 1
		print("FAIL ", what)
