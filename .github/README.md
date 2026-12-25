# FM27 Access for Mac

Play Football Manager 2027 on your Mac with VoiceOver. FM27 Access is a free,
open-source mod for blind and low-vision players. It shows the game's menus,
reports and controls in its own window, as headings, tables, links and forms
that VoiceOver can read.

Do you play on Windows? Get the
[original mod](https://github.com/leoguimaoficial/Football-Manager-2027-Access).
The other guides in this repository are for Windows too.

## Based on Leo Guima's work

[Leo Guima](https://github.com/leoguimaoficial) is the original developer of
FM27 Access and makes it for Windows. This project is a fork of
[his mod](https://github.com/leoguimaoficial/Football-Manager-2027-Access), and
we use his work as our base. The part that reads the game, the pages you play on
and most of the commands come from his mod. Without his work there would be no
Mac version.

On top of that, we added what the mod needs to run on a Mac with VoiceOver. When
the Windows mod gets an update, we plan to bring it to the Mac too. We also plan
to fix a few bugs that only happen on a Mac.

## Download

There is no Mac download yet, because we are still testing. The first one will
be on the
[Releases page](https://github.com/mohammad-aloufi/Football-Manager-2027-Access-Mac/releases),
and this page will then tell you how to install it.

## What you need

- A Mac with Apple silicon. Intel Macs are not supported.
- macOS 27.
- Football Manager 2027 from Steam.
- VoiceOver, which is part of macOS.

You do not need Rosetta. So far we have tested the mod with macOS 27.3 and
Football Manager 27.2.1.

## How to play

The mod opens in its own window, and that is where you play. The game runs
behind it. Move around with VoiceOver as you would on a web page, by headings,
tables, links and form controls.

## Commands

If you know the Windows commands, press Option where Windows uses Alt. Most of
them work with Command as well, as listed here.

In a text field, Option types special letters such as ç, as usual on a Mac. Use
the commands with Command there. For the menu, the calendar or the holiday
window, leave the field first.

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

- **Command+W:** close it. The game keeps running. Start the app again to get the
  window back.
- **Command+R:** reload the page
- **Command+plus or minus:** bigger or smaller text
- **Command+0:** normal text size

## Known problems on a Mac

- Playing online has not been tested on a Mac yet.
- All match sounds play in our tests of the mod's window. We have not checked
  them in a real match on a Mac yet.

## Report a problem

Did something go wrong on a Mac?
[Tell us here](https://github.com/mohammad-aloufi/Football-Manager-2027-Access-Mac/issues/new/choose).
The form asks what happened and which versions you have. Everyone can read your
report, so leave out game saves and personal information.

Please do not send Mac problems to Leo Guima. We look after the Mac version.

## Credits and license

- [FM27 Access for Windows](https://github.com/leoguimaoficial/Football-Manager-2027-Access)
  is made by **Leo Guima**. This Mac version is based on it.
- His mod builds on
  [Football Manager 2026 Access](https://github.com/DnDeezNuts/Football-Manager-2026-Access),
  created by **DnDeezNuts**, and adapts its accessibility work with the original
  author's permission.
- The way the mod loads on a Mac builds on
  [fm-cli](https://github.com/farukkavlak/fm-cli) by **farukkavlak** and
  [fm26-player-export-macos](https://github.com/DadMych/fm26-player-export-macos)
  by **DadMych**.
- All credits and dependency notices are in [CREDITS.md](../CREDITS.md).

FM27 Access is an unofficial community project independent of Sports Interactive
and SEGA. Football Manager and related trademarks belong to their respective
owners. The project is licensed under the [GNU General Public License v3.0](../LICENSE).
