"use strict";
// ------------------------------------------------------------------ utilidades
const $ = i => document.getElementById(i), PI = Math.PI, clamp = (v, a, b) => v < a ? a : v > b ? b : v, lerp = (a, b, t) => a + (b - a) * t;
const suave = (a, b, x) => { x = clamp((x - a) / (b - a), 0, 1); return x * x * (3 - 2 * x); };
const angDif = (a, b) => { let d = (a - b) % (2 * PI); if (d > PI) d -= 2 * PI; if (d < -PI) d += 2 * PI; return d; };
function semente(n) { let s = (n * 2654435761) >>> 0 || 1; return () => { s ^= s << 13; s >>>= 0; s ^= s >>> 17; s ^= s << 5; s >>>= 0; return s / 4294967296; }; }
const b64bin = s => { const b = atob(s), a = new Uint8Array(b.length); for (let i = 0; i < b.length; i++) a[i] = b.charCodeAt(i); return a; };
const inf = s => fflate.inflateSync(b64bin(s));
const i16 = s => { const u = inf(s); return new Int16Array(u.buffer, u.byteOffset, u.byteLength >> 1); }, u16 = s => { const u = inf(s); return new Uint16Array(u.buffer, u.byteOffset, u.byteLength >> 1); };
const V3 = (x, y, z) => new THREE.Vector3(x, y, z);
const QS = new URLSearchParams(location.search);
// ------------------------------------------------------------------ qualidade
const QUAL = { // esc = resolucao; som = mapa de sombras; det = distancia do detalhe dos predios; ver = distancia dos predios inteiros; esp = de quantas em quantas imagens se atualiza um espelho; leve = materiais simples e sombras paradas
    baixa: { esc: .8, som: 1024, raio: 46, det: 48, ver: 330, arv: 36, esp: 2, tr: 22, pe: 30, leve: true },
    media: { esc: .85, som: 1536, raio: 58, det: 95, ver: 460, arv: 78, esp: 1, tr: 26, pe: 36 },
    alta: { esc: 1, som: 2048, raio: 80, det: 130, ver: 700, arv: 110, esp: 1, tr: 32, pe: 44 },
    ultra: { esc: 1.5, som: 4096, raio: 110, det: 200, ver: 1000, arv: 170, esp: 1, tr: 42, pe: 56 }
};
let qNome = 'media', Q = QUAL.media, qAuto = true;
// ------------------------------------------------------------------ cena
const canvas = $('c');
// pedra, reboco e folhas nao fazem espelho com o sol baixo: corta o brilho das superficies asperas (evitava-se mal: ficava tudo branco contra o sol)
THREE.ShaderChunk.lights_fragment_end += `
#if defined( STANDARD )
{ float rg = roughnessFactor; float kb = 1. - .94 * smoothstep(.35, .8, rg); reflectedLight.directSpecular = min(reflectedLight.directSpecular * kb, vec3(2.2)); reflectedLight.indirectSpecular *= mix(1., .45, smoothstep(.5, .9, rg)); }
#endif
`;
const R = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance', preserveDrawingBuffer: QS.has('teste') });
R.outputEncoding = THREE.sRGBEncoding; R.toneMapping = THREE.ACESFilmicToneMapping; R.toneMappingExposure = 1.06;
R.shadowMap.enabled = true; R.shadowMap.type = THREE.PCFSoftShadowMap;
const cena = new THREE.Scene(), cam = new THREE.PerspectiveCamera(62, 1, .08, 9000);
const SOL = V3(Math.cos(.95) * Math.cos(.44), Math.sin(.44), Math.sin(.95) * Math.cos(.44)).normalize(); // sol baixo de fim de tarde (~25 graus): sombras longas
const NEVOA = new THREE.Color(.90, .74, .60); cena.fog = new THREE.Fog(NEVOA, 90, 4600); // nevoa dourada, nao azul lavado
const sol = new THREE.DirectionalLight(0xffb877, 3.1); sol.castShadow = true; sol.shadow.bias = -.00025; sol.shadow.normalBias = .035; cena.add(sol, sol.target);
const amb = new THREE.HemisphereLight(0xc3d2e8, 0x8a6a4e, .48); cena.add(amb);
// ------------------------------------------------------------------ texturas em camadas
const NCAM = 16; let texCor, texRel, texAO, ambiente;
const img = src => new Promise((ok, no) => { const i = new Image(); i.onload = () => ok(i); i.onerror = no; i.src = src; });
async function camadas(pref) {
    const L = 512, d = new Uint8Array(L * L * 4 * NCAM), c = document.createElement('canvas'); c.width = c.height = L; const g = c.getContext('2d', { willReadFrequently: true });
    const im = await Promise.all([...Array(NCAM).keys()].map(i => img(TEX[pref + i + '.webp'])));
    im.forEach((q, i) => { g.drawImage(q, 0, 0, L, L); d.set(g.getImageData(0, 0, L, L).data, i * L * L * 4); });
    const t = new THREE.DataTexture2DArray(d, L, L, NCAM); t.format = THREE.RGBAFormat; t.type = THREE.UnsignedByteType; t.wrapS = t.wrapT = THREE.RepeatWrapping;
    t.magFilter = THREE.LinearFilter; t.minFilter = THREE.LinearMipmapLinearFilter; t.generateMipmaps = true; t.anisotropy = 8; t.needsUpdate = true; return t;
}
const U = { tCor: { value: null }, tRel: { value: null }, tAO: { value: null }, lim: { value: new THREE.Vector4() }, tempo: { value: 0 } };
{ const N = 64, d = new Uint8Array(N * N * 4), r = semente(41); for (let i = 0; i < N * N; i++) { d[i * 4] = d[i * 4 + 1] = d[i * 4 + 2] = r() * 255; d[i * 4 + 3] = 255; } const t = new THREE.DataTexture(d, N, N, THREE.RGBAFormat); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.magFilter = t.minFilter = THREE.LinearFilter; t.needsUpdate = true; U.tRui = { value: t }; }
//            asf  par   calc relva terra laje betao reb  telha pedra azul  verde chapa lajes terra2 liso
const ESC = [3.6, 1.5, 1.25, 2.6, 4.0, 2.4, 3.2, 3.4, 1.9, 2.4, .56, .46, 1.6, 2.6, 3.0, 2.5], FNOR = [.55, 1.1, .8, .8, .8, .7, .5, .55, 1.3, .6, .5, .5, 1, .8, 1, .3], RUG = [.86, .72, .74, .97, .97, .85, .85, .93, .82, .66, .28, .28, .42, .74, 1, .7];
const gl = a => a.map(v => Number(v).toFixed(3)).join(',');
/** material unico do mundo: atributo "cam" escolhe a camada da textura; uv em metros; color = tinta (com sombra de contacto) */
function matMundo(chao, op = {}, leve = false) {
    const m = leve ? new THREE.MeshPhongMaterial(Object.assign({ vertexColors: true, shininess: 14, specular: 0x0b0a09 }, op)) : new THREE.MeshStandardMaterial(Object.assign({ vertexColors: true, roughness: 1, metalness: 0, envMapIntensity: chao ? .32 : .45 }, op));
    m.defines = { ...(m.defines || {}), ...(chao ? { CHAO: 1 } : {}), ...(leve ? { LEVE: 1 } : {}) };
    m.onBeforeCompile = s => {
        Object.assign(s.uniforms, U);
        s.vertexShader = s.vertexShader.replace('#include <common>', `#include <common>
attribute float cam; varying float vCam; varying vec2 vMt; varying vec3 vW; ${chao ? '' : 'attribute vec2 uvm;'}`).replace('#include <begin_vertex>', `#include <begin_vertex>
vCam = cam; vW = (modelMatrix * vec4(position,1.)).xyz; vMt = ${chao ? 'vW.xz' : 'uvm'};`);
        s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
precision highp sampler2DArray; uniform sampler2DArray tCor, tRel; uniform sampler2D tAO; uniform vec4 lim; varying float vCam; varying vec2 vMt; varying vec3 vW;
const float ESC[16] = float[16](${gl(ESC)}); const float FNOR[16] = float[16](${gl(FNOR)}); const float RUG[16] = float[16](${gl(RUG)});
float hsh(vec2 p){ return fract(sin(dot(p, vec2(12.9898,78.233)))*43758.5453); }
uniform sampler2D tRui; float rui(vec2 p){ return texture2D(tRui, p / 64.).r; }
float gRug = 1., gBri = 1.; vec3 gRel = vec3(0,0,1);`)
            .replace('#include <map_fragment>', `
int L = int(vCam + .5); vec2 uv0 = vMt / ESC[L]; vec4 tx = texture(tCor, vec3(uv0, float(L)));
#ifdef LEVE
vec3 rl = vec3(.5, .5, 1.);
#else
vec3 rl = texture(tRel, vec3(uv0, float(L))).xyz;
#endif
float n1 = rui(vMt * .06), n2 = rui(vMt * .37 + 9.);
#if defined(CHAO) && !defined(LEVE)
if (L==0 || L==3 || L==4 || L==14 || L==6) { vec2 u2 = uv0.yx * .37 + .31; tx = mix(tx, texture(tCor, vec3(u2, float(L))), .45); rl = mix(rl, texture(tRel, vec3(u2, float(L))).xyz, .3); }
#endif
vec3 al = tx.rgb * tx.rgb * (tx.rgb * .3 + .7);
#ifdef CHAO
vec4 ao = texture2D(tAO, (vW.xz - lim.xy) / lim.zw);
if (L==0) { al *= 1.75; al *= mix(.74, 1.16, n1) * mix(.90, 1.08, n2); al *= 1. - .30 * smoothstep(.62,.9, rui(vMt*vec2(.11,.13)+40.)) * step(.5, n2); al = mix(al, al * vec3(1.32,1.24,1.10), ao.b * .8); }
else if (L==3) { al = mix(al, vec3(dot(al, vec3(.3,.6,.1))) * vec3(1.05,.98,.62), .52); al *= mix(vec3(.60,.72,.58), vec3(1.30,1.02,.85), smoothstep(.25,.85, n1*.6+n2*.4)); }
else al *= mix(.86, 1.1, n1*.5+n2*.5);
al *= mix(.42, 1., ao.r);
#else
if (L==11) al = mix(al, vec3(dot(al, vec3(.3,.6,.1))) * vec3(.9,1.05,.95), .55) * .8;
if (L==10) al = mix(al, vec3(dot(al, vec3(.3,.6,.1))), .25);
if (L==7||L==6||L==9||L==15) al *= mix(.88, 1.06, n2) * (1. - .16 * smoothstep(.55,.95, rui(vec2(vMt.x*1.3, vMt.y*.10)+3.)));
#endif
diffuseColor.rgb *= al; gRel = (rl * 2. - 1.) * vec3(vec2(FNOR[L]), 1.); gRug = RUG[L] * mix(1.08, .90, tx.g);`)
            .replace('#include <roughnessmap_fragment>', 'float roughnessFactor = clamp(roughness * gRug, .05, 1.);')
            .replace('#include <normal_fragment_maps>', leve ? '' : `{ vec3 q0 = dFdx(-vViewPosition), q1 = dFdy(-vViewPosition); vec2 s0 = dFdx(vMt), s1 = dFdy(vMt); vec3 N = normal;
vec3 a1 = cross(q1, N), a0 = cross(N, q0); vec3 T = a1 * s0.x + a0 * s1.x, B = a1 * s0.y + a0 * s1.y; float dt = max(dot(T,T), dot(B,B)); float es = dt == 0. ? 0. : inversesqrt(dt);
${chao ? 'es = -es; T *= -1.; B *= 1.;' : ''}
float lj = 1. - smoothstep(25., 110., length(vViewPosition)); normal = normalize(T * (gRel.x * es * lj * ${chao ? '-1.' : '1.'}) + B * (gRel.y * es * lj * ${chao ? '1.' : '1.'}) + N * max(gRel.z, .3)); }`);
        const li = THREE.ShaderChunk.lights_fragment_begin; let k = li.indexOf('NUM_DIR_LIGHTS ; i') < 0 ? li.indexOf('NUM_DIR_LIGHTS;') : li.indexOf('NUM_DIR_LIGHTS ; i'); if (k < 0) k = li.indexOf('NUM_DIR_LIGHTS');
        k = li.indexOf('RE_Direct( directLight', k);
        if (chao) s.fragmentShader = s.fragmentShader.replace('#include <lights_fragment_begin>', li.slice(0, k) + 'directLight.color *= mix(1., ao.g, smoothstep(raioS*.75, raioS*.95, length(vW.xz-centroS)));\n' + li.slice(k)).replace('varying vec3 vW;', 'varying vec3 vW; uniform float raioS; uniform vec2 centroS;');
        if (leve) s.fragmentShader = s.fragmentShader.replace('#include <lights_fragment_end>', `#include <lights_fragment_end>
{ vec3 nw = inverseTransformDirection(normal, viewMatrix); reflectedLight.indirectDiffuse += diffuseColor.rgb * mix(vec3(.20,.155,.12), vec3(.36,.40,.47), nw.y * .5 + .5) * ${chao ? '.42' : '.85'}; }`);
        s.uniforms.raioS = U.raioS; s.uniforms.centroS = U.centroS;
    };
    m.shadowSide = THREE.DoubleSide; m.customProgramCacheKey = () => 'mundo' + (chao ? 1 : 0) + (leve ? 'L' : '') + JSON.stringify(op);
    if (!leve) { m.userData.leve = matMundo(chao, op, true); m.userData.leve.userData.cheio = m; } return Q.leve && !leve ? m.userData.leve : m;
}
/** troca todos os materiais do mundo entre a versao completa e a leve quando muda a qualidade */
function trocaMateriais() { const f = m => Q.leve ? m.userData.leve || m : m.userData.cheio || m; matCh = matCh && f(matCh); matPr = matPr && f(matPr); mundo.traverse(o => { if (o.isMesh && !Array.isArray(o.material)) o.material = f(o.material); }); }
U.raioS = { value: 60 }; U.centroS = { value: new THREE.Vector2() };
// ------------------------------------------------------------------ construtor de malhas
class Malha {
    constructor() { this.p = []; this.n = []; this.c = []; this.u = []; this.k = []; this.i = []; }
    get nv() { return this.p.length / 3; }
    v(x, y, z, nx, ny, nz, r, g, b, u, w, k) { this.p.push(x, y, z); this.n.push(nx, ny, nz); this.c.push(r, g, b); this.u.push(u, w); this.k.push(k); return this.p.length / 3 - 1; }
    /** quadrilatero a-b-c-d (anti-horario visto de fora); cor [r,g,b]; k camada; uv em metros; e0/e1 = escurecer em baixo/cima */
    q(a, b, c, d, cor, k, u0 = 0, v0 = 0, u1 = null, v1 = null, e0 = 1, e1 = 1) {
        const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2], wx = d[0] - a[0], wy = d[1] - a[1], wz = d[2] - a[2]; let nx = uy * wz - uz * wy, ny = uz * wx - ux * wz, nz = ux * wy - uy * wx; const l = Math.hypot(nx, ny, nz) || 1; nx /= l; ny /= l; nz /= l;
        if (u1 === null) u1 = u0 + Math.hypot(ux, uy, uz); if (v1 === null) v1 = v0 + Math.hypot(wx, wy, wz); const [r, g, t] = cor, i = this.nv;
        this.v(...a, nx, ny, nz, r * e0, g * e0, t * e0, u0, v0, k); this.v(...b, nx, ny, nz, r * e0, g * e0, t * e0, u1, v0, k); this.v(...c, nx, ny, nz, r * e1, g * e1, t * e1, u1, v1, k); this.v(...d, nx, ny, nz, r * e1, g * e1, t * e1, u0, v1, k); this.i.push(i, i + 1, i + 2, i, i + 2, i + 3);
    }
    caixa(cx, cy, cz, sx, sy, sz, ang, cor, k, faces = 63) {
        const c = Math.cos(ang), s = Math.sin(ang), P = (x, y, z) => [cx + x * c + z * s, cy + y, cz - x * s + z * c], x = sx / 2, z = sz / 2;
        if (faces & 1) this.q(P(-x, 0, z), P(x, 0, z), P(x, sy, z), P(-x, sy, z), cor, k); if (faces & 2) this.q(P(x, 0, -z), P(-x, 0, -z), P(-x, sy, -z), P(x, sy, -z), cor, k);
        if (faces & 4) this.q(P(x, 0, z), P(x, 0, -z), P(x, sy, -z), P(x, sy, z), cor, k); if (faces & 8) this.q(P(-x, 0, -z), P(-x, 0, z), P(-x, sy, z), P(-x, sy, -z), cor, k);
        if (faces & 16) this.q(P(-x, sy, z), P(x, sy, z), P(x, sy, -z), P(-x, sy, -z), cor, k); if (faces & 32) this.q(P(-x, 0, -z), P(x, 0, -z), P(x, 0, z), P(-x, 0, z), cor, k);
    }
    tubo(x, y0, z, y1, r0, r1, cor, k, n = 8) {
        const b = this.nv; for (let i = 0; i <= n; i++) { const a = i / n * 2 * PI, c = Math.cos(a), s = Math.sin(a); this.v(x + c * r0, y0, z + s * r0, c, 0, s, ...cor, i / n, 0, k); this.v(x + c * r1, y1, z + s * r1, c, 0, s, ...cor, i / n, y1 - y0, k); }
        for (let i = 0; i < n; i++) { const a = b + i * 2; this.i.push(a, a + 1, a + 2, a + 1, a + 3, a + 2); }
    }
    geo() {
        const g = new THREE.BufferGeometry(), F = (a, n) => new THREE.BufferAttribute(new Float32Array(a), n); g.setAttribute('position', F(this.p, 3)); g.setAttribute('normal', new THREE.BufferAttribute(new Int8Array(this.n.map(v => Math.round(v * 127))), 3, true));
        const c = new Uint8Array(this.c.length); for (let i = 0; i < c.length; i++) c[i] = clamp(this.c[i], 0, 1) * 255; g.setAttribute('color', new THREE.BufferAttribute(c, 3, true)); g.setAttribute('uvm', F(this.u, 2)); g.setAttribute('cam', new THREE.BufferAttribute(new Uint8Array(this.k), 1));
        g.setIndex(this.nv > 65535 ? new THREE.BufferAttribute(new Uint32Array(this.i), 1) : new THREE.BufferAttribute(new Uint16Array(this.i), 1)); g.computeBoundingSphere(); return g;
    }
    mesh(mat, som = true) { const m = new THREE.Mesh(this.geo(), mat); m.receiveShadow = true; m.castShadow = som; m.matrixAutoUpdate = false; return m; }
}
const gltf = new THREE.GLTFLoader(); gltf.setMeshoptDecoder && window.MeshoptDecoder && gltf.setMeshoptDecoder(MeshoptDecoder);
const modelo = n => new Promise((ok, no) => gltf.parse(b64bin(GLB[n]).buffer, '', ok, no));
function texTela(w, h, f, srgb = true) { const c = document.createElement('canvas'); c.width = w; c.height = h; f(c.getContext('2d'), w, h); const t = new THREE.CanvasTexture(c); if (srgb) t.encoding = THREE.sRGBEncoding; t.anisotropy = 4; return t; }
