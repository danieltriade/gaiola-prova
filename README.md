# Gaiola - sala de prova

Spike técnico do survival horror **Gaiola** (estilo PS1, original), com a spec do Game Designer v0.1 e a arte v0.1 do Diretor de Arte (`enfermeira.glb`, `afogado.glb`, `sala_conves_enfermaria.glb`). Sem som por enquanto.

**Jogar no navegador do PC:** https://danieltriade.github.io/gaiola-prova/

## O que tem
- Convés das redes (6 x 11 m) com 3 câmeras fixas do .glb (C1 entrada, C2 baixa entre as redes, C3 fundo), trocadas pelos gatilhos `gatilho_c1..c3`; enfermaria de bordo atrás da porta trancada (câmera `cam_enfermaria`).
- Controle **moderno** (padrão, com trava de direção no corte de câmera) e **tanque** (tecla T).
- Revólver de 6 com recarga instantânea; 8 balas na sala (6 + 2 na mala). Mira automática; mirando, frente = mira alta (cabeça), trás = baixa.
- Chave de ferro na mala; porta trancada que abre com ela. Textos de exame: redes, rádio, trilha de lodo, mala, quadro de paradas.
- Afogado começa caído debaixo da rede (`spawn_afogado_caido`) e levanta ao pegar a chave ou ao passar de z 8,3, perto da mala (`linha_do_meio_z`); persegue devagar, agarra (aperte E repetido para se soltar), cai com 4 tiros no corpo ou 2 na cabeça.
- Efeito PS1: 320x240 sem filtro, jitter de vértice, textura afim, luz por vértice, neblina, dithering 15 bits (F2 liga e desliga).

## Dados
Valores de jogo em `dados/prova.json` (os ainda em ajuste estão listados em `_placeholder`). As animações tocam aceleradas na proporção velocidade da spec / velocidade da animação, para o pé não deslizar.

## Controles
| Ação | Teclado e mouse | Controle |
|---|---|---|
| Andar | WASD ou setas | analógico esquerdo ou direcional |
| Correr | Shift | B |
| Examinar, pegar, abrir porta, soltar-se | E, Espaço, clique | A |
| Mirar | botão direito, K ou Ctrl | RB ou LT |
| Atirar (mirando) | clique, Espaço ou J | A ou RT |
| Recarregar | Q | X |
| Moderno / tanque | T | Back |
| Ajuda, efeito PS1, FPS | F1, F2, F3 | |
| Modo de teste (estado, animação e posição do afogado e da enfermeira, distância) | F4 ou Tab | |
| Reiniciar a sala | R | Start |

Tanque: trás + Shift faz meia-volta. R reinicia a sala a qualquer momento. `?fps` na URL mostra o FPS desde o início.

## Técnica
- Godot 4.7.2, GDScript, renderer Compatibility (WebGL 2). Export web **sem threads** (dispensa SharedArrayBuffer e cabeçalhos especiais).
- O GitHub Actions (`.github/workflows/pages.yml`) baixa o Godot, importa, exporta e publica a cada push na `main`.
- `scripts/rooms.gd`: o que o .glb não traz (colisão em caixas simples, porta, nome, ambiente). Câmeras, gatilhos, pontos de exame `exam_*`, luzes `luz_*` e pontos de nascimento vêm dos nós do `.glb`. `shaders/ps1.gdshader`: material PS1 (também recorta o magenta das texturas do Diretor de Arte). `scripts/ps1.gd`: carrega os .glb e troca os materiais pelo PS1.
- Teste ponta a ponta no Chrome headless: `node testes/t_sala.mjs <url> <pasta_prints>` e `node testes/t_estados.mjs <url> <pasta_prints>` (afogado visível em cada estado, sem reposicioná-lo) (Node 22).
- Animações: interpolação linear por padrão; `"animacao_interpolacao": "degrau"` em `dados/prova.json` toca em degrau de 15 qps, como no PS1.
