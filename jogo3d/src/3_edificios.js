// ------------------------------------------------------------------ edificios em 3D (planta e altura reais; fachada pelo estilo da zona)
const lin = (r, g, b, k = 1.3) => [Math.pow(r, 2.2) * k, Math.pow(g, 2.2) * k, Math.pow(b, 2.2) * k], hex = (h, k) => { const c = parseInt(h.replace('#', ''), 16); return lin((c >> 16 & 255) / 255, (c >> 8 & 255) / 255, (c & 255) / 255, k); }, esc3 = (c, k) => [c[0] * k, c[1] * k, c[2] * k];
const PAL = { 1: ['#e9c46a', '#e3a58f', '#f2e3c2', '#ecdcb6', '#d9a08c', '#cfd6bd', '#e5b84d', '#f1e3d0', '#d98f7a', '#c9d6de', '#efe2c9', '#e8b4a0'], 0: ['#e0b7a6', '#efece4', '#d8c8b8', '#e6cfae', '#cfd2d0', '#e0aa92', '#e9e2c6', '#c4cfc0', '#f0e6d6'], 2: ['#f3efe6', '#ecdcb6', '#efe9dc', '#e9cdb0'], 3: ['#d8d6d0', '#c9ccce', '#e6e2da', '#b9a894'], 4: ['#d5d9db', '#e4e2dc', '#b8c2c8', '#d9d2c3'], 5: ['#f2ede2', '#eadfca'] }, ACE = ['#b4553b', '#5d7f8c', '#c79a4b', '#7f8f63', '#8c5a46', '#9fb0b5', '#d8c9a9', '#a9623c', '#e5e1d6'];
const PEDRA = lin(.88, .85, .78), CLARO = lin(.95, .94, .91), CAIXI = [lin(.94, .94, .92), lin(.16, .28, .20), lin(.36, .22, .14), lin(.72, .73, .73), lin(.42, .10, .09)];
let matVid, matPlaca; const blocosEd = []; const filaEd = [];
class Parede { // referencial da parede vista de fora: s para a direita, y para cima, o para fora
    constructor(e, bx, bz, ax, az, G) { this.L = Math.hypot(ax - bx, az - bz); this.dx = (ax - bx) / this.L; this.dz = (az - bz) / this.L; this.bx = bx; this.bz = bz; this.nx = -this.dz; this.nz = this.dx; this.e = e; this.G = G; }
    p(s, y, o) { return [this.bx + this.dx * s + this.nx * o, y, this.bz + this.dz * s + this.nz * o]; }
    f(g, s0, s1, y0, y1, o, c, k, e0 = 1, e1 = 1) { if (s1 - s0 < .005 || y1 - y0 < .005) return; g.q(this.p(s0, y0, o), this.p(s1, y0, o), this.p(s1, y1, o), this.p(s0, y1, o), c, k, s0 + this.G.ph, y0, s1 + this.G.ph, y1, e0, e1); }
    cx(g, s0, s1, y0, y1, o0, o1, c, k, fs = 31) { // caixa saliente: 1 frente 2 topo 4 baixo 8 esq 16 dir
        if (fs & 1) this.f(g, s0, s1, y0, y1, o1, c, k); if (fs & 2) g.q(this.p(s0, y1, o1), this.p(s1, y1, o1), this.p(s1, y1, o0), this.p(s0, y1, o0), c, k, s0, 0); if (fs & 4) g.q(this.p(s0, y0, o0), this.p(s1, y0, o0), this.p(s1, y0, o1), this.p(s0, y0, o1), esc3(c, .6), k, s0, 0);
        if (fs & 8) g.q(this.p(s0, y0, o0), this.p(s0, y0, o1), this.p(s0, y1, o1), this.p(s0, y1, o0), c, k, 0, y0); if (fs & 16) g.q(this.p(s1, y0, o1), this.p(s1, y0, o0), this.p(s1, y1, o0), this.p(s1, y1, o1), c, k, 0, y0);
    }
}
function vaoJanela(P, g, v, s0, s1, y0, y1, o) { // o: {pr profundidade, cor, cam, cx caixilho, est estore 0-1, fo folhas, r}
    const d = o.pr ?? .2, c = o.cor, k = o.cam, r = o.r, bg = esc3(c, .72), fr = o.cx, w = .055, dv = -d - .01;
    g.q(P.p(s0, y0, 0), P.p(s0, y0, -d), P.p(s0, y1, -d), P.p(s0, y1, 0), bg, k, 0, y0); g.q(P.p(s1, y0, -d), P.p(s1, y0, 0), P.p(s1, y1, 0), P.p(s1, y1, -d), bg, k, 0, y0);
    g.q(P.p(s0, y1, -d), P.p(s1, y1, -d), P.p(s1, y1, 0), P.p(s0, y1, 0), esc3(c, .45), k, s0, 0); g.q(P.p(s0, y0, 0), P.p(s1, y0, 0), P.p(s1, y0, -d), P.p(s0, y0, -d), o.pd ? PEDRA : c, o.pd ? 9 : k, s0, 0);
    let yt = y1; if (o.est > .05) { yt = lerp(y1, y0, o.est); P.f(g, s0, s1, yt, y1, -d + .05, o.ce || lin(.86, .85, .80), 12, .8, .6); g.q(P.p(s0, yt, -d), P.p(s1, yt, -d), P.p(s1, yt, -d + .05), P.p(s0, yt, -d + .05), [.02, .02, .02], 15); if (o.est > .97) return; }
    const ct = r() < .55 ? lin(.80, .78, .72, .32 + r() * .3) : lin(.10, .12, .14, .9), n = o.fo || (s1 - s0 > 1.6 ? 3 : 2);
    v.q(P.p(s0, y0, dv), P.p(s1, y0, dv), P.p(s1, yt, dv), P.p(s0, yt, dv), ct, 0, s0, y0, null, null, .7, .28);
    P.f(g, s0, s1, y0, y0 + w * 1.3, -d + .02, fr, 15); P.f(g, s0, s1, yt - w, yt, -d + .02, fr, 15, .7, .7); P.f(g, s0, s0 + w, y0, yt, -d + .02, fr, 15, 1, .7); P.f(g, s1 - w, s1, y0, yt, -d + .02, fr, 15, 1, .7);
    for (let i = 1; i < n; i++) { const m = lerp(s0, s1, i / n); P.f(g, m - w * .6, m + w * .6, y0, yt, -d + .025, fr, 15, 1, .7); } if (o.ban) { const m = lerp(y0, y1, o.ban); if (m < yt) P.f(g, s0, s1, m - w * .45, m + w * .45, -d + .022, fr, 15); } if (o.pin) for (let i = 1; i < o.pin; i++) { const m = lerp(y0, y1, i / o.pin * (o.ban || 1)); P.f(g, s0, s1, m - .014, m + .014, -d + .018, fr, 15); }
}
function moldura(P, g, s0, s1, y0, y1, w, o, c, k, porta) { P.cx(g, s0 - w, s0, y0, y1 + w, 0, o, c, k, 25); P.cx(g, s1, s1 + w, y0, y1 + w, 0, o, c, k, 25); P.cx(g, s0, s1, y1, y1 + w, 0, o, c, k, 7); if (!porta) P.cx(g, s0 - w - .04, s1 + w + .04, y0 - .10, y0, 0, o + .07, c, k); }
function varanda(P, g, gg, s0, s1, y, o, tipo, cor, cam, r) {
    P.cx(g, s0, s1, y - .14, y, 0, o, CLARO, 6); if (tipo === 0) { // grade de ferro
        const c = [.03, .035, .035]; for (const [a, b, oo] of [[s0 + .03, s1 - .03, o - .04]]) gg.q(P.p(a, y, oo), P.p(b, y, oo), P.p(b, y + 1, oo), P.p(a, y + 1, oo), c, 0, a, 0, b, 1); gg.q(P.p(s0 + .03, y, 0), P.p(s0 + .03, y, o - .04), P.p(s0 + .03, y + 1, o - .04), P.p(s0 + .03, y + 1, 0), c, 0, 0, 0, o, 1); gg.q(P.p(s1 - .03, y, o - .04), P.p(s1 - .03, y, 0), P.p(s1 - .03, y + 1, 0), P.p(s1 - .03, y + 1, o - .04), c, 0, 0, 0, o, 1); P.cx(g, s0, s1, y + .98, y + 1.03, o - .07, o - .01, c, 15);
    } else { P.cx(g, s0, s1, y, y + 1.02, o - .10, o, cor, cam); g.q(P.p(s1 - .02, y, o - .1), P.p(s0 + .02, y, o - .1), P.p(s0 + .02, y + 1.02, o - .1), P.p(s1 - .02, y + 1.02, o - .1), esc3(cor, .7), cam); P.cx(g, s0, s0 + .1, y, y + 1.02, 0, o, cor, cam, 26); P.cx(g, s1 - .1, s1, y, y + 1.02, 0, o, cor, cam, 26); P.cx(g, s0 - .01, s1 + .01, y + 1.02, y + 1.06, o - .13, o + .02, CLARO, 9); }
}
const ROUPA = ['#d8d4cc', '#7f94ad', '#b75b55', '#e6d9a8', '#5f6f63', '#f0f0ee', '#41506b', '#c98a9a'].map(h => hex(h));

