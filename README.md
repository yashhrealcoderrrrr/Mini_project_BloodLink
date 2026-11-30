# BloodLink: Real-Time Nearby Blood Donor Finder

Flutter app (Android, iOS, web) with Firebase Authentication (phone OTP), Cloud Firestore,
Firebase Cloud Messaging and an optional Cloud Function for push alerts.

Requests reach only donors who are blood group compatible, within range of the hospital and
eligible (available, 90+ days since last donation). The search radius widens 5 km → 10 km → 20 km
when nobody accepts. Donor and requester phone numbers are shared only after a donor accepts.

The app runs in **offline demo mode** until Firebase is connected, so `flutter run` works on day one.

---

## 1. First run (no Firebase needed)

From this folder:

```bash
flutter create . --platforms=android,ios,web --project-name bloodlink --org com.bloodlink
flutter pub get
dart run tool/setup.dart
flutter run
```

- `flutter create .` only adds the missing `android/`, `ios/` and `web/` folders. Your `lib/` is kept.
- `tool/setup.dart` sets Android minSdk 24 (needed by Firebase), adds location, internet,
  notification and phone-call permissions, sets iOS 15 and removes the default counter test.
  Safe to run again.
- On a laptop, `flutter run -d chrome` runs it in the browser.

In demo mode, sign in with any 10 digit number. The OTP appears as a fake SMS banner.
90 sample donors around Hyderabad answer requests automatically.

## 2. Connect your Firebase project

1. Firebase Console:
   - **Authentication → Sign-in method → Phone → Enable.**
   - Under **Phone numbers for testing** add numbers + codes, e.g. `+91 98765 43210` / `123456` and
     `+91 98765 11111` / `123456`. Real SMS needs the Blaze plan; test numbers are free.
   - **Firestore Database → Create database** (production mode, region `asia-south1`).
   - **Firestore → Rules**: paste the contents of `firestore.rules` and click **Publish**.
2. Terminal, in this folder:
   ```bash
   npm install -g firebase-tools        # once
   firebase login                        # once
   dart pub global activate flutterfire_cli   # once
   flutterfire configure                 # pick your project, platforms android, ios, web
   flutter run
   ```
   `flutterfire configure` replaces `lib/firebase_options.dart` and adds `google-services.json`.
   On start the app detects it and switches from demo mode to Firebase. Profile shows
   "Using Firebase".
3. **Android phone sign-in** also needs your debug key fingerprints:
   ```bash
   cd android && ./gradlew signingReport     # Windows: gradlew signingReport
   ```
   Copy the SHA-1 and SHA-256 of the `debug` variant into
   **Project settings → Your apps → Android app → Add fingerprint**, then run `flutterfire configure` again.
4. Fill the database: sign in, open **Profile → Add 60 sample donors near me**.

## 3. Demo for the review

1. Phone A signs in with test number 1, registers as a donor (O−, Punjagutta).
2. Phone B (or Chrome) signs in with test number 2, taps the red **+** and requests blood at NIMS.
3. The Status tab shows the radar: 5 km → 10 km → 20 km. Sample donors decline at 5 km and one accepts
   after the radius widens (Profile → Demo controls changes this).
4. Phone A gets the alert under **Requests**, taps **Accept**, and both sides now see each other's number.
5. Phone B taps **Mark donation as completed**. Phone A becomes ineligible for 90 days.

Keep the requester's app open during the search: without the paid Cloud Functions plan, the
matching engine (`lib/engine/runner.dart`) runs on the requester's device.

## 4. Optional: real push notifications (Blaze plan)

`functions/index.js` sends an FCM push to each matched donor when a response is created.

```bash
firebase init functions   # choose existing project, JavaScript, keep functions/index.js, do not overwrite
cd functions && npm install && cd ..
firebase deploy --only functions
```

The app saves each user's FCM token automatically after sign-in.

## Project structure

```
lib/
  main.dart               starts Firebase, falls back to the offline demo backend
  app.dart, theme.dart    MaterialApp, colours, fonts
  models/models.dart      Profile, BloodRequest, DonorResponse, Contact, Hospital
  data/backend.dart       the interface the app talks to
  data/firebase_backend.dart   Firebase Auth + Firestore + FCM
  data/local_backend.dart      offline demo store (shared_preferences)
  engine/rules.dart       blood compatibility, distance, 90 day eligibility
  engine/geohash.dart     geohash encoding and nearby query prefixes
  engine/runner.dart      matching engine: notify, wait, widen 5/10/20 km, match
  engine/actions.dart     accept/decline, complete, cancel
  state/app_state.dart    signed-in user, profile, alerts, requests
  screens/                Login, Setup, Home, Become a Donor, Request Blood,
                          Incoming Requests, Request Status, Profile
  widgets/                radar, badges, pills, chips, banners
firestore.rules           security rules (paste into the console)
functions/                optional push notification Cloud Function
test/                     unit tests: flutter test
```

## Firestore collections

| Collection | Fields |
|---|---|
| `users/{uid}` | isDonor, group, area, lat, lng, geohash, available, lastDonation, donations, fcmToken |
| `users/{uid}/private/profile` | name, phone (owner only) |
| `requests/{id}` | requesterId, patient, group, units, hospital, urgency, note, status, stage, log |
| `requests/{id}/private/requester` | name, phone (shown to a donor only after accepting) |
| `requests/{id}/contacts/{donorId}` | name, phone (shown to the requester only after the donor accepts) |
| `responses/{requestId}_{donorId}` | donorId, requesterId, status, dist, stage, times |

## Troubleshooting

- **"Phone SMS needs the Blaze plan"**: use a test phone number from step 2.
- **Android sign-in fails with app-not-authorized**: add the SHA fingerprints (step 2.3).
- **Permission denied in Firestore**: the rules were not published (step 2.1).
- **Force demo mode with Firebase connected**: `flutter run --dart-define=USE_LOCAL=true`.
