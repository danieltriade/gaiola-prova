// Mira no esquema clássico (DEC-013 itens 15 e 16): segurar para mirar (para e vira para
// o afogado), W/S só enquanto seguradas, A/D gira devagar, mouse não mexe, sem marcador,
// mãos firmes. Dano: cabeça perto 2 tiros, corpo 4, pernas 4.
// Uso: node t_mira.mjs <url> <pasta_prints>
import { launch, page, sleep } from './cdp.mjs';
import { mkdirSync, writeFileSync } from 'node:fs';
const url = process.argv[2] || 'http://127.0.0.1:8099/';
const out = process.argv[3] || '/tmp/mira';
mkdirSync(out, { recursive: true });
const R = { url, checks: {} };
const ok = (k, v, info) => { R.checks[k] = { ok: !!v, info }; console.log((v ? 'OK   ' : 'FALHA') + ' ' + k + (info !== undefined ? ' ' + JSON.stringify(info) : '')); };
const b = await launch();
// mãos: maior deslocamento da mão direita (m) em n amostras
async function jitter(P, n = 12, ms = 120) {
  const pts = [];
  for (let i = 0; i < n; i++) { pts.push((await P.state()).mao); await sleep(ms); }
  let m = 0;
  for (const p of pts) for (const q of pts) m = Math.max(m, Math.hypot(p[0] - q[0], p[1] - q[1], p[2] - q[2]));
  return m;
}
async function prepara(P, ex, ez) {
  await P.cmd('recomecar'); await sleep(1500);
  await P.cmd('ajuda:0;titulo:0;tp:1.0,7.3,-1.57'); await sleep(400);
  await P.press('KeyE'); await sleep(500); await P.press('KeyE'); await sleep(3200);
  // enfermeira de costas para o afogado, meio de lado
  await P.cmd(`congelar:1;vida:100;tp:0.5,9.8,0.6;inimigo:${ex},${ez},0`); await sleep(800);
}
async function atira(P, n) {
  for (let i = 0; i < n; i++) { await P.press('Space', 80); await sleep(700); }
  await sleep(1200);
  return P.state();
}
try {
  const P = await page(b);
  await P.goto(url);
  await P.waitFor('window.gaiolaState && window.gaiolaState.sala', 90000);
  await P.click(480, 360); await sleep(1500);
  await prepara(P, 0.2, 7.6);
  const x0 = (await P.state()).x;
  // segurar o botão direito: para, saca e vira para o afogado
  await P.mouse('mousePressed', 480, 360, 'right'); await sleep(700);
  let s = await P.state();
  ok('botao direito: vira para o afogado, mira no meio', s.mirando && s.alvo_travado && Math.abs(s.yaw - Math.atan2(0.3, 2.2)) < 0.2 && s.mira === 1, { yaw: s.yaw, mira: s.mira });
  // mouse não mexe a mira
  for (let i = 0; i < 10; i++) { await P.mouse('mouseMoved', 480 + 20 * i, 360 - 20 * i, 'right'); await sleep(30); }
  await sleep(300); s = await P.state();
  ok('mouse nao mexe a mira nem gira', s.mira === 1 && Math.abs(s.yaw - Math.atan2(0.3, 2.2)) < 0.2, { mira: s.mira, yaw: s.yaw });
  await P.mouse('mouseReleased', 680, 160, 'right'); await sleep(300);
  // K + W segurado = alto; soltou = meio; não anda
  await P.down('KeyK'); await sleep(600);
  await P.down('KeyW'); await sleep(500);
  s = await P.state();
  ok('W segurado mira alto e nao anda', s.mira === 2 && s.parte === 'cabeça' && Math.abs(s.x - x0) < 0.02, { mira: s.mira, parte: s.parte, x: s.x });
  const jAlto = await jitter(P);
  ok('maos firmes na mira alta (< 3 mm)', jAlto < 0.003, { metros: jAlto });
  await P.shot(out + '/01_mira_alta.png');
  await P.up('KeyW'); await sleep(400);
  s = await P.state();
  ok('soltou o W: volta ao meio', s.mira === 1, s.mira);
  const jMeio = await jitter(P);
  ok('maos firmes no meio (< 3 mm)', jMeio < 0.003, { metros: jMeio, anim: (await P.state()).enfermeira_anim });
  await P.down('KeyS'); await sleep(500);
  s = await P.state();
  ok('S segurado mira baixo', s.mira === 0 && s.parte === 'pernas', s.mira);
  const jBaixo = await jitter(P);
  ok('maos firmes na mira baixa (< 3 mm)', jBaixo < 0.003, { metros: jBaixo });
  await P.shot(out + '/02_mira_baixa.png');
  // 4 tiros nas pernas derrubam
  s = await atira(P, 4);
  ok('4 tiros nas pernas derrubam o afogado', s.inimigo_estado === 'morto', { estado: s.inimigo_estado, tambor: s.tambor });
  await P.up('KeyS'); await P.up('KeyK'); await P.cmd('congelar:0'); await sleep(300);
  // cabeça de perto: 2 tiros
  await prepara(P, 0.2, 7.6);
  await P.down('KeyK'); await sleep(600); await P.down('KeyW'); await sleep(300);
  s = await atira(P, 2);
  ok('2 tiros na cabeca de perto derrubam', s.inimigo_estado === 'morto', { estado: s.inimigo_estado, tambor: s.tambor });
  await P.up('KeyW'); await P.up('KeyK'); await P.cmd('congelar:0'); await sleep(300);
  // mira alta de longe pega o corpo: 2 tiros não derrubam
  await prepara(P, 0.2, 5.4);
  await P.down('KeyK'); await sleep(600); await P.down('KeyW'); await sleep(300);
  s = await atira(P, 2);
  ok('mira alta de longe acerta o corpo (2 tiros nao derrubam)', s.inimigo_estado !== 'morto' && s.inimigo_hp === 2, { estado: s.inimigo_estado, hp: s.inimigo_hp });
  s = await atira(P, 2);
  ok('corpo: 4 tiros derrubam', s.inimigo_estado === 'morto', { estado: s.inimigo_estado, tambor: s.tambor });
  await P.up('KeyW'); await P.up('KeyK'); await P.cmd('congelar:0'); await sleep(300);
  // A/D gira devagar no lugar; soltou a mira, anda de novo
  await P.cmd('recomecar'); await sleep(1500); await P.cmd('ajuda:0;titulo:0;tp:0,2,3.14'); await sleep(300);
  await P.down('KeyK'); await sleep(400); const y0 = (await P.state()).yaw;
  await P.down('KeyD'); await sleep(500); await P.up('KeyD'); await sleep(200);
  s = await P.state();
  const dy = Math.abs(s.yaw - y0);
  ok('A/D gira devagar mirando, sem sair do lugar', s.mirando && dy > 0.4 && dy < 1.2 && Math.hypot(s.x, s.z - 2) < 0.05, { antes: y0, depois: s.yaw });
  await P.up('KeyK'); await sleep(300);
  await P.down('KeyW'); await sleep(600); await P.up('KeyW'); await sleep(200);
  s = await P.state();
  ok('soltou a mira: volta a andar', !s.mirando && Math.hypot(s.x, s.z - 2) > 0.3, { x: s.x, z: s.z });
  R.errors = P.errors;
  ok('sem erros no console', P.errors.length === 0, P.errors.slice(0, 5));
} finally {
  writeFileSync(out + '/resultado_mira.json', JSON.stringify(R, null, 2));
  b.close();
}
