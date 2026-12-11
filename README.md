# attendance-sheet

Signs in to the CRM and clocks you in on its attendance page automatically,
Monday to Friday at 7:40 PM Bangladesh time. It drives a real (headless)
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
cp .env.example .env     # then fill in your CRM login
```

Your login stays in `.env` on your own PC; git ignores that file.

## Files

| File | What it does |
|---|---|
| `src/attendance.js` | Signs in and clocks in, logging every step |
| `.env.example` | Template for your `.env` (CRM address and login) |
| `scripts/*.ps1` | Windows: Task Scheduler setup, sleep and lock handling |
| `scripts/linux/*.sh` | Linux: systemd timer setup, suspend and weekend handling |
| `logs/attendance.log` | Created on first run: the log of every clock-in |
