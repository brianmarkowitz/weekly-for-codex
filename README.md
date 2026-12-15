# Weekly for Codex

**A Codex usage monitor for older Macs running macOS Ventura.** See how much of your weekly allowance is left and when it resets, right in the menu bar.

I built this because my Intel Mac was running Ventura and [CodexBar 0.87.0](https://github.com/steipete/CodexBar/releases/tag/v0.87.0) required macOS 14. I wanted to check my limits without upgrading macOS. I started with [Codex Usage Menu Bar](https://github.com/gameofbitcoins/codex-usage-menubar) and added weekly tracking and a workspace picker so I could see my personal and work limits side by side under one ChatGPT login.

**Requires macOS 13 Ventura or later.** macOS 12 Monterey and earlier are unsupported. You also need a Codex CLI version that runs on your Mac.

[**Download the latest Mac app and SHA-256 checksum**](https://github.com/brianmarkowitz/weekly-for-codex/releases/latest)

The same download works on Intel and Apple silicon. The app is signed with Developer ID and notarized by Apple.

<img src="assets/menu.png" width="256" alt="Weekly for Codex showing 74% remaining for Personal and 41% for Northwind, each with its own reset time">

*Example menu with fictional data. Each percentage is the amount remaining.*

## Install the Mac app

1. Install a compatible [Codex CLI](https://developers.openai.com/codex/cli/) and sign in with ChatGPT.
2. Unzip the Mac download and drag **Weekly for Codex.app** to **Applications**.
3. Open the app and look for the icon in the menu bar. By default, the first row follows your current Codex CLI sign-in.

## Automatic updates

Moving from 0.1.0? Quit the old app and replace it once with the latest universal download. Keep the app in Applications or your home Applications folder. Existing sign-ins stay on this Mac.

Starting with the 0.2.0 release, **Settings → App updates** has three modes.

- **Automatic** checks daily, downloads verified updates and normally installs them when you quit.
- **Notify me** checks daily and asks before installing.
- **Manual** checks only when you choose **Check for Updates…**.

The updater uses [Sparkle](https://sparkle-project.org/). It verifies the signed feed and verifies the ZIP before extraction. You can also [browse previous releases](https://github.com/brianmarkowitz/weekly-for-codex/releases).

## Install from source

[Download the source ZIP from GitHub Releases](https://github.com/brianmarkowitz/weekly-for-codex/releases/latest)

1. Install the [Codex CLI](https://developers.openai.com/codex/cli/) and sign in with ChatGPT. In Terminal, check `codex --version`. The CLI must run on your version of macOS.
2. Install Apple's Command Line Tools if needed by running `xcode-select --install`. The Ventura build was checked with Swift 5.8.1.
3. Download the source ZIP above, unzip it and open the extracted folder. Review the installer, then double-click **Install Weekly for Codex.command**. You can also run the following from that folder in Terminal.

```sh
/bin/bash "Install Weekly for Codex.command"
```

The installer compiles the app locally, places it in `~/Applications` and opens it. The local installer uses ad hoc signing and omits Sparkle to keep your own builds under your control. No administrator access or Xcode project is needed.

## Menu bar settings

Click the Codex icon and choose **Settings…**. Changes take effect immediately and are saved on this Mac.

- Under **Accounts**, turn each account or workspace on or off. Turning one off hides it and pauses usage checks and alerts while keeping you signed in. You can turn all accounts off and use the menu bar icon to turn them back on in **Settings…**.
- Drag the handle next to an account or use the up and down arrows to change its position in the menu and menu bar. Each Mac remembers its own order, including the positions of accounts you turn off.
- Choose the original Codex symbol or the gauge. **Automatic** shows the workspace name when you focus on one saved workspace. **Names and percentages** labels each visible balance. **Icon and percentage** hides the names. **Icon only** hides the numbers too. Hover over the icon for usage and reset times.
- Set the refresh interval to 1, 5 or 15 minutes. **Refresh Now** still works between checks.
- Turn on **Show five-hour limit when available** to see it below the weekly reset in the menu. This uses the same Codex reading.
- The weekly bar shows how much remains. The countdown and date use your local clock. After the first hour, the pace estimate projects the average use so far across seven days. A change in usage can change the estimate.
- Banked resets appear when Codex reports a positive balance. The nearest known expiry turns red within 48 hours and the menu bar icon turns orange. Open the workspace submenu for other dates. Codex can provide a total without all the dates. This app never redeems credits.
- Enable **Weekly low balance alerts** to receive local notifications at 20%, 10% and 5% remaining for visible workspaces. Only the most urgent threshold reached is sent per reading. macOS will ask for permission.
- **Launch at login** is now in Settings.

## Track two workspaces with one login

1. The **Current Codex login** row in Settings follows your current CLI account. If it's already on Personal, keep it there.
2. Choose **Add Account or Workspace…** and sign in with the same login in your default browser.
3. If Codex lists several workspaces, pick the one you want in the app and click **Track Workspace**. This works even if the browser skipped its workspace picker. Complete any extra sign-in requested by your organization.
4. To change a saved row, open its submenu and choose **Switch Workspace**. Add another row to monitor both at once. Each added row has a separate local sign-in.

Use **Show Only This Workspace** to focus the menu bar on one row. **Hide This Workspace** stops displaying and polling a row without deleting the sign-in. **Show All Workspaces** restores hidden rows. A linked T3 row uses the provider’s login and checks its pinned workspace ID. Manage that login in T3. You can rename saved rows locally. Removing one deletes that row's local sign-in. The app never requests a workspace switch for the main CLI.

## How to read the menu

Visible rows refresh every minute by default. **Refresh Now** also requests a fresh list of available workspaces. The app checks both limit windows for a seven-day duration and displays reset times in your local time zone.

- **—** means Codex did not report a weekly window.
- **!** means the app could not verify the latest reading. Refresh or use **Sign In Again…** on a saved row. For **Current Codex login**, check your CLI sign-in.
- **Only Personal appears** — make sure you added a separate row and signed in with the correct account. Update the CLI and choose **Refresh Now**. Workspace selection depends on the experimental session methods exposed by Codex. Some CLI versions and accounts may omit those choices.
- **CLI missing** — the app checks the standalone installer, common Homebrew locations, `~/.local/bin`, `~/.npm-global/bin`, `~/bin` and supported desktop app bundles. It does not run your shell startup scripts. A CLI available only through a shell version manager may need a standalone install.

## Privacy and removal

The app uses the local [Codex app-server](https://developers.openai.com/codex/app-server/) over standard input and output. It has no analytics or hosted backend. Codex handles network requests and browser authentication. **Added profiles contain sensitive file-based credentials.** See [Privacy](PRIVACY.md) for locations, permissions and removal.

To remove it, turn off **Launch at Login**, quit the app and move it to the Trash. If you built from source, quit the app and run **Uninstall Weekly for Codex.command** from the source folder. Both methods preserve saved profiles.

## Development

```sh
./scripts/test.sh
./scripts/test-install.sh
./scripts/build.sh --universal
```

The offline protocol tests use synthetic fixtures and the Command Line Tools' Python 3. The install test runs inside a temporary home folder. The universal build goes to `.build/Weekly for Codex.app`. See [Release notes and checks](RELEASE.md) for verification steps and limitations.

## Credits

Release builds use [Sparkle 2.10.1](https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1) and include its license. The OpenAI symbol belongs to OpenAI.

An independent fork of [gameofbitcoins/codex-usage-menubar](https://github.com/gameofbitcoins/codex-usage-menubar), distributed under the original [MIT license](LICENSE). This fork adds weekly tracking, separate sign-ins, workspace selection and a Ventura build. It is an independent community project with no affiliation to OpenAI or CodexBar.
