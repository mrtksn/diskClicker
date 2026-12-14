# App Store submission: Disk Clicker 1.0

What's entered in App Store Connect. Character limits are Apple's.

ASO notes: the name and subtitle carry the most search weight, and Apple indexes every word in them, so the keyword field deliberately avoids repeating disk, clicker, ssd, monitor, hear, runaway, drive and writes.

## App information

| Field | Value |
|---|---|
| Name (30) | Disk Clicker: SSD Monitor |
| Subtitle (30) | Hear runaway drive writes |
| Bundle ID | com.appwared.diskClicker |
| SKU | com.appwared.diskClicker |
| Primary category | Utilities |
| Secondary category | (none) |
| Content rights | Does not contain third-party content |
| Age rating | 4+ (every question answered No / None) |
| Price | $4.99 (USD base, Apple-equalized elsewhere) |
| Availability | 174 countries: all except China mainland, which needs extra compliance filings |
| Copyright | 2026 Mertol Kasanan |
| Support URL | https://github.com/mrtksn/diskClicker/blob/main/docs/support.md |
| Marketing URL | https://github.com/mrtksn/diskClicker |
| Privacy Policy URL | https://github.com/mrtksn/diskClicker/blob/main/docs/privacy.md |

## Promotional text (170)

Your SSD is silent, so runaway disk writes go unnoticed. Disk Clicker brings back the hard-drive click, so you hear it when something starts wearing out your SSD.

## Description (4000)

Your SSD is silent, so you never hear it when an app starts hammering it. Disk Clicker brings back the clicking of an old hard drive, so runaway disk writes can't go unnoticed.

WHY IT MATTERS
A logging loop, a stuck sync, an app rewriting its cache over and over, heavy swapping: on a silent SSD these can run for hours or days. Every SSD can only be written a limited amount before it wears out, and on most modern Macs the SSD is built in and can't be replaced. Hearing the problem early is the easiest way to catch it.

AUTO MODE: A WATCHDOG YOU CAN HEAR
• Stays quiet for the everyday bursts of disk activity macOS makes all the time.
• When reading or writing stays heavy, it starts clicking softly and gets louder the longer it lasts.
• Fades out as soon as things calm down.
• Adjustable: choose how much activity counts as heavy, and how fast it gets loud.

FIND THE CULPRIT
Hear clicking you can't explain? Open Activity Monitor, choose the Disk tab and sort by Bytes Written.

ALSO INCLUDED
• Always mode: a click for every disk access, for the full retro hard-drive experience.
• Silent mode: pause the sound without quitting.
• Realistic, varied HDD sounds synthesized live: track steps, seeks and quick head movements, never a looping sample.
• Live read and write speeds and a 30-second activity graph, right in the menu bar.
• Optional launch at login.

LIGHTWEIGHT AND PRIVATE
• Lives in the menu bar, with no Dock icon.
• Uses about 1% CPU.
• Reads only the system's total disk counters. No network access, no data collection, no account.

Works with every drive connected to your Mac: internal SSD, external SSD or NVMe, and even a real hard drive.

## Keywords (100)

hdd,hard,sound,click,alarm,alert,activity,io,read,storage,health,wear,nvme,usage,watchdog,menubar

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
