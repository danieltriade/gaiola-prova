## Fábrica de malhas, texturas e materiais no estilo PS1.
## Tudo é gerado por código: placeholders até a arte do Diretor de Arte chegar.
class_name Ps1
extends RefCounted

const SHADER := preload("res://shaders/ps1.gdshader")

static var _tex_cache := {}
static var _contato: Dictionary = {}  # sombra_contato.glb do Diretor de Arte (malha + material)
static var _shader_var := {}  # variantes do shader PS1: "2f", "blend", "2f_blend"
static var nitido := false  # modo nítido (?nitido ou F5): 480x360, tremor suave, sombra suave
static var _soft_mat: StandardMaterial3D


## Sombra sob o personagem. Com arte/sombra_contato.glb (rodada 2 do cenário): a sombra
## de contato translúcida do Diretor de Arte nos dois modos. Sem ela: disco duro (padrão)
## e mancha suave (modo nítido).
static func blob_shadow(parent: Node3D, r: float) -> void:
	if _contato.is_empty() and ResourceLoader.exists("res://arte/sombra_contato.glb"):
		var m := load_model("res://arte/sombra_contato.glb", [])
		var mis: Array = (m["model"] as Node).find_children("*", "MeshInstance3D", true, false)
		if mis.size() > 0:
			var src: MeshInstance3D = mis[0]
			_contato = {"mesh": src.mesh, "mat": src.get_surface_override_material(0)}
		(m["root"] as Node).free()
	if not _contato.is_empty():
		var c := MeshInstance3D.new()
		c.name = "SombraContato"
		c.mesh = _contato["mesh"]
		c.material_override = _contato["mat"]
		c.scale = Vector3.ONE * (r / 0.36)
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.add_to_group("sombra_contato")
		parent.add_child(c)
		return
	var hard := MeshInstance3D.new()
	hard.mesh = cylinder_mesh(r, 0.01, 8)
	hard.material_override = mat("liso", Color(0, 0, 0), 1.0)
	hard.position.y = 0.012
	hard.add_to_group("sombra_dura")
	hard.visible = not nitido
	parent.add_child(hard)
	if _soft_mat == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.75))
		g.set_color(1, Color(0, 0, 0, 0))
		g.add_point(0.55, Color(0, 0, 0, 0.45))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		gt.width = 32
		gt.height = 32
		_soft_mat = StandardMaterial3D.new()
		_soft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_soft_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_soft_mat.albedo_texture = gt
		_soft_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_soft_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var soft := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(r * 3.0, r * 3.0)
	soft.mesh = q
	soft.material_override = _soft_mat
	soft.position.y = 0.015
	soft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	soft.add_to_group("sombra_suave")
	soft.visible = nitido
	parent.add_child(soft)


## Material PS1 com textura gerada por nome.
static func mat(tex_name: String, tint := Color.WHITE, emissive := 0.0, two_sided := false) -> ShaderMaterial:
	return mat_tex(texture(tex_name), tint, emissive, two_sided)


