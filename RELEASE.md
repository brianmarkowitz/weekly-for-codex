# Weekly for Codex 0.1.0 — source preview

## Draft release notes

Weekly for Codex brings weekly remaining percentages and reset times to the menu bar on macOS Ventura and later. Follow the current Codex CLI session, add separate accounts or track multiple workspaces with the same email. Focus on one workspace or view several at once.

Download the source archive and follow the [installation instructions](README.md#install-from-source). You need Apple's Command Line Tools and a compatible Codex CLI. Read the [privacy notes](PRIVACY.md) before adding sign-ins.

### Compatibility

- Intel Ventura 13.7.8 with Swift 5.8.1 and Codex CLI 0.177.4 was used for development. The universal build includes an arm64 slice targeting macOS 13.0. Testing on Apple silicon hardware is still pending.
- The CLI's experimental workspace methods may change. A workspace must be returned as an active membership and match the account ID on the quota response. Some accounts lack weekly limits.
- This preview builds locally. A binary for general download would need separate Developer ID signing and notarization.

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
