# Riff Loop

Read PROJECT_STATUS.md, HANDOVER.md and AUDIO_ENGINE.md before changing the audio path.
Keep the app offline and dependency-free. Respect existing work. Never commit recordings, credentials, signing files or local device state.
Use immutable stereo Float32 clips. Only the audio callback advances transport. Keep allocation, locks, storage and SwiftUI outside that callback.
For parallel development assign one owner per directory and agree on model changes first. Test on the host and with Xcode where available. Always distinguish simulator, host and physical iPhone results.
