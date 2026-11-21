// =====================================================================
//  ConduzPT 2.5D REALISTA - estilo "maquete" (Chelas, a volta do Centro de Exames)
//  Ruas, predios, semaforos, passadeiras, paragens e relevo REAIS (OpenStreetMap + LiDAR DGT).
// =====================================================================
"use strict";
const CAR_FLIP = false, SUV_FLIP = false, UTIL_FLIP = false;   // se um carro andar de marcha-atras, muda para true

const PALETA = ["#f2d9a6", "#e9b8a8", "#b9d3e0", "#f5f0e6", "#f1c27d", "#d9e5c3", "#e8a87c", "#c9b7d9", "#f7e3c3", "#a9c8b8"];
const COR = {
	asfalto: "#4b5059", passeio: "#e7dcc8", lancil: "#bdb5a6", marca: "#f4f3ee",
	telha: "#c8653d", terraco: "#cfc6b8", relva1: "#9cc36b", relva2: "#b5c97a", terra: "#cdb683",
};
const H_ESTRADA = 0.12, H_PASSEIO = 0.27;

// ------------------------------------------------------------- relevo
const HALF = MAPA.half, GN = MAPA.gn, GS = MAPA.gs;
function H(x, z) {
	let fx = (x + HALF) / GS, fz = (z + HALF) / GS;
	fx = Math.min(Math.max(fx, 0), GN - 1.001);
	fz = Math.min(Math.max(fz, 0), GN - 1.001);
	const ix = Math.floor(fx), iz = Math.floor(fz), ax = fx - ix, az = fz - iz;
	const i = iz * GN + ix, g = MAPA.grid;
	const top = g[i] * (1 - ax) + g[i + 1] * ax;
	const bot = g[i + GN] * (1 - ax) + g[i + GN + 1] * ax;
	return top * (1 - az) + bot * az;
}
function hash(a, b) { const s = Math.sin(a * 12.9898 + b * 78.233) * 43758.5453; return s - Math.floor(s); }

// ------------------------------------------------------------- geometria (juntar tudo por material)
class Geo {
	constructor() { this.p = []; this.c = []; this.uv = []; }
	tri(a, b, c, col, ua, ub, uc) {
		this.p.push(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z);
		for (let k = 0; k < 3; k++) this.c.push(col.r, col.g, col.b);
		this.uv.push(...(ua || [0, 0]), ...(ub || [0, 0]), ...(uc || [0, 0]));
	}
	// quad a-b-c-d (sentido contrario aos ponteiros visto de fora = frente no three.js)
	quad(a, b, c, d, col, uvs) {
		this.tri(a, b, c, col, uvs && uvs[0], uvs && uvs[1], uvs && uvs[2]);
		this.tri(a, c, d, col, uvs && uvs[0], uvs && uvs[2], uvs && uvs[3]);
	}
	// quad com uma cor por canto (para escurecer a base das paredes: "sombra de contacto")
	quadC(a, b, c, d, cols, uvs) {
		const t = (p, q, r, cp, cq, cr, up, uq, ur) => {
			this.p.push(p.x, p.y, p.z, q.x, q.y, q.z, r.x, r.y, r.z);
			this.c.push(cp.r, cp.g, cp.b, cq.r, cq.g, cq.b, cr.r, cr.g, cr.b);
			this.uv.push(...up, ...uq, ...ur);
		};
		t(a, b, c, cols[0], cols[1], cols[2], uvs[0], uvs[1], uvs[2]);
		t(a, c, d, cols[0], cols[2], cols[3], uvs[0], uvs[2], uvs[3]);
	}
	mesh(mat, shadows) {
		const g = new THREE.BufferGeometry();
		g.setAttribute("position", new THREE.Float32BufferAttribute(this.p, 3));
		g.setAttribute("color", new THREE.Float32BufferAttribute(this.c, 3));
		g.setAttribute("uv", new THREE.Float32BufferAttribute(this.uv, 2));
		g.computeVertexNormals();
		const m = new THREE.Mesh(g, mat);
		m.receiveShadow = true;
		m.castShadow = !!shadows;
		return m;
	}
}
const V = (x, y, z) => new THREE.Vector3(x, y, z);
const C = (hex, k = 1) => { const c = new THREE.Color(hex); c.multiplyScalar(k); return c; };

// ------------------------------------------------------------- cena
const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(1);
renderer.setSize(innerWidth, innerHeight);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
// imagens e cores tal como estao (sem conversoes): simples e previsivel
renderer.outputEncoding = THREE.LinearEncoding;
renderer.toneMapping = THREE.NoToneMapping;
document.body.appendChild(renderer.domElement);
const scene = new THREE.Scene();
const NEVOA = new THREE.Color("#e9dcc6");
scene.fog = new THREE.Fog(NEVOA, 220, 720);
const camera = new THREE.PerspectiveCamera(42, innerWidth / innerHeight, 0.5, 2500);
// ceu: degrade quente no horizonte (fim de tarde), azul em cima
{
	const g = new THREE.SphereGeometry(1400, 24, 12);
	const m = new THREE.ShaderMaterial({
		side: THREE.BackSide, depthWrite: false, fog: false,
		uniforms: { top: { value: new THREE.Color("#5f9fd6") }, mid: { value: new THREE.Color("#b9d6ea") }, hor: { value: new THREE.Color("#f2dcbc") } },
		vertexShader: "varying vec3 vp; void main(){ vp = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }",
		fragmentShader: "uniform vec3 top; uniform vec3 mid; uniform vec3 hor; varying vec3 vp; void main(){ float h = normalize(vp).y; vec3 c = mix(hor, mid, smoothstep(0.0, 0.18, h)); c = mix(c, top, smoothstep(0.18, 0.7, h)); gl_FragColor = vec4(c, 1.0); }",
	});
	const sky = new THREE.Mesh(g, m);
	sky.frustumCulled = false;
	scene.add(sky);
	scene.userData.sky = sky;
}
scene.add(new THREE.HemisphereLight(0xd6e8ff, 0x9a8466, 0.85));
const sol = new THREE.DirectionalLight(0xffe2b8, 1.25);   // sol baixo de fim de tarde: sombras compridas
sol.castShadow = true;
sol.shadow.mapSize.set(2048, 2048);
const sc = sol.shadow.camera;
sc.left = -85; sc.right = 85; sc.top = 85; sc.bottom = -85; sc.near = 10; sc.far = 500;
sol.shadow.bias = -0.0008;
scene.add(sol, sol.target);
addEventListener("resize", () => { camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix(); renderer.setSize(innerWidth, innerHeight); });

// texturas (imagens embutidas: as tuas do Gemini + Poly Haven CC0)
const TL = new THREE.TextureLoader();
function tex(name, rep) {
	const t = TL.load(TEX[name]);
	t.wrapS = t.wrapT = THREE.RepeatWrapping;
	t.anisotropy = renderer.capabilities.getMaxAnisotropy ? Math.min(8, renderer.capabilities.getMaxAnisotropy()) : 4;
	return t;
}
const std = (o) => new THREE.MeshStandardMaterial(Object.assign({ roughness: 0.92, metalness: 0 }, o));
const matCor = std({ vertexColors: true });
const matCor2 = std({ vertexColors: true, side: THREE.DoubleSide });
const MAT = {
	relva: std({ map: tex("relva_cor.jpg"), vertexColors: true, roughness: 1 }),
	asfalto: std({ map: tex("asfalto_cor.jpg"), normalMap: tex("asfalto_normal.jpg"), roughness: 0.88 }),
	calcada: std({ map: tex("calcada_cor.jpg"), vertexColors: true, roughness: 0.8 }),
	betao: std({ map: tex("betao_cor.jpg"), vertexColors: true, roughness: 0.9 }),
	marca: std({ color: 0xf2f0e8, roughness: 0.6 }),
	f70: std({ map: tex("fachada_anos70.jpg"), vertexColors: true, roughness: 0.85 }),
	fazul: std({ map: tex("fachada_azulejo.jpg"), vertexColors: true, roughness: 0.55 }),
	telha: std({ map: tex("telhas_cor.jpg"), vertexColors: true, roughness: 0.8, side: THREE.DoubleSide }),
	terraco: std({ map: tex("betao_cor.jpg"), vertexColors: true, roughness: 0.95, side: THREE.DoubleSide }),
};
MAT.asfalto.normalScale.set(0.6, 0.6);

