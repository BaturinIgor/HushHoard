//
//  Loc.swift
//  Tiny string table (ru / en for now). All on-screen text goes through L(_:).
//

import Foundation

enum Loc {
    /// Every language the game speaks (Igor: 20+ languages for a wide audience). en/ru live in `table`,
    /// the rest in Resources/Loc/<code>.json (translated from tools' l10n source, same keys).
    static let languages = ["en", "ru", "de", "fr", "es", "pt-BR", "it", "nl", "pl", "tr", "sv", "uk",
                            "ja", "ko", "zh-Hans", "zh-Hant", "th", "id", "vi", "da", "nb", "fi"]

    /// Best match for the phone's preferred languages; English otherwise.
    static func pick(_ preferred: [String]) -> String {
        for p in preferred {
            let id = p.lowercased()
            let base = String(id.prefix { $0 != "-" && $0 != "_" })
            switch base {
            case "zh":
                return (id.contains("hant") || id.contains("-tw") || id.contains("-hk") || id.contains("-mo")) ? "zh-Hant" : "zh-Hans"
            case "pt": return "pt-BR"
            case "no", "nb", "nn": return "nb"
            case "be", "kk": return "ru"
            default:
                if let l = languages.first(where: { $0.lowercased() == base }) { return l }
            }
        }
        return "en"
    }

    static var lang: String = pick(Locale.preferredLanguages) {
        didSet { extra = load(lang) }
    }

    private static func load(_ code: String) -> [String: String] {
        guard code != "en", code != "ru",
              let url = Bundle.main.url(forResource: code, withExtension: "json", subdirectory: "Loc"),
              let data = try? Data(contentsOf: url),
              let d = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return d
    }
    static var extra: [String: String] = load(lang)

