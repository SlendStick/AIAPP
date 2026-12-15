class_name Fighter
extends Node2D
## A 1v1 fighter: movement (walk/jump), attacks (punch, kick, sweep,
## projectile special), blocking, hitstun/knockdown, KO/dazed/victory states.
## The character is drawn procedurally in _draw() from pose joint points,
## so no sprite assets are needed. Human input is polled by player_index;
## an optional AIController can drive the fighter instead.

const GROUND_Y := 556.0
const MIN_X := 86.0
const MAX_X := 1066.0
const GRAVITY := 1750.0

const ATTACKS := {
	"punch": {"startup": 0.06, "active_end": 0.17, "end": 0.34, "reach": 86.0, "height": 140.0, "h": 40.0, "dmg_key": "punch"},
	"kick": {"startup": 0.13, "active_end": 0.27, "end": 0.55, "reach": 102.0, "height": 118.0, "h": 58.0, "dmg_key": "kick"},
	"sweep": {"startup": 0.09, "active_end": 0.25, "end": 0.52, "reach": 92.0, "height": 54.0, "h": 44.0, "dmg_key": "sweep"},
	"special": {"startup": 0.20, "active_end": 0.20, "end": 0.52, "reach": 0.0, "height": 132.0, "h": 0.0, "dmg_key": "special"},
}

var cfg: Dictionary = {}
var player_index: int = 0
var opponent = null
var game = null
var ai = null  # AIController or null

var max_hp: int = 100
var hp: float = 100.0
var dead: bool = false
var facing: int = 1
var velocity: Vector2 = Vector2.ZERO
var grounded: bool = true

var state: String = "idle"  # idle | air | attack | ko | dazed | victory
var atk_kind: String = ""
var atk_t: float = 0.0
var atk_connected: bool = false
var special_spawned: bool = false
var air_attack_used: bool = false

var hitstun_t: float = 0.0
var blockstun_t: float = 0.0
var knockdown_t: float = 0.0
var special_cd: float = 0.0
var hit_flash_t: float = 0.0
var block_flash_t: float = 0.0
var ko_t: float = 0.0
var last_hit_dir: int = 0

var ai_threat: bool = false  # set by game when an enemy projectile is close

var anim_time: float = 0.0
var walk_cycle: float = 0.0
var current_input: Dictionary = {"move": 0, "block": false}
var _prev: Dictionary = {}


func setup(config: Dictionary, idx: int) -> void:
	cfg = config.duplicate()
	player_index = idx
	max_hp = int(cfg.get("hp", 100))
	hp = float(max_hp)
	dead = false
	facing = 1 if idx == 0 else -1
	state = "idle"
	velocity = Vector2.ZERO
	_clear_timers()
	anim_time = randf() * 10.0


func _clear_timers() -> void:
	atk_kind = ""
	atk_t = 0.0
	atk_connected = false
	special_spawned = false
	air_attack_used = false
	hitstun_t = 0.0
	blockstun_t = 0.0
	knockdown_t = 0.0
	special_cd = 0.0
	hit_flash_t = 0.0
	block_flash_t = 0.0
	ko_t = 0.0
	last_hit_dir = 0


func reset_for_round(start_pos: Vector2, face_dir: int) -> void:
	position = start_pos
	facing = face_dir
	hp = float(max_hp)
	dead = false
	state = "idle"
	velocity = Vector2.ZERO
	grounded = true
	current_input = {"move": 0, "block": false}
	_clear_timers()
	modulate = Color.WHITE


# ------------------------------------------------------------------ queries

func height_scale() -> float:
	return float(cfg.get("height_scale", 1.0))


func body_height() -> float:
	var base := 126.0 if is_block_stance() else 170.0
	return base * height_scale()


func get_body_rect() -> Rect2:
	var s := height_scale()
	var bh := body_height()
	return Rect2(position.x - 27.0 * s, position.y - bh, 54.0 * s, bh)


func is_block_stance() -> bool:
	return grounded and bool(current_input.get("block", false)) and state == "idle" and hitstun_t <= 0.0


func is_blocking() -> bool:
	if dead or state == "ko" or state == "dazed":
		return false
	if state == "attack":
		return false
	if blockstun_t > 0.0:
		return true
	if hitstun_t > 0.0 or knockdown_t > 0.0:
		return false
	return bool(current_input.get("block", false))


func is_busy() -> bool:
	return state == "attack" or hitstun_t > 0.0 or knockdown_t > 0.0 or blockstun_t > 0.0


# ------------------------------------------------------------------ damage