// ------------------------------------------------------------- chao com relevo (relva com manchas de terra seca)
{
	const g = new Geo();
	const col = (x, z) => {
		const n = hash(Math.floor(x / 37), Math.floor(z / 41));
		return n < 0.12 ? new THREE.Color(1.15, 1.02, 0.78) : new THREE.Color(0.82 + 0.1 * hash(x, z), 0.98, 0.7 + 0.08 * hash(z, x));
	};
	for (let j = 0; j < GN - 1; j++) {
		for (let i = 0; i < GN - 1; i++) {
			const x0 = -HALF + i * GS, z0 = -HALF + j * GS, x1 = x0 + GS, z1 = z0 + GS;
			const pts = [[x0, z0], [x0, z1], [x1, z1], [x1, z0]];
			g.quadC(...pts.map(p => V(p[0], H(p[0], p[1]), p[1])), pts.map(p => col(p[0], p[1])), pts.map(p => [p[0] / 7, p[1] / 7]));
		}
	}
	scene.add(g.mesh(MAT.relva, false));
}

// ------------------------------------------------------------- ruas
const roads = MAPA.roads.map((r, idx) => {
	// pontos a cada ~6 m (para seguir o relevo)
	const pts = [];
	for (let i = 0; i < r.p.length - 1; i++) {
		const a = r.p[i], b = r.p[i + 1];
		const L = Math.hypot(b[0] - a[0], b[1] - a[1]);
		const n = Math.max(1, Math.ceil(L / 6));
		for (let k = 0; k < n; k++) pts.push([a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n]);
	}
	pts.push(r.p[r.p.length - 1]);
	const w = Math.max(r.w, r.hw === "service" ? 3.5 : 5.0);
	let len = 0;
	const cum = [0];
	for (let i = 1; i < pts.length; i++) { len += Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]); cum.push(len); }
	return { ...r, idx, pts, w, len, cum };
});
// grelha de trocos (para saber se um ponto esta em cima do asfalto)
const RG = new Map();
const key = (x, z) => Math.floor(x / 20) + "," + Math.floor(z / 20);
for (const r of roads) {
	for (let i = 0; i < r.pts.length - 1; i++) {
		const a = r.pts[i], b = r.pts[i + 1];
		const seg = [a[0], a[1], b[0], b[1], r.w / 2, r.idx];
		const cells = new Set([key(a[0], a[1]), key(b[0], b[1]), key((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)]);
		for (const k of cells) { if (!RG.has(k)) RG.set(k, []); RG.get(k).push(seg); }
	}
}
function segDist(px, pz, s) {
	const dx = s[2] - s[0], dz = s[3] - s[1];
	const L2 = dx * dx + dz * dz || 1;
	let t = ((px - s[0]) * dx + (pz - s[1]) * dz) / L2;
	t = Math.max(0, Math.min(1, t));
	const qx = s[0] + dx * t, qz = s[1] + dz * t;
	return [Math.hypot(px - qx, pz - qz), qx, qz, dx, dz];
}
function nearSegs(x, z) {
	const out = [];
	const cx = Math.floor(x / 20), cz = Math.floor(z / 20);
	for (let i = -1; i <= 1; i++) for (let j = -1; j <= 1; j++) { const l = RG.get((cx + i) + "," + (cz + j)); if (l) out.push(...l); }
	return out;
}
function onAsphalt(x, z, margin = 0, except = -1) {
	for (const s of nearSegs(x, z)) {
		if (s[5] === except) continue;
		if (segDist(x, z, s)[0] < s[4] + margin) return true;
	}
	return false;
}
// rua mais perto: {road, dist, dir(x,z)}
function nearestRoad(x, z) {
	let best = null;
	for (const s of nearSegs(x, z)) {
		const [d, , , dx, dz] = segDist(x, z, s);
		if (!best || d < best.d) { const L = Math.hypot(dx, dz) || 1; best = { d, road: roads[s[5]], dx: dx / L, dz: dz / L }; }
	}
	return best;
}
// cruzamentos: pontos partilhados por 2+ ruas
const nodeCount = new Map();
for (const r of roads) {
	const seen = new Set();
	for (const p of r.p) { const k = p[0].toFixed(1) + "," + p[1].toFixed(1); if (!seen.has(k)) { seen.add(k); nodeCount.set(k, (nodeCount.get(k) || 0) + 1); } }
}
const junctions = [];
for (const r of roads) for (const p of r.p) {
	const k = p[0].toFixed(1) + "," + p[1].toFixed(1);
	if (nodeCount.get(k) >= 2) junctions.push([p[0], p[1], r.w / 2 + 2.6]);
}
function nearJunction(x, z) {
	for (const j of junctions) if (Math.hypot(x - j[0], z - j[1]) < j[2]) return true;
	return false;
}

{
	const asf = new Geo(), pas = new Geo(), lan = new Geo(), marc = new Geo();
	const cA = new THREE.Color(1, 1, 1), cP = new THREE.Color(1.15, 1.13, 1.08), cL = new THREE.Color(0.95, 0.94, 0.9), cM = new THREE.Color(1, 1, 1);
	for (const r of roads) {
		const P = r.pts, n = P.length;
		const nor = [];
		for (let i = 0; i < n; i++) {
			const a = P[Math.max(0, i - 1)], b = P[Math.min(n - 1, i + 1)];
			const dx = b[0] - a[0], dz = b[1] - a[1], L = Math.hypot(dx, dz) || 1;
			nor.push([-dz / L, dx / L]);   // direita do sentido da rua
		}
		const at = (i, off, y) => { const x = P[i][0] + nor[i][0] * off, z = P[i][1] + nor[i][1] * off; return V(x, H(x, z) + y, z); };
		const uvA = (i, off) => [off / 3.5, r.cum[i] / 3.5];
		const uvP = (i, off) => [off / 1.55, r.cum[i] / 1.55];
		const hw = r.w / 2;
		const vias = !["trunk", "motorway", "trunk_link", "motorway_link"].includes(r.hw) && r.hw !== "service";
		for (let i = 0; i < n - 1; i++) {
			// asfalto
			asf.quad(at(i, -hw, H_ESTRADA), at(i, hw, H_ESTRADA), at(i + 1, hw, H_ESTRADA), at(i + 1, -hw, H_ESTRADA), cA,
				[uvA(i, -hw), uvA(i, hw), uvA(i + 1, hw), uvA(i + 1, -hw)]);
			// passeios elevados com lancil (nao em cima de outras ruas, nem nos cruzamentos, nem no separador das vias de sentido unico)
			if (vias) {
				for (const side of [1, -1]) {
					if (r.ow && side === -1) continue;
					const mx = (P[i][0] + P[i + 1][0]) / 2 + nor[i][0] * side * (hw + 1.3);
					const mz = (P[i][1] + P[i + 1][1]) / 2 + nor[i][1] * side * (hw + 1.3);
					if (onAsphalt(mx, mz, 0.4, r.idx) || nearJunction((P[i][0] + P[i + 1][0]) / 2, (P[i][1] + P[i + 1][1]) / 2)) continue;
					const o0 = side * hw, o1 = side * (hw + 2.4);
					const t0 = at(i, o0, H_PASSEIO), t1 = at(i, o1, H_PASSEIO), t2 = at(i + 1, o1, H_PASSEIO), t3 = at(i + 1, o0, H_PASSEIO);
					const u = [uvP(i, o0), uvP(i, o1), uvP(i + 1, o1), uvP(i + 1, o0)];
					if (side > 0) pas.quad(t0, t1, t2, t3, cP, u); else pas.quad(t3, t2, t1, t0, cP, [u[3], u[2], u[1], u[0]]);
					const b0 = at(i, o0, H_ESTRADA - 0.05), b1 = at(i + 1, o0, H_ESTRADA - 0.05);
					const ul = [[0, r.cum[i] / 2], [0.12, r.cum[i] / 2], [0.12, r.cum[i + 1] / 2], [0, r.cum[i + 1] / 2]];
					if (side > 0) lan.quad(b0, t0, t3, b1, cL, ul); else lan.quad(b1, t3, t0, b0, cL, [ul[3], ul[2], ul[1], ul[0]]);
				}
			}
		}
		// marcas: tracejado ao meio (2 sentidos ou 2+ vias) e linhas de berma nas principais
		const dashed = (r.w >= 5.5 && !r.rb && r.hw !== "service") ;
		const solidEdges = ["primary", "secondary", "trunk", "primary_link", "secondary_link", "trunk_link", "tertiary"].includes(r.hw);
		for (let i = 0; i < n - 1; i++) {
			const midx = (P[i][0] + P[i + 1][0]) / 2, midz = (P[i][1] + P[i + 1][1]) / 2;
			if (nearJunction(midx, midz)) continue;
			const y = H_ESTRADA + 0.012;
			if (dashed && (Math.floor(r.cum[i] / 4.5) % 2 === 0)) {
				marc.quad(at(i, -0.07, y), at(i, 0.07, y), at(i + 1, 0.07, y), at(i + 1, -0.07, y), cM);
			}
			if (solidEdges) for (const s of [-1, 1]) {
				const o = s * (hw - 0.35);
				marc.quad(at(i, o - 0.06, y), at(i, o + 0.06, y), at(i + 1, o + 0.06, y), at(i + 1, o - 0.06, y), cM);
			}
		}
	}
	// discos de asfalto nos cruzamentos
	for (const j of junctions) {
		const segs = 12;
		for (let k = 0; k < segs; k++) {
			const a0 = k / segs * Math.PI * 2, a1 = (k + 1) / segs * Math.PI * 2;
			const r0 = j[2] - 1.6;
			const p0 = V(j[0], H(j[0], j[1]) + H_ESTRADA + 0.004, j[1]);
			const xa = j[0] + Math.cos(a0) * r0, za = j[1] + Math.sin(a0) * r0, xb = j[0] + Math.cos(a1) * r0, zb = j[1] + Math.sin(a1) * r0;
			asf.tri(p0, V(xb, H(xb, zb) + H_ESTRADA + 0.004, zb), V(xa, H(xa, za) + H_ESTRADA + 0.004, za), cA,
				[j[0] / 3.5, j[1] / 3.5], [xb / 3.5, zb / 3.5], [xa / 3.5, za / 3.5]);
		}
	}
	// passadeiras (zebra) atravessadas na rua mais perto
	for (const cw of MAPA.crossings) {
		const nr = nearestRoad(cw[0], cw[1]);
		if (!nr || nr.d > 4) continue;
		const hw = nr.road.w / 2;
		const rx = -nr.dz, rz = nr.dx;   // atravessa a rua
		for (let o = -hw + 0.4; o < hw - 0.3; o += 1.0) {
			const cx = cw[0] + rx * o, cz = cw[1] + rz * o;
			const ax = nr.dx * 1.6, az = nr.dz * 1.6, bx = rx * 0.25, bz = rz * 0.25;
			const y = (x, z) => H(x, z) + H_ESTRADA + 0.016;
			const p = [[cx - ax - bx, cz - az - bz], [cx - ax + bx, cz - az + bz], [cx + ax + bx, cz + az + bz], [cx + ax - bx, cz + az - bz]];
			marc.quad(...p.map(q => V(q[0], y(q[0], q[1]), q[1])), cM);
		}
	}
	scene.add(asf.mesh(MAT.asfalto), pas.mesh(MAT.calcada), lan.mesh(MAT.betao), marc.mesh(MAT.marca));
}

// ------------------------------------------------------------- predios
function windowTexture() {
	const cv = document.createElement("canvas");
	cv.width = 64; cv.height = 64;
	const g = cv.getContext("2d");
	g.fillStyle = "#ffffff"; g.fillRect(0, 0, 64, 64);
	g.fillStyle = "#e9e4da"; g.fillRect(14, 12, 36, 42);       // moldura
	g.fillStyle = "#33414f"; g.fillRect(18, 16, 28, 34);       // vidro
	g.fillStyle = "#5c7186"; g.fillRect(18, 16, 28, 9);        // reflexo do ceu
	g.fillStyle = "#e9e4da"; g.fillRect(31, 16, 2, 34);        // caixilho
	g.fillStyle = "#d8d2c6"; g.fillRect(12, 54, 40, 4);        // peitoril
	const t = new THREE.CanvasTexture(cv);
	t.wrapS = t.wrapT = THREE.RepeatWrapping;
	t.anisotropy = 4;
	return t;
}
function pip(x, z, poly) {
	let inside = false;
	for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
		const xi = poly[i][0], zi = poly[i][1], xj = poly[j][0], zj = poly[j][1];
		if (((zi > z) !== (zj > z)) && (x < (xj - xi) * (z - zi) / (zj - zi) + xi)) inside = !inside;
	}
	return inside;
}
const BG = new Map();   // grelha de predios para colisao
{
	const w70 = new Geo(), waz = new Geo(), roofT = new Geo(), roofF = new Geo();
	for (const b of MAPA.blds) {
		let poly = b.p.slice();
		if (poly.length > 2 && poly[0][0] === poly[poly.length - 1][0] && poly[0][1] === poly[poly.length - 1][1]) poly.pop();
		if (poly.length < 3) continue;
		let area = 0;
		for (let i = 0; i < poly.length; i++) { const a = poly[i], c = poly[(i + 1) % poly.length]; area += a[0] * c[1] - c[0] * a[1]; }
		if (area > 0) poly.reverse();
		let base = Infinity, cx = 0, cz = 0;
		for (const p of poly) { base = Math.min(base, H(p[0], p[1])); cx += p[0]; cz += p[1]; }
		cx /= poly.length; cz /= poly.length;
		base -= 1.0;
		const hgt = Math.max(4, b.h || 9);
		const top = base + 1.0 + hgt;
		// cor do predio: um pouco da paleta por cima da fotografia (nenhum igual ao do lado)
		const pc = new THREE.Color(PALETA[Math.floor(hash(cx, cz) * PALETA.length)]);
		const tint = new THREE.Color(1, 1, 1).lerp(pc, 0.45).multiplyScalar(0.95 + 0.1 * hash(cz, cx));
		const dark = tint.clone().multiplyScalar(0.6);   // base mais escura (sombra de contacto)
		const azul = hash(cx + 3, cz) < 0.18;
		const G = azul ? waz : w70;
		const fw = azul ? 7.0 : 7.0, fh = azul ? 4.1 : 6.4;
		let along = hash(cx, cz + 7) * 7;
		for (let i = 0; i < poly.length; i++) {
			const a = poly[i], c = poly[(i + 1) % poly.length];
			const L = Math.hypot(c[0] - a[0], c[1] - a[1]);
			const u0 = along / fw, u1 = (along + L) / fw, v0 = 0, v1 = (top - base) / fh;
			// base escurecida so nos primeiros 3 m (sombra de contacto), o resto com a cor do predio
			const ym = Math.min(top, base + 4.0), vm = (ym - base) / fh;
			G.quadC(V(a[0], base, a[1]), V(c[0], base, c[1]), V(c[0], ym, c[1]), V(a[0], ym, a[1]), [dark, dark, tint, tint],
				[[u0, v0], [u1, v0], [u1, vm], [u0, vm]]);
			if (top > ym) G.quadC(V(a[0], ym, a[1]), V(c[0], ym, c[1]), V(c[0], top, c[1]), V(a[0], top, a[1]), [tint, tint, tint, tint],
				[[u0, vm], [u1, vm], [u1, v1], [u0, v1]]);
			along += L;
		}
		const tri = THREE.ShapeUtils.triangulateShape(poly.map(p => new THREE.Vector2(p[0], p[1])), []);
		const rc = new THREE.Color(0.9 + 0.15 * hash(cx + 1, cz), 0.9 + 0.1 * hash(cx, cz + 2), 0.9);
		if (hgt < 15 && poly.length <= 6) {
			const apex = V(cx, top + Math.min(2.6, Math.sqrt(Math.abs(area) / 2) * 0.22), cz);
			for (let i = 0; i < poly.length; i++) {
				const a = poly[i], c = poly[(i + 1) % poly.length];
				roofT.tri(V(a[0], top, a[1]), V(c[0], top, c[1]), apex, rc, [a[0] / 2.5, a[1] / 2.5], [c[0] / 2.5, c[1] / 2.5], [cx / 2.5, cz / 2.5 + 0.6]);
			}
		} else {
			for (const t of tri) {
				const p0 = poly[t[0]], p1 = poly[t[1]], p2 = poly[t[2]];
				roofF.tri(V(p0[0], top, p0[1]), V(p2[0], top, p2[1]), V(p1[0], top, p1[1]), rc, [p0[0] / 5, p0[1] / 5], [p2[0] / 5, p2[1] / 5], [p1[0] / 5, p1[1] / 5]);
			}
			// platibanda (murete do terraco)
			for (let i = 0; i < poly.length; i++) {
				const a = poly[i], c = poly[(i + 1) % poly.length];
				roofF.quad(V(a[0], top, a[1]), V(c[0], top, c[1]), V(c[0], top + 0.9, c[1]), V(a[0], top + 0.9, a[1]), rc, [[0, 0], [1, 0], [1, 0.2], [0, 0.2]]);
			}
		}
		const rec = { poly, top };
		const keys = new Set(poly.map(p => key(p[0], p[1])));
		keys.add(key(cx, cz));
		for (const k of keys) { if (!BG.has(k)) BG.set(k, []); BG.get(k).push(rec); }
	}
	scene.add(w70.mesh(MAT.f70, true), waz.mesh(MAT.fazul, true), roofT.mesh(MAT.telha, true), roofF.mesh(MAT.terraco, true));
}
function insideBuilding(x, z) {
	const cx = Math.floor(x / 20), cz = Math.floor(z / 20);
	for (let i = -1; i <= 1; i++) for (let j = -1; j <= 1; j++) {
		const l = BG.get((cx + i) + "," + (cz + j));
		if (l) for (const b of l) if (pip(x, z, b.poly)) return true;
	}
	return false;
}

