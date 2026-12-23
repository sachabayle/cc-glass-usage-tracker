<p align="center"><img src="imgs/icon.png" width="128" alt=""></p>

# CC Glass Usage Tracker

**Your Claude usage limits in the Mac menu bar, always up to date.**

See how much of your 5-hour and weekly limits is left without opening a terminal or digging through settings. The limits are shared between the Claude app and Claude Code, so the numbers cover both.

<p align="center">
  <img src="imgs/day.png" width="328" alt="The panel with two usage rings and today's 5-hour slots">
  <img src="imgs/calendar.png" width="328" alt="The panel with the 4-month usage calendar and the details of a day">
</p>

## Features

- **Menu bar.** A ring and a percentage for your 5-hour limit: green, yellow from 60%, red from 85%, gray when the data is more than 5 minutes old. Right-click to show only the ring, only the percentage, or both.
- **Live.** Refreshes every 2 minutes and each time you open the panel. This uses no tokens.
- **Today's slots.** Each 5-hour window of the day, how full it got, and when the next ones would start if you carry on right after each reset.
- **Usage calendar.** A week, a month or 4 months, greener on the days you used Claude more. Click a day for its details, or click the open tab again to close the calendar.
- **Notifications.** When a limit passes 80% and 90%, and when one that had passed 80% resets.
- **Desktop widgets.** Your limits, and your streak: how many days in a row you have used Claude.
- **Liquid Glass.** On macOS 26. Earlier versions get a standard blurred panel.

<p align="center">
  <img src="imgs/widgets.png" width="574" alt="The usage widget and the streak widget">
</p>

## Requirements

- macOS 14 or later.
- [Claude Code](https://code.claude.com/docs) installed as a command (`claude`) and signed in with a Claude subscription. The app looks for it in `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin`.
- Xcode 26 or its Command Line Tools (`xcode-select --install`) to build it.

## Install

```sh
git clone https://github.com/sachabayle/cc-glass-usage-tracker.git
cd cc-glass-usage-tracker
./build-app.sh
open "$HOME/Applications/CC Glass Usage Tracker.app"
```

On first launch, the app asks once whether to open when your Mac starts, and macOS asks whether to allow notifications.

To add a widget, right-click the desktop, choose **Edit Widgets** and search for "CC Glass".

To uninstall, turn off **Launch at login** in the right-click menu, then delete the app from `~/Applications` and the folder `~/.claude/cc-usage-tracker`. If you installed the optional bridge described below, uninstall it from the settings first.

## Good to know

- **The calendar starts empty.** Past usage can't be fetched, so the app records it from the day you install it, and only while it is running. It never fills gaps with estimates.
- **Widgets can lag** a few minutes behind the menu bar: macOS decides when they redraw.
- **Settings** open with `⌘,` while the panel is open. You can change the color thresholds, turn off notifications, or add an [OpenRouter](https://openrouter.ai/) key to see your balance.

## How it works

Every 2 minutes the app runs your own `claude` command and asks it for your current usage, the same numbers as `/usage`. No prompt is sent to a model. The request (`get_usage`) is not a documented interface, so a Claude Code update could break it. If that happens, the app says so instead of leaving you with old numbers.

The original project's **statusline bridge** is still there as an optional second source, installed from the settings. It adds a script to your Claude Code status line that records usage during terminal sessions, and needs [`jq`](https://jqlang.org/).

## Privacy

- The app never reads your Claude credentials: the `claude` command signs its own requests.
- Your usage history stays on your Mac, in `~/.claude/cc-usage-tracker`.
- There is no telemetry. The app itself only contacts OpenRouter, and only if you add a key, which is stored in the macOS Keychain.
- `~/.claude/settings.json` is only changed when you install or uninstall the optional bridge.

## Development

```sh
swift build
swift test               # needs Xcode
./scripts/test-bridge.sh # needs the bridge installed
```

## Credits

Based on [claude-code-usage](https://github.com/pedroprates/claude-code-usage) by **Pedro Prates**, who wrote the original menu bar app. This version adds live refresh without a terminal session, the rings and Liquid Glass panel, the calendar, the widgets and the notifications.

This is an unofficial project, not affiliated with or endorsed by Anthropic.

## License

[MIT](LICENSE). The original project declares the MIT license in its README.
