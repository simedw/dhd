<img src="assets/icon.svg" width="64" height="64" alt="">

# DHD

Spotlight never works for me, so here is a minimal replacement.

It finds your apps and sends questions to ChatGPT. It's small on purpose, so fork it and make it your own.

## Install

```sh
git clone https://github.com/simedw/dhd/
cd dhd
./build.sh --install
```

This builds `DHD.app`, copies it to `~/Applications` and starts it.
You need the Xcode command line tools (`xcode-select --install`).

## Use

Press `⌥Space` and start typing.

| Type | Does |
| --- | --- |
| `saf`, `vsc`, `sysset` | Finds Safari, Visual Studio Code, System Settings |
| `?question` or `gpt question` | Asks ChatGPT |
| `??question` or `tgpt question` | Asks ChatGPT in a Temporary Chat |

| Key | Does |
| --- | --- |
| `↑` `↓` | Move the selection |
| `↩` | Open the app or run the shortcut |
| `esc` | Clear the text, then close |

Apps you open often move up the list. DHD looks in `~/Applications`, `/Applications`
and `/System/Applications`.

## Use ⌘Space instead

1. Turn off Spotlight's shortcut: System Settings → Keyboard → Keyboard Shortcuts → Spotlight.
2. Run `defaults write com.simedw.dhd hotkey "cmd+space"`.
3. Quit DHD from its menu bar icon and open it again.

The menu bar icon also has Reindex Applications and Launch at Login.

## Make it your own

The whole app is about 700 lines of Swift, so it's easy to change.

- **Shortcuts:** add a line to `Shortcut.all` in `Sources/DHD/Actions.swift`.
  A keyword plus a URL with `%s` gives you a search for anything (Google, GitHub, your wiki).
- **Folders:** change `AppIndex.roots` in `Sources/DHD/AppIndex.swift`.
- **Matching:** tune `Sources/DHD/Matcher.swift`.
- **Look:** the window is in `Sources/DHD/LauncherPanel.swift`.

Run `./build.sh --install` again after a change.

## License

MIT, see [LICENSE](LICENSE).
