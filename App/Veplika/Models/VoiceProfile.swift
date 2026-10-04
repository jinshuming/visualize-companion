import AVFoundation

/// The companion's reply voice, predicted from who she is and what the user told us (no audition step).
/// Placeholder for the real emotional TTS (PRODUCT.md R6): today it picks the best matching system voice and tunes
/// speed and pitch. Inputs are saved by onboarding; the voice is recomputed at speak time from the *current*
/// companion, so switching to a male companion switches the voice too.
struct VoiceProfile: Equatable {
    var wantsFemale: Bool
    var rate: Float
    var pitch: Float

    static func predict(companionGender: Companion.Gender, temperament: String?, energy: String?, purposes: [String]) -> VoiceProfile {
        var rate = AVSpeechUtteranceDefaultSpeechRate
        var pitch: Float = companionGender == .female ? 1.12 : 0.92
        if energy == "calm" { rate -= 0.06 } else if energy == "lively" { rate += 0.04 }
        if temperament == "soft" { rate -= 0.02; pitch += 0.04 } else if temperament == "bold" { rate += 0.02; pitch -= 0.04 }
        if purposes.contains("talk") { rate -= 0.02 }
        return VoiceProfile(wantsFemale: companionGender == .female, rate: min(0.56, max(0.40, rate)), pitch: min(1.3, max(0.8, pitch)))
    }

    /// From saved onboarding answers and the companion currently selected; nil if onboarding v2 never ran.
    static func current() -> VoiceProfile? {
        let d = UserDefaults.standard
        guard d.object(forKey: "pref.temperament") != nil || d.object(forKey: "pref.energy") != nil else { return nil }
        let companion = Companion.find(d.string(forKey: "companion") ?? "")
        return predict(companionGender: companion.gender, temperament: d.string(forKey: "pref.temperament"),
                       energy: d.string(forKey: "pref.energy"), purposes: d.stringArray(forKey: "pref.purposes") ?? [])
    }

    /// Highest-quality installed voice for the language, preferring the matching gender.
    func voice(for language: String) -> AVSpeechSynthesisVoice? {
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == language }
        let wanted: AVSpeechSynthesisVoiceGender = wantsFemale ? .female : .male
        let pool = all.filter { $0.gender == wanted }
        return (pool.isEmpty ? all : pool).max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: language)
    }

    /// One line for the reveal screen.
    var summary: Bilingual {
        let slow = rate < AVSpeechUtteranceDefaultSpeechRate - 0.03, quick = rate > AVSpeechUtteranceDefaultSpeechRate + 0.02
        switch (slow, quick) {
        case (true, _): return Bilingual("A soft, unhurried voice", "轻柔舒缓的声音")
        case (_, true): return Bilingual("A bright, quick voice", "明亮轻快的声音")
        default: return Bilingual("A warm, easy voice", "温暖自然的声音")
        }
    }
}
