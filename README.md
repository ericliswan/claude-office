# claude-office

A little macOS menu bar app that shows your Claude Code sessions as pixel avatars in an office, and keeps a journal of everything you've worked on.

https://github.com/user-attachments/assets/4f24d29c-e2b0-429e-929c-791cb0d877e2

## The office

![Five avatars in an office, each doing a different kind of work](docs/office.png)

Click the avatar in the menu bar to see every open session.

| Avatar | Meaning |
|---|---|
| Thought cloud | Claude is thinking |
| Laptop | Editing files |
| Terminal | Running a command |
| Book | Reading or searching files |
| Globe | Browsing the web |
| Small avatars alongside | Subagents are helping |
| Waving, with a `!` | It needs you, for example to approve a command |
| Holding a flag | It's done and you haven't looked yet |
| Asleep | Nothing going on |

The menu bar shows whichever session needs you most, plus a count of the ones waiting or done. Each project folder always gets the same colour. There are 8, so two projects can share one.

Click an avatar to jump to its session. In Ghostty this goes to the exact tab. In other terminals it brings the app to the front. Right-click an avatar to copy its resume command.

The gear menu has Open at Login and Quit.

## Plan limits

The menu can also show how much of your 5-hour and weekly limits you've used, and when they reset. Claude Code only shares those numbers with its status line, so this needs a small script. Add this to `~/.claude/settings.json`, with the path to your copy of the repo:

```json
"statusLine": {
  "type": "command",
  "command": "/path/to/claude-office/scripts/save-usage.sh"
}
```

If you already have a status line script, keep it and have it pass the JSON it's given to `save-usage.sh` as well. The script prints nothing itself.

The bars appear after Claude's next reply, and turn red at 90%. They only update while you're using Claude Code, so usage from elsewhere, like claude.ai, shows up the next time Claude Code replies. You need a Claude subscription, because API accounts don't have these limits.

## Notifications

- You're always told when a session needs you.
- You're told when a turn finishes if it took 30 seconds or more and you aren't already looking at that tab. Spotting the tab only works in Ghostty.

## Journal

![The journal, with a list of sessions and one open](docs/journal.png)

Press Journal in the menu to see past sessions. You can search titles, projects and prompts, read back what you asked and where you left off, open linked pull requests, and copy the command to resume a session.

Claude Code deletes transcripts after 30 days by default. The journal keeps its own copy of your prompts and token counts, so old sessions stay readable, but a session can't be resumed once its transcript is gone. To keep transcripts longer, set `cleanupPeriodDays` in `~/.claude/settings.json`.

## Stats

![Prompts a day, busiest hours and tokens by project](docs/stats.png)

The Stats tab shows prompts per day, your busiest hours and tokens written per project. Token counts come from transcripts, so they start from the oldest transcript that existed when you first ran the app. Prompts go back as far as Claude Code's own history.

## Build and run

You need macOS 15 or later and Xcode.

```sh
scripts/build-app.sh
open "build/Claude Office.app"
```

macOS asks for permission to send notifications, and to control Ghostty the first time it's needed. The app is signed locally without a developer certificate, so macOS may ask about Ghostty again after a rebuild.

If you want it to open at login, move the app to your Applications folder first.

## Privacy

Nothing is sent over the network. The app only reads from `~/.claude` and never writes there.

The journal is saved in `~/Library/Application Support/ClaudeOffice/journal.json`. It contains the text of your prompts, and only your user account can read it. Delete the file to clear the journal. The app will rebuild it from whatever Claude Code still has.

If you set up plan limits, the script saves the percentages and reset times next to it in `usage.json`.

## Tests

```sh
swift test
```

Some extras are off unless you ask for them:

| Command | What it does |
|---|---|
| `OFFICE_SNAPSHOT=/tmp/office.png swift test` | Draws every avatar to an image |
| `OFFICE_WINDOWS=/tmp swift test` | Draws the journal and stats with made-up sessions |
| `OFFICE_VIDEO=/tmp/showcase.mp4 swift test --filter video` | Makes the showcase video. Needs `ffmpeg` and takes about 4 minutes |
| `OFFICE_REAL=1 swift test` | Reads your real sessions and prints how long it took |
| `scripts/make-icon.sh` | Redraws the app icon |

## How it works

| What | Where it comes from | Code |
|---|---|---|
| Open sessions and their status | `~/.claude/sessions`, read once a second | `LiveSession.swift` |
| What a session is doing | The end of its transcript in `~/.claude/projects` | `Activity.swift` |
| Plan limits | Claude Code's status line, through `scripts/save-usage.sh` | `Usage.swift` |
| Past prompts | `~/.claude/history.jsonl` | `Journal.swift` |
| Titles, branches, pull requests and tokens | Transcripts in `~/.claude/projects` | `Journal.swift` |

It needs no hooks, and everything except plan limits works without setup. These file formats mostly aren't documented and could change in a Claude Code update.