func apply_damage(amount: int, from_dir: int, kind: String) -> String:
	if dead or state == "ko" or state == "dazed":
		return "ko"
	last_hit_dir = from_dir
	if is_blocking():
		var chip := 1
		match kind:
			"kick":
				chip = 2
			"sweep":
				chip = maxi(1, int(round(float(amount) * 0.4)))
			"special":
				chip = maxi(1, int(round(float(amount) * 0.2)))
		hp = maxf(0.0, hp - float(chip))
		blockstun_t = 0.16
		block_flash_t = 0.22
		velocity.x = float(from_dir) * (150.0 if kind == "punch" else 240.0)
		if hp <= 0.0:
			_start_death(from_dir)
			return "ko"
		return "blocked"
	# clean hit
	hp = maxf(0.0, hp - float(amount))
	hit_flash_t = 0.12
	if state == "attack":
		state = "air" if not grounded else "idle"
		atk_kind = ""
	match kind:
		"sweep":
			knockdown_t = 0.78
			velocity = Vector2(float(from_dir) * 270.0, -300.0)
			grounded = false
		_:
			hitstun_t = 0.26 if kind == "punch" else (0.42 if kind == "kick" else 0.36)
			var push := 170.0 if kind == "punch" else (295.0 if kind == "kick" else 235.0)
			velocity.x = float(from_dir) * push
			if not grounded:
				velocity.y = minf(velocity.y, -250.0)
	if hp <= 0.0:
		_start_death(from_dir)
		return "ko"
	return "hit"


func _start_death(from_dir: int) -> void:
	dead = true
	state = "ko"
	ko_t = 0.0
	velocity = Vector2(float(from_dir) * 330.0, -440.0)
	grounded = false
	atk_kind = ""
	hitstun_t = 0.0
	knockdown_t = 0.0
	last_hit_dir = from_dir


func enter_dazed() -> void:
	state = "dazed"
	velocity = Vector2.ZERO
	position.y = GROUND_Y
	atk_kind = ""
	hitstun_t = 0.0
	knockdown_t = 0.0


func begin_final_fall(dir: int) -> void:
	state = "ko"
	ko_t = 0.0
	last_hit_dir = dir
	velocity = Vector2(float(dir) * 150.0, -260.0)
	grounded = false
	position.y = GROUND_Y


func set_victory() -> void:
	state = "victory"
	atk_kind = ""
	velocity.x = 0.0


# ------------------------------------------------------------------ input

func _any_down(codes: Array) -> bool:
	for c in codes:
		if Input.is_physical_key_pressed(c):
			return true
	return false


func _edge(action: String, down_now: bool) -> bool:
	var was := bool(_prev.get(action, false))
	_prev[action] = down_now
	return down_now and not was


func _poll_human() -> Dictionary:
	var out := {"move": 0, "block": false, "jump": false, "punch": false, "kick": false, "special": false}
	if player_index == 0:
		var l := _any_down([KEY_A])
		var r := _any_down([KEY_D])
		out["move"] = (1 if r else 0) - (1 if l else 0)
		out["block"] = _any_down([KEY_S])
		out["jump"] = _edge("jump", _any_down([KEY_W]))
		out["punch"] = _edge("punch", _any_down([KEY_F]))
		out["kick"] = _edge("kick", _any_down([KEY_G]))
		out["special"] = _edge("special", _any_down([KEY_H]))
	else:
		var l2 := _any_down([KEY_LEFT])
		var r2 := _any_down([KEY_RIGHT])
		out["move"] = (1 if r2 else 0) - (1 if l2 else 0)
		out["block"] = _any_down([KEY_DOWN])
		out["jump"] = _edge("jump", _any_down([KEY_UP]))
		out["punch"] = _edge("punch", _any_down([KEY_COMMA, KEY_KP_1, KEY_K]))
		out["kick"] = _edge("kick", _any_down([KEY_PERIOD, KEY_KP_2, KEY_L]))
		out["special"] = _edge("special", _any_down([KEY_SLASH, KEY_KP_3, KEY_SEMICOLON]))
	return out


func _neutral_input() -> Dictionary:
	return {"move": 0, "block": false, "jump": false, "punch": false, "kick": false, "special": false}


# ------------------------------------------------------------------ physics

