# Pelagic

A live ASCII wallpaper for macOS. A humpback swims through shafts of light and schools of fish behind your desktop icons. Listen to the water and occasional whale songs recorded in Glacier Bay, or leave the ocean silent.

![A blue and white humpback rendered in ASCII characters, with a school of fish below and sunlight on the water above](docs/pelagic.png)

**[Download Pelagic for Apple silicon](https://github.com/tsieck/pelagic/releases/latest/download/Pelagic-macOS.zip)** · [Release notes](https://github.com/tsieck/pelagic/releases/latest) · [Build from source](#build-from-source)

## Get started

The latest download runs on Apple silicon Macs with macOS 13 or later. Pelagic 1.1.1 is signed with Developer ID and notarized by Apple. The app includes its notarization ticket, so macOS can verify it offline. You may still see the [standard first-launch confirmation](https://support.apple.com/en-us/102445) for apps downloaded from the internet.

1. Unzip the download, move **Pelagic.app** to Applications and open it. Sound starts on first launch.
2. Click the **whale tail** in the menu bar to open the controls. If the icon is hidden, open Pelagic again from Finder.
3. Drag the preview to look around the whale. Adjust **Zoom** to frame the scene.

The wallpaper passes clicks through to Finder and leaves your system wallpaper unchanged. Quit Pelagic from the menu bar to remove the scene and stop the sound.

## Controls

| Control | What it does |
| --- | --- |
| Live wallpaper | Show or hide the scene. The pause button freezes the whale and camera while leaving audio independent. |
| Camera | Zoom from 60% to 250%, rotate horizontally by up to 180° in either direction and tilt up or down by up to 70°. |
| Auto-orbit | Circle the whale once every three minutes. Turn it off to hold the current angle. |
| Reset View | Return to the original angle and 100% zoom with Auto-orbit off. Sound and detail stay as you set them. |
| Underwater sound | Mix the ocean and whale calls separately. Set the calls to zero for just the water. |
| Settings | Choose ASCII detail, primary or all displays, 15 fps energy saving and optional launch at login. |

Pelagic remembers your settings between launches. If Auto-orbit is enabled, the next orbit starts from your chosen horizontal angle. Right-click the whale tail for quick actions.

## Build from source

Use a Mac with the Swift compiler and macOS SDK from Xcode or its Command Line Tools. The bundled scene and audio let you build offline after cloning.

```sh
git clone https://github.com/tsieck/pelagic.git
cd pelagic
./build.sh build
open build/Pelagic.app
```

The script builds for the current Mac architecture and creates `build/Pelagic-macOS.zip` with an ad hoc signature for local development. The published download goes through a separate [Developer ID signing and notarization process](docs/releasing.md). For another build, choose a fresh destination such as `./build.sh build/next`.

### Edit the animation

The [Three.js scene](Scene/) combines an animated whale mesh, schools of fish, ocean lighting and a character shader. To regenerate [the bundled scene](Resources/Scene.html), install Node.js and npm, then run these commands from the repository root.

```sh
(cd Scene && npm ci && npm run build)
./build.sh build/edited
```

### Run the Mac checks

Quit the regular app before testing. The diagnostic build uses a separate preferences domain. Run these commands from the repository root in a logged-in desktop session.

```sh
./build.sh checks check
app="$PWD/checks/Pelagic.app/Contents/MacOS/Pelagic"
mkdir -p captures
cd captures
"$app" --verify-wallpaper
"$app" --camera-write
"$app" --camera-read
"$app" --camera-reset
```

The first check opens the controls, plays a quiet audio sample and prints window, animation and audio diagnostics. The three camera checks exercise zoom, rotation, orbit, pause, persistence and reset across launches. The checks write scene and control snapshots into `captures/`.

## Under the surface

- [Desktop.swift](Desktop.swift) hosts a WebKit view in a borderless window on each selected screen. Rendering pauses when the scene is fully covered. Low Power Mode reduces the frame rate from 30 to 15 fps.
- [Controller.swift](Controller.swift) handles displays, preferences and playback. [Panel.swift](Panel.swift) provides the menu bar controls and live preview.
- [Audio.swift](Audio.swift) mixes three staggered ocean loops and 16 whale phrases with AVAudioEngine. All displays share one mix. Each phrase plays once before the next shuffle, with 38 to 92 seconds between calls.
- [Icon.swift](Icon.swift) generates the app and menu bar icons. Run `swift Icon.swift` separately to regenerate them.

## Credits

Humpback song recorded at [Glacier Bay National Park and Preserve](https://www.nps.gov/glba/blogs/humpback-whale-song-november-2020.htm), Alaska, in November 2020 by NPS / Chris Gabriele. The excerpts were trimmed, filtered and faded for background listening. No claim to original U.S. Government works. See the [audio credits](Resources/Credits.txt).

The scene uses [Three.js](https://threejs.org/) under its [MIT license](Resources/THREE-LICENSE.txt).