## Material PS1 com uma textura qualquer (ex.: a que vem no .glb).
## blend = material BLEND do .glb (sombra de contato): alfa de verdade, sem escrever profundidade.
static func mat_tex(tex: Texture2D, tint := Color.WHITE, emissive := 0.0, two_sided := false, blend := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _variant(two_sided, blend)
	m.set_shader_parameter("tex", tex if tex else texture("liso"))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("emissive", emissive)
	if blend:
		m.render_priority = 1  # depois dos opacos
	return m


static func _variant(two_sided: bool, blend: bool) -> Shader:
	if not two_sided and not blend:
		return SHADER
	var key := ("2f_" if two_sided else "") + ("blend" if blend else "")
	if not _shader_var.has(key):
		var code := SHADER.code
		if two_sided:
			code = code.replace("cull_back", "cull_disabled")
		if blend:
			code = code.replace("depth_draw_opaque", "blend_mix, depth_draw_never")
			code = code.replace("const float ALPHA_CUT = 0.5;", "const float ALPHA_CUT = 0.02;")
			code = code.replace("// ALPHA_OUT", "ALPHA = t.a;")
		var sh := Shader.new()
		sh.code = code
		_shader_var[key] = sh
	return _shader_var[key]


## Carrega um .glb do Diretor de Arte e troca os materiais pelo material PS1.
## Devolve {} se o arquivo não existir (aí o jogo usa o boneco de caixas).
## O modelo olha para +Z; o jogo usa -Z como frente, então o visual gira 180 graus.
static var anim_step := false  # true = 15 qps em degrau (STEP); false = interpolação linear


static func load_model(path: String, loops: Array) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var inst: Node3D = (load(path) as PackedScene).instantiate()
	var mats: Array[ShaderMaterial] = []
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			var tex: Texture2D = null
			var tint := Color.WHITE
			var two := false
			var emi := 0.0
			var blend := false
			if src is BaseMaterial3D:
				blend = (src as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
				tex = (src as BaseMaterial3D).albedo_texture
				tint = (src as BaseMaterial3D).albedo_color
				two = (src as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED
			if src and src.has_meta("extras"):
				var ex: Variant = src.get_meta("extras")
				if ex is Dictionary and (ex as Dictionary).get("emissivo", 0) == 1:
					emi = 1.0
			var m := mat_tex(tex, tint, emi, two, blend)
			if src:
				m.set_meta("nome", src.resource_name)
			mi.set_surface_override_material(i, m)
			mats.append(m)
	var ap: AnimationPlayer = null
	var aps := inst.find_children("*", "AnimationPlayer", true, false)
	if aps.size() > 0:
		ap = aps[0]
		for a in ap.get_animation_list():
			var an := ap.get_animation(a)
			an.loop_mode = Animation.LOOP_LINEAR if a in loops else Animation.LOOP_NONE
			for i in an.get_track_count():
				an.track_set_interpolation_type(i, Animation.INTERPOLATION_NEAREST if anim_step else Animation.INTERPOLATION_LINEAR)
	var visual := Node3D.new()
	visual.name = "Visual"
	visual.rotation.y = PI
	visual.add_child(inst)
	return {"root": visual, "anim": ap, "mats": mats, "model": inst}


## Rede de dormir: tira curva (catenária simples) entre dois ganchos no eixo Z.
## Origem na linha dos ganchos, no meio do comprimento.
static func hammock_mesh(length: float, width: float, sag: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 8
	for i in seg:
		var a0 := float(i) / seg
		var a1 := float(i + 1) / seg
		var z0 := (a0 - 0.5) * length
		var z1 := (a1 - 0.5) * length
		var y0 := -sag * (1.0 - pow(2.0 * a0 - 1.0, 2.0))
		var y1 := -sag * (1.0 - pow(2.0 * a1 - 1.0, 2.0))
		var q := [Vector3(-width * 0.5, y0, z0), Vector3(width * 0.5, y0, z0), Vector3(width * 0.5, y1, z1), Vector3(-width * 0.5, y1, z1)]
		var uv := [Vector2(0, a0 * length), Vector2(width, a0 * length), Vector2(width, a1 * length), Vector2(0, a1 * length)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(uv[k] / 0.6)
			st.add_vertex(q[k])
	return st.commit()


## Caixa com UV em metros (tile = metros por repetição) e faces subdivididas
## a cada `seg` metros, para limitar a distorção da textura afim.
static func box_mesh(size: Vector3, tile := 1.0, seg := 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := [
		[Vector3.RIGHT, Vector3.FORWARD], [Vector3.LEFT, Vector3.BACK],
		[Vector3.UP, Vector3.RIGHT], [Vector3.DOWN, Vector3.RIGHT],
		[Vector3.BACK, Vector3.RIGHT], [Vector3.FORWARD, Vector3.LEFT],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = n.cross(u)
		var du: float = absf(u.dot(size))
		var dv: float = absf(v.dot(size))
		var dn: float = absf(n.dot(size))
		var center: Vector3 = n * dn * 0.5
		var nu: int = maxi(1, ceili(du / seg - 0.01))
		var nv: int = maxi(1, ceili(dv / seg - 0.01))
		for i in nu:
			for j in nv:
				var quad := []
				for c in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
					var a: float = c.x / nu
					var b: float = c.y / nv
					var p: Vector3 = center + u * (-du * 0.5 + du * a) + v * (-dv * 0.5 + dv * b)
					var uv := Vector2(du * a, -dv * b) / tile
					quad.append([p, uv])
				for k in [0, 2, 1, 0, 3, 2]:
					st.set_normal(n)
					st.set_uv(quad[k][1])
					st.add_vertex(quad[k][0])
	return st.commit()


static func cylinder_mesh(radius: float, height: float, sides := 8, tile := 1.0) -> ArrayMesh:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	var am := ArrayMesh.new()
	var arrays := m.get_mesh_arrays()
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in uvs.size():
		uvs[i] = Vector2(uvs[i].x * TAU * radius, uvs[i].y * height) / tile
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


## MeshInstance com caixa e material PS1. pos = centro.
static func box(parent: Node, pos: Vector3, size: Vector3, tex_name: String, tint := Color.WHITE, tile := 1.0, emissive := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = box_mesh(size, tile)
	mi.material_override = mat(tex_name, tint, emissive)
	mi.position = pos
	parent.add_child(mi)
	return mi


# ---------------------------------------------------------------- personagens

## Boneco de caixas com articulações (placeholder). Frente = -Z.
## spec: pele, roupa, calca, sapato, cabelo (Color); saia, touca (bool); escala (float)
static func humanoid(spec: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "Visual"
	var body := Node3D.new()
	body.name = "Corpo"
	root.add_child(body)
	var s: float = spec.get("escala", 1.0)
	body.scale = Vector3(s, s, s)
	var pele: Color = spec["pele"]
	var roupa: Color = spec["roupa"]
	var calca: Color = spec["calca"]
	var sapato: Color = spec["sapato"]
	var cabelo: Color = spec["cabelo"]
	var tex_roupa: String = spec.get("tex_roupa", "pano")
	var tex_pele: String = spec.get("tex_pele", "pele")
	var parts := {"root": root, "body": body}
	for side in [-1, 1]:
		var leg := Node3D.new()
		leg.position = Vector3(0.1 * side, 0.9, 0)
		body.add_child(leg)
		box(leg, Vector3(0, -0.42, 0), Vector3(0.14, 0.84, 0.16), tex_pele if spec.get("saia", false) else tex_roupa, pele if spec.get("saia", false) else calca, 0.5)
		box(leg, Vector3(0, -0.85, -0.03), Vector3(0.15, 0.08, 0.24), "pano", sapato, 0.5)
		parts["leg_l" if side < 0 else "leg_r"] = leg
	var torso := Node3D.new()
	torso.position = Vector3(0, 0.9, 0)
	body.add_child(torso)
	parts["torso"] = torso
	box(torso, Vector3(0, 0.34, 0), Vector3(0.42, 0.62, 0.24), tex_roupa, roupa, 0.5)
	if spec.get("saia", false):
		box(torso, Vector3(0, -0.12, 0), Vector3(0.46, 0.36, 0.28), tex_roupa, roupa, 0.5)
	if spec.has("detalhe"):
		box(torso, Vector3(0, 0.5, -0.125), Vector3(0.1, 0.1, 0.01), "pano", spec["detalhe"], 0.5, 0.6)
	var head := Node3D.new()
	head.position = Vector3(0, 0.66, 0)
	torso.add_child(head)
	parts["head"] = head
	box(head, Vector3(0, 0.15, 0), Vector3(0.22, 0.26, 0.24), tex_pele, pele, 0.5)
	box(head, Vector3(0, 0.25, 0.03), Vector3(0.24, 0.1, 0.24), "pano", cabelo, 0.5)
	box(head, Vector3(0, 0.12, 0.08), Vector3(0.24, 0.22, 0.12), "pano", cabelo, 0.5)
	var olho: Color = spec.get("olho", Color(0.05, 0.05, 0.05))
	for side in [-1, 1]:
		box(head, Vector3(0.055 * side, 0.17, -0.121), Vector3(0.04, 0.03, 0.01), "pano", olho, 0.5, spec.get("olho_brilho", 0.0))
	if spec.get("touca", false):
		box(head, Vector3(0, 0.33, -0.01), Vector3(0.2, 0.07, 0.16), "pano", Color(0.95, 0.95, 0.92), 0.5)
		box(head, Vector3(0, 0.335, -0.091), Vector3(0.05, 0.05, 0.01), "pano", Color(0.7, 0.08, 0.08), 0.5)
	for side in [-1, 1]:
		var arm := Node3D.new()
		arm.position = Vector3(0.27 * side, 0.6, 0)
		torso.add_child(arm)
		box(arm, Vector3(0, -0.15, 0), Vector3(0.12, 0.3, 0.13), tex_roupa, roupa, 0.5)
		box(arm, Vector3(0, -0.45, 0), Vector3(0.1, 0.3, 0.11), tex_pele, pele, 0.5)
		parts["arm_l" if side < 0 else "arm_r"] = arm
	# sombra redonda no chão
	var sh := MeshInstance3D.new()
	sh.mesh = cylinder_mesh(0.36, 0.01, 8)
	sh.material_override = mat("liso", Color(0.0, 0.0, 0.0), 1.0)
	sh.position = Vector3(0, 0.012, 0)
	root.add_child(sh)
	return parts


## Animação procedural simples: andar, mirar, parado.
static func animate(parts: Dictionary, phase: float, speed01: float, aim: float, droop := 0.0) -> void:
	var sw := sin(phase) * 0.65 * speed01
	(parts["leg_l"] as Node3D).rotation.x = sw
	(parts["leg_r"] as Node3D).rotation.x = -sw
	var arm_sw := -sw * 0.6
	(parts["arm_l"] as Node3D).rotation.x = lerpf(arm_sw, PI * 0.5, aim) + droop
	(parts["arm_r"] as Node3D).rotation.x = lerpf(-arm_sw, PI * 0.5, aim) + droop
	(parts["body"] as Node3D).position.y = absf(sin(phase)) * 0.04 * speed01


# ---------------------------------------------------------------- texturas

static func texture(tex_name: String) -> Texture2D:
	if _tex_cache.has(tex_name):
		return _tex_cache[tex_name]
	var img := Image.create(32, 32, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(tex_name)
	match tex_name:
		"madeira":
			for y in 32:
				var plank := int(y / 8)
				var base := Color(0.36, 0.25, 0.16).darkened(0.12 * (plank % 2))
				var off := plank * 11
				for x in 32:
					var c := base.darkened(rng.randf() * 0.12 + 0.08 * sin((x + off) * 0.7 + plank))
					if y % 8 == 0 or (x + off * 3) % 32 == 0:
						c = Color(0.1, 0.07, 0.05)
					img.set_pixel(x, y, c)
		"metal", "metal_escuro":
			var base := Color(0.32, 0.36, 0.34) if tex_name == "metal" else Color(0.18, 0.2, 0.2)
			for y in 32:
				for x in 32:
					var c := base.darkened(rng.randf() * 0.15)
					if x % 16 == 0 or y % 16 == 0:
						c = base.darkened(0.45)
					elif (x % 16 == 3 or x % 16 == 13) and (y % 16 == 3 or y % 16 == 13):
						c = base.lightened(0.35)
					var rust := sin(x * 0.4) * 0.5 + 0.5
					if rng.randf() < 0.08 + 0.12 * rust * float(y) / 32.0:
						c = c.lerp(Color(0.42, 0.2, 0.08), 0.6)
					img.set_pixel(x, y, c)
		"caixa":
			for y in 32:
				for x in 32:
					var c := Color(0.5, 0.38, 0.22).darkened(rng.randf() * 0.15)
					if x < 3 or x > 28 or y < 3 or y > 28 or absi(x - y) < 2:
						c = Color(0.33, 0.23, 0.12).darkened(rng.randf() * 0.1)
					img.set_pixel(x, y, c)
		"barril":
			for y in 32:
				for x in 32:
					var c := Color(0.45, 0.14, 0.08).darkened(rng.randf() * 0.2)
					if y % 16 < 3:
						c = Color(0.2, 0.2, 0.2).darkened(rng.randf() * 0.2)
					if rng.randf() < 0.1:
						c = Color(0.5, 0.28, 0.1)
					img.set_pixel(x, y, c)
		"porta":
			for y in 32:
				for x in 32:
					var c := Color(0.3, 0.27, 0.22).darkened(rng.randf() * 0.15)
					if x < 2 or x > 29 or y < 2 or y > 29:
						c = Color(0.12, 0.11, 0.1)
					elif y > 5 and y < 13 and x > 9 and x < 22:
						c = Color(0.06, 0.09, 0.1)
					elif x > 24 and x < 28 and y > 15 and y < 19:
						c = Color(0.75, 0.65, 0.35)
					img.set_pixel(x, y, c)
		"pele", "pele_afogado":
			var base := Color(0.86, 0.68, 0.56) if tex_name == "pele" else Color(0.6, 0.7, 0.66)
			for y in 32:
				for x in 32:
					var c := base.darkened(rng.randf() * 0.08)
					if tex_name == "pele_afogado" and rng.randf() < 0.12:
						c = c.lerp(Color(0.25, 0.32, 0.4), 0.5)
					img.set_pixel(x, y, c)
		"trapo":
			for y in 32:
				for x in 32:
					var c := Color(0.75, 0.75, 0.75).darkened(rng.randf() * 0.3)
					if (x * 7 + y * 3) % 11 == 0:
						c = c.darkened(0.4)
					img.set_pixel(x, y, c)
		"liso":
			img.fill(Color.WHITE)
		"rede":
			img = Image.create(32, 32, false, Image.FORMAT_RGBA8)
			for y in 32:
				for x in 32:
					var on := (x + y) % 8 < 2 or (x - y + 64) % 8 < 2
					var c := Color(0.62, 0.5, 0.36).darkened(rng.randf() * 0.25)
					if (y / 8) % 3 == 1:
						c = c.lerp(Color(0.55, 0.2, 0.18), 0.5)
					img.set_pixel(x, y, c if on else Color(0, 0, 0, 0))
		"lona":
			for y in 32:
				for x in 32:
					img.set_pixel(x, y, Color(0.3, 0.32, 0.24).darkened(rng.randf() * 0.25 + 0.1 * sin(x * 0.5 + y * 0.2)))
		"lodo":
			img = Image.create(32, 32, false, Image.FORMAT_RGBA8)
			for y in 32:
				for x in 32:
					var d := Vector2(x - 16, y - 16).length() + rng.randf() * 6.0
					img.set_pixel(x, y, Color(0.06, 0.08, 0.05, 1.0) if d < 14 else Color(0, 0, 0, 0))
		"quadro":
			for y in 32:
				for x in 32:
					var c := Color(0.1, 0.13, 0.11).lightened(rng.randf() * 0.05)
					if x < 2 or x > 29 or y < 2 or y > 29:
						c = Color(0.35, 0.24, 0.14)
					elif y % 7 == 4 and x > 4 and x < 4 + (y * 7) % 20 + 6:
						c = Color(0.8, 0.8, 0.75)
					elif x > 22 and (x + y) % 5 == 0 and y > 6:
						c = Color(0.85, 0.85, 0.8)
					img.set_pixel(x, y, c)
		"mala":
			for y in 32:
				for x in 32:
					var c := Color(0.38, 0.2, 0.12).darkened(rng.randf() * 0.2)
					if y % 16 < 2 or x % 16 == 0:
						c = Color(0.6, 0.5, 0.3)
					img.set_pixel(x, y, c)
		_:  # "pano": ruído claro, usado com tint
			for y in 32:
				for x in 32:
					img.set_pixel(x, y, Color(0.9, 0.9, 0.9).darkened(rng.randf() * 0.12))
	var t := ImageTexture.create_from_image(img)
	_tex_cache[tex_name] = t
	return t
