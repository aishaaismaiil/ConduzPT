// ------------------------------------------------------------- predios em 3D (Chelas: habitacao dos anos 60-80)
// Nada de fotografias: janelas recuadas com caixilho e peitoril, estores, varandas salientes (algumas em
// marquise), roupa a secar, ar condicionado, parabolicas, vasos, montras e portas no res-do-chao, cornija,
// platibanda e casa das maquinas no terraco; casas baixas com telhado de telha.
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
	const MATP = {
		parede: std({ map: tex("reboco_cor.jpg"), normalMap: tex("reboco_normal.jpg"), vertexColors: true, roughness: 0.95 }),
		vidro: std({ color: 0x2a3a48, roughness: 0.18, metalness: 0.35 }),
		branco: std({ vertexColors: true, roughness: 0.7 }),
		metal: std({ color: 0x2f3337, roughness: 0.55, metalness: 0.4 }),
	};
	MATP.parede.normalScale.set(0.7, 0.7);
	// as paredes e os vidros fazem sombra dos dois lados (senao o sol "passa" pelas janelas)
	MATP.parede.shadowSide = THREE.DoubleSide;
	MATP.vidro.shadowSide = THREE.DoubleSide;
	const CH = new Map();
	const chunk = (x, z) => {
		const k = Math.floor(x / 120) + "," + Math.floor(z / 120);
		if (!CH.has(k)) CH.set(k, { W: new Geo(), V: new Geo(), B: new Geo(), M: new Geo(), G: new Geo(), RT: new Geo(), RF: new Geo(), S: new Geo(),
			cx: (Math.floor(x / 120) + 0.5) * 120, cz: (Math.floor(z / 120) + 0.5) * 120 });
		return CH.get(k);
	};
	let gW, gV, gB, gM, gG, gRT, gRF, gS;
	// versao simples (para longe): parede lisa com janelas desenhadas
	const matLonge = (() => {
		const cv = document.createElement("canvas"); cv.width = cv.height = 64;
		const g = cv.getContext("2d");
		g.fillStyle = "#ffffff"; g.fillRect(0, 0, 64, 64);
		g.fillStyle = "#c9c3b8"; g.fillRect(16, 16, 32, 34);
		g.fillStyle = "#2a3542"; g.fillRect(19, 19, 26, 28);
		g.fillStyle = "#cfcfcf"; g.fillRect(19, 19, 26, 9);
		const t = new THREE.CanvasTexture(cv);
		t.wrapS = t.wrapT = THREE.RepeatWrapping;
		return std({ map: t, vertexColors: true, roughness: 0.95 });
	})();
	// guarda das varandas: um painel com barras desenhadas (em vez de dezenas de barras em 3D)
	const grade = (() => {
		const cv = document.createElement("canvas"); cv.width = 16; cv.height = 8;
		const g = cv.getContext("2d");
		g.clearRect(0, 0, 16, 8);
		g.fillStyle = "#ffffff"; g.fillRect(6, 0, 4, 8);
		const t = new THREE.CanvasTexture(cv);
		t.wrapS = t.wrapT = THREE.RepeatWrapping;
		t.magFilter = THREE.NearestFilter;
		return t;
	})();
	const matGrade = std({ color: 0x2f3337, map: grade, alphaTest: 0.5, side: THREE.DoubleSide, roughness: 0.5, metalness: 0.4 });
	const WHITE = new THREE.Color(0.93, 0.92, 0.88), CINZA = new THREE.Color(0.72, 0.71, 0.68);
	const ROUPA = ["#d9534f", "#f0ad4e", "#5bc0de", "#ffffff", "#9b59b6", "#5cb85c", "#f7e463", "#3b5998"].map(c => new THREE.Color(c));
	const PALETA_P = ["#efe6d2", "#f3d9a8", "#e8c4b0", "#d9e3e8", "#f5efe3", "#e6d5b8", "#f0c9a0", "#dfe5d0", "#f2e2c4", "#e9d0c9"];

	// caixa orientada: centro (x, y, z), dimensoes ao longo da parede (a), para fora (n) e altura
	function box(g, cx, cy, cz, dx, dz, la, ln, h, col, uvScale, faces) {
		const nx = -dz, nz = dx;
		const P = (sa, sn, sy) => V(cx + dx * sa + nx * sn, cy + sy, cz + dz * sa + nz * sn);
		const a = la / 2, n = ln / 2;
		const v = [P(-a, -n, 0), P(a, -n, 0), P(a, n, 0), P(-a, n, 0), P(-a, -n, h), P(a, -n, h), P(a, n, h), P(-a, n, h)];
		const u = uvScale ? (w, hh) => [[0, 0], [w / uvScale, 0], [w / uvScale, hh / uvScale], [0, hh / uvScale]] : () => undefined;
		g.quad(v[3], v[2], v[6], v[7], col, u(la, h));   // frente (para fora)
		if (faces !== "frente") g.quad(v[1], v[0], v[4], v[5], col, u(la, h));   // tras
		g.quad(v[0], v[3], v[7], v[4], col, u(ln, h));
		g.quad(v[2], v[1], v[5], v[6], col, u(ln, h));
		g.quad(v[7], v[6], v[5], v[4], col, u(la, ln));   // topo
		if (faces === "tudo") g.quad(v[0], v[1], v[2], v[3], col, u(la, ln));   // fundo
	}
	// retangulo vertical na parede (offset "o" para fora da parede)
	function wallRect(g, ax, az, dx, dz, s0, s1, y0, y1, o, col, uv) {
		const nx = -dz, nz = dx;
		const p = (s, y) => V(ax + dx * s + nx * o, y, az + dz * s + nz * o);
		g.quad(p(s0, y0), p(s1, y0), p(s1, y1), p(s0, y1), col, uv);
	}

	for (const b of MAPA.blds) {
		{
			const q = b.p[0];
			const C0 = chunk(q[0], q[1]);
			gW = C0.W; gV = C0.V; gB = C0.B; gM = C0.M; gG = C0.G; gRT = C0.RT; gRF = C0.RF; gS = C0.S;
		}
		let poly = b.p.slice();
		if (poly.length > 2 && poly[0][0] === poly[poly.length - 1][0] && poly[0][1] === poly[poly.length - 1][1]) poly.pop();
		if (poly.length < 3) continue;
		let area = 0;
		for (let i = 0; i < poly.length; i++) { const a = poly[i], c = poly[(i + 1) % poly.length]; area += a[0] * c[1] - c[0] * a[1]; }
		if (area > 0) poly.reverse();
		let base = Infinity, cx = 0, cz = 0;
		for (const p of poly) { base = Math.min(base, H(p[0], p[1])); cx += p[0]; cz += p[1]; }
		cx /= poly.length; cz /= poly.length;
		base -= 0.6;
		const hgt = Math.max(4, b.h || 9);
		const casa = hgt < 9 && poly.length <= 6;          // moradia antiga, telhado de telha
		const FH = casa ? 3.3 : 2.85 + 0.25 * hash(cx, cz); // altura do andar
		const floors = Math.max(1, Math.round(hgt / FH));
		const top = base + 0.6 + floors * FH;
		const seed = hash(cx * 1.3, cz * 0.7);
		const wallCol = new THREE.Color(PALETA_P[Math.floor(seed * PALETA_P.length)]).multiplyScalar(0.9 + 0.12 * hash(cz, cx));
		const darkCol = wallCol.clone().multiplyScalar(0.62);
		const BW = 3.1 + 0.5 * hash(cx, cz + 2);            // largura de cada "vao" (janela)
		const temVarandas = !casa && floors >= 3 && hash(cx + 5, cz) < 0.75;
		const marquises = hash(cx, cz + 9);
		const corCaixilho = hash(cx + 2, cz + 2) < 0.6 ? WHITE : new THREE.Color(0.55, 0.42, 0.3);
		const corEstore = hash(cx + 4, cz) < 0.5 ? new THREE.Color(0.85, 0.82, 0.75) : new THREE.Color(0.55, 0.6, 0.55);
		const groundY = base + 0.6;

		for (let i = 0; i < poly.length; i++) {
			const a = poly[i], c = poly[(i + 1) % poly.length];
			const L = Math.hypot(c[0] - a[0], c[1] - a[1]);
			if (L < 0.05) continue;
			const dx = (c[0] - a[0]) / L, dz = (c[1] - a[1]) / L;
			const nx = -dz, nz = dx;
			// versao de longe: uma parede so, com as janelas desenhadas
			wallRect(gS, a[0], a[1], dx, dz, 0, L, base, top, 0, wallCol, [[0, 0], [L / BW, 0], [L / BW, (top - groundY) / FH], [0, (top - groundY) / FH]]);
			// faixa de base (sombra de contacto) e fundacao ate ao terreno
			wallRect(gW, a[0], a[1], dx, dz, 0, L, base, groundY, 0, darkCol, [[0, 0], [L / 3, 0], [L / 3, 0.2], [0, 0.2]]);
			const nb = L >= 2.4 ? Math.max(1, Math.floor(L / BW)) : 0;
			const bw = nb ? L / nb : L;
			const fronteRua = onAsphalt(a[0] + dx * L / 2 + nx * 6, a[1] + dz * L / 2 + nz * 6, 0);
			for (let f = 0; f < floors; f++) {
				const y0 = groundY + f * FH, y1 = y0 + FH;
				const shade = f === 0 ? darkCol.clone().lerp(wallCol, 0.55) : wallCol;
				const uvW = (s0, s1, ya, yb) => [[s0 / 3, ya / 3], [s1 / 3, ya / 3], [s1 / 3, yb / 3], [s0 / 3, yb / 3]];
				if (!nb) { wallRect(gW, a[0], a[1], dx, dz, 0, L, y0, y1, 0, shade, uvW(0, L, y0, y1)); continue; }
				for (let k = 0; k < nb; k++) {
					const s0 = k * bw, s1 = s0 + bw, sm = (s0 + s1) / 2;
					const h1 = hash(cx + k * 3.1 + i, cz + f * 7.3);
					const h2 = hash(cz + k * 1.7, cx + f * 2.9 + i);
					// ---------------- res-do-chao
					if (f === 0 && !casa) {
						if (fronteRua && h1 < 0.55) {
							// montra com letreiro colorido por cima
							const ww = bw * 0.84, x0 = sm - ww / 2, x1 = sm + ww / 2;
							wallRect(gW, a[0], a[1], dx, dz, s0, x0, y0, y1, 0, shade, uvW(s0, x0, y0, y1));
							wallRect(gW, a[0], a[1], dx, dz, x1, s1, y0, y1, 0, shade, uvW(x1, s1, y0, y1));
							wallRect(gW, a[0], a[1], dx, dz, x0, x1, y0, y0 + 0.3, 0, shade, uvW(x0, x1, y0, y0 + 0.3));
							wallRect(gW, a[0], a[1], dx, dz, x0, x1, y0 + 2.45, y1, 0, shade, uvW(x0, x1, y0 + 2.45, y1));
							wallRect(gV, a[0], a[1], dx, dz, x0, x1, y0 + 0.3, y0 + 2.45, -0.12, WHITE);
							for (const [p0, p1] of [[x0, x0 + 0.06], [x1 - 0.06, x1], [sm - 0.03, sm + 0.03]]) wallRect(gB, a[0], a[1], dx, dz, p0, p1, y0 + 0.3, y0 + 2.45, -0.1, CINZA);
							const sc = new THREE.Color().setHSL(h2, 0.55, 0.45);
							box(gB, a[0] + dx * sm + nx * 0.05, y0 + 2.5, a[1] + dz * sm + nz * 0.05, dx, dz, ww, 0.12, 0.42, sc, 0, "frente");
							if (h2 < 0.35) box(gB, a[0] + dx * sm + nx * 0.6, y0 + 2.42, a[1] + dz * sm + nz * 0.6, dx, dz, ww, 1.2, 0.06, new THREE.Color().setHSL(h2 * 3 % 1, 0.5, 0.5));   // toldo
							continue;
						}
						if (k === Math.floor(nb / 2) && i === 0) {
							// porta do predio, recuada
							const ww = 1.4, x0 = sm - ww / 2, x1 = sm + ww / 2;
							wallRect(gW, a[0], a[1], dx, dz, s0, x0, y0, y1, 0, shade, uvW(s0, x0, y0, y1));
							wallRect(gW, a[0], a[1], dx, dz, x1, s1, y0, y1, 0, shade, uvW(x1, s1, y0, y1));
							wallRect(gW, a[0], a[1], dx, dz, x0, x1, y0 + 2.4, y1, 0, shade, uvW(x0, x1, y0 + 2.4, y1));
							wallRect(gM, a[0], a[1], dx, dz, x0, x1, y0, y0 + 2.4, -0.3, WHITE);
							box(gB, a[0] + dx * sm + nx * 0.35, y0 + 2.45, a[1] + dz * sm + nz * 0.35, dx, dz, ww + 0.6, 0.7, 0.12, CINZA);   // pala
							continue;
						}
					}
					// ---------------- janela recuada (ou porta de varanda)
					const varanda = temVarandas && f >= 1 && (k % 2 === (i % 2)) && h1 < 0.8;
					const ww = varanda ? bw * 0.42 : bw * (casa ? 0.36 : 0.48);
					const yb = varanda ? y0 + 0.05 : y0 + 0.9, yt = y0 + (varanda ? 2.25 : 2.2);
					const x0 = sm - ww / 2, x1 = sm + ww / 2, R = 0.2;
					wallRect(gW, a[0], a[1], dx, dz, s0, x0, y0, y1, 0, shade, uvW(s0, x0, y0, y1));
					wallRect(gW, a[0], a[1], dx, dz, x1, s1, y0, y1, 0, shade, uvW(x1, s1, y0, y1));
					wallRect(gW, a[0], a[1], dx, dz, x0, x1, y0, yb, 0, shade, uvW(x0, x1, y0, yb));
					wallRect(gW, a[0], a[1], dx, dz, x0, x1, yt, y1, 0, shade, uvW(x0, x1, yt, y1));
					// ombreiras (lados do recuo)
					const rv = wallCol.clone().multiplyScalar(0.78);
					const P = (s, y, o) => V(a[0] + dx * s + nx * o, y, a[1] + dz * s + nz * o);
					gB.quad(P(x0, yb, 0), P(x0, yb, -R), P(x0, yt, -R), P(x0, yt, 0), rv);
					gB.quad(P(x1, yb, -R), P(x1, yb, 0), P(x1, yt, 0), P(x1, yt, -R), rv);
					gB.quad(P(x0, yt, 0), P(x0, yt, -R), P(x1, yt, -R), P(x1, yt, 0), rv.clone().multiplyScalar(0.7));
					gB.quad(P(x0, yb, -R), P(x0, yb, 0), P(x1, yb, 0), P(x1, yb, -R), rv);
					// vidro + estore (parte de cima, as vezes meio descido) + caixilho
					const est = h2 < 0.65 ? (0.15 + 0.6 * hash(h1, h2)) : 0;
					const ys = yt - (yt - yb) * est;
					wallRect(gV, a[0], a[1], dx, dz, x0, x1, yb, ys, -R, WHITE);
					if (est > 0) wallRect(gB, a[0], a[1], dx, dz, x0, x1, ys, yt, -R + 0.01, corEstore);
					wallRect(gB, a[0], a[1], dx, dz, sm - 0.035, sm + 0.035, yb, ys, -R + 0.02, corCaixilho);
					wallRect(gB, a[0], a[1], dx, dz, x0, x1, ys - 0.04, ys, -R + 0.02, corCaixilho);
					if (!varanda) {
						box(gB, a[0] + dx * sm + nx * 0.05, yb - 0.06, a[1] + dz * sm + nz * 0.05, dx, dz, ww + 0.2, 0.22, 0.06, CINZA, 0, "frente");   // peitoril
						if (h2 > 0.93) box(gB, a[0] + dx * (sm + ww * 0.9) + nx * 0.25, yb + 0.3, a[1] + dz * (sm + ww * 0.9) + nz * 0.25, dx, dz, 0.7, 0.3, 0.45, WHITE);   // ar condicionado
					}
					// varanda saliente (laje + guarda), as vezes fechada em marquise
					if (varanda) {
						const D = 1.05, vw = bw * 0.92;
						const vx = a[0] + dx * sm + nx * (D / 2), vz = a[1] + dz * sm + nz * (D / 2);
						box(gB, vx, y0 - 0.05, vz, dx, dz, vw, D, 0.16, wallCol.clone().multiplyScalar(1.05), 0, "tudo");
						const fechada = marquises < 0.5 && h2 < 0.55;
						if (fechada) {
							// marquise: guarda baixa + vidros com caixilho de aluminio
							box(gB, vx, y0 + 0.1, vz, dx, dz, vw, D, 0.85, wallCol.clone().multiplyScalar(0.96));
							const fx = a[0] + dx * sm + nx * (D + 0.01), fz = a[1] + dz * sm + nz * (D + 0.01);
							wallRect(gV, fx - dx * sm, fz - dz * sm, dx, dz, sm - vw / 2, sm + vw / 2, y0 + 0.95, y0 + 2.4, 0, WHITE);
							for (let q = 0; q <= 4; q++) {
								const s = sm - vw / 2 + vw * q / 4;
								wallRect(gB, fx - dx * sm, fz - dz * sm, dx, dz, s - 0.03, s + 0.03, y0 + 0.95, y0 + 2.4, 0.01, CINZA);
							}
							box(gB, vx, y0 + 2.4, vz, dx, dz, vw, D, 0.08, CINZA);
						} else {
							// guarda de ferro: corrimao + painel com barras (frente e lados)
							box(gM, vx + nx * (D / 2 - 0.03), y0 + 0.95, vz + nz * (D / 2 - 0.03), dx, dz, vw, 0.05, 0.05, CINZA);
							{
								const ex = vx + nx * (D / 2 - 0.03), ez = vz + nz * (D / 2 - 0.03);
								const Pp = (sA, sN, y) => V(ex + dx * sA + nx * sN, y, ez + dz * sA + nz * sN);
								const nbars = vw / 0.14;
								gG.quad(Pp(-vw / 2, 0, y0 + 0.11), Pp(vw / 2, 0, y0 + 0.11), Pp(vw / 2, 0, y0 + 0.95), Pp(-vw / 2, 0, y0 + 0.95), CINZA, [[0, 0], [nbars, 0], [nbars, 1], [0, 1]]);
								const nside = D / 0.14;
								for (const sd of [-1, 1]) gG.quad(Pp(sd * vw / 2, -D, y0 + 0.11), Pp(sd * vw / 2, 0, y0 + 0.11), Pp(sd * vw / 2, 0, y0 + 0.95), Pp(sd * vw / 2, -D, y0 + 0.95), CINZA, [[0, 0], [nside, 0], [nside, 1], [0, 1]]);
							}
							// vida na varanda: roupa a secar, vasos, parabolica
							const hv = hash(h1 * 7, h2 * 3);
							if (hv < 0.35) {
								for (let q = 0; q < 4; q++) {
									const s = -vw / 2 + 0.35 + q * (vw - 0.7) / 3;
									box(gB, vx + dx * s + nx * 0.1, y0 + 1.3, vz + dz * s + nz * 0.1, dx, dz, 0.35, 0.02, 0.55, ROUPA[Math.floor(hash(q, hv * 9) * ROUPA.length)]);
								}
							} else if (hv < 0.6) {
								for (let q = 0; q < 3; q++) {
									const s = -vw / 2 + 0.4 + q * 0.5;
									box(gB, vx + dx * s + nx * 0.25, y0 + 0.11, vz + dz * s + nz * 0.25, dx, dz, 0.3, 0.3, 0.3, new THREE.Color(0.7, 0.38, 0.25));
									box(gB, vx + dx * s + nx * 0.25, y0 + 0.4, vz + dz * s + nz * 0.25, dx, dz, 0.38, 0.38, 0.35, new THREE.Color(0.3, 0.55, 0.25));
								}
							} else if (hv < 0.68) {
								box(gB, vx + dx * (vw / 2 - 0.4) + nx * 0.2, y0 + 1.1, vz + dz * (vw / 2 - 0.4) + nz * 0.2, dx, dz, 0.6, 0.12, 0.6, WHITE);
							}
						}
					}
				}
			}
			// cornija no topo
			box(gB, a[0] + dx * L / 2 + nx * 0.12, top - 0.1, a[1] + dz * L / 2 + nz * 0.12, dx, dz, L + 0.3, 0.42, 0.32, wallCol.clone().multiplyScalar(1.08), 0, "tudo");
		}
		// ---------------- telhado
		if (casa) {
			const apex = V(cx, top + Math.min(2.8, Math.sqrt(Math.abs(area) / 2) * 0.25), cz);
			const rc = new THREE.Color(0.95 + 0.1 * hash(cx + 1, cz), 0.95, 0.95);
			for (let i = 0; i < poly.length; i++) {
				const a = poly[i], c = poly[(i + 1) % poly.length];
				// o telhado sai 40 cm para fora das paredes (beiral)
				const ea = [a[0] + (a[0] - cx) * 0.06, a[1] + (a[1] - cz) * 0.06], ec = [c[0] + (c[0] - cx) * 0.06, c[1] + (c[1] - cz) * 0.06];
				gRT.tri(V(ea[0], top + 0.2, ea[1]), V(ec[0], top + 0.2, ec[1]), apex, rc, [ea[0] / 2.5, ea[1] / 2.5], [ec[0] / 2.5, ec[1] / 2.5], [cx / 2.5, cz / 2.5 + 0.6]);
			}
		} else {
			const tri = THREE.ShapeUtils.triangulateShape(poly.map(p => new THREE.Vector2(p[0], p[1])), []);
			const rc = new THREE.Color(0.85 + 0.1 * hash(cx, cz + 3), 0.84, 0.8);
			for (const t of tri) {
				const p0 = poly[t[0]], p1 = poly[t[1]], p2 = poly[t[2]];
				gRF.tri(V(p0[0], top, p0[1]), V(p2[0], top, p2[1]), V(p1[0], top, p1[1]), rc, [p0[0] / 5, p0[1] / 5], [p2[0] / 5, p2[1] / 5], [p1[0] / 5, p1[1] / 5]);
			}
			// platibanda
			for (let i = 0; i < poly.length; i++) {
				const a = poly[i], c = poly[(i + 1) % poly.length];
				const L = Math.hypot(c[0] - a[0], c[1] - a[1]);
				if (L < 0.05) continue;
				const dx = (c[0] - a[0]) / L, dz = (c[1] - a[1]) / L;
				box(gB, (a[0] + c[0]) / 2 - (-dz) * 0.12, top, (a[1] + c[1]) / 2 - dx * 0.12, dx, dz, L, 0.25, 0.9, wallCol);
			}
			// casa das maquinas, deposito de agua e antenas
			if (Math.abs(area) > 120) {
				const d0 = poly[0], d1 = poly[1], L = Math.hypot(d1[0] - d0[0], d1[1] - d0[1]) || 1;
				const dx = (d1[0] - d0[0]) / L, dz = (d1[1] - d0[1]) / L;
				box(gB, cx, top, cz, dx, dz, 3.2, 3.0, 2.6, wallCol.clone().multiplyScalar(0.95));
				box(gB, cx, top + 2.6, cz, dx, dz, 3.5, 3.3, 0.15, CINZA);
				box(gB, cx + dx * 4, top, cz + dz * 4, dx, dz, 1.4, 1.4, 1.2, new THREE.Color(0.6, 0.62, 0.65));
				for (let q = 0; q < 3; q++) box(gM, cx - dx * (3 + q * 1.5) + (-dz) * 1.5, top, cz - dz * (3 + q * 1.5) + dx * 1.5, dx, dz, 0.05, 0.05, 2.2 + q * 0.4, CINZA);
			}
		}
		const rec = { poly, top };
		const keys = new Set(poly.map(p => key(p[0], p[1])));
		keys.add(key(cx, cz));
		for (const k of keys) { if (!BG.has(k)) BG.set(k, []); BG.get(k).push(rec); }
	}
	let tris = 0, trisLonge = 0;
	const LOD = [];
	for (const C0 of CH.values()) {
		const perto = new THREE.Group(), longe = new THREE.Group();
		const ms = [C0.W.mesh(MATP.parede, true), C0.V.mesh(MATP.vidro, true), C0.B.mesh(MATP.branco, false), C0.M.mesh(MATP.metal, false),
			C0.G.mesh(matGrade, false)];
		for (const m of ms) { if (m.geometry.attributes.position.count) { perto.add(m); tris += m.geometry.attributes.position.count / 3; } }
		const ml = C0.S.mesh(matLonge, true);
		longe.add(ml);
		trisLonge += ml.geometry.attributes.position.count / 3;
		// os telhados sao iguais perto e longe
		for (const m of [C0.RT.mesh(MAT.telha, true), C0.RF.mesh(MAT.terraco, true)]) if (m.geometry.attributes.position.count) scene.add(m);
		scene.add(perto, longe);
		longe.visible = false;
		LOD.push({ x: C0.cx, z: C0.cz, perto, longe });
	}
	window.LOD_PREDIOS = LOD;
	window.TRIS_LONGE = trisLonge;
	console.log("predios 3D: triangulos =", tris, "blocos =", CH.size);
	window.TRIS_PREDIOS = tris;
}
