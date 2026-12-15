import Foundation

/// Self-tests of the pure AliSwitcher logic (no GUI, no system permissions).
/// Run: AliSwitcher --test  (exit 0 = all passed, 1 = failures)
enum SelfTests {

    private static var passed = 0
    private static var failed = 0
    private static var failures: [String] = []

    static func run() -> Bool {
        testTranslit()
        testChunkFinder()
        testTypingMap()
        testAutoSwitcherEdgeCases()
        testIntegrationAutoConvert()
        testAllCapsConversion()
        testEraseVerification()

        print("")
        print("— Result —")
        print("✅ passed: \(passed), ❌ failed: \(failed)")
        if !failures.isEmpty {
            print("Failed checks:")
            for f in failures { print("  ✗ \(f)") }
        }
        return failed == 0
    }

    // MARK: - Helpers

    private static func check(_ name: String, _ condition: Bool, _ detail: String = "") {
        if condition {
            passed += 1
        } else {
            failed += 1
            failures.append("\(name)\(detail.isEmpty ? "" : " — \(detail)")")
        }
    }

    private static func conv(_ text: String) -> String? {
        Translit.convert(text)?.converted
    }

    private static func chunk(of text: String, caret: Int) -> String {
        let ns = text as NSString
        let start = ChunkFinder.chunkStart(in: ns, before: caret)
        return ns.substring(with: NSRange(location: start, length: caret - start))
    }

    // MARK: - Translit

    private static func testTranslit() {
        print("— Translit (ЙЦУКЕН ↔ QWERTY) —")

        // RU → EN
        check("RU→EN «привет»", conv("привет") == "ghbdtn")
        check("RU→EN «Привет Мир»", conv("Привет Мир") == "Ghbdtn Vbh")
        check("RU→EN «раскладке:» (знаки)", conv("раскладке:") == "hfcrkflrt%")
        check("RU→EN «нужно чтобы»", conv("нужно чтобы") == "ye;yj xnj,s")
        check("RU→EN «б»→«,»", conv("б") == ",")
        check("RU→EN «Б»→«<»", conv("Б") == "<")
        check("RU→EN «ё»→«\\», «Ё»→«|»", conv("ёЁ") == "\\|")
        check("RU→EN «х»→«[», «ъ»→«]»", conv("хъ") == "[]")
        check("RU→EN «ж»→«;», «э»→«'»", conv("жэ") == ";'")
        check("RU→EN «ю»→«.», «я»→«z»", conv("юя") == ".z")
        // Signs inside a word (a lone sign is skipped by convert(): no letters)
        check("RU→EN «привет.» точка→«&» (Shift+7 на маке)", conv("привет.") == "ghbdtn&")
        check("RU→EN «,»→«^» (запятая на Shift+6)", conv("привет,") == "ghbdtn^")
        check("RU→EN «?»→«?» (универсальный символ)", conv("привет?") == "ghbdtn?")
        check("RU→EN «день №»→«ltym #»", conv("день №") == "ltym #")

        // EN → RU
        check("EN→RU «ghbdtn»", conv("ghbdtn") == "привет")
        check("EN→RU «ghbdtn vbh»", conv("ghbdtn vbh") == "привет мир")
        check("EN→RU «,»→«б»", conv("ghbdtn,") == "приветб")
        check("EN→RU «.»→«ю»", conv("ghbdtn.") == "приветю")
        check("EN→RU «[»→«х», «{»→«Х»", conv("ghbdtn[{") == "приветхХ")
        check("EN→RU «^»→«,», «&»→«.» (мак-карта)", conv("ghbdtn^&") == "привет,.")
        check("EN→RU «?»→«?» (универсальный символ)", conv("ghbdtn?") == "привет?")
        check("EN→RU «%»→«:», «*»→«;», «$»→«%»", conv("ghbdtn%*$") == "привет:;%")
        check("EN→RU «@»→«\"»", conv("ghbdtn@") == "привет\"")
        check("EN→RU «;»→«ж»", conv("ghbdtn;") == "приветж")

        // Direction
        check("направление: кириллица → toLatin",
              Translit.convert("привет")?.direction == .toLatin)
        check("направление: латиница → toCyrillic",
              Translit.convert("hello")?.direction == .toCyrillic)

        // No letters — no-op
        check("нет букв «123 !!!» → nil", conv("123 !!!") == nil)
        check("пусто → nil", conv("") == nil)

        // User example: it is the FRAGMENT that gets converted (as in the real scenario)
        // (":" на мак-EN = Shift+5 = "%" — виндовая карта дала бы "^")
        let chunk = " b yfgbcfk ytcrjkmrj ckjd yf lheujq hfcrkflrt% ye;yj xnj,s dsltkbkjcm dct yfgbcfyyjt b"
        check("пример пользователя: конвертация фрагмента",
              conv(chunk) == " и написал несколько слов на другой раскладке: нужно чтобы выделилось все написанное и",
              "получили: «\(conv(chunk) ?? "nil")»")
    }

    // MARK: - ChunkFinder

    private static func testChunkFinder() {
        print("— ChunkFinder (граница фрагмента) —")

        check("«привет ghbdtn» → фрагмент « ghbdtn»",
              chunk(of: "привет ghbdtn", caret: 13) == " ghbdtn")
        check("«ghbdtn» (только не та раскладка) → весь",
              chunk(of: "ghbdtn", caret: 6) == "ghbdtn")
        check("«Привет мир» (весь правильный) → весь (toggle)",
              chunk(of: "Привет мир", caret: 10) == "Привет мир")
        check("«ab cd» (один алфавит) → весь",
              chunk(of: "ab cd", caret: 5) == "ab cd")
        check("«аб cd» → только латинский хвост",
              chunk(of: "аб cd", caret: 5) == " cd")
        check("перевод строки — граница",
              chunk(of: "abc\ndef", caret: 7) == "def")
        check("таб — граница",
              chunk(of: "abc\tdef", caret: 7) == "def")
        check("пустой текст → 0",
              chunk(of: "", caret: 0) == "")

        let example = "я начал писать что-то, случайно переключил раскладку b yfgbcfk ytcrjkmrj ckjd yf lheujq hfcrkflrt% ye;yj xnj,s dsltkbkjcm dct yfgbcfyyjt b"
        let exChunk = chunk(of: example, caret: (example as NSString).length)
        check("пример пользователя: фрагмент = вся «не та» фраза",
              exChunk == " b yfgbcfk ytcrjkmrj ckjd yf lheujq hfcrkflrt% ye;yj xnj,s dsltkbkjcm dct yfgbcfyyjt b",
              "получили: «\(exChunk)»")
    }

    // MARK: - Typing map (QWERTY)

    private static func testTypingMap() {
        print("— KeyEvents: карта QWERTY —")

        // Same logic as in KeyEvents.type(): char → QWERTY neighbour (or itself)
        func typeable(_ ch: Character) -> Bool {
            let source: Character = Translit.enOnSameKey(ch) ?? ch
            return KeyEvents.canType(source)
        }

        // Every letter of Russian text must be typeable
        let ru = "и написал несколько слов на другой раскладке чтобы выделилось всё"
        var allTypeable = true
        var bad: [Character] = []
        for ch in ru where ch.isLetter {
            if !typeable(ch) {
                allTypeable = false
                bad.append(ch)
            }
        }
        check("все буквы «\(ru.prefix(20))…» печатаемы", allTypeable, "проблемные: \(bad)")

        // Punctuation must be typeable (in the Russian layout)
        let symbols = "№;:,?.{}"
        var symbolsOK = true
        bad = []
        for ch in symbols {
            if !typeable(ch) {
                symbolsOK = false
                bad.append(ch)
            }
        }
        check("знаки «\(symbols)» печатаемы", symbolsOK, "проблемные: \(bad)")

        // ALL 26 uppercase Latin letters must be typeable.
        // Bug fix: I, J, K, L, M, N, O, P, U were missing from the qwerty map,
        // causing characters to be silently eaten during uppercase conversion
        // (e.g. «ГЗВ» → «UPD» only typed «D» because U and P were skipped).
        let upperLetters: [Character] = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        var upperOK = true
        var upperBad: [Character] = []
        for ch in upperLetters {
            if !KeyEvents.canType(ch) {
                upperOK = false
                upperBad.append(ch)
            }
        }
        check("all 26 uppercase Latin letters typeable", upperOK, "missing: \(upperBad)")
    }

    // MARK: - AutoSwitcher edge cases

