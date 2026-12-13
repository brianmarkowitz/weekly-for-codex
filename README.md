# Weekly for Codex

See how much of your weekly Codex allowance is left and when it resets, straight from the Mac menu bar. Track Personal and a work workspace side by side, even when both use the same ChatGPT login.

**macOS Ventura 13 or later · Intel and Apple silicon · Native Swift and AppKit · MIT**

<img src="assets/menu.png" width="256" alt="Weekly for Codex showing 74% remaining for Personal and 41% for Northwind, each with its own reset time">

*Example menu with fictional data. Each percentage is the amount remaining.*

[Download the 0.1.0 source ZIP](https://brianmarkowitz.github.io/static/downloads/weekly-for-codex-0.1.0-source.zip) · [SHA-256 checksum](https://brianmarkowitz.github.io/static/downloads/weekly-for-codex-0.1.0-source.zip.sha256)

## Install from source

1. Install the [Codex CLI](https://developers.openai.com/codex/cli/) and sign in with ChatGPT. In Terminal, check `codex --version`. The CLI must run on your version of macOS.
2. Install Apple's Command Line Tools if needed by running `xcode-select --install`. The Ventura build was checked with Swift 5.8.1.
3. Download the source ZIP above, unzip it and open the extracted folder. Review the installer, then double-click **Install Weekly for Codex.command**. You can also run the following from that folder in Terminal.

```sh
/bin/bash "Install Weekly for Codex.command"
```

The installer compiles the app locally, places it in `~/Applications` and opens it. Look for the gauge in the menu bar. Launch at login is optional. The build uses local ad-hoc signing. No administrator access or Xcode project is needed.

## Track two workspaces with one login

1. The first row follows your current CLI account. If it's already on Personal, keep it there.
2. Choose **Add Account or Workspace…** and sign in with the same login in your default browser.
3. If Codex lists several workspaces, pick the one you want in the app and click **Track Workspace**. This works even if the browser skipped its workspace picker. Complete any extra sign-in requested by your organization.
4. To change a saved row, open its submenu and choose **Switch Workspace**. Add another row to monitor both at once. Each added row has a separate local sign-in.

Use **Show Only This Workspace** to focus the menu bar on one row, or **Show All Workspaces** to restore the list. You can rename saved rows locally. Removing one deletes that row's local sign-in. The app never requests a workspace switch for the main CLI.

## How to read the menu

Visible rows refresh every minute. **Refresh Now** also requests a fresh list of available workspaces. The app checks both limit windows for a seven-day duration and displays reset times in your local time zone.

- **—** means Codex did not report a weekly window.
- **!** means the app could not verify the latest reading. Refresh or use **Sign In Again…** on a saved row. For the first row, check your CLI login.
- **Only Personal appears** — make sure you added a separate row and signed in with the correct account. Update the CLI and choose **Refresh Now**. Workspace selection depends on the experimental session methods exposed by Codex. Some CLI versions and accounts may omit those choices.
- **CLI missing** — the app checks the standalone installer, common Homebrew locations, `~/.local/bin`, `~/.npm-global/bin`, `~/bin` and supported desktop app bundles. It does not run your shell startup scripts. A CLI available only through a shell version manager may need a standalone install.

## Privacy and removal

The app uses the local [Codex app-server](https://developers.openai.com/codex/app-server/) over standard input and output. It has no analytics or hosted backend. Codex handles network requests and browser authentication. **Added profiles contain sensitive file-based credentials.** See [Privacy](PRIVACY.md) for locations, permissions and removal.

Quit the app and run **Uninstall Weekly for Codex.command** to remove the app and its login item. Profiles are preserved so you can reinstall. To update, quit the app and run the installer from the newer source folder.

## Development

```sh
./scripts/test.sh
./scripts/test-install.sh
./scripts/build.sh --universal
```

The offline protocol tests use synthetic fixtures and the Command Line Tools' Python 3. The install test runs inside a temporary home folder. The universal build goes to `.build/Weekly for Codex.app`. See [Release notes and checks](RELEASE.md) for verification steps and limitations.

## Credits

An independent fork of [gameofbitcoins/codex-usage-menubar](https://github.com/gameofbitcoins/codex-usage-menubar), distributed under the original [MIT license](LICENSE). This fork adds weekly tracking, separate sign-ins, workspace selection and a Ventura build. It is an independent community project with no affiliation to OpenAI or CodexBar.