// ------------------------------------------------------------- arvores (reais + ao longo das ruas calmas)
{
	const spots = MAPA.trees.map(t => [t[0], t[1], Math.max(4, t[2])]);
	for (const r of roads) {
		if (!["residential", "tertiary", "secondary", "unclassified", "living_street"].includes(r.hw) || r.ow) continue;
		for (let s = 8; s < r.len; s += 16) {
			let i = 0;
			while (i < r.cum.length - 2 && r.cum[i + 1] < s) i++;
			const a = r.pts[i], b = r.pts[i + 1], L = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
			const t = (s - r.cum[i]) / L, dx = (b[0] - a[0]) / L, dz = (b[1] - a[1]) / L;
			const side = (Math.floor(s / 16) % 2) ? 1 : -1;
			const x = a[0] + (b[0] - a[0]) * t - dz * side * (r.w / 2 + 2.0);
			const z = a[1] + (b[1] - a[1]) * t + dx * side * (r.w / 2 + 2.0);
			if (onAsphalt(x, z, 0.8) || insideBuilding(x, z) || nearJunction(x, z)) continue;
			spots.push([x, z, 6 + 3 * hash(x, z)]);
		}
	}
	// algumas arvores nos terrenos vazios (relva)
	for (let k = 0; k < 260; k++) {
		const x = (hash(k, 3) - 0.5) * 2 * HALF, z = (hash(7, k) - 0.5) * 2 * HALF;
		if (onAsphalt(x, z, 4) || insideBuilding(x, z)) continue;
		spots.push([x, z, 5 + 5 * hash(k, k)]);
	}
	const trunkG = new THREE.CylinderGeometry(0.18, 0.26, 1, 6);
	trunkG.translate(0, 0.5, 0);
	// copa: 4 "bolas" de folhas suaves e irregulares, com textura de folhagem
	const crownG = (() => {
		const parts = [[0, 0, 0, 1], [0.55, -0.15, 0.2, 0.78], [-0.5, -0.1, -0.25, 0.74], [0.1, 0.42, -0.1, 0.72]];
		const pos = [], nor = [], uv = [], idx = [];
		let base = 0;
		parts.forEach(([x, y, z, r], k) => {
			const g = new THREE.SphereGeometry(r, 12, 9);
			const P = g.attributes.position.array, N = g.attributes.normal.array, U = g.attributes.uv.array, I = g.index.array;
			for (let i = 0; i < P.length; i += 3) {
				const bump = 1 + 0.12 * Math.sin(P[i] * 7 + k) * Math.cos(P[i + 2] * 6 - k) + 0.06 * Math.sin(P[i + 1] * 9);
				pos.push(P[i] * bump + x, P[i + 1] * bump + y, P[i + 2] * bump + z);
				nor.push(N[i], N[i + 1], N[i + 2]);
			}
			for (let i = 0; i < U.length; i += 2) uv.push(U[i] * 3, U[i + 1] * 2);
			for (const v of I) idx.push(v + base);
			base += P.length / 3;
		});
		const g = new THREE.BufferGeometry();
		g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
		g.setAttribute("normal", new THREE.Float32BufferAttribute(nor, 3));
		g.setAttribute("uv", new THREE.Float32BufferAttribute(uv, 2));
		g.setIndex(idx);
		return g;
	})();
	const trunks = new THREE.InstancedMesh(trunkG, std({ color: "#6b4f36" }), spots.length);
	const crowns = new THREE.InstancedMesh(crownG, std({ roughness: 0.95, map: tex("relva_cor.jpg") }), spots.length);
	const m = new THREE.Matrix4(), q = new THREE.Quaternion(), e = new THREE.Euler();
	const greens = ["#6f9a55", "#7fa860", "#638f4f", "#8aac62", "#729e58", "#93b06a"];
	spots.forEach((s, i) => {
		const y = H(s[0], s[1]) + H_PASSEIO;
		const th = s[2] * 0.45;
		m.compose(V(s[0], y, s[1]), q.identity(), V(1, th, 1));
		trunks.setMatrixAt(i, m);
		e.set(hash(i, 1) * 3, hash(i, 2) * 3, 0);
		q.setFromEuler(e);
		const cr = s[2] * 0.38;
		m.compose(V(s[0], y + th + cr * 0.6, s[1]), q, V(cr, cr * 0.9, cr));
		crowns.setMatrixAt(i, m);
		crowns.setColorAt(i, C(greens[i % greens.length]));
	});
	trunks.castShadow = crowns.castShadow = true;
	scene.add(trunks, crowns);
}

