extends RefCounted
## 색과 모양으로 그림을 만든다(색깔·모양 맞추기의 보기와 문제).

const PATHS := {
	"circle": '<circle cx="50" cy="50" r="38"/>',
	"square": '<rect x="15" y="15" width="70" height="70" rx="6"/>',
	"triangle": '<path d="M50 15 L88 83 H12 Z"/>',
	"star": '<polygon points="50,12 62,37 89,41 69,60 74,87 50,74 26,87 31,60 11,41 38,37"/>',
	"heart": '<path d="M50 86 C18 62 10 48 12 34 C15 16 40 10 50 32 C60 10 85 16 88 34 C90 48 82 62 50 86 Z"/>',
	"flower": '<circle cx="50" cy="27" r="17"/><circle cx="72" cy="43" r="17"/><circle cx="64" cy="69" r="17"/><circle cx="36" cy="69" r="17"/><circle cx="28" cy="43" r="17"/><circle cx="50" cy="50" r="18"/>',
}


static func texture(shape: String, color: Color) -> Texture2D:
	var hex := "#" + color.to_html(false)
	var edge := "#" + color.darkened(0.18).to_html(false)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" viewBox="0 0 100 100">'
	svg += '<g fill="%s" stroke="%s" stroke-width="10" stroke-linejoin="round">%s</g>' % [edge, edge, PATHS[shape]]
	svg += '<g fill="%s">%s</g>' % [hex, PATHS[shape]]
	if shape == "flower":
		svg += '<circle cx="50" cy="50" r="12" fill="#ffffff"/>'
	var image := Image.new()
	image.load_svg_from_string(svg + "</svg>", 4.0)
	return ImageTexture.create_from_image(image)
