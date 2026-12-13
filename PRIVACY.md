# Privacy in Weekly for Codex

This independent menu bar app calls the local Codex CLI over pipes. It has no analytics, crash reporting or server of its own. Codex and the browser contact their respective services during sign-in, metadata refresh and usage checks. Your CLI settings and its own logging and telemetry policies still apply.

## Update checks

Release builds use Sparkle to check GitHub Releases daily and download updates. GitHub and its delivery services receive normal network request data, including IP address and app version. Sparkle system profiling is disabled. Workspace details, quota readings and Codex credentials are never included in update checks. Choose **Settings → App updates → Manual** to turn off scheduled checks. The local source installer omits the updater.

## Sign-ins and linked profiles

- **Current** follows the active Codex CLI. The app requests account and limit data. It never asks the CLI to log in or switch workspaces in this profile. Codex may maintain its own local state as usual.
- **Added accounts** each use a separate `CODEX_HOME` inside `~/Library/Application Support/Weekly for Codex/Profiles/`. The CLI stores authentication material there using its file credential store. The directories are restricted to your macOS user. These files are sensitive and are not encrypted by this app. Other programs running as you, and backups of this folder, could access them.
- **Linked T3 profile** uses a separately configured Codex CLI home to read usage. The preview stores the folder identifier, label and expected workspace ID in local preferences. The menu cannot switch that profile, delete its files or sign it out. The CLI may refresh its own authentication as usual.

The app saves the chosen workspace ID, its name and your label in each profile, plus your menu selection and preferences locally. The app keeps quota readings and reset credit details in memory. If you enable low balance alerts, it saves the last threshold and reset time under a hashed workspace and member identifier in local preferences. macOS notifications can show workspace names and usage on the lock screen. The CLI may also save account information. Avoid sharing the profile folders, sign-in links or screenshots of your own menus. The example in the README uses made-up data.

## Removing data

Choose **Remove Workspace** in a saved row to delete that profile, including its local CLI sign-in. This leaves the remote account, workspaces and main CLI profile alone. Local deletion does not revoke remote sessions or erase backups.

The uninstaller removes the app and its optional LaunchAgent. It preserves profiles so a reinstall can reuse them. For a full local reset, quit the app, delete `~/Library/Application Support/Weekly for Codex/` in Finder and remove the `io.github.brianmarkowitz.WeeklyForCodex` preferences domain with `defaults delete io.github.brianmarkowitz.WeeklyForCodex`. Leave your regular Codex home alone.
