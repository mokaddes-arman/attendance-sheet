// Logs in to the CRM and clocks in on the attendance page: clicks "Clock In",
// types LOGIN_TEXT into the input in the modal that opens, then clicks the
// modal's "Done" / "Clock In" / "Confirm Clock In" button.
// Run by the GitHub workflow Mon-Fri at 07:40 PM Bangladesh time.

const fs = require('fs');
const path = require('path');
// override: Windows always defines USERNAME (the OS login), which would
// otherwise win over the value in .env. In CI there is no .env file.
require('dotenv').config({ override: true, quiet: true });
const { chromium } = require('playwright');

const ARTIFACTS_DIR = path.join(__dirname, '..', 'artifacts');

// The modal openClockIn() opens. Bootstrap 3 marks an open modal with .in,
// Bootstrap 4/5 with .show; the others cover common dialog libraries.
const MODAL = '.modal.show, .modal.in, [role="dialog"], .swal2-popup, .swal-modal';
const TEXT_INPUT =
  'input:not([type="hidden"]):not([type="checkbox"]):not([type="radio"]), textarea';
// The modal's submit button can be labelled any of these. Searched only inside
// the modal, so the page's own "Clock In" button is never matched here.
const SUBMIT_BUTTON = /\b(?:Done|Confirm Clock In|Clock In)\b/i;

const sameUrl = (a, b) => a.replace(/\/+$/, '') === b.replace(/\/+$/, '');

async function login(page, baseUrl) {
  console.log(`Opening login page: ${baseUrl}`);
  await page.goto(baseUrl, { waitUntil: 'domcontentloaded' });

  await page.fill('#sign_in input[name="username"]', process.env.USERNAME);
  await page.fill('#sign_in input[name="password"]', process.env.PASSWORD);

  // The form posts over AJAX to /Login-to-user and redirects itself on success.
  const [response] = await Promise.all([
    page.waitForResponse(
      (r) => r.url().includes('Login-to-user') && r.request().method() === 'POST'
    ),
    page.click('#sign_in button[type="submit"]'),
  ]);

  const body = await response.json().catch(() => ({}));
  if (body.status !== true) {
    throw new Error(`Login rejected (HTTP ${response.status()}): ${body.msg || 'no message'}`);
  }

  // Wait for the page's own redirect away from the login page.
  await page.waitForURL((url) => !sameUrl(url.href, baseUrl));
  await page.waitForLoadState('domcontentloaded');
  console.log(`Logged in, landed on: ${page.url()}`);
}

// Runs on an already-open attendance page.
async function clockIn(page, { loginText }) {
  const clockInButton = page
    .locator('button[onclick="openClockIn()"]', { hasText: 'Clock In' })
    .first();
  try {
    await clockInButton.waitFor({ state: 'visible', timeout: 20_000 });
  } catch {
    throw new Error('"Clock In" button was not found on the attendance page.');
  }

  console.log('Clicking "Clock In"...');
  await clockInButton.click();

  // Wait for the modal's text input to appear.
  const modal = page.locator(MODAL).filter({ visible: true }).filter({
    has: page.locator(TEXT_INPUT).filter({ visible: true }),
  }).first();
  const input = modal.locator(TEXT_INPUT).filter({ visible: true }).first();
  try {
    await input.waitFor({ state: 'visible', timeout: 20_000 });
  } catch {
    throw new Error('The modal with the input box did not appear after clicking "Clock In".');
  }

  await input.fill(loginText);
  console.log(`Entered login text: "${loginText}"`);

  const submitButton = modal
    .getByRole('button', { name: SUBMIT_BUTTON })
    .filter({ visible: true })
    .first();
  try {
    await submitButton.waitFor({ state: 'visible', timeout: 10_000 });
  } catch {
    throw new Error(
      'No "Done", "Clock In" or "Confirm Clock In" button was found in the modal.'
    );
  }
  // Log just the matched label, without icon text such as "check".
  const buttonText = (await submitButton.innerText()).replace(/\s+/g, ' ').trim();
  const label = (buttonText.match(SUBMIT_BUTTON) || [buttonText])[0];
  console.log(`Clicking modal button: "${label}"`);
  await submitButton.click();

  // The modal closing is the sign the clock-in went through.
  try {
    await input.waitFor({ state: 'hidden', timeout: 15_000 });
  } catch {
    throw new Error(`The modal was still open 15s after clicking "${label}".`);
  }
  console.log(`PASS: Clocked in (login text entered, "${label}" clicked).`);
}

async function main() {
  const missing = ['BASE_URL', 'USERNAME', 'PASSWORD', 'LOGIN_TEXT'].filter(
    (key) => !process.env[key]
  );
  if (missing.length) {
    console.error(`Missing environment variables: ${missing.join(', ')}`);
    process.exitCode = 1;
    return;
  }

  const baseUrl = process.env.BASE_URL.replace(/\/*$/, '/');
  const attendanceUrl = new URL(process.env.ATTENDANCE_ENDPOINT || 'attendance', baseUrl).href;

  const browser = await chromium.launch({ headless: !process.argv.includes('--headed') });
  const page = await browser.newPage();
  page.setDefaultTimeout(30_000);

  try {
    await login(page, baseUrl);
    if (!sameUrl(page.url(), attendanceUrl)) {
      console.log(`Opening attendance page: ${attendanceUrl}`);
      await page.goto(attendanceUrl, { waitUntil: 'domcontentloaded' });
    }
    await clockIn(page, { loginText: process.env.LOGIN_TEXT });
  } catch (err) {
    fs.mkdirSync(ARTIFACTS_DIR, { recursive: true });
    const shot = path.join(ARTIFACTS_DIR, 'failure.png');
    await page.screenshot({ path: shot, fullPage: true }).catch(() => {});
    console.error(`FAIL: ${err.message}`);
    console.error(`Screenshot saved to ${shot}`);
    process.exitCode = 1;
  } finally {
    await browser.close();
  }
}

main();
