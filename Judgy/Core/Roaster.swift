import Foundation

enum Spice: String, CaseIterable, Codable, Identifiable, Sendable {
    case mild, spicy, unhinged
    var id: String { rawValue }
    var label: String {
        switch self {
        case .mild: return "Mild 🥛"
        case .spicy: return "Spicy 🌶️"
        case .unhinged: return "Unhinged 🔥"
        }
    }
}

enum Mood: String, Sendable {
    case smug, impressed, unimpressed, horrified, sleepy, concerned, neutral, party
}

struct Quip: Hashable, Sendable {
    var text: String
    var mood: Mood
    /// Sincere quips are shown without jokes: a reading worth taking seriously.
    var sincere = false
}

/// Generates the commentary. Picks are deterministic for a given (day, seed),
/// so the text doesn't flicker on every redraw. Bump `seed` to re-roll.
struct Roaster: Sendable {
    var spice: Spice
    var seed: Int

    private typealias Lines = [Spice: [String]]

    private func pick(_ key: String, _ lines: Lines, _ mood: Mood) -> Quip {
        let list = lines[spice] ?? lines[.spicy] ?? lines[.mild] ?? []
        guard !list.isEmpty else { return Quip(text: "…", mood: mood) }
        var h: UInt64 = 5381
        for b in key.utf8 { h = (h &* 33) &+ UInt64(b) }
        h = h &+ UInt64(bitPattern: Int64(seed)) &* 2654435761
        return Quip(text: list[Int(h % UInt64(list.count))], mood: mood)
    }

    // MARK: - Steps

    func steps(_ steps: Int, goal: Int, expectedSoFar: Int, isToday: Bool) -> Quip {
        let target = isToday ? max(500, expectedSoFar) : goal
        let ratio = Double(steps) / Double(max(1, target))
        let s = steps.formatted()
        if steps == 0 {
            return pick("steps0", [
                .mild: ["Zero steps so far. The ring might be off, or you're a houseplant today.",
                        "No steps yet. Big \"conserving energy\" vibes."],
                .spicy: ["0 steps. Are you okay? Are you a statue? Blink twice.",
                         "Zero. Not one step. Even a Roomba has more ambition.",
                         "No steps recorded. Either the ring's off or you've achieved furniture."],
                .unhinged: ["ZERO STEPS. Moss has started growing on you. I can see it from here.",
                            "0 steps. Archaeologists will find you in this exact spot.",
                            "Absolute zero. Physicists want to study your stillness."]
            ], .horrified)
        }
        switch ratio {
        case ..<0.25:
            return pick("steps1", [
                .mild: ["\(s) steps. A gentle start. Very gentle. Suspiciously gentle.",
                        "\(s) steps. Maybe a little walk later?"],
                .spicy: ["\(s) steps. My battery moves more than you.",
                         "\(s) steps. That's not a step count, that's a rounding error.",
                         "\(s) steps. Fridge-to-couch-to-fridge, I presume."],
                .unhinged: ["\(s) steps. Glaciers are filing complaints about being lapped.",
                            "\(s) steps. I've seen screensavers with more hustle.",
                            "\(s) steps. Your legs are basically decorative at this point."]
            ], .unimpressed)
        case ..<0.75:
            return pick("steps2", [
                .mild: ["\(s) steps. Respectable-ish. Keep going.",
                        "\(s) steps. Getting there."],
                .spicy: ["\(s) steps. Mediocre, but with real commitment to mediocrity.",
                         "\(s) steps. The bare minimum, lovingly executed.",
                         "\(s) steps. You're not losing. You're also not winning."],
                .unhinged: ["\(s) steps. You walk like you're being paid by the hour to avoid walking.",
                            "\(s) steps. Half-hearted. Half-legged. Half-done.",
                            "\(s) steps. A pigeon did more today. A pigeon."]
            ], .neutral)
        case ..<1.1:
            return pick("steps3", [
                .mild: ["\(s) steps. Right on track. Nice!",
                        "\(s) steps. Solid. Your legs approve."],
                .spicy: ["\(s) steps. Fine. Good, even. Don't let it go to your head.",
                         "\(s) steps. Ugh. I had a roast ready and you ruined it.",
                         "\(s) steps. Acceptable. I'm as surprised as you are."],
                .unhinged: ["\(s) steps. On target. I hate it here. I wanted to be mean.",
                            "\(s) steps. Disgustingly adequate.",
                            "\(s) steps. Fine. FINE. Take your little win."]
            ], .smug)
        case ..<2.0:
            return pick("steps4", [
                .mild: ["\(s) steps! Look at you go.",
                        "\(s) steps. Genuinely great work."],
                .spicy: ["\(s) steps. Okay, overachiever. Who are you trying to impress? Me? It's working.",
                         "\(s) steps. Show-off. (Proud of you.)",
                         "\(s) steps. Your shoes are asking for a union."],
                .unhinged: ["\(s) steps. WHO ARE YOU RUNNING FROM.",
                            "\(s) steps. Calm down, Forrest.",
                            "\(s) steps. Your couch filed a missing person report."]
            ], .impressed)
        default:
            return pick("steps5", [
                .mild: ["\(s) steps! That's a huge day. Hydrate!",
                        "\(s) steps. Wow. Rest those legs tonight."],
                .spicy: ["\(s) steps. Either you hiked a mountain or you shook your hand a LOT.",
                         "\(s) steps. Unreal. Mildly concerning. Mostly unreal.",
                         "\(s) steps. Did you get lost? Blink twice if you got lost."],
                .unhinged: ["\(s) steps. You are no longer a person. You are a migration.",
                            "\(s) steps. Google Maps wants to hire you.",
                            "\(s) steps. Somewhere, a pedometer just fainted."]
            ], .party)
        }
    }

