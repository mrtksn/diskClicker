# Disk Clicker

Disk Clicker is a tiny macOS menu-bar app that gives your silent SSD back the clicking sound of an old hard drive, so you can **hear when something is hammering your disk**.

## Why

Hard drives used to warn you. When a process went wild, the drive chattered and you noticed. SSDs are silent, so runaway disk activity goes unnoticed: a logging loop, a stuck sync or indexing job, an app rewriting the same cache over and over, heavy swapping. It can run for hours or days.

That isn't harmless. An SSD can only be written a limited amount before it wears out, and on most Macs the SSD is soldered to the logic board, so a worn-out drive means an expensive repair. A process quietly writing tens of gigabytes an hour can use up years of that write budget in weeks.

Disk Clicker's main purpose is to catch that early. In **Auto** mode it ignores everyday blips and only starts clicking when disk activity is sustained, getting louder the longer it continues. When you hear clicking you can't explain, the panel shows which app is doing the writing (in the direct download version, see below).

It's also fun.

<p align="center"><img src="docs/screenshot.png" width="360" alt="Disk Clicker menu-bar panel"></p>

## Modes

- **Silent:** off, no sound.
- **Always:** clicks on every disk access.
- **Auto** (recommended, the watchdog mode): ignores the short blips macOS makes all the time. Once reading or writing is sustained (about 2 seconds above a threshold you choose), it starts clicking quietly and grows louder the longer the activity lasts, then fades out when it stops.

## Two versions

| | Mac App Store | Direct download |
|---|---|---|
| Clicking, all three modes | ✓ | ✓ |
| Shows which apps used the disk most | Opens Activity Monitor | ✓ Listed in the panel |
| App Sandbox | Yes | No |
| Updates | Automatic, through the App Store | Download new releases from GitHub |

Apple requires Mac App Store apps to run in the App Sandbox, and a sandboxed app can't see other processes. So the App Store version has a button that opens Activity Monitor, where you sort the **Disk** tab by **Bytes Written**. The direct download version runs outside the sandbox and lists the apps that read and wrote the most over the last 30 seconds itself.

Both are built from the same code: the app checks at runtime whether it's sandboxed. The direct version can see every app and background process running under your account. System services that run as root (some Spotlight and Time Machine parts, for example) stay hidden; Activity Monitor shows those.

## How it works

- Disk activity comes from the kernel's block-storage counters (the same numbers Activity Monitor shows), polled 20 times a second.
- Clicks are synthesized live, with no audio files. Each one is a short strike on a set of resonances shared by the whole "drive", with variations: single track steps, two-tick seeks, longer seeks and occasional quick runs. More I/O means more clicks.
- In the direct download version, the "Most disk use" list comes from the per-process disk counters the kernel keeps, sampled once a second and totalled over the same 30 seconds the graph shows, ranked by bytes read plus written. Helper processes are grouped under their app, so Chrome's helpers count as Chrome.
- Needs no special permissions and uses about 1% CPU.

## Build

Requires macOS 15.2 or later and Xcode.

1. Open `diskClicker.xcodeproj`.
2. Choose your own team under *Signing & Capabilities*.
3. Run. A drive icon appears in the menu bar. There's no Dock icon.

Running from Xcode gives the sandboxed (App Store) version. To build the direct download version, signed with Developer ID and notarized, run `scripts/build-direct.sh`; the script's header explains the one-time notarization setup.

## Support and privacy

- [Support and FAQ](docs/support.md)
- [Privacy policy](docs/privacy.md): Disk Clicker collects no data and makes no network connections.
