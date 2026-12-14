# Disk Clicker

Disk Clicker is a tiny macOS menu-bar app that gives your silent SSD back the clicking sound of an old hard drive, so you can **hear when something is hammering your disk**.

## Why

Hard drives used to warn you. When a process went wild, the drive chattered and you noticed. SSDs are silent, so runaway disk activity goes unnoticed: a logging loop, a stuck sync or indexing job, an app rewriting the same cache over and over, heavy swapping. It can run for hours or days.

That isn't harmless. An SSD can only be written a limited amount before it wears out, and on most Macs the SSD is soldered to the logic board, so a worn-out drive means an expensive repair. A process quietly writing tens of gigabytes an hour can use up years of that write budget in weeks.

Disk Clicker's main purpose is to catch that early. In **Auto** mode it ignores everyday blips and only starts clicking when disk activity is sustained, getting louder the longer it continues. If you hear clicking you can't explain, open Activity Monitor, go to the **Disk** tab and sort by **Bytes Written** to find the culprit.

It's also fun.

<p align="center"><img src="docs/screenshot.png" width="360" alt="Disk Clicker menu-bar panel"></p>

## Modes

- **Silent:** off, no sound.
- **Always:** clicks on every disk access.
- **Auto** (recommended, the watchdog mode): ignores the short blips macOS makes all the time. Once reading or writing is sustained (about 2 seconds above a threshold you choose), it starts clicking quietly and grows louder the longer the activity lasts, then fades out when it stops.

## How it works

- Disk activity comes from the kernel's block-storage counters (the same numbers Activity Monitor shows), polled 20 times a second.
- Clicks are synthesized live, with no audio files. Each one is a short strike on a set of resonances shared by the whole "drive", with variations: single track steps, two-tick seeks, longer seeks and occasional quick runs. More I/O means more clicks.
- Runs sandboxed, with no special permissions, and uses about 1% CPU.

## Build

Requires macOS 15.2 or later and Xcode.

1. Open `diskClicker.xcodeproj`.
2. Choose your own team under *Signing & Capabilities*.
3. Run. A drive icon appears in the menu bar. There's no Dock icon.

## Support and privacy

- [Support and FAQ](docs/support.md)
- [Privacy policy](docs/privacy.md): Disk Clicker collects no data and makes no network connections.
