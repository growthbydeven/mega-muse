# Mega Muse

There is no app like this on planet Earth right now, and I say that after looking for one and not finding it, so we built it in one night and now I am sharing it with the community because if you are running more than one Muse agent you already know the pain of switching windows and losing the thread and copying things from one chat to another like it is 2010.

Mega Muse puts all your Muse agents in one clean Mac window, side by side, each one signed in with its own account, each one alive at the same time, so Super Dela can be building while Zeta is researching while Suju is reviewing, and you just sit there watching your team work like a founder watching his office from the door.

![Mega Muse with three agents side by side](docs/screenshot.png)

That screenshot is real, three agents, one window, no tabs, no switching, no logging in and out, and this is exactly how I work now every single day.

## Why this will change how you use Muse

One agent is powerful, but two or three agents working at the same time is a completely different game, because while one is deep in a task the other can plan the next move and the third can check the work, and you stop being the bottleneck who carries messages between windows.

The layout is dynamic and it just works, two agents sit side by side, three agents sit in three tall columns, four agents sit in a clean 2 by 2 grid, press the plus button to add an agent, press the cross to remove one, and its login is kept safe if you ever add it back.

At the bottom there is a relay bar, you type once, you press the name of the agent who should get it, and the message lands in their chat box with a log saved, nothing ever sends by itself, you always press Enter, you are always in control.

It feels like a proper native Mac app because it is one, Liquid Glass, smooth springs, tiny footprint, fast, clean, minimal, no extra features fighting for your attention, just your agents and your work.

## The crazy part: give them one shared brain

This is where it gets wild, because if you connect the same Google Drive folder to every Muse account, your agents start sharing one memory, one task board and one message queue, so one agent writes what it learned and the next agent reads it and continues from there like they were in the same room the whole time.

Here is the full setup, simple and easy:

1. Make one folder in Google Drive and name it `Muse Bridge Shared`.
2. Connect that same Google Drive account inside every Muse account you use.
3. Open Mega Muse and press the panel button at the top right.
4. Go to the Setup tab and press **Choose shared folder**, then pick that Drive folder.
5. Copy the setup prompt for each agent from the Setup tab and paste it into that agent's chat, one time only.
6. That is it, now they share `SHARED-MEMORY.md` for facts, `MESSAGE-QUEUE.md` for notes to each other, `TASK-BOARD.md` for who is doing what, and `relay-log.md` so nothing is ever lost.

Test it once and you will smile, tell Agent A to write your launch date in the shared memory, then ask Agent B what the launch date is, and when B answers correctly without you telling it anything, you will understand why I could not keep this to myself.

One honest thing, Muse accounts cannot message each other on their own because there is no API for that, so Mega Muse is the bridge and you drive it with one press, and with the shared Drive brain that one press is honestly all it takes.

## Install in one minute

1. Download `Mega Muse.dmg` from the latest release on this repo.
2. Open it and drag **Mega Muse** onto **Applications**.
3. First time only, right-click Mega Muse, click **Open**, then click **Open** again.
4. Sign in on the left pane with account one, sign in on the right pane with account two.
5. Click each pane name and name your agents, press plus if you want a third or fourth, and start working.

That right-click step exists because this is a community build and not an App Store app, it takes two seconds and you only do it once.

## Keys

- `Cmd+1` Relay tab
- `Cmd+2` Tasks tab
- `Cmd+3` Setup tab
- `Cmd+4` Log tab
- `Cmd+Shift+H` Show or hide the panel
- `Cmd+Shift+O` Open the shared folder

## Build it yourself

You need a Mac with Xcode Command Line Tools, then two commands and you have your own copy:

```sh
xcode-select --install
./build.sh
```

The whole app is basically one Swift file, `MuseBridge/main.swift`, read it, learn from it, improve it, that is the point of sharing it.

## Privacy, clearly

This is **not an official Muse app**, it is a community build made by a Muse user for Muse users, it collects no data, it has no tracking and no analytics, each pane keeps its own login on your own Mac, relay text is saved only in your own shared folder log, and nothing is ever sent anywhere by itself.

## Help make it better

I am not selling anything here, I just wanted this to exist and now I want it to get better with the community, so if you use it and something feels off, or you have an idea that would make your agents work even better together, open an issue, send a pull request, or just tell me what you built with it.

If Mega Muse saves you even one hour of window switching, star the repo so more Muse users find it, and share it with that one friend who is running three accounts in three browser windows right now and suffering in silence.

Built with love for the Muse community. Now go run your whole team from one window.
