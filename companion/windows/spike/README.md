# Spike S-1: Teams notifications on the work PC (PLAN-011)

This spike is research only. It is not part of the app. It answers two questions before anyone pays for anything:

1. **Can a script read Teams notifications on this PC?** It uses Windows' own notification API, `UserNotificationListener`, with your permission.
2. **Would paid push be worth it?** For one week, it counts how many important Teams messages arrive while you're away from the PC: direct messages, @mentions and meetings.

The script doesn't use the network. It reads message text in memory only to sort each message by kind, and never saves the text. The log at `%LOCALAPPDATA%\AnchorSpike\teams-toasts.csv` keeps only the time, the kind, whether you were away, and the text length.

## Before you start

- **Check your company's policy.** Running your own script that reads work notifications may not be allowed.
- **Set Teams to Windows notifications.** In Teams, go to **Settings → Notifications and activity → Notification style** and choose **Windows**. Teams' own pop-ups can't be read.
- **Use Windows PowerShell 5.1** (`powershell.exe`). PowerShell 7 (`pwsh`) can't load this API.

## Steps

1. Run the check:

   ```powershell
   powershell.exe -ExecutionPolicy Bypass -File .\teams-toast-probe.ps1 -Check
   ```

   - **"access allowed"** with Teams notifications listed means it works. Go on to step 2.
   - **"not available to a plain script"** means it probably needs a packaged app. Note that down; we'd test a packaged version next.
   - **Access denied or greyed out** in **Settings → Privacy & security → Notifications** means your organisation blocks it, which settles this route.
   - **No Teams notifications listed:** have someone send you a Teams message, then run the check again.

2. Leave it watching during your work week. Keep the window open, or run it minimised:

   ```powershell
   powershell.exe -ExecutionPolicy Bypass -File .\teams-toast-probe.ps1 -Watch
   ```

   "Away" means no keyboard or mouse input for 5 minutes. You can change that with `-AwayMinutes 10`.

3. After a week, print the summary:

   ```powershell
   powershell.exe -ExecutionPolicy Bypass -File .\teams-toast-probe.ps1 -Summary
   ```

   Then bring back the numbers it prints: days logged, important messages, and important messages while you were away.

## For Claude Code on the PC

The script hasn't been run yet, because it was written on a Mac. If it fails, fix it here and keep these rules:

- no network calls;
- message text is never written to disk or printed;
- run it in Windows PowerShell 5.1.

The kind rules in `Get-Kind` are rough guesses. Adjust them against real notifications, which you can see in memory while debugging, but don't log the text.

## What the numbers decide (PLAN-011)

- **Only a few important messages a week while away:** you don't need paid push. Teams' own phone notifications, with a Focus filter, are enough.
- **A meaningful number** (your call, say 3 or more a week): paid push, or a cloud relay, would earn its cost. Decide D-01 and D-03 with these numbers in hand.