    // MARK: - Sleep

    func sleep(_ session: SleepSession?, goalMinutes: Int) -> Quip {
        guard let sl = session else {
            return pick("sleep0", [
                .mild: ["No sleep data yet. Wear the ring to bed and I'll report back.",
                        "Nothing logged last night. Did the ring sleep on the nightstand?"],
                .spicy: ["No sleep logged. Either the ring was off or you're a vampire.",
                         "Sleep data: none. Did you even go to bed, or just stare at the ceiling?"],
                .unhinged: ["No sleep detected. Have you considered that sleep is not optional?",
                            "No sleep data. You either skipped sleep or left me in a drawer like a coward."]
            ], .sleepy)
        }
        let m = sl.asleepMinutes
        let t = Insights.formatMinutes(m)
        let deep = sl.minutes(.deep)
        if sl.efficiency < 0.72 && m > 60 {
            return pick("sleepFrag", [
                .mild: ["\(t) asleep, but lots of tossing and turning.",
                        "\(t) of sleep, a bit choppy. Maybe less screen time before bed?"],
                .spicy: ["\(t) asleep, interrupted constantly. Rotisserie chicken behavior.",
                         "\(t) asleep. You woke up so often I thought it was a hobby."],
                .unhinged: ["\(t) asleep. You flopped around like a fish on a dock all night.",
                            "\(t) asleep in roughly 400 tiny pieces. That's not sleep, that's a mosaic."]
            ], .unimpressed)
        }
        switch m {
        case ..<300:
            return pick("sleep1", [
                .mild: ["\(t) of sleep. That's short. Be gentle with yourself today.",
                        "Only \(t). Coffee is not a sleep substitute (sadly)."],
                .spicy: ["\(t) of sleep. Bold strategy. Let's see if it pays off.",
                         "\(t). Your eye bags have eye bags.",
                         "\(t) of sleep. You're running on spite and caffeine, aren't you?"],
                .unhinged: ["\(t). You're not tired, you're legally a zombie.",
                            "\(t) of sleep. I've seen phones with better charging habits.",
                            "\(t). Your brain is doing this whole day on airplane mode."]
            ], .horrified)
        case ..<390:
            return pick("sleep2", [
                .mild: ["\(t) of sleep. A little short, but you'll live.",
                        "\(t). Not bad, not great. An early night would help."],
                .spicy: ["\(t). Almost a full night. Almost.",
                         "\(t). Classic 'one more episode' energy.",
                         "\(t). You negotiated with your alarm and lost."],
                .unhinged: ["\(t). The bare minimum to be considered a functioning adult.",
                            "\(t). Doom-scrolling claimed another victim.",
                            "\(t). You chose content over consciousness. Again."]
            ], .sleepy)
        case ..<max(391, goalMinutes + 90):
            if deep < 30 {
                return pick("sleep3lowdeep", [
                    .mild: ["\(t) asleep, but only \(deep)m of deep sleep. Quantity over quality."],
                    .spicy: ["\(t) asleep, \(deep)m deep. Long nap, shallow dreams.",
                             "\(t), but barely any deep sleep. You slept like a light switch nobody committed to."],
                    .unhinged: ["\(t) asleep with \(deep)m of deep sleep. You basically hovered over the bed all night."]
                ], .neutral)
            }
            return pick("sleep3", [
                .mild: ["\(t) of sleep. Lovely. Well rested!",
                        "\(t). That's a proper night's sleep."],
                .spicy: ["\(t). A full night. Look at you, a functional adult.",
                         "\(t) of sleep. Annoyingly healthy.",
                         "\(t). Great sleep. I have nothing. You've disarmed me."],
                .unhinged: ["\(t). You slept like a baby. A smug, well-adjusted baby.",
                            "\(t). Perfectly rested. Suspicious. Who are you?",
                            "\(t) of sleep. You're glowing. It's unsettling."]
            ], .impressed)
        default:
            return pick("sleep4", [
                .mild: ["\(t) of sleep. A big recharge. Everything okay?",
                        "\(t). Long night! Your body must've needed it."],
                .spicy: ["\(t). You didn't sleep, you hibernated.",
                         "\(t) of sleep. Rip Van Winkle called, he wants his record back.",
                         "\(t). That's not a night, that's a season."],
                .unhinged: ["\(t). Bears are taking notes.",
                            "\(t) of sleep. Were you in a coma or just committed to the bit?",
                            "\(t). You slept through an entire news cycle."]
            ], .sleepy)
        }
    }

