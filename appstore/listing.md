# App Store submission: Disk Clicker 1.0

Everything to paste into App Store Connect. Character limits are Apple's.

## App information

| Field | Value |
|---|---|
| Name (30) | Disk Clicker |
| Subtitle (30) | Hear runaway disk writes |
| Bundle ID | com.appwared.diskClicker |
| SKU | diskclicker-mac |
| Primary category | Utilities |
| Secondary category | (none) |
| Content rights | Does not contain third-party content |
| Age rating | Answer "None" to every question → 4+ |
| Copyright | 2026 Mertol Kasanan |
| Support URL | https://github.com/mrtksn/diskClicker/blob/main/docs/support.md |
| Marketing URL | https://github.com/mrtksn/diskClicker |
| Privacy Policy URL | https://github.com/mrtksn/diskClicker/blob/main/docs/privacy.md |

## Promotional text (170)

SSDs are silent, so runaway disk writes go unnoticed. Disk Clicker brings back the hard-drive click, so you hear when something is hammering your disk.

## Description (4000)

Hard drives used to warn you. When a process went wild, the drive chattered and you noticed. SSDs are silent, so a logging loop, a stuck sync, an app rewriting its cache over and over, or heavy swapping can run for hours without you knowing.

That matters: an SSD can only be written a limited amount before it wears out, and on most Macs it can't be replaced. Disk Clicker gives your SSD back its voice, so you hear trouble early.

AUTO MODE: A WATCHDOG YOU CAN HEAR
• Stays silent for the short bursts of disk activity macOS makes all the time.
• When the disk stays busy, it starts clicking softly and gets louder the longer the activity lasts.
• Fades out as soon as things calm down.
• Choose how much activity counts as busy, and how fast it gets loud.

ALSO
• Always mode: a click for every disk access, for the full retro experience.
• Silent mode: switch it off without quitting.
• Realistic, varied clicks, synthesized live: track steps, seeks and quick head runs, never a repeating sample.
• Live read and write speeds and a 30-second activity graph in the menu bar.
• Optional launch at login.

LIGHT AND PRIVATE
• Lives in your menu bar, with no Dock icon.
• Uses about 1% CPU.
• Reads only the system's total disk counters. No network access, no data collection.

Hear clicking you can't explain? Open Activity Monitor, choose the Disk tab and sort by Bytes Written to find the culprit.

## Keywords (100)

ssd,hdd,disk,click,sound,write,activity,monitor,io,wear,drive,health,watchdog,menu bar,storage

## What's New (version 1.0)

First release.

## Screenshots (Mac, 2880 × 1800)

1. `screenshots/1-panel.png`
2. `screenshots/2-auto-mode.png`

## App Privacy

Data collection: **Data Not Collected**.

## Export compliance

The app uses no encryption. `ITSAppUsesNonExemptEncryption` is already set to NO in the Info.plist, so App Store Connect won't ask on each upload.

## App Review notes

Disk Clicker is a menu-bar app with no Dock icon. On first launch a welcome window explains it; afterwards, click the drive icon in the menu bar to open the settings panel.

The default volume is deliberately low (15%). Raise the volume slider in the panel first.

To hear it working:
1. In the panel, choose "Always". Any disk activity now produces clicks.
2. The default "Auto" mode only reacts to sustained heavy activity (above 32 MB/s for about 2 seconds), so everyday use stays silent. To test it quickly, choose "Auto", drag the "Starts after sustained I/O" slider all the way left (0.25 MB/s), then copy a large folder to an external drive, or run in Terminal:
   `dd if=/dev/zero of=~/Desktop/dc-test bs=1m count=4000 && rm ~/Desktop/dc-test`
   It starts clicking quietly and gets louder over about 20 seconds. (Duplicating a file in Finder isn't a good test: APFS clones it instantly without writing data.)

The app reads aggregate disk statistics from IOKit (IOBlockStorageDriver "Statistics"). It doesn't access files, the network or any user data. Sound is synthesized locally with AVAudioEngine.

No sign-in or demo account is needed.
