const { chromium } = require('playwright-core');
const assert = require('node:assert/strict');
const endpoint = process.env.TEST_URL || 'http://127.0.0.1:14310';
const fs = require('node:fs');
fs.mkdirSync('.local', { recursive: true });

(async () => {
  const browser = await chromium.launch({ channel: 'chrome', headless: true });
  try {
    const page = await browser.newPage();
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));
    page.on('response', (r) => {
      if (r.status() >= 400) errors.push(r.url() + ' ' + r.status());
    });
    page.setDefaultTimeout(6000);
    const click = (name) => page.getByRole('button', { name, exact: true }).click();
    const wait = (name) => page.getByText(name, { exact: true }).first().waitFor();
    const select = (name, value) => page.getByLabel(name, { exact: true }).selectOption(value);
    async function shot(name) {
      await page.evaluate(() => document.fonts.ready);
      await page.screenshot({ path: '.local/' + name + '.png' });
      assert.equal(await page.evaluate(() => document.body.scrollWidth), page.viewportSize().width);
    }
    await page.goto(endpoint);
    await wait('Commit details');
    for (const width of [1440, 1024, 768, 390, 320]) {
      await page.setViewportSize({ width, height: 900 });
      await shot('live' + width);
    }
    await page.getByText('Merge telemetry into main').first().click();
    await wait('Parents');
    await click('View SQL');
    await wait('Behind the commit');
    await page.keyboard.press('Escape');
    await click('Back to selected commit');
    await click('Project guide');
    await click('Explore pull request #3');
    await wait('Merge blocked');
    await select('Simulate approval', 'reza');
    await wait('Ready to merge');
    await shot('mobile-pr');
    await select('Merge as', 'mina');
    await wait('Merge blocked');
    await page.setViewportSize({ width: 1366, height: 900 });
    await shot('review');
    await page.getByText(/^feature\/login ·/).click();
    await wait('13 commits');
    assert.equal(await page.getByLabel('Filter branch').inputValue(), 'feature/login');
    await select('Repository', '1');
    await wait('21 commits');
    await click('Access');
    await wait('Effective permissions');
    await page.getByText(/Inherited from Core/).waitFor();
    await click('Issues');
    await page.getByText('Search is slow on large repositories').first().click();
    await wait('Same here on Windows.');
    await click('Branches');
    await click('Compare');
    await wait('2 ahead, 6 behind');
    await select('Compare', 'feature/telemetry');
    await wait('0 ahead, 3 behind');
    await click('View feature/telemetry');
    await wait('Commit details');
    await select('Filter branch', 'fix/thrust');
    await page.getByLabel('Search commits').fill('zero thrust');
    assert.equal(await page.locator('.row').count(), 1);
    await page.getByLabel('Search commits').fill('no-match-000');
    await click('Clear filters');
    await wait('21 commits');
    assert.equal(await page.locator('.row').count(), 21);
    await select('Repository', '2');
    await wait('13 commits');
    await click('Issues');
    await wait('No entries in this repository.');
    await select('Repository', '3');
    await wait('2 commits');
    await select('Repository', '4');
    await wait('Root commit');
    assert.deepEqual(errors, []);
    console.log(
      'PASS Chrome: five viewport sizes, history, merge parents, SQL, guide, approval, role, access, issues, comparison, filters and all four repositories.',
    );
  } finally {
    await browser.close();
  }
})().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
