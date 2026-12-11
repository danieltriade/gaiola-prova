# Gaiola - sala de prova

Spike técnico do survival horror **Gaiola** (estilo PS1, original). Arte, textos e regras são **provisórios**: tudo é gerado por código até a arte do Diretor de Arte e a spec do Game Designer chegarem.

**Jogar no navegador do PC:** https://danieltriade.github.io/gaiola-prova/

## O que tem
- 1 sala com 3 câmeras fixas que trocam pela posição da protagonista, e uma porta para a sala 2 (vazia).
- Controle **moderno** (padrão, relativo à câmera; no corte mantém a direção enquanto o direcional não muda) e **tanque** (tecla T).
- Correr, mirar com mira automática, atirar (12 balas), 1 inimigo (afogado) que persegue, agarra e cai com 4 tiros.
- Efeito PS1: 3D em 320x240 ampliado sem filtro, jitter de vértice, textura afim, luz por vértice, neblina e dithering 4x4 em 15 bits (F2 liga e desliga).

## Controles
| Ação | Teclado e mouse | Controle |
|---|---|---|
| Andar | WASD ou setas | analógico esquerdo ou direcional |
| Correr | Shift | B |
| Mirar | botão direito, K ou Ctrl | RB ou LT |
| Atirar (mirando) / abrir porta | clique, Espaço, J, E | A ou RT |
| Moderno / tanque | T | Back |
| Ajuda, efeito PS1, FPS | F1, F2, F3 | |

Tanque: trás + Shift faz meia-volta. Morreu: R recomeça. `?fps` na URL mostra o FPS desde o início.

## Técnica
- Godot 4.7.2, GDScript, renderer Compatibility (WebGL 2). Export web **sem threads**: não precisa de SharedArrayBuffer nem de cabeçalhos especiais, por isso roda no GitHub Pages.
- O GitHub Actions (`.github/workflows/pages.yml`) baixa o Godot, exporta e publica a cada push na `main`.
- `scripts/rooms.gd`: salas como dados (tamanho, blocos, câmeras e zonas, portas, inimigos). `shaders/ps1.gdshader`: material PS1.
- Teste ponta a ponta no Chrome headless: `node testes/t_sala.mjs <url> <pasta_prints>` (Node 22).

## Rodar localmente
```bash
godot --headless --path . --export-release "Web" build/web/index.html
python3 -m http.server -d build/web 8000
```
