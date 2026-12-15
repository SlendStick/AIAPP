class_name AIController
extends RefCounted
## Simple fighting-game AI. Re-evaluates every `reaction` seconds and picks a
## plan: approach, poke, combo strings, block, retreat, jump-in or fireball.
## Returns the same input dictionary a human would produce.

var difficulty: String = "normal"

var _tick_t: float = 0.0
var _plan: String = "approach"
var _plan_t: float = 0.0
var _block_hold_t: float = 0.0
var _retreat_t: float = 0.0
var _seed: float = 0.0


func params() -> Dictionary:
	match difficulty:
		"easy":
			return {"reaction": 0.42, "block_chance": 0.28, "aggression": 0.55, "fireball": 0.16, "jump": 0.10, "dmg_mult": 0.85}
		"hard":
			return {"reaction": 0.16, "block_chance": 0.72, "aggression": 0.92, "fireball": 0.38, "jump": 0.24, "dmg_mult": 1.12}
		_:
			return {"reaction": 0.27, "block_chance": 0.5, "aggression": 0.75, "fireball": 0.26, "jump": 0.16, "dmg_mult": 1.0}


func get_inputs(owner, opponent, delta: float) -> Dictionary:
	var out := {"move": 0, "block": false, "jump": false, "punch": false, "kick": false, "special": false}
	if owner == null or opponent == null or owner.dead:
		return out
	var p := params()
	var dx: float = opponent.position.x - owner.position.x
	var dist := absf(dx)
	var toward := 1 if dx > 0.0 else -1
	_seed += delta

	_tick_t -= delta
	_plan_t -= delta
	_block_hold_t -= delta
	_retreat_t -= delta

	if _tick_t <= 0.0:
		_tick_t = float(p["reaction"]) * randf_range(0.8, 1.35)
		_decide(owner, opponent, dist, p)

	# --- execute current plan ---
	var busy: bool = owner.is_busy()
	if _block_hold_t > 0.0:
		out["block"] = true
		out["move"] = 0
		return out

	match _plan:
		"approach":
			out["move"] = toward
		"retreat":
			out["move"] = -toward if _retreat_t > 0.0 else toward
			if _retreat_t <= 0.0:
				out["move"] = toward
		"jump_in":
			out["move"] = toward
			if owner.grounded and not busy:
				out["jump"] = true
		"fireball":
			out["move"] = 0
			if not busy and owner.grounded:
				out["special"] = true
			_plan = "approach"
		"jab":
			out["move"] = toward
			if dist < 128.0 and not busy and owner.grounded:
				out["punch"] = true
				_plan = "approach"
		"poke_kick":
			out["move"] = toward
			if dist < 150.0 and not busy and owner.grounded:
				out["kick"] = true
				_plan = "approach"
		"sweep":
			out["move"] = toward
			if dist < 135.0 and not busy and owner.grounded:
				out["block"] = true
				out["punch"] = true
				_plan = "approach"
		"hold":
			out["move"] = 0
		_:
			out["move"] = toward

	# --- reactive combo extension: keep pressing while opponent is stunned ---
	if not busy and owner.grounded and dist < 120.0:
		if opponent.hitstun_t > 0.0 and randf() < float(p["aggression"]):
			if randf() < 0.65:
				out["punch"] = true
				out["move"] = 0
			else:
				out["kick"] = true
				out["move"] = 0
	# --- air attack during jump-in ---
	if not owner.grounded and dist < 110.0 and not busy:
		if randf() < 0.5:
			out["kick"] = true
		else:
			out["punch"] = true

	return out


func _decide(owner, opponent, dist: float, p: Dictionary) -> void:
	var roll := randf()
	var block_chance := float(p["block_chance"])
	var aggression := float(p["aggression"])

	# react to incoming projectile handled by main via owner exposure:
	# opponent's projectile near us -> block or jump (checked by game flag)
	if owner.ai_threat:
		owner.ai_threat = false
		if roll < block_chance + 0.15:
			_block_hold_t = randf_range(0.3, 0.6)
			_plan = "hold"
			return
		elif roll < block_chance + 0.35 and owner.grounded:
			_plan = "jump_in"
			_plan_t = 0.5
			return

	# opponent is attacking close -> block / retreat / interrupt
	if opponent.state == "attack" and dist < 170.0:
		if roll < block_chance:
			_block_hold_t = randf_range(0.25, 0.55)
			_plan = "hold"
			return
		elif roll < block_chance + 0.18:
			_plan = "retreat"
			_retreat_t = randf_range(0.25, 0.5)
			return

	# opponent stunned nearby -> keep beating them (combo)
	if opponent.hitstun_t > 0.0 and dist < 130.0 and roll < aggression + 0.2:
		_plan = "hold"
		return

	if dist > 430.0:
		if roll < float(p["fireball"]) and owner.special_cd <= 0.0:
			_plan = "fireball"
		elif roll < float(p["fireball"]) + float(p["jump"]):
			_plan = "jump_in"
			_plan_t = 0.6
		else:
			_plan = "approach"
		return

	if dist > 170.0:
		if roll < float(p["jump"]) * 0.6:
			_plan = "jump_in"
			_plan_t = 0.6
		elif roll < aggression * 0.4:
			_plan = "approach"
		else:
			_plan = "approach"
		return

	# close range: strike!
	var r2 := randf()
	if r2 < 0.42 * aggression + 0.1:
		_plan = "poke_kick" if randf() < 0.35 else "jab"
	elif r2 < 0.62 * aggression + 0.15:
		_plan = "poke_kick"
	elif r2 < 0.72 * aggression + 0.18:
		_plan = "sweep"
	elif r2 < 0.82:
		_plan = "retreat"
		_retreat_t = randf_range(0.2, 0.45)
	else:
		_plan = "hold"
		if randf() < block_chance * 0.5:
			_block_hold_t = randf_range(0.2, 0.45)