func _physics_process(delta: float) -> void:
	anim_time += delta
	special_cd = maxf(0.0, special_cd - delta)
	hit_flash_t = maxf(0.0, hit_flash_t - delta)
	block_flash_t = maxf(0.0, block_flash_t - delta)
	if game == null:
		return

	var active: bool = game.is_fight_active()
	var roam: bool = game.is_roam(self)
	var preview: bool = game.is_preview_state()

	# --- gather input (before any state branch so blocking is current) ---
	if dead or state == "ko" or state == "dazed" or state == "victory":
		current_input = _neutral_input()
	elif active and ai != null and opponent != null:
		current_input = ai.get_inputs(self, opponent, delta)
	elif roam and ai != null and opponent != null:
		# CPU winner walks up to the loser during FINISH HIM
		var toward := 0
		if opponent.position.x > position.x:
			toward = 1
		elif opponent.position.x < position.x:
			toward = -1
		if absf(opponent.position.x - position.x) < 95.0:
			toward = 0
		current_input = {"move": toward, "block": false, "jump": false, "punch": false, "kick": false, "special": false}
	elif active or roam:
		current_input = _poll_human()
	else:
		current_input = _neutral_input()

	# --- terminal states ---
	if state == "ko":
		ko_t += delta
		_integrate(delta, false)
		return
	if state == "dazed":
		velocity = Vector2.ZERO
		position.y = GROUND_Y
		return
	if state == "victory":
		velocity.x = move_toward(velocity.x, 0.0, 1400.0 * delta)
		_integrate(delta, false)
		return

	# --- stun states: physics only, no control ---
	if hitstun_t > 0.0 or knockdown_t > 0.0 or blockstun_t > 0.0:
		hitstun_t = maxf(0.0, hitstun_t - delta)
		knockdown_t = maxf(0.0, knockdown_t - delta)
		blockstun_t = maxf(0.0, blockstun_t - delta)
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		_integrate(delta, false)
		_update_facing(active or roam)
		return

	# --- attacking ---
	if state == "attack":
		_update_attack(delta)
		_integrate(delta, false)
		return

	# --- free control ---
	if active or roam:
		_update_facing(true)
		_control(delta, active)
	elif preview:
		velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
	_integrate(delta, true)


func _update_facing(allow: bool) -> void:
	if not allow or not grounded or opponent == null:
		return
	if state == "attack":
		return
	var dx: float = opponent.position.x - position.x
	if absf(dx) > 2.0:
		facing = 1 if dx > 0.0 else -1


func _control(delta: float, can_attack: bool) -> void:
	var inp := current_input
	var move_dir := int(inp.get("move", 0))
	var blocking := bool(inp.get("block", false)) and grounded
	var speed := float(cfg.get("speed", 230.0))

	if grounded and blocking:
		velocity.x = move_toward(velocity.x, 0.0, 2200.0 * delta)
	else:
		var accel := 2000.0 if grounded else 1300.0
		var target := float(move_dir) * speed * (1.0 if grounded else 0.92)
		velocity.x = move_toward(velocity.x, target, accel * delta)

	if grounded and bool(inp.get("jump", false)) and not blocking:
		velocity.y = -float(cfg.get("jump_power", 830.0))
		grounded = false
		position.y -= 1.0
		state = "air"
		air_attack_used = false
		if game != null:
			game.play_sfx("jump", -6.0, randf_range(0.95, 1.08))

	if not can_attack:
		return

	# attacks (grounded)
	if grounded:
		if bool(inp.get("special", false)) and special_cd <= 0.0:
			_start_attack("special")
		elif bool(inp.get("punch", false)) and blocking:
			_start_attack("sweep")
		elif bool(inp.get("punch", false)):
			_start_attack("punch")
		elif bool(inp.get("kick", false)):
			_start_attack("kick")
	else:
		if not air_attack_used:
			if bool(inp.get("special", false)) and special_cd <= 0.0:
				air_attack_used = true
				_start_attack("special")
			elif bool(inp.get("punch", false)):
				air_attack_used = true
				_start_attack("punch")
			elif bool(inp.get("kick", false)):
				air_attack_used = true
				_start_attack("kick")


func _start_attack(kind: String) -> void:
	state = "attack"
	atk_kind = kind
	atk_t = 0.0
	atk_connected = false
	special_spawned = false
	if kind == "special":
		special_cd = 0.95
	elif grounded:
		var lunge := 150.0 if kind == "punch" else (210.0 if kind == "kick" else 130.0)
		velocity.x = float(facing) * lunge
	if game != null:
		if kind == "special":
			game.play_sfx("whoosh", -4.0, 0.7)
		else:
			game.play_sfx("whoosh", -8.0, randf_range(0.9, 1.15))


