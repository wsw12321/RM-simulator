// Real-browser smoke test for web/field.html (optional: needs Playwright + Chromium).
//   node tests/field_browser_smoke.cjs http://127.0.0.1:8765 [screenshot.png]
const { chromium } = require('playwright');

(async () => {
  const base = process.argv[2] || 'http://127.0.0.1:8765';
  const shot = process.argv[3];
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1500, height: 1000 }, deviceScaleFactor: shot ? 2 : 1 });
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
  await page.goto(`${base}/field.html`);
  await page.waitForFunction(() => document.getElementById('status').textContent.startsWith('已连接'), null, { timeout: 15000 });
  const check = (ok, what) => { if (!ok) throw new Error(`field page: ${what}`); };
  check((await page.locator('#robot option').count()) === 4, 'four robots listed');
  check((await page.textContent('#f-size')).includes('28 × 15'), 'field size shown');
  // the canvas is painted (not a single flat colour)
  const colours = await page.evaluate(() => {
    const c = document.getElementById('field'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data, seen = new Set();
    for (let i = 0; i < d.length; i += 4 * 997) seen.add(`${d[i] >> 4},${d[i + 1] >> 4},${d[i + 2] >> 4}`);
    return seen.size;
  });
  check(colours > 20, `terrain rendered (${colours} colour buckets)`);
  await page.click('#reset');
  await page.waitForFunction(() => document.getElementById('status').textContent.startsWith('已重置'));
  const before = await page.textContent('#t-pos');
  await page.click('#play');
  await page.focus('#field');
  await page.keyboard.down('KeyW');
  await page.waitForTimeout(1500);
  await page.keyboard.up('KeyW');
  await page.waitForTimeout(300);
  const after = await page.textContent('#t-pos');
  check(before !== after, `robot moved (${before} -> ${after})`);
  const x0 = parseFloat(before), x1 = parseFloat(after);
  check(x1 > x0 + 0.5, `robot drove forward (${x0} -> ${x1})`);
  // pointer probe over the red high point: 800 mm above the floor
  const box = await page.locator('#field').boundingBox();
  await page.mouse.move(box.x + box.width * (1.4 / 28), box.y + box.height * (1 - 12.2 / 15));
  const probed = parseFloat(await page.textContent('#p-ground'));
  check(Math.abs(probed - 800) <= 3, `probe shows the 800 mm high point (${probed})`);
  check((await page.textContent('#p-zones')).includes('red_high_point'), 'probe shows the zone');
  await page.click('#play');
  if (shot) await page.screenshot({ path: shot, fullPage: true });

  const status = () => page.textContent('#status');
  const state = async () => (await page.request.get(`${base}/api/field/state`)).json();
  const untilStatus = (text) => page.waitForFunction((value) => document.querySelector('#status').textContent.startsWith(value), text);
  await page.click('#reset');
  await untilStatus('已重置');
  await page.selectOption('#robot', 'R2');
  await page.selectOption('#robot', 'B1');
  await page.selectOption('#robot', 'R1');
  check((await state()).tick === 0, 'changing the selected vehicle while paused does not advance time');

  // Delay only the first step and ensure reset waits for the response.
  let enterStep, resumeStep;
  const stepStarted = new Promise((resolve) => { enterStep = resolve; });
  const finishStep = new Promise((resolve) => { resumeStep = resolve; });
  let stepRequests = 0, resetRequests = 0;
  page.on('request', (request) => {
    if (request.method() === 'POST' && request.url().endsWith('/api/field/reset')) resetRequests++;
  });
  await page.route('**/api/field/step', async (route) => {
    if (++stepRequests === 1) {
      enterStep();
      await finishStep;
    }
    await route.continue();
  });
  await page.click('#play');
  await stepStarted;
  await page.click('#apply');
  check(await page.locator('#play').isDisabled(), 'play disabled while reset waits');
  check(await page.locator('#reset').isDisabled(), 'both reset controls wait for the in-flight step');
  check(await page.locator('#robot').isDisabled(), 'vehicle selection disabled during reset');
  check(resetRequests === 0, 'reset request did not race the in-flight step');
  resumeStep();
  await untilStatus('已重置');
  check(resetRequests === 1, 'one reset request');
  check((await state()).tick === 0, 'reset state and displayed state agree');
  check((await page.textContent('#f-time')).includes('tick 0'), 'stale step response did not overwrite the reset telemetry');
  await page.unroute('**/api/field/step');

  // Replace the underlying session while this page is paused. Retrying an old
  // step must not advance the new run, even when the new robot has the same ID.
  const replacement = await page.request.post(`${base}/api/field/reset`, {
    headers: { 'X-Sandbox-Client': '1' }, data: { robots: [{ id: 'R1', team: 'blue' }] },
  });
  check(replacement.ok(), 'second client can reset the local session');
  await page.click('#play');
  await untilStatus('对局已在其他页面重置');
  check((await state()).tick === 0, 'old browser did not advance the new match');
  check(await page.locator('#play').isDisabled(), 'start disabled pending sync');
  await page.click('#refresh');
  await untilStatus('已连接');
  check((await page.locator('#robot option').count()) === 1, 'one robot listed after sync');
  check((await page.textContent('#sel-id')).includes('蓝方'), 'same ID uses newly synced team');
  await page.click('#play');
  await page.waitForFunction(() => !document.querySelector('#f-time').textContent.endsWith('tick 0'));
  await page.evaluate(() => window.dispatchEvent(new Event('blur')));
  await untilStatus('页面失去焦点');
  check((await page.textContent('#play')).includes('开始'), 'window focus loss stops the simulation');
  await page.click('#reset');
  await untilStatus('已重置');
  check((await status()).startsWith('已重置'), 'manual reset remains available after recovery');
  // Return the shared test server to its normal starting lineup.
  const meta = await (await page.request.get(`${base}/api/field/meta`)).json();
  await page.request.post(`${base}/api/field/reset`, { headers: { 'X-Sandbox-Client': '1' }, data: meta.default_session });
  check(errors.filter((e) => !e.includes('409')).length === 0, `no unexpected page errors: ${errors.join(' | ')}`);
  await browser.close();
  console.log('PASS field browser smoke');
})().catch((e) => { console.error(String(e)); process.exit(1); });
