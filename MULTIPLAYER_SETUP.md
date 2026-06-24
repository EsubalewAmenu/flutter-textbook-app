# Multiplayer Quiz Setup

The multiplayer implementation targets Firebase project `textbooks-12d4c`,
Firestore location `eur3`, and Functions region `europe-west1`. Solo quizzes do
not require Firebase.

## 1. Add the Firebase CLI account

Keep the existing DriveERP account and add the account that owns the textbook
project:

```sh
firebase login:add
firebase login:list
firebase login:use YOUR_TEXTBOOK_ACCOUNT_EMAIL
firebase projects:list
```

## 2. Register application targets

Create only the targets that are not already listed by `firebase apps:list`:

```sh
firebase apps:create android "1-12 Textbooks Android" \
  --package-name com.herma.apps.textbooks \
  --project textbooks-12d4c

firebase apps:create ios "1-12 Textbooks iOS" \
  --bundle-id com.herma.apps.textbooks \
  --project textbooks-12d4c
```

Enable Google under Firebase Console > Authentication > Sign-in method. Add
the debug, release, and Play App Signing SHA-1/SHA-256 fingerprints to the
Android app.

The local debug package/SHA pair is already registered in the older Google
Cloud project used by the original sign-in feature, so debug builds retain that
project's Web OAuth client. Release builds use the `textbooks-12d4c` OAuth
client. To consolidate later, delete the old Android OAuth credential and then
add the debug SHA-1 to this Firebase Android app.

Production Firebase API keys and app IDs are configured in
`lib/src/common/firebase/app_firebase.dart`. A local file based on
`tool/firebase_defines.example.json` can override them for a staging project.

Normal production builds need no Firebase flags. To use overrides:

```sh
flutter run --dart-define-from-file=tool/firebase_defines.json
flutter build appbundle --dart-define-from-file=tool/firebase_defines.json
```

The Web API key and Firebase app IDs are identifiers rather than server
secrets. The file is kept local so development and production projects can be
switched without source edits.

## 3. Deploy backend resources

Create an import secret and deploy Functions, rules, and indexes:

```sh
firebase functions:secrets:set QUIZ_SYNC_KEY --project textbooks-12d4c
firebase deploy --only functions,firestore --project textbooks-12d4c
```

The deployed Sheet sync endpoint is:

```text
https://europe-west1-textbooks-12d4c.cloudfunctions.net/syncQuizBank
```

## 4. Sync each Google Quiz sheet

Open Extensions > Apps Script from the spreadsheet, add the contents of
`tool/google_apps_script/quiz_sync.gs`, and create these Script properties:

```text
QUIZ_SYNC_URL=https://europe-west1-textbooks-12d4c.cloudfunctions.net/syncQuizBank
QUIZ_SYNC_KEY=<the same value stored in Firebase Secret Manager>
```

Run `syncQuizBank` after editing questions. The first run asks the spreadsheet
owner to authorize Apps Script. A time-based or edit trigger can be added after
the manual sync has been verified.

To resync every public quiz currently referenced by the production catalog,
administrators can also run:

```sh
node tool/sync_quiz_banks.mjs --catalog /path/to/local_catalog.json
```

The sync copies questions into an admin-only Firestore quiz bank. Multiplayer
clients can read active room questions but cannot read answer keys or
submissions.

## 5. Enable App Check

Register the Android app with Play Integrity in Firebase App Check. Debug runs
print an App Check debug token; register that token in Firebase Console before
calling deployed Functions from a debug build. Release builds use Play
Integrity automatically.

## Local emulators

Create `functions/.secret.local` containing a development sync key, then run:

```sh
firebase emulators:start --project demo-textbooks
flutter run \
  --dart-define-from-file=tool/firebase_defines.json \
  --dart-define=USE_FIREBASE_EMULATORS=true
```
