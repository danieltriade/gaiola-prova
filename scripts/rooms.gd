## Dados das salas (placeholder até a spec do Game Designer e a sala do barco
## do Diretor de Arte). Cada sala é montada a partir deste dicionário.
## Coordenadas em metros; a sala fica centrada na origem.
## zona das câmeras: Rect2(x, z, largura, profundidade) no chão.
class_name Rooms
extends RefCounted


static func get_room(id: String) -> Dictionary:
	match id:
		"sala1":
			return {
				"nome": "Porão do barco",
				"tamanho": Vector3(14, 3.2, 9),
				"piso": "madeira", "parede": "metal", "teto": "metal_escuro",
				"lampada": Vector3(1.5, 2.75, -0.5),
				"cor_lampada": Color(1.0, 0.78, 0.5), "raio_lampada": 8.5,
				"ambiente": Color(0.16, 0.19, 0.22),
				"neblina": Color(0.02, 0.04, 0.045), "neblina_faixa": Vector2(5.0, 15.0),
				"blocos": [
					# divisória com passagem ao sul
					{"pos": Vector3(-1.5, 1.6, -1.95), "tam": Vector3(0.3, 3.2, 5.1), "tex": "metal"},
					# caixas
					{"pos": Vector3(3.5, 0.5, -3.4), "tam": Vector3(1.2, 1.0, 1.0), "tex": "caixa"},
					{"pos": Vector3(3.6, 1.4, -3.4), "tam": Vector3(0.8, 0.8, 0.8), "tex": "caixa"},
					{"pos": Vector3(4.8, 0.4, -3.7), "tam": Vector3(0.8, 0.8, 0.8), "tex": "caixa"},
					{"pos": Vector3(-4.2, 0.45, -1.2), "tam": Vector3(1.6, 0.9, 0.9), "tex": "caixa"},
					# coluna de sustentação
					{"pos": Vector3(2.0, 1.6, 1.5), "tam": Vector3(0.3, 3.2, 0.3), "tex": "metal_escuro"},
					# banco ao sul
					{"pos": Vector3(1.6, 0.25, 4.05), "tam": Vector3(2.6, 0.5, 0.6), "tex": "madeira"},
				],
				"vigas": [
					{"pos": Vector3(-4.5, 3.0, 0), "tam": Vector3(0.25, 0.3, 9)},
					{"pos": Vector3(1.5, 3.0, 0), "tam": Vector3(0.25, 0.3, 9)},
					{"pos": Vector3(5.0, 3.0, 0), "tam": Vector3(0.25, 0.3, 9)},
				],
				"cilindros": [
					{"pos": Vector3(-6.2, 0.55, -3.7), "raio": 0.35, "altura": 1.1, "tex": "barril"},
					{"pos": Vector3(-5.4, 0.55, -3.9), "raio": 0.35, "altura": 1.1, "tex": "barril"},
					{"pos": Vector3(6.2, 0.55, 3.6), "raio": 0.35, "altura": 1.1, "tex": "barril"},
				],
				"cameras": [
					{"pos": Vector3(-1.95, 2.9, -4.1), "alvo": Vector3(-5.0, 0.6, 2.2), "fov": 62.0, "zona": Rect2(-7.0, -4.5, 5.5, 9.0)},
					{"pos": Vector3(-1.1, 2.9, -4.15), "alvo": Vector3(2.0, 0.4, 3.0), "fov": 62.0, "zona": Rect2(-1.5, -4.5, 4.5, 9.0)},
					{"pos": Vector3(3.2, 2.9, 4.15), "alvo": Vector3(6.2, 0.6, -1.5), "fov": 62.0, "zona": Rect2(3.0, -4.5, 4.0, 9.0)},
				],
				"portas": [
					{"pos": Vector3(7.0, 0, 1.0), "yaw": PI * 0.5, "destino": "sala2", "chegada": Vector3(-3.0, 0, 0), "chegada_yaw": -PI * 0.5},
				],
				"inimigos": [
					{"id": "afogado1", "pos": Vector3(2.8, 0, -1.2), "yaw": PI * 0.5},
				],
				"inicio": Vector3(-5.5, 0, 2.6), "inicio_yaw": -PI * 0.5,
			}
		"sala2":
			return {
				"nome": "Corredor (vazio)",
				"tamanho": Vector3(8, 3.0, 5),
				"piso": "metal_escuro", "parede": "metal", "teto": "metal_escuro",
				"lampada": Vector3(0.5, 2.6, 0.0),
				"cor_lampada": Color(0.6, 0.75, 0.85), "raio_lampada": 6.5,
				"ambiente": Color(0.12, 0.14, 0.17),
				"neblina": Color(0.01, 0.02, 0.03), "neblina_faixa": Vector2(3.0, 11.0),
				"blocos": [],
				"vigas": [],
				"cilindros": [
					{"pos": Vector3(3.2, 0.55, -1.8), "raio": 0.35, "altura": 1.1, "tex": "barril"},
				],
				"cameras": [
					{"pos": Vector3(3.6, 2.6, 2.2), "alvo": Vector3(-2.0, 0.5, -0.8), "fov": 62.0, "zona": Rect2(-4.0, -2.5, 8.0, 5.0)},
				],
				"portas": [
					{"pos": Vector3(-4.0, 0, 0.0), "yaw": -PI * 0.5, "destino": "sala1", "chegada": Vector3(6.0, 0, 1.0), "chegada_yaw": PI * 0.5},
				],
				"inimigos": [],
				"inicio": Vector3(-3.0, 0, 0), "inicio_yaw": -PI * 0.5,
			}
	return {}
