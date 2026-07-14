# VoiceIt

VoiceIt is a simple iPhone soundboard for parents of minimally verbal children. Record a voice sample, trim it, give it a title and color, then play it back from a large tile. Tiles can be reordered, duplicated, or shared, and everything stays on the device unless a recording is explicitly shared.

<p align="center">
  <img src="docs/voiceit-demo.gif" alt="VoiceIt app demonstration" width="320">
</p>

## Install On Your iPhone

You need a Mac, an iPhone, and a USB cable to install VoiceIt on your iPhone. If you need help, I suggest asking an AI assistant to walk you through it step by step. Just copy and paste this prompt:

```
I want to install an iPhone app from GitHub onto my own iPhone using Xcode. Please guide me one step at a time and wait for me to confirm each step before continuing.

The app is called VoiceIt. I need help with:
- installing Xcode
- downloading the GitHub repository (https://github.com/guidolang/voiceit)
- opening `VoiceIt.xcodeproj` in Xcode
- selecting my iPhone as the run destination
- setting up Signing & Capabilities with my Apple ID
- changing the bundle identifier if necessary
- running the app on my iPhone
- allowing microphone access
- enabling Developer Mode or trusting the developer account if iOS asks

Also explain that without an active Apple Developer Program membership, the app will need to be reinstalled after 7 days.
```

## Development

Build:

```sh
xcodebuild build -project VoiceIt.xcodeproj -scheme VoiceIt -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

Test:

```sh
xcodebuild test -project VoiceIt.xcodeproj -scheme VoiceIt -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

For local device signing, copy `Config/LocalSigning.example.xcconfig` to `Config/LocalSigning.xcconfig` and replace `YOUR_TEAM_ID` with your Apple Developer Team ID. The local file is ignored by Git.

## Privacy

VoiceIt does not collect or transmit personal data. Voice recordings and tile settings are stored locally on the device unless a recording is explicitly shared.

## Support

For support, bug reports, or feature requests, please open a [GitHub issue](https://github.com/guidolang/voiceit/issues).
