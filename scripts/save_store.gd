extends RefCounted
## 저장 글(JSON) 한 덩어리를 읽고 쓴다. 웹은 브라우저 localStorage, 그 밖에는 user:// 파일.
## 저장소가 막힌 브라우저(사생활 보호 모드 등)에서도 게임은 그대로 돌아간다.

static var key := "car-world.save"   # 테스트는 다른 이름으로 바꿔 진짜 저장을 건드리지 않는다


static func read(name := key) -> String:
	if OS.has_feature("web"):
		var got: Variant = JavaScriptBridge.eval(
			"(function(){try{return localStorage.getItem(%s)||''}catch(e){return ''}})()" % JSON.stringify(name), true)
		return got if got is String else ""
	if not FileAccess.file_exists(_path(name)):
		return ""
	return FileAccess.get_file_as_string(_path(name))


static func write(text: String, name := key) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try{localStorage.setItem(%s,%s)}catch(e){}" % [JSON.stringify(name), JSON.stringify(text)], true)
		return
	var file := FileAccess.open(_path(name), FileAccess.WRITE)
	if file:
		file.store_string(text)


static func _path(name: String) -> String:
	return "user://%s.json" % name