    // MARK: - Heart

    func heart(resting: Int?, latest: Int?, baseline: Double?) -> Quip {
        guard let r = resting ?? latest else {
            return pick("hr0", [
                .mild: ["No heart data yet. Sync the ring and I'll check in."],
                .spicy: ["No heart rate. I'm choosing to believe you still have one."],
                .unhinged: ["No heartbeat detected. Either sync the ring or call a priest."]
            ], .neutral)
        }
        if r >= 100 || r < 38 {
            return Quip(text: "No jokes on this one. Your resting heart rate is reading \(r) bpm, which is outside the usual range. Cheap ring sensors misread a lot (especially if the ring is loose), so check the fit and take a manual reading. If it keeps showing up, or you feel dizzy, short of breath or unwell, talk to a doctor.", mood: .concerned, sincere: true)
        }
        let delta = baseline.map { Double(r) - $0 } ?? 0
        if baseline != nil, delta >= 7 {
            return pick("hrHigh", [
                .mild: ["Resting \(r) bpm, a bit above your usual. Rough day? Coming down with something?",
                        "Resting \(r) bpm, higher than normal. Rest up."],
                .spicy: ["Resting \(r) bpm, up \(Int(delta)) on your usual. Too much coffee, too little sleep, or too much drama?",
                         "Resting \(r) bpm. Your heart's acting like it owes someone money."],
                .unhinged: ["Resting \(r) bpm. Your heart is drumming like it's in a metal band.",
                            "Resting \(r) bpm, +\(Int(delta)). Whatever you did last night, your heart is snitching."]
            ], .horrified)
        }
        if baseline != nil, delta <= -4 {
            return pick("hrLow", [
                .mild: ["Resting \(r) bpm, lower than usual. Nicely recovered!"],
                .spicy: ["Resting \(r) bpm. Chill heart. Calm heart. Smug heart.",
                         "Resting \(r) bpm, down \(Int(-delta)). Fine, you're recovering well. Happy?"],
                .unhinged: ["Resting \(r) bpm. Your heart is basically meditating while you're doing whatever this is.",
                            "Resting \(r) bpm. Zen master behavior. Gross."]
            ], .impressed)
        }
        return pick("hrMid", [
            .mild: ["Resting \(r) bpm. Steady as she goes.",
                    "Resting \(r) bpm. Right where it should be."],
            .spicy: ["Resting \(r) bpm. Boringly normal. I can't work with this.",
                     "Resting \(r) bpm. Your heart is doing its job. Unlike some of us."],
            .unhinged: ["Resting \(r) bpm. Your heart is the only consistent thing in your life.",
                        "Resting \(r) bpm. Ticking away like a cheap clock. Respect."]
        ], .neutral)
    }

