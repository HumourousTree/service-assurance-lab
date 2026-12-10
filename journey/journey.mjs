// User-journey check for the crew allocation app.
// Opens the live app in a fresh, empty browser (nothing is shared with the work laptop),
// pastes a made-up roster, opens the daily sheet and checks it was filled in correctly.
// The result is sent to Application Insights as an availability result, next to the 5-minute checks.
//
//   APP_URL=https://humouroustree.github.io/crew-allocation/ \
//   APPINSIGHTS_CONNECTION_STRING='InstrumentationKey=...;IngestionEndpoint=...' node journey/journey.mjs
import { chromium } from 'playwright';
import { randomUUID } from 'node:crypto';

const APP_URL = process.env.APP_URL || 'https://humouroustree.github.io/crew-allocation/';
const TEST_NAME = 'User journey: roster to daily sheet';
const RUN_LOCATION = process.env.RUN_LOCATION || 'GitHub Actions';

// Made-up names only. Dated Mon 30 Nov 2026 so it never lands on a real day's roster.
const ROSTER = `Mon 30th Nov 2026 DEMO (made-up names)
Alex Demo 7:30a 30 2:00p 6:00a Line
Sam Sample 8:30a 2:30p 6:00a Sales
Jo Example 7:00a 30 3:00p 7:30a Restaurant Manager
Pat Test 6:30a 30 1:00p 6:00a Franchisee Cook
Chris Mock 4:30p 9:30p 5:00a Line
Dana Trial 5:00p 10:30p 5:30a Line`;
const EXPECT_NAMES = ['Alex', 'Sam', 'Jo', 'Pat', 'Chris', 'Dana'];

const steps = [];
async function step(name, fn) {
  const t0 = Date.now();
  try { await fn(); steps.push(`${name}: ok (${Date.now() - t0} ms)`); }
  catch (e) { steps.push(`${name}: FAILED (${(e.message || String(e)).split('\n')[0]})`); throw e; }
}

const started = new Date();
let success = false, version = '?';
const browser = await chromium.launch();
try {
  const page = await (await browser.newContext()).newPage();
  page.on('dialog', d => d.accept()); // the app confirms an import with an alert box
  await step('Open app', async () => {
    const res = await page.goto(APP_URL, { waitUntil: 'load', timeout: 30000 });
    if (!res || res.status() !== 200) throw new Error(`HTTP ${res && res.status()}`);
    await page.getByRole('heading', { name: /Daily Crew Allocation/ }).waitFor({ timeout: 15000 });
    version = (await page.locator('.ver').first().textContent())?.trim() || '?';
  });
  await step('Paste made-up roster', async () => {
    await page.locator('#paste').fill(ROSTER);
    await page.getByRole('button', { name: 'Read pasted text' }).click();
    await page.locator('#datepick').evaluate(el => el.value).then(v => {
      if (v !== '2026-11-30') throw new Error(`roster went to ${v}, expected 2026-11-30`);
    });
  });
  await step('Daily sheet filled in', async () => {
    await page.getByText('3. Daily sheet', { exact: true }).click();
    const sheet = page.locator('.sheet').first();
    await sheet.waitFor({ timeout: 10000 });
    const text = await sheet.innerText();
    const missing = EXPECT_NAMES.filter(n => !text.includes(n));
    if (missing.length) throw new Error(`missing on sheet: ${missing.join(', ')}`);
    if (text.includes('NOT PLACED')) throw new Error('some people were not placed');
    if (!text.includes('30/11/2026')) throw new Error('sheet date is wrong');
  });
  success = true;
} catch { /* recorded in steps */ } finally {
  await browser.close();
}

const ms = Date.now() - started.getTime();
const message = `${success ? 'Passed' : 'FAILED'} (app ${version}). ` + steps.join('; ');
console.log(message);

// Send the result to Application Insights (classic ingestion API, availability record).
const cs = Object.fromEntries((process.env.APPINSIGHTS_CONNECTION_STRING || '')
  .split(';').filter(Boolean).map(kv => { const i = kv.indexOf('='); return [kv.slice(0, i), kv.slice(i + 1)]; }));
if (cs.InstrumentationKey) {
  const endpoint = (cs.IngestionEndpoint || 'https://dc.services.visualstudio.com/').replace(/\/?$/, '/');
  const pad = (n, w = 2) => String(n).padStart(w, '0');
  const duration = `00.${pad(Math.floor(ms / 3600000))}:${pad(Math.floor(ms / 60000) % 60)}:${pad(Math.floor(ms / 1000) % 60)}.${pad(ms % 1000, 3)}`;
  const body = [{
    name: `Microsoft.ApplicationInsights.${cs.InstrumentationKey.replace(/-/g, '')}.Availability`,
    time: started.toISOString(),
    iKey: cs.InstrumentationKey,
    data: { baseType: 'AvailabilityData', baseData: {
      ver: 2, id: randomUUID(), name: TEST_NAME, duration, success, runLocation: RUN_LOCATION,
      message: message.slice(0, 1000), properties: { appVersion: version, appUrl: APP_URL },
    } },
  }];
  const r = await fetch(endpoint + 'v2/track', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  console.log(`Sent to Application Insights: HTTP ${r.status} ${await r.text()}`);
  if (!r.ok) process.exitCode = 2;
} else {
  console.log('APPINSIGHTS_CONNECTION_STRING not set: result not sent.');
}
if (!success) process.exitCode = 1;