/** categoria real da loja a partir do tipo e do nome (dados do mapa) */
function categoriaLoja(l) {
    const n = (l.n || '').toLowerCase(), t = l.t || 'loja';
    if (t.includes('|')) return t.split('|')[0]; // tipo verdadeiro, vindo do OpenStreetMap
    if (/ourivesaria|joalhar|relojoaria|gold|prata &|joias/.test(n)) return 'joalharia';
    if (/zara|h&m|roupa|moda|fashion|calçado|calcado|sapatos|ténis|tenis|desporto|sport/.test(n)) return 'roupa';
    if (/livraria|livros|papelaria|tabacaria|quiosque|jornais/.test(n)) return 'livros';
    if (/worten|fnac|eletr|telemóv|telemov|informát|informat|óptica|optica/.test(n)) return 'eletronica';
    if (t === 'cafe' || t === 'pastelaria') return 'cafe';
    if (t === 'restaurante' || t === 'bar') return 'restaurante';
    if (['farmacia', 'supermercado', 'banco', 'clinica', 'correios'].includes(t)) return t;
    let h = 0; for (const c of n) h = h * 31 + c.charCodeAt(0) >>> 0;
    return ['generica', 'livros', 'roupa', 'eletronica'][h % 4];
}
function sementeLoja(l) { let h = 2166136261; for (const c of (l.n || '')) { h ^= c.charCodeAt(0); h = Math.imul(h, 16777619); } return semente(h >>> 0); }
const PAL_LOJA = {
    cafe: { fundo: lin(.96, .82, .58), chao: lin(.45, .30, .18), movel: lin(.36, .20, .11), luz: lin(1, .78, .45, 1.25) },
    restaurante: { fundo: lin(.55, .30, .20), chao: lin(.32, .20, .13), movel: lin(.92, .88, .80), luz: lin(1, .70, .38, 1.2) },
    farmacia: { fundo: lin(.94, .98, .96), chao: lin(.78, .84, .82), movel: lin(.10, .55, .30), luz: lin(.95, 1, .97, 1.15) },
    supermercado: { fundo: lin(.96, .96, .92), chao: lin(.72, .74, .72), movel: lin(.25, .55, .30), luz: lin(1, 1, .95, 1.2) },
    banco: { fundo: lin(.88, .92, .96), chao: lin(.55, .62, .70), movel: lin(.16, .32, .55), luz: lin(.95, .98, 1, 1.1) },
    clinica: { fundo: lin(.93, .97, .97), chao: lin(.75, .84, .84), movel: lin(.20, .55, .62), luz: lin(.97, 1, 1, 1.1) },
    correios: { fundo: lin(.96, .93, .88), chao: lin(.70, .66, .60), movel: lin(.78, .12, .14), luz: lin(1, .95, .88, 1.1) },
    joalharia: { fundo: lin(.16, .13, .12), chao: lin(.25, .20, .16), movel: lin(.08, .07, .07), luz: lin(1, .85, .55, 1.35) },
    roupa: { fundo: lin(.94, .92, .90), chao: lin(.62, .58, .54), movel: lin(.22, .22, .24), luz: lin(1, .96, .90, 1.2) },
    livros: { fundo: lin(.72, .58, .40), chao: lin(.42, .30, .19), movel: lin(.34, .22, .13), luz: lin(1, .82, .55, 1.15) },
    eletronica: { fundo: lin(.20, .26, .34), chao: lin(.30, .34, .40), movel: lin(.10, .12, .16), luz: lin(.75, .88, 1, 1.25) },
    generica: { fundo: lin(.90, .84, .72), chao: lin(.55, .48, .40), movel: lin(.40, .30, .22), luz: lin(1, .88, .66, 1.15) }
};
const CORES_PROD = ['#c8433c', '#e8a13a', '#3f7fbf', '#4d9b57', '#e6e1d4', '#7a4d8f', '#d96f32', '#2e8b8b'].map(h => hex(h));
/** toldo variado: riscas ou liso, profundidade e altura pela semente da loja */
function toldoLoja(P, g, s0, s1, y, ba, r, cat) {
    if (cat === 'banco' || cat === 'clinica' || r() < .12) return;
    const o1 = .95 + r() * .45, queda = .38 + r() * .22, riscas = r() < .62, nl = Math.max(4, Math.round((s1 - s0) / .3));
    for (let j = 0; j < nl; j++) { const A = lerp(s0 - .12, s1 + .12, j / nl), B = lerp(s0 - .12, s1 + .12, (j + 1) / nl), c = riscas && j % 2 ? CLARO : ba.t;
        g.q(P.p(A, y - queda, o1), P.p(B, y - queda, o1), P.p(B, y, .05), P.p(A, y, .05), c, 15);
        g.q(P.p(B, y - queda - .02, o1), P.p(A, y - queda - .02, o1), P.p(A, y - .02, .05), P.p(B, y - .02, .05), esc3(c, .45), 15);
        g.q(P.p(A, y - queda - .24, o1), P.p(B, y - queda - .24, o1), P.p(B, y - queda, o1), P.p(A, y - queda, o1), c, 15); }
}
/** exterior conforme o tipo, so onde o passeio/praca permite (nunca na faixa de rodagem) */
function exteriorLoja(P, g, s0, s1, a, ba, r, cat) {
    const m = (s0 + s1) / 2, pt = P.p(m, 0, 2.3), mt = mat(pt[0], pt[2]);
    if (![3, 4, 7, 10].includes(mt)) return;
    const cx = (x0, x1, y0, y1, o0, o1, c) => P.cx(g, x0, x1, y0, y1, o0, o1, c, 15);
    if (cat === 'cafe' || cat === 'restaurante') { // esplanada: mesas, cadeiras, guarda-sol
        const n = s1 - s0 > 2.4 ? 2 : 1;
        for (let i = 0; i < n; i++) { const c = m + (i - (n - 1) / 2) * 1.35, o = 1.75 + r() * .5;
            cx(c - .34, c + .34, a + .70, a + .74, o - .34, o + .34, CLARO); cx(c - .035, c + .035, a, a + .70, o - .035, o + .035, lin(.2, .2, .2));
            for (const sd of [-1, 1]) { cx(c + sd * .62 - .19, c + sd * .62 + .19, a + .43, a + .47, o - .19, o + .19, lin(.35, .24, .16)); cx(c + sd * .62 + (sd > 0 ? .15 : -.19), c + sd * .62 + (sd > 0 ? .19 : -.15), a + .43, a + .88, o - .19, o + .19, lin(.35, .24, .16)); }
            if (r() < .75) { const q = P.p(c, 0, o); g.tubo(q[0], a + .7, q[2], a + 2.25, .03, .03, lin(.25, .25, .25), 15, 6); g.tubo(q[0], a + 2.02, q[2], a + 2.42, 1.05, .12, r() < .5 ? ba.t : CLARO, 15, 10); } }
        // menu a porta
        const q0 = s1 + .18; g.q(P.p(q0, a, .95), P.p(q0 + .5, a, .95), P.p(q0 + .5, a + 1.0, .72), P.p(q0, a + 1.0, .72), lin(.16, .13, .11), 15);
        g.q(P.p(q0 + .06, a + .18, .97), P.p(q0 + .44, a + .18, .97), P.p(q0 + .44, a + .92, .76), P.p(q0 + .06, a + .92, .76), lin(.96, .93, .85), 15);
    } else if (cat === 'supermercado') { // grades e caixas a porta
        for (let i = 0; i < 3; i++) cx(s0 + .1 + i * .52, s0 + .56 + i * .52, a, a + .34, .55, 1.0, CORES_PROD[(r() * 8) | 0]);
        cx(s1 - .75, s1 - .15, a, a + .9, .6, 1.05, lin(.55, .58, .60));
    } else if (cat === 'farmacia') { // cruz verde saliente
        const c = s1 + .35; cx(c - .09, c + .09, a + 2.0, a + 2.75, .45, .62, lin(.05, .75, .28)); cx(c - .34, c + .34, a + 2.28, a + 2.47, .45, .62, lin(.05, .75, .28));
    } else if (r() < .7) { // vasos / expositor generico
        for (const c of [s0 + .25, s1 - .25]) { cx(c - .24, c + .24, a, a + .42, .45, .85, lin(.55, .32, .20)); cx(c - .30, c + .30, a + .42, a + .85, .40, .90, lin(.22, .42, .18)); }
    }
}
// montras: um so quadrado por loja; o interior (feito em 3D no Blender) ganha profundidade na placa grafica conforme de onde se olha
const CATS = ['cafe', 'restaurante', 'farmacia', 'supermercado', 'banco', 'clinica', 'correios', 'joalharia', 'roupa', 'livros', 'eletronica', 'generica']; let matInt = null, vitr = null, noExt = false;
class Vitrine { constructor() { this.p = []; this.u = []; this.d = []; this.k = []; } get nv() { return this.k.length; }
    poe(P, s0, s1, y0, y1, o, cat) { const A = P.p(s0, y0, o), B = P.p(s1, y0, o), C = P.p(s1, y1, o), D = P.p(s0, y1, o), k = Math.max(0, CATS.indexOf(cat)); for (const [q, x, y] of [[A, -1, -1], [B, 1, -1], [C, 1, 1], [A, -1, -1], [C, 1, 1], [D, -1, 1]]) { this.p.push(...q); this.u.push(x, y); this.d.push(P.dx, P.dz, (s1 - s0) / 2, (y1 - y0) / 2); this.k.push(k); } }
    mesh() { const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(this.p, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(this.u, 2)); g.setAttribute('par', new THREE.Float32BufferAttribute(this.d, 4)); g.setAttribute('cat', new THREE.Float32BufferAttribute(this.k, 1)); const m = new THREE.Mesh(g, matInt); m.matrixAutoUpdate = false; return m; } }
