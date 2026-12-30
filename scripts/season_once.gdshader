shader_type canvas_item;
render_mode blend_disabled;
// 계절 옷을 입힌 그림을 한 번만 그려 둘 때 쓴다(scripts/scenery.gd의 dress_once). 투명한 정도까지 그대로 옮긴다.
#include "res://scripts/season.gdshaderinc"
uniform int season = 0;
uniform float light = 0.62;
uniform float road = 0.0;
uniform float leaf = 1.0;

void fragment() {
	COLOR.rgb = season_dress(COLOR.rgb, season, light, road, leaf);
}
