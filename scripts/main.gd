## Raiz do jogo: monta a sala a partir dos dados, troca câmeras fixas pela
## posição, faz a transição de porta, HUD e medição de FPS.
## O 3D roda num SubViewport de 320x240 ampliado sem filtro.
extends Control

const RENDER_SIZE := Vector2i(320, 240)

var svp: SubViewport
var world: Node3D
var room_node: Node3D
var player: Player
var room_id := ""
var room: Dictionary
var cams: Array = []  # [{cam: Camera3D, zona: Rect2}]
var active_cam := -1
var dead_enemies := {}
var transitioning := false
var near_door: Dictionary = {}

var screen: TextureRect
var fade: ColorRect
var red: ColorRect
var lbl_status: Label
var lbl_mode: Label
var lbl_prompt: Label
var lbl_title: Label
var lbl_help: Label
var lbl_fps: Label
var lbl_dead: Label
var title_t := 0.0
var prompt_t := 0.0
var show_fps := false

# medição de desempenho
var fps_frames := 0
var fps_time := 0.0
var fps_now := 0.0
var fps_min := 999.0
var frame_ms_max := 0.0
var frame_ms_max_win := 0.0
var js_t := 0.0


func _ready() -> void:
	_setup_input()
	_build_ui()
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("window.location.search", true)
		if q is String and (q as String).contains("fps"):
			show_fps = true
	lbl_fps.visible = show_fps
	_start_game()


func _start_game() -> void:
	dead_enemies.clear()
	if player:
		player.queue_free()
	player = Player.new()
	player.name = "Protagonista"
	player.died.connect(_on_player_died)
	player.hurt_taken.connect(_on_player_hurt)
	player.no_ammo.connect(func(): _prompt("Sem balas", 1.2))
	lbl_dead.visible = false
	_load_room("sala1", Vector3.INF, 0.0)
	_show_help(9.0)
	fade.color.a = 1.0
	create_tween().tween_property(fade, "color:a", 0.0, 0.8)


# ---------------------------------------------------------------- entrada

func _setup_input() -> void:
	var K := func(k: Key) -> InputEvent:
		var e := InputEventKey.new()
		e.physical_keycode = k
		return e
	var J := func(b: JoyButton) -> InputEvent:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		return e
	var A := func(axis: JoyAxis, v: float) -> InputEvent:
		var e := InputEventJoypadMotion.new()
		e.axis = axis
		e.axis_value = v
		return e
	var M := func(b: MouseButton) -> InputEvent:
		var e := InputEventMouseButton.new()
		e.button_index = b
		return e
	var actions := {
		"mv_frente": [K.call(KEY_W), K.call(KEY_UP), J.call(JOY_BUTTON_DPAD_UP), A.call(JOY_AXIS_LEFT_Y, -1.0)],
		"mv_tras": [K.call(KEY_S), K.call(KEY_DOWN), J.call(JOY_BUTTON_DPAD_DOWN), A.call(JOY_AXIS_LEFT_Y, 1.0)],
		"mv_esq": [K.call(KEY_A), K.call(KEY_LEFT), J.call(JOY_BUTTON_DPAD_LEFT), A.call(JOY_AXIS_LEFT_X, -1.0)],
		"mv_dir": [K.call(KEY_D), K.call(KEY_RIGHT), J.call(JOY_BUTTON_DPAD_RIGHT), A.call(JOY_AXIS_LEFT_X, 1.0)],
		"correr": [K.call(KEY_SHIFT), J.call(JOY_BUTTON_B)],
		"mirar": [K.call(KEY_K), K.call(KEY_CTRL), M.call(MOUSE_BUTTON_RIGHT), J.call(JOY_BUTTON_RIGHT_SHOULDER), A.call(JOY_AXIS_TRIGGER_LEFT, 1.0)],
		"acao": [K.call(KEY_SPACE), K.call(KEY_J), K.call(KEY_E), K.call(KEY_ENTER), M.call(MOUSE_BUTTON_LEFT), J.call(JOY_BUTTON_A), A.call(JOY_AXIS_TRIGGER_RIGHT, 1.0)],
		"trocar_controle": [K.call(KEY_T), J.call(JOY_BUTTON_BACK)],
		"ajuda": [K.call(KEY_F1), K.call(KEY_H)],
		"mostrar_fps": [K.call(KEY_F3)],
		"efeito_ps1": [K.call(KEY_F2)],
		"recomecar": [K.call(KEY_R), J.call(JOY_BUTTON_START)],
	}
	for a in actions:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.35)
		for e in actions[a]:
			InputMap.action_add_event(a, e)


