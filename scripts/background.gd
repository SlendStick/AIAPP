class_name ArenaBackground
extends Node2D
## Procedurally drawn "Pit" arena: moonlit temple, torches with flickering
## flames, crowd silhouettes, hanging banners and glowing ground cracks.
## Everything is drawn in _draw() so the game needs no image assets.

const GROUND_Y := 556.0
const W := 1152.0
const H := 648.0

var time: float = 0.0


func _process(delta: float) -> void:
	time += delta
	queue_redraw()


func _draw() -> void:
	_draw_sky()
	_draw_moon()
	_draw_mountains()
	_draw_temple()
	_draw_crowd()
	_draw_pillars_and_torches()
	_draw_ground()
	_draw_fog()


func _draw_sky() -> void:
	var top := Color(0.045, 0.03, 0.10)
	var mid := Color(0.10, 0.045, 0.11)
	var hor := Color(0.24, 0.08, 0.10)
	var bands := 28
	for i in bands:
		var t0 := float(i) / float(bands)
		var c: Color
		if t0 < 0.55:
			c = top.lerp(mid, t0 / 0.55)
		else:
			c = mid.lerp(hor, (t0 - 0.55) / 0.45)
		draw_rect(Rect2(0, t0 * GROUND_Y, W, GROUND_Y / bands + 1.0), c, true)
	# stars (deterministic twinkle)
	for i in 70:
		var sx := fmod(float(i * 173) * 1.37, W)
		var sy := fmod(float(i * 91) * 0.73, 300.0)
		var tw := 0.35 + 0.3 * sin(time * 1.7 + float(i) * 1.9)
		if sy < 300.0:
			draw_circle(Vector2(sx, sy), 1.3, Color(0.9, 0.9, 0.95, tw))


func _draw_moon() -> void:
	var c := Vector2(892.0, 108.0)
	for i in range(5, 0, -1):
		draw_circle(c, 58.0 + float(i) * 9.0, Color(0.85, 0.8, 0.7, 0.028))
	draw_circle(c, 52.0, Color(0.93, 0.89, 0.79))
	draw_circle(c + Vector2(14, -10), 8.0, Color(0.80, 0.75, 0.66, 0.8))
	draw_circle(c + Vector2(-16, 14), 6.0, Color(0.80, 0.75, 0.66, 0.8))
	draw_circle(c + Vector2(4, 22), 5.0, Color(0.82, 0.77, 0.68, 0.8))
	draw_circle(c + Vector2(-26, -18), 4.0, Color(0.82, 0.77, 0.68, 0.7))


func _draw_mountains() -> void:
	var col := Color(0.08, 0.05, 0.13)
	var left := PackedVector2Array([
		Vector2(0, GROUND_Y), Vector2(0, 330), Vector2(120, 290), Vector2(210, 350),
		Vector2(300, 310), Vector2(380, GROUND_Y),
	])
	draw_colored_polygon(left, col)
	var right := PackedVector2Array([
		Vector2(W, GROUND_Y), Vector2(W, 320), Vector2(1010, 285), Vector2(940, 355),
		Vector2(850, 318), Vector2(790, GROUND_Y),
	])
	draw_colored_polygon(right, col)


func _draw_temple() -> void:
	var stone := Color(0.115, 0.085, 0.14)
	var stone2 := Color(0.16, 0.11, 0.17)
	var cx := W * 0.5
	# stepped pyramid tiers
	var tiers := [
		[470.0, 436.0, 30.0],
		[400.0, 406.0, 30.0],
		[330.0, 376.0, 30.0],
	]
	var y := GROUND_Y - 120.0
	for t in tiers:
		var wdt: float = t[0]
		var top_y: float = t[1]
		var tier_h: float = t[2]
		draw_rect(Rect2(cx - wdt * 0.5, top_y, wdt, maxf(tier_h, y - top_y)), stone, true)
		draw_line(Vector2(cx - wdt * 0.5, top_y), Vector2(cx + wdt * 0.5, top_y), stone2, 3.0)
		y = top_y
	# central staircase highlight
	var stair := PackedVector2Array([
		Vector2(cx - 26, GROUND_Y - 30), Vector2(cx + 26, GROUND_Y - 30),
		Vector2(cx + 12, 346), Vector2(cx - 12, 346),
	])
	draw_colored_polygon(stair, Color(0.19, 0.14, 0.20, 0.9))
	# altar block + dragon idol silhouette on top
	draw_rect(Rect2(cx - 55, 316, 110, 30), stone2, true)
	draw_rect(Rect2(cx - 40, 298, 80, 18), stone, true)
	# two obelisks with glowing tips
	for sx in [-1.0, 1.0]:
		var bx: float = cx + float(sx) * 150.0
		var ob := PackedVector2Array([
			Vector2(bx - 13, 436), Vector2(bx + 13, 436), Vector2(bx + 7, 330), Vector2(bx, 314), Vector2(bx - 7, 330),
		])
		draw_colored_polygon(ob, stone2)
		var glow := 0.5 + 0.5 * sin(time * 2.4 + sx)
		draw_circle(Vector2(bx, 322), 5.0 + glow * 2.0, Color(1.0, 0.55, 0.15, 0.35 + glow * 0.4))


