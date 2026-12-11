# Muse Bridge

Version 1.0

A small Mac app. It puts your Muse accounts side by side in one window.

You can use 2, 3, or 4 Muse accounts at the same time. Each one stays signed in. They do not mix.

## What it does

- Shows each Muse account in its own pane.
- 2 agents sit side by side.
- 3 agents sit in 3 tall columns.
- 4 agents sit in a 2 by 2 grid.
- Press **+** at the top right to add an agent.
- Press **×** on a pane to remove that agent. Its login is kept if you add it back.
- Type in the relay bar at the bottom. Press an agent name. The text goes to that agent.
- Nothing sends by itself. You always press Enter in the chat.

## One honest thing

Muse accounts cannot talk to each other on their own. There is no API for that.

So this app is the bridge, and you drive it. One press from you moves a message from one agent to the next.

## Install

1. Open `Muse Bridge.dmg`.
2. Drag **Muse Bridge** onto **Applications**.
3. Open Applications.
4. First time only: right-click Muse Bridge, click **Open**, then click **Open** again.

That last step is needed because this app is made for you. It is not from the App Store.

## First use

1. Left pane: sign in with Muse account 1.
2. Right pane: sign in with Muse account 2.
3. Click the name at the top of each pane. Type the agent name. For example: Super Dela, Zeta.
4. Press **+** if you want a third agent. Sign in there too.

## Give them one shared brain

The agents can share one folder. Then they read and write the same notes.

1. Make a folder in Google Drive. Name it `Muse Bridge Shared`.
2. Connect that same Google Drive to every Muse account.
3. In the app, press the panel button at the top right.
4. Go to the **Setup** tab.
5. Press **Choose shared folder**. Pick the Drive folder.
6. Copy the setup prompt for each agent. Paste it into that agent's chat, one time.

The app makes these files in the folder:

- `SHARED-MEMORY.md` — facts every agent should know.
- `MESSAGE-QUEUE.md` — notes from one agent to the next.
- `TASK-BOARD.md` — who is doing what.
- `relay-log.md` — every relayed message, so nothing is lost.

Test it: tell Agent A, "Write in SHARED-MEMORY that our launch date is Monday." Then ask Agent B, "Check the shared folder. What is our launch date?" If B answers, the shared brain works.

No Obsidian is needed. Obsidian only shows the files in a nice way. It does not make the brain. The Drive folder is the brain.

## Keys

- `Cmd+1` Relay tab
- `Cmd+2` Tasks tab
- `Cmd+3` Setup tab
- `Cmd+4` Log tab
- `Cmd+Shift+H` Show or hide the panel
- `Cmd+Shift+O` Open the shared folder

## Build it yourself

You need a Mac with Xcode Command Line Tools.

```sh
xcode-select --install
./build.sh
```

That makes `Muse Bridge.dmg` in this folder.

## What is in this repo

- `MuseBridge/main.swift` — the whole app. One file.
- `MuseBridge/Info.plist` — app name and version.
- `MuseBridge/make-icon.swift` — draws a backup icon.
- `AppIcon.icns` — the app icon.
- `build.sh` — builds the app and the DMG.
- `README.txt` — the short install note inside the DMG.
- `CHANGELOG.md` — what changed in each version.

## If something is wrong

- **A pane is blank.** Press the reload icon on that pane.
- **Sign-in loops.** Press the home icon. Sign in again. Use the email or phone code if it asks.
- **Relay text did not appear.** It is copied. Click that agent's chat box. Press `Cmd+V`.
- **The app will not open the first time.** Right-click it. Click **Open**. Click **Open** again.
- **Agents cannot see the shared folder.** Connect the same Google Drive to that account first.

## Privacy

- Each pane keeps its own login on your Mac.
- The app sends nothing anywhere by itself.
- Relay text is saved only in your shared folder log.
- No tracking. No analytics.
