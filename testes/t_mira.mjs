// Mira nova: trava no afogado, sobe e desce com W/S e com o mouse, marcador na tela,
// gira com A/D (solta a trava), 2 tiros na cabeça. Uso: node t_mira.mjs <url> <pasta_prints>
import { launch, page, sleep } from './cdp.mjs';
import { mkdirSync, writeFileSync } from 'node:fs';
const url = process.argv[2] || 'http://127.0.0.1:8099/';
const out = process.argv[3] || '/tmp/mira';
mkdirSync(out, { recursive: true });
const R = { url, checks: {} };
const ok = (k, v, info) => { R.checks[k] = { ok: !!v, info }; console.log((v ? 'OK   ' : 'FALHA') + ' ' + k + (info !== undefined ? ' ' + JSON.stringify(info) : '')); };
const b = await launch();
try {
  const P = await page(b);
  await P.goto(url);
  await P.waitFor('window.gaiolaState && window.gaiolaState.sala', 90000);
  await P.click(480, 360); await sleep(1500);
  // acorda o afogado pela chave e posiciona os dois no corredor, com a enfermeira de costas para ele (C3)
  await P.cmd('ajuda:0;titulo:0;tp:1.0,7.3,-1.57'); await sleep(400);
  await P.press('KeyE'); await sleep(500); await P.press('KeyE'); await sleep(3200);
  await P.cmd('congelar:1;vida:100;tp:0.5,9.8,0.6;inimigo:0.2,7.2,0'); await sleep(800);
  // botão direito do mouse: trava no afogado à frente (até 100 graus do rosto)
  await P.mouse('mousePressed', 480, 360, 'right'); await sleep(500);
  let s = await P.state();
  ok('botao direito trava no afogado', s.mirando && s.alvo_travado && Math.abs(s.yaw) < 0.25 && s.mira === 1 && s.marcador, { yaw: s.yaw, mira: s.mira, marcador: s.marcador });
  await P.shot(out + '/01_mira_corpo.png');
  // mouse para cima: cabeça; mais para cima continua na cabeça
  for (let i = 0; i < 6; i++) { await P.mouse('mouseMoved', 480, 360 - 12 * (i + 1), 'right'); await sleep(40); }
  await sleep(400); s = await P.state();
  ok('mouse para cima mira a cabeca', s.mira === 2 && s.alvo_travado && s.mira_pitch > 0, { mira: s.mira, pitch: s.mira_pitch });
  await P.shot(out + '/02_mira_cabeca.png');
  for (let i = 0; i < 12; i++) { await P.mouse('mouseMoved', 480, 288 + 12 * (i + 1), 'right'); await sleep(40); }
  await sleep(400); s = await P.state();
  ok('mouse para baixo mira as pernas', s.mira === 0 && s.mira_pitch < 0, { mira: s.mira, pitch: s.mira_pitch });
  await P.shot(out + '/03_mira_pernas.png');
  await P.mouse('mouseReleased', 480, 432, 'right'); await sleep(300);
  // teclado: K + W uma vez = cabeça e fica lá depois de soltar o W
  await P.down('KeyK'); await sleep(300);
  await P.press('KeyW', 80); await sleep(300);
  s = await P.state();
  ok('K + W mira a cabeca e fica depois de soltar o W', s.mira === 2 && s.alvo_travado, { mira: s.mira });
  await P.press('KeyS', 80); await P.press('KeyS', 80); await sleep(200);
  ok('S desce ate as pernas', (await P.state()).mira === 0, (await P.state()).mira);
  await P.press('KeyW', 80); await P.press('KeyW', 80); await sleep(200);
  // 2 tiros na cabeça (Espaço), sem segurar o W
  for (let i = 0; i < 2; i++) { await P.press('Space', 80); await sleep(700); }
  await sleep(1500); s = await P.state();
  ok('2 tiros na cabeca derrubam o afogado', s.inimigo_estado === 'morto', { estado: s.inimigo_estado, tambor: s.tambor });
  await P.up('KeyK'); await P.cmd('congelar:0'); await sleep(300);
  // girar mirando com A/D solta a trava
  await P.cmd('recomecar'); await sleep(1500); await P.cmd('ajuda:0;titulo:0;tp:0,2,3.14'); await sleep(300);
  await P.down('KeyK'); await sleep(300); const y0 = (await P.state()).yaw;
  await P.down('KeyD'); await sleep(500); await P.up('KeyD'); await sleep(200);
  s = await P.state();
  ok('A/D gira mirando', s.mirando && Math.abs(s.yaw - y0) > 0.4 && Math.hypot(s.x, s.z - 2) < 0.05, { antes: y0, depois: s.yaw });
  await P.shot(out + '/04_mira_sem_alvo.png');
  await P.up('KeyK');
  R.errors = P.errors;
  ok('sem erros no console', P.errors.length === 0, P.errors.slice(0, 5));
} finally {
  writeFileSync(out + '/resultado_mira.json', JSON.stringify(R, null, 2));
  b.close();
}