func _update_attack(delta: float) -> void:
	atk_t += delta
	var data: Dictionary = ATTACKS.get(atk_kind, ATTACKS["punch"])
	var startup := float(data["startup"])
	var active_end := float(data["active_end"])
	var end := float(data["end"])

	if atk_kind == "special":
		if not special_spawned and atk_t >= startup:
			special_spawned = true
			_spawn_projectile()
	else:
		if not atk_connected and atk_t >= startup and atk_t <= active_end:
			if _try_hit(data):
				atk_connected = true
		if grounded:
			velocity.x = move_toward(velocity.x, 0.0, 1600.0 * delta)

	if atk_t >= end:
		atk_kind = ""
		state = "idle" if grounded else "air"


func _try_hit(data: Dictionary) -> bool:
	if opponent == null or game == null or opponent.dead:
		return false
	var reach := float(data["reach"])
	var hgt := float(data["height"]) * height_scale()
	var hh := float(data["h"]) * height_scale()
	var x0: float = position.x + float(facing) * 10.0
	if facing < 0:
		x0 -= reach
	var atk_rect := Rect2(x0, position.y - hgt - hh * 0.5, reach, hh)
	if atk_rect.intersects(opponent.get_body_rect()):
		var report := "punch" if atk_kind == "punch" else atk_kind
		return game.resolve_hit(self, opponent, report)
	return false


func _spawn_projectile() -> void:
	if game == null:
		return
	var proj := FighterProjectile.new()
	proj.source = self
	proj.game = game
	proj.dir = facing
	proj.speed = float(cfg.get("proj_speed", 520.0))
	proj.damage = int(cfg.get("special", 8))
	proj.color = _cfg_color("proj_color", Color(1, 0.6, 0.15))
	proj.radius = float(cfg.get("proj_radius", 11.0))
	proj.position = position + Vector2(float(facing) * 36.0, -132.0 * height_scale())
	game.add_projectile(proj)


func _integrate(delta: float, _control_active: bool) -> void:
	if not grounded:
		velocity.y += GRAVITY * delta
	position += velocity * delta
	if position.y >= GROUND_Y:
		position.y = GROUND_Y
		if not grounded:
			grounded = true
			air_attack_used = false
			if state == "air":
				state = "idle"
		velocity.y = 0.0
	else:
		grounded = false
	if grounded:
		if position.y > GROUND_Y:
			position.y = GROUND_Y
	position.x = clampf(position.x, MIN_X, MAX_X)
	if grounded and absf(velocity.x) > 25.0 and state == "idle" and hitstun_t <= 0.0:
		walk_cycle += absf(velocity.x) * delta * 0.055
	_separate_from_opponent()


func _separate_from_opponent() -> void:
	if opponent == null or opponent.dead or dead:
		return
	if state == "ko" or state == "dazed" or opponent.state == "ko" or opponent.state == "dazed":
		return
	var dy := absf(position.y - opponent.position.y)
	if dy > 130.0:
		return
	var dx: float = position.x - opponent.position.x
	var min_dist := 56.0
	if absf(dx) < min_dist:
		var dir := signf(dx)
		if dir == 0.0:
			dir = float(facing)
		var push := (min_dist - absf(dx)) * 0.5 * dir
		position.x = clampf(position.x + push, MIN_X, MAX_X)


func _process(_delta: float) -> void:
	queue_redraw()


# ------------------------------------------------------------------ drawing

func _cfg_color(key: String, fallback: Color) -> Color:
	var v = cfg.get(key, fallback)
	return v if v is Color else fallback


func _attack_ext() -> float:
	if state != "attack" or atk_kind == "" or atk_kind == "special":
		return 0.0
	var data: Dictionary = ATTACKS.get(atk_kind, ATTACKS["punch"])
	var startup := float(data["startup"])
	var active_end := float(data["active_end"])
	var end := float(data["end"])
	if atk_t < startup:
		return -0.25 * (atk_t / maxf(0.001, startup))
	if atk_t <= active_end:
		return 1.0
	return clampf(1.0 - (atk_t - active_end) / maxf(0.001, end - active_end), 0.0, 1.0)


