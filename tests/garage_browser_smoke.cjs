// Real-browser smoke test for web/garage.html and the line-up panel of web/field.html
// (optional: needs Playwright + Chromium). Run against a server started with a
// throw-away data directory:  RMUC_DATA_DIR=$(mktemp -d) python3 server.py --port 18766
//   node tests/garage_browser_smoke.cjs http://127.0.0.1:18766 [screenshot.png]
const { chromium } = require('playwright');
const { readFile } = require('node:fs/promises');

(async () => {
  const base = process.argv[2] || 'http://127.0.0.1:8765';
  const shot = process.argv[3];
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1500, height: 1100 }, deviceScaleFactor: shot ? 2 : 1 });
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('console', (m) => { if (m.type() === 'error' && !m.text().includes('400')) errors.push(m.text()); });
  const check = (ok, what) => { if (!ok) throw new Error(`garage: ${what}`); };
  const status = () => page.textContent('#status');
  const untilStatus = (text) => page.waitForFunction((value) => document.querySelector('#status').textContent.startsWith(value), text);
  const name = `测试车 ${Date.now() % 100000}`;

  await page.goto(`${base}/garage.html`);
  await page.waitForFunction(() => document.getElementById('status').textContent.includes('内置车辆'), null, { timeout: 15000 });
  check((await page.locator('#vehicles li').count()) >= 7, 'built-in vehicles listed');
  check(await page.locator('#save').isDisabled(), 'built-in vehicle cannot be overwritten');
  check((await page.locator('#form input, #form select').count()) >= 60 + 16, 'form generated from the schema');
  // an out-of-range value is reported and blocks saving
  const field = (label, tag) => page.locator('#form label', { has: page.locator('span', { hasText: new RegExp(`^${label}$`) }) }).locator(tag);
  const speed = field('最高前进速度', 'input');
  await speed.fill('99');
  check(await page.locator('#save-as').isDisabled(), 'validation prevents saving immediately after editing');
  await page.waitForFunction(() => document.getElementById('status').textContent.startsWith('参数无效'));
  check((await status()).includes('chassis.max_speed_mps'), `error names the field (${await status()})`);
  check(await page.locator('#save-as').isDisabled(), 'invalid vehicle cannot be saved');
  // a valid edit: slower chassis, power-first; the rule table follows the choice
  await speed.fill('1.2');
  await field('最高横移速度', 'input').fill('1.0');
  await field('底盘类型（步兵）', 'select').selectOption('power_first');
  await page.waitForFunction(() => document.getElementById('status').textContent.includes('未保存'));
  check((await page.textContent('#attributes tbody tr:first-child')).includes('60 W'), 'power-first gives 60 W at level 1');
  await page.fill('#name', name);
  await page.waitForFunction(() => document.getElementById('status').textContent.includes('未保存'));
  await page.click('#save-as');
  await page.waitForFunction(() => document.getElementById('status').textContent.startsWith('已保存'));
  check((await page.locator('#vehicles li button.selected').textContent()).includes(name), 'saved vehicle is listed and selected');
  check(!(await page.locator('#save').isDisabled()), 'saved vehicle can be overwritten');
  if (shot) await page.screenshot({ path: shot, fullPage: true });

  const downloadEvent = page.waitForEvent('download');
  await page.click('#export');
  const download = await downloadEvent;
  const exported = JSON.parse(await readFile(await download.path(), 'utf8'));
  check(exported.name === name && exported.chassis.max_speed_mps === 1.2, 'downloaded JSON matches the saved vehicle');
  await page.locator('#import-file').setInputFiles({
    name: 'roundtrip.json', mimeType: 'application/json', buffer: Buffer.from(JSON.stringify(exported)),
  });
  await untilStatus('已读入文件');
  check((await page.locator('#name').inputValue()) === name, 'downloaded JSON reopens as a draft');
  check(await page.locator('#save').isDisabled(), 'import cannot overwrite the last saved vehicle');

  // Hold a response for the imported draft, then switch to a built-in. The
  // old result must not change the selected entry's status or buttons.
  let reportStarted, deliverReport;
  const started = new Promise((resolve) => { reportStarted = resolve; });
  const delivery = new Promise((resolve) => { deliverReport = resolve; });
  const checkRoute = async (route) => {
    const response = await route.fetch();
    reportStarted();
    await delivery;
    await route.fulfill({ response });
  };
  await page.route('**/api/field/vehicles/check', checkRoute);
  await speed.fill('99');
  await started;
  const builtIn = page.locator('#vehicles li button', { hasText: '麦轮步兵（默认）' });
  page.once('dialog', (dialog) => dialog.dismiss());
  await builtIn.click();
  check((await speed.inputValue()) === '99', 'cancelled discard keeps the draft');
  page.once('dialog', (dialog) => dialog.accept());
  await builtIn.click();
  await untilStatus('内置车辆');
  const responseEvent = page.waitForResponse((response) => response.url().endsWith('/api/field/vehicles/check'));
  deliverReport();
  await responseEvent;
  await page.unroute('**/api/field/vehicles/check', checkRoute);
  check((await status()).startsWith('内置车辆'), 'late validation cannot overwrite the selected vehicle');
  check(!(await page.locator('#save-as').isDisabled()), 'late validation leaves the new form usable');

  // the saved vehicle survives a reload and can be chosen for a start position
  await page.goto(`${base}/field.html`);
  await page.waitForFunction(() => document.getElementById('status').textContent.startsWith('已连接'), null, { timeout: 15000 });
  const first = page.locator('#lineup tr').first().locator('select');
  const options = await first.locator('option').allTextContents();
  check(options.some((o) => o.includes(name)), 'saved vehicle offered in the line-up');
  await first.selectOption({ label: `${name} ★` });
  await page.click('#apply');
  await page.waitForFunction(() => document.getElementById('status').textContent.startsWith('已重置'));
  check((await page.textContent('#sel-id')).includes(name), `robot uses the saved vehicle (${await page.textContent('#sel-id')})`);
  check((await page.textContent('#t-power')).includes('/ 60 W'), 'its power limit follows the rule choice');
  await page.click('#play');
  await page.focus('#field');
  await page.keyboard.down('KeyW');
  await page.waitForTimeout(2500);
  const v = parseFloat(await page.textContent('#t-speed'));
  await page.keyboard.up('KeyW');
  check(v > 1.0 && v <= 1.2 + 1e-6, `top speed follows the saved parameter (${v} m/s)`);
  await page.click('#play');

  // clean up: delete the vehicle again
  await page.goto(`${base}/garage.html`);
  await page.waitForFunction(() => document.getElementById('status').textContent.includes('内置车辆'));
  await page.locator('#vehicles li button', { hasText: name }).click();
  await page.waitForFunction(() => document.getElementById('status').textContent.startsWith('已保存的车辆'));
  page.once('dialog', (d) => d.accept());
  await page.click('#delete');
  await page.waitForFunction(() => document.getElementById('status').textContent.startsWith('已删除'));
  check((await page.locator('#vehicles li button', { hasText: name }).count()) === 0, 'vehicle deleted');

  // The API corruption tests exercise real unreadable entries. Inject the
  // same list item here without writing a bad file into the caller's garage.
  const badId = 'garage:000000000000';
  let showedBroken = false, removedBroken = false;
  await page.route('**/api/field/vehicles', async (route) => {
    const response = await route.fetch();
    const listing = await response.json();
    if (!removedBroken) {
      showedBroken = true;
      listing.vehicles.push({ id: badId, readonly: false, invalid: 'file is too large' });
    }
    await route.fulfill({ response, json: listing });
  });
  await page.route('**/api/field/vehicles/delete', async (route) => {
    if (route.request().postDataJSON().id !== badId) return route.continue();
    removedBroken = true;
    await route.fulfill({ json: { deleted: badId } });
  });
  await page.reload();
  await untilStatus('内置车辆');
  check(showedBroken, 'fixture listed a damaged entry');
  await page.locator('#vehicles button.broken', { hasText: badId }).click();
  await untilStatus('此存档无法读取');
  check(await page.locator('#form').isHidden(), 'damaged entry does not show unrelated parameters');
  check(await page.locator('#save-as').isDisabled(), 'damaged entry cannot be saved as a new vehicle');
  page.once('dialog', (dialog) => dialog.accept());
  await page.click('#delete');
  await untilStatus('已删除');
  check(removedBroken, 'damaged entry can be removed through the editor');
  check((await page.locator('#vehicles button.broken').count()) === 0, 'removed entry leaves the list');

  await page.setViewportSize({ width: 390, height: 850 });
  const widths = await page.evaluate(() => [innerWidth, document.documentElement.scrollWidth,
    ...Array.from(document.querySelectorAll('.table-scroll'), (table) => table.scrollWidth - table.clientWidth)]);
  check(widths[0] === widths[1], `small-screen layout stays within the viewport (${widths})`);
  check(widths.slice(2).every((difference) => difference > 0), 'wide tables scroll within the editor');
  check(errors.length === 0, `no page errors: ${errors.join(' | ')}`);
  await browser.close();
  console.log('PASS garage browser smoke');
})().catch((e) => { console.error(String(e)); process.exit(1); });
