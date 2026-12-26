# The Mac app

This folder has what the mod needs on a Mac. The mod itself is Leo Guima's code,
in the folders beside this one. The page's part for the Mac is
`FM27Access.Plugin/Server/mac.js`.

## How it works

- `Setup.swift` makes the folder `~/Library/Application Support/FM27 Access/run`.
  It holds the loader, the mod, and a copy of the game's small launcher beside
  links to the real game. The copy gets a new signature on the player's Mac,
  because macOS does not let the original launcher load a mod. The game in
  Steam's folder is only read.
- `prepare` makes the files that connect the mod with the game, out of the
  game's own program file. They belong to the game, so they are made on each
  player's Mac and are never part of a download.
- `loader` builds BepInEx for Apple silicon. The three patches are our changes.
- `Window.swift` starts the game, shows the mod's page and closes with the game.

## Build it

You need a Mac with Apple silicon, Xcode, the .NET SDK 10, CMake and the game
from Steam.

```bash
mac/loader/build.sh ~/fm27-loader
mac/build.sh ~/fm27-app ~/fm27-loader ~/"Library/Application Support/Steam/steamapps/common/Football Manager 27/fm.app"
```

The app is then in `~/fm27-app`. It is made for your own Mac. To give it to
others, `mac/release.sh` signs it with an Apple Developer account, has Apple
check it and packs it.

## Test it

None of these opens the game or shows anything on the screen.

```bash
tests/mac/setup.sh
tests/mac/window.sh
swiftc -O tests/mac/run.swift -o ~/fm27-app/run && ~/fm27-app/run FM27Access.Plugin/Server
tests/mac/prepare.sh ~/"Library/Application Support/FM27 Access/run" "/Applications/FM27 Access.app/Contents/MacOS/prepare"
tests/mac/app.sh ~/"fm27-app/FM27 Access.app" ~/"Library/Application Support/Steam/steamapps/common/Football Manager 27/fm.app"
```

They test, in this order, getting a Mac ready and starting the game, the mod's
window, the page in Safari's engine, making the files from the game, and the
finished app from a clean start. The mod itself has its tests in
`FM27Access.Tests` and `tests/companion`.
