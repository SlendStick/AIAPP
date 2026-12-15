class_name HealthBar
extends Control
## Mortal-Kombat-style slanted health bar with a trailing "ghost" damage bar
## and round-win pips at the inner end. Mirrored bars drain toward the center.

var value: float = 100.0:
	set(v):
		value = clampf(v, 0.0, max_value)
		queue_redraw()
var max_value: float = 100.0
var ghost: float = 100.0
var mirrored: bool = false
var wins: int = 0:
	set(v):
		wins = v
		queue_redraw()
var fill_color: Color = Color(0.95, 0.78, 0.15)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if ghost > value:
		ghost = maxf(value, ghost - delta * 55.0)
		queue_redraw()
	elif ghost < value:
		ghost = value
		queue_redraw()


func reset_bar() -> void:
	value = max_value
	ghost = max_value
	queue_redraw()


func _slant_points(w: float, h: float, frac: float) -> PackedVector2Array:
	# Bar of total width w; slant amount is drawn from the OUTER edge.
	var slant := 14.0
	if not mirrored:
		return PackedVector2Array([
			Vector2(0, slant), Vector2(w * frac, slant), Vector2(w * frac - slant, h), Vector2(-slant, h)
		])
	else:
		return PackedVector2Array([
			Vector2(w - w * frac + slant, slant), Vector2(w + slant, slant), Vector2(w, h), Vector2(w - w * frac, h)
		])


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0:
		return
	# background plate
	var bg := _slant_points(w, h, 1.0)
	draw_colored_polygon(bg, Color(0.07, 0.05, 0.06, 0.92))
	# ghost (recent damage) behind the real fill
	var gf := clampf(ghost / maxf(1.0, max_value), 0.0, 1.0)
	if gf > 0.001:
		draw_colored_polygon(_inset_poly(w, h, gf), Color(0.88, 0.25, 0.18, 0.95))
	# main fill
	var f := clampf(value / maxf(1.0, max_value), 0.0, 1.0)
	if f > 0.001:
		draw_colored_polygon(_inset_poly(w, h, f, 2.0), fill_color)
		# thin bright top edge (approx: line along top of polygon)
		var shine := _inset_poly(w, h, f, 2.0)
		var top_a := shine[0]
		var top_b := shine[1]
		draw_line(top_a + Vector2(0, 2), top_b + Vector2(0, 2), Color(1, 1, 1, 0.35), 2.0)
	# border
	draw_polyline(_closed(bg), Color(0.92, 0.85, 0.7, 0.9), 2.0)
	# round-win pips near the inner (center-screen) end
	var inner_x := w if not mirrored else 0.0
	for i in 2:
		var px := inner_x + (-14.0 if not mirrored else 14.0) + (14.0 * float(i) * (1.0 if mirrored else -1.0))
		var c := Vector2(px, h + 11.0)
		if i < wins:
			draw_circle(c, 6.0, Color(0.95, 0.3, 0.2))
			draw_circle(c, 6.0, Color(0.95, 0.8, 0.4), false, 1.5)
		else:
			draw_circle(c, 6.0, Color(0.1, 0.08, 0.09, 0.8))
			draw_arc(c, 6.0, 0.0, TAU, 16, Color(0.8, 0.75, 0.65, 0.7), 1.5)


func _inset_poly(w: float, h: float, frac: float, inset: float = 0.0) -> PackedVector2Array:
	var pts := _slant_points(w, h, frac)
	# simple inset: shrink toward vertical center by `inset` px top/bottom
	var out := PackedVector2Array()
	for p in pts:
		var y := p.y
		if y < h * 0.5:
			y += inset
		else:
			y -= inset
		out.append(Vector2(p.x, y))
	return out


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array(pts)
	if pts.size() > 0:
		out.append(pts[0])
	return out
