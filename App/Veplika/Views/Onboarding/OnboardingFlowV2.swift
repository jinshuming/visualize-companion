import SwiftUI
import PhotosUI

/// Picks the onboarding to run. v2 is the short flow; the original (v1) stays available via `-onboardingV1`
/// or the `onboardingVersion` default.
struct OnboardingRouter: View {
    var body: some View {
        if OnboardingVersion.current == .v1 { OnboardingFlow() } else { OnboardingFlowV2() }
    }
}

/// Short onboarding: a live character greets you, then five questions that each decide something concrete —
/// what to call you, what you want from her (personality), whose look draws you in (appearance), her vibe (voice and
/// temperament) and your photo (appearance, required). About 90 seconds.
struct OnboardingFlowV2: View {
    @Environment(OnboardingStore.self) private var ob
    @Environment(AvatarController.self) private var avatar

    var body: some View {
        ZStack {
            if ob.v2Step != .welcome && ob.v2Step != .reveal { Backdrop().transition(.opacity) }
            Group {
                switch ob.v2Step {
                case .welcome: WelcomeV2()
                case .about: AboutStep()
                case .purpose: PurposeStep()
                case .taste: TasteStep()
                case .vibe: VibeStep()
                case .photo: PhotoStepV2()
                case .generating: GeneratingStep()
                case .reveal: RevealV2()
                }
            }
            .id(ob.v2Step)
            .transition(.opacity.combined(with: .offset(x: 28)))
        }
        .environment(\.colorScheme, .light)
        .tint(DS.Palette.brand)
        .animation(.smooth(duration: 0.38), value: ob.v2Step)
        .onAppear { avatar.setMode("space") }
        .onChange(of: ob.v2Step) { _, s in
            if s == .reveal || s == .welcome { avatar.setMode("space") }
        }
    }
}

// MARK: - Chrome

private struct StepV2<Content: View>: View {
    @Environment(OnboardingStore.self) private var ob
    var cta: String? = nil
    var ctaEnabled = true
    var onCTA: () -> Void = {}
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button { ob.backV2() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold)).foregroundStyle(DS.Palette.ink)
                        .frame(width: DS.Size.topButton, height: DS.Size.topButton)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .buttonStyle(.plain)
                ProgressDots(current: ob.v2Step.rawValue - 1, total: OnboardingV2Step.progressSteps)
                Color.clear.frame(width: DS.Size.topButton, height: DS.Size.topButton)
            }
            .padding(.horizontal, DS.Size.sideMargin).padding(.top, 14).padding(.bottom, 6)

            content.frame(maxHeight: .infinity)

            if let cta {
                Button(action: onCTA) {
                    Text(cta).font(DS.Typeface.bodyMedium).foregroundStyle(DS.Palette.ink).frame(maxWidth: .infinity).frame(height: 30)
                }
                .buttonStyle(.glassProminent).tint(DS.Palette.brand).controlSize(.large)
                .disabled(!ctaEnabled)
                .padding(.horizontal, DS.Size.sideMargin).padding(.bottom, 14)
            }
        }
    }
}

private struct Title: View {
    let title: String, subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(DS.Palette.ink)
            Text(subtitle).font(DS.Typeface.body).foregroundStyle(DS.Palette.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DS.Size.sideMargin).padding(.top, 10).padding(.bottom, 14)
    }
}

// MARK: - 0 Welcome (the live character is the hook)

private struct WelcomeV2: View {
    @Environment(OnboardingStore.self) private var ob

