# Medicare Companion — rules for every change

Android-first Flutter demo. Plain-language Medicare answers for adults 65+. Chat and Voice ask the same way. Read this file before editing. The code wins over `docs/` when they disagree. Do not update `docs/` unless the user asks.

## What must stay true

The sample files answer first. A price, tier, premium, deductible, copay, clinician, clinic, or address that is not in those files is never invented. Say the file does not have it. A missing price may then be looked up on the web (below) and is attributed to its web source; a clinician, clinic, or person is never looked up on the web.

Windows demo only: when the sample files have no fact (`topic.kind` is `none`, no crisis), `answerWithLookup` asks the local Medicare files service on `127.0.0.1:8765` (`lib/services/local_service.dart`) before the web gate. It runs on the same PC as Ollama (`medicare-qwen1.5b-lora-v4`, `repeat_penalty 1.05`, `num_ctx 12288`). Prices, premiums, deductibles, copays, and doctor names may be answered there, from retrieved CMS rows only. Doctor names never go to the web. The file sentence stays, then one sentence labeled `From the local Medicare files`. Cards come from the service's rows, never from model prose. A leading `Yes.` is dropped, and `speakableLocal` keeps phone numbers, street addresses, and links out of `answer.spoken` (they stay in the text and cards; Eve says they are on screen). If the service is down or slow, keep the file sentence and move on. Do not call it for a file hit or a crisis. Do not loosen `shouldLookUp` beyond the web rule below.

If the sample files and the local files both miss, the app keeps the file sentence, says `My Medicare files do not have that, so I looked it up on the public web.`, and adds one web sentence labeled `From the web (<site>):` plus a `Source: <site>, <url>` line (`lib/services/web_lookup.dart`, xAI Responses API with the `web_search` tool). A web number is attributed to its site. Eve names the site and never reads a URL. A reply with no cited page, or `NO_RELIABLE_ANSWER`, an error, a timeout, or no key, gives the honest no-result line pointing to Medicare.gov or 1-800-MEDICARE, with no source. Never claim a lookup that did not happen. Never sent to the web: a crisis turn, the user's own account (Medicare number, bill, claim, statement, login; declined with `privateAccountLine`, and not sent to the local model either), and a doctor or person lookup. The web sentence must not replace the file sentence or add a card. One exception to file answers being final: a sample-list medicine with no sample price, asked about price (`samplePriceMissing`), keeps its sample answer and adds `priceLookedUpLine` plus the sourced web price; a tier question or a drug with a sample price is not looked up. For local web testing pass the key with `--dart-define=XAI_API_KEY`; never write it into the tracked `assets/secrets.json`.

The model decides what the person means. It may call the tools in `FactTools`. It must not invent the fact, and it must not replace a locked file answer with its own essay.

Any wording of a topic the files actually cover uses that file answer. Do not gate this on phrases such as “what is”, “do not say what”, or “do not give a simple”. Extra words that are not in the files (`explain`, `mean`, `plain English`) do not change the answer.

A shared word must not steal a different question. “Medicare” alone does not answer “Do I qualify for Medicare?”. “How do I enroll in Medicare Part B?” is not the Part B definition, because that definition does not say how to enroll. “Does Medicare cover stroke rehab?” is not the general “what is Medicare” line.

If the files do not cover the question, do not force a nearby FAQ. There is no TRICARE definition in `faq.json`. Do not add one.

An FAQ line that says “I do not have a Part B premium” is the file’s answer. `isRefusal` looks for “do not have”. Do not use that check to throw the FAQ away.

`search_documents` must not replace an FAQ the question actually covers. A weak page must not become the whole answer. A locked drug, plan, or clinician result must not be rewritten by a later model sentence.

Do not put `_onTopic` back into `_plainAnswer`. That dropped sentences the page test expects.

## Clinicians

The person’s specialty wins over the tool argument. Radiologist, surgeon, dentist, and pathologist are real specialties. Do not drop one or substitute another.

Show up to 12 cards. The spoken line names only the first person, plus how many and the ZIP or place. Another city is ranked by specialty and the profile’s conditions, not by ZIP distance. Distance is only inside the profile’s own metro.

A name the tool did not return is not shown. “Adam Alessio” is not in the file. Cards come from the tool result. A spoken list with no cards is a bug.

The JSON sample has no radiologists. `assets/data/medicare.db` does, for seattle, denver, miami, dallas, and phoenix. Windows desktop usually cannot open SQLite, so it keeps the JSON. Do not remove the database path to “fix” desktop. Android is the real clinician list.

