# Disk Clicker

Miss the sound of a hard drive? Disk Clicker is a tiny macOS menu-bar app that makes your silent SSD click like an old HDD whenever it's reading or writing.

<p align="center"><img src="docs/screenshot.png" width="360" alt="Disk Clicker menu-bar panel"></p>

## Modes

- **Silent:** off, no sound.
- **Always:** clicks on every disk access.
- **Auto:** ignores the short blips macOS makes all the time. Once reading or writing is sustained (about 2 seconds above a threshold you choose), it starts clicking quietly and grows louder the longer the activity lasts, then fades out when it stops.

## How it works

- Disk activity comes from the kernel's block-storage counters (the same numbers Activity Monitor shows), polled 20 times a second.
- Clicks are synthesized live, with no audio files. Each one is a short strike on a set of resonances shared by the whole "drive", with variations: single track steps, two-tick seeks, longer seeks and occasional quick runs. More I/O means more clicks.
- Runs sandboxed, with no special permissions, and uses about 1% CPU.

## Build

Requires macOS 15.2 or later and Xcode.

1. Open `diskClicker.xcodeproj`.
2. Choose your own team under *Signing & Capabilities*.
3. Run. A drive icon appears in the menu bar. There's no Dock icon.