# ---------------------------------------------------------------- interface

func _label(size: int, align: HorizontalAlignment, color := Color(0.88, 0.86, 0.8)) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = 6
	ls.outline_color = Color(0, 0, 0, 0.9)
	l.label_settings = ls
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	svp = SubViewport.new()
	svp.size = RENDER_SIZE
	svp.msaa_3d = Viewport.MSAA_DISABLED
	svp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svp.physics_object_picking = false
	add_child(svp)
	world = Node3D.new()
	world.name = "Mundo"
	svp.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0)
	env.environment = e
	world.add_child(env)
	screen = TextureRect.new()
	screen.texture = svp.get_texture()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)
	red = ColorRect.new()
	red.color = Color(0.6, 0.0, 0.0, 0.0)
	red.set_anchors_preset(Control.PRESET_FULL_RECT)
	red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(red)
	lbl_title = _label(30, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_title.position = Vector2(0, 40)
	lbl_title.size = Vector2(960, 40)
	lbl_status = _label(22, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_status.position = Vector2(24, 664)
	lbl_status.size = Vector2(460, 40)
	lbl_mode = _label(18, HORIZONTAL_ALIGNMENT_RIGHT, Color(0.7, 0.7, 0.66))
	lbl_mode.position = Vector2(480, 668)
	lbl_mode.size = Vector2(456, 40)
	lbl_prompt = _label(22, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_prompt.position = Vector2(0, 600)
	lbl_prompt.size = Vector2(960, 40)
	lbl_fps = _label(18, HORIZONTAL_ALIGNMENT_RIGHT, Color(0.6, 1.0, 0.6))
	lbl_fps.position = Vector2(560, 12)
	lbl_fps.size = Vector2(388, 60)
	lbl_help = _label(18, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_help.position = Vector2(24, 96)
	lbl_help.size = Vector2(600, 400)
	lbl_help.text = "\n".join([
		"GAIOLA - sala de prova (arte provisória)",
		"",
		"Andar: WASD ou setas      Correr: Shift",
		"Mirar: segurar botão direito, K ou Ctrl",
		"Atirar (mirando): clique, Espaço ou J",
		"Abrir porta: E, Espaço ou clique perto dela",
		"T: controle moderno / tanque",
		"Tanque: trás + Shift = meia-volta",
		"F1: esta ajuda   F2: efeito PS1   F3: FPS",
		"Controle de videogame também funciona",
	])
	lbl_dead = _label(40, HORIZONTAL_ALIGNMENT_CENTER, Color(0.85, 0.1, 0.1))
	lbl_dead.position = Vector2(0, 300)
	lbl_dead.size = Vector2(960, 120)
	lbl_dead.text = "VOCÊ MORREU\n[R] recomeçar"
	lbl_dead.visible = false
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)


func _show_help(secs: float) -> void:
	lbl_help.visible = true
	lbl_help.set_meta("t", secs)


func _prompt(text: String, secs := 0.0) -> void:
	lbl_prompt.text = text
	prompt_t = secs


func _update_hud() -> void:
	var st := "Bem"
	var col := Color(0.55, 0.85, 0.5)
	if player.hp <= 33:
		st = "Grave"
		col = Color(0.95, 0.3, 0.25)
	elif player.hp <= 66:
		st = "Ferida"
		col = Color(0.95, 0.8, 0.3)
	lbl_status.text = "%s    Balas: %d" % [st, player.ammo]
	lbl_status.label_settings.font_color = col
	lbl_mode.text = "Controle: %s  [T]" % ("tanque" if player.tank else "moderno")


# ---------------------------------------------------------------- salas

func _load_room(id: String, at: Vector3, yaw: float) -> void:
	if room_node:
		if player.get_parent() == room_node:
			room_node.remove_child(player)
		room_node.queue_free()
	room_id = id
	room = Rooms.get_room(id)
	room_node = Node3D.new()
	room_node.name = id
	world.add_child(room_node)
	_build_room(room_node, room)
	room_node.add_child(player)
	if at == Vector3.INF:
		player.teleport(room["inicio"], room["inicio_yaw"])
	else:
		player.teleport(at, yaw)
	for ed in room["inimigos"]:
		var en := Enemy.new()
		en.enemy_id = ed["id"]
		en.player = player
		en.killed.connect(func(eid: String): dead_enemies[eid] = true)
		room_node.add_child(en)
		en.global_position = ed["pos"]
		en.rotation.y = ed["yaw"]
		en.reset_physics_interpolation()
		if dead_enemies.has(ed["id"]):
			en.set_dead_pose()
	var lamp: Vector3 = room["lampada"]
	var lc: Color = room["cor_lampada"]
	RenderingServer.global_shader_parameter_set("g_lamp_pos", lamp)
	RenderingServer.global_shader_parameter_set("g_lamp_color", Vector4(lc.r, lc.g, lc.b, room["raio_lampada"]))
	var amb: Color = room["ambiente"]
	RenderingServer.global_shader_parameter_set("g_ambient", Vector4(amb.r, amb.g, amb.b, 1))
	var fc: Color = room["neblina"]
	RenderingServer.global_shader_parameter_set("g_fog_color", Vector4(fc.r, fc.g, fc.b, 1))
	RenderingServer.global_shader_parameter_set("g_fog_range", room["neblina_faixa"])
	active_cam = -1
	_update_camera(false)
	lbl_title.text = room["nome"]
	title_t = 2.5


func _static_box(parent: Node3D, pos: Vector3, size: Vector3, tex: String, tile := 1.0, collide := true) -> void:
	Ps1.box(parent, pos, size, tex, Color.WHITE, tile)
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.position = pos
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		parent.add_child(sb)


func _build_room(parent: Node3D, r: Dictionary) -> void:
	var sz: Vector3 = r["tamanho"]
	var hx := sz.x * 0.5
	var hz := sz.z * 0.5
	var t := 0.4
	_static_box(parent, Vector3(0, -0.1, 0), Vector3(sz.x, 0.2, sz.z), r["piso"], 1.5)
	_static_box(parent, Vector3(0, sz.y + 0.1, 0), Vector3(sz.x, 0.2, sz.z), r["teto"], 1.5, false)
	_static_box(parent, Vector3(hx + t * 0.5, sz.y * 0.5, 0), Vector3(t, sz.y, sz.z + 2 * t), r["parede"], 1.6)
	_static_box(parent, Vector3(-hx - t * 0.5, sz.y * 0.5, 0), Vector3(t, sz.y, sz.z + 2 * t), r["parede"], 1.6)
	_static_box(parent, Vector3(0, sz.y * 0.5, hz + t * 0.5), Vector3(sz.x, sz.y, t), r["parede"], 1.6)
	_static_box(parent, Vector3(0, sz.y * 0.5, -hz - t * 0.5), Vector3(sz.x, sz.y, t), r["parede"], 1.6)
	for b in r["blocos"]:
		var tex: String = b["tex"]
		_static_box(parent, b["pos"], b["tam"], tex, (b["tam"] as Vector3).x if tex == "caixa" else 1.2)
	for b in r["vigas"]:
		_static_box(parent, b["pos"], b["tam"], "metal_escuro", 1.2, false)
	for c in r["cilindros"]:
		var mi := MeshInstance3D.new()
		mi.mesh = Ps1.cylinder_mesh(c["raio"], c["altura"], 8, 1.1)
		mi.material_override = Ps1.mat(c["tex"])
		mi.position = c["pos"]
		parent.add_child(mi)
		var sb := StaticBody3D.new()
		sb.position = c["pos"]
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = c["raio"]
		cy.height = c["altura"]
		cs.shape = cy
		sb.add_child(cs)
		parent.add_child(sb)
	# lâmpada pendurada (só visual; a luz é a global g_lamp)
	var lp: Vector3 = r["lampada"]
	Ps1.box(parent, lp + Vector3(0, 0.3, 0), Vector3(0.02, 0.5, 0.02), "liso", Color(0.1, 0.1, 0.1))
	Ps1.box(parent, lp, Vector3(0.18, 0.14, 0.18), "liso", r["cor_lampada"], 1.0, 1.0)
	# portas
	for d in r["portas"]:
		var dn := Node3D.new()
		dn.position = d["pos"]
		dn.rotation.y = d["yaw"]
		parent.add_child(dn)
		Ps1.box(dn, Vector3(0, 1.05, -0.03), Vector3(1.1, 2.1, 0.06), "porta", Color.WHITE, 1.1)
		Ps1.box(dn, Vector3(0, 2.17, -0.05), Vector3(1.3, 0.14, 0.1), "metal_escuro", Color.WHITE, 1.0)
		Ps1.box(dn, Vector3(-0.62, 1.05, -0.05), Vector3(0.1, 2.2, 0.1), "metal_escuro", Color.WHITE, 1.0)
		Ps1.box(dn, Vector3(0.62, 1.05, -0.05), Vector3(0.1, 2.2, 0.1), "metal_escuro", Color.WHITE, 1.0)
	# câmeras fixas
	cams.clear()
	for c in r["cameras"]:
		var cam := Camera3D.new()
		cam.fov = c["fov"]
		cam.near = 0.1
		cam.far = 40.0
		parent.add_child(cam)
		cam.look_at_from_position(c["pos"], c["alvo"])
		cams.append({"cam": cam, "zona": c["zona"]})


func _update_camera(keep_dir := true) -> void:
	var p := Vector2(player.global_position.x, player.global_position.z)
	var idx := active_cam
	for i in cams.size():
		var z: Rect2 = cams[i]["zona"]
		if z.has_point(p):
			idx = i
			break
	if idx == -1:
		idx = 0
	if idx != active_cam:
		active_cam = idx
		var cam: Camera3D = cams[idx]["cam"]
		cam.current = true
		var f := -cam.global_basis.z
		player.on_camera_cut(Player.yaw_of(f), keep_dir)


func _go_through(d: Dictionary) -> void:
	transitioning = true
	player.set_physics_process(false)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.35)
	tw.tween_interval(0.5)
	tw.tween_callback(func():
		_load_room(d["destino"], d["chegada"], d["chegada_yaw"]))
	tw.tween_property(fade, "color:a", 0.0, 0.4)
	tw.tween_callback(func():
		player.set_physics_process(true)
		transitioning = false)


func _on_player_hurt(_hp: int) -> void:
	red.color.a = 0.45


func _on_player_died() -> void:
	lbl_dead.visible = true


# ---------------------------------------------------------------- laço

func _process(delta: float) -> void:
	# medição
	fps_frames += 1
	fps_time += delta
	frame_ms_max_win = maxf(frame_ms_max_win, delta * 1000.0)
	if fps_time >= 1.0:
		fps_now = fps_frames / fps_time
		if Time.get_ticks_msec() > 5000:
			fps_min = minf(fps_min, fps_now)
			frame_ms_max = maxf(frame_ms_max, frame_ms_max_win)
		fps_frames = 0
		fps_time = 0.0
		frame_ms_max_win = 0.0
		lbl_fps.text = "%.0f FPS (mín %.0f)\npior quadro %.1f ms" % [fps_now, fps_min if fps_min < 999 else fps_now, frame_ms_max]
	if Input.is_action_just_pressed("mostrar_fps"):
		show_fps = not show_fps
		lbl_fps.visible = show_fps
	if Input.is_action_just_pressed("efeito_ps1"):
		var on: float = RenderingServer.global_shader_parameter_get("g_ps1")
		RenderingServer.global_shader_parameter_set("g_ps1", 0.0 if on > 0.5 else 1.0)
		_prompt("Efeito PS1: " + ("desligado" if on > 0.5 else "ligado"), 1.5)
	if Input.is_action_just_pressed("ajuda"):
		if lbl_help.visible:
			lbl_help.visible = false
		else:
			_show_help(30.0)
	if lbl_help.visible:
		var ht: float = lbl_help.get_meta("t") - delta
		lbl_help.set_meta("t", ht)
		if ht <= 0:
			lbl_help.visible = false
	title_t -= delta
	lbl_title.visible = title_t > 0
	red.color.a = maxf(red.color.a - delta * 1.2, 0.0)
	if player.dead:
		if Input.is_action_just_pressed("recomecar"):
			_start_game()
		_update_hud()
		_js_bridge(delta)
		return
	if Input.is_action_just_pressed("trocar_controle"):
		player.tank = not player.tank
		_prompt("Controle " + ("tanque" if player.tank else "moderno"), 1.5)
	RenderingServer.global_shader_parameter_set("g_player_pos", player.global_position)
	RenderingServer.global_shader_parameter_set("g_flash", player.flash)
	if not transitioning:
		_update_camera()
		near_door = {}
		for d in room["portas"]:
			var dp: Vector3 = d["pos"]
			var to_d := dp - player.global_position
			to_d.y = 0
			if to_d.length() < 1.4 and player.facing().angle_to(to_d) < deg_to_rad(70):
				near_door = d
		if not near_door.is_empty() and not player.aiming:
			if prompt_t <= 0:
				lbl_prompt.text = "[E] abrir a porta"
			if Input.is_action_just_pressed("acao"):
				_go_through(near_door)
		elif prompt_t <= 0:
			lbl_prompt.text = ""
	prompt_t -= delta
	_update_hud()
	_js_bridge(delta)


## Ponte para testes no navegador: lê window.gaiolaCmd e publica window.gaiolaState.
func _js_bridge(delta: float) -> void:
	if not OS.has_feature("web"):
		return
	js_t += delta
	if js_t < 0.25:
		return
	js_t = 0.0
	var cmd: Variant = JavaScriptBridge.eval("(function(){var c=window.gaiolaCmd||'';window.gaiolaCmd='';return c;})()", true)
	if cmd is String and cmd != "":
		for part in (cmd as String).split(";"):
			var kv := part.split(":")
			match kv[0]:
				"tp":
					var n := kv[1].split(",")
					player.teleport(Vector3(float(n[0]), 0, float(n[1])), float(n[2]))
				"modo":
					player.tank = kv[1] == "tanque"
				"ajuda":
					lbl_help.visible = kv[1] == "1"
					lbl_help.set_meta("t", 999.0)
				"fps":
					show_fps = kv[1] == "1"
					lbl_fps.visible = show_fps
				"ps1":
					RenderingServer.global_shader_parameter_set("g_ps1", float(kv[1]))
				"sala":
					var n2 := kv[2].split(",")
					_load_room(kv[1], Vector3(float(n2[0]), 0, float(n2[1])), float(n2[2]))
				"titulo":
					title_t = 0.0
				"vida":
					player.hp = int(kv[1])
				"inimigo":
					var n3 := kv[1].split(",")
					for e in get_tree().get_nodes_in_group("inimigo"):
						if e.is_alive():
							e.global_position = Vector3(float(n3[0]), 0, float(n3[1]))
							e.rotation.y = float(n3[2])
							e.reset_physics_interpolation()
							e.state = "parado"
							e.cd = 2.0
	var en_hp := -1
	var en_state := ""
	for e in get_tree().get_nodes_in_group("inimigo"):
		en_hp = e.hp
		en_state = e.state
	var p := player.global_position
	var st := {
		"sala": room_id, "cam": active_cam, "x": snappedf(p.x, 0.01), "z": snappedf(p.z, 0.01),
		"yaw": snappedf(player.rotation.y, 0.01), "hp": player.hp, "balas": player.ammo,
		"mirando": player.aiming, "tanque": player.tank, "morta": player.dead,
		"inimigo_hp": en_hp, "inimigo_estado": en_state, "fps": snappedf(fps_now, 0.1),
		"fps_min": snappedf(fps_min, 0.1), "pior_ms": snappedf(frame_ms_max, 0.1),
		"transicao": transitioning, "porta_perto": not near_door.is_empty(),
		"cpu_ms": snappedf((Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0, 0.01),
	}
	JavaScriptBridge.eval("window.gaiolaState=" + JSON.stringify(st) + ";", true)
