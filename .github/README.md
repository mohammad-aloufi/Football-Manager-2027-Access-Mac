# FM27 Access for Mac

Play Football Manager 2027 on your Mac with VoiceOver. FM27 Access is a free,
open-source mod for blind and low-vision players. It shows the game's menus,
reports and controls in its own window, as headings, tables, links and forms
that VoiceOver can read.

## Based on Leo Guima's work

[Leo Guima](https://github.com/leoguimaoficial) is the original developer of
FM27 Access and makes it for Windows. This project is a fork of
[his mod](https://github.com/leoguimaoficial/Football-Manager-2027-Access), and
we use his work as our base. The part that reads the game, the pages you play on
and most of the commands come from his mod. Without his work there would be no
Mac version.

On top of that, we added what the mod needs to run on a Mac with VoiceOver. When
his mod gets an update, we plan to bring it to the Mac too. We also plan to fix
a few bugs that only happen on a Mac.

## Download and install

1. Go to the
   [newest release](https://github.com/mohammad-aloufi/Football-Manager-2027-Access-Mac/releases/latest)
   and download the zip file whose name starts with **FM27-Access-Mac**.
2. Open the file in your Downloads folder. Safari may have done this already.
   You get the app **FM27 Access**.
3. Move the app to your Applications folder.
4. Open it. macOS tells you that it was downloaded from the internet. Choose
   **Open**.

The first time, the app gets the mod ready for your game. This takes about a
minute and needs the internet. Then it starts the game, and the mod opens in the
app's own window.

From then on, open FM27 Access instead of starting the game in Steam. The app
changes nothing in the game itself. To play without the mod, start the game in
Steam.

### Update or remove it

- **Update:** the app does this itself. Each time you open it, it first looks for
  a new version. If there is one, the app downloads it, installs it and restarts.
  Your bookmarks and sound settings stay. The very first download could not do
  this yet. If yours is from before December 27, 2026, download the app once more
  and move it to your Applications folder in place of the old one.
- **Remove:** move the app to the Trash. The files it made are in the folder
  `FM27 Access` in `~/Library/Application Support`, and you can delete that
  folder too. Your game and your saves stay as they are.

## What you need

- A Mac with Apple silicon. Intel Macs are not supported.
- macOS 27.
- Football Manager 2027 from Steam.
- VoiceOver, which is part of macOS.

You do not need Rosetta. So far we have tested the mod on one Mac, with
macOS 27.3 and Football Manager 27.2.1.

## How to play

The mod opens in its own window, and that is where you play. The game runs
behind it. Move around with VoiceOver as you would on a web page, by headings,
tables, links and form controls.

## Commands

Most commands use Command. A few use Option, because Command already does
something else there on a Mac. Command+M, for example, minimizes the window.

In a text field, Option types special letters such as ç, as usual on a Mac. To
use a command with Option, leave the field first.

### Anytime

- **Command+1:** Messages
- **Command+2:** First Team
- **Command+3:** Tactics
- **Command+4:** Player Database
- **Command+5:** Staff
- **Command+6:** Fixture Schedule
- **Option+M:** the menu. Type part of a name to find a screen.
- **Option+C:** the calendar
- **Option+H:** the holiday window
- **Command+Return:** Continue
- **Command+backslash:** hear what Continue does next, with the date and time.
  1Password uses this one too. If it opens, press Option+backslash.
- **Command+S:** save
- **Command+P:** the FM menu
- **Command+I:** more about the item you are on
- **Control+Return:** actions for the item you are on
- **Command+left bracket:** back
- **Command+right bracket:** forward
- **Option+Right arrow:** in Messages, go to the text of the message
- **Option+Left arrow:** in Messages, go back to the list
- **Control with 1 to 9, 0, minus or equals:** your bookmarks
- **Escape:** close a card, dialog or menu

### During a match

For the score and Command+1 to 4, press twice quickly to hear more.

- **Option+backtick:** the score
- **Command+1:** your best-rated players
- **Command+2:** the players in the best condition
- **Command+3:** body language
- **Command+4:** attendance and weather
- **Command+5:** who has the ball and where it is
- **Command+7:** how far the ball is from the goal being attacked
- **Command+P:** pause or resume
- **Option+M:** match settings

### Lists

- **Space, or VoiceOver's Control+Option+Space:** open the list
- **Up and Down arrows:** move through it
- **Return:** choose
- **Escape:** close it without changing anything
- **Right and Left arrows:** open a submenu, or go back out of it

### The mod's window

- **Command+Q:** quit the game. It asks you first, but it doesn't remind you to
  save. The mod closes with it.
- **Command+W:** close only the mod's window. The game keeps running. Start the
  app again to get the window back.
- **Command+R:** reload the page
- **Command+plus or minus:** bigger or smaller text
- **Command+0:** normal text size

## Known problems on a Mac

- Playing online has not been tested on a Mac yet.

## Report a problem

Did something go wrong on a Mac?
[Tell us here](https://github.com/mohammad-aloufi/Football-Manager-2027-Access-Mac/issues/new/choose).
The form asks what happened and which versions you have. Everyone can read your
report, so leave out game saves and personal information.

Please do not send Mac problems to Leo Guima. We look after the Mac version.

## Credits and license

- [FM27 Access](https://github.com/leoguimaoficial/Football-Manager-2027-Access)
  is made by **Leo Guima**. This Mac version is based on it.
- His mod builds on
  [Football Manager 2026 Access](https://github.com/DnDeezNuts/Football-Manager-2026-Access),
  created by **DnDeezNuts**, and adapts its accessibility work with the original
  author's permission.
- The way the mod loads on a Mac builds on
  [fm-cli](https://github.com/farukkavlak/fm-cli) by **farukkavlak** and
  [fm26-player-export-macos](https://github.com/DadMych/fm26-player-export-macos)
  by **DadMych**.
- All credits and dependency notices are in [CREDITS.md](../CREDITS.md) and, for
  the parts that only the Mac app has, in
  [mac/loader/NOTICES.txt](../mac/loader/NOTICES.txt).

Do you want to build the Mac app yourself or work on it?
[mac/README.md](../mac/README.md) has the steps, and
[mac/CHANGELOG.md](../mac/CHANGELOG.md) says what changed in each version. The
other guides in this repository belong to Leo Guima's mod and don't fit the Mac
version.

FM27 Access is an unofficial community project independent of Sports Interactive
and SEGA. Football Manager and related trademarks belong to their respective
owners. The project is licensed under the [GNU General Public License v3.0](../LICENSE).