// ------------------------------------------------------------- semaforos (2 fases: ruas este-oeste / norte-sul)
const sinais = [];
const luzMat = {};
for (const g of [0, 1]) for (const c of ["r", "a", "v"]) luzMat[g + c] = new THREE.MeshBasicMaterial({ color: "#222" });
{
	const pole = new THREE.CylinderGeometry(0.07, 0.08, 3.4, 6);
	pole.translate(0, 1.7, 0);
	const head = new THREE.BoxGeometry(0.34, 0.95, 0.3);
	const lamp = new THREE.SphereGeometry(0.11, 8, 6);
	const dark = new THREE.MeshLambertMaterial({ color: "#2b2f33" });
	for (const s of MAPA.signals) {
		const nr = nearestRoad(s[0], s[1]);
		if (!nr) continue;
		const grp = Math.abs(nr.dx) > Math.abs(nr.dz) ? 0 : 1;
		sinais.push({ x: s[0], z: s[1], g: grp, last: -99 });
		const rx = -nr.dz, rz = nr.dx;
		for (const side of [1, -1]) {
			const px = s[0] + rx * side * (nr.road.w / 2 + 0.8), pz = s[1] + rz * side * (nr.road.w / 2 + 0.8);
			if (onAsphalt(px, pz, 0.2)) continue;
			const grpN = new THREE.Group();
			grpN.position.set(px, H(px, pz) + H_PASSEIO, pz);
			grpN.rotation.y = Math.atan2(nr.dx, nr.dz) + (side > 0 ? Math.PI : 0);
			const pm = new THREE.Mesh(pole, dark); pm.castShadow = true; grpN.add(pm);
			const hm = new THREE.Mesh(head, dark); hm.position.y = 3.3; hm.castShadow = true; grpN.add(hm);
			["r", "a", "v"].forEach((c, k) => {
				const l = new THREE.Mesh(lamp, luzMat[grp + c]);
				l.position.set(0, 3.6 - k * 0.3, 0.16);
				grpN.add(l);
			});
			scene.add(grpN);
		}
	}
}
const CICLO = 32;   // 0-12 verde grupo 0, 12-15 amarelo 0, 15-16 vermelho, 16-28 verde 1, 28-31 amarelo 1, 31-32 vermelho
function estado(grp, t) {
	const k = t % CICLO;
	const g0 = k < 12 ? "v" : k < 15 ? "a" : "r";
	const g1 = (k >= 16 && k < 28) ? "v" : (k >= 28 && k < 31) ? "a" : "r";
	return grp === 0 ? g0 : g1;
}
const CORES_LUZ = { r: "#ff2a1a", a: "#ffb000", v: "#2bff6a" };
function updLuzes(t) {
	for (const g of [0, 1]) {
		const st = estado(g, t);
		for (const c of ["r", "a", "v"]) luzMat[g + c].color.set(st === c ? CORES_LUZ[c] : "#2a2a2a");
	}
}

