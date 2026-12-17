import Foundation

/// Languages the task parser understands dates in. English is always on.
public enum DateLanguage: String, CaseIterable, Codable, Sendable, Identifiable {
    case english = "en", german = "de", french = "fr", spanish = "es", portuguese = "pt", italian = "it", dutch = "nl"

    public var id: String { rawValue }

    /// The language's own name, as people look for it in a list.
    public var name: String {
        switch self {
        case .english: "English"
        case .german: "Deutsch"
        case .french: "Français"
        case .spanish: "Español"
        case .portuguese: "Português"
        case .italian: "Italiano"
        case .dutch: "Nederlands"
        }
    }

    /// A line to try in this language, for settings and help.
    public var example: String {
        switch self {
        case .english: "call mom tomorrow 3pm"
        case .german: "Mama anrufen morgen um 15 Uhr"
        case .french: "appeler maman demain à 15h"
        case .spanish: "llamar a mamá mañana a las 3"
        case .portuguese: "ligar para a mãe amanhã às 15h"
        case .italian: "chiamare mamma domani alle 15"
        case .dutch: "mama bellen morgen om 15 uur"
        }
    }

    /// English plus every supported language in the Mac's preferred languages.
    public static func fromSystem(_ preferred: [String] = Locale.preferredLanguages) -> [DateLanguage] {
        var out: [DateLanguage] = [.english]
        for id in preferred {
            let code = String(id.prefix(2)).lowercased()
            if let lang = DateLanguage(rawValue: code), !out.contains(lang) { out.append(lang) }
        }
        return out
    }
}

/// Maps date words in other languages onto the English words `TaskParser` already knows,
/// so one set of rules handles every language. Keys are lowercase and accent-free (typed
/// accents are folded away before lookup) unless they carry an accent on purpose, like "à",
/// whose plain form is an ordinary English word.
struct DateLexicon: Sendable {
    /// One token -> one or more English tokens.
    var words: [String: [String]] = [:]
    /// Several tokens -> English tokens. Matched longest first.
    var phrases: [[String]: [String]] = [:]
    /// Small words that only make sense next to a date ("am Freitag", "le 5 mai").
    /// Dropped from the title when the next word was read as a date. Matched as typed.
    var connectors: Set<String> = []
    /// "15h30" style times (French, Portuguese, Spanish, Italian).
    var hourLetterTimes = false

    /// Stands for "next" written after the day ("vendredi prochain"); moved in front of it.
    static let postNext = "§next"
    /// "Uhr" / "uur": the number before it is a 24-hour time.
    static let clock = "§clock"

    init(_ languages: Set<DateLanguage>) {
        add(Self.english)
        // German first so a later language can't change what "um" means for German speakers.
        for lang in [DateLanguage.german, .french, .spanish, .portuguese, .italian, .dutch] where languages.contains(lang) {
            add(Self.table(for: lang))
        }
    }

    private mutating func add(_ t: Table) {
        for (k, v) in t.words where words[k] == nil { words[k] = v.split(separator: " ").map(String.init) }
        for (k, v) in t.phrases {
            let key = k.split(separator: " ").map(String.init)
            if phrases[key] == nil { phrases[key] = v.split(separator: " ").map(String.init) }
        }
        connectors.formUnion(t.connectors)
        hourLetterTimes = hourLetterTimes || t.hourLetterTimes
    }

    static func fold(_ s: String) -> String {
        s.folding(options: .diacriticInsensitive, locale: nil)
    }

    /// A phrase or word key matches a typed token. Keys with accents must be typed with them.
    static func matches(_ key: String, typed: String, folded: String) -> Bool {
        key.unicodeScalars.allSatisfy(\.isASCII) ? key == folded : key == typed
    }

    func lookup(_ typed: String) -> [String]? {
        if let exact = words[typed] { return exact }
        let folded = Self.fold(typed)
        guard folded.unicodeScalars.allSatisfy(\.isASCII) else { return nil }
        return words[folded]
    }

    // MARK: - Tables

    struct Table {
        var words: [String: String] = [:]
        var phrases: [String: String] = [:]
        var connectors: Set<String> = []
        var hourLetterTimes = false
    }

    static let english = Table(
        phrases: ["day after tomorrow": "overmorrow", "the day after tomorrow": "overmorrow"]
    )

    static func table(for lang: DateLanguage) -> Table {
        switch lang {
        case .english: english
        case .german: german
        case .french: french
        case .spanish: spanish
        case .portuguese: portuguese
        case .italian: italian
        case .dutch: dutch
        }
    }

