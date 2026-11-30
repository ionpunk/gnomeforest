class_name UniqueArtChooser
extends Node

# Right-click menu for art from a UniqueArt pool (shore art, logs): pick a look for this one
# placement, remembered across sessions. Looks another placement already shows are listed but
# greyed out, so no sprite is ever used twice. "Reject look..." moves a candidate out of the pool.
# A target is {key, pool, label, asset_id, on_change: Callable}.

const REJECT_BASE_ID := 2000

var menu: PopupMenu
var confirm: ConfirmationDialog
var target := {}
var pending_reject := ""

func open(new_target: Dictionary, screen_point: Vector2i, used_elsewhere: Dictionary) -> void:
	target = new_target
	_ensure_nodes()
	menu.clear()
	var pool := str(target.pool)
	var names := UniqueArt.candidates(pool)
	var current := UniqueArt.chosen(str(target.key))
	menu.add_item("%s: choose a look" % str(target.label), -1)
	menu.set_item_disabled(0, true)
	for position in names.size():
		var candidate := str(names[position])
		var taken := used_elsewhere.has(candidate)
		menu.add_icon_radio_check_item(UniqueArt.thumbnail(pool, candidate),
			"Look %s%s" % [candidate, " (used elsewhere)" if taken else ""], position)
		menu.set_item_checked(menu.item_count - 1, candidate == current)
		menu.set_item_disabled(menu.item_count - 1, taken)
	if not names.is_empty():
		menu.add_separator()
		for position in names.size():
			menu.add_item("Reject look %s..." % names[position], REJECT_BASE_ID + position)
	ReworkArtLedger.append_menu_items(menu, str(target.asset_id))
	menu.popup(Rect2i(screen_point, Vector2i.ZERO))

func _ensure_nodes() -> void:
	if menu == null:
		menu = PopupMenu.new()
		menu.name = "UniqueArtChooser"
		menu.id_pressed.connect(_on_id)
		add_child(menu)
	if confirm == null:
		confirm = ConfirmationDialog.new()
		confirm.name = "UniqueArtRejectConfirm"
		confirm.ok_button_text = "Move aside"
		confirm.confirmed.connect(_on_reject_confirmed)
		add_child(confirm)

func _on_id(id: int) -> void:
	if ReworkArtLedger.handle_menu_id(id, str(target.asset_id), "prop", str(target.label)):
		return
	var names := UniqueArt.candidates(str(target.pool))
	if id >= REJECT_BASE_ID and id - REJECT_BASE_ID < names.size():
		pending_reject = str(names[id - REJECT_BASE_ID])
		confirm.dialog_text = "Move look %s out of the candidates? It goes to the rejected folder and can be moved back by hand." % pending_reject
		confirm.popup_centered()
	elif id >= 0 and id < names.size():
		choose(str(names[id]))

func choose(candidate: String) -> void:
	UniqueArt.choose(str(target.key), candidate)
	var refresh: Variant = target.get("on_change")
	if refresh is Callable:
		(refresh as Callable).call()

func _on_reject_confirmed() -> void:
	if UniqueArt.reject(str(target.pool), pending_reject):
		var refresh: Variant = target.get("on_change")
		if refresh is Callable:
			(refresh as Callable).call()
	pending_reject = ""
