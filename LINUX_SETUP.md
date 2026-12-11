# Evening clock-in on a Linux PC

This sets up a Linux PC (Ubuntu, Debian, Fedora, Mint or any distro that uses
systemd) to sign in to the CRM and clock you in automatically, Monday to
Friday, at 7:40 PM Bangladesh time. For Windows, see [SETUP.md](SETUP.md).

| Time (BST) | What happens | Set up by |
|---|---|---|
| 7:30 PM | The PC switches itself on, if it was shut down (optional) | BIOS RTC alarm (step 5) |
| 7:39 PM | The clock-in starts, waking the PC if it was suspended | `attendance.timer` (step 4) |
| 7:40:00 PM | Logs in to the CRM and clocks in (about 20 s) | `src/attendance.js` |
| ~7:40:30 PM | The PC suspends, unless someone is using it | `scripts/linux/suspend-if-idle.sh` |

All times are Bangladesh time (BST, UTC+6), whatever time zone your PC is set
to. Every step is logged with a timestamp in `logs/attendance.log`.

Unlike on Windows, nobody has to be signed in: the clock-in runs as a system
service, so it works from the login screen.

## What you need

- A Linux PC with **systemd 240 or newer**: Ubuntu 20.04+, Debian 11+, Fedora,
  Linux Mint 20+. Check with `systemctl --version`.
- **Node.js 20 or newer** (`node -v`). If you don't have it, install it from
  <https://nodejs.org> or with nvm:
  ```bash
  curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
  # close and reopen the terminal, then:
  nvm install 22
  ```
- **git** (`sudo apt install git` on Ubuntu/Debian, `sudo dnf install git` on
  Fedora).
- Your CRM username and password.

## 1. Download the code

Pick a folder whose path has **no spaces** in it, for example your home folder:

```bash
cd ~
git clone https://github.com/mokaddes-arman/attendance-sheet.git
cd attendance-sheet
```

## 2. Install the dependencies

```bash
npm ci
npx playwright install --with-deps chromium
```

The second command downloads the Chromium browser that does the clicking and
installs the system libraries it needs; it asks for your password (sudo).

## 3. Enter your CRM details

```bash
cp .env.example .env
nano .env
```

Fill in `BASE_URL`, `USERNAME`, `PASSWORD` and `LOGIN_TEXT`; the comments in
the file explain each one. Save with **Ctrl+O**, **Enter**, then exit with
**Ctrl+X**. Then make the file readable only by you:

```bash
chmod 600 .env
```

`.env` never leaves your PC: git ignores it.

To check your details, you can run a clock-in by hand. **This clocks you in
for real, straight away**, so only do it when you actually want to clock in:

```bash
npm run attendance
```

It ends with `PASS: clocked in`, or with `DONE: already clocked in` if you
were already clocked in today. Add `-- --headed` to watch the browser do it.

## 4. Schedule the clock-in

Run this as yourself, **not** with `sudo` (it asks for your password when it
needs it):

```bash
bash scripts/linux/install.sh
```

It installs a systemd timer and service and prints when the clock-in runs
next:

```
NEXT                        LEFT    ...  UNIT              ACTIVATES
Mon 2026-12-14 19:39:00 +06 2 days  ...  attendance.timer  attendance.service
```

Options:

- `--no-suspend`: don't suspend the PC after the clock-in. Use this if the PC
  should stay on (a server, or a PC you share).
- `--weekend-off`: power the PC off again when the BIOS alarm switches it on
  at a weekend (see step 5).

What happens after a clock-in, by default: the PC suspends unless someone is
signed in, the session is unlocked, and it is in use. GNOME, and most desktops
that report idleness to systemd, count a session as idle once the screen locks
or blanks, so the PC never suspends while you are working at it. A suspended
PC wakes itself at 7:39 PM on the next weekday.

Run `install.sh` again if you move the folder or change your Node.js version.
To remove everything:

```bash
bash scripts/linux/install.sh --uninstall
```

## 5. Optional: switch the PC on at 7:30 PM

If the PC is **suspended**, the timer wakes it by itself; skip this step. If
the PC is **shut down**, only the BIOS can switch it on:

1. Restart and open the BIOS/UEFI setup (usually **Del**, **F2** or **F10**
   at the start).
2. Find the RTC alarm setting. Its name and place depend on the motherboard:
   **RTC Alarm Power On**, **Resume by Alarm** or **Power On By RTC**, usually
   under **Advanced → ACPI** or **Power Management**. Enable it at
   **19:30:00**, every day.
3. Optional, for power cuts: set **Restore on AC/Power Loss → Power On**.
4. Save and exit (usually **F10**).

The BIOS uses the PC's own clock. If your PC is not set to Bangladesh time,
pick the time there that matches 7:30 PM in Bangladesh.

Most BIOSes can't limit the alarm to Monday-Friday, so the PC also switches on
at the weekend and waits at the login screen. To have it power off again,
install with `--weekend-off`. At a weekend start between 7:15 PM and 8:00 PM,
the PC then shuts down after 2 minutes; to keep it on, run
`sudo shutdown -c` within those 2 minutes.

If you dual-boot with Windows, turn off Windows' **Fast Startup** (see
[SETUP.md](SETUP.md), step 2): it can stop the BIOS alarm from working.

## Checking that it works

```bash
systemctl list-timers attendance.timer   # when it runs next
tail -n 40 logs/attendance.log           # what happened last time
systemctl status attendance.service      # result of the last run
```

A good run ends like this in `logs/attendance.log`:

```
[2026-12-14 19:40:21.512 BST] Step 8: "Clock Out" button is shown
[2026-12-14 19:40:21.630 BST] PASS: clocked in before the 19:45 BST deadline
[2026-12-14 19:40:21.701 BST] Browser closed
[2026-12-14 19:40:21.744 BST] Sleep: nobody is using the PC, suspending
```

Tests:

- **Wake from suspend.** `sudo rtcwake -m mem -s 120` suspends the PC and
  wakes it 2 minutes later. If it doesn't wake, the timer can't wake it either.
- **The service itself.** Between 7:10 PM and 10:40 PM BST,
  `sudo systemctl start attendance.service` runs the real scheduled clock-in.
  At other times it only logs `SKIP`, so it is safe to try then: you should
  see a new `SKIP` line in the log. Before 7:40 PM it waits until 7:40:00
  first.
- **From shut down.** Set the BIOS alarm a few minutes ahead, shut down, and
  check `logs/attendance.log` afterwards.

## Troubleshooting

| In the log | What to do |
|---|---|
| `FAIL: missing environment variables` | `.env` is missing or a value is empty; redo step 3. |
| `Login failed: still on the login page` | Wrong username or password in `.env`. |
| `CRM not reachable after 5 minutes` | The PC had no internet. Check Wi-Fi reconnects after a suspend; a cable is more reliable. |
| `LATE: clocked in, but after the 19:45 BST deadline` | The PC woke late. Check the BIOS alarm, or that the PC was suspended rather than shut down. |
| Nothing at all for a day | Was the PC on or suspended? Check `systemctl list-timers attendance.timer` and `journalctl -u attendance.service`. |

To change the time, edit `START_AT`, `CLOCK_IN_AT` and `CLOCK_IN_DEADLINE` at
the top of `scripts/linux/install.sh` and run it again.