    static let german = Table(
        words: [
            "heute": "today", "morgen": "tomorrow", "ubermorgen": "overmorrow", "uebermorgen": "overmorrow",
            "montag": "monday", "dienstag": "tuesday", "mittwoch": "wednesday", "donnerstag": "thursday",
            "freitag": "friday", "samstag": "saturday", "sonnabend": "saturday", "sonntag": "sunday",
            "januar": "january", "jan": "jan", "februar": "february", "feb": "feb", "marz": "march", "maerz": "march",
            "mrz": "mar", "april": "april", "apr": "apr", "mai": "may", "juni": "june", "juli": "july",
            "august": "august", "aug": "aug", "september": "september", "sept": "sept", "oktober": "october",
            "okt": "oct", "november": "november", "nov": "nov", "dezember": "december", "dez": "dec",
            "nachste": "next", "nachsten": "next", "nachster": "next", "nachstes": "next",
            "naechste": "next", "naechsten": "next", "kommende": "next", "kommenden": "next", "kommender": "next",
            "diese": "this", "diesen": "this", "dieser": "this", "dieses": "this",
            "jeden": "every", "jede": "every", "jedes": "every", "jeder": "every",
            "tag": "day", "tage": "days", "tagen": "days", "woche": "week", "wochen": "weeks",
            "monat": "month", "jahr": "year", "stunde": "hour", "stunden": "hours", "std": "hours",
            "minuten": "minutes",
            "taglich": "daily", "taeglich": "daily", "wochentlich": "weekly", "woechentlich": "weekly",
            "monatlich": "monthly", "jahrlich": "yearly", "jaehrlich": "yearly",
            "werktags": "weekdays", "wochentags": "weekdays", "werktag": "weekday",
            "wochenende": "weekend",
            "morgens": "morning", "fruh": "morning", "frueh": "morning", "vormittag": "morning", "vormittags": "morning",
            "nachmittag": "afternoon", "nachmittags": "afternoon", "abend": "evening", "abends": "evening",
            "nacht": "night", "nachts": "night", "mittag": "noon", "mittags": "noon",
            "um": "at", "gegen": "at", "uhr": clock,
            "ein": "a", "eine": "a", "einer": "a", "einem": "a", "einen": "a",
            "zwei": "2", "drei": "3", "vier": "4", "funf": "5", "fuenf": "5", "zehn": "10",
        ],
        phrases: ["heute morgen": "today morning", "heute fruh": "today morning"],
        connectors: ["am", "bis", "zum", "ab"]
    )

    static let french = Table(
        words: [
            "aujourd'hui": "today", "aujourdhui": "today", "demain": "tomorrow", "apres-demain": "overmorrow",
            "lundi": "monday", "mardi": "tuesday", "mercredi": "wednesday", "jeudi": "thursday",
            "vendredi": "friday", "samedi": "saturday", "dimanche": "sunday",
            "lundis": "monday", "mardis": "tuesday", "mercredis": "wednesday", "jeudis": "thursday",
            "vendredis": "friday", "samedis": "saturday", "dimanches": "sunday",
            "janvier": "january", "janv": "jan", "fevrier": "february", "fevr": "feb", "fev": "feb",
            "mars": "march", "avril": "april", "avr": "apr", "mai": "may", "juin": "june", "juillet": "july",
            "juil": "jul", "aout": "august", "septembre": "september", "sept": "sept", "octobre": "october",
            "oct": "oct", "novembre": "november", "nov": "nov", "decembre": "december", "dec": "dec",
            "prochain": postNext, "prochaine": postNext,
            "ce": "this", "cet": "this", "cette": "this", "chaque": "every",
            "jour": "day", "jours": "days", "semaine": "week", "semaines": "weeks", "mois": "month",
            "annee": "year", "heure": "hour", "heures": "hours",
            "quotidien": "daily", "quotidienne": "daily", "quotidiennement": "daily",
            "hebdomadaire": "weekly", "mensuel": "monthly", "mensuelle": "monthly",
            "annuel": "yearly", "annuelle": "yearly",
            "week-end": "weekend",
            "matin": "morning", "matinee": "morning", "apres-midi": "afternoon", "aprem": "afternoon",
            "soir": "evening", "soiree": "evening", "nuit": "night",
            "dans": "in", "à": "at", "vers": "at",
            "un": "a", "une": "a", "deux": "2", "trois": "3", "quatre": "4", "cinq": "5", "dix": "10",
        ],
        phrases: [
            "ce soir": "tonight", "à midi": "at noon", "apres demain": "overmorrow",
            "tous les": "every", "toutes les": "every",
            "jours ouvrables": "weekdays", "jours ouvres": "weekdays",
            "du matin": "am", "du soir": "pm", "de l'apres-midi": "pm",
        ],
        connectors: ["le", "la", "au", "pour", "avant", "d'ici", "à"],
        hourLetterTimes: true
    )