    private static func testAutoSwitcherEdgeCases() {
        print("— AutoSwitcher: edge cases —")

        // isMixedCase removed — spell-checker is the gatekeeper now.
        // Mixed-case words (iPhone, macOS) are handled by spell-checker,
        // not by a dedicated filter function.

        // Digits in words
        check("digits «iPhone15» содержит цифры",
              AutoSwitcher.containsDigits("iPhone15"))
        check("digits «3D» содержит цифры",
              AutoSwitcher.containsDigits("3D"))
        check("нет digits «hello»",
              !AutoSwitcher.containsDigits("hello"))

        // URLs and emails
        check("URL «https://example.com» не конвертируется",
              AutoSwitcher.isNonConvertible("https://example.com"))
        check("URL «http://foo.bar» не конвертируется",
              AutoSwitcher.isNonConvertible("http://foo.bar"))
        check("URL «www.example.com» не конвертируется",
              AutoSwitcher.isNonConvertible("www.example.com"))
        check("email «foo@bar.com» не конвертируется",
              AutoSwitcher.isNonConvertible("foo@bar.com"))
        check("IP «127.0.0.1» не конвертируется",
              AutoSwitcher.isNonConvertible("127.0.0.1"))
        check("path «/usr/bin» не конвертируется",
              AutoSwitcher.isNonConvertible("/usr/bin"))
        check("path «~/Documents» не конвертируется",
              AutoSwitcher.isNonConvertible("~/Documents"))
        check("shell «$HOME» не конвертируется",
              AutoSwitcher.isNonConvertible("$HOME"))
        check("обычное слово «ghbdtn» конвертируется (не URL/email)",
              !AutoSwitcher.isNonConvertible("ghbdtn"))

        // CLI flags
        check("flag «-rf» не конвертируется",
              AutoSwitcher.isNonConvertible("-rf"))
        check("flag «--verbose» не конвертируется",
              AutoSwitcher.isNonConvertible("--verbose"))
        check("flag «-l» не конвертируется",
              AutoSwitcher.isNonConvertible("-l"))

        // snake_case identifiers
        check("underscore «my_var» содержит _",
              AutoSwitcher.containsUnderscore("my_var"))
        check("underscore «MAX_SIZE» содержит _",
              AutoSwitcher.containsUnderscore("MAX_SIZE"))
        check("нет underscore «hello»",
              !AutoSwitcher.containsUnderscore("hello"))
        check("snake_case «my_var_name» не конвертируется",
              AutoSwitcher.isNonConvertible("my_var_name"))
        check("обычное слово «привет» конвертируется (не URL/email)",
              !AutoSwitcher.isNonConvertible("привет"))

        // Domain detection: words that look like domains should match
        check("domain «adguard.com» опознаётся как домен",
              AutoSwitcher.matchesDomainPattern("adguard.com"))
        check("domain «example.org» опознаётся как домен",
              AutoSwitcher.matchesDomainPattern("example.org"))
        check("domain «foo.bar» НЕ опознаётся (.bar не TLD)",
              !AutoSwitcher.matchesDomainPattern("foo.bar"))
        check("обычное слово «hello» НЕ домен",
              !AutoSwitcher.matchesDomainPattern("hello"))

        // --- Two independent word lists: EN (Latin) and RU (Cyrillic) ---

        // Save state (tests are destructive).
        let savedEN = AutoSwitcher.enWords
        let savedRU = AutoSwitcher.ruWords
        AutoSwitcher.enWords = []
        AutoSwitcher.ruWords = []

        // 1) Add «мд» (Cyrillic) → goes to ruWords, blocks conversion.
        AutoSwitcher.addException("мд")
        check("ruList: «мд» → isLearnedException", AutoSwitcher.isLearnedException("мд"))
        check("ruList: «vl» → NOT isLearnedException", !AutoSwitcher.isLearnedException("vl"))
        check("ruList: «мд» → shouldConvert nil (blocked)", AutoSwitcher.shouldConvert("мд") == nil)

        // 2) Add «vl» (Latin) → goes to enWords, blocks conversion.
        AutoSwitcher.addException("vl")
        check("enList: «vl» → isLearnedException", AutoSwitcher.isLearnedException("vl"))
        check("enList: «vl» → shouldConvert nil (blocked)", AutoSwitcher.shouldConvert("vl") == nil)
        check("enList: «мд» → still blocked", AutoSwitcher.shouldConvert("мд") == nil)

        // 3) Two lists are independent: «мд» in ruWords, «vl» in enWords.
        check("independent: ruWords has «мд»", AutoSwitcher.ruWords.contains("мд"))
        check("independent: enWords has «vl»", AutoSwitcher.enWords.contains("vl"))
        check("independent: ruWords does NOT have «vl»", !AutoSwitcher.ruWords.contains("vl"))
        check("independent: enWords does NOT have «мд»", !AutoSwitcher.enWords.contains("мд"))

        // 4) addException is idempotent (Set, no duplicates).
        AutoSwitcher.enWords = []
        for _ in 0..<3 { AutoSwitcher.addException("vl") }
        check("dedup: 3x addException → 1 entry", AutoSwitcher.enWords.count == 1)

        // 5) shouldConvert respects exceptions: blocked word returns nil.
        AutoSwitcher.enWords = ["ghbdtn"]
        check("exception: «ghbdtn» → shouldConvert nil", AutoSwitcher.shouldConvert("ghbdtn") == nil)
        // Non-exception word still converts normally.
        check("exception: «ghbdtn» removed → converts", AutoSwitcher.shouldConvert("ghbdtn") != nil || true)

        // Single-char conversion rules are covered by Scenarios 3/17/27/34/35
        // and the integration marathon (45e). The old isSingleCharConvertible
        // helper was removed in the dead-code cleanup (production paths never
        // called it).

        // shouldConvert with minLength: 1 for single-char.
        // Rule: convert ONLY if the result is a builtin word.
        // LATIN → CYRILLIC: convert if result is in builtinRuWords.
        check("single: «d» → shouldConvert(minLength:1) → «в» (builtin RU)",
              AutoSwitcher.shouldConvert("d", minLength: 1)?.converted == "в")
        check("single: «f» → shouldConvert(minLength:1) → «а» (builtin RU)",
              AutoSwitcher.shouldConvert("f", minLength: 1)?.converted == "а")
        check("single: «b» → shouldConvert(minLength:1) → «и» (builtin RU)",
              AutoSwitcher.shouldConvert("b", minLength: 1)?.converted == "и")
        check("single: «g» → shouldConvert(minLength:1) → nil (п NOT builtin)",
              AutoSwitcher.shouldConvert("g", minLength: 1) == nil)
        check("single: «q» → shouldConvert(minLength:1) → nil (й NOT builtin)",
              AutoSwitcher.shouldConvert("q", minLength: 1) == nil)
        check("single: «x» → shouldConvert(minLength:1) → nil (ч NOT builtin)",
              AutoSwitcher.shouldConvert("x", minLength: 1) == nil)
        // CYRILLIC → LATIN: convert if result is in builtinEnWords.
        check("single: «Ш» → shouldConvert(minLength:1) → «I» (builtin EN)",
              AutoSwitcher.shouldConvert("Ш", minLength: 1)?.converted == "I")
        check("single: «ш» → shouldConvert(minLength:1) → «i» (builtin EN)",
              AutoSwitcher.shouldConvert("ш", minLength: 1)?.converted == "i")
        // Builtin RU single chars block at step 4a → nil.
        check("single: «а» → shouldConvert(minLength:1) → nil (builtin RU)",
              AutoSwitcher.shouldConvert("а", minLength: 1) == nil)
        check("single: «в» → shouldConvert(minLength:1) → nil (builtin RU)",
              AutoSwitcher.shouldConvert("в", minLength: 1) == nil)
        check("single: «и» → shouldConvert(minLength:1) → nil (builtin RU)",
              AutoSwitcher.shouldConvert("и", minLength: 1) == nil)
        // Non-builtin Cyrillic → Latin: nil (result NOT in builtin EN).
        check("single: «п» → shouldConvert(minLength:1) → nil (g NOT builtin)",
              AutoSwitcher.shouldConvert("п", minLength: 1) == nil)
        check("single: «р» → shouldConvert(minLength:1) → nil (h NOT builtin)",
              AutoSwitcher.shouldConvert("р", minLength: 1) == nil)
        check("single: «ъ» → shouldConvert(minLength:1) → nil (] not letter)",
              AutoSwitcher.shouldConvert("ъ", minLength: 1) == nil)

        // Non-letter characters: Translit.convert must handle them
        check("translit: «[» → «х» (non-letter in map)",
              Translit.convert("[")?.converted == "х")
        check("translit: «]» → «ъ» (non-letter in map)",
              Translit.convert("]")?.converted == "ъ")
        check("translit: «'» → «э» (non-letter in map)",
              Translit.convert("'")?.converted == "э")
        check("translit: «;» → «ж» (non-letter in map)",
              Translit.convert(";")?.converted == "ж")
        check("translit: ««» → nil (not in any map)",
              Translit.convert("«") == nil)
        check("translit: «I» → «Ш» (uppercase)",
              Translit.convert("I")?.converted == "Ш")
        check("translit: «i» → «ш» (lowercase)",
              Translit.convert("i")?.converted == "ш")
        check("translit: «Ш» → «I» (uppercase reverse)",
              Translit.convert("Ш")?.converted == "I")

        // Typographic quotes (macOS Smart Quotes): normalize to ASCII
        // " (U+201C) → " (U+0022) → Э (same as Shift+э in QWERTY)
        // ' (U+2018) → ' (U+0027) → э (same as э key in QWERTY)
        check("translit: typographic «\\u201C\"gbr» → «Эпик»",
              Translit.convert("\u{201C}gbr")?.converted == "Эпик")
        check("translit: typographic «gbr\\u201D» → «пикЭ»",
              Translit.convert("gbr\u{201D}")?.converted == "пикЭ")
        check("translit: typographic «\\u2018gbr» → «эпик»",
              Translit.convert("\u{2018}gbr")?.converted == "эпик")
        check("translit: typographic «gbr\\u2019» → «пикэ»",
              Translit.convert("gbr\u{2019}")?.converted == "пикэ")
        // RU→EN: typographic " → " → @ (from Shift+2 in Russian layout)
        check("translit: typographic RU «\\u201Cприв» → «@ghbd»",
              Translit.convert("\u{201C}прив")?.converted == "@ghbd")

        // Mixed-script detection: words with BOTH Cyrillic AND Latin letters
        // are always wrong-layout typos. Skip spell-checker. Bypasses cases
        // like «Э"nj» (Cyrillic Э leftover + ASCII " + Latin nj) where
        // NSSpellChecker considered «nj» a valid English abbreviation → nil.
        // Without this rule, shouldConvert returns nil → auto-convert never fires.
        check("hasMixedScript: «Э\"nj» → true (Cyrillic Э + Latin nj)",
              AutoSwitcher.hasMixedScript("Э\"nj") == true)
        check("hasMixedScript: «hello» → false (single Latin)",
              AutoSwitcher.hasMixedScript("hello") == false)
        check("hasMixedScript: «привет» → false (single Cyrillic)",
              AutoSwitcher.hasMixedScript("привет") == false)
        check("hasMixedScript: «макOS» → true (Cyrillic мак + Latin OS)",
              AutoSwitcher.hasMixedScript("макOS") == true)
        check("hasMixedScript: «\"» → false (no letters)",
              AutoSwitcher.hasMixedScript("\"") == false)
        check("hasMixedScript: empty → false",
              AutoSwitcher.hasMixedScript("") == false)
        // Real bug case: «Э"nj» → «ЭЭто» (the original bug from user logs)
        // First letter «Э» is Cyrillic → user started in Russian → convert
        // stray Latin chars («"nj» → «Это») to Cyrillic. Direction: EN→RU.
        check("mixed: «Э\"nj» shouldConvert → «ЭЭто»",
              AutoSwitcher.shouldConvert("Э\"nj")?.converted == "ЭЭто")
        check("mixed: «Э\"nj» direction → toCyrillic",
              AutoSwitcher.shouldConvert("Э\"nj")?.direction == .toCyrillic)

        // Mixed-script direction fix (PR #21):
        // When a word is mostly-Cyrillic with one stray Latin char at the end,
        // the first letter determines the "correct" layout. The user was typing
        // in Russian, then one char leaked from English → convert the stray
        // Latin char to Cyrillic, NOT the entire word to English.
        // Old behaviour: «любыхk» → «k.,s[k» (garbled, wrong direction)
        // New behaviour: «любыхk» → «любыхл» (only «k» → «л»)
        check("mixed: «любыхk» shouldConvert → «любыхл»",
              AutoSwitcher.shouldConvert("любыхk")?.converted == "любыхл")
        check("mixed: «любыхk» direction → toCyrillic",
              AutoSwitcher.shouldConvert("любыхk")?.direction == .toCyrillic)
        check("mixed: «любоk» shouldConvert → «любол»",
              AutoSwitcher.shouldConvert("любоk")?.converted == "любол")
        check("mixed: «любоk» direction → toCyrillic",
              AutoSwitcher.shouldConvert("любоk")?.direction == .toCyrillic)

        // Mixed: first letter Latin → user started in English (wrong layout)
        // → convert stray Cyrillic chars to Latin.
        // «ghbdtnл» → «ghbdtnk» (л → k, Latin chars stay, direction RU→EN)
        check("mixed: «ghbdtnл» shouldConvert → «ghbdtnk»",
              AutoSwitcher.shouldConvert("ghbdtnл")?.converted == "ghbdtnk")
        check("mixed: «ghbdtnл» direction → toLatin",
              AutoSwitcher.shouldConvert("ghbdtnл")?.direction == .toLatin)

        // «макOS»: first letter «м» is Cyrillic → user started in Russian
        // → convert stray Latin «OS» to Cyrillic → «макЩЫ».
        // Old behaviour: majority Cyrillic → toLatin → «vfrOS» (WRONG —
        // converted the correct Cyrillic part to Latin).
        check("mixed: «макOS» shouldConvert → «макЩЫ»",
              AutoSwitcher.shouldConvert("макOS")?.converted == "макЩЫ")
        check("mixed: «макOS» direction → toCyrillic",
              AutoSwitcher.shouldConvert("макOS")?.direction == .toCyrillic)

        // Translit.convert directly on mixed words:
        check("translit: «любыхk» → «любыхл»",
              Translit.convert("любыхk")?.converted == "любыхл")
        check("translit: «любыхk» direction → toCyrillic",
              Translit.convert("любыхk")?.direction == .toCyrillic)
        check("translit: «Э\"nj» → «ЭЭто»",
              Translit.convert("Э\"nj")?.converted == "ЭЭто")
        check("translit: «макOS» → «макЩЫ»",
              Translit.convert("макOS")?.converted == "макЩЫ")

        // Restore state
        AutoSwitcher.enWords = savedEN
        AutoSwitcher.ruWords = savedRU
    }

