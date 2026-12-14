# Disk Clicker Support

Disk Clicker is a macOS menu-bar app that makes your SSD click like an old hard drive, so you hear runaway disk activity before it wears your SSD out.

## Getting started

- Disk Clicker lives in the menu bar: look for the drive icon at the top right of the screen. It has no Dock icon.
- Click the icon to choose a mode, set the volume and tune Auto mode.
- To see the welcome guide again, click **?** in the panel.

## Modes

- **Silent:** no sound.
- **Always:** a click for every disk access.
- **Auto** (default): stays quiet for everyday activity. When the disk stays busy above a threshold for about 2 seconds, it starts clicking softly and gets louder the longer it lasts.

## Frequently asked questions

**I don't hear anything.**
In Auto mode that's normal while your disk is idle. Default settings react only to sustained activity above 32 MB/s. To check that sound works, switch to **Always**, or lower the "Starts after sustained I/O" slider. Also check the volume slider in the panel and your Mac's output volume.

**It clicks and I don't know why.**
Something is reading or writing a lot. Open the panel:
- In the **direct download** version, "Most disk use" lists the apps that read and wrote the most in the last 30 seconds.
- In the **Mac App Store** version, click **Activity Monitor**, choose its **Disk** tab and sort by **Bytes Written** (or **Bytes Read**).

**Why doesn't the App Store version list the apps itself?**
Apple requires App Store apps to run in a sandbox that can't see other processes. The direct download version from [GitHub](https://github.com/mrtksn/diskClicker) runs outside the sandbox and can.

**It clicks too often.**
Raise the "Starts after sustained I/O" threshold, or lengthen "Reaches full volume after" so it stays quiet longer.

**How do I start it automatically?**
Tick **Launch at login** in the panel. You can also manage it in System Settings → General → Login Items.

**Does it slow down my Mac?**
No. It uses about 1% CPU, and in Silent mode its audio engine is switched off.

**Does it collect any data?**
No. See the [privacy policy](privacy.md).

**How do I quit it?**
Click the drive icon, then **Quit** (or press ⌘Q while the panel is open).

## Contact

Found a bug or have a suggestion? [Open an issue on GitHub](https://github.com/mrtksn/diskClicker/issues).
