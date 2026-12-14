## Protagonista (enfermeira). Controle moderno (relativo à câmera, com trava
## de direção no corte) ou tanque; correr; mirar parada com ajuste
## alto/meio/baixo; revólver de 6 com recarga instantânea; pode ser agarrada.
## Usa arte/enfermeira.glb quando existe; senão, o boneco de caixas.
class_name Player
extends CharacterBody3D

signal hurt_taken(hp: int)
signal died
signal shot(hit: bool)
signal no_ammo
signal reloaded
signal grab_changed(on: bool)

const MODEL := "res://arte/enfermeira.glb"
const BACK := 1.0
const TURN := 2.8
const TURN_AIM := 1.5  # rad/s girando no lugar enquanto mira
const QUICK_TURN_TIME := 0.35
const AIM_HEIGHTS := [0.5, 1.1, 1.6]  # pernas, corpo, cabeça (altura do ponto mirado no alvo)
const AIM_PARTS := ["pernas", "corpo", "cabeça"]

var cfg: Dictionary = {}
var walk := 2.0
var anim_walk := 0.875  # m/s da animação andar (dados)
var anim_run := 2.13  # m/s da animação correr (dados)
var run_speed := 3.5
var tank := false
var hp := 100
var max_hp := 100
var cylinder := 6
var cylinder_max := 6
var reserve := 0
var aiming := false
var aim_drawn := false  # já tocou o sacar nesta mira
var aim_level := 1  # 0 pernas, 1 corpo, 2 cabeça
var aim_target: Node3D  # inimigo travado pela mira automática
var aim_pitch := 0.0
var blend: AimBlend
var release_t := 0.0  # soltar do agarrão: recua 0,6 m em 0,73 s
const RELEASE_TIME := 0.73
const RELEASE_DIST := 0.6
var dead := false
var grabbed := false
var grab_t := 0.0
var grab_dps := 15.0
var grab_tap := 0.2
var grabber: Node3D
var parts: Dictionary = {}
var model: Dictionary = {}
var anim: AnimationPlayer
var muzzle_bone := -1
var gun_fix_w := 0.0  # agarrão: punho gira para o cano apontar para a frente e para baixo
var gun_fix_saved: Variant = null
var skel: Skeleton3D
var phase := 0.0
var aim_blend := 0.0
var fire_cd := 0.0
var stagger := 0.0
var knock := Vector3.ZERO
var quick_turn := 0.0
var flash := 0.0
var dead_t := 0.0
var move_yaw := 0.0
var pending_yaw := 0.0
var pending := false
var input_at_cut := Vector2.ZERO
var muzzle: MeshInstance3D
var shot_t := 0.0
var step_acc := 0.0
var hurt_snd_t := 0.0


func setup(c: Dictionary) -> void:
	cfg = c
	walk = c.get("andar_m_s", 2.0)
	run_speed = c.get("correr_m_s", 3.5)
	anim_walk = c.get("animacao_andar_m_s", 0.875)
	anim_run = c.get("animacao_correr_m_s", 2.13)
	max_hp = int(c.get("vida", 100))
	hp = max_hp
	cylinder_max = int(c.get("tambor", 6))
	cylinder = int(c.get("balas_no_tambor_inicio", 6))
	reserve = int(c.get("balas_reserva_inicio", 0))


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.67
	col.shape = cap
	col.position.y = 0.835
	add_child(col)
	model = Ps1.load_model(MODEL, ["parada", "andar", "correr", "mirar_parada", "mirar_baixo", "mirar_alto", "agarrada"])
	if model.is_empty():
		parts = Ps1.humanoid({
			"pele": Color(0.9, 0.74, 0.62), "roupa": Color(0.92, 0.92, 0.88), "calca": Color(0.9, 0.9, 0.86),
			"sapato": Color(0.85, 0.85, 0.82), "cabelo": Color(0.22, 0.13, 0.08), "saia": true, "touca": true,
			"detalhe": Color(0.75, 0.1, 0.1),
		})
		add_child(parts["root"])
		var arm_r: Node3D = parts["arm_r"]
		Ps1.box(arm_r, Vector3(0, -0.62, -0.06), Vector3(0.05, 0.1, 0.18), "liso", Color(0.12, 0.12, 0.13))
		muzzle = Ps1.box(arm_r, Vector3(0, -0.64, -0.22), Vector3(0.12, 0.12, 0.12), "liso", Color(1.0, 0.85, 0.4), 1.0, 1.0)
	else:
		add_child(model["root"])
		anim = model["anim"]
		var sk := (model["model"] as Node).find_children("*", "Skeleton3D", true, false)
		if sk.size() > 0:
			skel = sk[0]
			muzzle_bone = skel.find_bone("boca_cano")
			blend = AimBlend.new(skel, anim)
			anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		muzzle = Ps1.box(self, Vector3.ZERO, Vector3(0.12, 0.12, 0.12), "liso", Color(1.0, 0.85, 0.4), 1.0, 1.0)
		Ps1.blob_shadow(self, 0.34)
		_play("parada")
	muzzle.visible = false


