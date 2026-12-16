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
        "stuck_text": ("Некуда переложить. Помощник унесёт одну тройку дракону.", "No room left. A helper carries one triple to the dragon."),
        "rescue_lullaby": ("Колыбельная", "Lullaby"),
        "rescue_shuffle": ("Перемешать", "Shuffle"),
        "free": ("бесплатно", "free"),
        "retry": ("Заново", "Try again"),
        "home": ("В зал", "To the hall"),
        "soon": ("Скоро", "Soon"),
        "hint_first": ("Собери три одинаковых на одной полке", "Put three alike on one shelf"),
        "hint_noise": ("Ход без тройки: шум +1. Тройка: шум −2", "Move without a triple: noise +1. Triple: noise −2"),
        "hall": ("Сокровищница", "Treasure hall"),
        "restore": ("Украсить зал", "Decorate hall"),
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
        "chapter_ship": ("Старый корабль", "Sunken ship"),
        "chapter_haunted": ("Замок призраков", "Haunted keep"),
        "chapter_forge": ("Кузня легенд", "Legend forge"),
        "shop": ("Лавка", "Shop"),
        "first_x2": ("Первая покупка: монет вдвое больше!", "First purchase: double coins!"),
        "popular": ("Популярно", "Popular"),
        "best": ("Выгодно", "Best value"),
        "restore_purchases": ("Восстановить покупки", "Restore purchases"),
        "restored": ("Покупки восстановлены", "Purchases restored"),
        "restore_fail": ("Нет связи с App Store, попробуй позже", "Can't reach the App Store, try later"),
        "restore_none": ("Покупок для восстановления нет", "No purchases to restore"),
        "vibration": ("Вибрация", "Vibration"),
        "lbl_event": ("Событие", "Event"),
        "support": ("Написать нам", "Contact us"),
        "support_hint": ("Опиши, что случилось:", "Tell us what happened:"),
        "support_copied": ("Адрес поддержки скопирован", "Support address copied"),
        "notify_gift": ("Подарок дня ждёт в сундуке у дракона", "Today's gift is waiting by the dragon"),
        "notify_event": ("Неделя клада идёт: забери звёздные награды", "Treasure week is on: collect your star rewards"),
        "notify_hall": ("Звёзд хватает, чтобы украсить зал", "You have enough stars to decorate the hall"),
        "notify_dragon": ("Дракон сладко спит. Самое время прибраться в кладе", "The dragon is fast asleep. Time to tidy the hoard"),
        "notify_back": ("Клад скучает. Загляни на пару уровней", "The hoard misses you. Drop by for a couple of levels"),
        "notify_ask_title": ("Напоминать о подарках?", "Remind you of gifts?"),
        "notify_ask_text": ("Одно тихое напоминание вечером, когда ждёт подарок или событие", "One quiet evening reminder when a gift or event is waiting"),
        "yes": ("Да", "Yes"),
        "later": ("Позже", "Later"),
        "rescue_bag": ("Мешок спасения", "Rescue bag"),
        "rescue_bag_text": ("Хватит на продолжение, и ещё 2 колыбельные про запас", "Enough to continue, plus 2 lullabies in reserve"),
        "more_coins": ("Другие наборы монет", "Other coin packs"),
        "event_title": ("Неделя клада", "Treasure week"),
        "ev_newyear": ("Зимний праздник", "Winter feast"),
        "ev_valentine": ("Сердечный клад", "Heart hoard"),
        "ev_spring": ("Весенний сад", "Spring garden"),
        "ev_summer": ("Летний берег", "Summer shore"),
        "ev_halloween": ("Ночь тыкв", "Pumpkin night"),
        "ev_lunar": ("Праздник фонарей", "Lantern festival"),
        "event_how": ("Каждая звезда за победу идёт в событие", "Every star you win counts for the event"),
        "event_days": ("Осталось дней: %d", "Days left: %d"),
        "event_locked": ("Событие откроется на уровне %d", "The event opens at level %d"),
        "event_prize": ("Главный приз: фон уровней, его не купить", "Main prize: a level background you can't buy"),
        "event_claim": ("Забрать", "Claim"),
        "event_bg_got": ("Новый фон уровней!", "New level background!"),
        "backgrounds": ("Фон уровней", "Level background"),
        "bg_default": ("Фон главы", "Chapter background"),
        "ad_double": ("Монеты ×2", "Coins ×2"),
        "ad_watch": ("за короткий ролик", "for a short video"),
        "ad_loading": ("ролик загружается", "video is loading"),
        "privacy_ads": ("Настройки рекламы", "Ad privacy"),
        "rescue_none": ("Помочь нечем, монеты вернулись", "Nothing to help with, coins returned"),
        "leaderboards": ("Рейтинг Game Center", "Game Center ranks"),
        "store_off": ("Магазин недоступен", "Store unavailable"),
        "store_pending": ("Покупка ждёт подтверждения", "Purchase pending"),
        "starter": ("Сундук новичка", "Starter chest"),
        "starter_sub": ("1000 монет и 9 бустеров", "1000 coins and 9 boosters"),
        "starter_value": ("В 3 раза выгоднее", "3× the value"),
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
        "chapters_sub": ("Новая дверь каждые 20 уровней", "A new door every 20 levels"),
        "streak": ("Серия побед: %d", "Win streak: %d"),
        "credits": ("Музыка: YannZ, «Indie Meditations» (CC BY 4.0). Звуки: Kenney, bart, spuispuin, rubberduck (CC0 / CC BY). Шрифты: Nunito, Yeseva One (OFL).", "Music: YannZ, \"Indie Meditations\" (CC BY 4.0). Sounds: Kenney, bart, spuispuin, rubberduck (CC0 / CC BY). Fonts: Nunito, Yeseva One (OFL)."),
        "rescue_helper": ("Убрать тройку", "Clear a triple"),
        "for_coins": ("за %d", "for %d"),
        "cleared_pct": ("Собрано %d%% клада", "%d%% of the hoard sorted"),
        "next_level": ("Уровень %d", "Level %d"),
        "home_restore": ("В зал: можно восстановить!", "Hall: ready to restore!"),
        "streak_chest": ("Серия %d: сундук серии!", "Streak %d: streak chest!"),
        "album": ("Альбом", "Album"),
        "chest": ("Сундук", "Chest"),
        "open_chest": ("Открыть сундук", "Open a chest"),
        "new_card": ("Новая!", "New!"),
        "set_done": ("Набор собран! +%d", "Set complete! +%d"),
        "dupe": ("Повтор +%d", "Duplicate +%d"),
        "album_sub": ("Сундук за звёзды: 3 сокровища", "A chest for stars: 3 treasures"),
        "locked_chapter": ("Откроется в главе", "Opens with the chapter"),
        "notify_title": ("Hush Hoard", "Hush Hoard"),
        "notify_body": ("Дракон спит, клад не разобран. Загляни на пару уровней", "The dragon sleeps, the hoard needs sorting. Drop in for a level or two"),
        "lbl_settings": ("Опции", "Options"),
        "lbl_map": ("Главы", "Chapters"),
        "lbl_gift": ("Подарок", "Gift"),
        "lbl_shop": ("Лавка", "Shop"),
        "lbl_album": ("Альбом", "Album"),
        "got_it": ("Понятно", "Got it"),
        "intro_noise_title": ("Тише!", "Hush!"),
        "intro_noise": ("Каждый ход без тройки шумит: +1. Тройка успокаивает дракона: −2. Шкала полная, и дракон проснётся.", "Every move without a triple makes noise: +1. A triple calms the dragon: −2. When the meter is full, he wakes up."),
        "intro_ice_title": ("Лёд", "Ice"),
        "intro_ice": ("Полка заморожена. Каждая тройка на доске откалывает кусок льда.", "The shelf is frozen. Every triple on the board chips off a piece of ice."),
        "intro_hidden_title": ("Под тканью", "Under cloth"),
        "intro_hidden": ("Что лежит сзади, не видно. Освободи передний ряд, и сокровища выйдут вперёд.", "You can't see what lies behind. Clear the front row and the treasures step forward."),
        "intro_chains_title": ("Цепи", "Chains"),
        "intro_chains": ("Предмет в цепях нельзя взять. Собери тройку на соседней полке, и цепь спадёт.", "A chained item can't be picked. Make a triple on a neighbour shelf and the chain falls off."),
        "intro_lock_title": ("Замок", "Padlock"),
        "intro_lock": ("Полка заперта. Собери три ключа в ряд, и все замки откроются.", "The shelf is locked. Match three keys and every padlock opens."),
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
    func one(_ x: Double) -> String { let t = (x * 10).rounded(.down) / 10; return t == t.rounded() ? "\(Int(t))" : String(format: "%.1f", t) }
    if n >= 1_000_000 { return one(Double(n) / 1_000_000) + "M" }
    if n >= 100_000 { return "\(n / 1_000)K" }
    if n >= 10_000 { return one(Double(n) / 1_000) + "K" }
    if n >= 1_000 { return "\(n / 1000) \(String(format: "%03d", n % 1000))" }
    return "\(n)"
}
