## Inimigo "afogado" (placeholder). Comportamento simples:
## parado balançando -> persegue devagar quando vê a protagonista ->
## agarra/golpeia de perto -> cambaleia ao levar tiro -> cai após 4 tiros.
class_name Enemy
extends CharacterBody3D

signal killed(enemy_id: String)

const SPEED := 0.85
const SIGHT := 8.5
const REACH := 1.25
const MAX_HP := 4

var enemy_id := ""
var hp := MAX_HP
var state := "parado"
var t := 0.0
var state_t := 0.0
var cd := 0.0
var hit_done := false
var knock := Vector3.ZERO
var flash := 0.0
var player: Player
var parts: Dictionary
var mats: Array[ShaderMaterial] = []
var col: CollisionShape3D


func _ready() -> void:
	add_to_group("inimigo")
	collision_layer = 4
	collision_mask = 1 | 2
	col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)
	parts = Ps1.humanoid({
		"pele": Color(1, 1, 1), "tex_pele": "pele_afogado", "roupa": Color(0.22, 0.27, 0.25), "tex_roupa": "trapo",
		"calca": Color(0.16, 0.18, 0.2), "sapato": Color(0.1, 0.1, 0.1), "cabelo": Color(0.08, 0.1, 0.09),
		"olho": Color(0.85, 0.9, 0.7), "olho_brilho": 0.7, "escala": 1.06,
	})
	add_child(parts["root"])
	(parts["head"] as Node3D).rotation = Vector3(0.35, 0, 0.25)
	for mi in (parts["root"] as Node3D).find_children("*", "MeshInstance3D", true, false):
		mats.append((mi as MeshInstance3D).material_override)
	t = randf() * 10.0


func is_alive() -> bool:
	return state != "morto"


func set_dead_pose() -> void:
	state = "morto"
	state_t = 10.0
	col.disabled = true
	collision_layer = 0
	(parts["body"] as Node3D).rotation.x = -PI * 0.5
	(parts["body"] as Node3D).position.y = 0.15


func _set_state(s: String) -> void:
	state = s
	state_t = 0.0
	hit_done = false


func _can_see_player() -> bool:
	var from := global_position + Vector3(0, 1.5, 0)
	var to := player.global_position + Vector3(0, 1.2, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _physics_process(delta: float) -> void:
	t += delta
	state_t += delta
	cd -= delta
	flash = maxf(flash - delta * 6.0, 0.0)
	for m in mats:
		m.set_shader_parameter("hit_flash", flash)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = -0.1
	var vel := Vector3.ZERO
	var to_p := Vector3.ZERO
	var dist := 99.0
	if player:
		to_p = player.global_position - global_position
		to_p.y = 0
		dist = to_p.length()
	var spd01 := 0.0
	var droop := 0.0
	match state:
		"parado":
			(parts["body"] as Node3D).rotation.z = sin(t * 0.9) * 0.06
			if player and not player.dead and dist < SIGHT and int(t * 10) % 5 == 0 and _can_see_player():
				_set_state("perseguir")
		"perseguir":
			(parts["body"] as Node3D).rotation.z = sin(t * 2.2) * 0.1
			if player.dead:
				_set_state("parado")
			else:
				rotation.y = rotate_toward(rotation.y, Player.yaw_of(to_p), 2.2 * delta)
				vel = Vector3(-sin(rotation.y), 0, -cos(rotation.y)) * SPEED
				spd01 = 0.7
				droop = -0.25
				if dist < REACH and cd <= 0.0:
					_set_state("atacar")
		"atacar":
			# levanta os braços (0 a 0,55 s), avança e agarra; depois recupera
			droop = lerpf(-0.25, 0.35, clampf(state_t / 0.55, 0, 1))
			if state_t > 0.45 and state_t < 0.65:
				vel = Vector3(-sin(rotation.y), 0, -cos(rotation.y)) * 2.0
			if state_t >= 0.55 and not hit_done:
				hit_done = true
				var fwd := Vector3(-sin(rotation.y), 0, -cos(rotation.y))
				if dist < REACH + 0.35 and fwd.angle_to(to_p) < deg_to_rad(60) and not player.dead:
					player.hurt(22, to_p)
			if state_t >= 1.2:
				cd = 0.8
				_set_state("perseguir")
		"cambalear":
			vel = knock
			knock = knock.move_toward(Vector3.ZERO, 6.0 * delta)
			(parts["body"] as Node3D).rotation.x = -0.25 * (1.0 - state_t / 0.45)
			if state_t >= 0.45:
				(parts["body"] as Node3D).rotation.x = 0
				_set_state("perseguir")
		"morto":
			var k := clampf(state_t / 0.7, 0, 1)
			(parts["body"] as Node3D).rotation.x = lerpf(0.0, -PI * 0.5, k * k)
			(parts["body"] as Node3D).position.y = 0.15 * k
	if state != "morto":
		Ps1.animate(parts, t * 4.0, spd01, 0.0, droop + (1.1 if state != "parado" else 0.15))
	velocity.x = vel.x
	velocity.z = vel.z
	move_and_slide()


func hit(dmg: int, dir: Vector3) -> void:
	if state == "morto":
		return
	hp -= dmg
	flash = 0.6
	if hp <= 0:
		_set_state("morto")
		col.set_deferred("disabled", true)
		collision_layer = 0
		killed.emit(enemy_id)
		return
	knock = dir.normalized() * 1.6
	_set_state("cambalear")