    static let spanish = Table(
        words: [
            "hoy": "today", "manana": "tomorrow",
            "lunes": "monday", "martes": "tuesday", "miercoles": "wednesday", "jueves": "thursday",
            "viernes": "friday", "sabado": "saturday", "domingo": "sunday", "sabados": "saturday", "domingos": "sunday",
            "enero": "january", "ene": "jan", "febrero": "february", "feb": "feb", "marzo": "march",
            "abril": "april", "abr": "apr", "mayo": "may", "junio": "june", "julio": "july", "agosto": "august",
            "septiembre": "september", "setiembre": "september", "sept": "sept", "octubre": "october",
            "oct": "oct", "noviembre": "november", "nov": "nov", "diciembre": "december", "dic": "dec",
            "proximo": postNext, "proxima": postNext,
            "este": "this", "esta": "this", "cada": "every",
            "dia": "day", "dias": "days", "semana": "week", "semanas": "weeks", "mes": "month",
            "ano": "year", "hora": "hour", "horas": "hours", "minuto": "minute", "minutos": "minutes",
            "diariamente": "daily", "semanal": "weekly", "semanalmente": "weekly",
            "mensual": "monthly", "mensualmente": "monthly", "anual": "yearly", "anualmente": "yearly",
            "tarde": "afternoon", "noche": "night", "mediodia": "noon",
            "en": "in",
            "un": "a", "una": "a", "uno": "a", "dos": "2", "tres": "3", "cuatro": "4", "cinco": "5", "diez": "10",
        ],
        phrases: [
            "pasado manana": "overmorrow", "esta noche": "tonight", "esta manana": "today morning",
            "por la manana": "morning", "por la tarde": "afternoon", "por la noche": "evening",
            "de la manana": "am", "de la tarde": "pm", "de la noche": "pm",
            "a las": "at", "a la": "at", "que viene": postNext,
            "todos los": "every", "todas las": "every", "fin de semana": "weekend",
            "dentro de": "in", "dias laborables": "weekdays",
        ],
        connectors: ["el", "la", "para", "antes", "del", "de"],
        hourLetterTimes: true
    )

    static let portuguese = Table(
        words: [
            "hoje": "today", "amanha": "tomorrow",
            "segunda-feira": "monday", "terca-feira": "tuesday", "quarta-feira": "wednesday",
            "quinta-feira": "thursday", "sexta-feira": "friday", "sabado": "saturday", "domingo": "sunday",
            // Bare "segunda" also means "second"; read it as a day only in a date-like spot.
            "segunda": "mon", "terca": "tue", "quarta": "wed", "quinta": "thu", "sexta": "fri",
            "segundas": "mon", "tercas": "tue", "quartas": "wed", "quintas": "thu", "sextas": "fri",
            "sabados": "saturday", "domingos": "sunday",
            "janeiro": "january", "fevereiro": "february", "fev": "feb", "marco": "march", "abril": "april",
            "abr": "apr", "maio": "may", "junho": "june", "julho": "july", "agosto": "august",
            "setembro": "september", "outubro": "october", "novembro": "november", "dezembro": "december",
            "dez": "dec",
            "proximo": postNext, "proxima": postNext,
            "este": "this", "esta": "this", "neste": "this", "nesta": "this",
            "cada": "every", "todo": "every", "toda": "every",
            "dia": "day", "dias": "days", "semana": "week", "semanas": "weeks", "mes": "month",
            "ano": "year", "hora": "hour", "horas": "hours", "minuto": "minute", "minutos": "minutes",
            "diariamente": "daily", "semanal": "weekly", "semanalmente": "weekly",
            "mensal": "monthly", "mensalmente": "monthly", "anual": "yearly", "anualmente": "yearly",
            "manha": "morning", "tarde": "afternoon", "noite": "night", "meio-dia": "noon",
            "em": "in", "às": "at",
            "uma": "a", "dois": "2", "duas": "2", "tres": "3", "quatro": "4", "cinco": "5",
        ],
        phrases: [
            "depois de amanha": "overmorrow", "esta noite": "tonight",
            "de manha": "morning", "pela manha": "morning", "à tarde": "afternoon", "à noite": "evening",
            "da manha": "am", "da tarde": "pm", "da noite": "pm",
            "que vem": postNext, "todos os": "every", "todas as": "every", "fim de semana": "weekend",
            "daqui a": "in", "dias uteis": "weekdays",
        ],
        connectors: ["no", "na", "para", "até", "ate", "de", "do", "da"],
        hourLetterTimes: true
    )

