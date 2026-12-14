// Rodada 12c: o afogado de pé não chega a menos de 2,5 m (no chão) da lente ativa.
// Persegue a enfermeira em cada zona do convés, inclusive com cortes de câmera no meio,
// e registra a menor distância medida no jogo a cada quadro (afogado_lente_min).
// Uso: node t_lente.mjs <url> <pasta_prints>
import { launch, page, sleep } from './cdp.mjs';
import { mkdirSync, writeFileSync } from 'node:fs';
const url = process.argv[2] || 'http://127.0.0.1:8099/';
const out = process.argv[3] || '/tmp/prints';
mkdirSync(out, { recursive: true });
const R = { url, checks: {}, amostras: [] };
const ok = (k, v, info) => { R.checks[k] = { ok: !!v, info }; console.log((v ? 'OK   ' : 'FALHA') + ' ' + k + (info !== undefined ? ' ' + JSON.stringify(info) : '')); };
const b = await launch();
try {
  const P = await page(b);
  await P.goto(url);
  await P.waitFor('window.gaiolaState && window.gaiolaState.sala', 90000);
  await P.click(480, 360); await sleep(1500);
  await P.cmd('ajuda:0;titulo:0;vida:999;tp:1.0,7.3,-1.57'); await sleep(400);
  await P.press('KeyE'); await sleep(500); await P.press('KeyE'); await sleep(3200);
  // a enfermeira para em pontos de cada zona; o afogado vem atrás (sem teleportar o afogado)
  // solta-se do agarrão apertando E só enquanto agarrada (E solto perto da porta ou de um exame abriria outra coisa)
  const soltar = async (s) => {
    for (let k = 0; k < 20 && s.agarrada; k++) { await P.press('KeyE', 40); await sleep(60); s = await P.state(); }
    if (s.texto) { await P.press('KeyE'); await sleep(200); }
  };
  // ela corre pelo corredor (passos de 0,35 m a cada 0,1 s = 3,5 m/s, a velocidade de correr),
  // sem saltar de uma ponta à outra; ao soltar-se do agarrão, segue para o próximo ponto
  const rota = [[0.3, 1.6], [0.3, 9.6], [-0.6, 5.5], [0.6, 0.6], [0.6, 9.7], [0.0, 2.5], [-0.3, 9.5], [0.3, 6.0], [0.0, 1.0]];
  let px = 1.0, pz = 7.3;
  for (const [x, z] of rota) {
    const n = Math.max(1, Math.ceil(Math.hypot(x - px, z - pz) / 0.35));
    for (let i = 1; i <= n; i++) {
      const s0 = await P.state();
      await soltar(s0);
      await P.cmd('vida:999;tp:' + (px + (x - px) * i / n).toFixed(2) + ',' + (pz + (z - pz) * i / n).toFixed(2) + ',0'); await sleep(100);
    }
    px = x; pz = z;
    for (let i = 0; i < 16; i++) {
      await sleep(400);
      const s = await P.state();
      await soltar(s);
      R.amostras.push({ cam: s.cam, x: s.inimigo_x, z: s.inimigo_z, estado: s.inimigo_estado, lente: s.inimigo_dist_lente });
    }
  }
  const s = await P.state();
  const vis = R.amostras.filter((a) => a.estado !== 'morto').length;
  ok('afogado de pé nunca se aproxima a menos de 2,5 m da lente ativa', s.afogado_lente_min >= 2.5, { menor_m: s.afogado_lente_min, amostras: vis });
  // no 1,5 s depois de um corte ele pode já estar dentro do disco da câmera nova e só anda para fora
  ok('logo depois de um corte: nunca colado na lente (2,0 m ou mais)', s.afogado_lente_min_corte >= 2.0, { menor_m: s.afogado_lente_min_corte });
  ok('afogado continua perseguindo (não fica preso no disco)', new Set(R.amostras.map((a) => a.cam)).size === 3 && R.amostras.some((a) => a.estado === 'segurando' || a.estado === 'atacar'), { cameras: [...new Set(R.amostras.map((a) => a.cam))] });
  ok('sem erros no console', P.errors.length === 0, P.errors.slice(0, 5));
} finally {
  writeFileSync(out + '/resultado_lente.json', JSON.stringify(R, null, 1));
  await b.close();
}
const falhas = Object.values(R.checks).filter((c) => !c.ok).length;
console.log(falhas ? falhas + ' FALHA(S)' : 'TUDO OK');
process.exit(falhas ? 1 : 0);