// ------------------------------------------------------------- paragens e Metro
{
	const g = new Geo();
	const metal = C("#3a3f46"), vidro = C("#9cc7d6"), banco = C("#8a5a35"), amarelo = C("#f2c200");
	const box = (cx, cy, cz, sx, sy, sz, col, rot) => {
		const c = Math.cos(rot), s = Math.sin(rot);
		const P = (x, y, z) => V(cx + x * c + z * s, cy + y, cz - x * s + z * c);
		const hx = sx / 2, hy = sy / 2, hz = sz / 2;
		const v = [P(-hx, -hy, -hz), P(hx, -hy, -hz), P(hx, hy, -hz), P(-hx, hy, -hz), P(-hx, -hy, hz), P(hx, -hy, hz), P(hx, hy, hz), P(-hx, hy, hz)];
		for (const f of [[1, 0, 3, 2], [4, 5, 6, 7], [0, 4, 7, 3], [5, 1, 2, 6], [3, 7, 6, 2], [0, 1, 5, 4]]) g.quad(v[f[0]], v[f[1]], v[f[2]], v[f[3]], col);
	};
	for (const st of MAPA.stops) {
		const nr = nearestRoad(st[0], st[1]);
		if (!nr) continue;
		const rx = -nr.dz, rz = nr.dx;
		const off = nr.road.w / 2 + 1.5;
		const q = nearSegs(st[0], st[1]);
		let best = null;
		for (const s of q) { const r = segDist(st[0], st[1], s); if (!best || r[0] < best[0]) best = r; }
		if (!best) continue;
		const sideSign = Math.sign((st[0] - best[1]) * rx + (st[1] - best[2]) * rz) || 1;
		const x = best[1] + rx * sideSign * off, z = best[2] + rz * sideSign * off;
		if (onAsphalt(x, z, 0.1)) continue;
		const y = H(x, z) + H_PASSEIO;
		const rot = Math.atan2(rx * sideSign, rz * sideSign);
		box(x, y + 2.45, z, 3.2, 0.08, 1.5, metal, rot);
		box(x - rx * sideSign * 0.7, y + 1.3, z - rz * sideSign * 0.7, 0.05, 2.1, 3.2, vidro, rot + Math.PI / 2);
		box(x, y + 0.45, z, 2.0, 0.07, 0.42, banco, rot);
		for (const k of [-1.5, 1.5]) box(x + nr.dx * k, y + 1.2, z + nr.dz * k, 0.08, 2.4, 0.08, metal, rot);
		box(x + nr.dx * 2.2 - rx * sideSign * 0.4, y + 2.6, z + nr.dz * 2.2 - rz * sideSign * 0.4, 0.5, 0.35, 0.05, amarelo, rot);
		box(x + nr.dx * 2.2 - rx * sideSign * 0.4, y + 1.3, z + nr.dz * 2.2 - rz * sideSign * 0.4, 0.06, 2.6, 0.06, metal, rot);
	}
	for (const m of MAPA.metro) {
		const y = H(m[0], m[1]) + H_PASSEIO;
		box(m[0], y + 1.5, m[1], 0.12, 3, 0.12, metal, 0);
		box(m[0], y + 3.3, m[1], 0.75, 0.8, 0.75, C("#f4f4f4"), 0);
	}
	scene.add(g.mesh(matCor2, true));
	// o M vermelho nas 4 faces do cubo do Metro
	const cv = document.createElement("canvas"); cv.width = cv.height = 64;
	const c2 = cv.getContext("2d");
	c2.fillStyle = "#f4f4f4"; c2.fillRect(0, 0, 64, 64);
	c2.strokeStyle = "#d61f1f"; c2.lineWidth = 4; c2.strokeRect(2, 2, 60, 60);
	c2.fillStyle = "#e0201a"; c2.font = "bold 48px Arial"; c2.textAlign = "center"; c2.fillText("M", 32, 50);
	const mt = new THREE.CanvasTexture(cv);
	const mm = new THREE.MeshBasicMaterial({ map: mt });
	for (const m of MAPA.metro) {
		const y = H(m[0], m[1]) + H_PASSEIO + 3.3;
		for (let k = 0; k < 4; k++) {
			const p = new THREE.Mesh(new THREE.PlaneGeometry(0.74, 0.78), mm);
			p.rotation.y = k * Math.PI / 2;
			p.position.set(m[0] + Math.sin(k * Math.PI / 2) * 0.38, y, m[1] + Math.cos(k * Math.PI / 2) * 0.38);
			scene.add(p);
		}
	}
}

// ------------------------------------------------------------- carros (low-poly por codigo)
function makeCar(colHex) {
	const grp = new THREE.Group();
	const body = new THREE.Shape();
	// perfil lateral (comprimento em x, altura em y): utilitario de 5 portas
	body.moveTo(-2.0, 0.3); body.lineTo(2.0, 0.3); body.lineTo(2.05, 0.65); body.lineTo(1.75, 0.85);
	body.lineTo(0.9, 0.92); body.lineTo(-1.9, 0.95); body.lineTo(-2.05, 0.75); body.lineTo(-2.0, 0.3);
	const cab = new THREE.Shape();
	cab.moveTo(0.85, 0.9); cab.lineTo(0.15, 1.42); cab.lineTo(-1.45, 1.45); cab.lineTo(-1.85, 0.93); cab.lineTo(0.85, 0.9);
	const mk = (shape, depth, mat) => {
		const g = new THREE.ExtrudeGeometry(shape, { depth, bevelEnabled: false });
		g.translate(0, 0, -depth / 2);
		g.rotateY(-Math.PI / 2);
		const m = new THREE.Mesh(g, mat);
		m.castShadow = true;
		return m;
	};
	const paint = new THREE.MeshLambertMaterial({ color: colHex });
	grp.add(mk(body, 1.76, paint));
	grp.add(mk(cab, 1.58, new THREE.MeshLambertMaterial({ color: "#26323c" })));
	const roof = mk(new THREE.Shape([new THREE.Vector2(0.1, 1.42), new THREE.Vector2(-1.4, 1.45), new THREE.Vector2(-1.4, 1.5), new THREE.Vector2(0.1, 1.47)]), 1.5, paint);
	grp.add(roof);
	const wg = new THREE.CylinderGeometry(0.33, 0.33, 0.24, 10);
	wg.rotateZ(Math.PI / 2);
	const wm = new THREE.MeshLambertMaterial({ color: "#1b1b1d" });
	const wheels = [];
	for (const [x, z] of [[-0.82, 1.3], [0.82, 1.3], [-0.82, -1.25], [0.82, -1.25]]) {
		const w = new THREE.Mesh(wg, wm); w.position.set(x, 0.33, z); w.castShadow = true; grp.add(w); wheels.push(w);
	}
	const lamp = new THREE.BoxGeometry(0.32, 0.12, 0.06);
	for (const x of [-0.6, 0.6]) {
		const f = new THREE.Mesh(lamp, new THREE.MeshBasicMaterial({ color: "#fff6d8" })); f.position.set(x, 0.72, 2.04); grp.add(f);
		const b = new THREE.Mesh(lamp, new THREE.MeshBasicMaterial({ color: "#b3121a" })); b.position.set(x, 0.8, -2.02); grp.add(b);
	}
	grp.userData.wheels = wheels;
	return grp;
}

