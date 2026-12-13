import Cocoa

// A child app-server can close stdin while starting up. By default, a write to
// that closed pipe terminates the entire menu-bar app with SIGPIPE. Ignore the
// signal so FileHandle.write surfaces an ordinary error that our UI can show.
signal(SIGPIPE, SIG_IGN)

// Explicit application entry point. Keeping a strong reference to the delegate
// makes this hand-built menu-bar bundle behave the same way as an Xcode app.
let application = NSApplication.shared
private let appDelegate = AppDelegate()
application.delegate = appDelegate
application.run()
