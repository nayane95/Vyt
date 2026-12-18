# Vyt v0.1.0

The first release of Vyt, a native macOS video app written in SwiftUI. It's a research and learning
project inspired by [ytms](https://github.com/kasvith/ytms).

> Vyt is an independent, unofficial project. It is not affiliated with, endorsed by or connected to
> YouTube, Google LLC or Alphabet Inc. Please read the [Legal](README.md#legal) section before using it.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/nayane95/Vyt/main/install.sh | sh
```

Or download **Vyt-v0.1.0.dmg** below, drag Vyt into Applications, and clear the quarantine flag once:

```sh
xattr -dr com.apple.quarantine /Applications/Vyt.app
```

You need macOS 15 or later. One app runs on both Apple silicon and Intel Macs.

## What's in it

**Watching**
- Quality picker, from Auto up to 4K where the video offers it
- Playback speed from 0.25× to 2×, in the player and from the keyboard (⇧⌘. and ⇧⌘,)
- Picture in Picture, AirPlay, full screen and a floating mini player
- Autoplay with an Up Next countdown you can cancel

**Finding**
- ⌘K search palette with live suggestions, recent searches and video previews
- Music, Sports, News, Learning and Fashion & Beauty shelves, with no sign-in needed

**Signed in (optional)**
- Home, subscriptions, history, Watch Later, liked videos and playlists
- Comments, likes, subscribing and saving to Watch Later

**Your way**
- Liquid Glass on macOS 26 and later, which can be turned off; it also follows Reduce Transparency
- Show or hide the Up Next column, comments, the description, hero banners, player buttons and sidebar
  sections
- Every keyboard shortcut can be changed in **Settings → Shortcuts**

**Offline**
- Save a video to watch without a connection, for content you have the right to save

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