// ------------------------------------------------------------- modelos 3D reais (GLB embutidos)
function b64buf(b64) {
	const bin = atob(b64), n = bin.length, u = new Uint8Array(n);
	for (let i = 0; i < n; i++) u[i] = bin.charCodeAt(i);
	return u.buffer;
}
// carrega um GLB, poe-no com o comprimento certo, centrado, no chao e com a frente para +Z
function loadModel(name, length, flip, done) {
	if (!window.GLB || !GLB[name]) return;
	new THREE.GLTFLoader().parse(b64buf(GLB[name]), "", (gltf) => {
		const root = gltf.scene;
		root.traverse(o => {
			if (o.isMesh) {
				o.castShadow = true;
				const ms = Array.isArray(o.material) ? o.material : [o.material];
				for (const m of ms) {
					if (m.map) m.map.encoding = THREE.LinearEncoding;
					if (m.emissiveMap) m.emissiveMap.encoding = THREE.LinearEncoding;
					if ("metalness" in m) { m.metalness = Math.min(m.metalness, 0.15); m.roughness = Math.max(m.roughness, 0.35); }
					m.needsUpdate = true;
				}
			}
		});
		let box = new THREE.Box3().setFromObject(root);
		let size = box.getSize(new THREE.Vector3());
		if (size.x > size.z) { root.rotation.y = Math.PI / 2; root.updateMatrixWorld(true); box = new THREE.Box3().setFromObject(root); size = box.getSize(new THREE.Vector3()); }
		const k = length / size.z;
		const wrap = new THREE.Group();
		root.scale.multiplyScalar(k);
		root.updateMatrixWorld(true);
		box = new THREE.Box3().setFromObject(root);
		const c = box.getCenter(new THREE.Vector3());
		root.position.x -= c.x; root.position.z -= c.z; root.position.y -= box.min.y;
		wrap.add(root);
		if (flip) wrap.rotation.y = Math.PI;
		const outer = new THREE.Group();
		outer.add(wrap);
		done(outer);
	}, (e) => console.warn("modelo", name, e));
}
// ------------------------------------------------------------- o teu carro
const car = new THREE.Group();
const carLow = makeCar("#d8432f");
car.add(carLow);
scene.add(car);
loadModel("carro.glb", 3.85, CAR_FLIP, (m) => { car.remove(carLow); car.add(m); });
const S = { zoom: 1, x: 0, z: 0, yaw: 0, v: 0, steer: 0, faults: [], counts: {}, t0: performance.now(), arrived: false, cam: 0, crashCd: 0, speedT: 0, kerbCd: 0 };
// partida: numa rua calma a ~260 m do Centro de Exames
{
	let best = null;
	for (const r of roads) {
		if (!["residential", "tertiary"].includes(r.hw) || r.ow || r.len < 60) continue;
		const p = r.pts[Math.floor(r.pts.length / 2)];
		const d = Math.abs(Math.hypot(p[0], p[1]) - 260);
		if (!best || d < best.d) best = { d, r, i: Math.floor(r.pts.length / 2) };
	}
	const r = best.r, i = best.i, a = r.pts[i], b = r.pts[i + 1];
	const L = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
	const dx = (b[0] - a[0]) / L, dz = (b[1] - a[1]) / L;
	S.x = a[0] + (-dz) * (r.w / 4); S.z = a[1] + dx * (r.w / 4);
	S.yaw = Math.atan2(dx, dz);
	S.start = [S.x, S.z, S.yaw];
}
// destino: Centro de Exames (centro do mapa)
const DEST = MAPA.places.find(p => p.n.includes("Exames")) || { n: "Centro de Exames", p: [0, 0] };
{
	const ring = new THREE.Mesh(new THREE.CylinderGeometry(4, 4, 6, 24, 1, true), new THREE.MeshBasicMaterial({ color: "#ffd23f", transparent: true, opacity: 0.35, side: THREE.DoubleSide, depthWrite: false }));
	ring.position.set(DEST.p[0], H(DEST.p[0], DEST.p[1]) + 3, DEST.p[1]);
	scene.add(ring);
	S.ring = ring;
}

// ------------------------------------------------------------- transito
const ai = [];
{
	const cand = roads.filter(r => r.len > 90 && ["primary", "secondary", "tertiary", "residential", "trunk", "primary_link", "secondary_link"].includes(r.hw));
	const cols = ["#3a6ea5", "#f2f2f2", "#2c2c2c", "#8e9aa6", "#e0b03a", "#4a8a5a", "#9b2f3b", "#c7c7c7"];
	for (let k = 0; k < Math.min(18, cand.length); k++) {
		const r = cand[(k * 7) % cand.length];
		const m = makeCar(cols[k % cols.length]);
		scene.add(m);
		ai.push({ m, r, s: (k * 37) % r.len, dir: (r.ow || k % 2 === 0) ? 1 : -1, v: 0 });
	}
	// trocar os carros de caixas pelos modelos reais (SUV e carrinha), quando carregarem
	const swap = (model, every, offset) => ai.forEach((a, k) => {
		if (k % every !== offset) return;
		const p = a.m.position.clone(), r = a.m.rotation.y;
		scene.remove(a.m);
		a.m = model.clone();
		a.m.position.copy(p); a.m.rotation.y = r;
		scene.add(a.m);
	});
	loadModel("suv.glb", 4.5, SUV_FLIP, (m) => swap(m, 2, 0));
	loadModel("utilitario.glb", 4.2, UTIL_FLIP, (m) => swap(m, 2, 1));
}
function roadPoint(r, s) {
	s = Math.max(0, Math.min(r.len - 0.01, s));
	let i = 0;
	while (i < r.cum.length - 2 && r.cum[i + 1] < s) i++;
	const a = r.pts[i], b = r.pts[i + 1], L = (r.cum[i + 1] - r.cum[i]) || 1, t = (s - r.cum[i]) / L;
	return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, (b[0] - a[0]) / L, (b[1] - a[1]) / L];
}