    // MARK: - SpO2

    func spo2(avg: Double?, low: Int?) -> Quip {
        guard let a = avg else {
            return pick("o20", [
                .mild: ["No blood oxygen readings yet. Turn on all-day SpO2 in Ring settings."],
                .spicy: ["No SpO2 data. Breathing is assumed, not verified."],
                .unhinged: ["No oxygen data. I'm assuming you breathe. Big assumption."]
            ], .neutral)
        }
        let v = Int(a.rounded())
        if a < 90 || (low ?? 100) < 85 {
            return Quip(text: "Not joking about this one: your blood oxygen averaged \(v)% with a low of \(low ?? v)%. Ring sensors are often wrong (cold fingers, a loose fit, movement), so try a manual reading while sitting still. If low readings keep showing up, or you snore heavily, wake up gasping or feel short of breath, it's worth running by a doctor.", mood: .concerned, sincere: true)
        }
        if a < 94 {
            return pick("o2mid", [
                .mild: ["SpO2 around \(v)%. A touch low. Could be the ring fit."],
                .spicy: ["SpO2 ~\(v)%. Breathing: technically yes, enthusiastically no.",
                         "SpO2 \(v)%. Try snugging the ring. Or breathing harder. Mostly the ring."],
                .unhinged: ["SpO2 \(v)%. Your lungs are phoning it in.",
                            "SpO2 \(v)%. Breathe like you mean it."]
            ], .unimpressed)
        }
        return pick("o2ok", [
            .mild: ["SpO2 \(v)%. Breathing beautifully."],
            .spicy: ["SpO2 \(v)%. You're good at breathing. Put it on your resume.",
                     "SpO2 \(v)%. Your lungs are the overachievers in this relationship."],
            .unhinged: ["SpO2 \(v)%. Oxygen in, oxygen used. A flawless system. You barely contributed.",
                        "SpO2 \(v)%. Your blood is so oxygenated it's practically sparkling water."]
        ], .smug)
    }

    // MARK: - Stress

    func stress(avg: Int?) -> Quip {
        guard let s = avg else {
            return pick("st0", [
                .mild: ["No stress data yet. Enable stress monitoring in Ring settings."],
                .spicy: ["No stress readings. Blissful ignorance."],
                .unhinged: ["No stress data. Your stress is off the books. Unmeasured. Like a raccoon in the walls."]
            ], .neutral)
        }
        switch s {
        case ..<30:
            return pick("st1", [
                .mild: ["Stress \(s). Calm and collected."],
                .spicy: ["Stress \(s). Unbothered. Moisturized. In your lane.",
                         "Stress \(s). Are you even trying to have problems?"],
                .unhinged: ["Stress \(s). You are so relaxed you might be a cat.",
                            "Stress \(s). Did you ascend? Is this enlightenment?"]
            ], .smug)
        case ..<60:
            return pick("st2", [
                .mild: ["Stress \(s). Normal day, normal brain."],
                .spicy: ["Stress \(s). The usual low hum of existential dread.",
                         "Stress \(s). Manageable. Unlike your inbox."],
                .unhinged: ["Stress \(s). Background panic at a tasteful volume.",
                            "Stress \(s). Simmering, not boiling. Yet."]
            ], .neutral)
        case ..<80:
            return pick("st3", [
                .mild: ["Stress \(s). Bit of a tense one. Take a breather?"],
                .spicy: ["Stress \(s). Somebody's in a lot of group chats.",
                         "Stress \(s). Your shoulders are touching your ears, aren't they?"],
                .unhinged: ["Stress \(s). You're one minor inconvenience away from screaming into a pillow.",
                            "Stress \(s). Your nervous system is a browser with 47 tabs open."]
            ], .horrified)
        default:
            return pick("st4", [
                .mild: ["Stress \(s). That's high. Be kind to yourself today. Step outside, breathe slowly."],
                .spicy: ["Stress \(s). Code red. Put the phone down. (After reading this.)",
                         "Stress \(s). Your body thinks it's being chased by a bear. Is it a bear? It's emails, isn't it?"],
                .unhinged: ["Stress \(s). You are vibrating at a frequency only dogs can hear.",
                            "Stress \(s). Your cortisol is writing its own memoir."]
            ], .horrified)
        }
    }

