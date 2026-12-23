# Vyt v0.2.0

Player keys, a watched bar with resume, a Reload button, and updates from inside the app.

> Vyt is an independent, unofficial project. It is not affiliated with, endorsed by or connected to
> YouTube, Google LLC or Alphabet Inc. Please read the [Legal](README.md#legal) section before using it.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/nayane95/Vyt/main/install.sh | sh
```

Or download **Vyt-v0.2.0.dmg** below, drag Vyt into Applications, and clear the quarantine flag once:

```sh
xattr -dr com.apple.quarantine /Applications/Vyt.app
```

You need macOS 15 or later. One app runs on both Apple silicon and Intel Macs.

## Updating from v0.1.0

v0.1.0 can't update itself: run the install command above once. From v0.2.0 on, Vyt shows an **Update**
button when there's a new release.

## What's new

- **Player keys:** Space or K to play and pause, ← → or J L to skip 10 seconds, ↑ ↓ for volume, M to mute,
  F for full screen, I for the mini player, < > for speed, and 0–9 to jump through the video
- **Watched bar:** a red bar on each video shows how much you've seen, and it picks up where you left off.
  Progress stays on your Mac; clear it in **Settings → Watching**
- **Up Next** cards show when each video was uploaded
- **Reload** button and ⌘R on Home and the other sidebar pages that load from the service
- **In-app updates:** Vyt checks GitHub at launch and once a day, and installs a new version when you say so.
  Turn the check off in **Settings → General**, or use **Vyt → Check for Updates…**

## Known limitations

- Vyt isn't notarized by Apple. The Terminal install avoids the Gatekeeper prompt; a browser download
  needs the `xattr` command above.
- After an update, macOS may ask once for your password so the new version can read your saved sign-in
  from the Keychain.
- Vyt relies on interfaces that aren't documented for third-party apps. If they change, search, feeds or
  playback may stop working until Vyt is updated.
- In the sidebar, the arrow keys don't move between rows. Use ⌘1–⌘6 or Tab.
- The window can't be made narrower than 1100 points.

## Feedback

Found a bug or have an idea? [Open an issue](https://github.com/nayane95/Vyt/issues).