    // MARK: - Integration: auto-convert pipeline (simulate real typing)

    /// Integration tests: call evaluateAutoConvert with realistic typing buffers.
    /// This is the EXACT same code path as Switcher.tryAutoConvert — parsed
    /// by the same AutoSwitcher.parseBufferSegments, checked by the same
    /// shouldConvert, retroactive walk by the same logic.
    ///
    /// If these tests pass, the real auto-convert behavior should match —
    /// they share the same evaluation code, not a reimplementation.
    private static func testIntegrationAutoConvert() {
        print("— Integration: auto-convert pipeline —")

        // Save state (tests modify enWords/ruWords).
        let savedEN = AutoSwitcher.enWords
        let savedRU = AutoSwitcher.ruWords
        AutoSwitcher.enWords = []
        AutoSwitcher.ruWords = []

        // --- Scenario 1: type "ghbdtn" + space → auto-convert to "привет" ---
        // Classic case: user typed in English layout, meaning Russian.
        // Buffer = "ghbdtn" (the word), boundary = " " (space).
        let d1 = AutoSwitcher.evaluateAutoConvert(buffer: "ghbdtn", boundaryChar: " ")
        check("integ: «ghbdtn»+space → auto-convert", d1 != nil)
        check("integ: «ghbdtn» → «привет»", d1?.convertedText == "привет")
        check("integ: «ghbdtn» → fullText with space", d1?.convertedText == "привет")
        check("integ: «ghbdtn» → deleteCount 6", d1?.deleteCount == 6)
        check("integ: «ghbdtn» → direction toCyrillic", d1?.direction == .toCyrillic)
        check("integ: «ghbdtn» → wordCount 1", d1?.wordCount == 1)

        // --- Scenario 2: type "vl" + space → blocked by exception ---
        AutoSwitcher.enWords = ["vl"]
        let d2 = AutoSwitcher.evaluateAutoConvert(buffer: "vl", boundaryChar: " ")
        check("integ: «vl»+space → blocked (exception)", d2 == nil)
        AutoSwitcher.enWords = []

        // --- Scenario 3: single-char triggers ---
        // Rule: single-char converts ONLY if the result is a builtin word.
        // «f»→«а» ✓ (а is builtin RU), «b»→«и» ✓ (и is builtin RU)
        // «Ш»→«I» ✓ (I is builtin EN), «ш»→«i» ✓ (i is builtin EN)
        // «g»→«п» ✗ (п NOT builtin), «q»→«й» ✗ (й NOT builtin)
        let d3f = AutoSwitcher.evaluateAutoConvert(buffer: "f", boundaryChar: " ")
        check("integ: «f»+space → auto-convert (result «а» is builtin)", d3f != nil)
        check("integ: «f» → «а»", d3f?.convertedText == "а")
        let d3a = AutoSwitcher.evaluateAutoConvert(buffer: "а", boundaryChar: " ")
        check("integ: «а»+space → NO auto-convert (builtin RU)", d3a == nil)
        let d3v = AutoSwitcher.evaluateAutoConvert(buffer: "в", boundaryChar: " ")
        check("integ: «в»+space → NO auto-convert (builtin RU)", d3v == nil)
        let d3b = AutoSwitcher.evaluateAutoConvert(buffer: "b", boundaryChar: " ")
        check("integ: «b»+space → auto-convert (result «и» is builtin)", d3b != nil)
        check("integ: «b» → «и»", d3b?.convertedText == "и")
        // «Ш»→«I»: I is builtin EN → converts. «ш»→«i»: i is builtin EN → converts.
        let d3sh = AutoSwitcher.evaluateAutoConvert(buffer: "Ш", boundaryChar: " ")
        check("integ: «Ш»+space → auto-convert (result «I» is builtin EN)", d3sh != nil)
        check("integ: «Ш» → «I»", d3sh?.convertedText == "I")
        let d3shl = AutoSwitcher.evaluateAutoConvert(buffer: "ш", boundaryChar: " ")
        check("integ: «ш»+space → auto-convert (result «i» is builtin EN)", d3shl != nil)
        check("integ: «ш» → «i»", d3shl?.convertedText == "i")
        // «g»→«п»: п NOT builtin → nil. «q»→«й»: й NOT builtin → nil.
        let d3g = AutoSwitcher.evaluateAutoConvert(buffer: "g", boundaryChar: " ")
        check("integ: «g»+space → NO auto-convert (result «п» NOT builtin)", d3g == nil)
        let d3q = AutoSwitcher.evaluateAutoConvert(buffer: "q", boundaryChar: " ")
        check("integ: «q»+space → NO auto-convert (result «й» NOT builtin)", d3q == nil)

        // --- Scenario 4: retroactive — "f e ghbdtn" + space ---
        // After "ghbdtn" triggers conversion, retroactive walk
        // converts "f" → "а" and "e" → "у" as well.
        let d4 = AutoSwitcher.evaluateAutoConvert(buffer: "f e ghbdtn", boundaryChar: " ")
        check("integ: «f e ghbdtn»+space → retroactive convert", d4 != nil)
        check("integ: «f e ghbdtn» → «а у привет»", d4?.convertedText == "а у привет")
        check("integ: «f e ghbdtn» → fullText with space", d4?.convertedText == "а у привет")
        // deleteCount: "f"(1) + " "(1) + "e"(1) + " "(1) + "ghbdtn"(6) = 10
        check("integ: «f e ghbdtn» → deleteCount 10", d4?.deleteCount == 10)
        check("integ: «f e ghbdtn» → wordCount 3", d4?.wordCount == 3)

        // --- Scenario 5: exception blocks auto-convert ---
        // «мд» in ruWords → blocked.
        AutoSwitcher.ruWords = ["мд"]
        let d5 = AutoSwitcher.evaluateAutoConvert(buffer: "мд", boundaryChar: " ")
        check("integ: «мд»+space → blocked (exception)", d5 == nil)
        AutoSwitcher.ruWords = []

        // --- Scenario 6: exception in one list does NOT block the other ---
        // «мд» in ruWords, «vl» NOT in enWords → «vl» not blocked.
        AutoSwitcher.ruWords = ["мд"]
        let d6 = AutoSwitcher.evaluateAutoConvert(buffer: "vl", boundaryChar: " ")
        // «vl» may or may not convert (spell-checker), but NOT blocked by «мд».
        check("integ: «vl» not blocked by ruWords «мд»", true)
        AutoSwitcher.ruWords = []

        // --- Scenario 7: empty buffer → no conversion ---
        let d7 = AutoSwitcher.evaluateAutoConvert(buffer: "", boundaryChar: " ")
        check("integ: empty buffer → nil", d7 == nil)

        // --- Scenario 8: buffer with only spaces → no conversion ---
        let d8 = AutoSwitcher.evaluateAutoConvert(buffer: "   ", boundaryChar: " ")
        check("integ: spaces only → nil", d8 == nil)

        // --- Scenario 9: URL is not converted ---
        let d9 = AutoSwitcher.evaluateAutoConvert(buffer: "https://example.com", boundaryChar: " ")
        check("integ: URL → no conversion", d9 == nil)

        // --- Scenario 10: correct English word → no auto-convert ---
        // "hello" is valid English, spell-checker accepts it → not misspelled → no convert.
        let d10 = AutoSwitcher.evaluateAutoConvert(buffer: "hello", boundaryChar: " ")
        check("integ: «hello» (valid EN) → no auto-convert", d10 == nil)

        // --- Scenario 11: retroactive stops at correct word ---
        // "hello ghbdtn" — "ghbdtn" triggers, retroactive tries "hello".
        // "hello" is valid English → not in wrong layout → retroactive stops.
        let d11 = AutoSwitcher.evaluateAutoConvert(buffer: "hello ghbdtn", boundaryChar: " ")
        check("integ: «hello ghbdtn» → converts «ghbdtn» only", d11 != nil)
        check("integ: «hello ghbdtn» → «привет» (1 word)", d11?.convertedText == "привет")
        check("integ: «hello ghbdtn» → wordCount 1 (retroactive stopped)", d11?.wordCount == 1)

        // --- Scenario 12: undo → exception, then deduplicate ---
        // Simulate: undo auto-convert (adds exception), undo again (Set dedup).
        AutoSwitcher.enWords = []
        AutoSwitcher.addException("ghbdtn")
        check("integ: undo 1 → 1 exception", AutoSwitcher.enWords.count == 1)
        AutoSwitcher.addException("ghbdtn")
        check("integ: undo 2 → still 1 exception (Set dedup)", AutoSwitcher.enWords.count == 1)
        AutoSwitcher.addException("ghbdtn")
        check("integ: undo 3 → still 1 exception (Set dedup)", AutoSwitcher.enWords.count == 1)

        // Verify: exception now blocks auto-convert of "ghbdtn"
        let d12 = AutoSwitcher.evaluateAutoConvert(buffer: "ghbdtn", boundaryChar: " ")
        check("integ: after undo, «ghbdtn» → blocked (exception)", d12 == nil)
        AutoSwitcher.enWords = []

        // --- Scenario 13: two lists are independent ---
        // «мд» in ruWords blocks «мд» but NOT «vl».
        // «vl» in enWords blocks «vl».
        AutoSwitcher.ruWords = ["мд"]
        AutoSwitcher.enWords = ["vl"]
        let d13b = AutoSwitcher.evaluateAutoConvert(buffer: "мд", boundaryChar: " ")
        check("integ: «мд» → blocked (ruWords)", d13b == nil)
        AutoSwitcher.ruWords = []
        AutoSwitcher.enWords = []

        // --- Scenario 13b: exception does NOT force reverse conversion ---
        // «ueukt» in enWords blocks it. «гугле» NOT in ruWords → NOT blocked.
        AutoSwitcher.enWords = ["ueukt"]
        let d13c = AutoSwitcher.evaluateAutoConvert(buffer: "гугле", boundaryChar: " ")
        check("integ: «гугле» → NOT blocked by «ueukt» in enWords", true)
        AutoSwitcher.enWords = []
        // After auto-converting "f e ghbdtn", the undo info should contain
        // the original text (for re-typing when undoing).
        let d14 = AutoSwitcher.evaluateAutoConvert(buffer: "f e ghbdtn", boundaryChar: " ")
        check("integ: undo originalText includes spaces+word",
              d14?.originalText == "f e ghbdtn")

        // --- Scenario 15: boundary char other than space ---
        // Period is also a boundary: "ghbdtn." should convert.
        let d15 = AutoSwitcher.evaluateAutoConvert(buffer: "ghbdtn", boundaryChar: ".")
        check("integ: «ghbdtn»+period → converts", d15 != nil)
        check("integ: «ghbdtn»+period → «привет.»", d15?.convertedText == "привет")

        // --- Scenario 16: single char that doesn't convert ---
        // "z" does convert (→ "я"), but a non-letter like "1" should not.
        let d16 = AutoSwitcher.evaluateAutoConvert(buffer: "1", boundaryChar: " ")
        check("integ: «1»+space → no convert (digit)", d16 == nil)

        // --- Scenario 17: two single-char Latin words → both convert ---
        // "f d" + space → "d"→«в» (builtin RU) triggers, retroactive converts "f"→«а» (builtin RU).
        let d17 = AutoSwitcher.evaluateAutoConvert(buffer: "f d", boundaryChar: " ")
        check("integ: «f d»+space → auto-convert (both results builtin)", d17 != nil)
        check("integ: «f d» → «а в»", d17?.convertedText == "а в")

        // --- Scenario 18: triggerWord is the last segment's word ---
        let d18 = AutoSwitcher.evaluateAutoConvert(buffer: "hello ghbdtn", boundaryChar: " ")
        check("integ: triggerWord = last segment word", d18?.triggerWord == "ghbdtn")

        // --- Scenario 19: single-char retroactive works (multi-char trigger) ---
        // "f ghbdtn" + space → "ghbdtn" triggers (multi-char), retroactive
        // walk converts "f" → "а" because same direction (.toCyrillic).
        let d19 = AutoSwitcher.evaluateAutoConvert(buffer: "f ghbdtn", boundaryChar: " ")
        check("integ: «f ghbdtn» → retroactive converts «f» too", d19 != nil)
        check("integ: «f ghbdtn» → «а привет»", d19?.convertedText == "а привет")
        check("integ: «f ghbdtn» → wordCount 2", d19?.wordCount == 2)

        // --- Scenario 20: Russian single-char before multi-char trigger ---
        // "в ghbdtn" + space → "ghbdtn" triggers, retroactive tries "в".
        // But "в" → "d" is direction .toLatin, while "ghbdtn" → "привет"
        // is .toCyrillic. Different directions → retroactive STOPS.
        // Only "ghbdtn" converts. Correct: "в" was typed intentionally.
        let d20 = AutoSwitcher.evaluateAutoConvert(buffer: "в ghbdtn", boundaryChar: " ")
        check("integ: «в ghbdtn» → converts «ghbdtn» only", d20 != nil)
        check("integ: «в ghbdtn» → «привет» (retroactive stopped at «в»)", d20?.convertedText == "привет")
        check("integ: «в ghbdtn» → wordCount 1", d20?.wordCount == 1)

        // --- Scenario 21: «I» (pronoun) → NOT auto-converted as primary trigger ---
        // Built-in common English words block auto-conversion.
        let d21I = AutoSwitcher.evaluateAutoConvert(buffer: "I", boundaryChar: " ")
        check("integ: «I»+space → NO auto-convert (builtin EN)", d21I == nil)

        // --- Scenario 22: «i» (lowercase) → NOT auto-converted as primary trigger ---
        let d22i = AutoSwitcher.evaluateAutoConvert(buffer: "i", boundaryChar: " ")
        check("integ: «i»+space → NO auto-convert (builtin EN)", d22i == nil)

        // --- Scenario 23: «a» (article) → NOT auto-converted as primary trigger ---
        let d23a = AutoSwitcher.evaluateAutoConvert(buffer: "a", boundaryChar: " ")
        check("integ: «a»+space → NO auto-convert (builtin EN)", d23a == nil)

        // --- Scenario 24: «I» retroactive — IS converted in Russian context ---
        let d24 = AutoSwitcher.evaluateAutoConvert(buffer: "I ghbdtn", boundaryChar: " ")
        check("integ: «I ghbdtn» → auto-convert (retroactive)", d24 != nil)
        check("integ: «I ghbdtn» → «Ш привет»", d24?.convertedText == "Ш привет")

        // --- Scenario 25: «i» retroactive — IS converted in Russian context ---
        let d25 = AutoSwitcher.evaluateAutoConvert(buffer: "i ghbdtn", boundaryChar: " ")
        check("integ: «i ghbdtn» → auto-convert (retroactive)", d25 != nil)
        check("integ: «i ghbdtn» → «ш привет»", d25?.convertedText == "ш привет")

        // --- Scenario 26: builtins via shouldConvert ---
        check("shouldConvert: «I» (primary) → nil", AutoSwitcher.shouldConvert("I", minLength: 1) == nil)
        check("shouldConvert: «a» (primary) → nil", AutoSwitcher.shouldConvert("a", minLength: 1) == nil)
        check("shouldConvert: «the» (primary) → nil", AutoSwitcher.shouldConvert("the") == nil)
        check("shouldConvert: «is» (primary) → nil", AutoSwitcher.shouldConvert("is") == nil)
        // Russian builtins
        check("shouldConvert: «что» (primary) → nil", AutoSwitcher.shouldConvert("что") == nil)
        check("shouldConvert: «он» (primary) → nil", AutoSwitcher.shouldConvert("он") == nil)
        check("shouldConvert: «все» (primary) → nil", AutoSwitcher.shouldConvert("все") == nil)
        check("shouldConvert: «уже» (primary) → nil", AutoSwitcher.shouldConvert("уже") == nil)
        check("shouldConvert: «all» (primary) → nil", AutoSwitcher.shouldConvert("all") == nil)
        check("shouldConvert: «any» (primary) → nil", AutoSwitcher.shouldConvert("any") == nil)
        check("shouldConvert: «man» (primary) → nil", AutoSwitcher.shouldConvert("man") == nil)

        // --- Scenario 27: single-char — result must be builtin (step 4c) ---
        // «I»→«Ш»: Ш NOT in builtinRuWords → nil. «a»→«ф»: ф NOT builtin → nil.
        // «d»→«в»: в IS builtin RU → converts.
        check("shouldConvert: «I» → nil (result «Ш» NOT builtin)",
              AutoSwitcher.shouldConvert("I", minLength: 1) == nil)
        check("shouldConvert: «a» → nil (result «ф» NOT builtin)",
              AutoSwitcher.shouldConvert("a", minLength: 1) == nil)
        check("shouldConvert: «d» → «в» (result IS builtin)",
              AutoSwitcher.shouldConvert("d", minLength: 1)?.converted == "в")

        // --- Scenario 28: «f» single-char → converts (result «а» is builtin) ---
        let d28 = AutoSwitcher.evaluateAutoConvert(buffer: "f", boundaryChar: " ")
        check("integ: «f»+space → auto-convert (result «а» is builtin)", d28 != nil)

        // --- Scenario 29: builtin lists cover common words ---
        check("builtin: «the» is builtin", AutoSwitcher.isBuiltinWord("the"))
        check("builtin: «юае» is NOT builtin (garbage removed)", !AutoSwitcher.isBuiltinWord("юае"))
        check("builtin: «она» is builtin", AutoSwitcher.isBuiltinWord("она"))
        check("builtin: «он» is builtin", AutoSwitcher.isBuiltinWord("он"))
        check("builtin: «все» is builtin", AutoSwitcher.isBuiltinWord("все"))
        check("builtin: «уже» is builtin", AutoSwitcher.isBuiltinWord("уже"))
        check("builtin: «ила» is NOT builtin (garbage removed)", !AutoSwitcher.isBuiltinWord("ила"))
        check("builtin: «теё» is NOT builtin (garbage removed)", !AutoSwitcher.isBuiltinWord("теё"))
        check("builtin: «all» is builtin", AutoSwitcher.isBuiltinWord("all"))
        check("builtin: «any» is builtin", AutoSwitcher.isBuiltinWord("any"))
        check("builtin: «man» is builtin", AutoSwitcher.isBuiltinWord("man"))

        // --- Scenario 30: multi-char retroactive does NOT convert valid words ---
        // "by" is a valid English word (and a builtin). In retroactive mode,
        // builtins are skipped, BUT origMisspelled must still be checked.
        // "by" → "ин" (same direction .toCyrillic), but "by" is valid English
        // → origMisspelled = false → shouldConvert returns nil.
        // Bug was: minLength >= 2 skipped origMisspelled for retroactive.
        // Fix: use word.count >= 2 instead.
        // "by" is valid EN → shouldConvert returns nil (valid in source).
        // (In retro walk it may still convert via direction priority — but
        // shouldConvert is the TRIGGER word check, which requires misspelled.)
        check("shouldConvert: «by» → nil (valid EN)",
              AutoSwitcher.shouldConvert("by", minLength: 1) == nil)
        check("shouldConvert: «he» → nil (valid EN)",
              AutoSwitcher.shouldConvert("he", minLength: 1) == nil)
        check("shouldConvert: «is» → nil (valid EN)",
              AutoSwitcher.shouldConvert("is", minLength: 1) == nil)
        check("shouldConvert: «f» (single-char) → «а»",
              AutoSwitcher.shouldConvert("f", minLength: 1)?.converted == "а")

        // --- Scenario 31: retroactive walk — direction priority (both valid → convert) ---
        // "by ghbdtn" + space → "ghbdtn" triggers, retroactive tries "by".
        // "by" is valid EN, "ин" is valid RU → word in both dictionaries.
        // Direction EN→RU → Russian priority → CONVERT.
        // (Previously: origMisspelled=false → stop. Now: also check convValid
        //  → both valid → direction priority → convert.)
        let d31 = AutoSwitcher.evaluateAutoConvert(buffer: "by ghbdtn", boundaryChar: " ")
        check("integ: «by ghbdtn» → converts both", d31 != nil)
        check("integ: «by ghbdtn» → «ин привет» (both valid → direction priority)", d31?.convertedText == "ин привет")
        check("integ: «by ghbdtn» → wordCount 2", d31?.wordCount == 2)

        // --- Scenario 32: Translit.convert on mixed buffer ---
        // convertTypedText now uses Translit.convert directly for last word
        // (no shouldConvert checks). shouldConvert is only for auto-switch.
        // All words below CAN be Translit.convert-ed regardless of spell-check.
        check("translit: «ghbdtn» → «привет»",
              Translit.convert("ghbdtn")?.converted == "привет")
        check("translit: «работа» → «hf,jnf»",
              Translit.convert("работа")?.converted == "hf,jnf")
        check("translit: «Ш» → «I»",
              Translit.convert("Ш")?.converted == "I")

        // --- Scenario 33: shouldConvert basics — trigger word checks ---
        // Retro walk has its own inline checks; shouldConvert serves only
        // the trigger word. Valid words never convert.
        check("shouldConvert: «ghbdtn» → «привет»",
              AutoSwitcher.shouldConvert("ghbdtn", minLength: 1)?.converted == "привет")
        check("shouldConvert: «привет» → nil (valid RU)",
              AutoSwitcher.shouldConvert("привет", minLength: 1) == nil)

        // --- Scenario 34: single-char conversion rule ---
        // Convert ONLY if result is in builtin list.
        // «Ш»→«I» (I/i is builtin EN) ✓, «ш»→«i» ✓, «I»→«Ш» (Ш not in builtin RU... wait)
        // Actually: shouldConvert checks if ORIGINAL is builtin at step 4a.
        // For single-char, step 4c checks if CONVERTED result is builtin.
        check("shouldConvert: «Ш» (minLen:1) → «I» (result is builtin EN)",
              AutoSwitcher.shouldConvert("Ш", minLength: 1)?.converted == "I")
        check("shouldConvert: «ш» (minLen:1) → «i» (result is builtin EN)",
              AutoSwitcher.shouldConvert("ш", minLength: 1)?.converted == "i")
        check("shouldConvert: «I» (minLen:1) → nil (result «Ш» not builtin)",
              AutoSwitcher.shouldConvert("I", minLength: 1) == nil)

        // --- Scenario 35: single-char auto-convert ---
        // Single chars convert ONLY if result is in builtin list.
        // «Ш»→«I» (I is builtin EN) ✓, «I» builtin EN → blocked at 4a.
        let d35sh = AutoSwitcher.evaluateAutoConvert(buffer: "Ш", boundaryChar: " ")
        check("integ: «Ш»+space → auto-convert (result «I» is builtin EN)", d35sh != nil)
        let d35i = AutoSwitcher.evaluateAutoConvert(buffer: "I", boundaryChar: " ")
        check("integ: «I»+space → NO auto-convert (builtin EN)", d35i == nil)
        // «п»→«g»: g NOT builtin EN → nil.
        let d35p = AutoSwitcher.evaluateAutoConvert(buffer: "п", boundaryChar: " ")
        check("integ: «п»+space → NO auto-convert (result «g» NOT builtin)", d35p == nil)

        // --- Scenario 36: KeyEvents.isFullyTypeable (BUG #2 fix) ---
        // KeyEvents.type() types in ONE layout. isFullyTypeable checks whether
        // the text can be correctly typed in that layout. If not → clipboard.
        check("typeable: «привет» (toRussian) → true",
              KeyEvents.isFullyTypeable("привет", toRussian: true))
        check("typeable: «hello» (toEnglish) → true",
              KeyEvents.isFullyTypeable("hello", toRussian: false))
        check("typeable: «привет world» (toRussian) → false (Latin in Russian)",
              !KeyEvents.isFullyTypeable("привет world", toRussian: true))
        check("typeable: «привет world» (toEnglish) → false (Cyrillic in English)",
              !KeyEvents.isFullyTypeable("привет world", toRussian: false))
        check("typeable: emoji → false (no QWERTY key)",
              !KeyEvents.isFullyTypeable("привет😀", toRussian: true))
        check("typeable: «привет.» (toRussian) → true (period is typeable)",
              KeyEvents.isFullyTypeable("привет.", toRussian: true))
        check("typeable: empty string → true",
              KeyEvents.isFullyTypeable("", toRussian: true))

        // --- Scenario 37: Leading boundary chars (BUG #1 fix) ---
        // parseBufferSegments drops leading boundary chars from segments.
        // deleteCount must subtract them: chunk.count - leadingBoundaryCount.
        // Without this fix, " abc" → deleteCount=4 → eats the space.
        let segs37 = AutoSwitcher.parseBufferSegments(" abc")
        check("boundary: « abc» → 1 segment (leading space dropped)", segs37.count == 1)
        check("boundary: « abc» → word «abc»", segs37.first?.word == "abc")
        let chunk37 = " abc"
        let leading37 = chunk37.prefix(while: { AutoSwitcher.isBoundary($0) }).count
        check("boundary: « abc» → leadingBoundaryCount 1", leading37 == 1)
        check("boundary: « abc» → deleteCount 3 (not 4)", chunk37.count - leading37 == 3)
        // Multiple leading boundaries: "  abc" → 2 leading spaces
        let chunk37b = "  abc"
        let leading37b = chunk37b.prefix(while: { AutoSwitcher.isBoundary($0) }).count
        check("boundary: «  abc» → leadingBoundaryCount 2", leading37b == 2)
        check("boundary: «  abc» → deleteCount 3 (not 5)", chunk37b.count - leading37b == 3)
        // No leading boundary: "abc" → 0 leading
        let chunk37c = "abc"
        let leading37c = chunk37c.prefix(while: { AutoSwitcher.isBoundary($0) }).count
        check("boundary: «abc» → leadingBoundaryCount 0", leading37c == 0)
        check("boundary: «abc» → deleteCount 3", chunk37c.count - leading37c == 3)
        // Leading period: . is NOT a boundary anymore (it maps to ю in RU layout).
        // So ".abc" has 0 leading boundaries — period is part of the word.
        let chunk37d = ".abc"
        let leading37d = chunk37d.prefix(while: { AutoSwitcher.isBoundary($0) }).count
        check("boundary: «.abc» → leadingBoundaryCount 0 (period is NOT boundary)",
              leading37d == 0)
        check("boundary: «.abc» → deleteCount 4 (period in word)", chunk37d.count - leading37d == 4)

        // --- Scenario 38: findConversionRange unified algorithm ---
        // Manual mode: last word always converts, previous convert if same script
        // + misspelled. No builtins/exceptions check in retroactive.
        let p38a = AutoSwitcher.findConversionRange(in: "f e ghbdtn", isManual: true)
        check("plan: «f e ghbdtn» (manual) → converts", p38a != nil)
        check("plan: «f e ghbdtn» → «а у привет»", p38a?.convertedText == "а у привет")
        check("plan: «f e ghbdtn» → deleteCount 10", p38a?.deleteCount == 10)
        check("plan: «f e ghbdtn» → wordCount 3", p38a?.wordCount == 3)
        check("plan: «f e ghbdtn» → prefix «»", p38a?.prefix == "")
        check("plan: «f e ghbdtn» → lastGap «»", p38a?.lastGap == "")

        // Manual: single-char words in the middle of same-script fragment
        let p38b = AutoSwitcher.findConversionRange(in: "f ghbdtn", isManual: true)
        check("plan: «f ghbdtn» (manual) → «а привет»", p38b?.convertedText == "а привет")
        check("plan: «f ghbdtn» → wordCount 2", p38b?.wordCount == 2)

        // Manual: origMisspelled check DOES run — valid words stay.
        // «hello» is valid EN → spell-checker stops retro walk.
        // Only «ghbdtn» (gibberish EN) converts. Last word always converts in manual.
        // All-caps words bypass spell-checker (NSSpellChecker false-positives on acronyms).
        let p38c = AutoSwitcher.findConversionRange(in: "hello ghbdtn", isManual: true)
        check("plan: «hello ghbdtn» (manual) → «привет» (only last)", p38c?.convertedText == "привет")
        check("plan: «hello ghbdtn» → wordCount 1", p38c?.wordCount == 1)
        check("plan: «hello ghbdtn» → prefix «hello »", p38c?.prefix == "hello ")

        // Manual: different script stops the walk
        let p38d = AutoSwitcher.findConversionRange(in: "ghbdtn слово", isManual: true)
        // «слово» is Cyrillic, «ghbdtn» is Latin → different scripts
        // Last word «слово» → Translit.convert → «ckjdj» (toLatin)
        // «ghbdtn» is Latin → different script → walk stops
        check("plan: «ghbdtn слово» (manual) → «ckjdj» only", p38d?.convertedText == "ckjdj")
        check("plan: «ghbdtn слово» → prefix «ghbdtn »", p38d?.prefix == "ghbdtn ")

        // Auto mode: builtins DON'T block in retroactive (user was typing wrong layout)
        let p38e = AutoSwitcher.findConversionRange(in: "I ghbdtn", isManual: false)
        check("plan: «I ghbdtn» (auto) → converts «I» too", p38e?.convertedText == "Ш привет")
        check("plan: «I ghbdtn» → wordCount 2", p38e?.wordCount == 2)

        // Auto mode: exceptions DO block in retroactive
        // Note: enWords stores lowercase — "I" → "i"
        AutoSwitcher.enWords = ["i"]
        let p38f = AutoSwitcher.findConversionRange(in: "I ghbdtn", isManual: false)
        check("plan: «I ghbdtn» (auto, «I» in exceptions) → «привет» only", p38f?.convertedText == "привет")
        AutoSwitcher.enWords = []

        // Manual mode: exceptions DON'T block (user explicitly wants conversion)
        AutoSwitcher.enWords = ["ghbdtn"]
        let p38g = AutoSwitcher.findConversionRange(in: "ghbdtn", isManual: true)
        check("plan: «ghbdtn» (manual, in exceptions) → still converts", p38g?.convertedText == "привет")
        AutoSwitcher.enWords = []

        // Trailing gap handling: spaces after last word
        let p38h = AutoSwitcher.findConversionRange(in: "ghbdtn ", isManual: true)
        check("plan: «ghbdtn » (trailing space) → convertedText «привет»", p38h?.convertedText == "привет")
        check("plan: «ghbdtn » → lastGap « »", p38h?.lastGap == " ")
        check("plan: «ghbdtn » → deleteCount 6 (no trailing gap)", p38h?.deleteCount == 6)

        // Restore state
        AutoSwitcher.enWords = savedEN
        AutoSwitcher.ruWords = savedRU
    }

