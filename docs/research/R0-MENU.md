# R0-MENU — меню до создания сервера

Дата исследования: 27 декабря 2026. Исследована установленная Windows-копия
Garry's Mod, Steam appid `4000`, buildid `27128702`,
`E:\SteamLibrary\steamapps\common\GarrysMod`.
Игра не запускалась, установленные файлы не изменялись.

## Результат

Произвольную динамическую вкладку нельзя зарегистрировать штатным `settings`
или `gamemode/cl_init.lua`. Установленное главное меню — отдельное Lua-состояние
с DHTML и Angular. Поддерживаемого API регистрации вкладок режима в нём
не найдено. Официальное описание menu realm прямо относит его модификации
к неподдерживаемым и указывает необходимость override внутреннего Lua-файла.
Обычный Workshop gamemode не является достаточным способом установки такого
расширения. [Facepunch: States / Realms](https://wiki.facepunch.com/gmod/States).

Реалистичный вариант REQ-007 — отдельный **явно устанавливаемый companion
только на компьютере хоста**: небольшой bootstrap в `lua/menu/menu.lua`,
собственный Lua bridge и собственный JS. JS добавляет переключаемую вкладку
Run Quest на странице стандартного создания игры. Каталог моделей строится
по видимым смонтированным файлам; каталог аддонов берётся из menu API.
Настройки переходят в сервер через ConVars и версионированный JSON в `DATA`.
Это архитектурно возможный путь по исходникам, а не уже пройденная приёмка
REQ-007. Работа вкладки и передача в реальный listen server ещё требуют
игрового прогона.

Штатные Text / Numeric / CheckBox остаются первой рабочей ступенью настроек
без companion. Они не заменяют требуемую динамическую вкладку.
[Facepunch: Gamemode Creation](https://wiki.facepunch.com/gmod/Gamemode_Creation).

## Что подтверждено установленным кодом

Ссылки ниже ведут к фактически прочитанной установке, а не к предполагаемой
структуре старой версии GMod.

| Факт | Локальный источник |
| --- | --- |
| Menu bootstrap включает фиксированный список внутренних файлов; `menu_plugins`/autorun loader в нём отсутствует. | [menu.lua:2](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/lua/menu/menu.lua:2) |
| Menu init загружает ограниченный набор модулей; `weapons`, `scripted_ents`, `gamemode`, `spawnmenu` в этот список не входят. | [init_menu.lua:12](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/lua/includes/init_menu.lua:12) |
| MainMenuPanel создаёт `DHTML`, регистрирует JS→Lua callbacks и открывает `asset://garrysmod/html/menu.html`. | [mainmenu.lua:20](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/lua/menu/mainmenu.lua:20) |
| Lua→JS отправляется через `QueueJavascript`. | [mainmenu.lua:162](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/lua/menu/mainmenu.lua:162) |
| Пункт режима выбирает `gamemode` через RunConsoleCommand. | [control.Menu.js:52](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/html/js/menu/control.Menu.js:52) |
| Страница создания игры — Angular route `/newgame/`, а не VGUI spawnmenu. | [menuApp.js:10](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/html/js/menu/menuApp.js:10) |
| `UpdateServerSettings` читает txt выбранного режима и включает только существующие ConVars. | [mainmenu.lua:226](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/lua/menu/mainmenu.lua:226) |
| JS группирует настройки в CheckBox/Numeric/Text; неизвестный тип становится Text. | [control.NewGame.js:247](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/html/js/menu/control.NewGame.js:247) |
| Шаблон содержит только три вида input; секции для dropdown/model browser/tab hook нет. | [newgame.html:80](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/html/template/newgame.html:80) |
| StartGame вызывает `hook.Run("StartGame")`, затем disconnect, maxplayers, ConVars и `map` после JS timeout 200 мс. Возврат hook не проверяется. | [control.NewGame.js:152](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/html/js/menu/control.NewGame.js:152) |
| Встроенный список подписок получает `engine.GetAddons()`; при GameContentChanged меню обновляет режимы, настройки и подписки. | [mainmenu.lua:570](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/lua/menu/mainmenu.lua:570), [mainmenu.lua:652](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/lua/menu/mainmenu.lua:652) |
| MainMenuPanel создаётся через `timer.Simple(0)`, поэтому при include companion панель может ещё отсутствовать. | [mainmenu.lua:678](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/lua/menu/mainmenu.lua:678) |

Официальные описания подтверждают существование
[MenuStart](https://wiki.facepunch.com/gmod/GM:MenuStart) и
[StartGame](https://wiki.facepunch.com/gmod/GM:StartGame).
Это события жизненного цикла menu realm. Подписка в обычном клиентском
файле режима не переносит его в menu realm.

Контрольные SHA-256 прочитанных файлов:

```text
lua/menu/menu.lua
2109DA8A54002481E5D0E858E8CE23F1019CD05B1482E0D2DD853A7234ADB74C
lua/menu/mainmenu.lua
CD934356EDEF9E9B694063D9E49ED081B20774A93026D48A03B260D06838EF6A
html/js/menu/control.NewGame.js
0EAF1D5837EBED806904227D21F0F74E091305A45B74C85BA65174B94E7890CF
```

## Какие каталоги доступны до сервера

| Данные | Реалистичный источник | Ограничение |
| --- | --- | --- |
| Workshop аддоны | `engine.GetAddons()` в menu realm | Возвращает подписки и floating GMA, не folder addons. Наличие/скачивание/монтирование — разные состояния. Выбор ID ещё не доказывает совместимость. |
| Модели | Ленивый `file.Find("models/<folder>/*", "GAME")`, выбор `.mdl` | Только смонтированная/видимая в этом состоянии файловая система. `.mdl` может быть ragdoll/NPC, а не допустимый физический prop; окончательная проверка на сервере. |
| Weapon/entity из conventional файлов | `lua/weapons/*.lua`, `lua/weapons/<dir>/{shared,init,cl_init}.lua`, аналогично entities | Это **кандидаты**, не реестр реально зарегистрированных классов. Нужны ручной ввод и серверная проверка/каталог после загрузки. |
| Динамические SWEP/SENT/Pills регистрации | Реестр игровых состояний после выполнения аддонов, либо наш заранее подготовленный manifest адаптера | Универсальный достоверный список до первого сервера не доказан. Чужой addon Lua в menu realm не исполняется. |
| Кэш каталога предыдущего запуска | Наш versioned DATA JSON с перечнем реально увиденных классов | Может устареть после изменения аддонов/версий; маркируется как кэш, затем перепроверяется. В spike пока не реализован. |

Источник поведения аддонов:
[engine.GetAddons](https://wiki.facepunch.com/gmod/engine.GetAddons).
Поиск работает в одном каталоге за вызов:
[file.Find](https://wiki.facepunch.com/gmod/file.Find).
Область `GAME` и отдельные search paths описаны в
[File Search Paths](https://wiki.facepunch.com/gmod/File_Search_Paths).

В настоящем игровом init подключаются `weapons` и `scripted_ents`:
[init.lua:19](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/lua/includes/init.lua:19).
Их таблицы заполняются вызовами регистрации; допускается `ClassNameOverride`,
поэтому имя файла может не совпадать с классом:
[weapons.lua:46](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/lua/includes/modules/weapons.lua:46),
[scripted_ents.lua:53](E:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/lua/includes/modules/scripted_ents.lua:53).
`weapons.GetList` возвращает зарегистрированные SWEP и даже после загрузки
не включает оружие, добавленное в spawnmenu вручную.
[weapons.GetList](https://wiki.facepunch.com/gmod/weapons.GetList).
`scripted_ents.GetList` также относится к уже зарегистрированным ENT.
[scripted_ents.GetList](https://wiki.facepunch.com/gmod/scripted_ents.GetList).

## Изолированный prototype

Файлы находятся только в [experiments/menu](../../experiments/menu/README.md).
Он добавляет вкладки Map / Run Quest settings к существующей странице
`ControllerNewGame` только при выбранном `run_quest`. Сохраняет существующие
выбор карты и штатную кнопку Start game. Динамически показывает Workshop
подписки, каталоги моделей, conventional weapon/entity кандидаты.
Выбранные данные проходят простую проверку и запись/чтение JSON.
На StartGame создаётся отдельный диагностический снимок.

**Это исследовательская схема** `kind="run_quest.menu.spike"`, не C1.
Она не исполняет аддоны, не назначает игровые параметры и не запускает
сервер своей командой. Результат сохраняется в
`data/run_quest/menu_spike/preset.json`; диагностический снимок —
`data/run_quest/menu_spike/last_start.json`.

Планируемые изменения при явном `-Apply`:

| Установленный путь относительно GarrysMod | Действие |
| --- | --- |
| `garrysmod/lua/menu/menu.lua` | Добавить один ограждённый guard/include block в конец; сохранить исходные байты. |
| `garrysmod/lua/menu/run_quest/menu_companion.lua` | Создать наш bridge; существующий файл не перезаписывать. |
| `garrysmod/html/js/run_quest/menu_companion.js` | Создать наш JS; существующий файл не перезаписывать. |

Установщик по умолчанию делает только dry run. `-Apply` создаёт backup и
manifest с полным GameRoot, версиями, исходным/установленным хешами и
точными путями. По умолчанию они хранятся вне игры в
`experiments/menu/.install-state/<id>/`.
Удаление восстанавливает исходные байты только при совпадении ожидаемого
хеша. После Steam update или сторонней правки оно останавливается, сохраняя
все файлы для ручного разбора. Изменённые payload-файлы также не удаляются.
Рекурсивное удаление папок игры не используется. Backup, manifest и созданные
во время будущего прогона пресеты сохраняются.

## Интеграция C1

Штатный `<gamemode>.txt` объявляет простые `rq_<key>` по
[API_V1](../contracts/API_V1.md) и определениям `RQ.Schema`: bool → CheckBox,
число → Numeric, строка/enum → Text. Enum в штатном UI остаётся текстом;
валидирует `RQ.Config`, а companion впоследствии может показать dropdown.
Сами определения типов/диапазонов/вариантов не дублируются в UI.

Полноценный preset имеет C1 envelope
`{schemaVersion=1,name=string,settings=table,layout=string?}`.
Структурированные loadout/world_items/radar_targets переходят через JSON,
а не через выдуманные типы штатного settings. Для listen server серверный
bootstrap может читать заранее выбранный preset из общей локальной DATA
папки и проверять его по C1. Конкретный ключ выбора файла/порядок применения
сначала закрепляет LEAD; текущий spike этот bootstrap не добавляет.
Для dedicated server файл должен быть отдельно доставлен на сервер или
импортирован серверным администратором: локальный DATA хоста не становится
удалённой файловой системой.

Menu realm не предоставляет прямой net callback в будущий server realm;
использование общего файла — штатно описанный способ косвенной связи.
[States / Realms](https://wiki.facepunch.com/gmod/States).
Запись `file.Write` относится к DATA, `.json` разрешён:
[file.Write](https://wiki.facepunch.com/gmod/file.Write).

До подтверждения preset write/read UI должен удерживать переход к StartGame.
Один `StartGame` hook отменить штатный запуск не может: его возврат не
проверяется в установленном JS. Для полной реализации потребуется обёртка
всех путей запуска, включая двойной щелчок по карте; затем подтверждение
записи и только потом вызов исходного StartGame. Исследовательский spike
просит явно сохранить данные, не обещая такого атомарного применения.

## Фактически выполненные проверки

- Прочитаны установленные appmanifest, menu Lua, menu HTML/JS и игровые
  модули регистрации; сопоставлены с официальными источниками.
- PowerShell scripts прошли Parser.ParseFile без ошибок; JS прошёл `node --check`.
- Lua bridge скомпилирован `load` через Lupa Lua 5.5. Это проверка синтаксиса,
  не GLua runtime/API. В исходнике не используются расширенные операторы GLua.
- Установщик вызван **без `-Apply`** для реального GameRoot; выведен план,
  файлы игры не записывались.
- [Verify-Installer.ps1](../../experiments/menu/Verify-Installer.ps1) выполнил
  установку/удаление только на временном fixture внутри experiments/menu:
  dry-run без записи, byte-for-byte восстановление, блокировка изменённого
  payload, блокировка имитации Steam update, повторное удаление. Все проверки
  прошли; fixture удалён после проверки границы пути.

**Не выполнены:** запуск GMod, отображение вкладки в CEF, menu mounted search
paths, список реальных установленных аддонов через engine API, создание
listen server, применение C1 и визуальное/физическое поведение модели.
R0-MENU как игровая приёмка остаётся открытой до этих проверок.

## Следующий игровой прогон после review

1. Закрыть игру, просмотреть dry run, применить companion явно, сохранить manifest.
2. Открыть GMod, выбрать Run Quest, New game; проверить вкладки Map / Run Quest,
   выбор карты и работу штатной кнопки запуска без Lua/CEF ошибок.
3. Сравнить статусы аддонов с обычным Addons menu; проверить включённый,
   выключенный, недокачанный addon и folder addon.
4. Выбрать модель и conventional классы; сохранить, проверить read-back,
   перезапустить меню и убедиться в сохранении выбранных значений.
5. После интеграции C1 создать listen server и сравнить нормализованный
   серверный config с JSON/ConVars, включая структурированные списки.
6. Проверить invalid/missing модель и класс, устаревший preset, смену
   gamemode, двойной щелчок по карте и повторный сервер.
7. Закрыть игру, dry-run uninstall, удалить через manifest, сравнить menu.lua
   с backup и проверить запуск штатного меню.
