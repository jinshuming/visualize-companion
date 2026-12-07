import SwiftUI
import Observation

struct OnboardingOption: Identifiable {
    let id: String
    let symbol: String
    let title: Bilingual
    var subtitle: Bilingual? = nil
}

struct OnboardingQuestion: Identifiable {
    let id: String
    let title: Bilingual
    let subtitle: Bilingual
    let options: [OnboardingOption]
}

enum OnboardingStep: Int, CaseIterable {
    case welcome, you, partner, personality, style, together, music, photo, visual, generating, reveal

    /// Steps that show a progress bar (everything between welcome and generating).
    var isQuestion: Bool { (1...8).contains(rawValue) }
    static let progressSteps = 8
}

/// The short flow (v2): about you → what you want → look (swipe) → vibe → photo → generate → meet. Five questions.
enum OnboardingV2Step: Int, CaseIterable {
    case welcome, about, purpose, taste, vibe, photo, generating, reveal
    /// Steps that show a progress bar (about … photo).
    var isQuestion: Bool { (1...5).contains(rawValue) }
    static let progressSteps = 5
}

enum OnboardingVersion: String {
    case v1, v2
    /// Which onboarding runs. Default v2; launch with `-onboardingV1` (or set `onboardingVersion` = v1) for the old flow.
    static var current: OnboardingVersion {
        if ProcessInfo.processInfo.arguments.contains("-onboardingV1") { return .v1 }
        return OnboardingVersion(rawValue: UserDefaults.standard.string(forKey: "onboardingVersion") ?? "") ?? .v2
    }
}

/// A music genre tile on the playlist step. `tint` is a `DS.Pastel` primitive, so it is already audited.
struct MusicGenre: Identifiable {
    let id: String
    let symbol: String
    let title: Bilingual
    /// A playful one-liner shown when this genre is picked.
    let quip: Bilingual
    let tint: Color
}

/// New-user flow: a few questions + a reference photo, then a (currently mocked) generated companion.
/// Real generation is specified in PRODUCT.md; this class owns the UI state and the stand-in matcher.
@MainActor
@Observable
final class OnboardingStore {
    var completed: Bool { didSet { UserDefaults.standard.set(completed, forKey: "onboarded") } }
    var step: OnboardingStep = .welcome
    var answers: [String: String] = [:]
    /// Multi-select answer for the music step.
    var music: Set<String> = []
    /// The genre picked most recently (drives the playful reaction line).
    private(set) var lastMusic: String?
    var photo: UIImage?
    var progress = 0.0
    var stageText = ""
    private(set) var candidates: [Companion] = []
    private(set) var pick = 0
    var draftName = ""

    // v2 state
    var v2Step: OnboardingV2Step = .welcome
    var userName = ""
    var userGender: String?          // female | male | nonbinary | undisclosed
    var purposes: [String] = []      // up to two, oldest dropped first
    var liked: [String] = []         // companion ids swiped right
    var passed: [String] = []        // companion ids swiped left
    var temperament: String?         // soft | bold
    var energy: String?              // calm | lively
    private(set) var deck: [Companion] = []

    var result: Companion? { candidates.indices.contains(pick) ? candidates[pick] : nil }

