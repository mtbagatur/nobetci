// Use an existing Playwright installation; no browser download is needed.
// PLAYWRIGHT_MODULE=/path/to/playwright node scripts/grafana-screenshot.cjs
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');

(async () => {
  const browser = await chromium.launch({ headless: true });
  try {
    const page = await browser.newPage({ viewport: { width: 1600, height: 1320 }, deviceScaleFactor: 1 });
    const from = Date.parse('2026-12-08T20:48:00Z');
    const to = Date.parse('2026-12-08T21:00:00Z');
    const url = `http://localhost:3000/d/login-health?from=${from}&to=${to}&kiosk`;
    await page.goto(url, { waitUntil: 'networkidle' });
    await page.waitForFunction(() => {
      const text = document.body.innerText;
      return text.includes('2026-12-08 20:48:00') &&
        text.includes('KeycloakDbConnectionsHeldFast') && !text.includes('No data');
    }, null, { timeout: 30000 });
    await page.screenshot({ path: 'docs/examples/grafana/warm120-1/dashboard.png', fullPage: true });
    console.log(`Dashboard capture: ${url}`);
    console.log(await page.locator('body').innerText());
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
