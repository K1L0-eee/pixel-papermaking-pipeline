extends StaticBody2D

@export var item: InvItem
@onready var pick: AudioStreamPlayer = $pick
var player = null 

func _on_interactable_area_body_entered(body):
	if body.has_method("player"):
		player = body
		playercollect()
		pick.play()
		await get_tree().create_timer(0.1).timeout
		self.queue_free()
		
func playercollect():
	player.collect(item)
	pick.play()
