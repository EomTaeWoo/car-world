extends "res://tests/flow_helper.gd"
## v1.12 완료 기준 가운데 기기 없이 볼 수 있는 것을 확인한다: 안드로이드의 뒤로 가기 단추, 파일에 남는 저장, 웹과 같은 화면 자리, 앱 설정.
## 설치와 시작, 강제로 끈 뒤의 저장은 tools/check_android.sh가 가상 기기에서 본다.

const SAVE := '{"version":1,"coins":30,"stickers":5,"unlocked":["garage","racing"],"car":"basic","garage":{"basic":{"color":"red"}},"intro_done":true,"cleared":["garage/tire","garage/fuel"],"trophies":[],"stories":["garage","racing"],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st17"
	SaveStore.key = "test-stage17"
	settings()
	await first_time()
	await back()
	await keep()
	finish_test()


func settings() -> void:
	check(ProjectSettings.get_setting("application/config/quit_on_go_back") == false, "뒤로 가기를 눌러도 엔진이 앱을 바로 닫지 않는다")
	check(ProjectSettings.get_setting("display/window/energy_saving/keep_screen_on") == true, "놀이하는 동안 화면이 꺼지지 않는다")
	check(ProjectSettings.get_setting("display/window/handheld/orientation") == DisplayServer.SCREEN_SENSOR_LANDSCAPE, "가로 화면으로 고정하고 좌우 어느 쪽으로든 돌아간다")


func press_back() -> void:
	main.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)


func first_time() -> void:
	SaveStore.write("")
	GameState.load_game()
	await start()
	check(main.place == "intro" and main.at_home(), "시작 의식에서는 뒤로 가면 앱을 나간다")


func back() -> void:
	SaveStore.write(SAVE)
	GameState.load_game()
	await start()
	check(main.place == "map" and main.at_home(), "월드맵에서는 뒤로 가면 앱을 나간다")
	check(main.hud.position.x == 0.0 and main.hud.size.x == get_viewport().get_visible_rect().size.x, "안드로이드가 아니면 단추의 자리가 전과 같다")
	main._open_parents()
	check(not main.at_home(), "부모님 설정이 열려 있으면 나가지 않는다")
	press_back()
	await wait(0.1)
	check(main.place == "map" and not is_instance_valid(main.parents) and main.at_home(), "뒤로 가면 부모님 설정만 닫힌다")
	await visit("garage")
	check(not main.at_home(), "마을에서는 나가지 않는다")
	await enter("tire")
	press_back()
	check(not main.at_home(), "화면이 바뀌는 동안 또 눌러도 나가지 않는다")
	await until(func() -> bool: return main.in_village() and not main.switching, 4.0)
	check(main.in_village(), "미션에서 뒤로 가면 마을로 간다")
	press_back()
	await until(func() -> bool: return main.place == "map" and not main.switching, 4.0)
	check(main.at_home(), "마을에서 뒤로 가면 월드맵으로 간다")


## 앱에서는 user:// 파일에 저장한다
func keep() -> void:
	GameState.set_car_color("purple")
	check(FileAccess.file_exists("user://test-stage17.json") and SaveStore.read().contains("purple"), "고른 색이 바로 기기 안의 파일에 저장된다")
	GameState.load_game()
	await start()
	check(GameState.car_color == "purple" and GameState.coins == 30 and GameState.stickers == 5, "다시 켜면 색과 코인과 별이 그대로다")
