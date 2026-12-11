# Gaiola - sala de prova

Spike técnico do survival horror **Gaiola** (estilo PS1, original), com a spec do Game Designer v0.1. Arte do afogado pelo Diretor de Arte; protagonista e sala ainda provisórias (geradas por código) até chegarem `enfermeira.glb` e `sala_conves_enfermaria.glb`. Sem som por enquanto.

**Jogar no navegador do PC:** https://danieltriade.github.io/gaiola-prova/

## O que tem
- Salão das redes com 3 câmeras fixas (C1 entrada, C2 baixa entre as redes, C3 fundo) e corredor dos camarotes vazio atrás da porta.
- Controle **moderno** (padrão, com trava de direção no corte de câmera) e **tanque** (tecla T).
- Revólver de 6 com recarga instantânea; 8 balas na sala (6 + 2 na mala). Mira automática; mirando, frente = mira alta (cabeça), trás = baixa.
- Chave de ferro na mala; porta trancada que abre com ela. Textos de exame: redes, rádio, trilha de lodo, mala, quadro de paradas.
- Afogado começa caído debaixo das redes e levanta ao pegar a chave ou ao passar da linha do meio; persegue devagar, agarra (aperte E repetido para se soltar), cai com 4 tiros no corpo ou 2 na cabeça.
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

Tanque: trás + Shift faz meia-volta. Morreu: R recomeça. `?fps` na URL mostra o FPS desde o início.

## Técnica
- Godot 4.7.2, GDScript, renderer Compatibility (WebGL 2). Export web **sem threads** (dispensa SharedArrayBuffer e cabeçalhos especiais).
- O GitHub Actions (`.github/workflows/pages.yml`) baixa o Godot, importa, exporta e publica a cada push na `main`.
- `scripts/rooms.gd`: salas como dados. `shaders/ps1.gdshader`: material PS1 (também recorta o magenta das texturas do Diretor de Arte). `scripts/ps1.gd`: carrega os .glb e troca os materiais pelo PS1.
- Teste ponta a ponta no Chrome headless: `node testes/t_sala.mjs <url> <pasta_prints>` (Node 22).
