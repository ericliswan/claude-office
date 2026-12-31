# claude-office

A little macOS menu bar app that shows your Claude Code sessions as pixel avatars in an office.

| Avatar | Meaning |
|---|---|
| Typing on a laptop | Claude is working |
| Waving, with a `!` | It needs you, for example to approve a command |
| Holding a flag | It's done and you haven't looked yet |
| Asleep | Nothing going on |

The menu bar shows whichever session needs you most, plus a count of the ones waiting or done. Each project folder gets its own colour.

Click an avatar to jump to its session. In Ghostty this goes to the exact tab. In other terminals it brings the app to the front. Right-click an avatar to copy its resume command.

## Notifications

- You're always told when a session needs you.
- You're told when a turn finishes if it took 30 seconds or more and you aren't already looking at that tab. Spotting the tab only works in Ghostty.

## Build and run

You need macOS 15 or later and Xcode.

```sh
scripts/build-app.sh
open "build/Claude Office.app"
```

macOS asks for permission to send notifications, and to control Ghostty the first time it's needed. The app is signed locally without a developer certificate, so macOS may ask about Ghostty again after a rebuild.

## Tests

```sh
swift test
```

To draw the avatars to an image while working on the art:

```sh
OFFICE_SNAPSHOT=/tmp/office.png swift test
```

## How it works

Claude Code keeps a small file in `~/.claude/sessions` for each open session, with its name, folder and status. The app reads those once a second. It never writes to `~/.claude`, needs no hooks and sends nothing over the network.

That file format isn't documented and could change in a Claude Code update. All the parsing is in `LiveSession.swift`.