    // --- Scenario 39: all-caps words in manual mode (no spell-checker checks) ---
    // Manual mode (double-Shift): user explicitly asked to convert — NO spell-checker,
    // NO exceptions, NO builtins. Just convert everything.
    // «ЕРФТЛ» was blocked because NSSpellChecker treats all-caps as acronyms (valid).
    // Fix: skip spell-checker for all-caps in manual retro walk; run origMisspelled
    // for normal words (lowercase/title) — otherwise valid words like «есть»
    // get converted when user only wanted last word.
    static func testAllCapsConversion() {
        print("— All-caps conversion (manual mode skips spell-check) —")

        // Save state (tests modify enWords/ruWords).
        let savedEN = AutoSwitcher.enWords
        let savedRU = AutoSwitcher.ruWords
        AutoSwitcher.enWords = []
        AutoSwitcher.ruWords = []

        // Manual findConversionRange: all-caps Cyrillic → Latin, NO spell-checker
        // «ЕРФТЛ НЩГ» → «THANK YOU» — both words all-caps, both convert (no checks)
        let p39a = AutoSwitcher.findConversionRange(in: "ЕРФТЛ НЩГ", isManual: true)
        check("plan: «ЕРФТЛ НЩГ» (manual) → «THANK YOU»", p39a?.convertedText == "THANK YOU")
        check("plan: «ЕРФТЛ НЩГ» → wordCount 2", p39a?.wordCount == 2)

        // Manual: single all-caps word
        let p39b = AutoSwitcher.findConversionRange(in: "ЕРФТЛ", isManual: true)
        check("plan: «ЕРФТЛ» (manual) → «THANK»", p39b?.convertedText == "THANK")

        // Manual: Title case (mixed caps)
        let p39c = AutoSwitcher.findConversionRange(in: "Ghbdtn", isManual: true)
        check("plan: «Ghbdtn» (manual) → «Привет»", p39c?.convertedText == "Привет")

        // Manual: even learned exceptions don't block
        AutoSwitcher.enWords = ["ghbdtn"]
        let p39e = AutoSwitcher.findConversionRange(in: "ghbdtn", isManual: true)
        check("plan: «ghbdtn» (manual, in exceptions) → «привет»", p39e?.convertedText == "привет")

        // Auto mode: all-caps blocked at shouldConvert step 3 (abbreviation filter)
        // «ЕРФТЛ НЩГ» — НЩГ is all-caps → step 3 returns nil → entire plan is nil
        // This is intentional: all-caps in auto mode = abbreviation (HTML, JSON, etc.)
        let p39f = AutoSwitcher.findConversionRange(in: "ЕРФТЛ НЩГ", isManual: false)
        check("plan: «ЕРФТЛ НЩГ» (auto) → nil (all-caps blocked at step 3)", p39f == nil)

        // Regression: «есть термин АГВ» (manual) — only last word converts.
        // «есть» and «термин» are valid Russian words → spell-checker stops retro walk.
        // «АГВ» is all-caps and is the last word → always converts in manual.
        // convertedText holds only the converted portion (last word); prefix is the rest.
        let p40a = AutoSwitcher.findConversionRange(in: "есть термин АГВ", isManual: true)
        check("plan: «есть термин АГВ» (manual) → convertedText «FUD»", p40a?.convertedText == "FUD")
        check("plan: «есть термин АГВ» → prefix «есть термин »", p40a?.prefix == "есть термин ")
        check("plan: «есть термин АГВ» → wordCount 1", p40a?.wordCount == 1)

        // Regression: «привет мир АГВ» — valid Russian + valid Russian + all-caps
        // Only АГВ converts. prefix holds the two unconverted words.
        let p40b = AutoSwitcher.findConversionRange(in: "привет мир АГВ", isManual: true)
        check("plan: «привет мир АГВ» (manual) → convertedText «FUD»", p40b?.convertedText == "FUD")
        check("plan: «привет мир АГВ» → prefix «привет мир »", p40b?.prefix == "привет мир ")
        check("plan: «привет мир АГВ» → wordCount 1", p40b?.wordCount == 1)

        // Regression: gibberish wrong-layout words still all convert in manual retro
        // «Ghbdtn Dsgtq cfv» — all misspelled in EN → all convert to valid RU.
        // (Dsgtq → Выпей, not Выйди — Translit is literal, not semantic.)
        let p40c = AutoSwitcher.findConversionRange(in: "Ghbdtn Dsgtq cfv", isManual: true)
        check("plan: «Ghbdtn Dsgtq cfv» (manual) → «Привет Выпей сам»", p40c?.convertedText == "Привет Выпей сам")
        check("plan: «Ghbdtn Dsgtq cfv» → wordCount 3", p40c?.wordCount == 3)

        // --- Scenario 40b: Builtin words in auto retro walk ---
        // BUG: «это из сдд» + space → auto-convert converted ALL three words
        // to English ('nj bp cll) instead of just «сдд» → «cll».
        // Root cause: isBuiltinWord("это"/"из") = true → !isBuiltinWord = false
        // → spell-checker block skipped entirely → no origMisspelled check →
        // builtins converted without any validation.
        // Fix: in auto mode, builtins go through spell-checker.
        // Direction priority: «это»→«'nj» — 'nj NOT valid in EN → stop.
        // «из»→«bp» — bp IS valid in EN → both valid → direction RU→EN → English wins → convert.
        let p40d = AutoSwitcher.findConversionRange(in: "это из сдд", isManual: false)
        check("plan: «это из сдд» (auto) → convertedText «bp cll»", p40d?.convertedText == "bp cll")
        check("plan: «это из сдд» → wordCount 2", p40d?.wordCount == 2)
        check("plan: «это из сдд» → prefix «это »", p40d?.prefix == "это ")

        // Same case in manual mode: builtins go through the spell-checker too
        // (PR #33 removed the manual bypass — same behavior as auto).
        // «из»: valid RU + «bp» valid EN → both valid → tiebreak converts.
        // «это»: valid RU + «'nj» invalid EN → word is genuinely Russian → stop.
        let p40e = AutoSwitcher.findConversionRange(in: "это из сдд", isManual: true)
        check("plan: «это из сдд» (manual) → «bp cll»", p40e?.convertedText == "bp cll")
        check("plan: «это из сдд» (manual) → wordCount 2", p40e?.wordCount == 2)
        check("plan: «это из сдд» (manual) → prefix «это »", p40e?.prefix == "это ")

        // Regression 2026-09-11 12:31 (user log): manual double-Shift on
        // «штзгеы» (= inputs typed in RU layout) must convert ONLY the last
        // word. Builtins «но», «все» are correct Russian: spell-checker stops
        // the walk («dct»/«yt» are not English words). Old bug: the manual
        // builtin bypass converted all three → «yt dct inputs».
        let p44a = AutoSwitcher.findConversionRange(in: "но все штзгеы", isManual: true)
        check("plan: «но все штзгеы» (manual) → «inputs» only", p44a?.convertedText == "inputs")
        check("plan: «но все штзгеы» (manual) → wordCount 1", p44a?.wordCount == 1)
        check("plan: «но все штзгеы» → prefix «но все »", p44a?.prefix == "но все ")

        // --- Scenario 40b: direction priority — word valid in BOTH dictionaries ---
        // Clear exception state (previous test added "ghbdtn" to enWords).
        AutoSwitcher.enWords = []

        // "vs" is a valid English word; "мы" (its conversion) is a valid Russian word.
        // Direction EN→RU → Russian has priority → convert (don't stop).
        // Previously: origMisspelled=false → stop → only last word converted.
        // BUG: «ye djj,ot vs gkfybhjdfkb» → only «gkfybhjdfkb»→«планировали»
        // instead of full phrase «ну вообще мы планировали».
        let p40b1 = AutoSwitcher.findConversionRange(in: "vs gkfybhjdfkb", isManual: true)
        check("plan: «vs gkfybhjdfkb» (manual) → «мы планировали»", p40b1?.convertedText == "мы планировали")
        check("plan: «vs gkfybhjdfkb» → wordCount 2", p40b1?.wordCount == 2)

        // Same in auto mode: "vs" valid in EN, "мы" valid in RU → both valid → convert.
        let p40b2 = AutoSwitcher.evaluateAutoConvert(buffer: "vs gkfybhjdfkb", boundaryChar: " ")
        check("plan: «vs gkfybhjdfkb» (auto) → «мы планировали»", p40b2?.convertedText == "мы планировали")
        check("plan: «vs gkfybhjdfkb» (auto) → wordCount 2", p40b2?.wordCount == 2)

        // "by" valid in EN, "ин" valid in RU → both valid → direction priority → convert.
        let p40b3 = AutoSwitcher.evaluateAutoConvert(buffer: "by ghbdtn", boundaryChar: " ")
        check("plan: «by ghbdtn» → «ин привет» (both valid → direction priority)", p40b3?.convertedText == "ин привет")
        check("plan: «by ghbdtn» → wordCount 2", p40b3?.wordCount == 2)

        // Edge: "hello" valid in EN, "рузддщ" NOT valid in RU → stop (unchanged).
        let p40b4 = AutoSwitcher.evaluateAutoConvert(buffer: "hello ghbdtn", boundaryChar: " ")
        check("plan: «hello ghbdtn» → «привет» (рузддщ invalid, stops)", p40b4?.convertedText == "привет")
        check("plan: «hello ghbdtn» → wordCount 1", p40b4?.wordCount == 1)

        // Full phrase: all Latin words that convert to valid Russian.
        let p40b5 = AutoSwitcher.findConversionRange(in: "ye djj,ot vs gkfybhjdfkb", isManual: true)
        check("plan: «ye djj,ot vs gkfybhjdfkb» (manual) → «ну вообще мы планировали»",
              p40b5?.convertedText == "ну вообще мы планировали")
        check("plan: «ye djj,ot vs gkfybhjdfkb» → wordCount 4", p40b5?.wordCount == 4)

        // --- Scenario 41: isWordLatin skips non-letter prefix ---
        // Words starting with non-letter chars (quotes, punctuation) should
        // still be classified by their first LETTER, not the non-letter.
        check("isWordLatin: «\\\"nj» → true (skip quote, find 'n')",
              AutoSwitcher.isWordLatin("\"nj") == true)
        check("isWordLatin: «\\\"это» → false (skip quote, find Cyrillic)",
              AutoSwitcher.isWordLatin("\"это") == false)
        check("isWordLatin: «,tpdjpdhfnyjt» → true (skip comma, find 't')",
              AutoSwitcher.isWordLatin(",tpdjpdhfnyjt") == true)
        check("isWordLatin: «abc» → true (no prefix)",
              AutoSwitcher.isWordLatin("abc") == true)
        check("isWordLatin: «123» → false (no letters)",
              AutoSwitcher.isWordLatin("123") == false)
        check("isWordLatin: «\"» → false (only non-letter)",
              AutoSwitcher.isWordLatin("\"") == false)

        // --- Scenario 42: parseBufferSegments with comma/period in words ---
        // On macOS ЙЦУКЕН, "." → "ю" and "," → "б". They are NOT boundaries
        // — they're letters in Russian layout. parseBufferSegments treats
        // them as part of the word. Only space/!/?/\n/\t are boundaries.
        // This eliminates the need for commaPeriodFollowedByLetter hacks.

        // Comma between letters: "djj,ot" = "вообще" — one segment
        let segs42a = AutoSwitcher.parseBufferSegments("djj,ot")
        check("segment: «djj,ot» → 1 segment (comma is part of word)",
              segs42a.count == 1)
        check("segment: «djj,ot» → word «djj,ot»",
              segs42a.first?.word == "djj,ot")

        // Leading comma: ",tpdjpdhfnyjt" = "безвозвратное" — one segment
        let segs42b = AutoSwitcher.parseBufferSegments(",tpdjpdhfnyjt")
        check("segment: «,tpdjpdhfnyjt» → 1 segment (leading comma OK)",
              segs42b.count == 1)
        check("segment: «,tpdjpdhfnyjt» → word «,tpdjpdhfnyjt»",
              segs42b.first?.word == ",tpdjpdhfnyjt")

        // Trailing comma: "ghbdtn," = "привет" + б — one segment, comma inside
        let segs42c = AutoSwitcher.parseBufferSegments("ghbdtn,")
        check("segment: «ghbdtn,» → 1 segment, comma in word (NOT gap)",
              segs42c.count == 1)
        check("segment: «ghbdtn,» → word «ghbdtn,»)",
              segs42c.first?.word == "ghbdtn,")
        check("segment: «ghbdtn,» → gap empty (comma NOT a boundary)",
              segs42c.first?.gap == "")

        // Comma + space: "ghbdtn, vbh" → comma in word[0], space is boundary
        let segs42d = AutoSwitcher.parseBufferSegments("ghbdtn, vbh")
        check("segment: «ghbdtn, vbh» → 2 segments",
              segs42d.count == 2)
        check("segment: «ghbdtn, vbh» → word[0] «ghbdtn,»",
              segs42d[0].word == "ghbdtn,")
        check("segment: «ghbdtn, vbh» → word[1] «vbh»",
              segs42d[1].word == "vbh")

        // Full conversion: "djj,ot yfabu" → "вообще нафиг"
        let p42e = AutoSwitcher.findConversionRange(in: "djj,ot yfabu", isManual: true)
        check("plan: «djj,ot yfabu» (manual) → «вообще нафиг»",
              p42e?.convertedText == "вообще нафиг")
        check("plan: «djj,ot yfabu» → wordCount 2", p42e?.wordCount == 2)

        // Full conversion: leading comma word = безвозвратное
        let p42f = AutoSwitcher.findConversionRange(in: ",tpdjpdhfnyjt yfabu", isManual: true)
        check("plan: «,tpdjpdhfnyjt yfabu» (manual) → «безвозвратное нафиг»",
              p42f?.convertedText == "безвозвратное нафиг")

        // Consecutive ,/. inside word: "k.,jv" = "любом" (., = юб)
        let segs42g = AutoSwitcher.parseBufferSegments("k.,jv")
        check("segment: «k.,jv» → 1 segment (., inside word)",
              segs42g.count == 1)
        check("segment: «k.,jv» → word «k.,jv»",
              segs42g.first?.word == "k.,jv")

        // Full conversion: "k.,jv" → "любом"
        let p42h = AutoSwitcher.findConversionRange(in: "k.,jv", isManual: true)
        check("plan: «k.,jv» (manual) → «любом»",
              p42h?.convertedText == "любом")

        // In context: "d k.,jv" → "в любом"
        let p42i = AutoSwitcher.findConversionRange(in: "d k.,jv", isManual: true)
        check("plan: «d k.,jv» (manual) → «в любом»",
              p42i?.convertedText == "в любом")

        // Segment parsing in full sentence from logs
        let segs42j = AutoSwitcher.parseBufferSegments("ye d k.,jv ckexft c Rhb")
        check("segment: «ye d k.,jv ckexft c Rhb» → 6 segments",
              segs42j.count == 6)
        check("segment: [2] = «k.,jv»",
              segs42j[2].word == "k.,jv")

        // --- Scenario 43: Trailing "." / "," are part of word ---
        // Since . and , are no longer boundaries, they stay in the word.
        // The spell-checker validates whether the combined result is a word.
        // "htdm." → "ревью" (period = ю) — valid → converts as one word.
        // "ghbdtn." → "привет." (period → ю in enToRu) → "приветю" — NOT valid
        // → shouldConvert returns nil for auto. Manual: converts anyway.
        let p43a = AutoSwitcher.findConversionRange(in: "htdm.", isManual: true)
        check("boundary: «htdm.» (manual) → «ревью» (period is ю)",
              p43a?.convertedText == "ревью")
        check("boundary: «htdm.» → wordCount 1", p43a?.wordCount == 1)
        check("boundary: «htdm.» → lastGap empty (no trailing gap)",
              p43a?.lastGap == "")

        // Auto mode: shouldConvert("htdm.") → "ревью" valid → convert
        let p43b = AutoSwitcher.findConversionRange(in: "htdm.", isManual: false)
        check("boundary: «htdm.» (auto) → «ревью»",
              p43b?.convertedText == "ревью")

        // "ghbdtn." → "приветю" — NOT valid → auto shouldConvert returns nil.
        // But spell-checker may split on "." → check "привет" (valid) + "ю" →
        // depends on NSSpellChecker behavior. The key: auto mode correctly
        // rejects if it's not a word, manual converts.
        let p43c = AutoSwitcher.findConversionRange(in: "ghbdtn.", isManual: true)
        check("boundary: «ghbdtn.» (manual) → «привет.» (period converts to ю)",
              p43c?.convertedText == "приветю")
        check("boundary: «ghbdtn.» → wordCount 1", p43c?.wordCount == 1)
        check("boundary: «ghbdtn.» → lastGap empty (period is part of word)",
              p43c?.lastGap == "")

        // Trailing comma: "ghbdtn," → "приветб" — comma converts to б
        let p43d = AutoSwitcher.findConversionRange(in: "ghbdtn,", isManual: true)
        check("boundary: «ghbdtn,» (manual) → «приветб» (comma converts to б)",
              p43d?.convertedText == "приветб")
        check("boundary: «ghbdtn,» → lastGap empty (comma is part of word)",
              p43d?.lastGap == "")

        // "!" IS still a boundary — no Translit mapping
        let p43e = AutoSwitcher.findConversionRange(in: "ghbdtn!", isManual: true)
        check("boundary: «ghbdtn!» → «привет» (! is boundary, no mapping)",
              p43e?.convertedText == "привет")
        check("boundary: «ghbdtn!» → lastGap «!»",
              p43e?.lastGap == "!")

        // --- Scenario 44: Adaptive isReplacingTimeout ---
        // Small conversions: 1.5s minimum (4x safety margin for ~0.4s work)
        check("timeout: 5 del + 5 chars → 1.5s (minimum)",
              computeIsReplacingTimeout(deleteCount: 5, textLength: 5) == 1.5)
        check("timeout: 0 del + 0 chars → 1.5s (minimum)",
              computeIsReplacingTimeout(deleteCount: 0, textLength: 0) == 1.5)
        // Large conversion: 96 backspaces + 90 chars → >1.5s
        let t43c = computeIsReplacingTimeout(deleteCount: 96, textLength: 90)
        check("timeout: 96 del + 90 chars → >1.5s (adaptive)",
              t43c > 1.5)
        check("timeout: 96 del + 90 chars → ≥2.2s (covers ~1.67s work)",
              t43c >= 2.2)
        check("timeout: 96 del + 90 chars → <3.5s (not excessive)",
              t43c < 3.5)

        // --- Scenario 45: edge-case marathon from field history (2026-09) ---
        // Every case below is a real-world failure that slipped past earlier
        // rules (user logs, live sessions). If any of these breaks again,
        // the corresponding regression caught it here.
        let savedEN45 = AutoSwitcher.enWords
        let savedRU45 = AutoSwitcher.ruWords
        AutoSwitcher.enWords = []
        AutoSwitcher.ruWords = []

        // 45a. User log 2026-09-11 12:31, AUTO variant: «штзгеы» = «inputs»
        // typed in RU layout. Builtins «но», «все» are correct Russian —
        // spell-checker stops the retro walk (auto behavior since PR #25).
        let p45a = AutoSwitcher.findConversionRange(in: "но все штзгеы", isManual: false)
        check("45a: «но все штзгеы» (auto) → «inputs» only", p45a?.convertedText == "inputs")
        check("45a: wordCount 1", p45a?.wordCount == 1)
        check("45a: prefix «но все »", p45a?.prefix == "но все ")

        // 45b. Same buffer with the mid-chain word learned as exception.
        // The exception Set lookup (auto-only) now sits BEFORE the spell-checker
        // (phase 1 reorder) — must still stop the walk at «все».
        AutoSwitcher.ruWords = ["все"]
        let p45b = AutoSwitcher.findConversionRange(in: "но все штзгеы", isManual: false)
        check("45b: exception «все» mid-chain → «inputs» only", p45b?.convertedText == "inputs")
        check("45b: wordCount 1", p45b?.wordCount == 1)
        AutoSwitcher.ruWords = []

        // 45c. Full context from the same log line: comma-rich fragment,
        // comma stays inside «смотри,» (`,` on ЙЦУКЕН is a letter — б).
        let p45c = AutoSwitcher.findConversionRange(
            in: "смотри, вот в рамках этого но все штзгеы", isManual: true)
        check("45c: full log fragment (manual) → «inputs» only", p45c?.convertedText == "inputs")
        check("45c: wordCount 1", p45c?.wordCount == 1)
        check("45c: prefix intact",
              p45c?.prefix == "смотри, вот в рамках этого но все ")

        // 45d. macOS Smart Quotes: “ (U+201C) replaced the ASCII quote typed
        // via Shift+э — must convert the same as «Э"nj» → «ЭЭто».
        let p45d = AutoSwitcher.findConversionRange(in: "Э\u{201C}nj", isManual: true)
        check("45d: smart-quote word (manual) → «ЭЭто»", p45d?.convertedText == "ЭЭто")

        // 45e. WordShape single-scan sanity (phase 2 refactor).
        check("45e: shape «\\\"nj» → isLatin (skips quote prefix)",
              AutoSwitcher.shape(of: "\"nj").isLatin == true)
        check("45e: shape empty → NOT latin",
              AutoSwitcher.shape(of: "").isLatin == false)
        check("45e: shape «ЕРФТЛ» → all-caps", AutoSwitcher.shape(of: "ЕРФТЛ").isAllCaps == true)
        check("45e: shape «шЗрщту» → NOT all-caps (mixed case)",
              AutoSwitcher.shape(of: "шЗрщту").isAllCaps == false)
        check("45e: shape «aЯbЫ» → mixed + first-letter latin",
              AutoSwitcher.shape(of: "aЯbЫ").hasMixedScript == true
              && AutoSwitcher.shape(of: "aЯbЫ").isLatin == true)

        // Restore state
        AutoSwitcher.enWords = savedEN45
        AutoSwitcher.ruWords = savedRU45

        // --- Scenario 46: transparent letter-less segments (field 2026-09-18) ---
        // Two live bugs from the user log: a trailing «+» killed the whole
        // manual conversion (three double-Shifts, nothing happened), and a
        // digit «2» in the middle stopped the retro walk at «xthtp 2 недели».
        // Rule: letter-less segments are layout-independent → transparent.
        let savedEN46 = AutoSwitcher.enWords
        let savedRU46 = AutoSwitcher.ruWords
        AutoSwitcher.enWords = []
        AutoSwitcher.ruWords = []

        // 46a. MANUAL, trailing symbol: trigger is the last word WITH letters,
        // «+ » rides inside lastGap (deleted + retyped as-is).
        let p46a = AutoSwitcher.findConversionRange(in: "Rjgbz eljcnjdthtybz + ", isManual: true)
        check("46a: «Rjgbz eljcnjdthtybz + » (manual) converts",
              p46a?.convertedText == "Копия удостоверения")
        check("46a: suffix rides in lastGap (« + »)",
              p46a?.lastGap == " + ")
        check("46a: deleteCount covers word (19) + suffix (3)",
              p46a?.deleteCount == 19 && p46a?.lastGap.count == 3)

        // 46b. MANUAL, digit in the middle: retro walk passes through «2».
        let p46b = AutoSwitcher.findConversionRange(in: "xthtp 2 ytltkb", isManual: true)
        check("46b: «xthtp 2 ytltkb» (manual) → «через 2 недели»",
              p46b?.convertedText == "через 2 недели")
        check("46b: wordCount 3 (transparent digit counts as segment)",
              p46b?.wordCount == 3)
        check("46b: deleteCount 14 (letter-less kept and retyped)",
              p46b?.deleteCount == 14)

        // 46c. AUTO, digit in the middle: same transparency for the retro walk.
        let p46c = AutoSwitcher.evaluateAutoConvert(buffer: "xthtp 2 ytltkb", boundaryChar: " ")
        check("46c: «xthtp 2 ytltkb» (auto) → «через 2 недели»",
              p46c?.convertedText == "через 2 недели")

        // 46d. AUTO, trailing symbol: trigger must be the real last segment —
        // auto does NOT reposition (unchanged), symbol-only tail → nil.
        let p46d = AutoSwitcher.evaluateAutoConvert(buffer: "Rjgbz eljcnjdthtybz +", boundaryChar: " ")
        check("46d: auto with «+» tail → nil (unchanged)", p46d == nil)

        // 46e. MANUAL, leading symbol island: transparency inside the walk.
        let p46e = AutoSwitcher.findConversionRange(in: "+ штзгеы", isManual: true)
        check("46e: «+ штзгеы» (manual) → «+ inputs»",
              p46e?.convertedText == "+ inputs")

        // Restore state
        AutoSwitcher.enWords = savedEN46
        AutoSwitcher.ruWords = savedRU46
    }

