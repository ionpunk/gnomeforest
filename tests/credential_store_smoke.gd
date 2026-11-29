extends SceneTree

const GLADE := preload("res://glade.tscn")

class FakeStore extends GladeCredentialStore:
	var entries: Dictionary[String, String] = {}
	var calls: Array[Dictionary] = []
	var fail_operation := ""

	func is_supported() -> bool:
		return true

	func _run(action: String, target: String, secret := "") -> String:
		calls.append({"action": action, "target": target})
		last_error = ""
		if not fail_operation.is_empty() and action.contains(fail_operation):
			last_error = "This process has no Windows logon credential session (Win32 1312)."
			return "ERROR"
		if action.contains("::Load("):
			return "VALUE:" + Marshalls.utf8_to_base64(entries.get(target, ""))
		if action.contains("::Store("):
			entries[target] = secret
		else:
			entries.erase(target)
		return "OK"

var passed := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	var fake_checks_passed := _check_fake_store()
	check(fake_checks_passed, "fake target and settings checks completed")
	if not fake_checks_passed:
		_finish()
		return
	if OS.get_cmdline_user_args().has("--windows-credential-manager"):
		_check_windows_store()
		return
	_finish()

func _check_fake_store() -> bool:
	var store := FakeStore.new()
	var target := "Gnome World test credential"
	var default_target := GladeCredentialStore.TARGET
	check(store.store_key("app-test-key"), "seeds the fake app target")
	check(store.store_key("target-test-key", target) and store.load_key(target) == "target-test-key",
		"stores and loads a separate target")
	check(store.calls.back().get("target") == target, "forwards the requested target to the load bridge")
	check(store.store_key("replacement-test-key", target) and store.load_key(target) == "replacement-test-key",
		"replaces the separate target")
	check(store.clear_key(target) and store.load_key(target).is_empty() and store.load_key() == "app-test-key",
		"clears only the requested target")
	check(store.calls[-3].get("target") == target, "forwards the requested target to the clear bridge")
	check(store.store_key("", target) and store.load_key() == "app-test-key",
		"an empty value also clears only the requested target")
	var directory := "user://credential-settings-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var settings := GladeJournal.new()
	settings.directory = directory
	check(settings.write("settings", {"mode": 2, "url": "https://test.invalid/chat/completions", "model": "fixture"}),
		"writes disposable cloud settings")
	var glade := _open_glade(directory, store)
	glade.settings_panel.open()
	check(glade.settings_panel.key_field.text == "app-test-key"
		and glade.settings_panel.remember_key_field.button_pressed,
		"saved key restores on cloud startup with Remember checked")
	glade.settings_panel.remember_key_field.button_pressed = false
	glade.settings_panel._submit_settings()
	glade.settings_panel.open()
	check(glade.settings_panel.key_field.text == "app-test-key"
		and not glade.settings_panel.remember_key_field.button_pressed
		and not store.entries.has(default_target), "unchecking Remember keeps only the current session key")
	glade.settings_panel.ambience_volume_field.value = 0.5
	glade.settings_panel._submit_settings()
	check(not store.entries.has(default_target), "saving an unrelated setting leaves the key session-only")
	glade.settings_panel.open()
	glade.settings_panel.key_field.text = "new-test-key"
	glade.settings_panel.remember_key_field.button_pressed = true
	glade.settings_panel._submit_settings()
	var saved_settings := settings.read("settings")
	check(store.entries.get(default_target) == "new-test-key" and not JSON.stringify(saved_settings).contains("new-test-key"),
		"explicit opt-in remembers the new key without writing it to settings")
	store.fail_operation = "::Clear("
	glade.settings_panel.open()
	glade.settings_panel.remember_key_field.button_pressed = false
	glade.settings_panel._submit_settings()
	glade.settings_panel.open()
	check(glade.settings_panel.settings_feedback.text.contains("may still be restored")
		and store.entries.has(default_target) and not glade.settings_panel.remember_key_field.button_pressed,
		"clear failure keeps warning and preserves the requested choice")
	glade.free()
	store.fail_operation = "::Load("
	glade = _open_glade(directory, store)
	check(glade.brain.secret.is_empty() and glade.brain_status.contains("Could not restore"), "startup reports a credential read failure")
	glade.settings_panel.open()
	check(glade.settings_panel.settings_feedback.text.contains("1312")
		and not glade.settings_panel.remember_key_field.button_pressed,
		"read failure stays visible in Settings")
	glade.free()
	for filename in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	return failed == 0

func _open_glade(directory: String, store: GladeCredentialStore) -> Control:
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	glade.settings_panel.credential_store = store
	root.add_child(glade)
	return glade

func _check_windows_store() -> void:
	var store := GladeCredentialStore.new()
	if not store.is_supported():
		print("SKIP: Windows Credential Manager is unavailable on this platform.")
		quit(0)
		return
	var target := "Gnome World credential smoke " + str(Time.get_ticks_usec())
	var first_key := "opencode-test-first"
	var replacement_key := "opencode-test-replacement"
	var first_value := store.load_key(target)
	if store.last_error.contains("1312"):
		print("SKIP: ", store.last_error)
		quit(0)
		return
	check_store(first_value.is_empty() and store.last_error.is_empty(), "unique credential target starts empty", store)
	if failed > 0:
		_finish()
		return
	check_store(store.store_key(first_key, target), "stores a credential", store)
	check(store.load_key(target) == first_key, "reads the stored credential")
	check_store(store.store_key(replacement_key, target), "replaces a credential", store)
	check(store.load_key(target) == replacement_key, "reads the replacement credential")
	check_store(store.clear_key(target), "clears a credential", store)
	check(store.load_key(target).is_empty() and store.last_error.is_empty(), "cleared credential is absent")
	store.clear_key(target)
	_finish()

func _finish() -> void:
	print("Credential store smoke: %d passed, %d failed." % [passed, failed])
	quit(1 if failed > 0 else 0)

func check_store(condition: bool, label: String, store: GladeCredentialStore) -> void:
	check(condition, label)
	if not condition:
		print(store.last_error)

func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