    var body: some View {
        VStack {
            Spacer()
            VStack(spacing: 12) {
                Text(L.t("Meet someone made for you", "遇见专属于你的 Ta"))
                    .font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(DS.Palette.ink).multilineTextAlignment(.center)
                Text(L.t("Five quick taps to shape their look, voice and personality.", "轻点五下，塑造 Ta 的外貌、声音和性格。"))
                    .font(DS.Typeface.body).foregroundStyle(DS.Palette.inkSoft).multilineTextAlignment(.center)
                Button { ob.nextV2() } label: {
                    Text(L.t("Create my companion", "创建我的伴侣")).font(DS.Typeface.bodyMedium).foregroundStyle(DS.Palette.ink)
                        .frame(maxWidth: .infinity).frame(height: 30)
                }
                .buttonStyle(.glassProminent).tint(DS.Palette.brand).controlSize(.large).padding(.top, 6)
                Text(L.t("By continuing you confirm you are 18 or older. Your companion is an AI.", "继续即表示你已年满 18 岁。你的伴侣是 AI。"))
                    .font(DS.Typeface.caption).foregroundStyle(DS.Palette.inkSoft).multilineTextAlignment(.center)
            }
            .padding(22)
            .glassEffect(.regular.tint(.white.opacity(0.35)), in: .rect(cornerRadius: 34))
            .padding(.horizontal, DS.Size.sideMargin).padding(.bottom, 26)
        }
    }
}

// MARK: - 1 About you (name + gender, one screen)

private struct AboutStep: View {
    @Environment(OnboardingStore.self) private var ob
    @FocusState private var focused: Bool
    private let genders: [(String, Bilingual)] = [
        ("female", Bilingual("Woman", "女性")), ("male", Bilingual("Man", "男性")),
        ("nonbinary", Bilingual("Non-binary", "非二元")), ("undisclosed", Bilingual("Prefer not to say", "不想说")),
    ]

    var body: some View {
        @Bindable var ob = ob
        StepV2(cta: L.t("Continue", "继续"), ctaEnabled: ob.canContinueV2, onCTA: { focused = false; ob.nextV2() }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Title(title: L.t("What should I call you?", "我该怎么称呼你？"), subtitle: L.t("A first name or nickname is perfect.", "名字或昵称都可以。"))
                    TextField(L.t("Your name", "你的名字"), text: $ob.userName)
                        .font(.system(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(DS.Palette.ink)
                        .focused($focused).submitLabel(.done)
                        .padding(.horizontal, 18).frame(height: 56)
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
                        .padding(.horizontal, DS.Size.sideMargin)
                    Text(L.t("I am…", "我是…")).font(DS.Typeface.caption).foregroundStyle(DS.Palette.inkSoft)
                        .padding(.horizontal, DS.Size.sideMargin).padding(.top, 24).padding(.bottom, 8)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(genders, id: \.0) { g in
                            let on = ob.userGender == g.0
                            Button { withAnimation(DS.Motion.spring) { ob.userGender = g.0 }; focused = false } label: {
                                Text(g.1.text).font(DS.Typeface.bodyMedium).foregroundStyle(DS.Palette.ink)
                                    .frame(maxWidth: .infinity).frame(height: 48)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(on ? .regular.tint(DS.Palette.brand.opacity(0.4)).interactive() : .regular.interactive(), in: .capsule)
                        }
                    }
                    .padding(.horizontal, DS.Size.sideMargin)
                }
            }
            .scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden)
        }
    }
}

// MARK: - 2 What you want from her

private struct PurposeStep: View {
    @Environment(OnboardingStore.self) private var ob