func _get_pose() -> Dictionary:
	var s := height_scale()
	var f := float(facing)
	var blocking := is_block_stance()
	var bob := 0.0
	if grounded and state == "idle":
		bob = sin(anim_time * 2.7) * 2.6 * s
	var hip := Vector2(0, -88.0 * s + bob)
	if blocking:
		hip.y = -66.0 * s
	if not grounded and state != "ko":
		hip.y = -80.0 * s
	var shoulder := hip + Vector2(f * 4.0 * s, -50.0 * s)
	var head := shoulder + Vector2(f * 4.0 * s, -21.0 * s)
	var foot_f := Vector2(f * 17.0 * s, 0)
	var foot_b := Vector2(-f * 19.0 * s, 0)
	var hand_f := shoulder + Vector2(f * 21.0 * s, -8.0 * s)
	var elbow_f := shoulder + Vector2(f * 10.0 * s, 12.0 * s)
	var hand_b := shoulder + Vector2(f * 13.0 * s, 2.0 * s)
	var elbow_b := shoulder + Vector2(f * 2.0 * s, 10.0 * s)

	if state == "ko" and grounded:
		return _lying_pose(s, f)
	if knockdown_t > 0.0:
		return _lying_pose(s, f)

	if state == "dazed":
		hip = Vector2(0, -50.0 * s)
		shoulder = hip + Vector2(f * 11.0 * s + sin(anim_time * 1.8) * 2.0 * s, -34.0 * s)
		head = shoulder + Vector2(f * 10.0 * s, 9.0 * s)
		foot_f = Vector2(f * 3.0 * s, -2.0 * s)
		foot_b = Vector2(-f * 20.0 * s, -2.0 * s)
		hand_f = shoulder + Vector2(f * 10.0 * s, 30.0 * s)
		hand_b = shoulder + Vector2(f * 1.0 * s, 32.0 * s)
		elbow_f = shoulder + Vector2(f * 12.0 * s, 16.0 * s)
		elbow_b = shoulder + Vector2(-f * 2.0 * s, 17.0 * s)
		return _pose_dict(hip, shoulder, head, hand_f, elbow_f, hand_b, elbow_b, foot_f, foot_b, s, f)

	if state == "victory":
		var bounce := absf(sin(anim_time * 4.2)) * 5.0 * s
		hip.y += bounce * 0.4
		hand_f = shoulder + Vector2(f * 12.0 * s, -36.0 * s + sin(anim_time * 4.2) * 3.0 * s)
		hand_b = shoulder + Vector2(-f * 10.0 * s, -32.0 * s + cos(anim_time * 4.2) * 3.0 * s)
		elbow_f = shoulder + Vector2(f * 16.0 * s, -14.0 * s)
		elbow_b = shoulder + Vector2(-f * 14.0 * s, -12.0 * s)
		foot_f = Vector2(f * 12.0 * s, 0)
		foot_b = Vector2(-f * 12.0 * s, 0)
		return _pose_dict(hip, shoulder, head, hand_f, elbow_f, hand_b, elbow_b, foot_f, foot_b, s, f)

	if hitstun_t > 0.0 or state == "ko":
		shoulder = hip + Vector2(-f * 8.0 * s, -48.0 * s)
		head = shoulder + Vector2(-f * 7.0 * s, -19.0 * s)
		hand_f = shoulder + Vector2(f * 7.0 * s, 13.0 * s)
		hand_b = shoulder + Vector2(-f * 15.0 * s, 8.0 * s)
		elbow_f = shoulder + Vector2(f * 11.0 * s, 4.0 * s)
		elbow_b = shoulder + Vector2(-f * 9.0 * s, 15.0 * s)
		foot_f.x += f * 5.0 * s
		return _pose_dict(hip, shoulder, head, hand_f, elbow_f, hand_b, elbow_b, foot_f, foot_b, s, f)

	if blocking:
		hip.y = -66.0 * s
		shoulder = hip + Vector2(f * 3.0 * s, -44.0 * s)
		head = shoulder + Vector2(f * 4.0 * s, -20.0 * s)
		foot_f = Vector2(f * 20.0 * s, 0)
		foot_b = Vector2(-f * 22.0 * s, 0)
		hand_f = shoulder + Vector2(f * 17.0 * s, -13.0 * s)
		elbow_f = shoulder + Vector2(f * 16.0 * s, 5.0 * s)
		hand_b = shoulder + Vector2(f * 18.0 * s, 3.0 * s)
		elbow_b = shoulder + Vector2(f * 8.0 * s, 14.0 * s)
		return _pose_dict(hip, shoulder, head, hand_f, elbow_f, hand_b, elbow_b, foot_f, foot_b, s, f)

	if state == "attack":
		var ext := _attack_ext()
		match atk_kind:
			"punch":
				shoulder.x += f * 7.0 * s * ext
				head.x += f * 4.0 * s * ext
				hand_f = shoulder + Vector2(f * (21.0 + 45.0 * ext) * s, -9.0 * s)
				elbow_f = (shoulder + hand_f) * 0.5 + Vector2(0, 5.0 * s * (1.0 - ext))
				hand_b = shoulder + Vector2(f * 11.0 * s, -2.0 * s)
			"kick":
				shoulder.x -= f * 10.0 * s * ext
				head = shoulder + Vector2(-f * 2.0 * s, -20.0 * s)
				foot_f = hip + Vector2(f * (24.0 + 62.0 * ext) * s, (-8.0 - 34.0 * ext) * s)
				hand_f = shoulder + Vector2(-f * 4.0 * s, 15.0 * s)
				elbow_f = shoulder + Vector2(-f * 10.0 * s, 10.0 * s)
				hand_b = shoulder + Vector2(f * 15.0 * s, -11.0 * s)
			"sweep":
				hip.y = -58.0 * s
				shoulder = hip + Vector2(f * 12.0 * s, -38.0 * s)
				head = shoulder + Vector2(f * 6.0 * s, -18.0 * s)
				foot_f = Vector2(f * (20.0 + 54.0 * ext) * s, -3.0 * s)
				foot_b = Vector2(-f * 27.0 * s, 0)
				hand_f = Vector2(f * 36.0 * s, -9.0 * s)
				elbow_f = (shoulder + hand_f) * 0.5 + Vector2(0, 6.0 * s)
				hand_b = shoulder + Vector2(f * 6.0 * s, 8.0 * s)
			"special":
				var released := atk_t >= float(ATTACKS["special"]["startup"])
				var center := shoulder + Vector2(f * 23.0 * s, -2.0 * s)
				if released:
					hand_f = shoulder + Vector2(f * 47.0 * s, -5.0 * s)
					elbow_f = (shoulder + hand_f) * 0.5 + Vector2(0, 4.0 * s)
					hand_b = center + Vector2(f * 2.0 * s, 7.0 * s)
					elbow_b = shoulder + Vector2(f * 10.0 * s, 12.0 * s)
				else:
					var gather := clampf(atk_t / 0.20, 0.0, 1.0)
					hand_f = shoulder.lerp(center + Vector2(f * 5.0 * s, -5.0 * s), gather)
					hand_b = shoulder.lerp(center + Vector2(f * 3.0 * s, 6.0 * s), gather)
					elbow_f = shoulder + Vector2(f * 9.0 * s, 13.0 * s)
					elbow_b = shoulder + Vector2(f * 3.0 * s, 14.0 * s)
		return _pose_dict(hip, shoulder, head, hand_f, elbow_f, hand_b, elbow_b, foot_f, foot_b, s, f)

	if not grounded:
		foot_f = Vector2(f * 13.0 * s, -17.0 * s)
		foot_b = Vector2(-f * 10.0 * s, -5.0 * s)
		hand_b = shoulder + Vector2(-f * 6.0 * s, 17.0 * s)
		elbow_b = shoulder + Vector2(-f * 12.0 * s, 10.0 * s)
		return _pose_dict(hip, shoulder, head, hand_f, elbow_f, hand_b, elbow_b, foot_f, foot_b, s, f)

	# walking / idle on ground
	if absf(velocity.x) > 30.0:
		var dirx := signf(velocity.x)
		var swing := sin(walk_cycle) * 15.0 * s * dirx
		foot_f.x += swing
		foot_b.x -= swing
		hip.y += absf(sin(walk_cycle)) * 2.0 * s
	return _pose_dict(hip, shoulder, head, hand_f, elbow_f, hand_b, elbow_b, foot_f, foot_b, s, f)


