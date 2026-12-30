# Changelog

## 1.0.53
- Each card now shows how far through its window you are: a line on the usage bar plus "50% through" beside the countdown. If the fill passes the line, you're using the limit faster than an even pace. The line replaces the 50%/80% threshold ticks (the bar colour still shows those).

## 1.0.52
- The menu bar now shows both limits — 5h session stacked over 7d weekly — by default. Settings → Menu Bar chooses 5h + 7d, 5h only or 7d only; the dot takes the colour of whichever shown limit is closer to its cap. Menu bar colours now adapt to light and dark menu bars, and the item has a VoiceOver label.
- Refreshed popover: larger percentages, threshold ticks on the progress bars, wall-clock reset times ("resets Sat 23:00"), a countdown that stays live while the popover is open, and an "updated …" line in the header.
- Fix: usage history kept only the last 48 refreshes (48 minutes at the default interval), so the weekly chart was nearly empty and the 5h chart mixed in the previous window. History now covers 8 days (full detail for 6 h, one point per 15 min before that) and each card charts only its current window.
- Fix: reset times sent without fractional seconds weren't parsed, and a missing reset time was replaced with an invented one. Cards now say "window starts with your next message" when no window is active, and a null usage value no longer breaks the refresh.
- The menu bar fades its numbers when the last refresh failed or the shown window has already reset, and Tokn refreshes right after each reset, after waking from sleep, and when you open a popover that's more than 30 s old. GAME OVER clears as soon as the weekly window resets.
- Errors are spelled out in the popover, with a "new key" button when a session key has expired. Keychain denials get a clear message instead of "Keychain save failed: -128".
- New "limit reset" notification after you've hit a limit; threshold alerts are no longer repeated after a relaunch.
- Launch at login reflects what macOS actually did, including the "approve in System Settings" case, instead of silently showing on.
- Keyboard shortcuts: ⌘R refresh, ⌘, settings, ⌘[ back, ⌘1–⌘9 switch account, ⌘Q quit. Return submits the setup form, which also links to claude.ai.
- Update checks repeat daily instead of only at launch. Fainter text raised to readable contrast; cards and account rows have VoiceOver labels.
- Internal: shared theme, popover split into smaller views, burn-rate forecast moved out of the view and unit-tested. Unknown menu bar settings values no longer risk resetting settings.
- Setup hint now shows where to find the `sessionKey` cookie in both Chrome and Safari.

## 1.0.51
- Multiple Claude accounts: add, rename, re-key and remove accounts in Settings → Accounts. The popover lists every account's 5h/7d usage; the selected one drives the menu bar. History and notifications are tracked per account. An existing session key is migrated to the first account automatically.

## 1.0.50
- Update checks now use the renamed GitHub repository (`lumenworksco/-Tokn`) directly instead of relying on a redirect.
- Repository polish: screenshot, security policy, issue templates, CI.

## 1.0.49
- Weekly limit reached: the menu bar shows "☠ GAME OVER" until the window resets (dropdown unchanged).
- Updates now require a click by default; new Settings → Updates section with "Install updates automatically" and "check for updates".
- Updater hardening: SHA-256 check against GitHub's asset digest, bundle ID and code-signature check, atomic app swap, private temp directory, chunked download.
- A banner appears when a refresh fails and older numbers are still shown.
- Added unit tests; removed the obsolete icon generator script.
