# Saryu AI for iPhone and Android

The mobile app brings Saryu's Study, Quiz, Hints and Code spaces to iOS and Android. The 2B model runs on the phone through `llama.rn`; chat stays local after the one-time model download. The app does not need an account or an inference API.

The first setup downloads about 1.3 GB over HTTPS, checks the model's pinned version and SHA-256, and keeps the file in the app's private storage. Keep about 1.6 GB free for setup. The model stays available offline after verification. A phone with 6 GB or more of RAM is recommended for smoother use. The app does not send chat content to the download host.

## Phone design

The app uses the Saryu waterfall mark and the airy blue, mint and peach colour palette from the Saryu web design. The Study and Code dock supports taps and horizontal finger dragging. The dock and glass buttons use a clear animated lens that ports signed-distance, bevel, rim and touch lighting calculations from the bundled Rust Glass shader to Skia. Native glass or blur supplies the backdrop. The full desktop Rust Glass renderer does not have a mobile backend.

The original [Rust Glass](https://github.com/MasterKPG/rust-glass) material and shaders are included in `vendor/rust-glass` with their MIT license. The mobile material constants are generated from the Rust source by `scripts/sync-rust-glass.mjs`. Other iOS controls use Apple's native liquid-glass effect on supported versions, with translucent blur as the fallback and on Android.

Study, Quiz and Hints share one conversation space. Code has its own workspace and can preview self-contained HTML games in a local WebView. Python and other code are displayed for review; the phone app does not execute them.

## Build the app

Install Node.js 24, Xcode for iPhone builds, or Android Studio with its Android SDK for Android builds. From the repository root:

```sh
cd mobile
npm ci
npm run ios
```

For Android, run:

```sh
cd mobile
npm ci
npm run android
```

These commands create a native development build because the local inference engine, glass effects, file downloads and WebView need native modules. Expo Go cannot run the model engine. After installing the development build, `npm run start` opens the Metro development server.

For a standalone build with the JavaScript bundled, run `npm run ios:release` or `npm run android:release`. Use `-- --device` to select a connected phone. Installing on an iPhone requires an Apple signing team configured in Xcode. Android's generated release build uses the development signing key for local installation. Configure a release keystore before distributing through Google Play.

The GitHub Actions **Saryu Mobile Android** workflow builds and publishes a standalone APK. Once the workflow succeeds, share the [direct Android download](https://github.com/sarthakkesherwani/saryu-ai/releases/download/android-latest/Saryu-AI-Android.apk). The link points to the most recently published build. Android may ask you to allow installation from your browser. The model needs its one-time download on the phone.

## Model and privacy

`src/model.ts` resolves one pinned public model revision and downloads its single Q4_K_M file. It verifies the expected SHA-256 before moving it into the app's private documents directory. Model weights and native binaries are not committed to this repository. Chats are stored only in the app's local AsyncStorage. Use the plus button to start a fresh conversation.

Saryu has no live web access. Its answers and code can be wrong. Check important school answers and review generated code before using it.
