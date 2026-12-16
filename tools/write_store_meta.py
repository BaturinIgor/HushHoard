import json
en_desc="""Shh... the dragon is asleep on its hoard. Can you tidy the treasure without waking it?

Hush Hoard is a cozy pixel-art sorting puzzle. Drag crowns, goblets, gems and rings between the shelves and line up three of a kind to clear them. Every move without a match makes a little noise. Fill the noise meter and the dragon wakes up!

WHY YOU'LL LOVE IT
• A calm, satisfying sort: three in a row, pop, and the next row steps forward
• A sleepy dragon who yawns, stirs, peeks and cheers when you win
• 600 checked levels in 8 worlds: a dragon cave, pirate cove, tomb, ice grotto, sky castle, old ship, haunted keep and the legend forge
• New twists as you go: ice, hidden back rows, chains and padlocked shelves opened with golden keys
• Restore the treasure hall: chandeliers, banners, a fountain and a throne, all bought with your stars
• Treasure album: open chests, collect cards and finish sets for big rewards
• A new treasure event every week with a prize you can't buy
• Daily gifts, win streaks and Game Center ranks
• Free rescue when you get stuck, plus undo, shuffle and lullaby boosters

Play offline, no timer, no rush. Just you, the treasure and a dragon who really needs its nap.

Hush Hoard is free to play. Optional in-app purchases are available."""
ru_desc="""Тсс... дракон спит на своём кладе. Сможешь навести порядок в сокровищах и не разбудить его?

Hush Hoard — уютная пиксельная головоломка-сортировка. Перетаскивай короны, кубки, камни и кольца между полками и собирай по три одинаковых, чтобы они исчезли. Каждый ход без тройки немного шумит. Заполнишь шкалу шума, и дракон проснётся!

ЗА ЧТО ЕЁ ЛЮБЯТ
• Спокойная и приятная сортировка: три в ряд, хлоп, и следующий ряд выходит вперёд
• Сонный дракон зевает, ворочается, подглядывает и радуется твоей победе
• 600 проверенных уровней в 8 мирах: пещера дракона, пиратская бухта, гробница, ледяной грот, небесный замок, старый корабль, замок призраков и кузня легенд
• Новые фишки по ходу игры: лёд, скрытые задние ряды, цепи и полки под замком, которые открывают золотые ключи
• Восстанови зал сокровищ: люстры, знамёна, фонтан и трон за звёзды
• Альбом сокровищ: открывай сундуки, собирай карточки и наборы с большими наградами
• Новое событие каждую неделю с призом, который нельзя купить
• Ежедневные подарки, серии побед и рейтинги Game Center
• Бесплатное спасение, когда застрял, и бустеры: отмена, перемешивание и колыбельная

Играй без интернета, без таймера и спешки. Только ты, сокровища и дракон, которому очень нужно поспать.

Игра бесплатная, есть необязательные покупки."""
m={"app":"Hush Hoard","version":"1.0","updated":"2026-12-16",
 "limits":{"name":30,"subtitle":30,"promotional_text":170,"description":4000,"keywords_utf8_bytes":100},
 "support_url":"https://baturinigor.github.io/HushHoard/","privacy_url":"https://baturinigor.github.io/HushHoard/privacy.html",
 "locales":{
 "en-US":{"language":"English (U.S.)","name":"Hush Hoard: Treasure Sort","subtitle":"Goods Sort & Triple Match",
  "promotional_text":"A sleepy dragon, a messy hoard and 600 cozy levels. Sort crowns, gems and goblets into threes, but keep it quiet or the dragon wakes up!",
  "keywords":"sorting,puzzle,match3,organize,tidy,dragon,treasure,cozy,pixel,relax,shelf,brain,games,offline",
  "description":en_desc},
 "ru":{"language":"Russian","name":"Hush Hoard: Сортировка клада","subtitle":"Сортируй клад, не буди дракона",
  "promotional_text":"Сонный дракон, гора сокровищ и 600 уютных уровней. Собирай короны, камни и кубки по три, но тихо, иначе дракон проснётся!",
  "keywords":"сортировка,головоломка,три в ряд,дракон,клад,полки",
  "description":ru_desc}}}
for k,L in m['locales'].items():
  assert len(L['name'])<=30 and len(L['subtitle'])<=30 and len(L['promotional_text'])<=170, k
  assert len(L['keywords'].encode())<=100,(k,len(L['keywords'].encode()))
json.dump(m,open('l10n/appstore_metadata.json','w'),ensure_ascii=False,indent=1); print('ok')