async function fazMatInt() { const t = new THREE.Texture(await img(TEX['i_lojas.webp'])); t.flipY = false; t.anisotropy = 4; t.needsUpdate = true;
    matInt = new THREE.ShaderMaterial({ fog: true, uniforms: { ...THREE.UniformsUtils.clone(THREE.UniformsLib.fog), t: { value: t } }, vertexShader: `attribute vec4 par; attribute float cat; varying vec2 vU; varying vec4 vP; varying float vC; varying vec3 vW;
#include <fog_pars_vertex>
void main(){ vU = uv; vP = par; vC = cat; vW = position; vec4 mvPosition = viewMatrix * vec4(position, 1.); gl_Position = projectionMatrix * mvPosition;
#include <fog_vertex>
}`, fragmentShader: `uniform sampler2D t; varying vec2 vU; varying vec4 vP; varying float vC; varying vec3 vW;
#include <common>
#include <fog_pars_fragment>
void main(){ vec3 V = vW - cameraPosition; float L = length(V); vec3 T = vec3(vP.x, 0., vP.y), N = vec3(-vP.y, 0., vP.x); float cs = max(-dot(V, N) / L, .02);
vec3 d = vec3(dot(V, T) / vP.z, V.y / vP.w, max(-dot(V, N), .01) / 1.8); vec2 q = (sign(d.xy) - vU) / (d.xy + vec2(1e-5)); float k = min(min(q.x, q.y), 1.78 / d.z); vec3 p = vec3(vU, 0.) + d * k; vec2 u = clamp(p.xy / (1. + p.z / 1.732), -.985, .985) * .5 + .5; float c = floor(vC + .5);
vec2 b = vec2((mod(c, 4.) + u.x) / 4., (floor(c / 4.) + 1. - u.y) / 3.); vec2 dx = clamp(dFdx(vU), -.2, .2) * vec2(.125, .167), dy = clamp(dFdy(vU), -.2, .2) * vec2(.125, .167); vec3 a = textureGrad(t, b, dx, dy).rgb; a = a * a * (.75 + .25 * a) * 1.25;
float f = .05 + .8 * pow(1. - cs, 4.); vec3 r = reflect(V / L, N); vec3 ceu = mix(vec3(.30, .24, .19), vec3(.62, .60, .60), smoothstep(-.05, .45, r.y)); float br = smoothstep(.0, .06, sin(vU.x * 2.1 + vU.y * 1.1 + r.x * 2.) - .86) * .05; a = mix(a, ceu, f) + br;
gl_FragColor = vec4(a, 1.);
#include <tonemapping_fragment>
#include <encodings_fragment>
#include <fog_fragment>
}` }); }
/** chao mesmo a frente da parede (o que se ve), para as portas comecarem sempre no chao */
function chaoFrente(P, s, perto) { for (const o of [.35, .9, 1.6]) { const p = P.p(s, 0, o); if (mat(p[0], p[2]) !== 15) return perto ? altura(p[0], p[2]) : relevo(p[0], p[2]) + .13; } const p = P.p(s, 0, .3); return relevo(p[0], p[2]) + .13; }
/** loja perto: cantaria, montra com soco, porta de vidro ate ao chao, bandeira, letreiro e toldo */
function lojaPerto(P, g, v, s0, s1, a, b, x, ba, placas) {
    const cat = categoriaLoja(x), r = sementeLoja(x), m = (s0 + s1) / 2, W = s1 - s0, cx = (x0, x1, y0, y1, o0, o1, c, k = 15, fs = 31) => P.cx(g, x0, x1, y0, y1, o0, o1, c, k, fs), O = -.26, est = r();
    // ombreiras, padieira e soleira em pedra (a parede tem espessura)
    g.q(P.p(s0, a - .1, 0), P.p(s0, a - .1, O), P.p(s0, b, O), P.p(s0, b, 0), esc3(PEDRA, .8), 9); g.q(P.p(s1, a - .1, O), P.p(s1, a - .1, 0), P.p(s1, b, 0), P.p(s1, b, O), esc3(PEDRA, .8), 9); g.q(P.p(s0, b, O), P.p(s1, b, O), P.p(s1, b, 0), P.p(s0, b, 0), esc3(PEDRA, .45), 9); cx(s0, s1, a - .5, a + .015, O - .05, .05, PEDRA, 9, 3);
    cx(s0 - .16, s0, a - .4, b + .16, 0, .05, PEDRA, 9, 25); cx(s1, s1 + .16, a - .4, b + .16, 0, .05, PEDRA, 9, 25); cx(s0, s1, b, b + .16, 0, .05, PEDRA, 9, 7);
    if (r() < .06 && cat === 'generica') { P.f(g, s0, s1, a, b, O + .06, lin(.62, .64, .66), 12, .75, .7); if (placas) placas.loja(P, m, W, b + .2, x, ba); return; } // fechada, com estore de aco
    const FR = [lin(.09, .09, .10), lin(.13, .22, .17), lin(.30, .17, .09), lin(.55, .56, .57), ba.t][est * 5 | 0], pw = clamp(W * .4, .82, 1.05), lado = r() < .5, d0 = lado ? s1 - pw : s0, d1 = d0 + pw, w0 = lado ? s0 : d1, w1 = lado ? d0 : s1, bd = Math.min(a + 2.18, b - .12), so = a + (cat === 'joalharia' ? .75 : .22 + r() * .3), f0 = O + .01, f1 = O + .07;
    vitr && vitr.poe(P, s0, s1, a + .015, b, O, cat);
    // caixilharia: aros, travessa a altura da porta, prumos, soco por baixo da montra (a porta fica livre)
    cx(s0, s0 + .055, a, b, f0, f1, FR, 15, 17); cx(s1 - .055, s1, a, b, f0, f1, FR, 15, 9); cx(s0, s1, b - .06, b, f0, f1, FR, 15, 5); if (b - bd > .2) cx(s0, s1, bd, bd + .055, f0, f1, FR, 15, 7);
    const pr = lado ? d0 : d1; cx(pr - .03, pr + .03, a, b, f0, f1, FR, 15, 25); const mad = est < .6; cx(w0 + .02, w1 - .02, a, so, f0, f1 + .02, mad ? FR : esc3(PEDRA, .9), mad ? 15 : 9, 3); if (mad) cx(w0 + .12, w1 - .12, a + .07, so - .07, f1 + .02, f1 + .035, esc3(FR, 1.25), 15);
    const nf = Math.round((w1 - w0) / 1.25); for (let i = 1; i < nf; i++) { const c = lerp(w0, w1, i / nf); cx(c - .02, c + .02, so, b, f0, f1 - .02, FR, 15, 25); }
    // porta: folha com aro proprio, rodape e puxador; tapete a entrada
    const p0 = d0 + .05, p1 = d1 - .05, po = f0 + .035; cx(p0, p0 + .07, a + .02, bd, f0, po, FR, 15, 17); cx(p1 - .07, p1, a + .02, bd, f0, po, FR, 15, 9); cx(p0, p1, a + .02, a + .02 + (mad ? .32 : .12), f0, po, FR, 15, 3); cx(p0, p1, bd - .07, bd, f0, po, FR, 15, 5); const hc = lado ? p0 + .12 : p1 - .12; cx(hc - .014, hc + .014, a + .85, a + 1.35, po + .03, po + .055, lin(.72, .70, .64), 12);
    P.f(g, p0 + .3, p0 + .52, a + 1.45, a + 1.60, po - .02, cat === 'farmacia' ? lin(.05, .5, .2) : lin(.94, .93, .88), 15); g.q(P.p(p0, a + .022, .0), P.p(p1, a + .022, .0), P.p(p1, a + .022, O + .1), P.p(p0, a + .022, O + .1), lin(.16, .13, .11), 4);
    if (placas) placas.loja(P, m, Math.max(W, 1.7), b + .2, x, ba);
    if ((cat === 'cafe' || cat === 'restaurante' || r() < .4) && b < a + 3.4) toldoLoja(P, g, s0, s1, b + .14, ba, r, cat);
    if (!noExt) exteriorLoja(P, g, s0, s1, a, ba, r, cat);
}
/** loja longe: o mesmo interior, com caixilho e letreiro simples */
function lojaLonge(P, g, v, s0, s1, a, b, x, ba) {
    const cat = categoriaLoja(x), r = sementeLoja(x), est = (r(), r(), r()); P.f(g, s0 - .16, s1 + .16, a - .3, b + .16, .02, PEDRA, 9); vitr && vitr.poe(P, s0, s1, a, b, .035, cat); const FR = lin(.1, .1, .1), m = est < .5 ? s0 + .95 : s1 - .95; P.f(g, m - .03, m + .03, a, b, .05, FR, 15); P.f(g, s0, s1, a + 2.18, a + 2.24, .05, FR, 15); if (est < .5) P.f(g, m, s1, a, a + .35, .05, FR, 15); else P.f(g, s0, m, a, a + .35, .05, FR, 15);
    P.f(g, s0 - .2, s1 + .2, b + .2, b + .72, .1, ba.t, 15); if ((cat === 'cafe' || cat === 'restaurante' || est < .3) && b < a + 3.4) toldoLoja(P, g, s0, s1, b + .14, ba, sementeLoja(x), cat);
}

