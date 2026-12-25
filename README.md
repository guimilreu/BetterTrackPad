<p align="center">
  <img src="docs/icon.png" width="128" alt="">
</p>

<h1 align="center">BetterTrackPad</h1>

<p align="center">The edges and corners of your Mac's trackpad become controls, and the screen shows where your finger is.</p>

![The volume control open at the right edge of the screen, at 80%](docs/volume.png)

**Touch shows. Press uses. Lifting your finger never does anything.**

Touch the right edge and the volume appears at the edge of the screen, level with your finger. It only takes over when you press the trackpad until it clicks, so nothing goes off by accident.

## What you can do

| | |
| --- | --- |
| ![](docs/apps.png) | ![](docs/window.png) |
| **Switch apps or tabs.** Slide along an edge to the one you want and press. | **Place the window.** Hold a corner and slide: the whole trackpad stands for the screen. |
| ![](docs/fan.png) | ![](docs/map.png) |
| **Open a fan of shortcuts.** Four actions in a single corner. | **Remember where everything is.** Rest your finger on a control for a second and a map of the trackpad comes up on the screen. |

There are 27 actions you can put on any edge, any corner or in the middle of the trackpad:

- **Slide:** volume, brightness, microphone, keyboard light, timeline, scroll and zoom. Move your finger away from the edge while adjusting for finer control.
- **Pick:** open apps, tabs, the shortcut fan and window placement.
- **Do:** play or pause, next track, previous track, mute the sound or the microphone, capture the screen or an area, Mission Control, show desktop, dark mode, Do Not Disturb and lock screen.
- **Your own:** open an app, open a link, press a keyboard shortcut or run a shortcut from the Shortcuts app.

Choose **Customize…** in the menu bar to drag the controls wherever you like and resize them. Each app can have its own layout: in browsers, for example, the top edge already comes with your tabs.

![The Customize window: the trackpad in the center with the volume selected, apps above and controls below](docs/setup.png)

### Accidental touches

Touches that come while you type, or from your palm, don't open anything. The settings of the Customize window let you choose:

- **Wait after typing:** how long after the last key a touch still doesn't count, from none to 2 seconds. Typing with a hand on the trackpad also puts away a control that hasn't been pressed.
- **Palm:** how big a touch can be and still count as a finger. **Strict** may also ignore a thumb lying flat.
- **Show controls:** how long your finger has to rest before a control appears.

The app comes in English, Portuguese and Spanish. It starts in English, and you can switch in the settings of the Customize window.

## Install

You need macOS 14 or later and a trackpad: the one in your MacBook or a Magic Trackpad.

### Ready-made app

1. Download `BetterTrackPad.zip` from [Releases](https://github.com/guimilreu/BetterTrackPad/releases) and drag the app to your Applications folder.
2. Open the app. It isn't signed with a paid Apple certificate, so macOS blocks it the first time. Go to **System Settings → Privacy & Security** and click **Open Anyway**.
3. Give it the **Accessibility** permission when it asks. The welcome window then continues by itself.

### Build it yourself

You need Xcode 26 or later.

```bash
git clone https://github.com/guimilreu/BetterTrackPad.git
cd BetterTrackPad
scripts/build-app.sh
open build/BetterTrackPad.app
```

### After updating

Without the certificate, macOS treats each version as a different app and the permission stops working. In **System Settings → Privacy & Security → Accessibility**, remove BetterTrackPad from the list with the **–** button and give the permission again.

## Privacy

The app doesn't use the internet, doesn't collect anything and has no account. It needs the Accessibility permission to:

- keep the click you make on a control, instead of passing it to the app behind it;
- hold the pointer still while you adjust something;
- move windows and read the names of the tabs in the front window;
- send the keyboard shortcuts you set up.

To ignore touches while you type, macOS tells the app each time a key is pressed. The app only notes the time and whether ⌘ was held, since a shortcut isn't typing. It never looks at which key it was, and it doesn't listen at all when **Wait after typing** is set to **None**.

Your layout is stored in `~/Library/Application Support/BetterTrackPad/config.json` and can be exported to another Mac.

## Known limits

- macOS has no public way to read trackpad touches outside your own app. BetterTrackPad uses the private `MultitouchSupport` framework, and others for brightness, keyboard light and dark mode. A macOS update may change that. If the touch format changes, the app notices and turns reading off instead of doing the wrong thing.
- For the same reason, it can't be on the App Store.
- Brightness works on Apple displays. Monitors from other brands don't respond to this control.
- The timeline sets the exact time in Music and Spotify. In other apps, it presses the ← and → keys.

## Development

| Folder | What's inside |
| --- | --- |
| `Sources/TrackpadCore` | Gestures, layout, springs, heat and languages. Pure logic that doesn't depend on the Mac. |
| `Sources/BetterTrackPad/Input` | Sensor reading, haptics, click and pointer. |
| `Sources/BetterTrackPad/Actions` | What each control does to the system. |
| `Sources/BetterTrackPad/Overlay` | The on-screen drawing, in Metal. |
| `Sources/BetterTrackPad/Settings` | Customize, settings and welcome. |

The project has no external dependencies.

```bash
swift test                                  # logic, drawing and windows
SNAPSHOTS=/tmp swift test                   # also saves images of every screen, in each language
BTP_LIVE=1 swift test --no-parallel         # acts on the real Mac: volume, brightness, pointer
```

Every text in the app is written as `say("English", "Português", "Español")`, so a new one doesn't compile until it has all three.

To ask for a new action or report a problem, open an [issue](https://github.com/guimilreu/BetterTrackPad/issues). If it's about touches, include your Mac model and macOS version.

## License

[MIT](LICENSE)
