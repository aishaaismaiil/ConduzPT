const { chromium } = require('playwright');
(async () => {
	const out = process.argv[3];
	const b = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-webgl', '--ignore-gpu-blocklist'] });
	const p = await b.newPage({ viewport: { width: 1280, height: 760 } });
	const errs = []; p.on('pageerror', e => errs.push(e.message));
	await p.goto('file://' + process.argv[2]);
	await p.waitForTimeout(4000);
	await p.click('#go');
	// ao pe de predios: perto do Centro de Exames
	await p.evaluate(() => { S.x = DEST.p[0] - 20; S.z = DEST.p[1] + 25; S.yaw = 0.6; S.cam = 1; primeiro = true; });
	await p.waitForTimeout(2500);
	await p.screenshot({ path: out + '/b1.png' });
	await p.evaluate(() => { S.cam = 0; primeiro = true; });
	await p.waitForTimeout(2500);
	await p.screenshot({ path: out + '/b2.png' });
	await p.evaluate(() => { S.cam = 2; S.yaw = 2.4; primeiro = true; });
	await p.waitForTimeout(2500);
	await p.screenshot({ path: out + '/b3.png' });
	console.log('erros', errs, 'tris visiveis perto', await p.evaluate(() => { let t = 0; for (const L of LOD_PREDIOS) if (L.perto.visible) L.perto.children.forEach(m => t += m.geometry.attributes.position.count / 3); return Math.round(t); }), 'blocos', await p.evaluate(() => LOD_PREDIOS.length));
	await b.close();
})();
