class_name StandMenuBoard
extends MeshInstance3D
## Event-driven chalkboard menu. No _process: the Label3D is rewritten only when a signal arrives.
## Connect from your (server-synced) stand state:  board.bind_source(stand_state, &"menu_changed")
## Payload: Array of Dictionary {id, name, price, stock}.

signal text_changed(text: String)

@export var title := "MENU"
@export var currency := "g"
@export var sold_out_text := "habis"
@export var label_path: NodePath = ^"Label3D"

var _items: Dictionary = {}   # id -> {name, price, stock}
var _order: Array = []


func bind_source(source: Object, signal_name: StringName = &"menu_changed") -> void:
	if source and source.has_signal(signal_name) and not source.is_connected(signal_name, apply_menu):
		source.connect(signal_name, apply_menu)


func apply_menu(items: Array) -> void:
	_items.clear()
	_order.clear()
	for it in items:
		_items[it["id"]] = {"name": it.get("name", ""), "price": int(it.get("price", 0)), "stock": int(it.get("stock", 0))}
		_order.append(it["id"])
	_refresh()


## Single stock/price change (cheaper to call than resending the whole menu).
func update_item(id: Variant, price: int, stock: int) -> void:
	if not _items.has(id):
		return
	_items[id]["price"] = price
	_items[id]["stock"] = stock
	_refresh()


func _refresh() -> void:
	var lines: PackedStringArray = [title]
	for id in _order:
		var it: Dictionary = _items[id]
		var tail := sold_out_text if it["stock"] <= 0 else "%d%s  x%d" % [it["price"], currency, it["stock"]]
		lines.append("%s  %s" % [it["name"], tail])
	var text := "\n".join(lines)
	var label := get_node_or_null(label_path) as Label3D
	if label and label.text != text:
		label.text = text
	text_changed.emit(text)
