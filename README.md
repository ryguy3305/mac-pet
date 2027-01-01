<p align="center">
  <img src="assets/banner.png" alt="An orange cat, a black dog, a lavender bunny and a gray fox sitting above the words Mac Pet" width="100%">
</p>

<p align="center">
  <a href="../../releases/latest"><b>⬇&nbsp; Download for Mac</b></a>
  &nbsp;·&nbsp; <a href="#install">Install</a>
  &nbsp;·&nbsp; <a href="#questions">Questions</a>
  &nbsp;·&nbsp; <a href="#build-it-yourself">Build it yourself</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-F2A154?style=flat-square&labelColor=1C1C22" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Apple_silicon-and_Intel-BBA7E8?style=flat-square&labelColor=1C1C22" alt="Apple silicon and Intel">
  <img src="https://img.shields.io/badge/memory-about_11_MB-9A9CA8?style=flat-square&labelColor=1C1C22" alt="About 11 MB of memory">
  <img src="https://img.shields.io/badge/dependencies-none-FFCF56?style=flat-square&labelColor=1C1C22" alt="No dependencies">
</p>

Adopt a pet. It hangs out on your screen, and when you open a site or app that eats your day, it hops over and closes it for you.

<p align="center">
  <img src="assets/demo.gif" alt="A tab with instagram.com opens. An orange cat hops over to it, holds its paw above the close button while a countdown runs, swats the tab shut and hops home." width="800">
</p>

## What they do

| | |
| --- | --- |
| 🐾 **Close distracting tabs** | The nearest pet hops over, holds a paw above the ✕, and swats it when the countdown ends. |
| ✋ **Listen to you** | Need that tab after all? Click the countdown or press <kbd>⌃</kbd> <kbd>Esc</kbd>. That one tab is ignored until you close it. |
| 🀄 **Teach you Chinese** | Every few minutes, and after closing a tab, a pet teaches you a word or asks you one from before. |
| 🏠 **Keep you company** | Adopt up to eight: cat, dog, bunny or fox, in five colors. You pick the names. |

## Small on purpose

- The app is under a megabyte, with no dependencies and no web views.
- It uses about 11 MB of memory with one pet, and a megabyte or two more once it has taught you something.
- Nothing polls in the background. It waits for macOS to say that something changed.
- It makes no network connections and keeps no history of what you visit.

## Install

1. [Download **Mac Pet Installer**](../../releases/latest), open it, and drag Mac Pet into Applications.
2. Open Mac Pet. It isn't notarized by Apple, so macOS blocks it the first time. Go to **System Settings → Privacy & Security** and choose **Open Anyway**.
3. Adopt your first pet.
4. Allow **Mac Pet** under **Privacy & Security → Accessibility**. That is how it reads the front tab's address and presses its close button.

## Questions

<details>
<summary><b>Which browsers work?</b></summary><br>

Tabs are closed in Safari, Chrome, Firefox, Brave and Edge. In any app on your blocklist, the window's close button is pressed. An app without one, like a full-screen game, is hidden instead.
</details>

<details>
<summary><b>What is blocked to begin with?</b></summary><br>

Instagram, TikTok, X, Facebook, Reddit, Snapchat, YouTube, Netflix, Twitch, Hulu, Disney+ and the Steam app.

Change the list any time with **Edit Blocklist…** in the menu bar.
</details>

<details>
<summary><b>How do the Chinese lessons work?</b></summary><br>

There are 267 everyday words, the most useful first. A new one is shown with its pinyin and meaning. Click it to hear it. Later a pet asks what it means: click the question and pick an answer. Words you remember come back after longer and longer waits, from minutes to two months, and the ones you miss start over. Once you know a word a little, you are asked for the Chinese instead.

Lessons come while a pet is awake, so not during breaks. Choose **Teach Me Chinese** in the menu for one right away. Under **Customize** you can change how often they come, turn them off, or keep them silent. It all works offline.
</details>

<details>
<summary><b>Can I change how long I get, or the shortcut?</b></summary><br>

Yes, under **Customize** in the menu bar: 3, 5 or 10 seconds of warning, how long a tab is ignored for, the length of breaks, the size of your pets, and the shortcut.
</details>

<details>
<summary><b>Does it start by itself?</b></summary><br>

Only if you turn on **Launch at Login** in the menu bar.
</details>

<details>
<summary><b>I allowed it, but my pet still says it can't close tabs</b></summary><br>

This can happen after an update. Click the pet: that clears the old entry and asks macOS again. Then switch **Mac Pet** on under **Accessibility**.
</details>

<details>
<summary><b>How do I remove it?</b></summary><br>

Turn off **Launch at Login**, quit Mac Pet from its menu, and drag it from Applications to the Trash.
</details>

## Build it yourself

You need a Mac with macOS 14 or later, and Xcode or its command line tools.

```sh
./build.sh          # or ./build.sh test to run the tests first
open "build/Mac Pet.app"
```

`./build.sh dmg` also makes the installer. If you have no Apple Development certificate, the app is signed ad hoc, and macOS may ask for the Accessibility permission again after each build.

<details>
<summary><b>How the code is laid out</b></summary><br>

| File | What it does |
| --- | --- |
| `main.swift` | Menu bar, focus mode, warnings, and who is on screen |
| `Watcher.swift`, `Accessibility.swift` | Notice the front tab or window, and find its close button |
| `Blocklist.swift` | Decides what is blocked |
| `Perch.swift`, `Flight.swift` | A pet on the screen, and the physics of carrying it |
| `MissionControl.swift` | Notices Mission Control opening and closing |
| `Notice.swift` | The countdown shown before anything closes |
| `Shortcut.swift` | The key that calls a pet off, and the window to change it |
| `Chinese.swift` | The words, and when each one comes up again |
| `Hop.swift` | The trip to the close button and back |
| `Pet.swift`, `Pose.swift`, `PetArt.swift`, `Puppet.swift` | The pets: who they are, how they move, how they are drawn |
| `AdoptWindow.swift`, `SettingsWindow.swift` | Windows, each run as a short-lived process so their memory is returned |
| `Tools/` | Draws the icon, the banner, the installer's background and the demo film |

There are no image files for the pets. They are drawn in code.
</details>

## License

[MIT](LICENSE)
