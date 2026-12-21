# DeskType

Type on a bare desk with an overhead camera. DeskType watches both hands, fits a split QWERTY layout to your resting fingers, and displays text over the camera feed. Hide the guides to leave just your hands, the desk and your words.

**Experimental macOS prototype.** Recognition depends on the camera angle, lighting and how you move your fingers. Accuracy and typing speed haven't been measured. The app writes to its own window. Use **Copy text** to move the result to another app.

## Quick start

On macOS 14 or later with Xcode 15 or newer and the command line tools installed, open Terminal in this folder and run

```sh
make run
```

This builds and opens `dist/DeskType.app` for your Mac. Use `make build` to build without opening the app. The local build is ad hoc signed. There are no third-party packages or API keys.

Start in **Practice** and click the keys. Try a misspelling such as “hellp” followed by space. If the English spell checker offers a close correction, **Undo correction** restores what you typed. Turn off **Autocorrect** for names or other languages.

## Set up the camera

1. Mount a webcam or an iPhone above the desk, facing straight down in landscape. Include your wrists and leave room above and below your fingertips. Use even lighting. For an iPhone, [set up Continuity Camera](https://support.apple.com/en-us/102546) first.
2. Choose the camera, click **Start camera**, and grant camera access. If the device is missing, connect it and refresh the list. If your wrists appear at the top, stop the camera, select **Rotate 180°**, and restart.
3. Rest your left fingers on imaginary **A S D F** keys and your right fingers on **J K L ⌫**. Leave at least three key widths between your index fingers. Keep all eight fingers visible and gently spread.
4. Click **Calibrate** and hold still until the progress bar fills. If it stalls, check the fingertip dots, increase the gap between your hands, or move the camera farther away.
5. Start with slow, deliberate taps. Flex one finger toward a key and return it quickly. Tap either thumb for Space and the right pinky for Delete. Increase **Sensitivity** for missed taps, decrease it for accidental ones. Moving the camera or shifting your hands calls for another calibration.
6. Turn off **Guides** for a clear view. **Pause** stops typing while keeping the preview running. **Stop camera** ends capture and returns to practice.

## Adding spaces

With both hands in view, give either thumb a short flex and release it near its resting position. It doesn't need to reach the spacebar. A brief **Space** label confirms the tap, even when guides are hidden. You can also tap the on-screen spacebar with a finger, click **Space** below the preview, or press the Mac spacebar.

If you prefer to pause between words, enable **Auto-space** after calibration. It adds a space after 0.85 seconds without another camera keystroke. A manual space, deletion, or pause in capture cancels the pending insertion. Leave it off if you often pause within a word.

## How it works

- [Camera.swift](Sources/Camera.swift) uses AVFoundation and Vision to locate the fingertips and middle knuckle of each hand. Video frames stay in memory on your Mac. DeskType does not record video or send it to a server.
- [Keyboard.swift](Sources/Keyboard.swift) averages 16 stable observations for the layout. It subtracts shared motion across fingertips and looks for a short movement followed by a reversal. The hands can register taps independently. Thumbs have a lower movement threshold and always map to Space. Other fingers select the key nearest their peak movement.
- [Typing.swift](Sources/Typing.swift) checks English spelling on space and ranks suggestions by key distance. It can repair a nearby letter substitution. It cannot infer arbitrary missing words or reliably distinguish a tap from a similar gesture.
- [Session.swift](Sources/Session.swift) and [DeskType.swift](Sources/DeskType.swift) coordinate camera state and the SwiftUI interface. The transcript stays in memory until you clear it or quit. Copying places it on the system clipboard.

The code is open source under the [MIT license](LICENSE). It uses Apple's macOS frameworks. See [Contributing](CONTRIBUTING.md) for ways to improve recognition.
