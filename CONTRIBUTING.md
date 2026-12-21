# Contributing to DeskType

Build with `make build` and open the local app with `make run`. Keep pull requests focused on one change and describe how someone else can reproduce the behavior.

## Reporting tracking problems

Include the macOS version, camera model, approximate angle and distance, lighting, sensitivity, and what you expected to type. A short invented phrase and the actual output are usually enough. Please keep personal transcripts and camera recordings out of the repository.

## Useful first projects

- Improve tap detection when several fingertips move together. Compare missed and extra taps separately.
- Add a calibration hint when the hand positions place keys outside the image.
- Add alternate keyboard layouts and language options. Keep key geometry and correction rules consistent.

When changing recognition, include the camera setup and any before and after observations in the pull request. For interface changes, show the practice screen using sample text. Keep camera processing on the device.

Contributions are distributed under the project's [MIT license](LICENSE).
