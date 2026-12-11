## Raiz do jogo: lê dados/prova.json, monta a sala a partir dos dados, troca
## câmeras fixas pela posição, examináveis, chave, porta trancada, HUD e FPS.
## O 3D roda num SubViewport de 320x240 ampliado sem filtro.
extends Control

const RENDER_SIZE := Vector2i(320, 240)
const DATA_PATH := "res://dados/prova.json"
const ROOM_MODEL := "res://arte/sala_conves_enfermaria.glb"

var data: Dictionary = {}
var svp: SubViewport
var world: Node3D
var room_node: Node3D
var player: Player
var room_id := ""
var room: Dictionary
var cams: Array = []  # [{cam: Camera3D, zona: Rect2}]
var active_cam := -1
var hammocks: Array[Node3D] = []
var key_mesh: MeshInstance3D
# estado do mundo (sobrevive à troca de sala)
var dead_enemies := {}
var has_key := false
var key_taken := false
var enemy_awake := false
var door_unlocked := false
var transitioning := false
var near_door: Dictionary = {}
var near_exam: Dictionary = {}
var text_open := false
var text_then: Callable

var screen: TextureRect
var fade: ColorRect
var red: ColorRect
var text_box: PanelContainer
var text_label: Label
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
var t_game := 0.0

var fps_frames := 0
var fps_time := 0.0
var fps_now := 0.0
var fps_min := 999.0
var frame_ms_max := 0.0
var frame_ms_max_win := 0.0
var js_t := 0.0


func _ready() -> void:
	data = _load_data()
	_setup_input()
	_build_ui()
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("window.location.search", true)
		if q is String and (q as String).contains("fps"):
			show_fps = true
	lbl_fps.visible = show_fps
	_start_game()


func _load_data() -> Dictionary:
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_error("sem " + DATA_PATH)
		return {"protagonista": {}, "afogado": {}, "textos": {}}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func _txt(id: String) -> String:
	return String((data.get("textos", {}) as Dictionary).get(id, id))


