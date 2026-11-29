class_name BuildRevision
extends RefCounted
## Short commit hash of the running build, for the always-visible HUD label.
## Order: the live git checkout (always current when run from source), then the
## `build_revision.txt` stamp that play.ps1 writes at launch (for exported or
## copied builds without .git), then a fallback label.

const FALLBACK := "build unknown"
const STAMP_PATH := "res://build_revision.txt"

static func current(root: String = "res://") -> String:
	var from_git := _from_git(ProjectSettings.globalize_path(root).path_join(".git"))
	if not from_git.is_empty():
		return from_git
	var from_stamp := _from_stamp(root.path_join("build_revision.txt"))
	if not from_stamp.is_empty():
		return from_stamp
	return FALLBACK

static func label_text(root: String = "res://") -> String:
	var revision := current(root)
	return revision if revision == FALLBACK else "build " + revision

static func _short(value: String) -> String:
	var hash := value.strip_edges()
	if hash.length() < 7 or not hash.is_valid_hex_number():
		return ""
	return hash.substr(0, 7).to_lower()

static func _from_stamp(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return _short(FileAccess.get_file_as_string(path))

static func _from_git(git_dir: String) -> String:
	var head_path := git_dir.path_join("HEAD")
	if not FileAccess.file_exists(head_path):
		return ""
	var head := FileAccess.get_file_as_string(head_path).strip_edges()
	if not head.begins_with("ref:"):
		return _short(head)  # detached HEAD holds the hash itself
	var ref := head.substr(4).strip_edges()
	var ref_path := git_dir.path_join(ref)
	if FileAccess.file_exists(ref_path):
		return _short(FileAccess.get_file_as_string(ref_path))
	var packed := git_dir.path_join("packed-refs")
	if FileAccess.file_exists(packed):
		for line in FileAccess.get_file_as_string(packed).split("\n"):
			var parts := line.strip_edges().split(" ")
			if parts.size() == 2 and parts[1] == ref:
				return _short(parts[0])
	return ""
