class VoiceOfGodService {
  static const String _basePath = 'assets/voices/GOD_DIALOGUES/opeing-dialogue';

  static Map<String, dynamic> getNarration(int mafiaCount, bool hasDetective) {
    if (mafiaCount == 1 && !hasDetective) {
      return {
        'text':
            "This city appears calm. One mafia hides among you, choosing someone to eliminate in the dark. One healer can save a life each night. The rest must rely on discussion and instinct.",
        'audio': '$_basePath/one-mafia-one-healer.wav',
      };
    } else if (mafiaCount == 2 && !hasDetective) {
      return {
        'text':
            "The city is in danger. Two mafia are among you, working together to eliminate a citizen each night. One healer has the power to protect a life. Everyone else must observe, speak, and survive.",
        'audio': '$_basePath/two-mafia-one-healer.wav',
      };
    } else if (mafiaCount == 1 && hasDetective) {
      return {
        'text':
            "One mafia hides in the crowd, planning a silent kill each night. One detective can uncover the truth, and one healer can prevent death. The remaining citizens must decide who to trust.",
        'audio': '$_basePath/one-mafia-one-healer-one-detective.wav',
      };
    } else if (mafiaCount == 2 && hasDetective) {
      return {
        'text':
            "Two mafia operate in secrecy, choosing a victim together each night. One detective investigates in search of the mafia, and one healer may save the chosen life. The city’s fate rests in your choices.",
        'audio': '$_basePath/two-mafias-one-detective-one-healer.wav',
      };
    }

    // Fallback or default
    return {'text': "The game begins.", 'audio': ''};
  }
}