func _draw_crowd() -> void:
	# row of spectator silhouettes on the temple ledge, bobbing
	var base_y := 442.0
	for i in 44:
		var x := 210.0 + float(i) * 17.0 + sin(float(i) * 7.3) * 3.0
		if absf(x - W * 0.5) < 40.0:
			continue
		var bob := sin(time * 2.2 + float(i) * 1.7) * 2.0
		var r := 6.0 + fmod(float(i) * 3.7, 3.0)
		draw_circle(Vector2(x, base_y + bob), r, Color(0.05, 0.04, 0.07, 0.9))
		draw_rect(Rect2(x - r * 0.9, base_y + bob + r * 0.6, r * 1.8, 10), Color(0.05, 0.04, 0.07, 0.9), true)


func _pillar(x: float, banner_color: Color) -> void:
	var stone := Color(0.13, 0.10, 0.14)
	var lite := Color(0.20, 0.15, 0.19)
	var wdt := 56.0
	draw_rect(Rect2(x - wdt * 0.5, 150, wdt, GROUND_Y - 150), stone, true)
	draw_rect(Rect2(x - wdt * 0.5 - 6, 138, wdt + 12, 18), lite, true)
	draw_rect(Rect2(x - wdt * 0.5 - 6, GROUND_Y - 26, wdt + 12, 26), lite, true)
	for i in 5:
		var ly := 190.0 + float(i) * 68.0
		draw_line(Vector2(x - wdt * 0.5 + 4, ly), Vector2(x + wdt * 0.5 - 4, ly), Color(0, 0, 0, 0.35), 2.0)
	# crack
	draw_polyline(PackedVector2Array([
		Vector2(x - 10, 230), Vector2(x - 2, 262), Vector2(x - 9, 292), Vector2(x - 3, 318),
	]), Color(0, 0, 0, 0.5), 2.0)
	# hanging banner with wavy bottom
	var bx := x + wdt * 0.5 + 4.0
	var wave := sin(time * 2.0 + x) * 4.0
	var bnr := PackedVector2Array([
		Vector2(bx, 156), Vector2(bx + 30, 156), Vector2(bx + 30 + wave, 252),
		Vector2(bx + 15, 240 + wave), Vector2(bx + wave, 252),
	])
	draw_colored_polygon(bnr, banner_color)
	draw_line(Vector2(bx + 4, 168), Vector2(bx + 26, 168), Color(0.95, 0.8, 0.4, 0.8), 3.0)
	draw_circle(Vector2(bx + 15 + wave * 0.5, 210), 6.0, Color(0.95, 0.8, 0.4, 0.85))


func _flame(pos: Vector2, scale_f: float, phase: float) -> void:
	var flick := 0.82 + 0.18 * sin(time * 11.0 + phase) + 0.10 * sin(time * 23.0 + phase * 2.0)
	var h := 34.0 * scale_f * flick
	var wdt := 11.0 * scale_f
	# outer glow
	draw_circle(pos + Vector2(0, -h * 0.35), 30.0 * scale_f, Color(1.0, 0.5, 0.12, 0.07))
	draw_circle(pos + Vector2(0, -h * 0.35), 18.0 * scale_f, Color(1.0, 0.55, 0.15, 0.10))
	var lean := sin(time * 7.0 + phase) * 3.0
	var outer := PackedVector2Array([
		pos + Vector2(-wdt, 0), pos + Vector2(lean, -h),
		pos + Vector2(wdt, 0),
	])
	draw_colored_polygon(outer, Color(0.98, 0.45, 0.08, 0.9))
	var inner := PackedVector2Array([
		pos + Vector2(-wdt * 0.55, 0), pos + Vector2(lean * 0.6, -h * 0.62),
		pos + Vector2(wdt * 0.55, 0),
	])
	draw_colored_polygon(inner, Color(1.0, 0.75, 0.25, 0.95))
	var core := PackedVector2Array([
		pos + Vector2(-wdt * 0.28, 0), pos + Vector2(lean * 0.3, -h * 0.34),
		pos + Vector2(wdt * 0.28, 0),
	])
	draw_colored_polygon(core, Color(1.0, 0.95, 0.75, 0.98))


