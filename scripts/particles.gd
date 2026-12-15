class_name ParticleBurst
extends Node2D
## Lightweight pooled particle burst: sparks, blood droplets, explosion debris.
## One node can serve several bursts; particles carry their own lifetime.

var particles: Array = []  # each: {p:Vector2, v:Vector2, life:float, max_life:float, size:float, color:Color, grav:float, rect:bool}
var max_particles: int = 400


func burst(pos: Vector2, color: Color, count: int, speed: float, life: float, size: float, gravity: float = 900.0, spread_angle: float = TAU, base_angle: float = 0.0) -> void:
	for i in count:
		if particles.size() >= max_particles:
			particles.pop_front()
		var ang := base_angle + randf_range(-spread_angle * 0.5, spread_angle * 0.5)
		var sp := speed * randf_range(0.25, 1.0)
		var l := life * randf_range(0.5, 1.15)
		particles.append({
			"p": pos + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0)),
			"v": Vector2(cos(ang), sin(ang)) * sp,
			"life": l,
			"max_life": l,
			"size": size * randf_range(0.6, 1.4),
			"color": color,
			"grav": gravity,
			"rect": randf() < 0.45,
		})
	queue_redraw()


func _physics_process(delta: float) -> void:
	if particles.is_empty():
		return
	for i in range(particles.size() - 1, -1, -1):
		var pt: Dictionary = particles[i]
		pt["life"] = float(pt["life"]) - delta
		if float(pt["life"]) <= 0.0:
			particles.remove_at(i)
			continue
		var v: Vector2 = pt["v"]
		v.y += float(pt["grav"]) * delta
		v.x *= 1.0 - 1.6 * delta
		pt["v"] = v
		pt["p"] = Vector2(pt["p"]) + v * delta
		particles[i] = pt
	queue_redraw()


func _draw() -> void:
	for pt in particles:
		var d: Dictionary = pt
		var a := clampf(float(d["life"]) / maxf(0.001, float(d["max_life"])), 0.0, 1.0)
		var c: Color = d["color"]
		c.a *= a
		var p: Vector2 = d["p"]
		var s := float(d["size"])
		if bool(d["rect"]):
			draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s) * 1.6), c, true)
		else:
			draw_circle(p, s * 0.6, c)