    // MARK: - HRV

    func hrv(avg: Int?, baseline: Double?) -> Quip {
        guard let h = avg else {
            return pick("hrv0", [
                .mild: ["No HRV yet. Enable HRV monitoring and wear the ring overnight."],
                .spicy: ["No HRV. Your nervous system is keeping secrets."],
                .unhinged: ["No HRV data. Your autonomic nervous system pleads the fifth."]
            ], .neutral)
        }
        if let b = baseline, Double(h) < b * 0.85 {
            return pick("hrvLow", [
                .mild: ["HRV \(h) ms, lower than your usual. Maybe take it easy."],
                .spicy: ["HRV \(h) ms, below your norm. Your body is filing a formal complaint.",
                         "HRV \(h) ms. Recovery is sulking."],
                .unhinged: ["HRV \(h) ms. Your nervous system is held together with tape and hope.",
                            "HRV \(h) ms. Your body is running a skeleton crew."]
            ], .unimpressed)
        }
        if let b = baseline, Double(h) > b * 1.15 {
            return pick("hrvHigh", [
                .mild: ["HRV \(h) ms, above your usual. Well recovered!"],
                .spicy: ["HRV \(h) ms. Your body is thriving. Your personality, TBD."],
                .unhinged: ["HRV \(h) ms. Your nervous system is on vacation and didn't invite you."]
            ], .impressed)
        }
        return pick("hrvMid", [
            .mild: ["HRV \(h) ms. Business as usual."],
            .spicy: ["HRV \(h) ms. Steady. Unremarkable. Like beige paint.",
                     "HRV \(h) ms. Fine. Your body is coping. For now."],
            .unhinged: ["HRV \(h) ms. Perfectly average. The human equivalent of unsalted crackers."]
        ], .neutral)
    }

    // MARK: - Skin temperature (deviation from your own baseline is what matters)

    func temperature(_ t: Double?, baseline: Double?) -> Quip {
        guard let t else {
            return pick("t0", [
                .mild: ["No skin temperature yet. Turn on all-day temperature in the Ring tab."],
                .spicy: ["No temperature data. You could be a lizard for all I know."],
                .unhinged: ["Temperature unknown. Schrödinger's fever."]
            ], .neutral)
        }
        let v = String(format: "%.1f°C", t)
        guard let b = baseline else {
            return pick("tnb", [
                .mild: ["Skin temp \(v). I need a few more nights to learn your normal."],
                .spicy: ["Skin temp \(v). Give me a week and I'll know if you're running hot."],
                .unhinged: ["Skin temp \(v). I'm building a profile on you. For science."]
            ], .neutral)
        }
        let dev = t - b
        let d = String(format: "%+.1f°", dev)
        if dev >= 1.0 {
            return pick("thi", [
                .mild: ["Skin temp \(d) vs your normal. Running warm. Rest up and keep an eye on how you feel."],
                .spicy: ["Skin temp \(d) above your normal. Coming down with something, or just a very warm duvet?",
                         "\(d) warmer than usual. Your body is cooking something. Hopefully not a cold."],
                .unhinged: ["\(d) above normal. You're a radiator now. Hydrate, hothead.",
                            "\(d) hotter than usual. Spicy. Literally."]
            ], .concerned)
        }
        if dev <= -1.0 {
            return pick("tlo", [
                .mild: ["Skin temp \(d) vs normal. Chilly night, or a loose ring?"],
                .spicy: ["\(d) colder than usual. Did you sleep in a fridge?"],
                .unhinged: ["\(d) below normal. Cold-blooded behaviour. Very on brand."]
            ], .unimpressed)
        }
        return pick("tok", [
            .mild: ["Skin temp \(d) vs your normal. Right on baseline."],
            .spicy: ["Skin temp \(d). Room temperature personality, normal temperature body."],
            .unhinged: ["Skin temp \(d). Thermally boring. Emotionally? Unclear."]
        ], .neutral)
    }

