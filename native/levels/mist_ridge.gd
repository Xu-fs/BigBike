extends RefCounted
## Loose approach, exposed wet S bend, short climb on the opposite side.
const Route = preload("res://levels/trail_route.gd")
const ID := &"mist_ridge_v1"
const TITLE := "雾岭栈道"
const HINTS := {
	&"lookout":"瞭望台 · 交替起步",
	&"scree":"碎石坡 · 入弯前收脚",
	&"boardwalk":"湿滑栈道 · 小幅压弯",
	&"refuge":"避雨亭 · 轮踩爬坡"
}

static func build() -> Route:
	var route := Route.new()
	route.route_id = ID
	route.append_section(&"lookout",0,[Vector3(0,0,6),Vector3(0,0,-7),
		Vector3(-4,0.5,-19),Vector3(-4,0.5,-27)])
	route.append_section(&"scree",1,[Vector3(-4,0.5,-34),Vector3(3,-0.5,-50),Vector3(3,-0.5,-58)])
	route.append_section(&"boardwalk",2,[Vector3(3,-0.5,-64),Vector3(-5,-0.5,-81),
		Vector3(-4,-0.5,-90),Vector3(4,-0.5,-106),Vector3(4,-0.5,-114)])
	route.append_section(&"refuge",0,[Vector3(4,-0.5,-120),Vector3(0,0.3,-135),Vector3(0,0.3,-144)])
	for segment in route.segments:
		segment.width = 3.8 if segment.surface==2 else 4.4
		segment.rails = segment.surface!=0
	return route
