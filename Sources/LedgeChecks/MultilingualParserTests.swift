import Foundation

import LedgeCore

/// Monday 30 Nov 2026, 10:00 in Berlin, same as TaskParserTests.
struct MultilingualParserTests {
    let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()
    var now: Date { cal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 10))! }

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int? = nil, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h ?? 0, minute: h == nil ? 0 : min))!
    }

    func parse(_ s: String, _ langs: [DateLanguage]) -> ParsedTask {
        TaskParser(calendar: cal, languages: [.english] + langs).parse(s, now: now)
    }

    func german() {
        var p = parse("Zahnarzt am Freitag um 15 Uhr", [.german])
        check(p.title == "Zahnarzt")
        check(p.dueDate == date(2026, 12, 4, 15))
        p = parse("Mama anrufen morgen früh", [.german])
        check(p.title == "Mama anrufen")
        check(p.dueDate == date(2026, 12, 1, 9))
        check(parse("Steuer 5. Dezember", [.german]).dueDate == date(2026, 12, 5))
        check(parse("Bericht nächsten Montag", [.german]).dueDate == date(2026, 12, 7))
        check(parse("Ofen prüfen in 20 Minuten", [.german]).dueDate == now.addingTimeInterval(20 * 60))
        check(parse("Müll raus heute Abend", [.german]).dueDate == date(2026, 11, 30, 19))
        check(parse("Lesen heute Morgen", [.german]).dueDate == date(2026, 11, 30, 9))
        check(parse("Training übermorgen 18:30", [.german]).dueDate == date(2026, 12, 2, 18, 30))
        let gym = parse("Gym jeden Mittwoch", [.german])
        check(gym.recurrence == .weekly(weekday: 4))
        check(gym.title == "Gym")
        check(parse("Tabletten täglich 20 Uhr", [.german]).recurrence == .daily)
        check(parse("Treffen 15.30 Uhr", [.german]).dueDate == date(2026, 11, 30, 15, 30))
    }

    func french() {
        var p = parse("Dentiste vendredi prochain à 15h", [.french])
        check(p.title == "Dentiste")
        check(p.dueDate == date(2026, 12, 4, 15))   // "next friday" is the coming one, as in English
        p = parse("appeler maman demain à 15h30", [.french])
        check(p.title == "appeler maman")
        check(p.dueDate == date(2026, 12, 1, 15, 30))
        check(parse("impôts le 1er décembre", [.french]).dueDate == date(2026, 12, 1))
        check(parse("impôts le 1er décembre", [.french]).title == "impôts")
        check(parse("rapport la semaine prochaine", [.french]).dueDate == date(2026, 12, 7))
        check(parse("sortir les poubelles ce soir", [.french]).dueDate == date(2026, 11, 30, 19))
        check(parse("déjeuner jeudi à midi", [.french]).dueDate == date(2026, 12, 3, 12))
        check(parse("gym tous les lundis", [.french]).recurrence == .weekly(weekday: 2))
        check(parse("relancer dans 3 jours", [.french]).dueDate == date(2026, 12, 3))
        check(parse("courir demain matin", [.french]).dueDate == date(2026, 12, 1, 9))
        check(parse("aujourd’hui", [.french]).dueDate == date(2026, 11, 30))
    }

    func spanish() {
        var p = parse("llamar a mamá mañana a las 3", [.spanish])
        check(p.title == "llamar a mamá")
        check(p.dueDate == date(2026, 12, 1, 15))
        p = parse("correr mañana por la mañana", [.spanish])
        check(p.title == "correr")
        check(p.dueDate == date(2026, 12, 1, 9))
        check(parse("impuestos el 5 de diciembre", [.spanish]).dueDate == date(2026, 12, 5))
        check(parse("impuestos el 5 de diciembre", [.spanish]).title == "impuestos")
        check(parse("informe el próximo viernes", [.spanish]).dueDate == date(2026, 12, 4))
        check(parse("informe el viernes que viene", [.spanish]).dueDate == date(2026, 12, 4))
        check(parse("cena esta noche", [.spanish]).dueDate == date(2026, 11, 30, 19))
        check(parse("cita a las 3 de la tarde", [.spanish]).dueDate == date(2026, 11, 30, 15))
        check(parse("revisar en 2 horas", [.spanish]).dueDate == now.addingTimeInterval(2 * 3600))
        check(parse("regar plantas cada semana", [.spanish]).recurrence == .weekly(weekday: nil))
        check(parse("pasado mañana", [.spanish]).dueDate == date(2026, 12, 2))
    }

    func portuguese() {
        var p = parse("ligar para a mãe amanhã às 15h", [.portuguese])
        check(p.title == "ligar para a mãe")
        check(p.dueDate == date(2026, 12, 1, 15))
        p = parse("pagar aluguel na sexta", [.portuguese])
        check(p.title == "pagar aluguel")
        check(p.dueDate == date(2026, 12, 4))
        check(parse("academia toda segunda", [.portuguese]).recurrence == .weekly(weekday: 2))
        check(parse("relatório próxima sexta-feira", [.portuguese]).dueDate == date(2026, 12, 4))
        check(parse("correr amanhã de manhã", [.portuguese]).dueDate == date(2026, 12, 1, 9))
        check(parse("estudar hoje à noite", [.portuguese]).dueDate == date(2026, 11, 30, 19))
        // A bare "segunda" in a sentence stays a word.
        check(parse("ler a segunda parte", [.portuguese]).dueDate == nil)
    }

    func italian() {
        let p = parse("chiamare mamma domani alle 15", [.italian])
        check(p.title == "chiamare mamma")
        check(p.dueDate == date(2026, 12, 1, 15))
        check(parse("dentista venerdì prossimo", [.italian]).dueDate == date(2026, 12, 4))
        check(parse("cena stasera", [.italian]).dueDate == date(2026, 11, 30, 19))
        check(parse("tasse 5 dicembre", [.italian]).dueDate == date(2026, 12, 5))
        check(parse("palestra ogni lunedi", [.italian]).recurrence == .weekly(weekday: 2))
        check(parse("controllare tra 10 minuti", [.italian]).dueDate == now.addingTimeInterval(600))
        check(parse("spesa dopodomani", [.italian]).dueDate == date(2026, 12, 2))
    }

    func dutch() {
        var p = parse("tandarts vrijdag om 15 uur", [.dutch])
        check(p.title == "tandarts")
        check(p.dueDate == date(2026, 12, 4, 15))
        p = parse("mama bellen morgenochtend", [.dutch])
        check(p.title == "mama bellen")
        check(p.dueDate == date(2026, 12, 1, 9))
        check(parse("koken vanavond", [.dutch]).dueDate == date(2026, 11, 30, 19))
        check(parse("rapport volgende week", [.dutch]).dueDate == date(2026, 12, 7))
        check(parse("oven checken over 2 uur", [.dutch]).dueDate == now.addingTimeInterval(7200))
        check(parse("sporten elke dinsdag", [.dutch]).recurrence == .weekly(weekday: 3))
    }

    /// Languages that are off don't touch English titles.
    func offLanguagesLeaveEnglishAlone() {
        let english = TaskParser(calendar: cal).parse("buy a midi cable over 2 days", now: now)
        check(english.title == "buy a midi cable over 2 days")
        check(english.dueDate == nil)
        check(TaskParser(calendar: cal).parse("morgen", now: now).dueDate == nil)
        // English still works with every language on.
        let all = TaskParser(calendar: cal, languages: DateLanguage.allCases)
        let p = all.parse("call mom tomorrow 3pm", now: now)
        check(p.title == "call mom")
        check(p.dueDate == date(2026, 12, 1, 15))
        check(all.parse("Report due 5pm", now: now).title == "Report")
        check(all.parse("Lunch with Sam on thursday at noon", now: now).title == "Lunch with Sam")
    }

    func systemLanguages() {
        check(DateLanguage.fromSystem(["en-US"]) == [.english])
        check(DateLanguage.fromSystem(["de-DE", "en-GB", "fr-FR", "ja-JP"]) == [.english, .german, .french])
        check(DateLanguage.fromSystem(["pt-BR"]) == [.english, .portuguese])
    }
}
