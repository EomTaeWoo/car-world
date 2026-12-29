extends Node
## 단계 0 화면을 OUT_DIR(기본 /tmp)에 st0_*.png로 저장한다.

const SaveStore := preload("res://scripts/save_store.gd")


func _ready() -> void:
	SaveStore.key = "test-stage0-shots"
	SaveStore.write("")
	GameState.load_game()
	GameState.finish_intro()
	var main: Node = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	await shot("map", 0.5)
	main.screen.choose("cinema")
	await shot("locked", 0.6)
	GameState.unlock("racing")
	GameState.add_coins(12)
	GameState.add_stickers(3)
	main.screen.choose("racing")
	await shot("drive", 0.7)
	await shot("village", 3.0)
	SaveStore.write("")
	get_tree().quit()


func shot(title: String, after: float) -> void:
	await get_tree().create_timer(after).timeout
	await RenderingServer.frame_post_draw
	var dir := OS.get_environment("OUT_DIR") if OS.has_environment("OUT_DIR") else "/tmp"
	get_viewport().get_texture().get_image().save_png("%s/st0_%s.png" % [dir, title])
