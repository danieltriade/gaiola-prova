// Enquadramento das câmeras fixas (rodada 12a): percorre os pontos andáveis de
// cada zona e confere que a protagonista nunca fica a menos de 2,5 m da lente
// (na enfermaria, 2,5 m até o peito) nem com a cabeça fora do quadro.
// Uso: node t_cameras.mjs <url> <pasta_prints>
import { launch, page, sleep } from './cdp.mjs';
import { mkdirSync, writeFileSync } from 'node:fs';
const url = process.argv[2] || 'http://127.0.0.1:8099/';
const out = process.argv[3] || '/tmp/prints';
mkdirSync(out, { recursive: true });
const PONTOS = {"sala1": [[-2.7, 0.3], [-2.7, 1.8], [-2.7, 5.3], [-2.7, 6.8], [-2.7, 7.3], [-2.7, 7.8], [-2.7, 8.3], [-2.7, 9.3], [-2.25, 0.3], [-1.8, 0.3], [-1.8, 9.8], [-1.8, 10.3], [-1.35, 0.3], [-1.35, 9.8], [-1.35, 10.3], [-0.9, 0.3], [-0.9, 0.8], [-0.9, 1.3], [-0.9, 1.8], [-0.9, 2.3], [-0.9, 2.8], [-0.9, 3.3], [-0.9, 3.8], [-0.9, 4.3], [-0.9, 4.8], [-0.9, 5.3], [-0.9, 5.8], [-0.9, 6.3], [-0.9, 6.8], [-0.9, 7.3], [-0.9, 7.8], [-0.9, 8.3], [-0.9, 8.8], [-0.9, 9.3], [-0.9, 9.8], [-0.9, 10.3], [-0.45, 0.3], [-0.45, 0.8], [-0.45, 1.3], [-0.45, 1.8], [-0.45, 2.3], [-0.45, 2.8], [-0.45, 3.3], [-0.45, 3.8], [-0.45, 4.3], [-0.45, 4.8], [-0.45, 5.3], [-0.45, 5.8], [-0.45, 6.3], [-0.45, 6.8], [-0.45, 7.3], [-0.45, 7.8], [-0.45, 8.3], [-0.45, 8.8], [-0.45, 9.3], [-0.45, 9.8], [-0.45, 10.3], [0.0, 0.3], [0.0, 0.8], [0.0, 1.3], [0.0, 1.8], [0.0, 2.3], [0.0, 2.8], [0.0, 3.3], [0.0, 3.8], [0.0, 4.3], [0.0, 4.8], [0.0, 5.3], [0.0, 5.8], [0.0, 6.3], [0.0, 6.8], [0.0, 7.3], [0.0, 7.8], [0.0, 8.3], [0.0, 8.8], [0.0, 9.3], [0.0, 9.8], [0.0, 10.3], [0.45, 0.3], [0.45, 0.8], [0.45, 1.3], [0.45, 1.8], [0.45, 2.3], [0.45, 2.8], [0.45, 3.3], [0.45, 3.8], [0.45, 4.3], [0.45, 4.8], [0.45, 5.3], [0.45, 5.8], [0.45, 6.3], [0.45, 6.8], [0.45, 7.3], [0.45, 7.8], [0.45, 8.3], [0.45, 8.8], [0.45, 9.3], [0.45, 9.8], [0.45, 10.3], [0.9, 0.3], [0.9, 0.8], [0.9, 1.3], [0.9, 1.8], [0.9, 2.3], [0.9, 2.8], [0.9, 3.3], [0.9, 3.8], [0.9, 4.3], [0.9, 4.8], [0.9, 5.3], [0.9, 5.8], [0.9, 6.3], [0.9, 6.8], [0.9, 7.3], [0.9, 7.8], [0.9, 8.3], [0.9, 8.8], [0.9, 9.3], [0.9, 9.8], [0.9, 10.3], [1.35, 0.3], [1.35, 9.8], [1.35, 10.3], [1.8, 0.3], [1.8, 9.8], [2.25, 0.3], [2.25, 9.8]], "sala2": [[-0.3, 11.6], [0.0, 11.6], [0.3, 11.6], [0.6, 11.6], [0.6, 11.9], [0.6, 12.2], [0.6, 12.5], [0.6, 12.8], [0.6, 13.1], [0.6, 13.4], [0.6, 13.7], [0.9, 11.6], [0.9, 11.9], [0.9, 12.2], [0.9, 12.5], [0.9, 12.8], [0.9, 13.1], [0.9, 13.4], [0.9, 13.7], [1.2, 12.2], [1.2, 12.5], [1.2, 12.8], [1.2, 13.1], [1.2, 13.4], [1.5, 12.2], [1.5, 12.5], [1.5, 12.8], [1.5, 13.1], [1.5, 13.4], [1.8, 12.2], [1.8, 12.5], [1.8, 12.8], [1.8, 13.1], [1.8, 13.4], [2.1, 11.6], [2.1, 11.9], [2.1, 12.2], [2.1, 12.5], [2.1, 12.8], [2.1, 13.1], [2.1, 13.4], [2.4, 11.6], [2.4, 11.9], [2.7, 11.6], [2.7, 11.9]]};
const R = { url, checks: {} };
const ok = (k, v, info) => { R.checks[k] = { ok: !!v, info }; console.log((v ? 'OK   ' : 'FALHA') + ' ' + k + (info !== undefined ? ' ' + JSON.stringify(info) : '')); };
const b = await launch();
try {
  const P = await page(b);
  await P.goto(url);
  await P.waitFor('window.gaiolaState && window.gaiolaState.sala', 90000);
  await P.click(480, 360); await sleep(1500);
  await P.cmd('ajuda:0;titulo:0;linha:99;congelar:1'); await sleep(600);
  for (const sala of ['sala1', 'sala2']) {
    if (sala === 'sala2') { await P.cmd('sala:sala2'); await sleep(1500); }
    const ruins = []; let dmin = 99, n = 0; const usadas = new Set();
    for (const [x, z] of PONTOS[sala]) {
      await P.cmd('tp:' + x + ',' + z + ',3.14'); await sleep(450);
      const s = await P.state();
      if (Math.hypot(s.x - x, s.z - z) > 0.15) continue;  // empurrada pela colisão: ponto não andável
      n++; usadas.add(s.cam);
      const d = sala === 'sala1' ? s.cam_dist : s.cam_dist_peito;
      const zona = sala === 'sala1' ? (z < 3.8 ? 0 : z < 7.6 ? 1 : 2) : s.cam;
      dmin = Math.min(dmin, d);
      if (d < 2.5 || !s.cabeca_no_quadro || s.cam !== zona) ruins.push({ x, z, cam: s.cam, d, cabeca: s.cabeca_no_quadro, pes: s.pes_no_quadro });
    }
    ok(sala + ': nenhum ponto andável colado na lente ou com a cabeça fora', ruins.length === 0 && n > 20, { pontos: n, dist_min: dmin, cameras: [...usadas], ruins: ruins.slice(0, 8) });
  }
  ok('sem erros no console', P.errors.length === 0, P.errors.slice(0, 5));
} finally {
  writeFileSync(out + '/resultado_cameras.json', JSON.stringify(R, null, 1));
  await b.close();
}
const falhas = Object.values(R.checks).filter((c) => !c.ok).length;
console.log(falhas ? falhas + ' FALHA(S)' : 'TUDO OK');
process.exit(falhas ? 1 : 0);
