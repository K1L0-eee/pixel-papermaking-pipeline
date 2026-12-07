extends StaticBody2D

@export var item: InvItem
@onready var pick: AudioStreamPlayer = $pick
var player = null
var _collected: bool = false


func _on_interactable_area_body_entered(body):
	if _collected:
		return
	if body != null and (body.is_in_group("player") or body.has_method("player")):
		_collected = true
		player = body
		if player.has_method("collect"):
			player.collect(item)
		if pick != null:
			pick.play()
		if get_tree() != null:
			await get_tree().create_timer(0.1).timeout
		queue_free()
