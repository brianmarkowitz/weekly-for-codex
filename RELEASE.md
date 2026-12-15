# Weekly for Codex 0.2.1

## Release notes

Open **Settings → Accounts** to turn individual accounts and workspaces on or off. Turning one off hides it from the menu bar and pauses usage checks and alerts. You stay signed in, and Weekly remembers your choices when you restart.

Drag the handle beside an account or use the up and down arrows to reorder the menu and menu bar. Each Mac remembers its own order, even for accounts you turn off.

You can turn off every account. The menu bar icon stays available so you can enable one account in **Settings** or choose **Show All Workspaces** to restore them all.

[Download and checksums](https://github.com/brianmarkowitz/weekly-for-codex/releases/latest)

Unzip the download, move **Weekly for Codex.app** to Applications and open it. Sign in to a compatible Codex CLI with ChatGPT. Read the [privacy notes](PRIVACY.md) before adding sign-ins.

You can also [build from source](README.md#install-from-source) with Apple's Command Line Tools.

### Compatibility

- The universal app targets macOS 13.0 on Intel and Apple silicon. Version 0.1.0 needs one manual upgrade to receive future updates.
- The CLI's experimental workspace methods may change. A workspace must be returned as an active membership and match the account ID on the quota response. Some accounts lack weekly limits.

## Shipping an update

Increment both version fields in `resources/Info.plist` and use a clean checkout. Keep the bundle identifier, Developer ID team, and signing keys stable. The public update key and feed URL are in `resources/Updates.plist`.

1. Run `./scripts/build.sh --release` to build both architectures with the checksum-pinned Sparkle distribution. The standard installer and `--universal` are offline builds without updates.
2. Set `SIGN_IDENTITY` to the Developer ID Application identity and run `./scripts/sign-release.sh`. Submit a ZIP made with `ditto -c -k --keepParent` to Apple. Wait for acceptance, staple the app, then create a new ZIP from the stapled app.
3. Name the ZIP `Weekly-for-Codex-VERSION-universal.zip` with the short version in place of VERSION. Run `./scripts/make-feed.sh DIRECTORY` on its containing directory. It checks the stapled app and signs both ZIP and feed with the dedicated Sparkle Keychain account named after the bundle identifier.
4. Upload the ZIP, checksum, source files and unchanged `appcast.xml` to one draft release tagged `vVERSION`. Publish it as latest only after checking all assets. Never reformat a signed feed. Verify the stable feed URL from a previous installation.

## Maintainer checks

1. Run `./scripts/test.sh` and `./scripts/test-install.sh` from a clean checkout. The latter uses a temporary home and leaves the installed app alone.
2. Run `./scripts/build.sh --universal`. Verify the bundle with `codesign --verify --strict ".build/Weekly for Codex.app"` and both deployment targets with `otool -arch all -l ".build/Weekly for Codex.app/Contents/MacOS/WeeklyForCodex" | grep minos`.
3. On a test Mac, check a live read, browser sign-in, selection of a second workspace, cancellation, a relaunch, removing a row and launch at login. Confirm the main CLI still follows the original account. Check Intel and Apple silicon separately before claiming both have been tested.
4. Review `git ls-files` and verify that all screenshots use synthetic data. To regenerate the sample, run the commands below on a Ventura desktop. The demo briefly displays a menu containing only sample readings and captures that window.
5. Prepare the source archive from a clean commit with `./scripts/package-source.sh`. Extract the ZIP and repeat the offline tests. Use the ZIP and SHA-256 file for a source release. Never distribute a working folder or a profile directory.

```sh
mkdir -p .build
swiftc src/{Usage,Insights,UsageView,Protocol,Profile,MenuSettings,CodexUsageService,AppDelegate,Gauge,SettingsView}.swift scripts/Demo.swift -o .build/demo
TZ=UTC .build/demo
```
