# Sourced by the installer and uninstaller.
: "${HOME:?Missing home directory}"
if [[ "$HOME" != /* || "$HOME" == "/" ]]; then exit 1; fi
app="$HOME/Applications/Weekly for Codex.app"
identifier="io.github.brianmarkowitz.WeeklyForCodex"
check_app() {
    if [[ -L "$app" ]] || { [[ -e "$app" ]] && [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist" 2>/dev/null || true)" != "$identifier" ]]; }; then
        echo "An unrelated file or link occupies $app. Move it first." >&2
        exit 1
    fi
    if /usr/bin/pgrep -x WeeklyForCodex >/dev/null; then
        echo "Quit Weekly for Codex from the menu bar, then try again." >&2
        exit 1
    fi
}