func _lying_pose(s: float, f: float) -> Dictionary:
	var dir := float(last_hit_dir) if last_hit_dir != 0 else -f
	var hip := Vector2(dir * 6.0 * s, -15.0 * s)
	var shoulder := hip + Vector2(-dir * 42.0 * s, -7.0 * s)
	var head := shoulder + Vector2(-dir * 17.0 * s, 2.0 * s)
	var foot_f := hip + Vector2(dir * 44.0 * s, 11.0 * s)
	var foot_b := hip + Vector2(dir * 33.0 * s, 13.0 * s)
	var hand_f := shoulder + Vector2(dir * 12.0 * s, 15.0 * s)
	var hand_b := shoulder + Vector2(-dir * 6.0 * s, 18.0 * s)
	var elbow_f := (shoulder + hand_f) * 0.5 + Vector2(0, 7.0 * s)
	var elbow_b := (shoulder + hand_b) * 0.5 + Vector2(0, 8.0 * s)
	return _pose_dict(hip, shoulder, head, hand_f, elbow_f, hand_b, elbow_b, foot_f, foot_b, s, f)


func _pose_dict(hip: Vector2, shoulder: Vector2, head: Vector2, hand_f: Vector2, elbow_f: Vector2, hand_b: Vector2, elbow_b: Vector2, foot_f: Vector2, foot_b: Vector2, s: float, f: float) -> Dictionary:
	var knee_f := (hip + foot_f) * 0.5 + Vector2(f * 7.0 * s, -5.0 * s)
	var knee_b := (hip + foot_b) * 0.5 + Vector2(f * 4.0 * s, -4.0 * s)
	# straighten knees for extended limbs (kick/sweep/lying): if foot far, knee near the line
	var d_f := hip.distance_to(foot_f)
	var leg_len := 92.0 * s
	if d_f > leg_len * 0.82:
		knee_f = (hip + foot_f) * 0.5 + Vector2(0, -2.0 * s)
	var d_b := hip.distance_to(foot_b)
	if d_b > leg_len * 0.82:
		knee_b = (hip + foot_b) * 0.5 + Vector2(0, -2.0 * s)
	return {
		"hip": hip, "shoulder": shoulder, "head": head,
		"hand_f": hand_f, "elbow_f": elbow_f, "hand_b": hand_b, "elbow_b": elbow_b,
		"foot_f": foot_f, "knee_f": knee_f, "foot_b": foot_b, "knee_b": knee_b,
	}


