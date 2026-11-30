# Medicare Companion

Plain-language Medicare answers for adults 65+. Facts come only from the sample files in this repo. The app does not guess a price, a premium, a deductible, or a doctor who is not in those files.

## Run it

```powershell
git clone https://github.com/Metamyrddin/medicare-app-4.git
cd medicare-app-4
flutter pub get
flutter create .
flutter run
```

After a later update:

```powershell
git pull
flutter pub get
flutter create .
flutter run
```

Then press `R` in the Flutter terminal. A hot reload is not enough when the answer files change. `flutter create .` is required because `android/` and `ios/` are not in git. They are created on your machine.

To run on a phone instead of Windows desktop, plug it in and pick it when Flutter asks, or:

```powershell
flutter run -d android
```

## Tests

```powershell
flutter test --concurrency=1
flutter analyze --no-fatal-infos
```

`test/engine_test.dart` and `test/golden_test.dart` lock the file answers. `test/agent_test.dart` checks the web gate: a file hit, a crisis, a missing price, and a missing doctor name never call the web. A question the files do not cover keeps the file sentence and may add one labeled web sentence when an API key is set.

## What you can ask

Five tabs: **Chat**, **Voice**, **Saved**, **Profile**, **Settings**.

| Person | ZIP | City |
| --- | --- | --- |
| Margaret Chen | 98101 | Seattle |
| James Okonkwo | 80202 | Denver |
| Rosa Alvarez | 33101 | Miami |

These are sample people, not a login. Each one keeps their own chat, saved chats, conditions, and medicines. Conditions and medicines are chosen from the lists. Typed free text is not saved as a medicine.

Chat and Voice are separate conversations. A question on one tab does not appear on the other. The chat microphone only fills the box. It does not send, and Chat is not spoken aloud. Voice uses one round button. Tap to talk, pause when you finish, tap again while Eve is speaking to stop her without sending a new question. Saved stores both and labels each one Chat or Voice. Replay uses Eve only. If Eve cannot speak, the words stay on the screen. This app never uses the phone's voice.

## Where answers come from

| File | What it is |
| --- | --- |
| `assets/data/faq.json` | Medicare answers in plain language |
| `assets/data/formulary_sample.json` | Sample drug names and tiers |
| `assets/data/prices.json` | Sample file prices, not a pharmacy quote |
| `assets/data/plans.json` | One sample Part D plan. Premium and deductible are empty on purpose |
| `assets/data/providers.json` | Clinicians used when SQLite cannot open |
| `assets/data/medicare.db` | Clinician list Android opens first, including radiologists |
| `assets/data/patients.json` | The three sample people |

If a file does not have the fact, the app says so.

## API key

Eve speaks the sentence the app already chose, including saved replay. Without a key, that sentence stays on the screen. The phone's voice is never used.

Do not commit a real key. Either:

```powershell
flutter run --dart-define=XAI_API_KEY=your_key_here
```

or put the key in `assets/secrets.json` and do not commit that change. A value that starts with `PASTE_` is ignored. Settings shows whether a key is set. It never shows the key.