## Chamado pela raiz (a protagonista fica dentro do SubViewport, que não recebe
## o mouse direto).
## O mouse não mexe a mira (como no original): só os botões.
func mouse_moved(_rel: Vector2) -> void:
	pass


func _process(delta: float) -> void:
	if anim and anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
		if gun_fix_saved != null:
			skel.set_bone_pose_rotation(skel.find_bone("mao.R"), gun_fix_saved)
			gun_fix_saved = null
		if blend:
			blend.restore()
		anim.advance(delta)
		if blend:
			blend.apply(delta)
		var fix_on := grabbed or (anim.current_animation == "soltar" and anim.current_animation_position < 0.4)
		gun_fix_w = move_toward(gun_fix_w, 1.0 if fix_on and not dead else 0.0, delta * 8.0)
		if gun_fix_w > 0.001:
			_fix_gun(gun_fix_w)


## No agarrão o clipe ergue o revólver acima da cabeça; aqui o punho direito
## gira (no espaço do esqueleto) até o cano apontar para a frente, 25 graus
## para baixo. A rotação original volta no quadro seguinte, antes do clipe.
func _fix_gun(w: float) -> void:
	if skel == null or muzzle_bone < 0:
		return
	var hb := skel.find_bone("mao.R")
	if hb < 0:
		return
	var hg := skel.get_bone_global_pose(hb)
	var d := skel.get_bone_global_pose(muzzle_bone).origin - hg.origin
	if d.length() < 0.001:
		return
	var want := skel.global_basis.inverse() * (facing() + Vector3(0, -0.47, 0))
	var q := Quaternion.IDENTITY.slerp(Quaternion(d.normalized(), want.normalized()), w)
	var parent := skel.get_bone_parent(hb)
	var pg := skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	gun_fix_saved = skel.get_bone_pose_rotation(hb)
	skel.set_bone_pose_rotation(hb, (pg.inverse() * (Basis(q) * hg.basis)).get_rotation_quaternion())


func _play(a: String, speed := 1.0) -> void:
	if anim and (anim.current_animation != a or not anim.is_playing()):
		anim.play(a, 0.1)
	if anim:
		anim.speed_scale = speed


## Pausas da física (texto na tela, troca de sala): para a animação de andar
## não ficar tocando no lugar.
func idle_pose() -> void:
	if anim and not dead:
		_play("parada")


## Inclinação do cano em graus (positivo = para cima), para os testes.
func gun_pitch() -> float:
	if skel == null or muzzle_bone < 0 or skel.find_bone("mao.R") < 0:
		return 0.0
	var d := skel.global_transform.basis * (skel.get_bone_global_pose(muzzle_bone).origin - skel.get_bone_global_pose(skel.find_bone("mao.R")).origin)
	return rad_to_deg(asin(clampf(d.normalized().y, -1.0, 1.0)))


func aim_mix() -> float:
	return blend.amount if blend else 0.0


func anim_name() -> String:
	return String(anim.current_animation) if anim else ""


func facing() -> Vector3:
	return Vector3(-sin(rotation.y), 0, -cos(rotation.y))


static func yaw_of(d: Vector3) -> float:
	return atan2(-d.x, -d.z)


func input_vec() -> Vector2:
	return Input.get_vector("mv_esq", "mv_dir", "mv_tras", "mv_frente")


func ammo_total() -> int:
	return cylinder + reserve