A named place that is not one of the five sample cities (for example `Boise, ID`, `Austin, TX`, `Idaho`, or an unknown ZIP) gets an honest miss: no cards, never a doctor from a different city, a pointer to Care Compare on Medicare.gov or 1-800-MEDICARE. It is `topic.kind` `none` with `topic.specialty` set, so the Windows demo may ask the local Medicare files, and it never goes to the web. A state that holds a sample city (Washington, Colorado, Florida, Texas, Arizona) uses that city. `near me` or no place uses the profile city.

While `clinicianSearchPending` is true, a clinician question says search is still loading and does not call the model.

## Voice

`grok-4.7` writes the answer. The voice only speaks the sentence the app already chose. The default voice is Gemini Live 1 (`gemini-live-1`, preset voice Zephyr). It is a reader, not another answer model: the setup tells it to read the words and add nothing. Eve (`grok-voice-latest`, xAI TTS, voice id `eve`) stays in the app and can be selected in Settings without a restart. Neither voice has tools. The heard line is kept verbatim. No voice feature uses the phone voice, including saved replay. If the selected voice cannot speak, the words stay on the screen. Do not call `SavedSpeech`, `flutter_tts`, or the device speech engine. Gemini Live needs `GEMINI_API_KEY`. Eve still needs `XAI_API_KEY`. A missing key does not switch voices by itself.

Chat and Voice are separate threads. A question on one tab does not appear on the other. Saved stores both and labels each one Chat or Voice. Replay uses the voice selected in Settings.

One round button. A tap while the selected voice is speaking stops it and does not send. A transcript while it is speaking, if it is not an echo of its sentence, interrupts and asks that new question. A tap while an answer is still being written does nothing, so that answer is not thrown away. A pause that splits one question is joined into one question.

`AppLifecycleState.inactive` is a screenshot. It must not stop the mic or the speech. `hidden`, `paused`, and `detached` stop the mic and the socket. An answer still being written is still shown. It is not spoken, because the socket is already closed. Do not bump the voice model serial inside `pauseForBackground`.

Saved replay uses the selected voice only. It never uses the phone voice or `packages/saved_speech`. If that voice cannot speak, the words stay on the screen.

## Crisis

A coverage question is not an emergency, even if it names stroke or an overdose. A first-person symptom happening now is “Call 911 now.” Self-harm wording includes 988. If they also asked a Medicare question, put the crisis line in front of the normal answer. Do not reopen this unless the user asks.

## Profiles

Margaret Chen 98101 Seattle, James Okonkwo 80202 Denver, Rosa Alvarez 33101 Miami. Not a login. Each profile has its own Chat thread, Voice thread, saved chats, conditions, and medicines. Conditions and drugs are chosen from the lists. Free text is not saved. An answer stays on the profile that asked, even if the open profile changes. Chat and Voice share one request id so one answer cannot replace the other. They do not share a transcript.

The chat microphone only fills the text box. It does not send.

## Do not

- Do not migrate `package:flutter/material.dart` to `package:material_ui`. The analyzer info is expected.
- Do not commit `android/` or `pubspec.lock`. `android/` is created locally with `flutter create .`.
- Do not commit secrets. The keys are `--dart-define=XAI_API_KEY`, `--dart-define=GEMINI_API_KEY`, or `assets/secrets.json`. A `PASTE_` placeholder is not a key. Never print a key.
- Do not route live answers back through `DeterministicComposer`. `keepHeardLine` stays identity.
- Do not add a phrase list, a one-off proper name, or a fake FAQ row to paper over one screenshot.

## Build, test, commit

After a pull, a full restart (`R`) is required. Hot reload will not pick up answer-path changes.

If their local `android/` fails the Flutter Gradle floor, bump it on that machine only: Android Gradle Plugin `9.3.1`, Kotlin `2.4.20`, Gradle wrapper `9.5.0`. Leave the plugin packages on their current classpath. Do not commit `android/`.

`flutter analyze --no-fatal-infos` may report infos. Infos are fine. A new warning from your change is not.

`flutter test` must pass. The runner sometimes fails to load with `WebSocketException: Invalid WebSocket upgrade request`. Re-run that file alone. Prefer `flutter test --concurrency=1`.

One user-visible test per behavior change. Do not weaken a test to match a wrong answer.

Commit as Metamyrddin and push. No force push.

```
GIT_AUTHOR_NAME=Metamyrddin
GIT_AUTHOR_EMAIL=1900677+Metamyrddin@users.noreply.github.com
GIT_COMMITTER_NAME=Metamyrddin
GIT_COMMITTER_EMAIL=1900677+Metamyrddin@users.noreply.github.com
git push origin HEAD
```