func _torch(x: float, y: float, phase: float) -> void:
	# wall torch: bracket + flame
	draw_line(Vector2(x, y + 16), Vector2(x, y - 6), Color(0.16, 0.10, 0.08), 5.0)
	draw_rect(Rect2(x - 7, y - 12, 14, 8), Color(0.25, 0.16, 0.10), true)
	_flame(Vector2(x, y - 12), 0.9, phase)


func _brazier(x: float, phase: float) -> void:
	var fy := GROUND_Y - 8.0
	# stand
	draw_polyline(PackedVector2Array([
		Vector2(x - 14, fy), Vector2(x, fy - 26), Vector2(x + 14, fy),
	]), Color(0.14, 0.09, 0.07), 4.0)
	# bowl
	var bowl := PackedVector2Array([
		Vector2(x - 22, fy - 34), Vector2(x + 22, fy - 34), Vector2(x + 12, fy - 20), Vector2(x - 12, fy - 20),
	])
	draw_colored_polygon(bowl, Color(0.22, 0.13, 0.09))
	_flame(Vector2(x, fy - 34), 1.25, phase)


func _draw_pillars_and_torches() -> void:
	_pillar(72.0, Color(0.45, 0.08, 0.10))
	_pillar(W - 72.0, Color(0.08, 0.16, 0.35))
	_torch(72.0, 196.0, 0.0)
	_torch(W - 72.0, 196.0, 2.1)
	_brazier(258.0, 1.2)
	_brazier(W - 258.0, 4.0)
	# chains from top corners
	for side in [0.0, 1.0]:
		var x0: float = 30.0 + float(side) * (W - 60.0)
		var dir := 1.0 if side < 0.5 else -1.0
		for i in 9:
			var p0 := Vector2(x0 + dir * float(i) * 26.0, float(i) * float(i) * 0.55)
			var p1 := Vector2(x0 + dir * float(i + 1) * 26.0, float(i + 1) * float(i + 1) * 0.55)
			draw_line(p0, p1, Color(0.22, 0.20, 0.24, 0.9), 3.0)


func _draw_ground() -> void:
	var gh := H - GROUND_Y
	for i in 10:
		var t0 := float(i) / 10.0
		var c := Color(0.10, 0.075, 0.10).lerp(Color(0.05, 0.035, 0.055), t0)
		draw_rect(Rect2(0, GROUND_Y + t0 * gh, W, gh / 10.0 + 1.0), c, true)
	draw_line(Vector2(0, GROUND_Y), Vector2(W, GROUND_Y), Color(0.85, 0.65, 0.35, 0.5), 2.0)
	# stone slabs
	for i in range(0, 13):
		var x := float(i) * 96.0
		draw_line(Vector2(x, GROUND_Y + 3), Vector2(x - 8.0, H), Color(0, 0, 0, 0.35), 2.0)
	draw_line(Vector2(0, GROUND_Y + 40), Vector2(W, GROUND_Y + 40), Color(0, 0, 0, 0.35), 2.0)
	# glowing lava cracks pulsing near center
	var pulse := 0.55 + 0.35 * sin(time * 2.8)
	var crack := PackedVector2Array([
		Vector2(430, GROUND_Y + 52), Vector2(480, GROUND_Y + 64), Vector2(535, GROUND_Y + 58),
		Vector2(590, GROUND_Y + 70), Vector2(660, GROUND_Y + 62), Vector2(720, GROUND_Y + 72),
	])
	draw_polyline(crack, Color(1.0, 0.42, 0.08, pulse * 0.35), 6.0)
	draw_polyline(crack, Color(1.0, 0.62, 0.15, pulse), 2.5)
	var crack2 := PackedVector2Array([
		Vector2(535, GROUND_Y + 58), Vector2(560, GROUND_Y + 82), Vector2(545, GROUND_Y + 90),
	])
	draw_polyline(crack2, Color(1.0, 0.62, 0.15, pulse * 0.8), 2.0)


func _draw_fog() -> void:
	for i in 3:
		var y := 492.0 + float(i) * 26.0
		var off := sin(time * 0.23 + float(i) * 2.1) * 40.0
		draw_rect(Rect2(-40 + off, y, W + 80, 16), Color(0.75, 0.72, 0.8, 0.035), true)
	# soft vignette edges
	draw_rect(Rect2(0, 0, W, 10), Color(0, 0, 0, 0.35), true)
	draw_rect(Rect2(0, H - 10, W, 10), Color(0, 0, 0, 0.35), true)
	draw_rect(Rect2(0, 0, 12, H), Color(0, 0, 0, 0.30), true)
	draw_rect(Rect2(W - 12, 0, 12, H), Color(0, 0, 0, 0.30), true)