    init() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-resetOnboarding") { UserDefaults.standard.removeObject(forKey: "onboarded") }
        let skip = ["-skipOnboarding", "-seedDemo", "-thumbCapture", "-perfProbe"].contains { args.contains($0) }
        completed = skip || UserDefaults.standard.bool(forKey: "onboarded")
    }

    // MARK: Questions

    static let questions: [OnboardingStep: OnboardingQuestion] = [
        .you: OnboardingQuestion(
            id: "you", title: Bilingual("I am a…", "我是…"),
            subtitle: Bilingual("This helps us tailor your companion.", "这会帮助我们为你定制伴侣。"),
            options: [
                .init(id: "female", symbol: "person.fill", title: Bilingual("Woman", "女性")),
                .init(id: "male", symbol: "person.fill", title: Bilingual("Man", "男性")),
                .init(id: "nonbinary", symbol: "person.2.fill", title: Bilingual("Non-binary", "非二元")),
                .init(id: "undisclosed", symbol: "questionmark", title: Bilingual("Prefer not to say", "不想透露")),
            ]),
        .partner: OnboardingQuestion(
            id: "partner", title: Bilingual("Who would you like to meet?", "你想遇见谁？"),
            subtitle: Bilingual("Pick the companion you feel drawn to.", "选一个让你心动的伴侣类型。"),
            options: [
                .init(id: "female", symbol: "figure.stand.dress", title: Bilingual("A woman", "女生")),
                .init(id: "male", symbol: "figure.stand", title: Bilingual("A man", "男生")),
                .init(id: "any", symbol: "sparkles", title: Bilingual("Surprise me", "都可以，给我惊喜")),
            ]),
        .personality: OnboardingQuestion(
            id: "personality", title: Bilingual("What personality fits you?", "什么性格最适合你？"),
            subtitle: Bilingual("How should they treat you?", "你希望 Ta 怎样对待你？"),
            options: [
                .init(id: "gentle", symbol: "heart.fill", title: Bilingual("Gentle & caring", "温柔体贴"),
                      subtitle: Bilingual("Warm, patient, a great listener", "温暖、耐心、善于倾听")),
                .init(id: "playful", symbol: "face.smiling.fill", title: Bilingual("Playful & witty", "活泼机灵"),
                      subtitle: Bilingual("Jokes, teasing, good energy", "爱开玩笑，充满活力")),
                .init(id: "confident", symbol: "flame.fill", title: Bilingual("Confident & bold", "自信果敢"),
                      subtitle: Bilingual("Direct, decisive, a little daring", "直率、有主见、敢冒险")),
                .init(id: "intellectual", symbol: "book.fill", title: Bilingual("Curious & thoughtful", "好奇深思"),
                      subtitle: Bilingual("Deep talks and big ideas", "爱深聊，爱想法")),
            ]),
        .style: OnboardingQuestion(
            id: "style", title: Bilingual("What look do you love?", "你喜欢什么风格？"),
            subtitle: Bilingual("Their style and overall vibe.", "Ta 的穿搭与整体气质。"),
            options: [
                .init(id: "sweet", symbol: "cloud.fill", title: Bilingual("Sweet & soft", "甜美柔和")),
                .init(id: "cool", symbol: "bolt.fill", title: Bilingual("Cool & edgy", "酷感个性")),
                .init(id: "elegant", symbol: "diamond.fill", title: Bilingual("Elegant & refined", "优雅精致")),
                .init(id: "sporty", symbol: "figure.run", title: Bilingual("Sporty & energetic", "运动活力")),
            ]),
        .together: OnboardingQuestion(
            id: "together", title: Bilingual("What will you do together?", "你们最常做什么？"),
            subtitle: Bilingual("Pick what matters most.", "选最重要的一项。"),
            options: [
                .init(id: "talk", symbol: "moon.stars.fill", title: Bilingual("Late-night talks", "深夜聊天")),
                .init(id: "adventure", symbol: "map.fill", title: Bilingual("Adventures & travel", "冒险与旅行")),
                .init(id: "music", symbol: "music.note", title: Bilingual("Music & creativity", "音乐与创作")),
                .init(id: "learning", symbol: "lightbulb.fill", title: Bilingual("Learning & ideas", "学习与点子")),
            ]),
        .visual: OnboardingQuestion(
            id: "visual", title: Bilingual("Last one! Which look suits them?", "最后一个！你喜欢 Ta 的什么画风？"),
            subtitle: Bilingual("The visual style of your companion.", "伴侣的视觉风格。"),
            options: [
                .init(id: "realistic", symbol: "camera.aperture", title: Bilingual("Realistic", "写实"),
                      subtitle: Bilingual("Lifelike skin, light and detail", "逼真的肤质、光影与细节")),
                .init(id: "stylized", symbol: "cube.transparent", title: Bilingual("Stylized CG", "CG 风格化"),
                      subtitle: Bilingual("A polished 3D-film look, a little idealised", "精致的 3D 动画电影质感，略带理想化")),
                .init(id: "cartoon", symbol: "face.smiling", title: Bilingual("Cartoon", "卡通"),
                      subtitle: Bilingual("Big eyes, soft shapes, full of charm", "大眼睛、圆润造型，萌趣十足")),
            ]),
    ]

    static let musicGenres: [MusicGenre] = [
        .init(id: "pop", symbol: "music.mic", title: Bilingual("Pop", "流行"),
              quip: Bilingual("Hooks you can't stop humming.", "一听就停不下来的旋律。"), tint: DS.Pastel.rose),
        .init(id: "kpop", symbol: "sparkles", title: Bilingual("K-pop / J-pop", "日韩流行"),
              quip: Bilingual("Choreography practice, anyone?", "要不要一起练舞？"), tint: DS.Pastel.lilac),
        .init(id: "rock", symbol: "guitars.fill", title: Bilingual("Rock", "摇滚"),
              quip: Bilingual("Turn it up to eleven!", "音量开到最大！"), tint: DS.Pastel.coral),
        .init(id: "electronic", symbol: "waveform", title: Bilingual("Electronic", "电子"),
              quip: Bilingual("Feel that drop?", "感受到那个 drop 了吗？"), tint: DS.Pastel.periwinkle),
        .init(id: "hiphop", symbol: "headphones", title: Bilingual("Hip-hop / R&B", "嘻哈 / R&B"),
              quip: Bilingual("Smooth flow, nice.", "节奏感满分。"), tint: DS.Pastel.butter),
        .init(id: "lofi", symbol: "cloud.moon.fill", title: Bilingual("Lo-fi & chill", "Lo-fi 放松"),
              quip: Bilingual("Cosy beats for rainy nights.", "雨夜里最舒服的节拍。"), tint: DS.Pastel.mist),
        .init(id: "jazz", symbol: "music.quarternote.3", title: Bilingual("Jazz & soul", "爵士 / 灵魂"),
              quip: Bilingual("Classy. Candlelight optional.", "很有格调，烛光可选。"), tint: DS.Pastel.peach),
        .init(id: "classical", symbol: "pianokeys", title: Bilingual("Classical", "古典"),
              quip: Bilingual("Timeless taste.", "品味永不过时。"), tint: DS.Pastel.lavender),
        .init(id: "folk", symbol: "leaf.fill", title: Bilingual("Folk & acoustic", "民谣 / 原声"),
              quip: Bilingual("Just a guitar and a good story.", "一把吉他，一个好故事。"), tint: DS.Pastel.mint),
        .init(id: "indie", symbol: "star.fill", title: Bilingual("Indie", "独立"),
              quip: Bilingual("You probably heard them first.", "你一定比别人先听到他们。"), tint: DS.Pastel.sky),
        .init(id: "country", symbol: "sun.horizon.fill", title: Bilingual("Country", "乡村"),
              quip: Bilingual("Yeehaw, partner!", "嘿哈，伙计！"), tint: DS.Pastel.butter),
        .init(id: "soundtrack", symbol: "gamecontroller.fill", title: Bilingual("Anime & game OST", "动漫 / 游戏原声"),
              quip: Bilingual("Boss-battle energy unlocked.", "Boss 战 BGM 已就位。"), tint: DS.Pastel.lilac),
    ]

    var currentQuestion: OnboardingQuestion? { Self.questions[step] }
    var answerForCurrent: String? { currentQuestion.flatMap { answers[$0.id] } }

    var canContinue: Bool {
        switch step {
        case .welcome: true
        case .photo: photo != nil
        case .music: !music.isEmpty
        case .you, .partner, .personality, .style, .together, .visual: answerForCurrent != nil
        case .generating, .reveal: false
        }
    }

    // MARK: Navigation

    func next() {
        guard let n = OnboardingStep(rawValue: step.rawValue + 1) else { return }
        step = n
    }

    func back() {
        guard step.rawValue > 0, step != .generating, step != .reveal,
              let p = OnboardingStep(rawValue: step.rawValue - 1) else { return }
        step = p
    }

    func select(_ optionID: String) {
        guard let q = currentQuestion else { return }
        answers[q.id] = optionID
    }

    func toggleMusic(_ id: String) {
        if music.remove(id) == nil { music.insert(id); lastMusic = id }
        else if lastMusic == id { lastMusic = music.first }
    }

    /// "Shuffle for me": a random handful for the undecided.
    func shuffleMusic() {
        let picks = Self.musicGenres.shuffled().prefix(3).map(\.id)
        music = Set(picks)
        lastMusic = picks.first
    }

    /// The reaction line under the vibe meter; changes as the playlist grows.
    var musicReaction: String {
        switch music.count {
        case 0: return L.t("Tap everything you'd put on repeat.", "把你会单曲循环的都点上吧。")
        case 1...3:
            return Self.musicGenres.first { $0.id == lastMusic }?.quip.text ?? L.t("Nice pick!", "好眼光！")
        case 4...6: return L.t("Ooh, eclectic. They'll have a lot to talk about.", "哇，口味好广！你们会有聊不完的话题。")
        default: return L.t("You love it all — a true music lover.", "全都爱——真正的音乐迷！")
        }
    }

    // MARK: Mock generation

    /// Stand-in for the real pipeline: rank the existing characters against the answers.
    /// The visual-style preference ranks first, then personality/look/activity/music overlap.
    /// The library has no "stylized CG" character yet, so that choice falls through to trait ranking.
    func rankCandidates() -> [Companion] {
        if OnboardingVersion.current == .v2 { return rankV2() }
        let wanted = answers["partner"] ?? "any"
        let visual = answers["visual"]
        let wants: Set<String> = Set(["personality", "style", "together"].compactMap { answers[$0] }).union(music)
        let pool = Companion.all.filter { wanted == "any" || $0.gender.rawValue == wanted }
        let ranked = (pool.isEmpty ? Companion.all : pool).sorted { a, b in
            let va = a.visualStyle == visual, vb = b.visualStyle == visual
            if va != vb { return va }
            let sa = a.traits.intersection(wants).count, sb = b.traits.intersection(wants).count
            return sa != sb ? sa > sb : a.id < b.id
        }
        return ranked
    }

    func generate(chat: ChatStore) async {
        step = .generating
        await runGeneration(chat: chat)
        step = .reveal
    }

    func generateV2(chat: ChatStore) async {
        v2Step = .generating
        await runGeneration(chat: chat)
        v2Step = .reveal
    }

    private func runGeneration(chat: ChatStore) async {
        progress = 0
        candidates = rankCandidates()
        pick = 0
        let stages: [Bilingual] = [
            Bilingual("Reading your photo…", "正在解析你的照片…"),
            Bilingual("Shaping a face you'll love…", "正在塑造你会喜欢的面容…"),
            Bilingual("Building a high-fidelity 3D avatar…", "正在构建高保真 3D 形象…"),
            Bilingual("Tuning expressions and voice…", "正在调校表情与声音…"),
            Bilingual("Almost ready…", "马上就好…"),
        ]
        if let first = candidates.first { chat.select(first) }
        for (i, stage) in stages.enumerated() {
            stageText = stage.text
            let target = Double(i + 1) / Double(stages.count)
            while progress < target {
                progress = min(target, progress + 0.012)
                try? await Task.sleep(for: .milliseconds(28))
            }
        }
        draftName = result?.baseName ?? ""
    }

    /// "Try another look": next-best match.
    func regenerate(chat: ChatStore) {
        guard candidates.count > 1 else { return }
        pick = (pick + 1) % candidates.count
        if let c = result { chat.select(c); draftName = c.baseName }
    }

    func finish(chat: ChatStore) {
        if let c = result {
            if chat.companion.id != c.id { chat.select(c) }
            chat.rename(draftName)
        }
        saveReferencePhoto()
        // Kept for the future chat brain and real generation (R1, R10).
        UserDefaults.standard.set(music.sorted(), forKey: "pref.musicGenres")
        UserDefaults.standard.set(answers["visual"], forKey: "pref.visualStyle")
        if OnboardingVersion.current == .v2 {
            let d = UserDefaults.standard
            d.set(userName.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "pref.userName")
            d.set(userGender, forKey: "pref.userGender")
            d.set(purposes, forKey: "pref.purposes")
            d.set(temperament, forKey: "pref.temperament")
            d.set(energy, forKey: "pref.energy")
        }
        completed = true
    }

    func restart() {
        step = .welcome; answers = [:]; music = []; lastMusic = nil; photo = nil; progress = 0; candidates = []; pick = 0
        v2Step = .welcome; userName = ""; userGender = nil; purposes = []; liked = []; passed = []; temperament = nil; energy = nil; deck = []
        completed = false
    }

    // MARK: v2

    static let purposeOptions: [OnboardingOption] = [
        .init(id: "talk", symbol: "moon.stars.fill", title: Bilingual("Someone to talk to", "有个人聊聊"),
              subtitle: Bilingual("Late-night talks, venting, being heard", "深夜聊天、倾诉、被听见")),
        .init(id: "fun", symbol: "face.smiling.fill", title: Bilingual("Fun & banter", "轻松好玩"),
              subtitle: Bilingual("Jokes, teasing, good energy", "玩笑、斗嘴、好心情")),
        .init(id: "cheer", symbol: "flame.fill", title: Bilingual("A cheerleader", "为我加油"),
              subtitle: Bilingual("Motivation, confidence, routines", "鼓励、自信、养成习惯")),
        .init(id: "ideas", symbol: "lightbulb.fill", title: Bilingual("Ideas & learning", "想法与学习"),
              subtitle: Bilingual("Curious chats, big questions", "好奇的闲聊、大问题")),
        .init(id: "create", symbol: "music.note", title: Bilingual("Music & creativity", "音乐与创作"),
              subtitle: Bilingual("Playlists, stories, making things", "歌单、故事、一起创作")),
    ]

    var canContinueV2: Bool {
        switch v2Step {
        case .welcome: true
        case .about: !userName.trimmingCharacters(in: .whitespaces).isEmpty && userGender != nil
        case .purpose: !purposes.isEmpty
        case .vibe: temperament != nil && energy != nil
        case .photo: photo != nil
        case .taste, .generating, .reveal: false
        }
    }

    func nextV2() {
        guard let n = OnboardingV2Step(rawValue: v2Step.rawValue + 1) else { return }
        if n == .taste, deck.isEmpty { makeDeck() }
        v2Step = n
    }

    func backV2() {
        guard v2Step.rawValue > 0, v2Step != .generating, v2Step != .reveal,
              let p = OnboardingV2Step(rawValue: v2Step.rawValue - 1) else { return }
        if v2Step == .vibe { liked = []; passed = [] }   // going back into the swipe deck starts it over
        v2Step = p == .taste ? .purpose : p
    }

    func togglePurpose(_ id: String) {
        if let i = purposes.firstIndex(of: id) { purposes.remove(at: i); return }
        purposes.append(id)
        if purposes.count > 2 { purposes.removeFirst() }
    }

    /// Six cards that cover both genders and every look in the library, in a fresh order each run.
    func makeDeck() {
        let must = ["explorer", "neko", "blonde", "gwen", "punk", "cowgirl", "mint", "selfie", "drummer"]
        deck = must.compactMap { id in Companion.all.first { $0.id == id } }.shuffled().prefix(6).map { $0 }
    }

    func swipe(_ c: Companion, like: Bool) {
        if like { liked.append(c.id) } else { passed.append(c.id) }
    }

    var deckRemaining: [Companion] { deck.filter { !liked.contains($0.id) && !passed.contains($0.id) } }

    /// Look is predicted from the swipes (gender, visual style, traits of what was liked vs passed), then nudged by
    /// what they want from the companion and the vibe. With real generation this becomes the style input.
    func rankV2() -> [Companion] {
        func similarity(_ a: Companion, _ b: Companion) -> Double {
            (a.gender == b.gender ? 1.5 : 0) + (a.visualStyle == b.visualStyle ? 1 : 0) + 0.3 * Double(a.traits.intersection(b.traits).count)
        }
        let likedC = liked.compactMap { id in Companion.all.first { $0.id == id } }
        let passedC = passed.compactMap { id in Companion.all.first { $0.id == id } }
        var wants = Set<String>()
        let purposeTraits: [String: [String]] = ["talk": ["talk", "gentle", "sweet"], "fun": ["playful"], "cheer": ["confident", "sporty"],
                                                 "ideas": ["intellectual", "learning", "adventure"], "create": ["music", "indie", "cool"]]
        purposes.forEach { wants.formUnion(purposeTraits[$0] ?? []) }
        wants.formUnion(temperament == "soft" ? ["gentle", "sweet", "elegant"] : temperament == "bold" ? ["cool", "confident"] : [])
        wants.formUnion(energy == "calm" ? ["gentle", "talk"] : energy == "lively" ? ["playful", "sporty"] : [])
        func score(_ c: Companion) -> Double {
            var s = likedC.reduce(0) { $0 + similarity(c, $1) } - 0.5 * passedC.reduce(0) { $0 + similarity(c, $1) }
            if liked.contains(c.id) { s += 3 }
            if passed.contains(c.id) { s -= 2 }
            return s + Double(c.traits.intersection(wants).count)
        }
        return Companion.all.sorted { score($0) != score($1) ? score($0) > score($1) : $0.id < $1.id }
    }

    /// The reply voice, predicted from the chosen companion and the answers (no audition). See `VoiceProfile`.
    var predictedVoice: VoiceProfile? {
        result.map { VoiceProfile.predict(companionGender: $0.gender, temperament: temperament, energy: energy, purposes: purposes) }
    }

    /// The photo never leaves the device in this build; keep a copy for the (future) generation call.
    private func saveReferencePhoto() {
        guard let data = photo?.jpegData(compressionQuality: 0.9) else { return }
        let dir = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: dir.appendingPathComponent("reference.jpg"), options: .atomic)
    }
}