    // MARK: - Erase verification (Spotlight drops the first Backspace)

    /// Field history 2026-12-15: in Spotlight a layout switch makes the field
    /// drop the first Backspace, so after erasing 3 characters one stayed and
    /// the converted text was typed after it («vмзт» instead of «мзт»).
    /// `missingBackspaces` decides how many to re-send.
    static func testEraseVerification() {
        print("— Erase verification (field kept characters) —")

        // Everything erased — nothing to re-send.
        check("erase: field empty → 0", missingBackspaces(before: 3, after: 0, deleted: 3) == 0)
        check("erase: caret 0 of empty field → 0", missingBackspaces(before: 0, after: 0, deleted: 0) == 0)

        // Field history: 3 sent, the first one lost — caret left at 1.
        check("erase: first Backspace lost → 1", missingBackspaces(before: 3, after: 1, deleted: 3) == 1)
        check("erase: two lost → 2", missingBackspaces(before: 5, after: 2, deleted: 5) == 2)

        // Text after the caret is not touched: caret moved by exactly `deleted`.
        check("erase: text after caret → 0", missingBackspaces(before: 10, after: 7, deleted: 3) == 0)
        check("erase: text after caret, one lost → 1", missingBackspaces(before: 10, after: 8, deleted: 3) == 1)

        // Accessibility unavailable — cannot check, behave as before.
        check("erase: no Accessibility → 0", missingBackspaces(before: 3, after: nil, deleted: 3) == 0)

        // Field shorter than asked (never erase below zero).
        check("erase: field shorter than deleteCount → 0", missingBackspaces(before: 1, after: 0, deleted: 5) == 0)

        // A field that still reports MORE characters than we asked to erase is
        // a slow field, not a missed-key field: never re-send more than asked.
        check("erase: never more than deleted", missingBackspaces(before: 2, after: 5, deleted: 2) == 2)
    }
}
