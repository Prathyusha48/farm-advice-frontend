# Farm Advice Service

**Developer** Prathyusha Buddha · [FastAPI backend](https://github.com/Prathyusha48/farm-advice-backend)

Cotton farmers can lose valuable time waiting for connectivity or an expert. The Android app saves a question and optional photo immediately. The Flutter Web dashboard lets experts review urgent cases first and see what the farmer has already received. Five minutes from server receipt to safe first advice is a target awaiting live evaluation.

## How the application works

- Farmers choose English, Telugu or Hindi, ask a question, view history and read cached replies. Switching language preserves the original submission.
- Flutter and Dart screens in `lib/features` use Riverpod state in `lib/app`. The repositories in `lib/data` manage SQLite migrations, photo storage and Dio HTTP calls.
- A UUID identifies each local submission. The queue retries interrupted uploads with the same UUID. Android WorkManager schedules connected work. Foreground sync retrieves status, references, AI advice and separate expert replies.
- Experts sign in with the development key, filter the queue, inspect photos and safety decisions, revise priority, save drafts, respond and resolve. The dashboard uses the API for real data by default.

## Get started

Use Flutter 3.50.4 with Dart 3.14.4, JDK 21 and Android SDK 36. Check your environment with `flutter doctor`. Start the linked backend on port 8765 first.

```sh
git clone https://github.com/Prathyusha48/farm-advice-frontend.git
cd farm-advice-frontend
flutter pub get
flutter gen-l10n
flutter devices
```

### Android

Start an Android emulator. Replace DEVICE_ID with its ID. The default emulator URL is http://10.0.2.2:8765.

```sh
flutter run -d DEVICE_ID
flutter build apk --debug
```

The APK is written to `build/app/outputs/flutter-apk/app-debug.apk`. For a physical phone on a trusted development LAN bind the API to the laptop's LAN interface and substitute the actual address in `flutter run -d DEVICE_ID --dart-define=FARM_API=http://192.168.1.20:8765`. Only debug builds should use HTTP. Configure HTTPS for deployment.

### Expert dashboard

```sh
flutter run -d chrome --web-hostname=localhost --web-port=8731 --dart-define=FARM_API=http://127.0.0.1:8765
```

Open [the expert route](http://localhost:8731/#/expert). Include http://localhost:8731 in backend WEB_ORIGINS. Obtain the expert key from the server operator. Never put it in the web build. For same-origin hosting run `flutter build web` and serve the resulting build/web directory alongside the API at the backend repository's build/web path. Restart the backend.

The URL is read in `lib/app/config.dart`. Web defaults to the serving origin. You can copy config.example.json to config.json and pass `--dart-define-from-file=config.json` instead of an inline URL. Build definitions are public.

## Verification and limits

Run `flutter analyze lib test integration` and `flutter test`. The optional `flutter test integration/server_test.dart` writes a synthetic case on a running local backend and expects its development key in ignored .tools/expert-key.txt. Use a dedicated test instance.

Android controls background execution. A force-stop can defer work until relaunch. Clearing app data loses the per-install device identity. The existing project includes Android and Web only. No iOS target or production signing configuration is provided. Demo data is opt-in via USE_MOCK. Live model performance and agricultural accuracy remain unverified.

## Advice lifecycle

On the Question Details screen, AI first advice and expert responses have separate timestamps and local SQLite rows. A received expert response takes precedence if the guidance differs. When AI advice is withheld, the app explains expert review in the selected language. The expert dashboard shows the original report, an extractive AI context marked for verification, missing facts, referenced sections, safety, grounding and delivery. Photos are for human inspection. Only the expert API returns context. A received first answer leaves the case open.

The 11 Flutter tests passed locally. The Android emulator retained a pending question across a cold restart in airplane mode. Reconnection triggered sync, and a reply submitted in the web dashboard reached the phone. Draft agricultural answers were evaluated only in the isolated backend harness.
