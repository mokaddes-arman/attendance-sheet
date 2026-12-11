# attendance-sheet

Signs in to the CRM and clocks you in on its attendance page automatically,
Monday to Friday at a time you choose (`CLOCK_IN_AT` in `.env`; 7:40 PM
Bangladesh time by default). It drives a real (headless)
Chromium browser with [Playwright](https://playwright.dev). If you are already
clocked in, it changes nothing.

It runs on your own PC, which wakes itself up for the clock-in and goes back
to sleep afterwards. GitHub Actions can't run it, because the CRM's Cloudflare
check blocks GitHub's servers.

## Setup

- **Windows:** [SETUP.md](SETUP.md)
- **Linux:** [LINUX_SETUP.md](LINUX_SETUP.md)

Both start the same way:

```bash
git clone https://github.com/mokaddes-arman/attendance-sheet.git
cd attendance-sheet
npm ci
npx playwright install chromium
cp .env.example .env     # then fill in your CRM login and clock-in time
```

### Changing the clock-in time

Set `CLOCK_IN_AT` in `.env` (24-hour, Bangladesh time), for example
`CLOCK_IN_AT=20:30`. Then run the install command again, so the scheduler wakes
the PC at the new time:

- Windows: `powershell -ExecutionPolicy Bypass -File scripts\install-task.ps1`
- Linux: `bash scripts/linux/install.sh` (with the same options as before)

If the PC is switched on by a BIOS alarm, move the alarm to about 10 minutes
before the new time too.

Your login stays in `.env` on your own PC; git ignores that file.

## Files

| File | What it does |
|---|---|
| `src/attendance.js` | Signs in and clocks in, logging every step |
| `.env.example` | Template for your `.env` (CRM address, login and clock-in time) |
| `scripts/*.ps1` | Windows: Task Scheduler setup, sleep and lock handling |
| `scripts/linux/*.sh` | Linux: systemd timer setup, suspend and weekend handling |
| `logs/attendance.log` | Created on first run: the log of every clock-in |
