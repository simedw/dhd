<img src="assets/icon.svg" width="64" height="64" alt="">

# DHD

Spotlight never works for me, so here is a minimal replacement.

It finds your apps and sends questions to ChatGPT. Nothing else.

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
| `??question` or `tgpt question` | Asks ChatGPT in a private (temporary) chat |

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

## Add shortcuts

Edit `Shortcut.all` in `Sources/DHD/Actions.swift`, then run `./build.sh --install` again.

## License

MIT, see [LICENSE](LICENSE).