func add_reserve(n: int) -> void:
	reserve += n
	if cylinder == 0:
		_reload()


func _reload() -> void:
	var n := mini(cylinder_max - cylinder, reserve)
	if n > 0:
		cylinder += n
		reserve -= n
		reloaded.emit()


func on_camera_cut(cam_yaw: float, keep_direction: bool) -> void:
	var v := input_vec()
	if keep_direction and v.length() > 0.2:
		pending = true
		pending_yaw = cam_yaw
		input_at_cut = v
	else:
		pending = false
		move_yaw = cam_yaw


func teleport(pos: Vector3, yaw: float) -> void:
	global_position = pos
	rotation.y = yaw
	velocity = Vector3.ZERO
	quick_turn = 0.0
	reset_physics_interpolation()


func start_grab(by: Node3D, ecfg: Dictionary) -> void:
	if dead or grabbed:
		return
	grabbed = true
	grabber = by
	grab_t = float(ecfg.get("agarrao_duracao_s", 1.5))
	grab_dps = float(ecfg.get("agarrao_dano_por_s", 15))
	grab_tap = float(ecfg.get("soltar_por_toque_s", 0.2))
	aiming = false
	var d := by.global_position - global_position
	d.y = 0
	rotation.y = yaw_of(d)
	grab_changed.emit(true)
	if Som.inst:
		Som.inst.one("afo_agarrao", by, 3.0, 18.0, 0.92, 1.04)
	release_t = 0.0
	stagger = 0.0
	if anim:
		_play("agarrada")
	hurt(int(ecfg.get("mordida_dano", 20)), -d, false)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = -0.1
	flash = maxf(flash - delta * 8.0, 0.0)
	muzzle.visible = flash > 0.5
	if muzzle.visible and skel and muzzle_bone >= 0:
		muzzle.global_position = skel.global_transform * skel.get_bone_global_pose(muzzle_bone).origin
	if dead:
		dead_t += delta
		if not anim:
			(parts["body"] as Node3D).rotation.x = lerpf(0.0, PI * 0.5, clampf(dead_t / 0.6, 0, 1))
		velocity.x = 0
		velocity.z = 0
		move_and_slide()
		return
	if grabbed:
		# frente a frente com quem agarrou
		if grabber and is_instance_valid(grabber):
			var gd := grabber.global_position - global_position
			gd.y = 0
			if gd.length() > 0.05:
				rotation.y = rotate_toward(rotation.y, yaw_of(gd), 10.0 * delta)
		grab_t -= delta
		if Input.is_action_just_pressed("acao"):
			grab_t -= grab_tap
		var acc: float = get_meta("dmg_acc", 0.0) + grab_dps * delta
		if acc >= 1.0:
			hurt(int(acc), Vector3.ZERO, false)
			acc -= int(acc)
		set_meta("dmg_acc", acc)
		if grab_t <= 0.0 and not dead:
			grabbed = false
			if not anim:
				(parts["body"] as Node3D).rotation.z = 0.0
			grab_changed.emit(false)
			# soltar: clipe no lugar; o recuo de 0,6 m é por código, com ease-out
			release_t = RELEASE_TIME
			stagger = RELEASE_TIME
			knock = -facing()
			if anim:
				_play("soltar")
		if not anim:
			(parts["body"] as Node3D).rotation.z = sin(Time.get_ticks_msec() * 0.03) * 0.08
		elif grabbed and not dead and anim.current_animation != "agarrada":
			_play("agarrada")
		velocity.x = 0
		velocity.z = 0
		move_and_slide()
		return
	fire_cd -= delta
	stagger -= delta
	shot_t -= delta
	var v := input_vec()
	if pending and (v.length() < 0.2 or v.distance_to(input_at_cut) > 0.6):
		pending = false
		move_yaw = pending_yaw
	var run := Input.is_action_pressed("correr")
	var want_aim := Input.is_action_pressed("mirar")
	if want_aim and not aiming and stagger <= 0.0:
		aim_level = 1
		_auto_target()
	aiming = want_aim and stagger <= 0.0 and quick_turn <= 0.0
	if not aiming:
		aim_target = null
		aim_drawn = false
	if Input.is_action_just_pressed("recarregar"):
		_reload()
	var vel := Vector3.ZERO
	var spd := 0.0
	if release_t > 0.0:
		var u := 1.0 - release_t / RELEASE_TIME
		vel = knock.normalized() * (RELEASE_DIST * 2.0 * (1.0 - u) / RELEASE_TIME)
		release_t -= delta
	elif stagger > 0.0:
		vel = knock
		knock = knock.move_toward(Vector3.ZERO, 10.0 * delta)
	elif quick_turn > 0.0:
		quick_turn -= delta
		rotation.y += PI * delta / QUICK_TURN_TIME
	elif aiming:
		# altura: só enquanto W/S (ou setas) estão seguradas; soltou, volta ao meio
		var up := Input.is_action_pressed("mv_frente")
		var dn := Input.is_action_pressed("mv_tras")
		aim_level = 2 if (up and not dn) else (0 if (dn and not up) else 1)
		# A/D giram devagar no lugar; girar solta o alvo escolhido ao sacar
		var turn := -v.x * TURN_AIM * delta
		if absf(turn) > 0.0001:
			aim_target = null
			rotation.y += turn
		elif aim_target and is_instance_valid(aim_target) and aim_target.is_targetable():
			var dd := aim_target.global_position - global_position
			dd.y = 0
			rotation.y = rotate_toward(rotation.y, yaw_of(dd), 9.0 * delta)
		else:
			aim_target = null
		if Input.is_action_just_pressed("acao") and fire_cd <= 0.0:
			_fire()
	elif tank:
		rotation.y -= v.x * TURN * (1.25 if run else 1.0) * delta
		if v.y > 0.3:
			spd = run_speed if run else walk
			vel = facing() * spd
		elif v.y < -0.3:
			if run and (Input.is_action_just_pressed("correr") or Input.is_action_just_pressed("mv_tras")):
				quick_turn = QUICK_TURN_TIME
			else:
				vel = -facing() * BACK
				spd = -BACK
	else:
		if v.length() > 0.2:
			var f := Vector3(-sin(move_yaw), 0, -cos(move_yaw))
			var r := Vector3(cos(move_yaw), 0, -sin(move_yaw))
			var d := (r * v.x + f * v.y).normalized()
			rotation.y = rotate_toward(rotation.y, yaw_of(d), 12.0 * delta)
			var k := minf(v.length(), 1.0)
			spd = (run_speed if run else walk) * k
			vel = d * spd
	velocity.x = vel.x
	velocity.z = vel.z
	var before := global_position
	move_and_slide()
	_animate(delta, spd, run)
	_steps(delta, before, run)


