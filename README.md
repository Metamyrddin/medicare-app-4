# Medicare Companion

Plain-language Medicare answers for adults 65+. Facts come from the sample files in this repo first. On the Windows demo, a question the sample files miss can be answered from the local Medicare files on this PC (see **Windows demo** below). If both miss, the app says so, looks the question up on the public web, and shows what it found labeled as from the web with its source. The app does not guess a price, a premium, a deductible, or a doctor.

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
3. The local Medicare files, only when the sample files miss: hybrid search over the CMS guides plus the CMS DuckDB rows, answered by `medicare-qwen1.5b-lora-v4`. Doctor names are looked up here and never on the public web. The file sentence stays, then one sentence labeled `From the local Medicare files, <CMS file>:`. Cards come from database rows only. A number or name is kept only when it is in the retrieved text. If the row is missing, the app keeps saying the files do not have it.
4. The public web, last, only when the sample files and the local files both miss. The file sentence stays, then `My Medicare files do not have that, so I looked it up on the public web.`, then one sentence labeled `From the web (<site>):` and a `Source: <site>, <url>` line. A price found on the web is attributed to that site. Eve says it is from the web and names the site; she never reads a URL. The xAI call uses the server-side `web_search` tool and must return a cited page; with no citation, `NO_RELIABLE_ANSWER`, an error, a timeout, or no key, the app says it could not find (or could not look up) a reliable answer and points to Medicare.gov or 1-800-MEDICARE. It never shows a source it did not get. One exception to "file answers are final": a medicine on the sample list with no sample price, asked about its price (for example `How much is Ozempic?`), keeps its full sample answer (tier and card) and then adds `My Medicare files do not have a price for that, so I looked it up on the public web.` plus the sourced web sentence. The sample facts stay authoritative; the web only adds the missing price. A tier question, or a medicine that has a sample price, never goes to the web. Never sent to the web: a crisis turn, a question about the user's own account (Medicare number, bill, claim, statement, login), and a doctor or person lookup.

If the local service or Ollama is down or slow, the app keeps the sample-file sentence and moves on. It never pretends a local answer happened. The selected voice speaks only `answer.spoken`. Gemini Live 1 is the default. Eve is still selectable in Settings. Chat is not spoken.

To try the web lookup locally without putting the key in the repo, pass it at launch: `flutter run -d windows --dart-define=XAI_API_KEY=...` (read it from a file outside the repo in a script; never print or commit it). `assets/secrets.json` is tracked and must keep its placeholder.

## Tests

```powershell
flutter test --concurrency=1
flutter analyze --no-fatal-infos
```

`test/engine_test.dart` and `test/golden_test.dart` lock the file answers. `test/agent_test.dart` checks the web gate: a file hit, a crisis, and a missing doctor name never call the web; a missing price is looked up and keeps the file sentence, the labeled web sentence, and its source. `test/local_answer_test.dart` checks the local Medicare files step with a fake local client: a file hit, a sample price or doctor card, and a crisis never call the local model; a local hit keeps the file sentence, adds the labeled local sentence, and never calls the web; a price miss with no local hit gets `looked it up`, a `From the web (<site>):` sentence and a `Source:` line, and Eve names the site without a URL; a web miss, error, timeout, or missing key gives the honest no-result line with no source; a private account question never calls the local model or the web, and a doctor or person lookup never calls the web; `parseWebNote` drops replies with no cited page or `NO_RELIABLE_ANSWER`; a sample-list drug with no sample price keeps its sample answer and adds a sourced web price, while a sample price, a tier question, and a crisis with a drug never call the web. `test/widget_test.dart` checks that `CompanionStore.ask` sends only that lane's earlier turns.

## What you can ask

Five tabs: **Chat**, **Voice**, **Saved**, **Profile**, **Settings**.

| Person | ZIP | City |
| --- | --- | --- |
| Margaret Chen | 98101 | Seattle |
| James Okonkwo | 80202 | Denver |
| Rosa Alvarez | 33101 | Miami |

These are sample people, not a login. Each one keeps their own chat, saved chats, conditions, and medicines. Conditions and medicines are chosen from the lists. Typed free text is not saved as a medicine.

Chat and Voice are separate conversations. A question on one tab does not appear on the other. The chat microphone only fills the box. It does not send, and Chat is not spoken aloud. Voice uses one round button. Tap to talk, pause when you finish, tap again while the voice is speaking to stop it without sending a new question. Saved stores both and labels each one Chat or Voice. Replay uses the voice selected in Settings. If that voice cannot speak, the words stay on the screen. This app never uses the phone's voice.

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

Gemini Live 1 speaks the sentence the app already chose, including saved replay. Eve does the same job if you switch to her in Settings. Without that voice's key, the sentence stays on the screen. The phone's voice is never used.

Do not commit a real key. Either:

```powershell
flutter run -d windows --dart-define=XAI_API_KEY=your_xai_key --dart-define=GEMINI_API_KEY=your_gemini_key
```

or put the keys in `assets/secrets.json` and do not commit that change. A value that starts with `PASTE_` is ignored. Settings shows whether a key is set. It never shows the key.
