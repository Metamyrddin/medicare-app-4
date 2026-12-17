/// Kept so the project layout stays stable. The app must not call this.
/// Live voice and saved replay use the selected voice (Gemini Live 1 or Eve). The phone voice is never used.
class SavedSpeech {
  SavedSpeech._();

  static Future<void> speak(String text, {double rate = 1}) async {
    if (text.isEmpty && rate.isNaN) return;
  }

  static Future<void> stop() async {}
}
