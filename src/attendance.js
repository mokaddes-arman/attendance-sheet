// Logs in to the CRM and clocks in on the attendance page.
//
//   0. On a scheduled run (--scheduled, or GitHub's schedule): wait until the
//      CRM answers (the network can take a moment after the PC wakes from
//      sleep), then wait until CLOCK_IN_AT (Bangladesh time, from .env;
//      19:40 if not set).
//   1. Open BASE_URL.
//   2. Enter USERNAME / PASSWORD and click "Sign in".
//   3. Open the attendance page. If "Clock Out" is already shown, we are
//      clocked in for today: stop here and change nothing.
//   4. Click the page's "Clock In" button, then wait 5s.
//   5. Type LOGIN_TEXT into the modal's sign-in message (a Quill editor).
//   6. Click the "Clock In" button inside the modal (never the page's own).
//   7. Wait 3s.
//   8. Check that the page's "Clock Out" button is shown.
//
// Every step is logged with a Bangladesh-time timestamp. Windows Task
// Scheduler starts it with --scheduled at 07:39 PM (waking the PC if it is
// asleep; see scripts/install-task.ps1) and step 0 holds it until 07:40 PM.
// A scheduled clock-in after CLOCK_IN_DEADLINE (default: 5 minutes after
// CLOCK_IN_AT) exits with code 1. Extra runs are
// harmless because of the check in step 3.

const fs = require('fs');
const path = require('path');
// override: Windows always defines USERNAME (the OS login), which would
// otherwise win over the value in .env. In CI there is no .env file.
require('dotenv').config({
  path: path.join(__dirname, '..', '.env'),
  override: true,
  quiet: true,
});
const { chromium } = require('playwright');

const ARTIFACTS_DIR = path.join(__dirname, '..', 'artifacts');

// Selectors taken from the CRM's attendance page.
const PAGE_CLOCK_IN = 'button[onclick="openClockIn()"]'; // opens the modal
const PAGE_CLOCK_OUT = 'button[onclick="openClockOut()"]'; // shown once clocked in
const MODAL = '#modalClockIn';
const MODAL_MESSAGE = `${MODAL} .ql-editor`; // Quill editor, a contenteditable div
const MODAL_CLOCK_IN = `${MODAL} button[onclick="doClockIn()"]`; // submits the clock-in

const BST_OFFSET_MS = 6 * 60 * 60 * 1000; // Bangladesh is UTC+6, no daylight saving
const CATCH_UP_HOURS = 3; // how late a missed scheduled run may still clock in
const DEFAULT_CLOCK_IN_AT = '19:40'; // when CLOCK_IN_AT is not set
const DEFAULT_DEADLINE_MINUTES = 5; // CLOCK_IN_DEADLINE default, after CLOCK_IN_AT

// "HH:MM" (24-hour) as minutes after midnight; null if it isn't a valid time.
function parseHhmm(hhmm) {
  const match = /^(\d{1,2}):(\d{2})$/.exec((hhmm || '').trim());
  if (!match || +match[1] > 23 || +match[2] > 59) return null;
  return +match[1] * 60 + +match[2];
}

const formatHhmm = (minutes) =>
  `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`;

// Timestamp in Bangladesh time, e.g. 2026-12-10 19:40:05.123 BST.
function stamp() {
  const bst = new Date(Date.now() + BST_OFFSET_MS).toISOString();
  return `${bst.slice(0, 10)} ${bst.slice(11, 23)} BST`;
}

// Today's "HH:MM" in Bangladesh time, as a UTC epoch in ms.
function todayAtBst(hhmm) {
  const minutes = parseHhmm(hhmm);
  if (minutes === null) throw new Error(`Bad time "${hhmm}", expected HH:MM.`);
  const bstNow = new Date(Date.now() + BST_OFFSET_MS);
  return (
    Date.UTC(bstNow.getUTCFullYear(), bstNow.getUTCMonth(), bstNow.getUTCDate(), 0, minutes) -
    BST_OFFSET_MS
  );
}

const log = (msg) => console.log(`[${stamp()}] ${msg}`);
const logError = (msg) => console.error(`[${stamp()}] ${msg}`);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Step 0: after a wake from sleep the network needs a moment; retry the CRM
// every 10s for up to 5 minutes.
async function waitForNetwork(url) {
  const giveUpAt = Date.now() + 5 * 60_000;
  for (let attempt = 1; ; attempt++) {
    try {
      const res = await fetch(url, { signal: AbortSignal.timeout(10_000) });
      log(`Step 0: CRM reachable (HTTP ${res.status})`);
      return;
    } catch (err) {
      if (Date.now() >= giveUpAt) {
        throw new Error(`CRM not reachable after 5 minutes: ${err.cause?.code || err.message}`);
      }
      log(`Step 0: CRM not reachable yet (attempt ${attempt}: ${err.cause?.code || err.message}), retrying in 10s`);
      await sleep(10_000);
    }
  }
}

