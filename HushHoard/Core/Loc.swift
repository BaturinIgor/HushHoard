//
//  Loc.swift
//  Tiny string table (ru / en for now). All on-screen text goes through L(_:).
//

import Foundation

enum Loc {
    static var lang: String = {
        let l = Locale.preferredLanguages.first?.prefix(2).lowercased() ?? "en"
        return ["ru", "uk", "be", "kk"].contains(String(l)) ? "ru" : "en"
    }()

    static let table: [String: (ru: String, en: String)] = [
        "play": ("Играть", "Play"),
        "level_n": ("Уровень %d", "Level %d"),
        "boss_n": ("Босс %d", "Boss %d"),
        "win_title": ("Клад собран!", "Hoard sorted!"),
        "next": ("Дальше", "Continue"),
        "woke_title": ("Дракон проснулся!", "The dragon woke up!"),
        "woke_text": ("Слишком шумно. Спой колыбельную, и он снова уснёт.", "Too noisy. Sing a lullaby and he will doze off again."),
        "stuck_title": ("Полки забиты!", "Shelves are full!"),
        "stuck_text": ("Некуда переложить. Перемешай полки и продолжай.", "No room left. Shuffle the shelves and go on."),
        "rescue_lullaby": ("Колыбельная", "Lullaby"),
        "rescue_shuffle": ("Перемешать", "Shuffle"),
        "free": ("бесплатно", "free"),
        "retry": ("Заново", "Try again"),
        "home": ("В зал", "To the hall"),
        "soon": ("Скоро", "Soon"),
        "hint_first": ("Собери три одинаковых на одной полке", "Put three alike on one shelf"),
        "hint_noise": ("Каждый ход без тройки шумит. Тройка успокаивает дракона", "Moves without a triple make noise. Triples calm the dragon"),
        "hall": ("Сокровищница", "Treasure hall"),
        "restore": ("Восстановить", "Restore"),
        "hall_done": ("Зал восстановлен!", "Hall restored!"),
        "need_stars": ("Нужно ещё %d", "Need %d more"),
        "undo": ("Отмена", "Undo"),
        "shuffle": ("Перемешать", "Shuffle"),
        "lullaby": ("Колыбельная", "Lullaby"),
        "buy_for": ("Купить за %d", "Buy for %d"),
        "no_coins": ("Не хватает монет", "Not enough coins"),
        "combo_2": ("Отлично!", "Great!"),
        "combo_3": ("Супер!", "Super!"),
        "combo_4": ("Невероятно!", "Amazing!"),
        "combo_5": ("Легенда!", "Legendary!"),
        "coins_won": ("+%d", "+%d"),
        "star_won": ("+1 звезда для зала", "+1 star for the hall"),
        "chapter_cave": ("Пещера", "Cave"),
        "chapter_pirate": ("Пиратская бухта", "Pirate cove"),
        "chapter_tomb": ("Гробница", "Tomb"),
        "chapter_ice": ("Ледяной грот", "Ice grotto"),
        "chapter_sky": ("Небесный замок", "Sky castle"),
        "chapter_ship": ("Затонувший корабль", "Sunken ship"),
        "chapter_haunted": ("Замок призраков", "Haunted keep"),
        "chapter_forge": ("Кузня легенд", "Legend forge"),
        "shop": ("Лавка", "Shop"),
        "first_x2": ("Первая покупка: монет вдвое больше!", "First purchase: double coins!"),
        "popular": ("Популярно", "Popular"),
        "best": ("Выгодно", "Best value"),
        "restore_purchases": ("Восстановить покупки", "Restore purchases"),
        "restored": ("Покупки восстановлены", "Purchases restored"),
        "store_off": ("Магазин недоступен", "Store unavailable"),
        "store_pending": ("Покупка ждёт подтверждения", "Purchase pending"),
        "starter": ("Сундук новичка", "Starter chest"),
        "starter_sub": ("1000 монет и 9 бустеров", "1000 coins and 9 boosters"),
        "starter_value": ("Выгода в 10 раз", "10× the value"),
        "once_only": ("Только один раз", "One time only"),
        "thanks": ("Спасибо!", "Thank you!"),
        "great": ("Отлично", "Great"),
        "daily": ("Подарок дня", "Daily gift"),
        "daily_sub": ("Заходи каждый день, на 7-й день сундук", "Come back daily, a chest on day 7"),
        "daily_got": ("Подарок!", "A gift!"),
        "day_n": ("День %d", "Day %d"),
        "claim": ("Забрать", "Claim"),
        "come_tomorrow": ("Завтра ещё", "More tomorrow"),
        "chapters": ("Главы", "Chapters"),
        "chapters_sub": ("Каждые 20 уровней открывается новая дверь", "A new door opens every 20 levels"),
        "streak": ("Серия побед: %d", "Win streak: %d"),
        "credits": ("Музыка: YannZ, «Indie Meditations» (CC BY 4.0). Звуки: Kenney, bart, spuispuin, rubberduck (CC0 / CC BY). Шрифты: Nunito, Yeseva One (OFL).", "Music: YannZ, \"Indie Meditations\" (CC BY 4.0). Sounds: Kenney, bart, spuispuin, rubberduck (CC0 / CC BY). Fonts: Nunito, Yeseva One (OFL)."),
        "close": ("Закрыть", "Close"),
        "settings": ("Настройки", "Settings"),
        "sound": ("Звук", "Sound"),
        "music": ("Музыка", "Music"),
        "on": ("Вкл", "On"),
        "off": ("Выкл", "Off"),
    ]
}

func L(_ key: String) -> String {
    guard let e = Loc.table[key] else { return key }
    return Loc.lang == "ru" ? e.ru : e.en
}

func L(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), arguments: args)
}

/// One number style everywhere: 1 250, 12.3K, 1.2M.
func fmt(_ n: Int) -> String {
    if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
    if n >= 100_000 { return String(format: "%.0fK", Double(n) / 1_000) }
    if n >= 10_000 { return String(format: "%.1fK", Double(n) / 1_000) }
    if n >= 1_000 { return "\(n / 1000) \(String(format: "%03d", n % 1000))" }
    return "\(n)"
}