    static let italian = Table(
        words: [
            "oggi": "today", "domani": "tomorrow", "dopodomani": "overmorrow",
            "stasera": "tonight", "stanotte": "tonight", "stamattina": "today morning", "stamani": "today morning",
            "domattina": "tomorrow morning",
            "lunedi": "monday", "martedi": "tuesday", "mercoledi": "wednesday", "giovedi": "thursday",
            "venerdi": "friday", "sabato": "saturday", "domenica": "sunday",
            "gennaio": "january", "febbraio": "february", "feb": "feb", "marzo": "march", "aprile": "april",
            "apr": "apr", "maggio": "may", "mag": "may", "giugno": "june", "giu": "jun", "luglio": "july",
            "lug": "jul", "agosto": "august", "settembre": "september", "sett": "sept", "ottobre": "october",
            "ott": "oct", "novembre": "november", "nov": "nov", "dicembre": "december", "dic": "dec",
            "prossimo": postNext, "prossima": postNext,
            "questo": "this", "questa": "this", "ogni": "every",
            "giorno": "day", "giorni": "days", "settimana": "week", "settimane": "weeks", "mese": "month",
            "anno": "year", "ora": "hour", "ore": "hours", "minuto": "minute", "minuti": "minutes",
            "quotidiano": "daily", "quotidianamente": "daily", "giornaliero": "daily",
            "settimanale": "weekly", "mensile": "monthly", "annuale": "yearly",
            "mattina": "morning", "mattino": "morning", "pomeriggio": "afternoon", "sera": "evening",
            "notte": "night", "mezzogiorno": "noon",
            "tra": "in", "fra": "in", "alle": "at",
            "un": "a", "uno": "a", "una": "a", "due": "2", "tre": "3", "quattro": "4", "cinque": "5", "dieci": "10",
        ],
        phrases: [
            "tutti i": "every", "tutte le": "every", "fine settimana": "weekend",
            "giorni feriali": "weekdays", "di mattina": "am", "del mattino": "am",
            "del pomeriggio": "pm", "di sera": "pm",
        ],
        connectors: ["il", "la", "entro", "per", "di", "del", "lo"],
        hourLetterTimes: true
    )

    static let dutch = Table(
        words: [
            "vandaag": "today", "morgen": "tomorrow", "overmorgen": "overmorrow",
            "vanavond": "tonight", "vannacht": "tonight",
            "vanochtend": "today morning", "vanmorgen": "today morning", "vanmiddag": "today afternoon",
            "morgenochtend": "tomorrow morning", "morgenvroeg": "tomorrow morning",
            "morgenmiddag": "tomorrow afternoon", "morgenavond": "tomorrow evening",
            "maandag": "monday", "dinsdag": "tuesday", "woensdag": "wednesday", "donderdag": "thursday",
            "vrijdag": "friday", "zaterdag": "saturday", "zondag": "sunday",
            "januari": "january", "februari": "february", "feb": "feb", "maart": "march", "mrt": "mar",
            "april": "april", "apr": "apr", "mei": "may", "juni": "june", "juli": "july", "augustus": "august",
            "aug": "aug", "september": "september", "sept": "sept", "oktober": "october", "okt": "oct",
            "november": "november", "nov": "nov", "december": "december", "dec": "dec",
            "volgende": "next", "komende": "next",
            "deze": "this", "dit": "this", "elke": "every", "elk": "every", "iedere": "every", "ieder": "every",
            "dag": "day", "dagen": "days", "weken": "weeks", "maand": "month", "jaar": "year",
            "minuut": "minute", "minuten": "minutes", "uur": clock,
            "dagelijks": "daily", "wekelijks": "weekly", "maandelijks": "monthly", "jaarlijks": "yearly",
            "werkdagen": "weekdays", "werkdag": "weekday",
            "ochtend": "morning", "ochtends": "morning", "middag": "afternoon", "middags": "afternoon",
            "avond": "evening", "avonds": "evening", "nacht": "night",
            "over": "in", "om": "at", "rond": "at",
            "een": "a", "twee": "2", "drie": "3", "vier": "4", "vijf": "5", "tien": "10",
        ],
        connectors: ["op", "'s", "voor", "uiterlijk", "tegen"]
    )
}