    // MARK: - Verdict headline

    func verdict(score: Int, hasData: Bool) -> Quip {
        guard hasData else {
            return pick("v0", [
                .mild: ["I've got nothing on you yet. Connect the ring and let's begin."],
                .spicy: ["No data. You're a mystery. I hate mysteries. Connect the ring."],
                .unhinged: ["I know NOTHING about you and it's driving me insane. Connect. The. Ring."]
            ], .neutral)
        }
        switch score {
        case ..<30:
            return pick("v1", [
                .mild: ["Rough one. Tomorrow's a fresh start."],
                .spicy: ["Yikes. Just… yikes.", "This is a cry for help, rendered in data."],
                .unhinged: ["I've reviewed the data and I'm calling your mother.", "Today's performance: a crime scene."]
            ], .horrified)
        case ..<50:
            return pick("v2", [
                .mild: ["A bit of a slow day. That's allowed."],
                .spicy: ["Below average. Consistently, confidently below average.", "Not your finest work."],
                .unhinged: ["You're like a phone at 12%: technically on, emotionally gone.", "You're coasting on fumes and vibes."]
            ], .unimpressed)
        case ..<70:
            return pick("v3", [
                .mild: ["Pretty decent day overall."],
                .spicy: ["Mid. Peak mid. Mid-ness incarnate.", "Fine. Perfectly, aggressively fine."],
                .unhinged: ["You are the human equivalent of room temperature water.", "A solid C+. Frame it."]
            ], .neutral)
        case ..<85:
            return pick("v4", [
                .mild: ["A really good day. Nice!"],
                .spicy: ["Good day. I'm annoyed I can't roast you harder.", "Strong numbers. Suspiciously strong."],
                .unhinged: ["You're doing well and frankly it's off-putting.", "Look at you, almost a wellness influencer. Ew."]
            ], .smug)
        default:
            return pick("v5", [
                .mild: ["Outstanding day. Be proud!"],
                .spicy: ["Elite. Disgusting. Congratulations.", "Fine. You win. I'm going to sulk."],
                .unhinged: ["Peak human. I'm reporting you to the Olympics.", "You're so healthy it's a personality now. Tone it down."]
            ], .party)
        }
    }

    // MARK: - Misc

    func battery(_ b: BatteryInfo?) -> String? {
        guard let b else { return nil }
        if b.charging { return pick("batc", [.mild: ["Charging. Ahh."], .spicy: ["Charging. Don't talk to me."], .unhinged: ["Charging. Feeding. Do not disturb the feeding."]], .neutral).text }
        if b.level <= 15 {
            return pick("batl", [
                .mild: ["Ring battery \(b.level)%. Charge me soon, please."],
                .spicy: ["\(b.level)% battery. I'm dying and you're scrolling."],
                .unhinged: ["\(b.level)% BATTERY. I see the light. It's calling me. Charge. Me."]
            ], .horrified).text
        }
        return nil
    }

    func syncLine(_ step: String) -> String {
        let lines: Lines = [
            .mild: ["Fetching \(step)…", "Collecting \(step)…"],
            .spicy: ["Interrogating ring about \(step)…", "Extracting \(step) confession…", "Snooping on \(step)…"],
            .unhinged: ["Shaking down the ring for \(step)…", "Demanding \(step) at gunpoint (metaphorical)…", "Waterboarding the ring for \(step)… (legally)"]
        ]
        return pick("sync" + step, lines, .neutral).text
    }

    func liveLine(_ kind: RealtimeKind) -> String {
        pick("live\(kind.rawValue)", [
            .mild: ["Hold still, measuring…", "Measuring, stay relaxed…"],
            .spicy: ["Hold still. Stiller. No, stiller.", "Measuring. Don't flinch. Don't think about anything embarrassing."],
            .unhinged: ["Hold still or I'm counting your thoughts instead.", "Shh. I'm listening to your blood."]
        ], .neutral).text
    }

    func notWornLine() -> String {
        pick("notworn", [
            .mild: ["Can't get a reading. Is the ring on snugly?"],
            .spicy: ["The ring says it isn't on a finger. Is it on a finger?"],
            .unhinged: ["No finger detected. Did you put me on a carrot again?"]
        ], .unimpressed).text
    }
}
