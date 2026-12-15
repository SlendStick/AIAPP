class_name FighterProjectile
extends Node2D
## Energy projectile fired by a fighter's special move. Draws itself as a
## glowing orb with a fading trail. Collision is resolved by the game (main).

var source = null  # Fighter (untyped to avoid cyclic class refs)
var game = null   # Main
var dir: int = 1
var speed: float = 520.0
var damage: int = 8
var color: Color = Color(1.0, 0.6, 0.15)
var radius: float = 11.0
var life: float = 1.6
var dead: bool = false

var trail: Array = []  # {p: Vector2 (local offset), a: float}
var _age: float = 0.0


func _physics_process(delta: float) -> void:
	if dead:
		return
	_age += delta
	life -= delta
	position.x += float(dir) * speed * delta
	# trail history (store world offset from current pos at spawn time)
	trail.append({"lx": position.x, "ly": position.y, "a": 1.0})
	if trail.size() > 14:
		trail.pop_front()
	for i in range(trail.size() - 1, -1, -1):
		var t: Dictionary = trail[i]
		t["a"] = float(t["a"]) - delta * 3.2
		if float(t["a"]) <= 0.0:
			trail.remove_at(i)
		else:
			trail[i] = t
	if position.x < 30.0 or position.x > 1122.0 or life <= 0.0:
		_expire()
		return
	if game != null:
		game.on_projectile_moved(self)
	queue_redraw()


func _expire() -> void:
	if dead:
		return
	dead = true
	if game != null:
		game.on_projectile_despawn(self)
	queue_free()


func kill() -> void:
	_expire()


func _draw() -> void:
	# trail (convert stored world positions to local)
	for t in trail:
		var d: Dictionary = t
		var lp := Vector2(float(d["lx"]) - position.x, float(d["ly"]) - position.y)
		var a := float(d["a"])
		var c := color
		c.a = a * 0.35
		draw_circle(lp, radius * (0.4 + 0.5 * a), c)
	# flame tail opposite travel direction
	var f := float(dir)
	var flick := 1.0 + 0.25 * sin(_age * 40.0)
	var tail := PackedVector2Array([
		Vector2(-f * radius * 2.6 * flick, 0),
		Vector2(-f * radius * 0.4, -radius * 0.85),
		Vector2(-f * radius * 0.4, radius * 0.85),
	])
	var tc := color
	tc.a = 0.65
	draw_colored_polygon(tail, tc)
	# glow layers
	for i in range(3, 0, -1):
		var gc := color
		gc.a = 0.16
		draw_circle(Vector2.ZERO, radius * (1.0 + 0.35 * float(i)), gc)
	draw_circle(Vector2.ZERO, radius, color)
	draw_circle(Vector2(-f * radius * 0.2, 0), radius * 0.55, Color(1, 1, 1, 0.95))