// ------------------------------------------------------------- pessoas (as tuas, recortadas das imagens do Gemini)
const peoes = [];
const parados = [];
{
	const mats = [];
	for (let i = 1; i <= 7; i++) {
		const k = "pessoa_" + i + ".png";
		if (!TEX[k]) continue;
		const t = TL.load(TEX[k]);
		mats.push(new THREE.MeshBasicMaterial({ map: t, alphaTest: 0.5, side: THREE.DoubleSide, color: 0xe8e4de }));
	}
	const ratio = [0.43, 0.41, 0.34, 0.48, 0.32, 0.36, 0.4];
	const person = (k) => {
		const i = k % mats.length;
		const g = new THREE.PlaneGeometry(1.74 * ratio[i], 1.74);
		g.translate(0, 0.87, 0);
		return new THREE.Mesh(g, mats[i]);
	};
	if (mats.length) {
		MAPA.crossings.forEach((cw, k) => {
			if (hash(k, 5) > 0.55) return;
			const nr = nearestRoad(cw[0], cw[1]);
			if (!nr || nr.d > 4) return;
			const g = person(k);
			scene.add(g);
			const hw = nr.road.w / 2 + 1.0;
			peoes.push({ g, cx: cw[0], cz: cw[1], rx: -nr.dz, rz: nr.dx, hw, pos: -hw, dir: 1, wait: hash(k, 9) * 8, hit: 0 });
		});
		// a espera nas paragens
		MAPA.stops.forEach((st, k) => {
			const nr = nearestRoad(st[0], st[1]);
			if (!nr) return;
			const rx = -nr.dz, rz = nr.dx;
			for (let j = 0; j < 1 + (k % 2); j++) {
				const g = person(k * 3 + j + 2);
				let x = st[0] + nr.dx * (j * 1.2 - 0.6), z = st[1] + nr.dz * (j * 1.2 - 0.6);
				if (onAsphalt(x, z, 0.2)) { x += rx * 2.2; z += rz * 2.2; }
				if (onAsphalt(x, z, 0.2)) { x -= rx * 4.4; z -= rz * 4.4; }
				if (onAsphalt(x, z, 0.2) || insideBuilding(x, z)) continue;
				g.position.set(x, H(x, z) + H_PASSEIO, z);
				scene.add(g);
				parados.push(g);
			}
		});
	}
}

// ------------------------------------------------------------- teclado
const keys = {};
addEventListener("keydown", e => {
	keys[e.code] = true;
	if (e.code === "KeyC") { S.cam = (S.cam + 1) % 3; toast(["Câmara: maquete", "Câmara: atrás do carro", "Câmara: perto"][S.cam], "#fff"); }
	if (e.code === "KeyR") reset();
	if (e.code === "KeyM") toggleSom();
	if (["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Space"].includes(e.code)) e.preventDefault();
	startAudio();
});
addEventListener("keyup", e => { keys[e.code] = false; });
addEventListener("wheel", e => { S.zoom = Math.max(0.45, Math.min(2.2, S.zoom * (e.deltaY > 0 ? 1.1 : 0.9))); }, { passive: true });
function reset() { S.x = S.start[0]; S.z = S.start[1]; S.yaw = S.start[2]; S.v = 0; }

// ------------------------------------------------------------- som do motor (leve)
let AC = null, osc = null, gain = null, somOn = true;
function startAudio() {
	if (AC) return;
	try {
		AC = new (window.AudioContext || window.webkitAudioContext)();
		osc = AC.createOscillator(); osc.type = "sawtooth";
		const f = AC.createBiquadFilter(); f.type = "lowpass"; f.frequency.value = 400;
		gain = AC.createGain(); gain.gain.value = 0.03;
		osc.connect(f); f.connect(gain); gain.connect(AC.destination); osc.start();
	} catch (e) { AC = null; }
}
function toggleSom() { somOn = !somOn; if (gain) gain.gain.value = somOn ? 0.03 : 0; }

// ------------------------------------------------------------- HUD
const $ = id => document.getElementById(id);
function falta(msg, pts, elim) {
	S.faults.push({ msg, pts, elim });
	toast(msg + (pts ? "  (-" + pts + ")" : ""), elim ? "#ff5a4a" : "#ffcc33");
	const ul = $("faltas");
	const li = document.createElement("li");
	li.textContent = msg;
	if (elim) li.style.color = "#ff7a6a";
	ul.prepend(li);
	while (ul.children.length > 6) ul.lastChild.remove();
	const total = S.faults.reduce((a, f) => a + f.pts, 0);
	$("pontos").textContent = total;
}
let toastT = 0;
function toast(t, col) { const el = $("toast"); el.textContent = t; el.style.color = col || "#fff"; el.style.opacity = 1; toastT = 3.5; }

