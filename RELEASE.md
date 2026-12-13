# Weekly for Codex 0.1.0

## Release notes

I built Weekly for Codex so people with older Macs could check their Codex limits without upgrading past macOS Ventura. Version 0.1.0 runs on macOS 13 or later. It shows the percentage left and the next reset time for each workspace in the menu bar, even when several workspaces share a login.

[Download the signed and notarized Mac app](https://github.com/brianmarkowitz/weekly-for-codex/releases/download/v0.1.0/Weekly-for-Codex-0.1.0-universal.zip) · [SHA-256 checksum](https://github.com/brianmarkowitz/weekly-for-codex/releases/download/v0.1.0/Weekly-for-Codex-0.1.0-universal.zip.sha256)

Unzip the download, move **Weekly for Codex.app** to Applications and open it. Sign in to a compatible Codex CLI with ChatGPT. Read the [privacy notes](PRIVACY.md) before adding sign-ins.

You can also [build from source](README.md#install-from-source) with Apple's Command Line Tools.

### Compatibility

- The universal app targets macOS 13.0 on Intel and Apple silicon. Gatekeeper accepted the published download on Intel Ventura 13.7.8. On an Apple silicon Mac, the build passed offline launch tests both natively and under Rosetta.
- The CLI's experimental workspace methods may change. A workspace must be returned as an active membership and match the account ID on the quota response. Some accounts lack weekly limits.

## Maintainer checks

1. Run `./scripts/test.sh` and `./scripts/test-install.sh` from a clean checkout. The latter uses a temporary home and leaves the installed app alone.
2. Run `./scripts/build.sh --universal`. Verify the bundle with `codesign --verify --strict ".build/Weekly for Codex.app"` and both deployment targets with `otool -arch all -l ".build/Weekly for Codex.app/Contents/MacOS/WeeklyForCodex" | grep minos`.
3. On a test Mac, check a live read, browser sign-in, selection of a second workspace, cancellation, a relaunch, removing a row and launch at login. Confirm the main CLI still follows the original account. Check Intel and Apple silicon separately before claiming both have been tested.
4. Review `git ls-files` and verify that all screenshots use synthetic data. To regenerate the sample, run the commands below on a Ventura desktop. The demo briefly displays a menu containing only sample readings and captures that window.
5. Prepare the source archive from a clean commit with `./scripts/package-source.sh`. Extract the ZIP and repeat the offline tests. Use the ZIP and SHA-256 file for a source release. Never distribute a working folder or a profile directory.

```sh
mkdir -p .build
swiftc src/{Usage,Protocol,Profile,CodexUsageService,AppDelegate,Gauge}.swift scripts/Demo.swift -o .build/demo
TZ=UTC .build/demo
```
