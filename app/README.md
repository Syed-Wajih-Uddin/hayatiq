# HayatIQ Mobile App (Flutter)

The Android app for HayatIQ. One app serves four roles, and each role sees its own dashboard after login:

| Role | Main screens |
|---|---|
| Patient | AI screening, lab report reader, health assistant, risk check, doctors and appointments, medicines, emergency SOS, blood requests, health record |
| Doctor | Appointment requests, availability, patient record, chat, video visits, prescriptions |
| Blood bank | Blood stock for eight groups, incoming requests |
| Admin | Approvals, users, hospitals, ambulances, blood banks, overview |

## Requirements

- Flutter 3.44 or newer (built with Flutter 3.47)
- Android Studio with the Android SDK
- An Android phone, with Developer options and USB or wireless debugging on
- The HayatIQ backend running (see `../backend`)

## Set the server address

The app talks only to the Node.js backend. Open `lib/core/config.dart` and set `baseUrl` to the address the backend prints when it starts ("Use on your phone"):

```dart
static const String baseUrl = 'http://YOUR-LAPTOP-IP:5000/api';
```

- The phone and the laptop must be on the same Wi-Fi network.
- The laptop's IP can change when you switch networks, so check it each time.
- For a phone connected by cable, you can instead run `adb reverse tcp:5000 tcp:5000` and use `http://127.0.0.1:5000/api`.

To check the connection, open the same address with `/health` at the end in Chrome on the phone. It should show `"status":"ok"`.

## Run

```
flutter pub get
flutter run
```

Build an installable APK:
```
flutter build apk --debug
```
The file is created at `build/app/outputs/flutter-apk/app-debug.apk`.

## Tests

```
flutter test
```
49 tests cover alarm planning, helper functions, JSON parsing, widgets and narrow-screen layouts.

## Firebase (push notifications)

The app uses Firebase Cloud Messaging for call alerts, chat messages and blood requests. `google-services.json` and `lib/firebase_options.dart` hold the public client settings of the HayatIQ Firebase project.

To use your own Firebase project instead, run `flutterfire configure` in this folder. The app runs without push notifications if Firebase is not set up; medicine alarms work offline either way.

## Project structure

```
lib/
  core/        Server address, API client, theme, storage, alarm planning
  screens/
    auth/      Login, register, email code, password reset
    patient/   Patient dashboard and features
    doctor/    Doctor dashboard and visits
    bloodbank/ Blood bank stock and requests
    admin/     Admin panel
    shared/    Chat and notifications
  services/    Push notifications, alarms, reminder sync, video calls
  state/       Login session
  widgets/     Shared UI components
test/          Unit and widget tests
```

## Main packages

provider, dio, firebase_core, firebase_messaging, flutter_local_notifications, timezone, geolocator, flutter_secure_storage, image_picker, file_selector, url_launcher, speech_to_text, flutter_tts.

Video visits open in Jitsi Meet.