func _animate(delta: float, spd: float, run: bool) -> void:
	var want_pitch := 0.0
	if aiming:
		var p := aim_point()
		var from := global_position + Vector3(0, 1.2, 0)  # altura do cano na pose de mira
		var hz := Vector2(p.x - from.x, p.z - from.z).length()
		want_pitch = clampf(atan2(p.y - from.y, maxf(hz, 0.5)), -0.6, 0.45)
	aim_pitch = move_toward(aim_pitch, want_pitch, 2.5 * delta)
	if blend:
		blend.level = aim_level
		blend.weight = move_toward(blend.weight, 1.0 if aiming else 0.0, 6.0 * delta)
	if anim:
		if stagger > 0.0 and anim.current_animation in ["levar_dano", "soltar"]:
			return
		if aiming:
			if shot_t > 0.0:
				_play("atirar")
			elif anim.current_animation == "mirar" and anim.is_playing():
				pass
			elif anim.current_animation != "mirar_parada":
				# sacar uma vez só; depois fica em mirar_parada (antes o sacar repetia em laço)
				_play("mirar_parada" if aim_drawn else "mirar")
				aim_drawn = true
		elif absf(spd) > 0.1:
			if run and absf(spd) > walk + 0.1:
				_play("correr", absf(spd) / anim_run)
			else:
				_play("andar", signf(spd) * absf(spd) / anim_walk)
		else:
			_play("parada")
		return
	var spd01 := spd / walk
	phase += delta * (6.0 + 4.0 * absf(spd01)) * signf(spd01 if spd01 != 0.0 else 1.0)
	aim_blend = move_toward(aim_blend, 1.0 if aiming else 0.0, delta * 8.0)
	Ps1.animate(parts, phase, minf(absf(spd01), 1.4), aim_blend, (aim_level - 1) * -0.25 * aim_blend)
	if absf(spd01) < 0.01:
		phase = lerpf(phase, roundf(phase / PI) * PI, delta * 10.0)