/** gera um edificio; perto = janelas recuadas, varandas...; longe = volumes com vaos planos */
function fazEdificio(e, i, g, v, gg, perto, placas) {
    if (/^Arco do Triunfo/.test(e.nm)) return arcoAugusta(e, g);
    if (M.baixa && e.ty === 'roof' && Math.hypot(e.p[0][0] / 100 + 201, e.p[0][1] / 100 + 401.2) < 1) { e.top = 0; e.gh = e.p[0].map(() => altura(-192, -400)); return; } // e o portico do D. Maria II
    if (/Dona Maria II/.test(e.nm)) e.v = e.v.map(() => 0);
    const r = semente(i * 31 + 7), T = [], P0 = e.p[0]; let hs = 0, hmin = 1e9, hmax = -1e9, n = 0; for (let k = 0; k < P0.length; k += 2) { const h = e.gh ? e.gh[n] : altura(P0[k] / 100, P0[k + 1] / 100); T.push(h); hs += h; hmin = Math.min(hmin, h); hmax = Math.max(hmax, h); n++; } if (!e.gh) e.gh = T;
    const gm = hs / n, top = gm + e.h, st = e.s, G = { ph: r() * 50 }; e.top = top; const base = Math.max(hmin, Math.min(hmax, gm + .1));
    let cor = null; if (/^#[0-9a-f]{6}$/i.test(e.c)) { cor = hex(e.c, 1.25); const m = Math.max(...cor); if (m < .12) cor = null; } cor = cor || hex(PAL[st][r() * PAL[st].length | 0]); const ace = hex(ACE[r() * ACE.length | 0]), cx = st === 1 ? CAIXI[[0, 0, 0, 1, 1, 2, 4][r() * 7 | 0]] : CAIXI[[0, 3, 3, 2][r() * 4 | 0]];
    const arc = M.baixa && (/^#(dbbe39|a8edec)$/.test(e.c || '')) && e.h > 15; if (arc) { cor = hex('#e3b04b', 1.15); } let cam = 7; if (st === 1 && !arc && r() < .22) { cam = r() < .84 ? 10 : 11; cor = lin(.97, .97, .97); } if (st === 3) cam = r() < .5 ? 9 : 6; if (st === 4) cam = 12; const parap = e.i ? 0 : st === 4 ? .7 : .85, tw = top + (e.i ? 0 : parap * .4);
    let pr, r0, nf; { const H = e.h; if (arc) { r0 = 6.2; nf = 2; pr = (H - r0 - .5) / nf; } else if (st === 1) { r0 = Math.min(H * .42, 4.0); nf = e.l > 1 ? Math.round(e.l) - 1 : Math.max(0, Math.round((H - r0 - .3) / 3.25)); pr = nf ? (H - r0 - .35) / nf : 0; if (pr && pr < 2.6) { nf = Math.max(1, Math.floor((H - r0 - .3) / 2.7)); pr = (H - r0 - .3) / nf; } } else { const a = st === 3 ? 3.5 : 2.9; r0 = st === 3 ? 4 : 3.1; nf = Math.max(0, Math.round((H - r0 - .1) / a)); if (st !== 3 && e.l > 2 && Math.abs((H - r0) / (e.l - 1) - 2.95) < .55) nf = Math.round(e.l) - 1; pr = nf ? (H - r0 - .1) / nf : 0; if (!nf) r0 = Math.max(2.4, H - .3); } }
    const est = [...Array(16)].map(() => r()), gTipo = r() < .5 ? 0 : 1, fxs = r() < .5, vb = r(), marq = r(); let maior = 0; const ws = []; let vi = 0;
    for (const [ri, ring] of e.p.entries()) { const N = ring.length / 2; for (let k = 0; k < N; k++) { const a = k * 2, b = ((k + 1) % N) * 2, L = Math.hypot(ring[a] - ring[b], ring[a + 1] - ring[b + 1]) / 100, w = { L, ax: ring[a] / 100, az: ring[a + 1] / 100, bx: ring[b] / 100, bz: ring[b + 1] / 100, nb: e.v[vi], i: vi, ri, ga: ri ? gm : T[k], gb: ri ? gm : T[(k + 1) % N] }; vi++; if (L > .05) ws.push(w); if (!ri && !w.nb && L > maior) maior = L; } }
    const lojas = {}; for (const l of e.lj || []) (lojas[l[0]] = lojas[l[0]] || []).push(l);
    for (const w of ws) {
        const P = new Parede(e, w.bx, w.bz, w.ax, w.az, G), L = w.L, yl = Math.min(w.ga, w.gb) - .5;
        if (w.nb > 0) { const y = gm + w.nb - 1.2; if (y < tw - .2) P.f(g, 0, L, Math.max(yl, y), tw, 0, esc3(cor, .92), cam > 9 && cam < 12 ? 7 : cam); continue; }
        const yg = Math.max(w.ga, w.gb), y0 = Math.max(base, yg - .7), pat = w.ri > 0, cp = pat && cam > 9 && cam < 12 ? 7 : cam; const V = []; // vaos: [s0,s1,y0,y1,tipo,extra]
        const mg = st === 1 ? .75 : .9, md = arc ? 3.5 : st === 1 ? 2.35 : st === 3 ? 3.2 : st === 4 ? 11 : st === 5 ? 6 : 3.35; let nb = Math.floor((L - 2 * mg + md * .35) / md); if (nb < 1 && L > 2.2) nb = 1; const pa = nb ? (L - 2 * mg) / nb : 0, cs = q => mg + pa * (q + .5); const lj = lojas[w.i] ? lojas[w.i].map(l => { const c = clamp(L - l[1], 1.6, L - 1.6), b = nb ? clamp(Math.round((c - mg) / pa - .5), 0, nb - 1) : 0; return { b, n: l[2], t: l[3], s: c }; }) : [];
        const rc = y0 + r0; // topo do res-do-chao
        if (nb && L > 1.8) {
            // --- res-do-chao
            const usa = new Set(); for (const l of lj) { let b = l.b; while (usa.has(b) && b < nb - 1) b++; if (usa.has(b)) continue; usa.add(b); const lw = Math.min(pa * .94, st === 1 ? 2.6 : 3.8), c = cs(b); V.push([c - lw / 2, c + lw / 2, y0 + .12, y0 + Math.min(r0 - .75, 2.95), 'L', l]); }
            const entrada = L === maior || (st === 1 && L > 5 && !pat && r() < .75) ? (nb >> 1) : -1;
            for (let b = 0; b < nb; b++) { if (usa.has(b)) continue; const c = cs(b); if (arc) { V.push([c - 1.2, c + 1.2, y0 + .02, y0 + 5.0, 'A']); continue; } if (b === entrada && !usa.has(b)) V.push([c - (st === 1 ? .65 : .85), c + (st === 1 ? .65 : .85), y0 + .02, y0 + (st === 1 ? Math.min(3.0, r0 - .5) : 2.35), 'P']); else if (st === 1) { if (!pat && r() < .42) V.push([c - .65, c + .65, y0 + .02, y0 + Math.min(3.0, r0 - .5), 'D']); else V.push([c - .55, c + .55, y0 + 1.05, y0 + Math.min(2.9, r0 - .55), 'J']); } else if (st === 4) { if (L > 14 && !pat) V.push([c - 2, c + 2, y0 + .02, y0 + Math.min(4.2, r0 - .3), 'R']); } else if (st === 3) V.push([c - pa * .46, c + pa * .46, y0 + .15, y0 + 3.3, 'J']); else if (st === 5) { const h = Math.min(e.h * .62, 7); V.push([c - .7, c + .7, y0 + e.h * .28, y0 + h, 'J']); } else if (L > 3) V.push([c - .65, c + .65, y0 + 1.1, y0 + 2.35, 'J']); }
            // --- andares
            if (st < 4) for (let f = 0; f < nf; f++) {
                const yf = rc + pr * f; for (let b = 0; b < nb; b++) {
                    const c = cs(b);
                    if (st === 1) { const sac = f === 0 && nf > 1 ? vb < .8 : vb < .35, jw = Math.min(1.12, pa * .5), hj = Math.min(pr - .62, 2.35); V.push(sac ? [c - jw / 2, c + jw / 2, yf + .06, yf + .06 + hj, 'S', f] : [c - jw / 2, c + jw / 2, yf + .62, yf + .62 + Math.min(pr - 1.15, 1.85), 'J', f]); }
                    else if (st === 3) V.push([c - pa * .47, c + pa * .47, yf + .85, yf + pr - .35, 'J', f]);
                    else { const q = est[(Math.min(b, nb - 1 - b) + w.i * (L < 9 ? 1 : 3)) % 16], tp = L < 4 ? 'K' : q < .30 + vb * .15 && pa > 2.9 && !pat ? 'V' : q < .5 && marq > .4 && !pat ? 'M' : q > .86 ? 'K' : 'J'; const jw = Math.min(pa * .56, tp === 'K' ? .8 : 1.55); V.push(tp === 'V' || tp === 'M' ? [c - .95, c + .95, yf + .05, yf + 2.2, tp, f, pa] : [c - jw / 2, c + jw / 2, yf + (tp === 'K' ? 1.35 : .95), yf + 2.25, tp, f]); }
                }
            }
        }
        for (const q of V) if ('LDPR'.includes(q[4]) || st === 3 && q[5] === undefined) { const c = chaoFrente(P, (q[0] + q[1]) / 2, perto); q[2] = Math.max(c + .02, yl + .1); if (q[4] === 'L') q[3] = Math.max(Math.min(q[2] + 2.95, rc - .85), q[2] + 2.15); else if (q[3] < q[2] + 2.05) q[3] = q[2] + 2.1; q[3] = Math.min(q[3], q[2] + 4.6); q.ch = 1; }
        const ok = V.filter(q => q[2] > (q[4] === 'J' || q[4] === 'K' ? lerp(w.gb, w.ga, (q[0] + q[1]) / 2 / L) + .35 : -1e9) && q[3] < tw - .12 && q[0] > .1 && q[1] < L - .1), cb = st === 1 && (arc || est[3] < .5) && !pat ? [PEDRA, 9] : st === 3 ? [esc3(PEDRA, .8), 9] : [cor, cp];
        if (!perto) {
            P.f(g, 0, L, yl, rc, 0, cb[0], cb[1], .62, 1); P.f(g, 0, L, rc, tw, 0, cor, cp);
            for (const q of ok) { if (q[4] === 'A') { P.f(g, q[0], q[1], q[2], q[3] - .7, .03, [.05, .045, .04], 15); continue; } if (q[4] === 'L') { lojaLonge(P, g, v, q[0], q[1], q[2], q[3], q[5], MARCA(q[5].n, q[5].t)); continue; } const cv = q[4] === 'P' || q[4] === 'D' || q[4] === 'R' ? null : 1; if (st === 1) P.f(g, q[0] - .14, q[1] + .14, q[2] - .1, q[3] + .14, .015, PEDRA, 9); if (cv) v.q(P.p(q[0], q[2], .03), P.p(q[1], q[2], .03), P.p(q[1], q[3], .03), P.p(q[0], q[3], .03), r() < .35 ? lin(.6, .58, .52, .5) : lin(.13, .15, .17), 0, 0, 0, 1, 1, .8, .3); else P.f(g, q[0], q[1], q[2], q[3], .03, q[4] === 'R' ? lin(.7, .72, .74) : cx, 12, .6, .5);
                if (q[4] === 'V' || q[4] === 'M') { const m = (q[0] + q[1]) / 2, hw = Math.min(q[6] * .47, 1.7), y = q[2] - .05; P.cx(g, m - hw, m + hw, y - .14, y + 1.02, 0, 1.0, gTipo ? ace : cor, 7); if (q[4] === 'M') v.q(P.p(m - hw, y + 1.02, .97), P.p(m + hw, y + 1.02, .97), P.p(m + hw, y + pr - .16, .97), P.p(m - hw, y + pr - .16, .97), lin(.3, .33, .35), 0); } }
        } else {
            // parede com aberturas verdadeiras
            const faixaP = (a, b, c, k, es) => { const vs = ok.filter(q => q[2] >= a - .01 && q[2] < b).sort((x, y) => x[0] - y[0]); let s = 0; for (const q of vs) { if (q[0] < s - .001) { q.x = 1; continue; } P.f(g, s, q[0], a, b, 0, c, k, es, 1); P.f(g, q[0], q[1], a, q[2], 0, c, k, es, 1); P.f(g, q[0], q[1], Math.min(b, q[3]), b, 0, c, k); s = q[1]; } P.f(g, s, L, a, b, 0, c, k, es, 1); };
            const rodape = (h1, o, c, k, fs) => { let s = 0; for (const q of ok.filter(q => q[2] < h1 && q.ch || q[4] === 'A').sort((a, b) => a[0] - b[0])) { P.cx(g, s, q[0] - .17, yl, h1, 0, o, c, k, fs | 24); s = q[1] + .17; } P.cx(g, s, L, yl, h1, 0, o, c, k, fs | 24); }; if (st < 4) { faixaP(yl, rc, cb[0], cb[1], .7); for (let f = 0; f < nf; f++) faixaP(rc + pr * f, rc + pr * (f + 1), cor, cp, 1); P.f(g, 0, L, rc + pr * nf, tw, 0, cor, cp); } else faixaP(yl, tw, cor, cp, .75);
            if (st === 1) { if (!pat) { if (!arc) rodape(y0 + .55, .045, PEDRA, 9, 3); P.cx(g, 0, L, rc - .16, rc, 0, .09, PEDRA, 9, 7); for (const s of [0, L - .42]) P.cx(g, s, s + .42, rc, tw - .3, 0, .05, PEDRA, 9, 25); P.cx(g, -.05, L + .05, tw - .32, tw - .16, 0, .14, PEDRA, 9); P.cx(g, -.1, L + .1, tw - .16, tw + .02, 0, .30, PEDRA, 9); } }
            else if (st === 0 || st === 2) { rodape(y0 + .45, .03, esc3(PEDRA, .75), 6, 3); if (fxs) for (let f = 0; f <= nf; f++) P.cx(g, 0, L, rc + pr * f - .16, rc + pr * f, 0, .045, CLARO, 6, 7); }
            else if (st === 3) for (let f = 0; f <= nf; f++) P.cx(g, 0, L, rc + pr * f - .12, rc + pr * f + .12, 0, .12, cor, cam, 7);
            else if (st === 4) { rodape(y0 + .9, .05, lin(.6, .6, .58), 6, 3); P.cx(g, 0, L, tw - 1.2, tw - .5, 0, .04, ace, 12, 7); }
            for (const q of ok) {
                if (q.x) continue; const [s0, s1, a, b, t, x] = q, m = (s0 + s1) / 2, o = { cor, cam: cp, cx, r, est: st === 1 ? 0 : r() < .45 ? r() * .75 : r() < .18 ? 1 : .08, pd: st === 1 || st === 0 };
                if (st === 1 && t !== 'A') { o.ban = .74; o.pin = 3; o.pr = .24; if (r() < .16) { o.est = .3 + r() * .6; } moldura(P, g, s0, s1, a, b, .15, .045, PEDRA, 9, t !== 'J'); }
                if (t === 'J' || t === 'K') { if (t === 'K') { o.est = 0; o.fo = 2; } if (st === 3) { o.est = 0; o.fo = 2; o.pr = .12; } if (st === 5) { o.est = 0; moldura(P, g, s0, s1, a, b, .2, .06, PEDRA, 9); } vaoJanela(P, g, v, s0, s1, a, b, o); if (st === 0 || st === 2) { P.cx(g, s0 - .06, s1 + .06, a - .06, a, -.05, .08, PEDRA, 9); if (r() < .13 && x >= 0) { P.cx(g, s1 + .15, s1 + .95, a + .1, a + .7, .02, .32, lin(.88, .88, .86), 12); } } if (st === 2 && est[1] < .5) moldura(P, g, s0, s1, a, b, .12, .03, ace, 7); if (st === 1 && a < rc) P.G.grade = 1; }
                else if (t === 'S') { vaoJanela(P, g, v, s0, s1, a, b, o); if (est[5] < .4 && x === 0) { if (s0 < mg + pa) varanda(P, g, gg, .35, L - .35, a - .04, .62, 0); } else varanda(P, g, gg, s0 - .24, s1 + .24, a - .04, .42, 0); if (r() < .12) for (let j = 0; j < 3; j++) P.cx(g, m - .4 + j * .3, m - .18 + j * .3, a, a + .18, .12, .30, lin(.62, .3, .18), 15); }
                else if (t === 'V' || t === 'M') {
                    const hw = Math.min(q[6] * .47, 1.7), y = a - .05; vaoJanela(P, g, v, s0, s1, a, b, { ...o, est: r() < .5 ? r() * .6 : .06 });
                    if (t === 'M' && r() < .86) { P.cx(g, m - hw, m + hw, y - .14, y + 1.0, 0, 1.0, r() < .6 ? cor : ace, 7); const yt = y + pr - .16, C = CAIXI[r() < .7 ? 3 : 0]; v.q(P.p(m - hw + .03, y + 1, .97), P.p(m + hw - .03, y + 1, .97), P.p(m + hw - .03, yt, .97), P.p(m - hw + .03, yt, .97), r() < .5 ? lin(.6, .6, .56, .5) : lin(.16, .18, .2), 0, 0, 0, 1, 1, .8, .4); for (const z of [-1, 1]) { const S = m + hw * z; const A = P.p(S, y + 1, z < 0 ? 0 : .97), B = P.p(S, y + 1, z < 0 ? .97 : 0); v.q(A, B, [B[0], yt, B[2]], [A[0], yt, A[2]], lin(.3, .3, .3), 0); } for (let j = 0; j <= 4; j++) { const S = lerp(m - hw, m + hw, j / 4); P.cx(g, S - .025, S + .025, y + 1, yt, .94, 1.0, C, 15, 25); } P.cx(g, m - hw, m + hw, yt - .06, yt, .94, 1.0, C, 15, 5); if (x === nf - 1) P.cx(g, m - hw - .05, m + hw + .05, yt, yt + .1, 0, 1.05, CLARO, 6); }
                    else { varanda(P, g, gg, m - hw, m + hw, y, 1.0, gTipo, est[7] < .6 ? ace : cor, 7); if (r() < .22) { let s = m - hw + .15; while (s < m + hw - .5) { const w2 = .25 + r() * .4, h = .4 + r() * .55, c = ROUPA[r() * 8 | 0]; const A = P.p(s, y + .92 - h, 1.12), B = P.p(s + w2, y + .92 - h, 1.13); g.q(A, B, [B[0], y + .92, B[2]], [A[0], y + .92, A[2]], c, 15); g.q(B, A, [A[0], y + .92, A[2]], [B[0], y + .92, B[2]], c, 15); s += w2 + .06; } } else if (r() < .3) { P.cx(g, m - hw + .15, m - hw + .75, y, y + .35, .3, .6, lin(.6, .3, .2), 15); P.cx(g, m - hw + .1, m - hw + .8, y + .35, y + .75, .25, .65, lin(.25, .4, .16), 3); } if (r() < .2) P.cx(g, m + hw - .5, m + hw - .1, y + 1.3, y + 1.9, .2, .28, lin(.85, .85, .85), 15); }
                } else if (t === 'P' || t === 'D') { // porta
                    const d = .28, C = st === 1 ? cx === CAIXI[0] ? CAIXI[est[2] < .5 ? 1 : 2] : cx : est[2] < .5 ? lin(.6, .6, .6) : CAIXI[2]; vaoJanela(P, g, v, s0, s1, a, b, { ...o, est: 0, pr: d, ban: .78, pin: 0, cx: C }); const yb = lerp(a, b, .76); if (st === 1) for (const [p0, p1] of [[s0 + .05, m - .02], [m + .02, s1 - .05]]) { P.f(g, p0, p1, a, yb, -d + .03, C, 15, .8, 1); P.cx(g, p0 + .1, p1 - .1, a + .2, lerp(a, yb, .45), -d + .03, -d + .055, esc3(C, 1.15), 15); P.cx(g, p0 + .1, p1 - .1, lerp(a, yb, .52), yb - .12, -d + .03, -d + .055, esc3(C, 1.15), 15); }
                    if (st === 0) { P.cx(g, s0 - .5, s1 + .5, b + .1, b + .26, 0, 1.3, CLARO, 6); P.cx(g, s0 - .3, s1 + .3, a - .5, a, 0, .35, PEDRA, 9); } if (t === 'P') placas && placas.num(P, s1 + .28, a + 1.7, i);
                } else if (t === 'A') { arcada(P, g, s0, s1, a, b); }
                else if (t === 'R') { P.f(g, s0, s1, a, b, -.15, lin(.72, .74, .76), 12, .8, .8); moldura(P, g, s0, s1, a, b, .15, .05, lin(.35, .36, .37), 15, 1); }
                else if (t === 'L') { lojaPerto(P, g, v, s0, s1, a, b, x, MARCA(x.n, x.t), placas); }
            }
            if (st === 1 && est[6] < .7 && !pat) { const p = P.p(.55, 0, .07); g.tubo(p[0], yl, p[2], tw - .3, .05, .05, lin(.5, .5, .48), 15, 6); }
        }
        if (!e.i) { g.q(P.p(L, top - .5, -.22), P.p(0, top - .5, -.22), P.p(0, tw, -.22), P.p(L, tw, -.22), esc3(cor, .7), 7); g.q(P.p(0, tw, .03), P.p(L, tw, .03), P.p(L, tw, -.24), P.p(0, tw, -.24), st === 4 ? lin(.6, .6, .6) : CLARO, 6); }
    }
    // telhado
    const [rv, rt] = e.r; if (e.i) { const ct = lin(.98, .95, .92, 1.0 + r() * .25), k2 = .85 + r() * .3; for (let q = 0; q < rt.length; q += 3) { const A = [0, 1, 2].map(j => { const k = rt[q + j] * 3; return [rv[k] / 100, top + rv[k + 2] / 100, rv[k + 1] / 100]; }), a = V3(...A[0]), n = V3(...A[1]).sub(a).cross(V3(...A[2]).sub(a)).normalize(); if (n.y < 0) n.negate(); const l = Math.hypot(n.x, n.z) || 1, ex = -n.z / l, ez = n.x / l, b0 = g.nv; for (const p of A) { const u = p[0] * ex + p[2] * ez, w = -(p[0] * n.x / l + p[2] * n.z / l) * 1.13; g.v(...p, n.x, n.y, n.z, ct[0] * k2, ct[1] * k2, ct[2] * k2, u, w, 8); } const c = (A[1][0] - A[0][0]) * (A[2][2] - A[0][2]) - (A[1][2] - A[0][2]) * (A[2][0] - A[0][0]); c < 0 ? g.i.push(b0, b0 + 1, b0 + 2) : g.i.push(b0, b0 + 2, b0 + 1); }
        if (perto) { // beirado e aguas-furtadas
            for (const w of ws) if (!w.nb && !w.ri && w.L > 1) { const P = new Parede(e, w.bx, w.bz, w.ax, w.az, G); g.q(P.p(-.3, top + .02, .42), P.p(-.3, top + .02, 0), P.p(w.L + .3, top + .02, 0), P.p(w.L + .3, top + .02, .42), lin(.7, .62, .55), 7); P.f(g, -.4, w.L + .4, top - .06, top + .03, .42, lin(.72, .38, .25), 8);
                if (st === 1 && w.L > 6 && e.a > 90 && est[8] < .55) { const nj = Math.floor((w.L - 2) / 4.6); for (let j = 0; j < nj; j++) { const c = (w.L - nj * 4.6) / 2 + 4.6 * (j + .5), o = -.75; vaoJanela(P, g, v, c - .42, c + .42, top + .55, top + 1.75, { cor: CLARO, cam: 7, cx, r, est: 0, pr: .01 + -o - .0, ban: .7 }); P.cx(g, c - .6, c - .42, top + .3, top + 1.95, -2.6, 0 + o + .8 - .75, CLARO, 7, 25); P.cx(g, c + .42, c + .6, top + .3, top + 1.95, -2.6, o + .05, CLARO, 7, 25); P.f(g, c - .6, c + .6, top + 1.75, top + 2.0, o + .05, CLARO, 7); g.q(P.p(c - .72, top + 1.95, o + .2), P.p(c, top + 2.4, o + .2), P.p(c, top + 2.4, -3), P.p(c - .72, top + 1.95, -3), ct, 8); g.q(P.p(c, top + 2.4, o + .2), P.p(c + .72, top + 1.95, o + .2), P.p(c + .72, top + 1.95, -3), P.p(c, top + 2.4, -3), ct, 8); P.f(g, c - .42, c + .42, top + .2, top + .55, o + .05, CLARO, 7); } } }
            const c0 = rt.length ? rt[0] * 3 : 0; const x = rv[c0] / 100, z = rv[c0 + 1] / 100; if (r() < .8) { g.caixa(x * .8 + e.p[0][0] / 500, top, z * .8 + e.p[0][1] / 500, .8, 2.2, .5, r() * 3, cor, 7); }
        } } else { const b0 = g.nv, ck = lin(.62, .60, .57, .9 + r() * .4); for (let q = 0; q < rv.length; q += 2) g.v(rv[q] / 100, top - .5, rv[q + 1] / 100, 0, 1, 0, ...ck, rv[q] / 100, rv[q + 1] / 100, 6); for (let q = 0; q < rt.length; q += 3) { const X = j => rv[rt[q + j] * 2], Y = j => rv[rt[q + j] * 2 + 1], c = (X(1) - X(0)) * (Y(2) - Y(0)) - (Y(1) - Y(0)) * (X(2) - X(0)); c < 0 ? g.i.push(b0 + rt[q], b0 + rt[q + 1], b0 + rt[q + 2]) : g.i.push(b0 + rt[q], b0 + rt[q + 2], b0 + rt[q + 1]); }
        if (e.a > 120 && st !== 5) { let cx0 = 0, cz0 = 0; const t = (r() * rt.length / 3 | 0) * 3; for (let j = 0; j < 3; j++) { cx0 += rv[rt[t + j] * 2] / 300; cz0 += rv[rt[t + j] * 2 + 1] / 300; } const w0 = ws[0], an = Math.atan2(-(w0.az - w0.bz), w0.ax - w0.bx); if (st !== 4) g.caixa(cx0, top - .5, cz0, 3.2, 2.9, 2.6, an, esc3(cor, .95), 7, 31); else g.caixa(cx0, top - .5, cz0, 2.6, 1.6, 2, an, lin(.7, .72, .73), 12, 31); if (perto && st !== 4) for (let j = 0; j < 5; j++) { const t = (r() * rt.length / 3 | 0) * 3, k = [0, 1, 2].map(j => r() + .1), s = k[0] + k[1] + k[2], x = [0, 1, 2].reduce((q, j) => q + rv[rt[t + j] * 2] / 100 * k[j] / s, 0), z = [0, 1, 2].reduce((q, j) => q + rv[rt[t + j] * 2 + 1] / 100 * k[j] / s, 0); if (j < 2) g.tubo(x, top - .5, z, top + 2.2, .025, .02, [.4, .4, .4], 15, 5), g.caixa(x, top + 1.9, z, 1.3, .03, .03, r() * 3, [.4, .4, .4], 15); else g.caixa(x, top - .5, z, .9, .8, .7, an, lin(.8, .8, .78), 12, 31); } } }
}
/** Arco da Rua Augusta: feito a mao sobre a planta real (eixo da rua, 30 m) */
function arcoAugusta(e, g) {
    const p = e.p[0]; let x = 0, z = 0; for (let k = 0; k < p.length; k += 2) { x += p[k] / 100; z += p[k + 1] / 100; } x /= p.length / 2; z /= p.length / 2; const y = altura(x, z + 14) - .1, an = -Math.atan2(5.54, 17.9) * -1, c = Math.cos(an), s = Math.sin(an); x = 58.9; z = 283; e.top = y + 30; e.gh = e.gh || p.map(() => y);
    const B = (cx, y0, cz, sx, sy, sz, k = 1) => g.caixa(x + cx * c + cz * s, y + y0, z - cx * s + cz * c, sx, sy, sz, an, esc3(PEDRA, k), 9), T = (cx, y0, cz, y1, r0, r1, col = PEDRA, n = 12) => g.tubo(x + cx * c + cz * s, y + y0, z - cx * s + cz * c, y + y1, r0, r1, col, 9, n), P = (a, h, b) => [x + a * c + b * s, y + h, z - a * s + b * c];
    B(0, -.6, 0, 19, .64, 20, .8); const D = 6.5, R0 = 3.6, hy = 9.5; for (const q of [-1, 1]) { B(q * 6.5, 0, 0, 5.8, 15.2, D); for (const o of [4.6, 8.3]) { B(q * o, 0, D / 2 + .7, 1.5, 2.2, 1.5); T(q * o, 2.2, D / 2 + .75, 13, .58, .5); B(q * o, 13, D / 2 + .7, 1.5, .9, 1.5); T(q * o, 15.9, D / 2 + .7, 17.8, .5, .3); T(q * o, 17.8, D / 2 + .7, 18.3, .22, .2); } }
    const n = 14; for (let i = 0; i < n; i++) { const t0 = PI * i / n, t1 = PI * (i + 1) / n, a0 = -Math.cos(t0) * R0, a1 = -Math.cos(t1) * R0, h0 = hy + Math.sin(t0) * R0, h1 = hy + Math.sin(t1) * R0; for (const w of [D / 2, -D / 2]) { const A = [P(a0, h0, w), P(a1, h1, w), P(a1, 15.2, w), P(a0, 15.2, w)]; g.q(...(w > 0 ? A : A.reverse()), PEDRA, 9); } g.q(P(a0, h0, D / 2), P(a0, h0, -D / 2), P(a1, h1, -D / 2), P(a1, h1, D / 2), esc3(PEDRA, .7), 9); }
    B(0, 15, .3, 19.6, 1.1, D + 1.6, 1.05); B(0, 16.1, 0, 17.6, 5.2, D - .6); B(0, 21.3, 0, 18.4, .7, D + .4, 1.05); B(0, 17.4, D / 2 - .25, 8.6, 2.6, .1, .62); B(0, 22, 0, 6.4, 1.8, 3.4); T(0, 23.8, 0, 27.4, 1.0, .55); T(0, 27.2, 0, 28.4, .62, .4); T(0, 28.4, 0, 29.3, .33, .3); for (const q of [-1, 1]) { T(q * 2.2, 23.8, .3, 26, .7, .45); T(q * 2.2, 26, .3, 26.7, .28, .25); T(q * 2.9, 24.6, .3, 25, .2, .9); B(q * 7.4, 22, 0, 2.2, 1.2, 2.2); }
}
/** arcada de pedra (Terreiro do Paco): pilares, arco redondo e galeria funda com fundo iluminado */
function arcada(P, g, s0, s1, a, b) {
    const m = (s0 + s1) / 2, R0 = (s1 - s0) / 2, yc = b - R0, n = 10, D = -3.6, K = lin(.86, .74, .52); for (let i = 0; i < n; i++) { const t0 = PI * i / n, t1 = PI * (i + 1) / n, x0 = m - Math.cos(t0) * R0, x1 = m - Math.cos(t1) * R0, h0 = yc + Math.sin(t0) * R0, h1 = yc + Math.sin(t1) * R0; g.q(P.p(x0, h0, 0), P.p(x1, h1, 0), P.p(x1, b, 0), P.p(x0, b, 0), PEDRA, 9, x0, h0, x1, b); g.q(P.p(x0, h0, 0), P.p(x0, h0, -.7), P.p(x1, h1, -.7), P.p(x1, h1, 0), esc3(PEDRA, .75), 9);
        const e0 = R0 + .2, X0 = m - Math.cos(t0) * e0, X1 = m - Math.cos(t1) * e0, H0 = yc + Math.sin(t0) * e0, H1 = yc + Math.sin(t1) * e0; g.q(P.p(x0, h0, .05), P.p(x1, h1, .05), P.p(X1, H1, .05), P.p(X0, H0, .05), esc3(PEDRA, 1.08), 9); g.q(P.p(X1, H1, 0), P.p(X0, H0, 0), P.p(X0, H0, .05), P.p(X1, H1, .05), PEDRA, 9); }
    g.q(P.p(s0, a, -.0), P.p(s0, a, -.7), P.p(s0, yc, -.7), P.p(s0, yc, 0), esc3(PEDRA, .8), 9); g.q(P.p(s1, a, -.7), P.p(s1, a, 0), P.p(s1, yc, 0), P.p(s1, yc, -.7), esc3(PEDRA, .8), 9);
    P.f(g, s0 - .6, s1 + .6, a, b + .3, D, K, 7, .55, .4); P.f(g, m - .7, m + .7, a, a + 3.1, D + .03, lin(.20, .13, .08), 15, .7, .7); P.cx(g, s0 - .1, s0 + .02, yc - .12, yc + .06, 0, .09, PEDRA, 9); P.cx(g, s1 - .02, s1 + .1, yc - .12, yc + .06, 0, .09, PEDRA, 9); g.q(P.p(s0 - .6, a, 0), P.p(s1 + .6, a, 0), P.p(s1 + .6, a, D), P.p(s0 - .6, a, D), esc3(PEDRA, .6), 13); g.q(P.p(s0 - .6, b + .3, D), P.p(s1 + .6, b + .3, D), P.p(s1 + .6, b + .3, -.02), P.p(s0 - .6, b + .3, -.02), esc3(K, .5), 7);
}
const _mc = {}; function MARCA(n, t) { const k = n.toLowerCase(), q = [['pingo doce', '#ffffff', '#3d9b35'], ['continente', '#e2001a', '#ffffff'], ['lidl', '#0050aa', '#ffe500'], ['minipreço', '#e2001a', '#ffffff'], ['mcdonald', '#264f36', '#ffc72c'], ['galp', '#ff6a00', '#ffffff'], ['repsol', '#ff8200', '#ffffff'], ['bp', '#00914c', '#ffe600'], ['millennium', '#d1005d', '#ffffff'], ['caixa geral', '#0069b4', '#ffffff'], ['santander', '#ec0000', '#ffffff'], ['novo banco', '#ffffff', '#008a5e'], ['bpi', '#ff6900', '#ffffff'], ['ctt', '#df0024', '#ffffff'], ['starbucks', '#006241', '#ffffff'], ['burger king', '#502314', '#f5ebdc'], ['zara', '#111111', '#ffffff'], ['h&m', '#ffffff', '#cc071e'], ['auchan', '#e2001a', '#ffffff'], ['worten', '#e2001a', '#ffffff']].find(q => k.includes(q[0])); if (q) return { f: q[1], l: q[2], t: hex(q[1]) }; const T = { farmacia: ['#0b7a3e', '#ffffff'], cafe: ['#5a2f1b', '#f6e7c8'], pastelaria: ['#7a3b1e', '#fbeed2'], restaurante: ['#7c1f1d', '#f8ead0'], bar: ['#1d1d1f', '#f2c14e'], banco: ['#12406e', '#ffffff'], supermercado: ['#2f7d32', '#ffffff'], correios: ['#d0021b', '#ffffff'], clinica: ['#e9f3f5', '#1c6d86'] }[t]; let h = 0; for (const c of n) h = h * 31 + c.charCodeAt(0) >>> 0; const F = [['#23324a', '#f3ead7'], ['#efe8da', '#2b2b2b'], ['#3a4a3a', '#efe6cf'], ['#6b2430', '#f6eadb'], ['#1f1f22', '#e8e4da'], ['#24555b', '#ffffff'], ['#d9c7a3', '#3b2b1b']]; const c = T || F[h % F.length]; return { f: c[0], l: c[1], t: hex(c[0]) }; }
class Placas { // atlas de letreiros por bloco (do tamanho preciso, para nao engasgar)
    constructor(nl = 72) { this.c = document.createElement('canvas'); this.c.width = 1024; this.H = this.c.height = nl <= 12 ? 512 : nl <= 28 ? 1024 : 2048; this.mx = (this.H - 128) / 32; this.x = this.c.getContext('2d'); this.n = 0; this.m = 0; this.g = new Malha(); }
    loja(P, s, w, y, l, b) { if (this.n >= this.mx) return; const r = this.n++, X = r % 2 * 512, Y = (r >> 1) * 64, x = this.x, W = Math.min(7, Math.max(w + 1.3, 3.4)), h = W / 6; x.fillStyle = b.f; x.fillRect(X, Y, 512, 64); x.fillStyle = b.l; x.textAlign = 'center'; x.textBaseline = 'middle'; let f = 46; const t = l.n, cat = categoriaLoja(l), fonte = { cafe: 'Georgia', restaurante: 'Georgia', joalharia: 'Times New Roman', farmacia: 'Arial', supermercado: 'Arial', banco: 'Helvetica Neue, Arial', roupa: 'Trebuchet MS', livros: 'Georgia', eletronica: 'Arial' }[cat] || ['Georgia', 'Arial', 'Trebuchet MS'][t.length % 3]; x.strokeStyle = b.l; x.lineWidth = 3; x.strokeRect(X + 5, Y + 5, 502, 54); do x.font = `${cat === 'joalharia' || cat === 'roupa' ? '500' : '700'} ${f}px ${fonte}`; while (x.measureText(t).width > 470 && (f -= 2) > 14); x.fillText(t, X + 256, Y + 30); const sub0 = { cafe: 'CAFÉ · PASTELARIA', restaurante: 'RESTAURANTE', farmacia: 'FARMÁCIA', supermercado: 'SUPERMERCADO', banco: 'BANCO', joalharia: 'OURIVESARIA', roupa: 'MODA', livros: 'LIVRARIA' }[cat], sub = (l.t || '').includes('|') ? l.t.split('|')[1].toUpperCase() : l.t === 'bar' ? 'BAR' : sub0; if (sub && f >= 26) { x.font = '600 13px Arial'; x.globalAlpha = .85; x.fillText(sub, X + 256, Y + 52); x.globalAlpha = 1; } const s0 = clamp(s - W / 2, .1, P.L - W - .1), s1 = s0 + W, u = X / 1024, v = 1 - (Y + 64) / this.H; this.g.q(P.p(s0, y, .16), P.p(s1, y, .16), P.p(s1, y + h, .16), P.p(s0, y + h, .16), [1, 1, 1], 0, u + .002, v + 2 / this.H, u + .498, v + 62 / this.H); const c = b.t; P.cx(this.cx, s0 - .02, s1 + .02, y - .02, y + h + .02, 0, .12, esc3(c, .8), 15);
        if (l.t === 'farmacia') { const a = P.p(s1 + .3, y - .1, .7); this.cx.caixa(a[0], a[1], a[2], .10, .7, .7, Math.atan2(-P.dz, P.dx), lin(.05, .8, .25), 15); } }
    num(P, s, y, i) { if (this.m >= 60) return; const r = this.m++, X = (r % 15) * 64, Y = this.H - 128 + (r / 15 | 0) * 32, x = this.x; x.fillStyle = '#f4f1e8'; x.fillRect(X, Y, 62, 31); x.strokeStyle = '#25518f'; x.lineWidth = 2; x.strokeRect(X + 2, Y + 2, 58, 27); x.fillStyle = '#1d3f73'; x.font = 'bold 21px Georgia'; x.textAlign = 'center'; x.textBaseline = 'middle'; x.fillText(String(this.no || 1 + (i * 7) % 130), X + 31, Y + 17); const u = X / 1024, v = 1 - (Y + 31) / this.H; this.g.q(P.p(s, y, .025), P.p(s + .3, y, .025), P.p(s + .3, y + .15, .025), P.p(s, y + .15, .025), [1, 1, 1], 0, u, v, u + .0605, v + 31 / this.H); }
}
function fazEdificiosLonge() {
    matPr = matPr || matMundo(false); matVid = matVid || (() => { const m = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: .07, metalness: .25, envMapIntensity: 1.5 }); m.shadowSide = THREE.DoubleSide; return m; })();
    const B = new Map(); M.ed.forEach((e, i) => { let x = 0, z = 0; const p = e.p[0]; for (let k = 0; k < p.length; k += 2) { x += p[k]; z += p[k + 1]; } x /= p.length * 50; z /= p.length * 50; const k = Math.floor(x / 80) + ',' + Math.floor(z / 80); let b = B.get(k); if (!b) B.set(k, b = { ed: [], x: 0, z: 0 }); b.ed.push(i); b.x += x; b.z += z; b.lojas = (b.lojas || 0) + (e.lj ? e.lj.length : 0); });
    for (const b of B.values()) { b.x /= b.ed.length; b.z /= b.ed.length; b.t = 0; blocosEd.push(b); }
    matVid.userData.forte = 1; fazSilhuetas();
}
/** a cidade toda em volumes simples (paredes com janelas desenhadas pela placa grafica e telhado real): e o que se ve ao longe */
let matSil; function fazMatSil() {
    const m = new THREE.MeshLambertMaterial({ vertexColors: true }); m.onBeforeCompile = s => { s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vQ; varying float vN;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvec4 qw = vec4(position, 1.);\n#ifdef USE_INSTANCING\nqw = instanceMatrix * qw; vec3 nq = mat3(instanceMatrix) * normal; nq = normalize(nq);\n#else\nvec3 nq = normal;\n#endif\nvQ = vec3(dot(qw.xz, vec2(-nq.z, nq.x)), qw.y, length(qw.xz - cameraPosition.xz)); vN = abs(nq.y);');
        s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nvarying vec3 vQ; varying float vN;').replace('#include <color_fragment>', `#include <color_fragment>
if (vN < .4) { vec2 c = vec2(vQ.x / 2.9, vQ.y / 3.1), f = fract(c); vec2 i = floor(c); float h = fract(sin(dot(i, vec2(12.9, 78.2))) * 43758.5); float b = 1. - smoothstep(500., 1500., vQ.z); float w = step(.29, f.x) * step(f.x, .71) * step(.24, f.y) * step(f.y, .80); diffuseColor.rgb *= mix(.80, mix(1., .22 + .5 * step(.72, h), w), b); }`); }; m.customProgramCacheKey = () => 'sil'; return m;
}
const corSil = (e, i) => { let c = null; if (/^#[0-9a-f]{6}$/i.test(e.c)) { c = hex(e.c, 1.25); if (Math.max(...c) < .12) c = null; } const r = semente(i * 31 + 7); return c || hex(PAL[e.s][r() * PAL[e.s].length | 0]); };
function fazSilhuetas() {
    matSil = matSil || fazMatSil(); for (const b of blocosEd) {
        const p = [], n = [], c = [], ix = []; for (const i of b.ed) { const e = M.ed[i]; if (/^Arco do Triunfo/.test(e.nm) || e.ty === 'roof') continue; const P0 = e.p[0]; if (!e.gh) { e.gh = []; for (let k = 0; k < P0.length; k += 2) e.gh.push(relevo(P0[k] / 100, P0[k + 1] / 100)); } const gm = e.gh.reduce((a, b) => a + b, 0) / e.gh.length, top = gm + e.h, y0 = Math.min(...e.gh) - .5, C = corSil(e, i).map(v => clamp(v * .78, 0, 1) * 255); let vi = 0;
            for (const r of e.p) for (let k = 0, N = r.length / 2; k < N; k++) { const a = k * 2, q = ((k + 1) % N) * 2, nb = e.v[vi++], ax = r[a] / 100, az = r[a + 1] / 100, bx = r[q] / 100, bz = r[q + 1] / 100, L = Math.hypot(ax - bx, az - bz); if (L < .4) continue; const y = nb > 0 ? Math.max(y0, gm + nb - 1.2) : y0; if (y > top - .3) continue; const nx = -(az - bz) / L * 127, nz = (ax - bx) / L * 127, v = p.length / 3; p.push(bx, y, bz, ax, y, az, ax, top, az, bx, top, bz); for (let j = 0; j < 4; j++) { n.push(nx, 0, nz); const s = j < 2 ? .8 : 1; c.push(C[0] * s, C[1] * s, C[2] * s); } ix.push(v, v + 1, v + 2, v, v + 2, v + 3); }
            const [rv, rt] = e.r, d = e.i ? 3 : 2, v = p.length / 3, T = e.i ? [104, 50, 32] : [84, 79, 73]; for (let k = 0; k < rv.length; k += d) { p.push(rv[k] / 100, top + (e.i ? rv[k + 2] / 100 : 0), rv[k + 1] / 100); n.push(0, 127, 0); c.push(...T); } for (let k = 0; k < rt.length; k += 3) { const A = rt[k] * d, B = rt[k + 1] * d, D = rt[k + 2] * d, w = (rv[B] - rv[A]) * (rv[D + 1] - rv[A + 1]) - (rv[B + 1] - rv[A + 1]) * (rv[D] - rv[A]); w < 0 ? ix.push(v + rt[k], v + rt[k + 1], v + rt[k + 2]) : ix.push(v + rt[k], v + rt[k + 2], v + rt[k + 1]); } }
        const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.setAttribute('normal', new THREE.BufferAttribute(new Int8Array(n), 3, true)); g.setAttribute('color', new THREE.BufferAttribute(new Uint8Array(c), 3, true)); g.setIndex(ix); b.ex = new THREE.Mesh(g, matSil); b.ex.matrixAutoUpdate = false; b.ex.visible = false; mundo.add(b.ex); b.vis = 0; b.d = 1e9; if (!ix.length) b.nada = true;
    }
}
const larga = g => { g.traverse(o => { o.geometry && o.geometry.dispose(); if (o.userData.t) { o.material.map.dispose(); o.material.dispose(); } }); mundo.remove(g); };
/** decide o que cada bloco mostra e vai construindo o que falta, aos poucos, para nao dar solavancos */
let obra = null, sombraSuja = true; function verEdificios(cx, cz, ms) {
    const D = Q.det, Z = camM > 1 ? 1.6 : 1; let me = null, mt = '', mp = 1e9; for (const b of blocosEd) {
        const d = b.d = Math.max(0, Math.hypot(b.x - cx, b.z - cz) - 40), v = veBloco(b, d), h = v && b.hi && d < D * 1.25, l = v && !h && b.lo && d < Q.ver * Z; if (b.hi) b.hi.visible = !!h; if (b.lo) b.lo.visible = !!l; b.ex.visible = v && !h && !l;
        if (b.hi && d > D * 1.9 + 25) { larga(b.hi); b.hi = null; sombraSuja = true; } if (b.lo && d > Q.ver * 1.7) { larga(b.lo); b.lo = null; }
        if (obra && obra.b === b) continue; if (!b.hi && d < D) { const s = d - Math.min(20, (b.lojas || 0)) + (b.lo ? 0 : -30) + (v ? 0 : 60); if (s < mp) { mp = s; me = b; mt = 'hi'; } } else if (!b.lo && !b.hi && d < Q.ver) { const s = d + 20 + (v ? 0 : 300); if (s < mp) { mp = s; me = b; mt = 'lo'; } }
    }
    if (!obra) { if (!me) return false; obra = { b: me, t: mt, i: 0, g: new Malha(), v: new Malha(), gg: mt === 'hi' ? new Malha() : null, p: mt === 'hi' ? new Placas(me.lojas) : null, w: new Vitrine() }; if (obra.p) obra.p.cx = obra.g; }
    const t0 = performance.now(), o = obra, hi = o.t === 'hi'; vitr = o.w; while (o.i < o.b.ed.length && performance.now() - t0 < ms) { const i = o.b.ed[o.i++], e = M.ed[i]; if (hi) o.p.no = (e.pt && e.pt[0] && e.pt[0][2]) || 0; fazEdificio(e, i, o.g, o.v, o.gg, hi, o.p); }
    if (o.i >= o.b.ed.length) { const h = new THREE.Group(); if (o.g.nv) h.add(o.g.mesh(matPr)); if (o.v.nv) h.add(o.v.mesh(matVid, false)); if (o.w.nv) h.add(o.w.mesh()); if (hi) { if (o.gg.nv) h.add(o.gg.mesh(matGrade(), false)); if (o.p.g.nv) { const t = new THREE.CanvasTexture(o.p.c); t.encoding = THREE.sRGBEncoding; t.anisotropy = 4; const m = o.p.g.mesh(new THREE.MeshLambertMaterial({ map: t, emissive: 0xffffff, emissiveMap: t, emissiveIntensity: .25 }), false); m.geometry.setAttribute('uv', m.geometry.attributes.uvm); m.userData.t = 1; h.add(m); } } h.matrixAutoUpdate = false; h.visible = false; mundo.add(h); if (hi) { o.b.hi = h; sombraSuja = true; if (o.b.lo) { larga(o.b.lo); o.b.lo = null; } } else o.b.lo = h; obra = null; } return true;
}
