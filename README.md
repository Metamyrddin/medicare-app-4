# Medicare Companion

Plain-language Medicare answers for adults 65+. Facts come from the sample files in this repo first. On the Windows demo, a question the sample files miss can be answered from the local Medicare files on this PC (see **Windows demo** below). The app does not guess a price, a premium, a deductible, or a doctor that is not in those files.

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

## Windows demo: local Medicare files (Ollama on this PC)

This version is a Windows app. Ollama and a small local service run on the same PC. Nothing here is the phone build. The GGUF model and `medicare.duckdb` stay on `D:\Medicare-CMS` and are never in git.

Start order, every time:

1. Start the local service (it listens on `127.0.0.1:8765` only, and checks that Ollama has the model):

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File D:\Medicare-CMS\_tools\start_local_service.ps1
   ```

   Leave that window open. Add `-Detached` to run it in the background instead. Stop it with `powershell -NoProfile -ExecutionPolicy Bypass -File D:\Medicare-CMS\_tools\stop_local_service.ps1`. Script execution is disabled on this PC, so always use `-ExecutionPolicy Bypass -File` as shown. Do not change the system execution policy.

2. Confirm the model is there:

   ```powershell
   ollama list
   ```

   It must show `medicare-qwen1.5b-lora-v4`. If it does not, the start script creates it from `D:\Medicare-CMS\07_models\qwen2.5-1.5b-medicare-lora-v4\qwen2.5-1.5b-medicare-v4-q8_0.gguf` (`D:\Medicare-CMS\_tools\create_v4_demo.ps1`). Runtime settings are in the Modelfile and in every call: `repeat_penalty 1.05`, `num_ctx 12288`, `temperature 0.1`.

3. Run the app:

   ```powershell
   flutter run -d windows
   ```

After a `git pull`, stop the app and start it again (a full restart, or `R` in the Flutter terminal). Hot reload does not pick up answer-path changes. If the service changed, stop and start the local service too.

How an answer is chosen, in this order:

1. Crisis first. A first-person emergency is "Call 911 now." Self-harm is the 988 line. A Medicare question in the same turn is answered after that line. A crisis turn never goes to the local model or the web.
2. The sample files. When they have the fact (`topic.kind` is not `none`), that answer is final. The model never rewrites a file answer, a sample price, a sample doctor card, or an FAQ.
3. The local Medicare files, only when the sample files miss: hybrid search over the CMS guides plus the CMS DuckDB rows, answered by `medicare-qwen1.5b-lora-v4`. Prices, premiums, deductibles, copays, and doctor names are looked up here and never on the public web. The file sentence stays, then one sentence labeled `From the local Medicare files, <CMS file>:`. Cards come from database rows only. A number or name is kept only when it is in the retrieved text. If the row is missing, the app keeps saying the files do not have it.
4. The public web, last, only for a non-crisis question that is not about money or a person, and only when the local files also miss and an xAI key is set. The file sentence stays, then one labeled web sentence.

If the local service or Ollama is down or slow, the app keeps the sample-file sentence and moves on. It never pretends a local answer happened. Eve speaks only `answer.spoken`. Chat is not spoken.

## Tests

```powershell
flutter test --concurrency=1
flutter analyze --no-fatal-infos
```

`test/engine_test.dart` and `test/golden_test.dart` lock the file answers. `test/agent_test.dart` checks the web gate: a file hit, a crisis, a missing price, and a missing doctor name never call the web. A question the files do not cover keeps the file sentence and may add one labeled web sentence when an API key is set. `test/local_answer_test.dart` checks the local Medicare files step with a fake local client: a file hit, a sample price or doctor card, and a crisis never call the local model; a local hit keeps the file sentence, adds the labeled local sentence, and never calls the web; a price miss never goes to the web; a non-money miss with no local hit still gets the labeled web note. `test/widget_test.dart` checks that `CompanionStore.ask` sends only that lane's earlier turns.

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