    static let table: [String: (ru: String, en: String)] = [
        "play": ("Играть", "Play"),
        "level_n": ("Уровень %d", "Level %d"),
        "level_short": ("Ур. %d", "Lv %d"),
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
        "piggy": ("Золотое яйцо", "Golden egg"),
        "piggy_full": ("Яйцо полное!", "Egg is full!"),
        "piggy_ready": ("Внутри %@ монет", "%@ coins inside"),
        "piggy_need": ("%@ из %@ до открытия", "%@ of %@ to open"),
        "piggy_how": ("Каждая победа с 6-го уровня кладёт 60 монет в яйцо. Открыть можно с 2 000", "Every win from level 6 adds 60 coins to the egg. It opens from 2,000"),
        "privacy_policy": ("Конфиденциальность", "Privacy policy"),
        "piggy_win": ("+%d в золотое яйцо", "+%d to the golden egg"),
        "door_cave": ("Пещера", "Cave"),
        "door_pirate": ("Бухта", "Cove"),
        "door_tomb": ("Склеп", "Tomb"),
        "door_ice": ("Грот", "Grotto"),
        "door_sky": ("Небо", "Sky"),
        "door_ship": ("Судно", "Ship"),
        "door_haunted": ("Духи", "Haunt"),
        "door_forge": ("Кузня", "Forge"),
        "shop": ("Лавка", "Shop"),
        "first_x2": ("Первая покупка: монет вдвое больше!", "First purchase: double coins!"),
        "popular": ("Хит", "Popular"),
        "best": ("Топ", "Best"),
        "restore_purchases": ("Восстановить покупки", "Restore purchases"),
        "restored": ("Покупки восстановлены", "Purchases restored"),
        "restore_fail": ("Нет связи с App Store, попробуй позже", "Can't reach the App Store, try later"),
        "restore_none": ("Покупок для восстановления нет", "No purchases to restore"),
        "vibration": ("Вибрация", "Vibration"),
        "lbl_event": ("Событие", "Event"),
        "pause": ("Пауза", "Paused"),
        "resume": ("Продолжить", "Resume"),
        "pause_streak": ("Если выйти, серия из %d побед уменьшится вдвое", "Leaving halves your %d-win streak"),
        "support": ("Написать нам", "Contact us"),
        "support_hint": ("Опиши, что случилось:", "Tell us what happened:"),
        "support_copied": ("Адрес поддержки скопирован", "Support address copied"),
        "notify_gift": ("Подарок дня ждёт в сундуке у дракона", "Today's gift is waiting by the dragon"),
        "notify_event": ("Неделя клада идёт: забери звёздные награды", "Treasure week is on: collect your star rewards"),
        "notify_hall": ("Звёзд хватает, чтобы украсить зал", "You have enough stars to decorate the hall"),
        "notify_dragon": ("Дракон сладко спит. Самое время прибраться в кладе", "The dragon is fast asleep. Time to tidy the hoard"),
        "notify_back": ("Клад скучает. Загляни на пару уровней", "The hoard misses you. Drop by for a couple of levels"),
        "notify_ask_title": ("Напоминать о подарках?", "Remind you of gifts?"),
        "notify_ask_text": ("Не больше одного тихого напоминания в вечер, когда ждёт подарок или событие", "At most one quiet evening reminder when a gift or event is waiting"),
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
        "ad_loading": ("ролик пока недоступен", "no video right now"),
        "privacy_ads": ("Настройки рекламы", "Ad privacy"),
        "rescue_none": ("Помочь нечем, монеты вернулись", "Nothing to help with, coins returned"),
        "leaderboards": ("Рейтинг Game Center", "Game Center ranks"),
        "store_off": ("Магазин недоступен", "Store unavailable"),
        "store_pending": ("Покупка ждёт подтверждения", "Purchase pending"),
        "starter": ("Сундук новичка", "Starter chest"),
        "starter_sub": ("1000 монет, 9 бустеров", "1000 coins and 9 boosters"),
        "starter_value": ("В 3 раза выгоднее", "3× the value"),
        "once_only": ("Только один раз", "One time only"),
        "thanks": ("Спасибо!", "Thank you!"),
        "great": ("Отлично", "Great"),
        "daily": ("Подарок дня", "Daily gift"),
        "daily_sub": ("Заходи каждый день, на 7-й день сундук", "Come back daily, a chest on day 7"),
        "daily_got": ("Подарок!", "A gift!"),
        "day_n": ("День %d", "Day %d"),
        "claim": ("Забрать", "Claim"),
        "notify_race": ("Драконья гонка началась! Кто первым соберёт тройки?", "The dragon race has started! Who sorts the triples first?"),
        "notify_sup": ("Припасы лисы заканчиваются сегодня. Забери сундук!", "The fox's supplies end today. Grab the chest!"),
        "notify_event_end": ("Последний день недели клада: успей за наградой!", "Last day of the hoard week: claim your rewards!"),
        "notify_exp": ("Поход заканчивается завтра. Дойди до клада!", "The quest ends tomorrow. Reach the treasure!"),
        "live_settled": ("Пока тебя не было", "While you were away"),
        "live_settled_sub": ("Награды из прошлых заданий не пропадают. Вот что ты заработал:", "Rewards from finished tasks never vanish. Here is what you earned:"),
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
        "hoard_grow": ("Клад дракона", "Dragon's hoard"),
        "hoard_rank": ("Ранг %d", "Rank %d"),
        "hoard_gift": ("Дракон благодарит: по одному бустеру!", "The dragon thanks you: one of each booster!"),
        "pity_note": ("Дракон устал и спит крепче", "The dragon is tired and sleeps deeper"),
        "light_sleep": ("Тсс! Здесь дракон спит чутко", "Hush! The dragon sleeps lightly here"),
        "ad_used": ("ролик уже использован", "video already used"),
        "odds": ("Что внутри?", "What's inside?"),
        "odds_1": ("В каждом сундуке 3 карточки.", "Every chest holds 3 cards."),
        "odds_2": ("Первая всегда новая, пока в альбоме есть пустые места.", "The first is always new while your album has gaps."),
        "odds_3": ("Остальные две: %d%% из новой главы, %d%% из любой открытой. Все карточки главы выпадают одинаково часто.", "The other two: %d%% from the newest chapter, %d%% from any open chapter. Every card of a chapter is equally likely."),
        "odds_4": ("Повтор превращается в монеты: %d.", "A duplicate turns into %d coins."),
        "open_chest": ("Открыть сундук", "Open a chest"),
        "new_card": ("Новая!", "New!"),
        "set_done": ("Набор собран! +%d", "Set complete! +%d"),
        "dupe": ("+%d", "+%d"),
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
        "intro_story_title": ("Знакомься: Момо", "Meet Momo"),
        "intro_story": ("Дракон Момо уснул на своём кладе. Разбирай сокровища тихо, и ему приснятся далёкие края.", "Momo the dragon fell asleep on his hoard. Tidy the treasure quietly, and he will dream of faraway places."),
        "intro_dream_pirate": ("Момо снится пиратская бухта. Добыча капитана перепутана, а прилив уже близко.", "Momo dreams of a pirate cove. The captain's loot is all mixed up, and the tide is coming in."),
        "intro_dream_tomb": ("Теперь пыльная гробница. Момо гадает, кто спрятал столько золота под песком.", "Now a dusty tomb. Momo wonders who hid so much gold under the sand."),
        "intro_dream_ice": ("Ледяной грот. Момо дрожит во сне, так что разбирай бережно.", "A grotto of ice. Momo shivers in his sleep, so sort gently."),
        "intro_dream_sky": ("Замок над облаками. Здесь даже шёпот слышно далеко.", "A castle above the clouds. Up here even a whisper carries far."),
        "intro_dream_ship": ("Старый корабль на дне моря. В трюме полно забытых сокровищ.", "An old ship on the sea floor. Its hold is full of forgotten treasure."),
        "intro_dream_haunted": ("Замок, полный призраков. Они добрые, но Момо здесь спит чутко.", "A keep full of ghosts. They are friendly, but Momo sleeps lightly here."),
        "intro_dream_forge": ("Кузня, где ковали легенды. Эти сокровища самые редкие.", "The forge where legends were made. These treasures are the rarest of all."),
        "intro_noise_title": ("Тише!", "Hush!"),
        "intro_noise": ("Каждый ход без тройки шумит: +1. Тройка успокаивает дракона: −2. Шкала полная, и дракон проснётся.", "Every move without a triple makes noise: +1. A triple calms the dragon: −2. When the meter is full, he wakes up."),
        "obj_carpet": ("ковра", "the carpet"), "obj_chandelier": ("люстры", "the chandelier"), "obj_banners": ("знамён", "the banners"),
        "obj_window": ("витража", "the stained glass"), "obj_armor": ("доспехов", "the armor"), "obj_showcase": ("витрины", "the showcase"),
        "obj_fountain": ("фонтана", "the fountain"), "obj_throne": ("трона", "the throne"),
        "next_goal": ("Ещё %d★ до %@", "%d★ more for %@"),
        "next_goal_ready": ("Хватает звёзд для %@!", "Enough stars for %@!"),
        "intro_boss_title": ("Босс главы", "Chapter boss"),
        "intro_boss": ("Дракон спит чутко: шума меньше. Зато каждая тройка успокаивает сильнее: −3. Победа даёт двойную награду.", "The dragon sleeps lightly: less room for noise. But every triple calms him more: −3. A win pays double."),
        "intro_ice_title": ("Лёд", "Ice"),
        "intro_ice": ("Полка заморожена. Каждая тройка на доске откалывает кусок льда.", "The shelf is frozen. Every triple on the board chips off a piece of ice."),
        "intro_hidden_title": ("Под тканью", "Under cloth"),
        "intro_hidden": ("Что лежит сзади, не видно. Освободи передний ряд, и сокровища выйдут вперёд.", "You can't see what lies behind. Clear the front row and the treasures step forward."),
        "intro_chains_title": ("Цепи", "Chains"),
        "intro_chains": ("Предмет в цепях нельзя взять. Собери тройку на соседней полке, и цепь спадёт.", "A chained item can't be picked. Make a triple on a neighbour shelf and the chain falls off."),
        "intro_lock_title": ("Замок", "Padlock"),
        "intro_lock": ("Полка заперта. Собери три ключа на одной полке, и все замки откроются.", "The shelf is locked. Match three keys and every padlock opens."),
        "intro_web_title": ("Паутина", "Cobweb"),
        "intro_web": ("Полку затянуло паутиной: с неё нельзя взять и на неё нельзя положить. Собери тройку на соседней полке, и паутина порвётся.", "Webbed shelves can't give or take items. Make a triple on a shelf next to it to tear the web."),
        "intro_bomb_title": ("Бомба", "Bomb"),
        "intro_bomb": ("Фитиль горит: каждый ход минус один. На нуле бомба бахнет, и дракону станет на 3 шума беспокойнее. Собери тройку на её полке, чтобы потушить.", "Each move burns the fuse. At zero it bangs: +3 noise. Make a triple on its shelf to put it out."),
        "intro_cage_title": ("Клетка", "Cage"),
        "intro_cage": ("Из клетки ничего не достать, но доложить можно. Собери тройку внутри, и клетка откроется.", "Nothing comes out of a cage, but you can put items in. Complete the triple inside to open it."),
        "intro_rainbow_title": ("Радужный камень", "Rainbow stone"),
        "intro_rainbow": ("Радужный камень дополняет любую пару до тройки. Лишние предметы того же вида улетят в клад сами.", "The rainbow stone completes any pair. Leftovers of that kind fly to the hoard on their own."),
        "intro_tail_title": ("Взмах хвоста", "Tail flick"),
        "intro_tail": ("Этот дракон ворочается: каждые 10 ходов он бьёт хвостом, и верхний ряд полок сдвигается вправо. Следи за счётчиком.", "This dragon tosses and turns: every 10 moves its tail shoves the top row of shelves one place right. Watch the counter."),
        "tail_in": ("Хвост: %d", "Tail: %d"),
        "close": ("Закрыть", "Close"),
        "settings": ("Настройки", "Settings"),
        "sound": ("Звук", "Sound"),
        "music": ("Музыка", "Music"),
        "on": ("Вкл", "On"),
        "off": ("Выкл", "Off"),
        // Live layers: expedition, supplies, race
        "live_exp": ("Поход", "Quest"),
        "live_sup": ("Припасы", "Supplies"),
        "live_race": ("Гонка", "Race"),
        "from_level": ("С ур. %d", "From Lv %d"),
        "live_locked": ("Откроется с уровня %d", "Opens at level %d"),
        "time_dh": ("%dд %dч", "%dd %dh"),
        "time_hm": ("%dч %dм", "%dh %dm"),
        "time_m": ("%dм", "%dm"),
        "live_exp_title": ("Поход дракона", "Dragon's quest"),
        "exp_how": ("Каждая тройка даёт жемчужину. Жемчужины ведут дракона к кладу.", "Every triple gives a pearl. Pearls lead the dragon to the treasure."),
        "exp_go": ("Шагнуть", "Step"),
        "exp_next": ("Награда:", "Reward:"),
        "exp_done": ("Пройдено!", "Done!"),
        "exp_gold": ("Золотой путь", "Golden path"),
        "exp_gold_gives": ("Вторая награда на каждом шаге, даже на пройденных:", "A second reward on every step, past ones too:"),
        "exp_gold_late": ("Скоро новый поход", "Next quest soon"),
        "exp_gold_on": ("Золотой путь открыт: вторая награда на каждом шаге", "Golden path is on: a second reward on every step"),
        "exp_skin_got": ("Наряд путешественника!", "Explorer outfit!"),
        "exp_theme_ice": ("среди ледяных пиков", "among the icy peaks"),
        "exp_theme_pirate": ("на пиратском острове", "on the pirate island"),
        "exp_theme_tomb": ("в песчаной гробнице", "in the sandy tomb"),
        "exp_story_title_0": ("Яйцо пропало!", "The egg is gone!"),
        "exp_story_title_1": ("Сова-проводник", "The guide owl"),
        "exp_story_title_2": ("Хитрый гоблин", "The sly goblin"),
        "exp_story_title_3": ("Яйцо нашлось!", "The egg is back!"),
        "exp_story_0": ("Золотое яйцо исчезло из гнезда! Следы ведут прочь, где-то %@. Собирай тройки: жемчужины поведут дракончика по следу.", "The golden egg is gone from the nest! Footprints lead away, somewhere %@. Sort triples, and the pearls will lead the little dragon along the trail."),
        "exp_story_1": ("Мудрая сова показала карту: вор прошёл здесь совсем недавно. Дальше тропа труднее, зато награды крупнее.", "A wise owl shows the map: the thief passed here not long ago. The trail gets harder, but the rewards get bigger."),
        "exp_story_2": ("Это был гоблин! Он удирает с мешком, но дракон даже во сне чует золото. Осталось совсем немного!", "It was a goblin! He runs off with a sack, but the dragon smells gold even in his sleep. Almost there!"),
        "exp_story_3": ("Яйцо снова дома, на самой вершине клада! За смелость дракончик получил наряд путешественника. Новый поход через две недели.", "The egg is home again, on top of the hoard! For his courage the little dragon gets an explorer outfit. A new quest in two weeks."),
        "live_sup_title": ("Припасы", "Supplies"),
        "sup_triples": ("Собери %d троек", "Sort %d triples"),
        "sup_wins": ("Пройди %d уровней", "Win %d levels"),
        "sup_stars3": ("Уровни на 3 звезды: %d", "Win %d levels with 3 stars"),
        "sup_clean": ("Уровни без бустеров: %d", "Win %d levels without boosters"),
        "sup_how": ("Новые задания каждые 3 дня. Выполни все три и открой сундук.", "New tasks every 3 days. Finish all three to open the chest."),
        "sup_fox": ("Лиса-торговка привезла задания", "The fox merchant brought new tasks"),
        "open_chest_short": ("Открыть", "Open"),
        "live_race_title": ("Гонка драконов", "Dragon race"),
        "race_fri": ("В пятницу", "On Friday"),
        "race_wait": ("Гонка идёт с пятницы по воскресенье. До старта: %@", "The race runs Friday to Sunday. Starts in %@"),
        "race_how": ("Собери %d троек первым: раньше финиш, больше приз.", "Be first to sort %d triples. The earlier you finish, the bigger the prize."),
        "race_you": ("Ты", "You"),
        "race_got": ("Финиш!", "Finish!"),
        "race_claimed": ("Награда получена. Новая гонка в пятницу!", "Prize claimed. Next race on Friday!"),
    ]
}

func L(_ key: String) -> String {
    guard let e = Loc.table[key] else { return key }
    switch Loc.lang {
    case "ru": return e.ru
    case "en": return e.en
    default: return Loc.extra[key] ?? e.en
    }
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