// ------------------------------------------------------------- ciclo do jogo
const clock = new THREE.Clock();
let tempo = 0;
const camPos = new THREE.Vector3(), camLook = new THREE.Vector3();
let primeiro = true;
function loop() {
	const dt = Math.min(clock.getDelta(), 0.05);
	if (!started) { renderer.render(scene, camera); requestAnimationFrame(loop); return; }
	tempo += dt;
	updLuzes(tempo);

	// ---- conducao (arcada, mas com regras)
	const up = keys.KeyW || keys.ArrowUp, down = keys.KeyS || keys.ArrowDown;
	const left = keys.KeyA || keys.ArrowLeft, right = keys.KeyD || keys.ArrowRight;
	if (up) S.v += (S.v < 0 ? 8 : 3.4) * dt;
	if (down) S.v -= (S.v > 0.3 ? 8 : 2.2) * dt;
	if (keys.Space) S.v -= Math.sign(S.v) * Math.min(Math.abs(S.v), 11 * dt);
	if (!up && !down) S.v -= Math.sign(S.v) * Math.min(Math.abs(S.v), (0.6 + 0.02 * S.v * S.v) * dt);
	S.v = Math.max(-5, Math.min(S.v, 33));
	const maxSteer = 0.62 / (1 + Math.abs(S.v) / 10);
	const target = (left ? 1 : 0) - (right ? 1 : 0);
	S.steer += (target * maxSteer - S.steer) * Math.min(1, (target ? 4 : 7) * dt);
	S.yaw += S.v / 2.5 * Math.tan(S.steer) * dt;
	const fx = Math.sin(S.yaw), fz = Math.cos(S.yaw);
	let nx = S.x + fx * S.v * dt, nz = S.z + fz * S.v * dt;
	// predios: o carro nao entra
	if (S.crashCd > 0) S.crashCd -= dt;
	const corners = [[1.0, 2.0], [-1.0, 2.0], [1.0, -2.0], [-1.0, -2.0]].map(([a, b]) => [nx + Math.cos(S.yaw) * a + fx * b, nz - Math.sin(S.yaw) * a + fz * b]);
	if (corners.some(c => insideBuilding(c[0], c[1]))) {
		if (Math.abs(S.v) > 3 && S.crashCd <= 0) { falta("Bateu num prédio!", 10, true); S.crashCd = 2; }
		S.v = -S.v * 0.25; nx = S.x; nz = S.z;
	}
	// outros carros
	for (const a of ai) {
		if (Math.hypot(a.m.position.x - nx, a.m.position.z - nz) < 2.6) {
			if (Math.abs(S.v) > 2 && S.crashCd <= 0) { falta("Bateu noutro carro!", 10, true); S.crashCd = 2; }
			S.v = -S.v * 0.3; nx = S.x; nz = S.z; break;
		}
	}
	S.x = nx; S.z = nz;
	// limites do mapa
	if (Math.abs(S.x) > HALF - 5 || Math.abs(S.z) > HALF - 5) { S.x = Math.max(-HALF + 5, Math.min(HALF - 5, S.x)); S.z = Math.max(-HALF + 5, Math.min(HALF - 5, S.z)); S.v = 0; }
	const onRoad = onAsphalt(S.x, S.z, 0.3);
	const gy = H(S.x, S.z) + (onRoad ? H_ESTRADA : H_PASSEIO - 0.02);
	car.position.set(S.x, gy, S.z);
	const ahead = H(S.x + fx * 1.6, S.z + fz * 1.6) - H(S.x - fx * 1.6, S.z - fz * 1.6);
	car.rotation.set(-Math.atan2(ahead, 3.2), S.yaw, 0, "YXZ");
	car.rotation.z = -S.steer * S.v * 0.012;
	if (car.children[0] === carLow) for (const w of carLow.userData.wheels) w.rotation.x += S.v * dt / 0.33;

	// ---- regras
	const nr = nearestRoad(S.x, S.z);
	const kmh = Math.abs(S.v) * 3.6;
	const lim = nr && nr.road.ms ? nr.road.ms : 50;
	if (kmh > lim + 5) { S.speedT += dt; if (S.speedT > 2) { falta("Excesso de velocidade (" + Math.round(kmh) + " km/h numa rua de " + lim + ")", 5, kmh > lim + 30); S.speedT = -6; } }
	else S.speedT = Math.min(S.speedT, 0) + dt * 0.3;
	if (S.kerbCd > 0) S.kerbCd -= dt;
	if (!onRoad && kmh > 4 && S.kerbCd <= 0) { falta("Subiu ao passeio!", 5, false); S.kerbCd = 5; }
	// sentido proibido
	if (nr && nr.road.ow && nr.d < nr.road.w / 2 && kmh > 6) {
		if (fx * nr.dx + fz * nr.dz < -0.6) { if (!S.wrongCd || S.wrongCd <= 0) { falta("Sentido proibido!", 20, true); S.wrongCd = 8; } }
	}
	if (S.wrongCd > 0) S.wrongCd -= dt;
	// semaforo vermelho (o grupo depende da direcao em que vais)
	const myGrp = Math.abs(fx) > Math.abs(fz) ? 0 : 1;
	for (const s of sinais) {
		const dx = s.x - S.x, dz = s.z - S.z, d = Math.hypot(dx, dz);
		if (d < 6 && (dx * fx + dz * fz) > 0 && kmh > 8 && estado(myGrp, tempo) === "r" && tempo - s.last > 12) {
			s.last = tempo;
			falta("Passou um semáforo vermelho!", 0, true);
		}
	}

	// ---- peoes
	for (const p of peoes) {
		if (p.hit > 0) { p.hit -= dt; if (p.hit <= 0) { p.g.rotation.x = 0; } }
		else if (p.wait > 0) p.wait -= dt;
		else {
			p.pos += p.dir * 1.25 * dt;
			if (Math.abs(p.pos) >= p.hw) { p.pos = Math.sign(p.pos) * p.hw; p.dir = -p.dir; p.wait = 4 + hash(p.cx, tempo) * 6; }
		}
		const x = p.cx + p.rx * p.pos, z = p.cz + p.rz * p.pos;
		p.g.position.set(x, H(x, z) + (Math.abs(p.pos) > p.hw - 0.9 ? H_PASSEIO : H_ESTRADA), z);
		p.g.rotation.y = Math.atan2(camera.position.x - x, camera.position.z - z);
		const walking = p.wait <= 0 && p.hit <= 0;
		if (walking) p.g.position.y += Math.abs(Math.sin(tempo * 7)) * 0.04;
		const d = Math.hypot(x - S.x, z - S.z);
		if (d < 1.5 && kmh > 3 && p.hit <= 0) { falta("Atropelou um peão!", 0, true); p.hit = 5; p.g.rotation.x = -Math.PI / 2; S.v *= 0.3; }
		else if (walking && Math.abs(p.pos) < p.hw - 1 && d < 5 && kmh > 6 && !p.warned) { falta("Não cedeu passagem ao peão na passadeira", 10, false); p.warned = 8; }
		if (p.warned) { p.warned -= dt; if (p.warned <= 0) p.warned = 0; }
	}

	// ---- transito
	for (const a of ai) {
		const r = a.r;
		const [px, pz, dx, dz] = roadPoint(r, a.s);
		const fdx = dx * a.dir, fdz = dz * a.dir;
		let want = Math.min((r.ms || 50) * 0.8 / 3.6, 13);
		// para atras de ti
		const tx = S.x - px, tz = S.z - pz, ahead2 = tx * fdx + tz * fdz, lat = Math.abs(-tx * fdz + tz * fdx);
		if (ahead2 > 0 && ahead2 < 10 && lat < 3) want = 0;
		// para no vermelho
		const g = Math.abs(fdx) > Math.abs(fdz) ? 0 : 1;
		if (estado(g, tempo) !== "v") for (const s of sinais) {
			const sx = s.x - px, sz = s.z - pz, ah = sx * fdx + sz * fdz;
			if (ah > 2 && ah < 16 && Math.abs(-sx * fdz + sz * fdx) < 6) { want = 0; break; }
		}
		// peoes na passadeira
		for (const p of peoes) {
			const x = p.cx + p.rx * p.pos - px, z = p.cz + p.rz * p.pos - pz, ah = x * fdx + z * fdz;
			if (ah > 0 && ah < 9 && Math.abs(-x * fdz + z * fdx) < 3) { want = 0; break; }
		}
		a.v += Math.max(-6 * dt, Math.min(2.5 * dt, want - a.v));
		a.s += a.v * a.dir * dt;
		if (a.s > r.len || a.s < 0) {
			if (r.ow) a.s = 0; else { a.dir = -a.dir; a.s = Math.max(0, Math.min(r.len, a.s)); }
		}
		const lane = r.ow ? 0 : r.w / 4;
		// circula pela direita: a direita do sentido (fdx, fdz) e (-fdz, fdx)
		const cx = px - fdz * lane, cz = pz + fdx * lane;
		a.m.position.set(cx, H(cx, cz) + H_ESTRADA, cz);
		a.m.rotation.y = Math.atan2(fdx, fdz);
		if (a.m.userData.wheels) for (const w of a.m.userData.wheels) w.rotation.x += a.v * dt / 0.33;
	}

	// ---- chegada
	const dd = Math.hypot(S.x - DEST.p[0], S.z - DEST.p[1]);
	S.ring.rotation.y += dt;
	if (dd < 8 && !S.arrived) {
		S.arrived = true;
		const elim = S.faults.some(f => f.elim), pts = S.faults.reduce((a, f) => a + f.pts, 0);
		$("fim").style.display = "flex";
		$("fimTxt").innerHTML = (elim || pts > 30 ? "<h2 style='color:#ff6b5a'>REPROVADA</h2>" : "<h2 style='color:#5fd38d'>APROVADA!</h2>") +
			"<p>Chegaste ao " + DEST.n + " em " + Math.round(tempo) + " s.</p><p>Faltas: " + S.faults.length + " · pontos perdidos: " + pts + "</p>" +
			"<ul>" + S.faults.map(f => "<li" + (f.elim ? " style='color:#ff7a6a'" : "") + ">" + f.msg + "</li>").join("") + "</ul>";
	}

	// ---- camara: de cima e inclinada, a seguir o carro (C muda a distancia)
	const D0 = [[30, 27], [11, 6.2], [6.2, 2.6]][S.cam];
	const D = [D0[0] * S.zoom, D0[1] * S.zoom];
	camPos.set(S.x - fx * D[0], gy + D[1], S.z - fz * D[0]);
	camLook.set(S.x + fx * 6, gy + 0.8, S.z + fz * 6);
	if (primeiro) { camera.position.copy(camPos); primeiro = false; }
	camera.position.lerp(camPos, Math.min(1, 3.2 * dt));
	camera.lookAt(camLook);
	sol.position.set(S.x - 110, gy + 75, S.z + 60);
	for (const g of parados) g.rotation.y = Math.atan2(camera.position.x - g.position.x, camera.position.z - g.position.z);
	scene.userData.sky.position.copy(camera.position);
	sol.target.position.set(S.x, gy, S.z);

	// ---- HUD
	$("vel").textContent = Math.round(kmh);
	$("lim").textContent = lim;
	$("lim").parentElement.style.borderColor = kmh > lim + 5 ? "#ff3b2f" : "#d22";
	$("rua").textContent = nr && nr.road.n ? nr.road.n : "";
	const ang = Math.atan2(DEST.p[0] - S.x, DEST.p[1] - S.z) - S.yaw;
	$("seta").style.transform = "rotate(" + (-ang) + "rad)";
	$("dist").textContent = Math.round(dd) + " m";
	if (toastT > 0) { toastT -= dt; if (toastT <= 0) $("toast").style.opacity = 0; }
	if (osc) osc.frequency.value = 45 + kmh * 2.2 + (up ? 15 : 0);

	renderer.render(scene, camera);
	requestAnimationFrame(loop);
}
let started = false;
document.getElementById("go").onclick = () => { started = true; $("intro").style.display = "none"; startAudio(); };
document.getElementById("again").onclick = () => location.reload();
// primeira imagem por tras do menu
camera.position.set(S.x - 30, H(S.x, S.z) + 40, S.z - 30);
camera.lookAt(S.x, H(S.x, S.z), S.z);
car.position.set(S.x, H(S.x, S.z) + H_ESTRADA, S.z);
car.rotation.y = S.yaw;
loop();
