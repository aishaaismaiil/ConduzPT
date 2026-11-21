const { chromium } = require('playwright');
(async () => {
	const out = process.argv[3];
	const b = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-webgl', '--ignore-gpu-blocklist'] });
	const p = await b.newPage({ viewport: { width: 1280, height: 760 } });
	const errs = []; p.on('pageerror', e => errs.push(e.message));
	await p.goto('file://' + process.argv[2]);
	await p.waitForTimeout(3000);
	await p.click('#go');
	await p.waitForTimeout(1500);
	await p.screenshot({ path: out + '/q0.png' });   // maquete
	await p.keyboard.down('KeyW'); await p.waitForTimeout(1500); await p.keyboard.up('KeyW');
	await p.keyboard.press('KeyC'); await p.keyboard.press('KeyC'); await p.waitForTimeout(1500);
	await p.screenshot({ path: out + '/q1.png' });   // perto
	await p.evaluate(() => { const s = sinais[3]; const nr = nearestRoad(s.x, s.z); S.x = s.x - nr.dx * 30 - nr.dz * nr.road.w / 4; S.z = s.z - nr.dz * 30 + nr.dx * nr.road.w / 4; S.yaw = Math.atan2(nr.dx, nr.dz); S.v = 0; S.cam = 0; primeiro = true; });
	await p.waitForTimeout(2000);
	await p.screenshot({ path: out + '/q2.png' });
	console.log('erros', errs);
	await b.close();
})();