func _limb(a: Vector2, b: Vector2, c: Vector2, col: Color, width: float) -> void:
	draw_line(a, b, col, width)
	draw_line(b, c, col, width)
	draw_circle(b, width * 0.52, col)


func _draw() -> void:
	var s := height_scale()
	var f := float(facing)
	var suit := _cfg_color("suit", Color(0.13, 0.11, 0.10))
	var accent := _cfg_color("accent", Color(1.0, 0.6, 0.12))
	var trim := _cfg_color("trim", Color(1.0, 0.85, 0.3))
	var skin := Color(0.88, 0.66, 0.48)

	# shadow on the ground
	var air_h := clampf((GROUND_Y - position.y) / 220.0, 0.0, 1.0)
	var sh_r := (36.0 - air_h * 12.0) * s
	var sh_pts := PackedVector2Array()
	for i in 20:
		var a := TAU * float(i) / 20.0
		sh_pts.append(Vector2(cos(a) * sh_r, sin(a) * sh_r * 0.26) + Vector2(0, (GROUND_Y - position.y) + 3.0))
	draw_colored_polygon(sh_pts, Color(0, 0, 0, 0.32 - air_h * 0.12))

	var pose := _get_pose()
	if state == "ko" and not grounded:
		var prog := clampf(ko_t * 1.9, 0.0, 1.0)
		var ang := -float(last_hit_dir) * prog * 1.35
		var pivot: Vector2 = pose["hip"]
		for key in pose.keys():
			pose[key] = pivot + (Vector2(pose[key]) - pivot).rotated(ang)

	var hip: Vector2 = pose["hip"]
	var shoulder: Vector2 = pose["shoulder"]
	var head: Vector2 = pose["head"]
	var hand_f: Vector2 = pose["hand_f"]
	var elbow_f: Vector2 = pose["elbow_f"]
	var hand_b: Vector2 = pose["hand_b"]
	var elbow_b: Vector2 = pose["elbow_b"]
	var foot_f: Vector2 = pose["foot_f"]
	var knee_f: Vector2 = pose["knee_f"]
	var foot_b: Vector2 = pose["foot_b"]
	var knee_b: Vector2 = pose["knee_b"]

	var suit_dark := suit.darkened(0.35)
	var accent_dark := accent.darkened(0.3)
	var limb_w := 11.5 * s
	var leg_w := 13.0 * s

	# back limbs (darker, behind torso)
	_limb(hip, knee_b, foot_b, suit_dark, leg_w)
	_limb(shoulder, elbow_b, hand_b, suit_dark, limb_w)
	draw_circle(hand_b, 6.0 * s, skin.darkened(0.15))
	# front leg
	_limb(hip, knee_f, foot_f, suit, leg_w)
	# boots
	draw_circle(foot_f, 5.5 * s, Color(0.08, 0.07, 0.07))
	draw_circle(foot_b, 5.5 * s, Color(0.06, 0.05, 0.05))
	# torso
	draw_line(hip, shoulder, suit, 25.0 * s)
	draw_circle(hip, 12.0 * s, suit)
	draw_circle(shoulder, 12.5 * s, suit)
	# accent sash + belt
	draw_line(hip + Vector2(-f * 2.0 * s, -8.0 * s), shoulder + Vector2(f * 4.0 * s, 6.0 * s), accent, 8.0 * s)
	draw_line(hip + Vector2(-10.0 * s, 0), hip + Vector2(10.0 * s, 0), trim, 6.0 * s)
	draw_circle(hip + Vector2(0, 1.0 * s), 5.0 * s, accent.lightened(0.15))
	# front arm
	_limb(shoulder, elbow_f, hand_f, suit, limb_w)
	draw_circle(hand_f, 6.5 * s, trim)
	# attack motion smear
	if state == "attack" and (atk_kind == "punch" or atk_kind == "kick"):
		var ext := _attack_ext()
		if ext > 0.25:
			var tip := hand_f if atk_kind == "punch" else foot_f
			var base := shoulder if atk_kind == "punch" else hip
			var dirv := (tip - base).normalized()
			var smear_col := Color(1, 1, 1, 0.30 * ext)
			draw_line(tip - dirv * 26.0 * s * ext, tip + dirv * 10.0 * s, smear_col, 10.0 * s)
	# head: hood + face window + glowing eye
	draw_circle(head, 12.0 * s, accent_dark)
	draw_circle(head + Vector2(f * 4.0 * s, 2.0 * s), 8.0 * s, skin)
	draw_circle(head + Vector2(f * 8.0 * s, -1.0 * s), 1.9 * s, Color(1, 0.95, 0.85))
	# headband tails trailing behind
	var w1 := sin(anim_time * 6.0) * 3.0 * s
	var w2 := cos(anim_time * 5.3) * 3.0 * s
	var tail_base := head + Vector2(-f * 10.0 * s, -4.0 * s)
	draw_polyline(PackedVector2Array([
		tail_base, tail_base + Vector2(-f * 12.0 * s, 3.0 * s + w1), tail_base + Vector2(-f * 22.0 * s, 8.0 * s + w2),
	]), trim, 3.0 * s)
	draw_polyline(PackedVector2Array([
		tail_base + Vector2(0, 3.0 * s), tail_base + Vector2(-f * 10.0 * s, 8.0 * s + w2), tail_base + Vector2(-f * 19.0 * s, 15.0 * s + w1),
	]), trim.darkened(0.2), 3.0 * s)
	# headband line
	draw_line(head + Vector2(-f * 11.0 * s, -5.0 * s), head + Vector2(f * 10.0 * s, -6.0 * s), trim, 3.0 * s)

	# special charge glow between the hands
	if state == "attack" and atk_kind == "special":
		var released := atk_t >= float(ATTACKS["special"]["startup"])
		var glow_pos := hand_f
		var gr := 7.0
		if not released:
			gr = lerpf(5.0, 17.0, clampf(atk_t / 0.20, 0.0, 1.0)) + sin(anim_time * 30.0) * 1.5
		else:
			gr = maxf(6.0, 16.0 - (atk_t - 0.20) * 60.0)
		var pc := _cfg_color("proj_color", Color(1, 0.6, 0.15))
		for i in range(3, 0, -1):
			var gc := pc
			gc.a = 0.20
			draw_circle(glow_pos, gr * (0.7 + 0.3 * float(i)), gc)
		draw_circle(glow_pos, gr, pc)
		draw_circle(glow_pos, gr * 0.45, Color(1, 1, 1, 0.95))

	# block shield flash
	if block_flash_t > 0.0 and is_blocking():
		var bait := block_flash_t / 0.22
		var bx := shoulder.x + f * 24.0 * s
		var pts := PackedVector2Array()
		for i in 9:
			var tt := float(i) / 8.0
			var yy := lerpf(hip.y - 130.0 * s, hip.y + 6.0 * s, tt)
			var bulge := sin(tt * PI) * 10.0 * s
			pts.append(Vector2(bx + f * bulge, yy))
		draw_polyline(pts, Color(0.65, 0.9, 1.0, 0.75 * bait), 4.0)
		draw_polyline(pts, Color(1, 1, 1, 0.5 * bait), 1.5)

	# dazed orbit stars
	if state == "dazed":
		for i in 3:
			var a := anim_time * 3.2 + float(i) * TAU / 3.0
			var sp := head + Vector2(cos(a) * 17.0 * s, -13.0 * s + sin(a) * 5.0 * s)
			draw_circle(sp, 3.0 * s, Color(1.0, 0.85, 0.3))
			draw_line(sp + Vector2(-4.0 * s, 0), sp + Vector2(4.0 * s, 0), Color(1.0, 0.85, 0.3, 0.7), 1.5)
			draw_line(sp + Vector2(0, -4.0 * s), sp + Vector2(0, 4.0 * s), Color(1.0, 0.85, 0.3, 0.7), 1.5)

	# hit flash tint
	if hit_flash_t > 0.0:
		var fa := clampf(hit_flash_t / 0.12, 0.0, 1.0) * 0.45
		draw_circle(shoulder + Vector2(0, -34.0 * s), 58.0 * s, Color(1, 1, 1, fa * 0.35))
