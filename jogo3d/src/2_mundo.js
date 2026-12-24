// ------------------------------------------------------------------ mapa real: relevo, chao, pontes, objetos
let M = null; const mundo = new THREE.Group(); cena.add(mundo);
let matCh, matPr, matAgua, matMarca; const blocosCh = []; // cada bloco de 100 m so e aberto quando se chega perto
//  materiais do mapa: 0 asfalto 1 paralelos 2 estacionamento 3 passeio 4 caminho 5 relva 6 mato 7 praca 8 campo 9 agua 10 betao 11 escadas 12 lancil 13 separador 14 ciclovia 15 edificio
const CAMADA = [0, 1, 0, 2, 5, 3, 4, 2, 0, 0, 6, 9, 9, 3, 0], TINTA = [[.50, .47, .45], [.66, .62, .55], [.62, .58, .52], [.55, .50, .43], [.88, .90, .78], [.90, .92, .76], [.98, .94, .70], [.60, .55, .47], [.62, .33, .24], [.1, .2, .2], [.98, .95, .9], [.66, .64, .60], [.62, .60, .57], [.92, .95, .80], [.78, .34, .26]], DESN = [0, 0, 0, .14, .10, .09, .07, .14, .09, -.6, .09, .10, .14, .16, .12, 0];
function relevo(x, z) { // spline cubica: relevo suave, sem "degraus" da grelha
    const t = M.ter; let u = clamp((x - t.x0) / t.s, 1, t.nx - 2.001), v = clamp((z - t.z0) / t.s, 1, t.nz - 2.001); const i = u | 0, j = v | 0; u -= i; v -= j;
    const b = q => { const q2 = q * q, q3 = q2 * q; return [(1 - 3 * q + 3 * q2 - q3) / 6, (4 - 6 * q2 + 3 * q3) / 6, (1 + 3 * q + 3 * q2 - 3 * q3) / 6, q3 / 6]; }, A = b(u), B = b(v); let s = 0;
    for (let a = 0; a < 4; a++) { const l = clamp(j + a - 1, 0, t.nz - 1) * t.nx; let r = 0; for (let c = 0; c < 4; c++) r += A[c] * t.h[l + clamp(i + c - 1, 0, t.nx - 1)]; s += B[a] * r; } return s;
}
function mat(x, z) { const r = M.ras, i = ((x - M.lim[0]) / r.s) | 0, j = ((z - M.lim[1]) / r.s) | 0; return i < 0 || j < 0 || i >= r.nx || j >= r.nz ? 5 : r.d[j * r.nx + i]; }
let rapido = false; // enquanto se carrega o mapa: altura aproximada, sem abrir os blocos todos
const BC = 100, blocoEm = (x, z) => { const i = Math.floor((x - M.lim[0]) / BC), j = Math.floor((z - M.lim[1]) / BC); return i < 0 || j < 0 || i >= M.cnx || j >= M.cnz ? null : M.cg[j * M.cnx + i]; };
const nivelAgua = (x, z) => { const y = relevo(x, z); return y < 2.2 ? .15 : y - .02; };
/** altura exata da malha do chao (o que se ve), senao relevo + desnivel */
function altura(x, z) {
    const c = rapido ? null : blocoEm(x, z); if (c) {
        if (!c.T && !(pronto && Math.hypot(c.x + 50 - eu.x, c.z + 50 - eu.z) > Q.ver + 230)) { abreBloco(c); } // longe: chega o relevo, nao se abre (senao abria e fechava sem parar)
        const l = c.T && c.T.cel[((z - c.z) / 4 | 0) * 26 + ((x - c.x) / 4 | 0)], d = l && c.T.d;
        if (l) for (let q = 0; q < l.length; q++) {
            const i = l[q] * 9, ax = d[i], az = d[i + 2], bx = d[i + 3] - ax, bz = d[i + 5] - az, cx = d[i + 6] - ax, cz = d[i + 8] - az, px = x - ax, pz = z - az, k = bx * cz - bz * cx, u = (px * cz - pz * cx) / k, v = (bx * pz - bz * px) / k;
            if (u >= -.002 && v >= -.002 && u + v <= 1.004) return d[i + 1] + u * (d[i + 4] - d[i + 1]) + v * (d[i + 7] - d[i + 1]);
        }
    }
    const m = mat(x, z); return m === 9 ? nivelAgua(x, z) : relevo(x, z) + DESN[m];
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
    M.cnx = Math.ceil((M.lim[2] - M.lim[0]) / BC); M.cnz = Math.ceil((M.lim[3] - M.lim[1]) / BC); M.cg = new Array(M.cnx * M.cnz).fill(null); for (const c of M.ch) M.cg[Math.round((c.z - M.lim[1]) / BC) * M.cnx + Math.round((c.x - M.lim[0]) / BC)] = c;
    U.lim.value.set(M.lim[0], M.lim[1], M.lim[2] - M.lim[0], M.lim[3] - M.lim[1]);
}
const espera = () => new Promise(r => setTimeout(r, 0));
/** luz calculada antes (tools/luz.py): sombra de contacto (R), sombra do sol (G), berma empoeirada (B) */
async function mapaLuz(z) { texAO && texAO.dispose(); const t = new THREE.Texture(await img(TEX['luz_' + z + '.webp'])); t.flipY = false; t.format = THREE.RGBFormat; t.minFilter = t.magFilter = THREE.LinearFilter; t.generateMipmaps = false; t.needsUpdate = true; texAO = U.tAO.value = t; }
/** abre um bloco do chao: malha com lancis, agua, marcas da estrada e indice de triangulos para as alturas */
function abreBloco(c) {
    matCh = matCh || matMundo(true); const p = [], nn = [], co = [], k = [], idx = [], ag = [], agi = [], tr = [], t = M.ter;
    const gr = (i, j) => t.h[clamp(j, 0, t.nz - 1) * t.nx + clamp(i, 0, t.nx - 1)], nor = (x, z) => { const u = Math.round((x - t.x0) / t.s), v = Math.round((z - t.z0) / t.s), a = gr(u - 1, v) - gr(u + 1, v), b = gr(u, v - 1) - gr(u, v + 1), l = Math.hypot(a, 2 * t.s, b); return [a / l, 2 * t.s / l, b / l]; };
    for (const m in c.g) {
        const v = i16(c.g[m][0]), t = u16(c.g[m][1]), ti = TINTA[m], agua = +m === 9, P = agua ? ag : p, b = P.length / 3;
        for (let i = 0; i < v.length; i += 2) { const x = c.x + v[i] / 100, z = c.z + v[i + 1] / 100; if (agua) ag.push(x, nivelAgua(x, z), z); else { p.push(x, relevo(x, z) + DESN[m], z); nn.push(...nor(x, z)); co.push(ti[0], ti[1], ti[2]); k.push(CAMADA[m]); } }
        for (const q of t) (agua ? agi : idx).push(b + q); for (const q of t) tr.push(P[(b + q) * 3], P[(b + q) * 3 + 1], P[(b + q) * 3 + 2]);
    }
    if (c.k) { // faces verticais dos lancis
        const w = i16(c.k), pd = [.70, .68, .64];
        for (let i = 0; i < w.length; i += 7) {
            const x0 = c.x + w[i] / 100, z0 = c.z + w[i + 1] / 100, x1 = c.x + w[i + 2] / 100, z1 = c.z + w[i + 3] / 100, h1 = w[i + 4] / 100, h0 = w[i + 5] / 100 - .12, a = relevo(x0, z0), b = relevo(x1, z1), l = Math.hypot(x1 - x0, z1 - z0); if (l < .01) continue; const nx = (z1 - z0) / l, nz = -(x1 - x0) / l, q = p.length / 3;
            p.push(x0, a + h0, z0, x1, b + h0, z1, x1, b + h1, z1, x0, a + h1, z0); for (let j = 0; j < 4; j++) { nn.push(nx, 0, nz); const e = j < 2 ? .55 : 1; co.push(pd[0] * e, pd[1] * e, pd[2] * e); k.push(9); } idx.push(q, q + 1, q + 2, q, q + 2, q + 3);
        }
    }
    const d = new Float32Array(tr), cel = new Array(26 * 26); for (let i = 0, n = d.length / 9; i < n; i++) { const X = [d[i * 9], d[i * 9 + 3], d[i * 9 + 6]], Z = [d[i * 9 + 2], d[i * 9 + 5], d[i * 9 + 8]], f = v => clamp(v / 4 | 0, 0, 25), a1 = f(Math.max(...X) - c.x), b1 = f(Math.max(...Z) - c.z); for (let b = f(Math.min(...Z) - c.z); b <= b1; b++) for (let a = f(Math.min(...X) - c.x); a <= a1; a++) { const q = b * 26 + a; (cel[q] || (cel[q] = [])).push(i); } } c.T = { d, cel };
    const G = c.m = new THREE.Group(); G.matrixAutoUpdate = false; const mete = (g, m) => { g.computeBoundingSphere(); const o = new THREE.Mesh(g, m); o.receiveShadow = true; o.matrixAutoUpdate = false; G.add(o); };
    if (idx.length) { const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(p), 3)); g.setAttribute('normal', new THREE.BufferAttribute(new Int8Array(nn.map(v => Math.round(v * 127))), 3, true)); g.setAttribute('color', new THREE.BufferAttribute(new Uint8Array(co.map(v => clamp(v, 0, 1) * 255)), 3, true)); g.setAttribute('cam', new THREE.BufferAttribute(new Uint8Array(k), 1)); g.setIndex(p.length / 3 > 65535 ? new THREE.BufferAttribute(new Uint32Array(idx), 1) : new THREE.BufferAttribute(new Uint16Array(idx), 1)); mete(g, matCh); }
    if (ag.length) { const w = new THREE.BufferGeometry(); w.setAttribute('position', new THREE.BufferAttribute(new Float32Array(ag), 3)); const nv = new Float32Array(ag.length); for (let i = 1; i < nv.length; i += 3) nv[i] = 1; w.setAttribute('normal', new THREE.BufferAttribute(nv, 3)); w.setIndex(agi); mete(w, matAgua); }
    const mg = marcasDe(c); if (mg) mete(mg, matMarca); mundo.add(G); blocosCh.push(c); c.v = true;
}
function fechaBloco(c) { mundo.remove(c.m); c.m.children.forEach(o => o.geometry.dispose()); c.m = c.T = null; }
/** blocos do chao a volta: abre o mais perto que falte (um por imagem), fecha os que ja estao longe */
function verChao(cx, cz, tudo) {
    const D = Q.ver + 70, r = Math.ceil(D / BC), ci = Math.floor((cx - M.lim[0]) / BC), cj = Math.floor((cz - M.lim[1]) / BC); let me = null, md = 1e9;
    for (let j = Math.max(0, cj - r); j <= Math.min(M.cnz - 1, cj + r); j++) for (let i = Math.max(0, ci - r); i <= Math.min(M.cnx - 1, ci + r); i++) { const c = M.cg[j * M.cnx + i]; if (!c || c.T) continue; const d = Math.hypot(c.x + 50 - cx, c.z + 50 - cz); if (d > D) continue; if (tudo) abreBloco(c); else { const e = d - (c.vis >= hz.n - 1 ? 150 : 0); if (e < md) { md = e; me = c; } } } if (me) abreBloco(me);
    for (let i = blocosCh.length - 1; i >= 0; i--) { const c = blocosCh[i], d = Math.hypot(c.x + 50 - cx, c.z + 50 - cz); if (d > D + 220) { fechaBloco(c); blocosCh.splice(i, 1); } else c.m.visible = d < 130 || d < D + 40 && veBloco(c, d); }
}
/** marcas da estrada: indice por bloco ao carregar; a malha (cortada em pedacos de 1,2 m para assentar no chao) so quando o bloco abre */
function marcas() {
    const q = M.mq = u16(M.marcas); for (const c of M.ch) c.q = []; for (let i = 0; i < q.length; i += 8) { const c = blocoEm((q[i] + q[i + 4]) / 50 + M.lim[0], (q[i + 1] + q[i + 5]) / 50 + M.lim[1]); if (c) c.q.push(i); }
    matMarca = matMarca || new THREE.MeshPhongMaterial({ color: 0xcfcdc4, specular: 0x222222, shininess: 20, polygonOffset: true, polygonOffsetFactor: -3, polygonOffsetUnits: -6, map: texTela(128, 128, (g, w) => { g.fillStyle = '#fff'; g.fillRect(0, 0, w, w); const r = semente(3); for (let i = 0; i < 900; i++) { const v = 120 + r() * 100 | 0; g.fillStyle = `rgba(${v},${v},${v},${.12 + r() * .3})`; g.fillRect(r() * w, r() * w, 1 + r() * 5, 1 + r() * 3); } }) }); matMarca.map.wrapS = matMarca.map.wrapT = THREE.RepeatWrapping;
}
function marcasDe(c) {
    if (!c.q || !c.q.length) return null; const q = M.mq, p = [], n = [], u = [], ix = [], X = k => q[k] / 25 + M.lim[0], Z = k => q[k + 1] / 25 + M.lim[1];
    for (const i of c.q) {
        const A = [X(i), Z(i)], B = [X(i + 2), Z(i + 2)], C = [X(i + 4), Z(i + 4)], D = [X(i + 6), Z(i + 6)], L = Math.hypot(B[0] - A[0], B[1] - A[1]); { const m = mat((A[0] + C[0]) / 2, (A[1] + C[1]) / 2); if (m > 2 && m !== 14 && m !== 12) continue; } // rua em tunel: nada se pinta no terreno por cima
        const k = Math.max(1, Math.round(L / 1.2)), s = (B[0] - A[0]) * (C[1] - A[1]) - (B[1] - A[1]) * (C[0] - A[0]); const b = p.length / 3;
        for (let j = 0; j <= k; j++) for (const [a, e] of [[A, B], [D, C]]) { const x = lerp(a[0], e[0], j / k), z = lerp(a[1], e[1], j / k); p.push(x, altura(x, z) + .016, z); n.push(0, 1, 0); u.push(x * .7, z * .7); }
        for (let j = 0; j < k; j++) { const v = b + j * 2; s < 0 ? ix.push(v, v + 2, v + 3, v, v + 3, v + 1) : ix.push(v, v + 3, v + 2, v, v + 1, v + 3); }
    }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(n, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(u, 2)); g.setIndex(ix); return g;
}
// ------------------------------------------------------------------ o que se ve daqui: raios sobre um mapa de alturas (2 m) dizem que blocos estao tapados por predios
const hz = { n: 6, k: 0, h: null, id: null }, RAIOS = 640;
function fazHorizonte() {
    const W = hz.w = Math.ceil((M.lim[2] - M.lim[0]) / 2), H = hz.hh = Math.ceil((M.lim[3] - M.lim[1]) / 2), h = hz.h = new Float32Array(W * H), id = hz.id = new Uint16Array(W * H), t = M.ter;
    for (let j = 0; j < H; j++) { const v = clamp((j * 2 + 1 + M.lim[1] - t.z0) / t.s, 0, t.nz - 1.01), b = v | 0, q = v - b; for (let i = 0; i < W; i++) { const u = clamp((i * 2 + 1 + M.lim[0] - t.x0) / t.s, 0, t.nx - 1.01), a = u | 0, p = u - a, k = b * t.nx + a; h[j * W + i] = (t.h[k] * (1 - p) + t.h[k + 1] * p) * (1 - q) + (t.h[k + t.nx] * (1 - p) + t.h[k + t.nx + 1] * p) * q; } }
    blocosEd.forEach((b, bi) => { for (const i of b.ed) { const e = M.ed[i], R0 = e.p.map(p => { const o = []; for (let k = 0; k < p.length; k += 2) o.push([(p[k] / 100 - M.lim[0]) / 2, (p[k + 1] / 100 - M.lim[1]) / 2]); return o; }); let z0 = 1e9, z1 = -1e9, s = 0, n = 0; for (const p of R0[0]) { z0 = Math.min(z0, p[1]); z1 = Math.max(z1, p[1]); const c = clamp(p[1] | 0, 0, H - 1) * W + clamp(p[0] | 0, 0, W - 1); s += id[c] ? relevo(p[0] * 2 + M.lim[0], p[1] * 2 + M.lim[1]) : h[c]; n++; } const top = s / n + e.h;
        for (let j = Math.max(0, Math.floor(z0)); j <= Math.min(H - 1, z1); j++) { const y = j + .5, X = []; for (const r of R0) for (let k = 0; k < r.length; k++) { const a = r[k], b = r[(k + 1) % r.length]; if (a[1] <= y !== b[1] <= y) X.push(a[0] + (y - a[1]) / (b[1] - a[1]) * (b[0] - a[0])); } X.sort((a, b) => a - b); for (let k = 0; k + 1 < X.length; k += 2) for (let i = Math.max(0, Math.round(X[k])); i < Math.min(W, X[k + 1] + .5); i++) { h[j * W + i] = top; id[j * W + i] = bi + 1; } } } });
}
function verHorizonte(todos) {
    const x0 = cam.position.x, z0 = cam.position.z, y0 = cam.position.y, W = hz.w, H = hz.hh, n = todos ? 1 : 4; if (!hz.h) return; if (hz.k === 0 || todos) hz.n++; const V = 2300;
    for (let r = hz.k; r < RAIOS; r += n) { const a = r / RAIOS * 2 * PI, dx = Math.sin(a), dz = Math.cos(a); let mx = -9; for (let d = 3; d < V; d += d < 90 ? 2 : d * .022) { const i = (x0 + dx * d - M.lim[0]) / 2 | 0, j = (z0 + dz * d - M.lim[1]) / 2 | 0; if (i < 0 || j < 0 || i >= W || j >= H) break; const k = j * W + i, b = hz.id[k], s = (hz.h[k] - y0) / d; if (b) { if (s + 3 / d > mx) blocosEd[b - 1].vis = hz.n; if (s > mx) mx = s; } else { if (s + 9 / d > mx && d < 1100) { const c = M.cg[(j / 50 | 0) * M.cnx + (i / 50 | 0)]; if (c) c.vis = hz.n; } if (s > mx) mx = s; } } }
    if (!todos) hz.k = (hz.k + 1) % n;
}
const veBloco = (b, d) => camM > 1 || d < 60 || b.vis >= hz.n - 2;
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
    porCelas(g, matPr, 1500);
}
/** divide uma malha grande em quadrados de 160 m, para so se desenhar o que esta perto e a vista */
function porCelas(g, m, ver, som = true) {
    if (!g.nv) return; const C = new Map(); for (let i = 0; i < g.i.length; i += 3) { const a = g.i[i] * 3, k = Math.floor(g.p[a] / 160) + ',' + Math.floor(g.p[a + 2] / 160); (C.get(k) || C.set(k, []).get(k)).push(g.i[i], g.i[i + 1], g.i[i + 2]); }
    for (const L of C.values()) { const h = new Malha(), M2 = new Map(); let x = 0, z = 0; for (const v of L) { let n = M2.get(v); if (n === undefined) { const a = v * 3, u = v * 2; n = h.v(g.p[a], g.p[a + 1], g.p[a + 2], g.n[a], g.n[a + 1], g.n[a + 2], g.c[a], g.c[a + 1], g.c[a + 2], g.u[u], g.u[u + 1], g.k[v]); M2.set(v, n); x += g.p[a]; z += g.p[a + 2]; } h.i.push(n); } const o = h.mesh(m, som); mundo.add(o); objB.push({ o, x: x / h.nv, z: z / h.nv, ver }); }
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
    porCelas(g, matPr, 420); porCelas(se, matMundo(false, { side: THREE.DoubleSide }), 200, false); porCelas(gr, matGrade(), 170, false);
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
    const por = [[], [], []]; for (const a of M.arv) { if (mat(a[0], a[1]) <= 1) continue; const s = a[3] === 3 ? 2 : a[3] === 4 ? 1 : a[3]; por[s].push(a); if (a[3] < 5) colPoste(a[0], a[1], .22); }
    for (let s = 0; s < 3; s++) {
        const n = ESPEC[s], G = await modelo(`a_${n}.glb`); let tr, fo; G.scene.traverse(o => { if (o.isMesh) (o.name.includes('folhas') || o.material.name === 'folhas') ? fo = o : tr = o; }); G.scene.updateMatrixWorld(true); const gt = tr.geometry.clone().applyMatrix4(tr.matrixWorld), gf = fo.geometry.clone().applyMatrix4(fo.matrixWorld); gf.computeBoundingBox(); const H = gf.boundingBox.max.y;
        const mk = async f => { const t = new THREE.Texture(await img(TEX[f])); t.encoding = THREE.sRGBEncoding; t.needsUpdate = true; t.anisotropy = 4; return t; }, at = await mk(`a_${n}_atlas.webp`), fr = await mk(`a_${n}_fora.webp`);
        const mt = new THREE.MeshStandardMaterial({ color: [0x4a3c30, 0x6b5c4d, 0x8a8175][s], roughness: .95, envMapIntensity: .4 }), mf = matFolhas(at, [1.3, .75, .75][s]), W = { jacaranda_tree: 11.507, tree_small_02: 9.119, island_tree_02: 11.508 }[n];
        const dep = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking, map: at, alphaTest: .42 });
        const c1 = new THREE.PlaneGeometry(W, W); c1.translate(0, W / 2 - .01 * H, 0); const c2 = c1.clone().rotateY(PI / 2), gc = junta([c1, c2]); { const a = gc.attributes.normal, p = gc.attributes.position; for (let i = 0; i < a.count; i++) a.setXYZ(i, p.getX(i) / W * .8, .75, p.getZ(i) / W * .8); } const mc = matFolhas(fr, [1.0, .55, .50][s]); // ao longe nao ha sombra propria: mais escuro
        const max = Math.min(por[s].length || 1, 420), mI = (g, m, q) => { const o = new THREE.InstancedMesh(g, m, q); o.setColorAt(0, new THREE.Color(1, 1, 1)); o.frustumCulled = false; o.count = 0; o.receiveShadow = false; mundo.add(o); return o; }, tI = mI(gt, mt, max), fI = mI(gf, mf, max), cI = mI(gc, mc, por[s].length || 1); tI.castShadow = fI.castShadow = true; fI.customDepthMaterial = dep; fI.setColorAt && fI.setColorAt(0, new THREE.Color(1, 1, 1));
        cI.setColorAt(0, new THREE.Color(1, 1, 1)); const O = por[s].map((a, i) => { const r = semente(i * 7 + s + 1), e = a[2] / H, m = new THREE.Matrix4().compose(V3(a[0], altura(a[0], a[1]) - .06, a[1]), new THREE.Quaternion().setFromAxisAngle(V3(0, 1, 0), r() * 6.28), V3(e * (.9 + r() * .25), e, e * (.9 + r() * .25))), v = .8 + r() * .35; return { x: a[0], z: a[1], m, c: new THREE.Color(v * (.95 + r() * .2), v, v * (.8 + r() * .2)) }; }); arvGrupos.push({ O, tI, fI, cI, max });
    }
    // arbustos: 1 molho de folhas do atlas em 3 planos cruzados
    const G = []; for (let i = 0; i < 5; i++) { const g = new THREE.PlaneGeometry(1.5, 1.15); const u = g.attributes.uv; for (let k = 0; k < u.count; k++) u.setXY(k, u.getX(k) * .5 + (i % 2) * .5, u.getY(k) * .5 + .5); g.rotateX(-.25 + i * .12); g.translate(0, .42, .12); g.rotateY(i * PI / 2.5); G.push(g); } const ga = junta(G), an = ga.attributes.normal, ap = ga.attributes.position; for (let i = 0; i < an.count; i++) { const v = V3(ap.getX(i), ap.getY(i) + .2, ap.getZ(i)).normalize(); an.setXYZ(i, v.x, v.y, v.z); }
    const tb = new THREE.Texture(await img(TEX['a_island_tree_02_atlas.webp'])); tb.encoding = THREE.sRGBEncoding; tb.needsUpdate = true; const aI = new THREE.InstancedMesh(ga, matFolhas(tb, .75), Math.min(M.arb.length || 1, 900)); aI.setColorAt(0, new THREE.Color(1, 1, 1)); aI.frustumCulled = false; aI.count = 0; aI.receiveShadow = true; mundo.add(aI); arvGrupos.arb = { aI, O: M.arb.map((a, i) => { const r = semente(i + 99); return { x: a[0], z: a[1], m: new THREE.Matrix4().compose(V3(a[0], altura(a[0], a[1]) - .05, a[1]), new THREE.Quaternion().setFromAxisAngle(V3(0, 1, 0), r() * 6), V3(a[2], a[2] * (.8 + r() * .5), a[2])), c: new THREE.Color(.7 + r() * .3, .85 + r() * .25, .55 + r() * .3) }; }) };
}
function junta(gs) { const g = new THREE.BufferGeometry(); for (const n of ['position', 'normal', 'uv']) { const it = gs[0].attributes[n].itemSize, a = []; for (const q of gs) { const s = q.index ? q.toNonIndexed() : q; a.push(...s.attributes[n].array); } g.setAttribute(n, new THREE.Float32BufferAttribute(a, it)); } return g; }
const _fr = new THREE.Frustum(), _pm = new THREE.Matrix4(), _sf = new THREE.Sphere();
function verArvores(cx, cz, ca = cam, V0 = 0) {
    _pm.multiplyMatrices(ca.projectionMatrix, ca.matrixWorldInverse); _fr.setFromProjectionMatrix(_pm); const D = V0 ? 14 : Q.arv, D2 = D * D, V = V0 || Q.ver * 1.1, V2 = V * V, rs = U.raioS.value + 8;
    for (const g of arvGrupos) { let a = 0, b = 0; for (const o of g.O) { const dx = o.x - cx, dz = o.z - cz, d = dx * dx + dz * dz; if (d > V2) continue; if (!V0 && d > 14400) { const c = blocoEm(o.x, o.z); if (c && !veBloco(c, 999)) continue; } _sf.center.set(o.x, o.m.elements[13] + 4, o.z); _sf.radius = 7; const v = _fr.intersectsSphere(_sf); if (!v && (V0 || d > rs * rs * .35)) continue; if (d < D2 && a < g.max) { g.tI.setMatrixAt(a, o.m); g.fI.setMatrixAt(a, o.m); g.fI.setColorAt(a, o.c); a++; } else if (v) { g.cI.setMatrixAt(b, o.m); g.cI.setColorAt(b, o.c); b++; } } g.tI.count = g.fI.count = a; g.cI.count = b; for (const q of [g.tI, g.fI, g.cI]) { q.instanceMatrix.needsUpdate = true; if (q.instanceColor) q.instanceColor.needsUpdate = true; } }
    const A = arvGrupos.arb; if (A) { let a = 0; const m = (D * 1.3) ** 2; for (const o of A.O) { const dx = o.x - cx, dz = o.z - cz; if (dx * dx + dz * dz > m || a >= A.aI.instanceMatrix.count) continue; _sf.center.set(o.x, o.m.elements[13] + .5, o.z); _sf.radius = 1.5; if (!_fr.intersectsSphere(_sf)) continue; A.aI.setMatrixAt(a, o.m); A.aI.setColorAt(a, o.c); a++; } A.aI.count = a; A.aI.instanceMatrix.needsUpdate = true; A.aI.instanceColor.needsUpdate = true; }
}