    var body: some View {
        StepV2(cta: L.t("Continue", "继续"), ctaEnabled: ob.canContinueV2, onCTA: { ob.nextV2() }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Title(title: L.t("What do you want from them?", "你希望 Ta 为你做什么？"), subtitle: L.t("Pick up to two. This shapes their personality.", "最多选两项，这会决定 Ta 的性格。"))
                    GlassEffectContainer(spacing: 12) {
                        VStack(spacing: 12) {
                            ForEach(OnboardingStore.purposeOptions) { opt in
                                OptionCard(option: opt, selected: ob.purposes.contains(opt.id)) {
                                    withAnimation(DS.Motion.spring) { ob.togglePurpose(opt.id) }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, DS.Size.sideMargin)
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

// MARK: - 3 Whose look draws you in (swipe)

private struct TasteStep: View {
    @Environment(OnboardingStore.self) private var ob
    @State private var drag: CGSize = .zero
    @State private var flying = false

    var body: some View {
        let remaining = ob.deckRemaining
        StepV2 {
            VStack(spacing: 0) {
                Title(title: L.t("Whose look draws you in?", "谁的样子让你心动？"), subtitle: L.t("Swipe right for yes, left for not really.", "右滑喜欢，左滑跳过。"))
                Spacer(minLength: 0)
                ZStack {
                    ForEach(Array(remaining.prefix(2).enumerated().reversed()), id: \.element.id) { i, c in
                        card(c, top: i == 0)
                    }
                }
                .frame(height: 440)
                Spacer(minLength: 0)
                HStack(spacing: 28) {
                    roundButton("xmark", like: false, remaining: remaining)
                    Text("\(ob.deck.count - remaining.count + 1 > ob.deck.count ? ob.deck.count : ob.deck.count - remaining.count + 1) / \(ob.deck.count)")
                        .font(DS.Typeface.caption).foregroundStyle(DS.Palette.inkSoft)
                    roundButton("heart.fill", like: true, remaining: remaining)
                }
                .padding(.bottom, 26)
            }
        }
        .onAppear { if ob.deck.isEmpty { ob.makeDeck() } }
        .onChange(of: remaining.count) { _, n in
            if n == 0 && !ob.deck.isEmpty { Task { try? await Task.sleep(for: .milliseconds(350)); ob.nextV2() } }
        }
    }

    private func card(_ c: Companion, top: Bool) -> some View {
        let dx = top ? drag.width : 0
        return ZStack {
            if let img = c.thumbnail { Image(uiImage: img).resizable().scaledToFit().padding(18) }
            if top {
                Text(L.t("LIKE", "喜欢")).stamp(DS.Pastel.mint, on: dx > 40).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(24)
                Text(L.t("PASS", "跳过")).stamp(DS.Pastel.lavender, on: dx < -40).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(24)
            }
        }
        .frame(width: 290, height: 430)
        .glassEffect(.regular.tint(DS.Palette.brand.opacity(0.14)), in: .rect(cornerRadius: 36))
        .scaleEffect(top ? 1 : 0.94)
        .offset(x: dx, y: top ? drag.height * 0.2 : 10)
        .rotationEffect(.degrees(Double(dx) / 18))
        .gesture(top ? DragGesture()
            .onChanged { drag = $0.translation }
            .onEnded { v in
                if abs(v.translation.width) > 110 { commit(c, like: v.translation.width > 0) }
                else { withAnimation(DS.Motion.spring) { drag = .zero } }
            } : nil)
    }

    private func roundButton(_ symbol: String, like: Bool, remaining: [Companion]) -> some View {
        Button { if let c = remaining.first { commit(c, like: like) } } label: {
            Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(DS.Palette.ink.opacity(0.75))
                .frame(width: 62, height: 62)
        }
        .buttonStyle(.plain).glassEffect(.regular.tint(like ? DS.Pastel.rose.opacity(0.5) : .clear).interactive(), in: .circle)
    }

    private func commit(_ c: Companion, like: Bool) {
        guard !flying else { return }
        flying = true
        withAnimation(.easeIn(duration: 0.22)) { drag = CGSize(width: like ? 600 : -600, height: -40) }
        Task {
            try? await Task.sleep(for: .milliseconds(230))
            ob.swipe(c, like: like)
            drag = .zero
            flying = false
        }
    }
}

private extension Text {
    /// A soft pastel stamp, not a vivid colour (design rule P6).
    func stamp(_ fill: Color, on: Bool) -> some View {
        self.font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundStyle(DS.Palette.ink.opacity(0.7))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(fill.opacity(0.85), in: .capsule)
            .opacity(on ? 1 : 0)
    }
}

// MARK: - 4 Vibe (two either/ors)

private struct VibeStep: View {
    @Environment(OnboardingStore.self) private var ob

    var body: some View {
        @Bindable var ob = ob
        StepV2(cta: L.t("Continue", "继续"), ctaEnabled: ob.canContinueV2, onCTA: { ob.nextV2() }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Title(title: L.t("What's their vibe?", "Ta 是什么气质？"), subtitle: L.t("This shapes how they sound and talk to you.", "这会决定 Ta 的声音和说话方式。"))
                    pair(L.t("Warmth", "温度"), selection: $ob.temperament,
                         a: ("soft", "cloud.fill", Bilingual("Soft & warm", "温柔细腻")), b: ("bold", "bolt.fill", Bilingual("Bold & direct", "直率有劲")))
                    pair(L.t("Energy", "能量"), selection: $ob.energy,
                         a: ("calm", "leaf.fill", Bilingual("Calm & steady", "沉稳安静")), b: ("lively", "sparkles", Bilingual("Lively & chatty", "活泼话多")))
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func pair(_ label: String, selection: Binding<String?>, a: (String, String, Bilingual), b: (String, String, Bilingual)) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(DS.Typeface.caption).foregroundStyle(DS.Palette.inkSoft)
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    ForEach([a, b], id: \.0) { o in
                        let on = selection.wrappedValue == o.0
                        Button { withAnimation(DS.Motion.spring) { selection.wrappedValue = o.0 } } label: {
                            VStack(spacing: 10) {
                                Image(systemName: o.1).font(.system(size: 26, weight: .medium)).foregroundStyle(DS.Palette.ink.opacity(0.7))
                                Text(o.2.text).font(DS.Typeface.bodyMedium).foregroundStyle(DS.Palette.ink)
                            }
                            .frame(maxWidth: .infinity).frame(height: 116)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(on ? .regular.tint(DS.Palette.brand.opacity(0.4)).interactive() : .regular.interactive(), in: .rect(cornerRadius: 28))
                    }
                }
            }
        }
        .padding(.horizontal, DS.Size.sideMargin).padding(.bottom, 22)
    }
}

// MARK: - 5 Photo (required)

private struct PhotoStepV2: View {
    @Environment(OnboardingStore.self) private var ob
    @Environment(ChatStore.self) private var chat
    @State private var item: PhotosPickerItem?

    var body: some View {
        StepV2(cta: L.t("Create my companion", "创建我的伴侣"), ctaEnabled: ob.canContinueV2, onCTA: {
            ob.nextV2()
            Task { await ob.generateV2(chat: chat) }
        }) {
            VStack(spacing: 18) {
                Title(title: L.t("Add a reference photo", "上传一张参考照片"),
                      subtitle: L.t("A clear, front-facing photo works best. It stays on your device and is only used to shape your companion.",
                                    "清晰的正面照效果最好。照片只保存在你的手机上，仅用于塑造你的伴侣。"))
                Spacer(minLength: 0)
                PhotosPicker(selection: $item, matching: .images) {
                    ZStack {
                        if let img = ob.photo {
                            Image(uiImage: img).resizable().scaledToFill()
                        } else {
                            VStack(spacing: 10) {
                                Image(systemName: "photo.badge.plus").font(.system(size: 40, weight: .light))
                                Text(L.t("Choose a photo", "选择照片")).font(DS.Typeface.bodyMedium)
                            }
                            .foregroundStyle(DS.Palette.ink.opacity(0.65))
                        }
                    }
                    .frame(width: 250, height: 320).clipShape(.rect(cornerRadius: 36))
                    .glassEffect(.regular.tint(DS.Palette.brand.opacity(0.18)).interactive(), in: .rect(cornerRadius: 36))
                }
                .buttonStyle(.plain)
                #if DEBUG
                Button { ob.photo = Companion.all.randomElement()?.thumbnail } label: {
                    Text("Use a sample photo (debug)").font(DS.Typeface.caption).foregroundStyle(DS.Palette.inkSoft).underline()
                }
                #endif
                Spacer(minLength: 0)
            }
        }
        .onChange(of: item) { _, new in
            Task {
                if let data = try? await new?.loadTransferable(type: Data.self), let img = UIImage(data: data) { ob.photo = img }
            }
        }
    }
}

// MARK: - Reveal

private struct RevealV2: View {
    @Environment(OnboardingStore.self) private var ob
    @Environment(ChatStore.self) private var chat
    @FocusState private var nameFocused: Bool

    var body: some View {
        @Bindable var ob = ob
        VStack {
            Spacer()
            VStack(spacing: 14) {
                Text(L.t("Meet your companion", "认识你的伴侣")).font(DS.Typeface.caption).foregroundStyle(DS.Palette.inkSoft)
                    .textCase(.uppercase).tracking(1.2)
                TextField(L.t("Give them a name", "给 Ta 起个名字"), text: $ob.draftName)
                    .font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(DS.Palette.ink)
                    .multilineTextAlignment(.center).focused($nameFocused).submitLabel(.done)
                // Show the answers back so it feels made for them.
                FlowChips(items: reflected)
                HStack(spacing: 10) {
                    Button { ob.regenerate(chat: chat) } label: {
                        Label(L.t("Another look", "换一个"), systemImage: "arrow.triangle.2.circlepath")
                            .font(DS.Typeface.caption).foregroundStyle(DS.Palette.ink).padding(.horizontal, 14).frame(height: 40)
                    }
                    .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .capsule).disabled(ob.candidates.count < 2)
                    Button { nameFocused = false; ob.finish(chat: chat) } label: {
                        Text(L.t("Start chatting", "开始聊天")).font(DS.Typeface.bodyMedium).foregroundStyle(DS.Palette.ink)
                            .padding(.horizontal, 22).frame(height: 40)
                    }
                    .buttonStyle(.plain).glassEffect(.regular.tint(DS.Palette.brand.opacity(0.55)).interactive(), in: .capsule)
                }
                Text(L.t("You can change any of this later.", "这一切之后都可以修改。")).font(DS.Typeface.caption).foregroundStyle(DS.Palette.inkSoft)
            }
            .padding(22).frame(maxWidth: .infinity)
            .glassEffect(.regular.tint(.white.opacity(0.35)), in: .rect(cornerRadius: 34))
            .padding(.horizontal, DS.Size.sideMargin).padding(.bottom, 26)
        }
    }

    private var reflected: [String] {
        var out: [String] = []
        if let p = ob.purposes.first, let o = OnboardingStore.purposeOptions.first(where: { $0.id == p }) { out.append(o.title.text) }
        if let t = ob.temperament { out.append(t == "soft" ? L.t("Soft & warm", "温柔细腻") : L.t("Bold & direct", "直率有劲")) }
        if let e = ob.energy { out.append(e == "calm" ? L.t("Calm & steady", "沉稳安静") : L.t("Lively & chatty", "活泼话多")) }
        if let v = ob.predictedVoice { out.append(v.summary.text) }
        return out
    }
}

private struct FlowChips: View {
    let items: [String]
    var body: some View {
        VStack(spacing: 6) {
            ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { i in
                HStack(spacing: 6) {
                    ForEach(items[i..<min(i + 2, items.count)], id: \.self) { s in
                        Text(s).font(DS.Typeface.caption).foregroundStyle(DS.Palette.ink.opacity(0.8)).lineLimit(1)
                            .padding(.horizontal, 12).frame(height: 28)
                            .background(DS.Palette.brand.opacity(0.28), in: .capsule)
                    }
                }
            }
        }
    }
}
