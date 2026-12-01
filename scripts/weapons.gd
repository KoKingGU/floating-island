extends RefCounted
## Все виды оружия персонажа. Чтобы добавить новое:
##   1) нарисуйте анимации с именами <id>_<anim>_<направление> в hero_frames.tres;
##   2) добавьте запись в DATA (серия combo и усиленный удар charged);
##   3) выдайте оружие: player.add_weapon("<id>").
##
## Поля удара:
##   anim   — часть имени анимации;
##   type   — "melee" (дуга перед собой), "throw" (бросок), "area" (удар по области);
##   damage — урон;  reach — дальность;  arc — ширина дуги в градусах;
##   strike — кадры, во время которых бьёт melee и делается выпад;
##   lunge  — скорость выпада;
##   chain  — с этого кадра уже может начаться следующий удар;
##   impact — кадр удара о землю (area);  offset — на каком расстоянии впереди;
##   radius — радиус области;  shake — тряска камеры;
##   jump   — высота прыжка по кадрам (в это время персонаж неуязвим);
##   bolt_radius, bolt_damage — молнии после удара.

const DATA := {
	"hands": {
		"name": "Руки",
		"icon": preload("res://assets/icon_hands.png"),
		"color": Color(0.96, 0.89, 0.8),
		"combo": [
			{"anim": "jab", "type": "melee", "damage": 12.0, "reach": 46.0, "arc": 90.0,
				"strike": [0], "lunge": 90.0, "chain": 2, "shake": 1.5},
			{"anim": "kick", "type": "melee", "damage": 15.0, "reach": 52.0, "arc": 150.0,
				"strike": [0], "lunge": 90.0, "chain": 2, "shake": 2.0},
			{"anim": "cross", "type": "melee", "damage": 15.0, "reach": 46.0, "arc": 100.0,
				"strike": [0], "lunge": 110.0, "chain": 2, "shake": 2.0},
			{"anim": "flip", "type": "melee", "damage": 30.0, "reach": 56.0, "arc": 180.0,
				"strike": [0, 1, 2], "lunge": 140.0, "chain": 99, "shake": 4.0},
		],
		"charged": {"anim": "flip", "type": "melee", "damage": 55.0, "reach": 66.0, "arc": 220.0,
			"strike": [0, 1, 2], "lunge": 220.0, "chain": 99, "shake": 7.0},
		"pose": ["jab", 2],
		"finisher": ["jab", "kick", "cross"],
	},
	"axe": {
		"name": "Грозовая секира",
		"icon": preload("res://assets/icon_axe.png"),
		"item": preload("res://assets/axe_item.png"),
		"color": Color(0.55, 0.9, 1.0),
		"combo": [
			{"anim": "swing", "type": "melee", "damage": 28.0, "reach": 64.0, "arc": 220.0,
				"strike": [2, 3, 4], "lunge": 70.0, "chain": 5, "shake": 3.0},
			{"anim": "throw", "type": "throw", "damage": 26.0,
				"strike": [], "lunge": 0.0, "chain": 5, "shake": 3.0},
			{"anim": "slam", "type": "area", "damage": 48.0, "offset": 36.0, "radius": 52.0,
				"impact": 6, "strike": [5], "lunge": 80.0, "chain": 99, "shake": 8.0},
		],
		"charged": {"anim": "leap", "type": "area", "damage": 55.0, "offset": 40.0, "radius": 56.0,
			"impact": 9, "strike": [2, 3, 4, 5, 6, 7, 8], "lunge": 80.0, "chain": 99, "shake": 12.0,
			"jump": [0.0, 8.0, 16.0, 22.0, 24.0, 24.0, 22.0, 18.0, 12.0, 0.0, 0.0, 0.0],
			"bolt_radius": 88.0, "bolt_damage": 35.0},
		"pose": ["leap", 1],
		"finisher": ["swing", "slam"],
	},
}
