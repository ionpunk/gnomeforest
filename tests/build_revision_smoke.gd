extends SceneTree

var failed := 0

func _initialize() -> void:
	# Engine ticks repeat from run to run, and a folder left by an earlier run would still hold its .git.
	var base := "user://build-revision-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	var abs := ProjectSettings.globalize_path(base)
	DirAccess.make_dir_recursive_absolute(abs)
	var hash := "80a025ed9c89005b18036822f31c634342c44d02"

	check(BuildRevision.current(base) == BuildRevision.FALLBACK,
		"a build with no .git and no stamp shows the fallback label")
	check(BuildRevision.label_text(base) == "build unknown", "fallback label reads 'build unknown'")

	_write(base.path_join("build_revision.txt"), hash + "\n")
	check(BuildRevision.current(base) == "80a025e", "a launch stamp gives the 7-character hash")
	check(BuildRevision.label_text(base) == "build 80a025e", "label prefixes the hash with 'build'")

	_write(base.path_join("build_revision.txt"), "not a hash")
	check(BuildRevision.current(base) == BuildRevision.FALLBACK, "a malformed stamp falls back")

	DirAccess.make_dir_recursive_absolute(abs.path_join(".git/refs/heads"))
	_write(base.path_join(".git/HEAD"), "ref: refs/heads/main\n")
	_write(base.path_join(".git/packed-refs"), "# pack-refs with: peeled\n%s refs/heads/main\n" % hash)
	check(BuildRevision.current(base) == "80a025e", "a packed ref resolves")
	_write(base.path_join(".git/refs/heads/main"), "1234567890abcdef1234567890abcdef12345678\n")
	check(BuildRevision.current(base) == "1234567", "a loose ref wins over the stamp and packed refs")
	_write(base.path_join(".git/HEAD"), "abcdef0123456789abcdef0123456789abcdef01\n")
	check(BuildRevision.current(base) == "abcdef0", "a detached HEAD gives its own hash")

	var live := BuildRevision.current()
	check(live.length() == 7 or live == BuildRevision.FALLBACK, "the project's own revision is a short hash or the fallback")
	print("Build revision smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS ", message)
	else:
		failed += 1
		print("FAIL ", message)
