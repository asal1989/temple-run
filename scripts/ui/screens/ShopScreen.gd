extends Control
## Spends coins on power-up stock - one purchased charge of a power-up that a
## future run can start with. Kept to in-game currency only, per the brief's
## instruction that REVIVE (and by extension any other paid convenience) uses
## coins/gems rather than a real-money purchase flow.

const OFFERS := [
	{"id": &"shield", "label": "Shield", "cost": 80, "icon": "res://assets/ui/icons/shield.png"},
	{"id": &"coin_magnet", "label": "Coin Magnet", "cost": 60, "icon": "res://assets/ui/icons/magnet.png"},
	{"id": &"speed_boost", "label": "Speed Boost", "cost": 60, "icon": "res://assets/ui/icons/speed.png"},
]

@onready var _ui: UIManager = get_node("/root/Main/UIManager")
@onready var _coins_label: Label = $Panel/Coins
@onready var _rows: VBoxContainer = $Panel/Rows

var _row_buttons: Dictionary = {}


func _ready() -> void:
	$Panel/Back.pressed.connect(func(): _ui.pop())
	for offer in OFFERS:
		_build_row(offer)


func on_shown() -> void:
	_refresh()


func _build_row(offer: Dictionary) -> void:
	var row := HBoxContainer.new()
	if offer.has("icon"):
		var icon := TextureRect.new()
		icon.texture = load(offer["icon"])
		icon.custom_minimum_size = Vector2(28, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
	var label := Label.new()
	label.custom_minimum_size = Vector2(220, 0)
	label.text = "%s  (%d coins)" % [offer["label"], offer["cost"]]
	var button := Button.new()
	button.text = "BUY"
	button.custom_minimum_size = Vector2(120, 0)
	button.pressed.connect(func(): _buy(offer); _refresh())
	row.add_child(label)
	row.add_child(button)
	_rows.add_child(row)
	_row_buttons[offer["id"]] = button


func _buy(offer: Dictionary) -> void:
	var coins: int = int(SaveManager.data.get("coins", 0))
	if coins < int(offer["cost"]):
		return
	SaveManager.data["coins"] = coins - int(offer["cost"])
	var stock: Dictionary = SaveManager.data.get("powerup_stock", {})
	var id: String = str(offer["id"])
	stock[id] = int(stock.get(id, 0)) + 1
	SaveManager.data["powerup_stock"] = stock
	SaveManager.request_save()


func _refresh() -> void:
	_coins_label.text = "%d" % int(SaveManager.data.get("coins", 0))
	var coins: int = int(SaveManager.data.get("coins", 0))
	for offer in OFFERS:
		(_row_buttons[offer["id"]] as Button).disabled = coins < int(offer["cost"])
