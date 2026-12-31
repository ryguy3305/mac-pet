# Mac Pet

A tiny pet that lives on your Mac and closes distracting tabs. Open a site or app on your blocklist and the nearest pet hops over, holds a paw over the close button, and swats it unless you call them off.

![An orange cat, a black dog, a lavender bunny, an orange fox and a gray cat](assets/pets.png)

## Features

- **Adopt up to eight pets.** Cat, dog, bunny or fox, in five colors, each with a name.
- **They hang out.** They groom, yawn, stretch, nap and make (silent) noises. Pick them up, swing them around or throw them. Open Mission Control and they float off in zero gravity, then drop when you close it.
- **They keep you on task.** A countdown appears on the page first. Click it, or press ⌃Esc (you can change the shortcut), to have that tab ignored until you close it. Opening the site in a new tab brings them back.
- **Focus mode and breaks** from the menu bar.
- **Light.** The app is about 400 KB with no dependencies, and uses roughly 11 MB of memory with one pet. Nothing polls in the background.

Tabs are closed in Chrome and Firefox. For blocked apps, the window's close button is pressed.

## Build and run

Needs an Apple silicon Mac with macOS 14 or later, and Xcode or its command line tools.

```sh
./build.sh          # or ./build.sh test to run the tests first
open "build/Mac Pet.app"
```

`./build.sh dmg` also makes `build/Mac Pet Installer.dmg`, a window for dragging the app into Applications. It isn't notarized by Apple, so on another Mac the first launch is blocked until you choose **Open Anyway** in System Settings → Privacy & Security.

Then allow **Mac Pet** in System Settings → Privacy & Security → Accessibility. It is used to read the front tab's address and press its close button.

If you have no Apple Development certificate, the app is signed ad hoc, and macOS may ask for that permission again after each build.

## Privacy

Everything stays on your Mac. The app makes no network connections and keeps no history of what you visit.

## How it works

| File | What it does |
| --- | --- |
| `main.swift` | Menu bar, focus mode, warnings, and who is on screen |
| `Watcher.swift`, `Accessibility.swift` | Notice the front tab or window, and find its close button |
| `Blocklist.swift` | Decides what is blocked |
| `Perch.swift`, `Flight.swift` | A pet on the screen, and the physics of carrying it |
| `MissionControl.swift` | Notices Mission Control opening and closing |
| `Notice.swift` | The countdown shown before anything closes |
| `Shortcut.swift` | The key that calls a pet off, and the window to change it |
| `Hop.swift` | The trip to the close button and back |
| `Pet.swift`, `Pose.swift`, `PetArt.swift`, `Puppet.swift` | The pets: who they are, how they move, how they are drawn |
| `Tools/artwork.swift` | Draws the app icon and the installer's background |
| `AdoptWindow.swift`, `SettingsWindow.swift` | Windows, each run as a short-lived process so their memory is returned |