// Step 0: sleep until `hhmm` today, logging every 5 minutes.
async function waitUntilBst(hhmm) {
  const target = todayAtBst(hhmm);
  if (Date.now() >= target) {
    log(`Step 0: already past ${hhmm} BST, no wait`);
    return;
  }
  log(`Step 0: waiting ${Math.ceil((target - Date.now()) / 60_000)} min until ${hhmm}:00 BST`);
  while (Date.now() < target) {
    await sleep(Math.min(target - Date.now(), 5 * 60_000));
    const left = target - Date.now();
    if (left > 0) log(`Step 0: ${Math.ceil(left / 60_000)} min left`);
  }
  log(`Step 0: it is ${hhmm} BST, starting`);
}

const sameUrl = (a, b) => a.replace(/\/+$/, '') === b.replace(/\/+$/, '');

async function screenshot(page, name) {
  fs.mkdirSync(ARTIFACTS_DIR, { recursive: true });
  const file = path.join(ARTIFACTS_DIR, name);
  await page.screenshot({ path: file, fullPage: true }).catch(() => {});
  return file;
}

async function waitVisible(locator, timeout, failMessage) {
  try {
    await locator.waitFor({ state: 'visible', timeout });
  } catch {
    throw new Error(failMessage);
  }
}

async function main() {
  const missing = ['BASE_URL', 'USERNAME', 'PASSWORD', 'LOGIN_TEXT'].filter(
    (key) => !process.env[key]
  );
  if (missing.length) {
    logError(`FAIL: missing environment variables: ${missing.join(', ')}`);
    process.exitCode = 1;
    return;
  }

  const baseUrl = process.env.BASE_URL.replace(/\/*$/, '/');
  const attendanceUrl = new URL(process.env.ATTENDANCE_ENDPOINT || 'attendance', baseUrl).href;
  const loginText = process.env.LOGIN_TEXT;

  const scheduled = process.argv.includes('--scheduled') || process.env.GITHUB_EVENT_NAME === 'schedule';
  const trigger = process.argv.includes('--scheduled')
    ? 'task scheduler'
    : process.env.GITHUB_EVENT_NAME || 'manual';
  // Both in Bangladesh time, normally from .env.
  const clockInAt = (process.env.CLOCK_IN_AT || DEFAULT_CLOCK_IN_AT).trim();
  if (parseHhmm(clockInAt) === null) {
    logError(`FAIL: CLOCK_IN_AT is "${clockInAt}"; use 24-hour HH:MM, e.g. 20:30`);
    process.exitCode = 1;
    return;
  }
  const deadline = (
    process.env.CLOCK_IN_DEADLINE ||
    formatHhmm(Math.min(parseHhmm(clockInAt) + DEFAULT_DEADLINE_MINUTES, 23 * 60 + 59))
  ).trim();
  if (parseHhmm(deadline) === null) {
    logError(`FAIL: CLOCK_IN_DEADLINE is "${deadline}"; use 24-hour HH:MM, e.g. 20:35`);
    process.exitCode = 1;
    return;
  }
  log(`Start (trigger: ${trigger})`);
  // Only scheduled runs wait; a manual run clocks in straight away.
  if (scheduled) {
    // Task Scheduler runs a missed task as soon as the PC is back on, which
    // could be the next morning. Only clock in within CATCH_UP_HOURS of
    // CLOCK_IN_AT; outside that, a scheduled run does nothing.
    const target = todayAtBst(clockInAt);
    if (Date.now() < target - 30 * 60_000 || Date.now() > target + CATCH_UP_HOURS * 3_600_000) {
      log(`SKIP: a scheduled run only clocks in from 30 min before ${clockInAt} BST until ${CATCH_UP_HOURS} h after it`);
      return;
    }
    try {
      await waitForNetwork(baseUrl);
    } catch (err) {
      logError(`FAIL: ${err.message}`);
      process.exitCode = 1;
      return;
    }
    await waitUntilBst(clockInAt);
  }

  const browser = await chromium.launch({ headless: !process.argv.includes('--headed') });
  const page = await browser.newPage();
  page.setDefaultTimeout(30_000);

  try {
    // Step 1
    log(`Step 1: opening ${baseUrl}`);
    await page.goto(baseUrl, { waitUntil: 'domcontentloaded' });
    log('Step 1: login page loaded');

    // Step 2. The form posts over AJAX and redirects itself on success. Its
    // response body can't be read (the page navigates away first), so success
    // is judged by the redirect away from the login page.
    log('Step 2: entering username and password');
    await page.fill('#sign_in input[name="username"]', process.env.USERNAME);
    await page.fill('#sign_in input[name="password"]', process.env.PASSWORD);
    log('Step 2: clicking "Sign in"');
    await page.click('#sign_in button[type="submit"]');
    try {
      await page.waitForURL((url) => !sameUrl(url.href, baseUrl), { timeout: 20_000 });
    } catch {
      throw new Error('Login failed: still on the login page 20s after clicking "Sign in".');
    }
    await page.waitForLoadState('domcontentloaded');
    log(`Step 2: logged in, landed on ${page.url()}`);

    // Step 3
    log(`Step 3: opening ${attendanceUrl}`);
    await page.goto(attendanceUrl, { waitUntil: 'networkidle' });
    log('Step 3: attendance page loaded');

    const clockOut = page.locator(PAGE_CLOCK_OUT).filter({ visible: true }).first();
    if (await clockOut.isVisible()) {
      log('Step 3: "Clock Out" is already shown, so you are clocked in for today. Nothing to do.');
      log('DONE: already clocked in');
      return;
    }

    // Step 4
    log('Step 4: looking for the page\'s "Clock In" button');
    const pageClockIn = page.locator(PAGE_CLOCK_IN).filter({ visible: true }).first();
    await waitVisible(
      pageClockIn,
      20_000,
      'No "Clock In" button on the attendance page (and no "Clock Out" either; already clocked out today?).'
    );
    log('Step 4: clicking the page\'s "Clock In" button');
    await pageClockIn.click();
    log('Step 4: waiting 5s');
    await page.waitForTimeout(5_000);

    // Step 5
    log('Step 5: looking for the sign-in message box in the modal');
    const message = page.locator(MODAL_MESSAGE);
    await waitVisible(message, 15_000, 'The "Clock In" modal with the sign-in message box did not appear.');
    // fill() replaces any template text the CRM pre-fills.
    await message.fill(loginText);
    // Quill may store spaces as non-breaking spaces; \s matches both.
    const normalize = (s) => s.replace(/\s+/g, ' ').trim();
    const typed = normalize(await message.innerText());
    if (typed !== normalize(loginText)) {
      throw new Error(`The message box holds "${typed}" instead of "${loginText}".`);
    }
    log(`Step 5: entered sign-in message "${loginText}"`);

    // Step 6. MODAL_CLOCK_IN is scoped to #modalClockIn and calls doClockIn(),
    // so it can't match the page's own "Clock In" button (openClockIn()).
    log('Step 6: looking for the modal\'s "Clock In" button');
    const modalClockIn = page.locator(MODAL_CLOCK_IN);
    await waitVisible(modalClockIn, 10_000, 'No "Clock In" button inside the modal.');
    log('Step 6: clicking the modal\'s "Clock In" button');
    await modalClockIn.click();

    // Step 7
    log('Step 7: waiting 3s');
    await page.waitForTimeout(3_000);

    // Step 8. Allow a little longer in case the page reloads slowly.
    log('Step 8: checking for the "Clock Out" button');
    await waitVisible(
      clockOut,
      15_000,
      '"Clock Out" button did not appear after clicking the modal\'s "Clock In". The clock-in may not have gone through.'
    );
    log('Step 8: "Clock Out" button is shown');
    log(`Screenshot saved to ${await screenshot(page, 'clocked-in.png')}`);
    // Only scheduled runs have a deadline: a manual run is late on purpose.
    if (scheduled && Date.now() > todayAtBst(deadline)) {
      // Clocked in, but late: fail the run so it stands out and GitHub emails.
      logError(`LATE: clocked in, but after the ${deadline} BST deadline`);
      process.exitCode = 1;
    } else {
      log(`PASS: clocked in${scheduled ? ` before the ${deadline} BST deadline` : ''}`);
    }
  } catch (err) {
    logError(`FAIL: ${err.message}`);
    logError(`Screenshot saved to ${await screenshot(page, 'failure.png')}`);
    process.exitCode = 1;
  } finally {
    await browser.close();
    log('Browser closed');
  }
}

main();