## Ponto mirado: no alvo travado, a altura da parte escolhida; sem alvo, a
## mesma altura a 3 m à frente.
func aim_point() -> Vector3:
	var h: float = AIM_HEIGHTS[aim_level]
	if aim_target and is_instance_valid(aim_target):
		return aim_target.global_position + Vector3(0, h, 0)
	return global_position + facing() * 3.0 + Vector3(0, h, 0)


func aim_part() -> String:
	return AIM_PARTS[aim_level]


func _auto_target() -> void:
	var best: Node3D = null
	var best_d := 10.0
	for e in get_tree().get_nodes_in_group("inimigo"):
		if not e.is_targetable():
			continue
		var d: Vector3 = (e as Node3D).global_position - global_position
		d.y = 0
		var dist := d.length()
		if dist < best_d and facing().angle_to(d) < deg_to_rad(100):
			best = e
			best_d = dist
	aim_target = best  # a virada é rápida (9 rad/s), no laço da mira


func _fire() -> void:
	if cylinder <= 0:
		_reload()
		if cylinder <= 0:
			fire_cd = 0.3
			no_ammo.emit()
			return
	cylinder -= 1
	fire_cd = 0.5
	flash = 1.0
	shot_t = 0.25
	var from := global_position + Vector3(0, 1.35, 0)
	var to := from + (aim_point() - from).normalized() * 16.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4, [get_rid()])
	var res := get_world_3d().direct_space_state.intersect_ray(q)
	var hit := false
	if res and res.collider and res.collider.has_method("hit"):
		res.collider.hit(shot_part(res.collider), facing())
		hit = true
	if cylinder == 0:
		_reload()  # recarga instantânea (spec)
	shot.emit(hit)


func hurt(dmg: int, dir: Vector3, react := true) -> void:
	if dead:
		return
	hp = maxi(hp - dmg, 0)
	if Som.inst and hurt_snd_t <= 0.0 and hp > 0:
		hurt_snd_t = 0.6
		Som.inst.one(Som.inst.pick("enf_dano", 2), self, 2.0, 15.0, 0.95, 1.05)
	if react:
		stagger = 0.5
		knock = dir.normalized() * 2.5
		aiming = false
		if anim:
			_play("levar_dano")
	hurt_taken.emit(hp)
	if hp <= 0:
		dead = true
		grabbed = false
		if anim:
			_play("morrer")
		died.emit()


## Passos: andar a cada 0,7 m, correr a cada 1,0 m (só com velocidade de
## andar/correr de verdade, não no recuo do agarrão).
func _steps(delta: float, before: Vector3, run: bool) -> void:
	hurt_snd_t -= delta
	if Som.inst == null or dead or release_t > 0.0 or stagger > 0.0 or not is_on_floor():
		return
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if moved <= 0.0005:
		return
	step_acc += moved
	var correndo := run and moved / maxf(delta, 0.001) > walk * 1.2
	if step_acc >= (1.0 if correndo else 0.7):
		step_acc = 0.0
		var s := Som.inst
		s.one(s.pick("enf_passo_correr" if correndo else "enf_passo_andar", 4), self, 2.0, 15.0, 0.95, 1.05)


## Parte atingida: mira alta só pega a cabeça com o afogado perto
## (afogado.cabeca_distancia_max_m); longe, a bala pega o corpo.
func shot_part(target: Node3D) -> String:
	if aim_level == 0:
		return "pernas"
	if aim_level == 2:
		var d := target.global_position - global_position
		d.y = 0
		var near := float((target.get("cfg") as Dictionary).get("cabeca_distancia_max_m", 3.0)) if target.get("cfg") is Dictionary else 3.0
		return "cabeça" if d.length() <= near else "corpo"
	return "corpo"


## Posição da mão direita no espaço da enfermeira (teste: mãos firmes na mira).
func hand_local() -> Vector3:
	if skel == null or skel.find_bone("mao.R") < 0:
		return Vector3.ZERO
	return skel.get_bone_global_pose(skel.find_bone("mao.R")).origin