func _start_game() -> void:
	dead_enemies.clear()
	has_key = false
	key_taken = false
	enemy_awake = false
	door_unlocked = false
	text_open = false
	text_box.visible = false
	if player:
		player.queue_free()
	player = Player.new()
	player.name = "Protagonista"
	player.setup(data.get("protagonista", {}))
	player.died.connect(_on_player_died)
	player.hurt_taken.connect(_on_player_hurt)
	player.no_ammo.connect(func(): _prompt("Sem balas", 1.2))
	player.reloaded.connect(func(): _prompt("Recarregou", 0.8))
	player.grab_changed.connect(func(on: bool):
		if on:
			_prompt("Aperte E repetido para se soltar", 2.0))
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
		"recarregar": [K.call(KEY_Q), J.call(JOY_BUTTON_X)],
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
	lbl_status.size = Vector2(520, 40)
	lbl_mode = _label(18, HORIZONTAL_ALIGNMENT_RIGHT, Color(0.7, 0.7, 0.66))
	lbl_mode.position = Vector2(480, 668)
	lbl_mode.size = Vector2(456, 40)
	lbl_prompt = _label(22, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_prompt.position = Vector2(0, 610)
	lbl_prompt.size = Vector2(960, 40)
	lbl_fps = _label(18, HORIZONTAL_ALIGNMENT_RIGHT, Color(0.6, 1.0, 0.6))
	lbl_fps.position = Vector2(560, 12)
	lbl_fps.size = Vector2(388, 60)
	lbl_help = _label(18, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_help.position = Vector2(24, 96)
	lbl_help.size = Vector2(640, 400)
	lbl_help.text = "\n".join([
		"GAIOLA - sala de prova (som e parte da arte ainda provisórios)",
		"",
		"Andar: WASD ou setas      Correr: Shift",
		"Examinar, pegar, abrir porta: E, Espaço ou clique",
		"Mirar: segurar botão direito, K ou Ctrl (fica parada)",
		"Mirando: frente = mira alta (cabeça), trás = mira baixa",
		"Atirar (mirando): clique, Espaço ou J     Recarregar: Q",
		"Agarrada: aperte E repetido para se soltar",
		"T: controle moderno / tanque (trás + Shift = meia-volta)",
		"F1: esta ajuda   F2: efeito PS1   F3: FPS",
	])
	lbl_dead = _label(40, HORIZONTAL_ALIGNMENT_CENTER, Color(0.85, 0.1, 0.1))
	lbl_dead.position = Vector2(0, 300)
	lbl_dead.size = Vector2(960, 120)
	lbl_dead.text = "VOCÊ MORREU\n[R] recomeçar"
	lbl_dead.visible = false
	text_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.03, 0.88)
	sb.border_color = Color(0.45, 0.42, 0.36)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(18)
	text_box.add_theme_stylebox_override("panel", sb)
	text_box.position = Vector2(80, 520)
	text_box.size = Vector2(800, 130)
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_label = Label.new()
	var ls := LabelSettings.new()
	ls.font_size = 22
	ls.font_color = Color(0.9, 0.88, 0.82)
	text_label.label_settings = ls
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.custom_minimum_size = Vector2(760, 90)
	text_box.add_child(text_label)
	text_box.visible = false
	add_child(text_box)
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


func _show_text(text: String, then := Callable()) -> void:
	text_open = true
	text_then = then
	text_label.text = text
	text_box.visible = true
	lbl_prompt.text = ""
	player.set_physics_process(false)


func _close_text() -> void:
	text_open = false
	text_box.visible = false
	player.set_physics_process(true)
	if text_then.is_valid():
		var f := text_then
		text_then = Callable()
		f.call()


func _update_hud() -> void:
	var st := "Bem"
	var col := Color(0.55, 0.85, 0.5)
	if player.hp <= player.max_hp / 3:
		st = "Grave"
		col = Color(0.95, 0.3, 0.25)
	elif player.hp <= player.max_hp * 2 / 3:
		st = "Ferida"
		col = Color(0.95, 0.8, 0.3)
	var mira := ""
	if player.aiming:
		mira = "    Mira: " + ["baixa", "meio", "alta"][player.aim_level]
	lbl_status.text = "%s    Balas: %d + %d%s%s" % [st, player.cylinder, player.reserve, "    Chave" if has_key else "", mira]
	lbl_status.label_settings.font_color = col
	lbl_mode.text = "Controle: %s  [T]" % ("tanque" if player.tank else "moderno")


# ---------------------------------------------------------------- salas

func _set_lights(r: Dictionary) -> void:
	var lc: Color = r["cor_lampada"]
	RenderingServer.global_shader_parameter_set("g_lamp_pos", r["lampada"])
	RenderingServer.global_shader_parameter_set("g_lamp_color", Vector4(lc.r, lc.g, lc.b, r["raio_lampada"]))
	var lc2: Color = r["cor_lampada2"]
	RenderingServer.global_shader_parameter_set("g_lamp2_pos", r["lampada2"])
	RenderingServer.global_shader_parameter_set("g_lamp2_color", Vector4(lc2.r, lc2.g, lc2.b, r["raio_lampada2"]))
	var amb: Color = r["ambiente"]
	RenderingServer.global_shader_parameter_set("g_ambient", Vector4(amb.r, amb.g, amb.b, 1))
	var fc: Color = r["neblina"]
	RenderingServer.global_shader_parameter_set("g_fog_color", Vector4(fc.r, fc.g, fc.b, 1))
	RenderingServer.global_shader_parameter_set("g_fog_range", r["neblina_faixa"])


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
		en.cfg = data.get("afogado", {})
		en.killed.connect(func(eid: String): dead_enemies[eid] = true)
		room_node.add_child(en)
		en.global_position = ed["pos"]
		en.rotation.y = ed["yaw"]
		en.reset_physics_interpolation()
		if dead_enemies.has(ed["id"]):
			en.set_dead_pose()
		elif ed.get("comeca", "") == "caido" and not enemy_awake:
			en.start_lying()
		else:
			en.state = "perseguir"
	_set_lights(room)
	active_cam = -1
	_update_camera(false)
	lbl_title.text = room["nome"]
	title_t = 2.5


func _static_box(parent: Node3D, pos: Vector3, size: Vector3, tex: String, tile := 1.0, collide := true, layer := 1) -> void:
	Ps1.box(parent, pos, size, tex, Color.WHITE, tile)
	if collide:
		_collider(parent, pos, size, layer)


func _collider(parent: Node3D, pos: Vector3, size: Vector3, layer := 1) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = layer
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
		_static_box(parent, b["pos"], b["tam"], tex, (b["tam"] as Vector3).x if tex == "caixa" else 1.0)
	for b in r["enfeites"]:
		Ps1.box(parent, b["pos"], b["tam"], b["tex"], b.get("cor", Color.WHITE), (b["tam"] as Vector3).x, b.get("emissivo", 0.0))
	# lodo: manchas no chão da escotilha até debaixo das redes
	for p in r["lodo"]:
		var mi := MeshInstance3D.new()
		mi.mesh = Ps1.box_mesh(Vector3(0.7, 0.01, 0.55), 0.7)
		mi.material_override = Ps1.mat("lodo")
		mi.position = (p as Vector3) + Vector3(0, 0.006, 0)
		mi.rotation.y = 0.7
		parent.add_child(mi)
	# redes: tiras penduradas no eixo Z, dos dois lados do corredor central
	hammocks.clear()
	var idx := 0
	for row in r["fileiras_redes"]:
		var x0: float = row["x0"]
		var x1: float = row["x1"]
		var n := maxi(1, int(round((x1 - x0) / 0.62)) + 1)
		for side in [-1, 1]:
			for i in n:
				var x := lerpf(x0, x1, float(i) / max(n - 1, 1))
				var hk := Node3D.new()
				hk.position = Vector3(x, 1.85, side * 1.95)
				parent.add_child(hk)
				var mi := MeshInstance3D.new()
				mi.mesh = Ps1.hammock_mesh(2.2, 0.62, 0.75)
				mi.material_override = Ps1.mat("rede", Color.WHITE, 0.0, true)
				hk.add_child(mi)
				if idx in row.get("vultos", []):
					Ps1.box(hk, Vector3(0, -0.62, 0.1), Vector3(0.42, 0.28, 1.5), "lona", Color.WHITE, 0.6)
				hk.set_meta("fase", randf() * TAU)
				hammocks.append(hk)
				idx += 1
				# cordas até o teto
				for zz in [-1.1, 1.1]:
					Ps1.box(hk, Vector3(0, 0.25, zz), Vector3(0.02, 0.5, 0.02), "liso", Color(0.4, 0.33, 0.24))
			# colisão da fileira só para a protagonista (o afogado atravessa as redes)
			_collider(parent, Vector3((x0 + x1) * 0.5, 1.0, side * 2.0), Vector3(x1 - x0 + 0.62, 1.2, 2.2), 8)
	# chave na mala
	key_mesh = null
	if r.has("chave") and not key_taken:
		key_mesh = Ps1.box(parent, r["chave"], Vector3(0.14, 0.03, 0.05), "liso", Color(0.75, 0.65, 0.35), 1.0, 0.6)
	# lâmpadas (só visual; a luz é global)
	for lk in ["lampada", "lampada2"]:
		var lp: Vector3 = r[lk]
		if lp.y < 0:
			continue
		Ps1.box(parent, lp + Vector3(0, 0.2, 0), Vector3(0.02, 0.3, 0.02), "liso", Color(0.1, 0.1, 0.1))
		Ps1.box(parent, lp, Vector3(0.14, 0.12, 0.14), "liso", r["cor_" + lk], 1.0, 1.0)
	# portas
	for d in r["portas"]:
		var dn := Node3D.new()
		dn.position = d["pos"]
		dn.rotation.y = d["yaw"]
		parent.add_child(dn)
		Ps1.box(dn, Vector3(0, 1.0, -0.03), Vector3(1.0, 2.0, 0.06), "porta", Color(0.55, 0.75, 0.6), 1.0)
		Ps1.box(dn, Vector3(0, 2.07, -0.05), Vector3(1.2, 0.14, 0.1), "metal_escuro", Color.WHITE, 1.0)
		Ps1.box(dn, Vector3(-0.57, 1.0, -0.05), Vector3(0.1, 2.1, 0.1), "metal_escuro", Color.WHITE, 1.0)
		Ps1.box(dn, Vector3(0.57, 1.0, -0.05), Vector3(0.1, 2.1, 0.1), "metal_escuro", Color.WHITE, 1.0)
	# câmeras fixas
	cams.clear()
	for c in r["cameras"]:
		var cam := Camera3D.new()
		cam.fov = c["fov"]
		cam.near = 0.05
		cam.far = 30.0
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


func _wake_enemy() -> void:
	if enemy_awake:
		return
	enemy_awake = true
	for e in get_tree().get_nodes_in_group("inimigo"):
		e.wake()


func _examine(ex: Dictionary) -> void:
	var id: String = ex["id"]
	if id == "mala":
		if key_taken:
			_show_text(_txt("mala_vazia"))
			return
		key_taken = true
		has_key = true
		if key_mesh:
			key_mesh.visible = false
		var extra: int = int(data.get("mala_balas", 2))
		player.add_reserve(extra)
		var msg := _txt("mala")
		if extra > 0:
			msg += "\n" + _txt("mala_balas")
		# pegar a chave levanta o afogado (quando a caixa de texto fecha)
		_show_text(msg, _wake_enemy)
		return
	_show_text(_txt(id))


func _use_door(d: Dictionary) -> void:
	if d.get("trancada", false) and not door_unlocked:
		if not has_key:
			_show_text(_txt("porta_trancada"))
			return
		door_unlocked = true
		_show_text(_txt("porta_abre"), func(): _go_through(d))
		return
	_go_through(d)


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
	t_game += delta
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
	# redes balançam com o motor
	for hk in hammocks:
		hk.rotation.z = sin(t_game * 1.3 + float(hk.get_meta("fase"))) * 0.06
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
	if text_open:
		if Input.is_action_just_pressed("acao"):
			_close_text()
	elif not transitioning:
		_update_camera()
		if room_id == "sala1" and not enemy_awake and player.global_position.x > float(data.get("linha_do_meio_x", 0.0)):
			_wake_enemy()
		near_door = {}
		near_exam = {}
		if not player.grabbed and not player.aiming:
			var best := 99.0
			for d in room["portas"]:
				var to_d: Vector3 = (d["pos"] as Vector3) - player.global_position
				to_d.y = 0
				if to_d.length() < 1.4 and player.facing().angle_to(to_d) < deg_to_rad(70):
					near_door = d
			for ex in room["examinaveis"]:
				var to_e: Vector3 = (ex["pos"] as Vector3) - player.global_position
				to_e.y = 0
				var dist := to_e.length()
				if dist < float(ex["raio"]) and dist < best and (dist < 0.4 or player.facing().angle_to(to_e) < deg_to_rad(80)):
					best = dist
					near_exam = ex
		if not near_door.is_empty():
			if prompt_t <= 0:
				lbl_prompt.text = "[E] abrir a porta"
			if Input.is_action_just_pressed("acao"):
				_use_door(near_door)
		elif not near_exam.is_empty():
			if prompt_t <= 0:
				lbl_prompt.text = "[E] pegar" if near_exam["id"] == "mala" and not key_taken else "[E] examinar"
			if Input.is_action_just_pressed("acao"):
				_examine(near_exam)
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
				"titulo":
					title_t = 0.0
				"vida":
					player.hp = int(kv[1])
				"recomecar":
					_start_game()
				"congelar":
					for e in get_tree().get_nodes_in_group("inimigo"):
						e.set_physics_process(kv[1] != "1")
				"inimigo":
					var n3 := kv[1].split(",")
					for e in get_tree().get_nodes_in_group("inimigo"):
						if e.is_targetable():
							e.global_position = Vector3(float(n3[0]), 0, float(n3[1]))
							e.rotation.y = float(n3[2])
							e.reset_physics_interpolation()
							e.cd = 2.0
	var en_hp := -1
	var en_state := ""
	var en_pos := Vector3.ZERO
	var en_model := false
	for e in get_tree().get_nodes_in_group("inimigo"):
		en_hp = e.hp
		en_state = e.state
		en_pos = e.global_position
		en_model = e.uses_model()
	var p := player.global_position
	var st := {
		"sala": room_id, "cam": active_cam, "x": snappedf(p.x, 0.01), "z": snappedf(p.z, 0.01),
		"yaw": snappedf(player.rotation.y, 0.01), "hp": player.hp, "tambor": player.cylinder, "reserva": player.reserve,
		"mirando": player.aiming, "mira": player.aim_level, "tanque": player.tank, "morta": player.dead, "agarrada": player.grabbed,
		"chave": has_key, "afogado_acordado": enemy_awake, "texto": text_label.text if text_open else "",
		"exame_perto": near_exam.get("id", ""), "porta_perto": not near_door.is_empty(),
		"inimigo_hp": en_hp, "inimigo_estado": en_state, "inimigo_x": snappedf(en_pos.x, 0.01), "inimigo_z": snappedf(en_pos.z, 0.01),
		"afogado_glb": en_model, "enfermeira_glb": player.anim != null,
		"fps": snappedf(fps_now, 0.1), "fps_min": snappedf(fps_min, 0.1), "pior_ms": snappedf(frame_ms_max, 0.1),
		"transicao": transitioning,
	}
	JavaScriptBridge.eval("window.gaiolaState=" + JSON.stringify(st) + ";", true)
