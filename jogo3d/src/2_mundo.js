// ------------------------------------------------------------------ mapa real: relevo, chao, pontes, objetos
let M = null; const mundo = new THREE.Group(); cena.add(mundo);
let matCh, matPr, matAgua, matMarca; const blocosCh = []; let T3 = null; // T3 = triangulos do chao para saber a altura exata
//  materiais do mapa: 0 asfalto 1 paralelos 2 estacionamento 3 passeio 4 caminho 5 relva 6 mato 7 praca 8 campo 9 agua 10 betao 11 escadas 12 lancil 13 separador 14 ciclovia 15 edificio
const CAMADA = [0, 1, 0, 2, 5, 3, 4, 2, 0, 0, 6, 9, 9, 3, 0], TINTA = [[.62, .62, .65], [.78, .77, .76], [.74, .73, .74], [.66, .64, .60], [.90, .93, .84], [.92, .95, .80], [1.0, .97, .74], [.66, .64, .60], [.62, .33, .24], [.1, .2, .2], [.98, .95, .9], [.66, .64, .60], [.62, .60, .57], [.92, .95, .80], [.78, .34, .26]], DESN = [0, 0, 0, .14, .10, .09, .07, .14, .09, -.6, .09, .10, .14, .16, .12, 0];
function relevo(x, z) { // spline cubica: relevo suave, sem "degraus" da grelha
    const t = M.ter; let u = clamp((x - t.x0) / t.s, 1, t.nx - 2.001), v = clamp((z - t.z0) / t.s, 1, t.nz - 2.001); const i = u | 0, j = v | 0; u -= i; v -= j;
    const b = q => { const q2 = q * q, q3 = q2 * q; return [(1 - 3 * q + 3 * q2 - q3) / 6, (4 - 6 * q2 + 3 * q3) / 6, (1 + 3 * q + 3 * q2 - 3 * q3) / 6, q3 / 6]; }, A = b(u), B = b(v); let s = 0;
    for (let a = 0; a < 4; a++) { const l = clamp(j + a - 1, 0, t.nz - 1) * t.nx; let r = 0; for (let c = 0; c < 4; c++) r += A[c] * t.h[l + clamp(i + c - 1, 0, t.nx - 1)]; s += B[a] * r; } return s;
}
function mat(x, z) { const r = M.ras, i = ((x - M.lim[0]) / r.s) | 0, j = ((z - M.lim[1]) / r.s) | 0; return i < 0 || j < 0 || i >= r.nx || j >= r.nz ? 5 : r.d[j * r.nx + i]; }
/** altura exata da malha do chao (o que se ve), senao relevo + desnivel */
function altura(x, z) {
    const c = T3 && T3.cel.get(((x - M.lim[0]) / 4 | 0) + ((z - M.lim[1]) / 4 | 0) * 4096);
    if (c) for (let q = 0; q < c.length; q++) {
        const i = c[q] * 9, d = T3.d, ax = d[i], az = d[i + 2], bx = d[i + 3] - ax, bz = d[i + 5] - az, cx = d[i + 6] - ax, cz = d[i + 8] - az, px = x - ax, pz = z - az, k = bx * cz - bz * cx, u = (px * cz - pz * cx) / k, v = (bx * pz - bz * px) / k;
        if (u >= -.002 && v >= -.002 && u + v <= 1.004) return d[i + 1] + u * (d[i + 4] - d[i + 1]) + v * (d[i + 7] - d[i + 1]);
    }
    const m = mat(x, z); return (m === 9 && M.baixa ? .15 : relevo(x, z)) + DESN[m];
}
/** chao para rodas/pes: escolhe o tabuleiro de ponte se quem pergunta ja vai a essa altura */
function piso(x, z, y) { const h = altura(x, z); let best = h; for (const d of tabuleiros) { const t = d.em(x, z); if (t !== null && t < y + 1.2 && t > best) best = t; } return best; }
const tabuleiros = [];
class Tabuleiro {
    constructor(p, w) { this.p = p; this.w = w; const x = p.map(q => q[0]), z = p.map(q => q[2]); this.b = [Math.min(...x) - w, Math.max(...x) + w, Math.min(...z) - w, Math.max(...z) + w]; }
    em(x, z) { const b = this.b; if (x < b[0] || x > b[1] || z < b[2] || z > b[3]) return null; const p = this.p; for (let i = 0; i + 1 < p.length; i++) { const a = p[i], c = p[i + 1], dx = c[0] - a[0], dz = c[2] - a[2], l2 = dx * dx + dz * dz, t = ((x - a[0]) * dx + (z - a[2]) * dz) / l2; if (t < -.02 || t > 1.02) continue; const d = Math.abs((x - a[0]) * dz - (z - a[2]) * dx) / Math.sqrt(l2); if (d < this.w / 2) return lerp(a[1], c[1], clamp(t, 0, 1)); } return null; }
}
function lerMapa(n) {
    M = JSON.parse(fflate.strFromU8(fflate.unzlibSync(b64bin(MAPAS[n])))); const t = M.ter, q = i16(t.d); t.h = new Float32Array(t.nx * t.nz); for (let j = 0; j < t.nz; j++) { let s = 0; for (let i = 0; i < t.nx; i++) { s += q[j * t.nx + i]; t.h[j * t.nx + i] = s / 100; } } M.ras.d = inf(M.ras.d);
    U.lim.value.set(M.lim[0], M.lim[1], M.lim[2] - M.lim[0], M.lim[3] - M.lim[1]);
}
const espera = () => new Promise(r => setTimeout(r, 0));
/** sombra de contacto junto aos predios (R), sombra do sol calculada (G) e berma empoeirada (B) para o mapa todo */
function mapaLuz() {
    const r = M.ras, W = r.nx >> 1, H = r.nz >> 1, N = W * H, a = new Float32Array(N), b = new Float32Array(N), alt = new Float32Array(N), g = new Uint8Array(N * 4), h2 = new Float32Array(N);
    for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) { const m = r.d[j * 2 * r.nx + i * 2]; a[j * W + i] = m === 15 ? 1 : 0; b[j * W + i] = m > 2 ? 1 : 0; }
    const borra = (s, d, n) => { const t = new Float32Array(N); for (let j = 0; j < H; j++) { let q = 0; for (let i = -n; i < W; i++) { if (i + n < W) q += s[j * W + i + n]; if (i - n - 1 >= 0) q -= s[j * W + i - n - 1]; if (i >= 0) t[j * W + i] = q / (2 * n + 1); } } for (let i = 0; i < W; i++) { let q = 0; for (let j = -n; j < H; j++) { if (j + n < H) q += t[(j + n) * W + i]; if (j - n - 1 >= 0) q -= t[(j - n - 1) * W + i]; if (j >= 0) d[j * W + i] = q / (2 * n + 1); } } };
    const A1 = new Float32Array(N), A2 = new Float32Array(N); borra(a, A1, 1); borra(A1, A1, 1); borra(a, A2, 4); borra(A2, A2, 3); borra(b, b, 1);
    for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) h2[j * W + i] = 0;
    // alturas dos predios num canvas
    const c = document.createElement('canvas'); c.width = W; c.height = H; const x = c.getContext('2d', { willReadFrequently: true }); x.fillStyle = '#000'; x.fillRect(0, 0, W, H);
    for (const e of M.ed) { const v = Math.min(255, Math.round((e.h + (e.i ? 1.5 : .6)) * 3)); x.fillStyle = `rgb(${v},${v},${v})`; x.beginPath(); for (const p of e.p) for (let k = 0; k < p.length; k += 2) x[k ? 'lineTo' : 'moveTo'](p[k] / 100 - M.lim[0], p[k + 1] / 100 - M.lim[1]); x.fill('evenodd'); }
    const im = x.getImageData(0, 0, W, H).data, t = M.ter, solo = (i, j) => { const u = clamp((i + M.lim[0] - t.x0) / t.s, 0, t.nx - 1) | 0, v = clamp((j + M.lim[1] - t.z0) / t.s, 0, t.nz - 1) | 0; return t.h[v * t.nx + u]; };
    for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) { const k = j * W + i; h2[k] = solo(i, j); alt[k] = h2[k] + im[k * 4] / 3; }
    const L = Math.hypot(SOL.x, SOL.z), dx = SOL.x / L, dz = SOL.z / L, tg = SOL.y / L;
    for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) { const k = j * W + i; let lz = 1; if (!a[k]) { const h0 = h2[k] + .3; for (let s = 1; s < 62; s += s < 12 ? 1 : 2) { const u = i + dx * s | 0, v = j + dz * s | 0; if (u < 0 || v < 0 || u >= W || v >= H) break; if (alt[v * W + u] > h0 + s * tg) { lz = 0; break; } } } A1[k] = Math.max(A1[k] * .9, A2[k] * 1.15); g[k * 4 + 1] = lz * 255; g[k * 4] = 255 * (1 - clamp(A1[k], 0, .8)); g[k * 4 + 2] = 255 * clamp(b[k] * 2.2, 0, 1); g[k * 4 + 3] = 255; }
    texAO && texAO.dispose(); texAO = new THREE.DataTexture(g, W, H, THREE.RGBAFormat); texAO.minFilter = texAO.magFilter = THREE.LinearFilter; texAO.needsUpdate = true; U.tAO.value = texAO;
}
async function fazChao(prog) {
    const tris = []; let n = 0; matCh = matCh || matMundo(true); T3 = null; const lz = M.lim, nor = (x, z) => { const e = 1.5, a = relevo(x - e, z) - relevo(x + e, z), b = relevo(x, z - e) - relevo(x, z + e), l = Math.hypot(a, 2 * e, b); return [a / l, 2 * e / l, b / l]; };
    for (const [ci, c] of M.ch.entries()) {
        const p = [], nn = [], co = [], k = [], idx = [], ag = [], agi = [];
        for (const m in c.g) {
            const v = i16(c.g[m][0]), t = u16(c.g[m][1]), b = p.length / 3, ti = TINTA[m], agua = +m === 9, hs = [];
            if (agua) { const b2 = ag.length / 3; for (let i = 0; i < v.length; i += 2) { const x = c.x + v[i] / 100, z = c.z + v[i + 1] / 100; ag.push(x, M.baixa && z > 250 ? .15 : relevo(x, z) - .02, z); } for (const q of t) agi.push(b2 + q); for (let i = 0; i < t.length; i += 3) tris.push(ag, b2 + t[i], b2 + t[i + 1], b2 + t[i + 2]); n += t.length / 3; continue; }
            for (let i = 0; i < v.length; i += 2) { const x = c.x + v[i] / 100, z = c.z + v[i + 1] / 100; p.push(x, relevo(x, z) + DESN[m], z); nn.push(...nor(x, z)); co.push(ti[0], ti[1], ti[2]); k.push(CAMADA[m]); }
            for (const q of t) idx.push(b + q); for (let i = 0; i < t.length; i += 3) tris.push(p, b + t[i], b + t[i + 1], b + t[i + 2]); n += t.length / 3;
        }
        if (c.k) { // faces verticais dos lancis
            const w = i16(c.k), pd = [.70, .68, .64];
            for (let i = 0; i < w.length; i += 7) {
                const x0 = c.x + w[i] / 100, z0 = c.z + w[i + 1] / 100, x1 = c.x + w[i + 2] / 100, z1 = c.z + w[i + 3] / 100, h1 = w[i + 4] / 100, h0 = w[i + 5] / 100 - .12, a = relevo(x0, z0), b = relevo(x1, z1), l = Math.hypot(x1 - x0, z1 - z0); if (l < .01) continue; const nx = (z1 - z0) / l, nz = -(x1 - x0) / l, q = p.length / 3;
                p.push(x0, a + h0, z0, x1, b + h0, z1, x1, b + h1, z1, x0, a + h1, z0); for (let j = 0; j < 4; j++) { nn.push(nx, 0, nz); const e = j < 2 ? .55 : 1; co.push(pd[0] * e, pd[1] * e, pd[2] * e); k.push(9); } idx.push(q, q + 1, q + 2, q, q + 2, q + 3);
            }
        }
        const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(p), 3)); g.setAttribute('normal', new THREE.BufferAttribute(new Int8Array(nn.map(v => Math.round(v * 127))), 3, true)); const cc = new Uint8Array(co.map(v => clamp(v, 0, 1) * 255)); g.setAttribute('color', new THREE.BufferAttribute(cc, 3, true)); g.setAttribute('cam', new THREE.BufferAttribute(new Uint8Array(k), 1)); g.setIndex(p.length / 3 > 65535 ? new THREE.BufferAttribute(new Uint32Array(idx), 1) : new THREE.BufferAttribute(new Uint16Array(idx), 1)); g.computeBoundingSphere();
        const me = new THREE.Mesh(g, matCh); me.receiveShadow = true; me.matrixAutoUpdate = false; me.userData.c = [c.x + 50, c.z + 50]; mundo.add(me); blocosCh.push(me);
        if (ag.length) { const w = new THREE.BufferGeometry(); w.setAttribute('position', new THREE.BufferAttribute(new Float32Array(ag), 3)); const nv = new Float32Array(ag.length); for (let i = 1; i < nv.length; i += 3) nv[i] = 1; w.setAttribute('normal', new THREE.BufferAttribute(nv, 3)); w.setIndex(agi); const wm = new THREE.Mesh(w, matAgua); wm.matrixAutoUpdate = false; mundo.add(wm); }
        if (ci % 30 === 0) { prog(ci / M.ch.length); await espera(); }
    }
    // indice dos triangulos
    const d = new Float32Array(n * 9), cel = new Map(); for (let q = 0, i = 0; q < tris.length; q += 4, i++) { const s = tris[q]; let x0 = 1e9, x1 = -1e9, z0 = 1e9, z1 = -1e9; for (let v = 0; v < 3; v++) { const j = tris[q + 1 + v] * 3, x = s[j], z = s[j + 2]; d[i * 9 + v * 3] = x; d[i * 9 + v * 3 + 1] = s[j + 1]; d[i * 9 + v * 3 + 2] = z; x0 = Math.min(x0, x); x1 = Math.max(x1, x); z0 = Math.min(z0, z); z1 = Math.max(z1, z); } for (let a = (x0 - lz[0]) / 4 | 0; a <= (x1 - lz[0]) / 4; a++) for (let b = (z0 - lz[1]) / 4 | 0; b <= (z1 - lz[1]) / 4; b++) { const k = a + b * 4096, l = cel.get(k); l ? l.push(i) : cel.set(k, [i]); } } T3 = { d, cel };
}
/** fita sobre o chao com a altura exata da malha */
function marcas() {
    const q = u16(M.marcas), por = new Map(); for (let i = 0; i < q.length; i += 8) { const x = q[i] / 25 + M.lim[0], z = q[i + 1] / 25 + M.lim[1], k = (x / 200 | 0) + ',' + (z / 200 | 0); (por.get(k) || por.set(k, []).get(k)).push(i); }
    matMarca = matMarca || new THREE.MeshStandardMaterial({ color: 0xcfcdc4, roughness: .7, polygonOffset: true, polygonOffsetFactor: -3, polygonOffsetUnits: -6, envMapIntensity: .5, map: texTela(128, 128, (g, w) => { g.fillStyle = '#fff'; g.fillRect(0, 0, w, w); const r = semente(3); for (let i = 0; i < 900; i++) { const v = 120 + r() * 100 | 0; g.fillStyle = `rgba(${v},${v},${v},${.12 + r() * .3})`; g.fillRect(r() * w, r() * w, 1 + r() * 5, 1 + r() * 3); } }) }); matMarca.map.wrapS = matMarca.map.wrapT = THREE.RepeatWrapping;
    for (const L of por.values()) {
        const p = [], n = [], u = [], ix = []; for (const i of L) { const b = p.length / 3; for (let v = 0; v < 4; v++) { const x = q[i + v * 2] / 25 + M.lim[0], z = q[i + v * 2 + 1] / 25 + M.lim[1]; p.push(x, altura(x, z) + .012, z); n.push(0, 1, 0); u.push(x * .7, z * .7); }
            const s = (q[i + 2] - q[i]) * (q[i + 5] - q[i + 1]) - (q[i + 3] - q[i + 1]) * (q[i + 4] - q[i]); s < 0 ? ix.push(b, b + 1, b + 2, b, b + 2, b + 3) : ix.push(b, b + 2, b + 1, b, b + 3, b + 2); }
        const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(n, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(u, 2)); g.setIndex(ix); const m = new THREE.Mesh(g, matMarca); m.receiveShadow = true; m.matrixAutoUpdate = false; m.userData.c = [p[0], p[2]]; mundo.add(m); blocosCh.push(m);
    }
}
function fazPontes() {
    // alturas dos nos das pontes: interpola entre as pontas (Laplace no subgrafo)
    const br = M.ruas.filter(w => w.br), h = new Map(), fixo = new Set(), viz = new Map(); const nob = new Set(); for (const w of M.ruas) if (!w.br && !w.tn) w.n.forEach(n => nob.add(n));
    for (const w of br) for (let i = 0; i < w.n.length; i++) { const n = w.n[i], [x, z] = M.no[n]; if (!h.has(n)) h.set(n, relevo(x, z)); if ((i === 0 || i === w.n.length - 1) && nob.has(n)) fixo.add(n); if (i) { const a = w.n[i - 1], [x2, z2] = M.no[a], d = 1 / Math.max(.5, Math.hypot(x - x2, z - z2)); (viz.get(n) || viz.set(n, []).get(n)).push([a, d]); (viz.get(a) || viz.set(a, []).get(a)).push([n, d]); } }
    for (const n of h.keys()) if (viz.get(n).length === 1) fixo.add(n);
    for (let it = 0; it < 400; it++) for (const [n] of h) if (!fixo.has(n)) { let s = 0, w = 0; for (const [a, d] of viz.get(n)) { s += h.get(a) * d; w += d; } h.set(n, s / w); }
    M.hNo = h; const g = new Malha(), cz = [.80, .78, .74];
    const ponte = (P, w, guarda) => {
        tabuleiros.push(new Tabuleiro(P, w)); let u = 0;
        const L = P.map((p, i) => { const a = P[Math.max(0, i - 1)], b = P[Math.min(P.length - 1, i + 1)], l = Math.hypot(b[0] - a[0], b[2] - a[2]) || 1; return [(b[2] - a[2]) / l, -(b[0] - a[0]) / l]; });
        for (let i = 0; i + 1 < P.length; i++) {
            const a = P[i], b = P[i + 1], n = L[i], m = L[i + 1], l = Math.hypot(b[0] - a[0], b[2] - a[2]), Pt = (p, q, s, y) => [p[0] - q[0] * s, p[1] + y, p[2] - q[1] * s], h = w / 2;
            g.q(Pt(a, n, h, 0), Pt(a, n, -h, 0), Pt(b, m, -h, 0), Pt(b, m, h, 0), TINTA[0], guarda > 1 ? 5 : 0, -h, u, h, u + l);
            for (const s of [1, -1]) { const e = h * s, f = (h + .35) * s, G = (y0, y1, o) => { const A = Pt(a, n, o, y0), B = Pt(b, m, o, y0), C = Pt(b, m, o, y1), D = Pt(a, n, o, y1); s > 0 ? g.q(A, B, C, D, cz, 6, u, 0) : g.q(B, A, D, C, cz, 6, u, 0); g.q(...(s > 0 ? [B, A, D, C] : [A, B, C, D]), cz, 6, u, 0); }; G(-.9, .85, f); G(0, .85, e); s > 0 ? g.q(Pt(a, n, f, .85), Pt(a, n, e, .85), Pt(b, m, e, .85), Pt(b, m, f, .85), cz, 6) : g.q(Pt(a, n, e, .85), Pt(a, n, f, .85), Pt(b, m, f, .85), Pt(b, m, e, .85), cz, 6); }
            g.q(Pt(a, n, -h, -.9), Pt(a, n, h, -.9), Pt(b, m, h, -.9), Pt(b, m, -h, -.9), [.5, .49, .47], 6); u += l;
        }
        // pilares
        for (let i = 1; i + 1 < P.length; i++) { const p = P[i], y = relevo(p[0], p[2]), k = mat(p[0], p[2]); if (p[1] - y > 3 && k > 2) g.tubo(p[0], y, p[2], p[1] - .8, .55, .55, cz, 6, 12); }
    };
    const denso = (P) => { const o = []; for (let i = 0; i + 1 < P.length; i++) { const a = P[i], b = P[i + 1], k = Math.max(1, Math.ceil(Math.hypot(b[0] - a[0], b[2] - a[2]) / 6)); for (let j = 0; j < k; j++) o.push([lerp(a[0], b[0], j / k), lerp(a[1], b[1], j / k), lerp(a[2], b[2], j / k)]); } o.push(P[P.length - 1]); return o; };
    for (const w of br) ponte(denso(w.n.map(n => [M.no[n][0], h.get(n) + .02, M.no[n][1]])), w.w + .6, 1);
    for (const [w, q] of M.passadicos) { const P = []; for (let i = 0; i < q.length; i += 2) P.push([q[i], 0, q[i + 1]]); const a = P[0], b = P[P.length - 1], y0 = altura(a[0], a[2]), y1 = altura(b[0], b[2]); let L = 0; const s = P.map((p, i) => L += i ? Math.hypot(p[0] - P[i - 1][0], p[2] - P[i - 1][2]) : 0); let need = 0; P.forEach((p, i) => { p[1] = lerp(y0, y1, s[i] / L); }); const D = denso(P); D.forEach(p => { if (mat(p[0], p[2]) <= 1) need = Math.max(need, altura(p[0], p[2]) + 4.9 - p[1]); }); D.forEach((p, i) => p[1] += .03 + need * suave(0, .22, i / D.length) * suave(0, .22, 1 - i / D.length)); ponte(D, w + .3, 2); }
    if (g.nv) mundo.add(g.mesh(matPr));
}
function fazMuros() {
    const g = new Malha(), gr = new Malha(), se = new Malha(), CO = { 1: [.86, .82, .74], 2: [.74, .68, .58], 3: [.34, .5, .24] };
    for (const [k, h, q] of M.muros) for (let i = 0; i + 3 < q.length; i += 2) {
        const L = Math.hypot(q[i + 2] - q[i], q[i + 3] - q[i + 1]), n = Math.max(1, Math.ceil(L / 5)), e = { 1: .13, 2: .6, 3: .35 }[k] || 0, dx = (q[i + 3] - q[i + 1]) / L * e, dz = -(q[i + 2] - q[i]) / L * e;
        for (let j = 0; j < n; j++) { const P = t => [lerp(q[i], q[i + 2], t), lerp(q[i + 1], q[i + 3], t)], a = P(j / n), b = P((j + 1) / n), ya = altura(...a), yb = altura(...b), u = L * j / n;
            if (e) { const c = CO[k], ly = k === 3 ? 3 : k === 2 ? 9 : 7, A = (p, s, y) => [p[0] - dx * s, y, p[1] - dz * s]; g.q(A(a, 1, ya - .4), A(b, 1, yb - .4), A(b, 1, yb + h), A(a, 1, ya + h), c, ly, u, 0, null, null, .7); g.q(A(b, -1, yb - .4), A(a, -1, ya - .4), A(a, -1, ya + h), A(b, -1, yb + h), c, ly, u, 0, null, null, .7); g.q(A(a, 1, ya + h), A(b, 1, yb + h), A(b, -1, yb + h), A(a, -1, ya + h), c, k === 3 ? 3 : 9, u, 0); if (k !== 3) colLinha(a[0], a[1], b[0], b[1]); }
            else if (k === 4) { se.q([a[0], ya + .45, a[1]], [b[0], yb + .45, b[1]], [b[0], yb + .75, b[1]], [a[0], ya + .75, a[1]], [.72, .74, .76], 12, u, 0); se.caixa(a[0], ya, a[1], .08, .7, .08, 0, [.6, .6, .62], 12); colLinha(a[0], a[1], b[0], b[1]); }
            else { gr.q([a[0], ya, a[1]], [b[0], yb, b[1]], [b[0], yb + h, b[1]], [a[0], ya + h, a[1]], [.2, .24, .2], 0, u, 0, u + L / n, h); se.caixa(a[0], ya, a[1], .06, h + .05, .06, 0, [.22, .26, .22], 15, 31); colLinha(a[0], a[1], b[0], b[1]); }
        }
    }
    // escadas
    for (const [w, q] of M.escadas) for (let i = 0; i + 3 < q.length; i += 2) { const L = Math.hypot(q[i + 2] - q[i], q[i + 3] - q[i + 1]), y0 = altura(q[i], q[i + 1]), y1 = altura(q[i + 2], q[i + 3]), n = clamp(Math.round(Math.abs(y1 - y0) / .16), 1, 60), an = Math.atan2(q[i + 2] - q[i], q[i + 3] - q[i + 1]); for (let j = 0; j < n; j++) { const t = (j + .5) / n, x = lerp(q[i], q[i + 2], t), z = lerp(q[i + 1], q[i + 3], t); if (mat(x, z) <= 2 || mat(x, z) === 12) continue; const y = Math.max(lerp(y0, y1, (j + (y1 > y0 ? 1 : 0)) / n), altura(x, z) + .02); g.caixa(x, y - .5, z, w, .5, L / n + .02, an, [.86, .83, .77], 9, 31); } }
    if (g.nv) mundo.add(g.mesh(matPr)); if (se.nv) { const m = se.mesh(matMundo(false, { side: THREE.DoubleSide })); mundo.add(m); } if (gr.nv) { const m = gr.mesh(matGrade()); m.castShadow = false; mundo.add(m); }
}
let _mg; function matGrade() { if (_mg) return _mg; const t = texTela(64, 64, (g, w) => { g.clearRect(0, 0, w, w); g.fillStyle = '#fff'; for (let i = 0; i < 4; i++) g.fillRect(i * 16 + 6, 0, 4, w); g.fillRect(0, 2, w, 4); g.fillRect(0, 56, w, 4); }); t.wrapS = t.wrapT = THREE.RepeatWrapping; _mg = new THREE.MeshStandardMaterial({ vertexColors: true, map: t, alphaTest: .25, alphaToCoverage: true, side: THREE.DoubleSide, roughness: .6 }); t.anisotropy = 8; _mg.onBeforeCompile = s => { s.vertexShader = s.vertexShader.replace('#include <uv_pars_vertex>', 'attribute vec2 uvm; varying vec2 vUv; uniform mat3 uvTransform;').replace('#include <uv_vertex>', 'vUv = uvm * vec2(2.1, 1.);'); }; return _mg; }
// colisoes com linhas (muros, vedacoes) e postes, em celulas de 8 m
const colL = new Map(), colP = new Map(), ck = (x, z) => (x / 8 | 0) + 5000 + ((z / 8 | 0) + 5000) * 10000;
function colLinha(x0, z0, x1, z1) { const L = Math.hypot(x1 - x0, z1 - z0), n = Math.ceil(L / 4) || 1, s = new Set(); for (let i = 0; i <= n; i++) s.add(ck(lerp(x0, x1, i / n), lerp(z0, z1, i / n))); for (const k of s) (colL.get(k) || colL.set(k, []).get(k)).push([x0, z0, x1, z1]); }
function colPoste(x, z, r) { if (mat(x, z) <= 1) return; const k = ck(x, z); (colP.get(k) || colP.set(k, []).get(k)).push([x, z, r]); }
// ------------------------------------------------------------------ arvores
const ESPEC = ['jacaranda_tree', 'tree_small_02', 'island_tree_02']; const arvGrupos = []; let texArv = {};
function fazAgua() { matAgua = new THREE.MeshStandardMaterial({ color: 0x2b4a4e, roughness: .13, metalness: .1, envMapIntensity: 1.1 }); matAgua.onBeforeCompile = s => { s.uniforms.tempo = U.tempo; s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vW;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvW=(modelMatrix*vec4(position,1.)).xyz;'); s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nvarying vec3 vW; uniform float tempo;').replace('#include <normal_fragment_maps>', `vec2 q=vW.xz; vec2 g=vec2(0.); float a=.05; vec2 d=vec2(.8,.6); for(int i=0;i<6;i++){ float f=.35*pow(1.7,float(i)); float p=dot(q,d)*f+tempo*(.8+float(i)*.35); g+=d*cos(p)*a; a*=.86; d=mat2(.36,-.93,.93,.36)*d; } float lj=1.-.75*smoothstep(40.,400.,length(vViewPosition)); normal=normalize((viewMatrix*vec4(normalize(vec3(-g.x*lj,1.,-g.y*lj)),0.)).xyz);`); }; }
function matFolhas(t, k = 1.6) {
    const m = new THREE.MeshStandardMaterial({ map: t, alphaTest: .42, side: THREE.DoubleSide, roughness: .85, envMapIntensity: .8, alphaToCoverage: true }); m.color.setRGB(k, k * 1.02, k * .9);
    m.onBeforeCompile = s => { s.uniforms.tempo = U.tempo; s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nuniform float tempo;').replace('#include <begin_vertex>', `#include <begin_vertex>
#ifdef USE_INSTANCING
{ vec3 o = instanceMatrix[3].xyz; float f = sin(tempo*1.4 + o.x*.3 + position.y*.7)*.035 + sin(tempo*3.1 + o.z + position.x*2.)*.018; transformed.xz += f * smoothstep(1.5, 6., position.y); }
#endif`); s.fragmentShader = s.fragmentShader.replace('#include <normal_fragment_begin>', '#include <normal_fragment_begin>\nnormal = normalize(vNormal);').replace('#include <lights_fragment_end>', '#include <lights_fragment_end>\n{ float tr = pow(max(dot(normalize(vViewPosition), -directionalLights[0].direction), 0.), 3.); reflectedLight.directDiffuse += diffuseColor.rgb * directionalLights[0].color * (.10 + .30 * tr) * RECIPROCAL_PI * PI; }'); }; return m;
}
async function fazArvores() {
    const por = [[], [], []]; for (const a of M.arv) { const s = a[3] === 3 ? 2 : a[3] === 4 ? 1 : a[3]; por[s].push(a); if (a[3] < 5) colPoste(a[0], a[1], .22); }
    for (let s = 0; s < 3; s++) {
        const n = ESPEC[s], G = await modelo(`a_${n}.glb`); let tr, fo; G.scene.traverse(o => { if (o.isMesh) (o.name.includes('folhas') || o.material.name === 'folhas') ? fo = o : tr = o; }); G.scene.updateMatrixWorld(true); const gt = tr.geometry.clone().applyMatrix4(tr.matrixWorld), gf = fo.geometry.clone().applyMatrix4(fo.matrixWorld); gf.computeBoundingBox(); const H = gf.boundingBox.max.y;
        const mk = async f => { const t = new THREE.Texture(await img(TEX[f])); t.encoding = THREE.sRGBEncoding; t.needsUpdate = true; t.anisotropy = 4; return t; }, at = await mk(`a_${n}_atlas.webp`), fr = await mk(`a_${n}_fora.webp`);
        const mt = new THREE.MeshStandardMaterial({ color: [0x4a3c30, 0x6b5c4d, 0x8a8175][s], roughness: .95, envMapIntensity: .4 }), mf = matFolhas(at, [1.5, .8, .85][s]), W = { jacaranda_tree: 11.507, tree_small_02: 9.119, island_tree_02: 11.508 }[n];
        const dep = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking, map: at, alphaTest: .42 });
        const c1 = new THREE.PlaneGeometry(W, W); c1.translate(0, W / 2 - .01 * H, 0); const c2 = c1.clone().rotateY(PI / 2), gc = junta([c1, c2]); { const a = gc.attributes.normal, p = gc.attributes.position; for (let i = 0; i < a.count; i++) a.setXYZ(i, p.getX(i) / W * .8, .75, p.getZ(i) / W * .8); } const mc = matFolhas(fr, [1.5, .8, .85][s]);
        const max = Math.min(por[s].length, 420), mI = (g, m, q) => { const o = new THREE.InstancedMesh(g, m, q); o.setColorAt(0, new THREE.Color(1, 1, 1)); o.frustumCulled = false; o.count = 0; o.receiveShadow = false; mundo.add(o); return o; }, tI = mI(gt, mt, max), fI = mI(gf, mf, max), cI = mI(gc, mc, por[s].length); tI.castShadow = fI.castShadow = true; fI.customDepthMaterial = dep; fI.setColorAt && fI.setColorAt(0, new THREE.Color(1, 1, 1));
        cI.setColorAt(0, new THREE.Color(1, 1, 1)); const O = por[s].map((a, i) => { const r = semente(i * 7 + s + 1), e = a[2] / H, m = new THREE.Matrix4().compose(V3(a[0], altura(a[0], a[1]) - .06, a[1]), new THREE.Quaternion().setFromAxisAngle(V3(0, 1, 0), r() * 6.28), V3(e * (.9 + r() * .25), e, e * (.9 + r() * .25))), v = .8 + r() * .35; return { x: a[0], z: a[1], m, c: new THREE.Color(v * (.95 + r() * .2), v, v * (.8 + r() * .2)) }; }); arvGrupos.push({ O, tI, fI, cI, max });
    }
    // arbustos: 1 molho de folhas do atlas em 3 planos cruzados
    const G = []; for (let i = 0; i < 5; i++) { const g = new THREE.PlaneGeometry(1.5, 1.15); const u = g.attributes.uv; for (let k = 0; k < u.count; k++) u.setXY(k, u.getX(k) * .5 + (i % 2) * .5, u.getY(k) * .5 + .5); g.rotateX(-.25 + i * .12); g.translate(0, .42, .12); g.rotateY(i * PI / 2.5); G.push(g); } const ga = junta(G), an = ga.attributes.normal, ap = ga.attributes.position; for (let i = 0; i < an.count; i++) { const v = V3(ap.getX(i), ap.getY(i) + .2, ap.getZ(i)).normalize(); an.setXYZ(i, v.x, v.y, v.z); }
    const tb = new THREE.Texture(await img(TEX['a_island_tree_02_atlas.webp'])); tb.encoding = THREE.sRGBEncoding; tb.needsUpdate = true; const aI = new THREE.InstancedMesh(ga, matFolhas(tb, .8), Math.min(M.arb.length, 900)); aI.setColorAt(0, new THREE.Color(1, 1, 1)); aI.frustumCulled = false; aI.count = 0; aI.receiveShadow = true; mundo.add(aI); arvGrupos.arb = { aI, O: M.arb.map((a, i) => { const r = semente(i + 99); return { x: a[0], z: a[1], m: new THREE.Matrix4().compose(V3(a[0], altura(a[0], a[1]) - .05, a[1]), new THREE.Quaternion().setFromAxisAngle(V3(0, 1, 0), r() * 6), V3(a[2], a[2] * (.8 + r() * .5), a[2])), c: new THREE.Color(.7 + r() * .3, .85 + r() * .25, .55 + r() * .3) }; }) };
}
function junta(gs) { const g = new THREE.BufferGeometry(); for (const n of ['position', 'normal', 'uv']) { const it = gs[0].attributes[n].itemSize, a = []; for (const q of gs) { const s = q.index ? q.toNonIndexed() : q; a.push(...s.attributes[n].array); } g.setAttribute(n, new THREE.Float32BufferAttribute(a, it)); } return g; }
const _fr = new THREE.Frustum(), _pm = new THREE.Matrix4(), _sf = new THREE.Sphere();
function verArvores(cx, cz) {
    _pm.multiplyMatrices(cam.projectionMatrix, cam.matrixWorldInverse); _fr.setFromProjectionMatrix(_pm); const D = Q.arv, D2 = D * D, V = Q.ver * .85, V2 = V * V, rs = U.raioS.value + 8;
    for (const g of arvGrupos) { let a = 0, b = 0; for (const o of g.O) { const dx = o.x - cx, dz = o.z - cz, d = dx * dx + dz * dz; if (d > V2) continue; _sf.center.set(o.x, o.m.elements[13] + 4, o.z); _sf.radius = 7; const v = _fr.intersectsSphere(_sf); if (!v && d > rs * rs * .35) continue; if (d < D2 && a < g.max) { g.tI.setMatrixAt(a, o.m); g.fI.setMatrixAt(a, o.m); g.fI.setColorAt(a, o.c); a++; } else if (v) { g.cI.setMatrixAt(b, o.m); g.cI.setColorAt(b, o.c); b++; } } g.tI.count = g.fI.count = a; g.cI.count = b; for (const q of [g.tI, g.fI, g.cI]) { q.instanceMatrix.needsUpdate = true; if (q.instanceColor) q.instanceColor.needsUpdate = true; } }
    const A = arvGrupos.arb; if (A) { let a = 0; const m = (D * 1.3) ** 2; for (const o of A.O) { const dx = o.x - cx, dz = o.z - cz; if (dx * dx + dz * dz > m || a >= A.aI.instanceMatrix.count) continue; _sf.center.set(o.x, o.m.elements[13] + .5, o.z); _sf.radius = 1.5; if (!_fr.intersectsSphere(_sf)) continue; A.aI.setMatrixAt(a, o.m); A.aI.setColorAt(a, o.c); a++; } A.aI.count = a; A.aI.instanceMatrix.needsUpdate = true; A.aI.instanceColor.needsUpdate = true; }
}
