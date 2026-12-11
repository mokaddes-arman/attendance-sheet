# Evening clock-in on a Windows PC

For Linux, see [LINUX_SETUP.md](LINUX_SETUP.md).

## 0. Install the code

1. Install **Node.js 20 or newer** (the LTS installer from
   <https://nodejs.org>) and **Git** (<https://git-scm.com/download/win>),
   keeping the default options.
2. In PowerShell, in a folder of your choice:
   ```powershell
   git clone https://github.com/mokaddes-arman/attendance-sheet.git
   cd attendance-sheet
   npm ci
   npx playwright install chromium
   copy .env.example .env
   notepad .env
   ```
3. In Notepad, fill in your CRM address, username, password, sign-in message
   and `CLOCK_IN_AT` (the comments explain each one), then save.

The steps below assume the PC's clock is on Bangladesh time.

Monday to Friday, with the default clock-in time of 7:40 PM. To use another
time, set `CLOCK_IN_AT` in `.env` and run step 4 again; every time below then
moves with it (see [Changing the clock-in time](README.md#changing-the-clock-in-time)).

| Time (BST) | What happens | Set up by |
|---|---|---|
| 7:30 PM | The PC switches itself on (if it was shut down); every day, see below | BIOS RTC alarm (step 1) |
| ~7:31 PM | Windows signs you in automatically, then locks the screen (Sat-Sun: also shuts down after 2 min) | Autologon (step 3) and the lock task |
| 7:39 PM | The clock-in task starts, waking the PC if it was asleep | `scripts/install-task.ps1` |
| 7:40:00 PM | Logs in to the CRM and clocks in (about 20 s) | `src/attendance.js` |
| ~7:40:30 PM | The PC goes to sleep, unless someone used it in the last 5 min | `scripts/run-attendance.ps1` |

Every step is logged with a timestamp in `logs/attendance.log`.

## 1. BIOS: switch on at 7:30 PM

Only needed if the PC is shut down in the evening; from sleep, the scheduled
task wakes it by itself. The menu below is for an ASRock B560M-HDV; on other
motherboards look for **RTC Alarm Power On**, **Resume by Alarm** or **Power
On By RTC**, usually under **Advanced → ACPI** or **Power Management**. Set it
about 10 minutes before `CLOCK_IN_AT`.

1. Restart and press **Del** (or **F2**) to open the UEFI setup.
2. **Advanced → ACPI Configuration → RTC Alarm Power On → Enabled**.
   Set **Date = 0** (every day) and **Time = 19:30:00**.
3. Optional, for power cuts: **Advanced → Chipset Configuration →
   Restore on AC/Power Loss → Power On**.
4. **F10** to save and exit.

The BIOS can't limit the alarm to Mon-Fri: Date `0` is every day, and other
values pick one day of the month. So the alarm fires every day, and Windows
handles weekends: after the automatic sign-in on a Saturday or Sunday, the
lock task locks the screen and shuts the PC down 2 minutes later (to keep it
on, run `shutdown /a` within those 2 minutes). The clock-in task itself only
runs Mon-Fri.

## 2. Turn off Fast Startup

Fast Startup can stop the BIOS alarm from switching the PC on. In an
**administrator** PowerShell:

```powershell
powercfg /hibernate off   # turns off Fast Startup and hibernation
```

or Control Panel → Power Options → *Choose what the power buttons do* →
*Change settings that are currently unavailable* → untick *Turn on fast startup*.

## 3. Sign in automatically (Autologon)

1. Download **Autologon** from Microsoft Sysinternals:
   <https://learn.microsoft.com/sysinternals/downloads/autologon>
2. Run `Autologon64.exe` as administrator, type your Windows password, click
   **Enable**. It stores the password encrypted, not in plain text.
3. To turn it off later: run Autologon again and click **Disable**.

Anyone who switches the PC on can then use it until it locks. The lock task
locks the screen right after an automatic evening sign-in (from 25 minutes
before to 20 minutes after `CLOCK_IN_AT`, within 10 minutes of boot), and
Windows locks it again after any sleep.

## 4. Scheduled tasks

```powershell
powershell -ExecutionPolicy Bypass -File scripts\install-task.ps1
```

## Testing

- From sleep: `powershell -ExecutionPolicy Bypass -File scripts\wake-test.ps1`
  puts the PC to sleep and runs the clock-in flow 3 minutes later; afterwards
  the PC goes back to sleep. Wake it and run the same command with `-Check`.
- From shut down: set the BIOS alarm a few minutes ahead, shut down, and check
  `logs/attendance.log` afterwards.

A scheduled run only clocks in from 30 minutes before `CLOCK_IN_AT` until 3
hours after it (07:10 PM to 10:40 PM by default); at other times it logs `SKIP`.
