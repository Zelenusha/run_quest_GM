# Run Quest: контракт реализации v1

Статус: первая рабочая версия для параллельной реализации. Глобальное
пространство имён — `RunQuest` (в модуле допускается `local RQ = RunQuest`).
Пути указаны относительно `gamemodes/run_quest/gamemode/`, если не оговорено иное.

## Владение

- LEAD: загрузчики, `contracts/`, `config/`, `core/`, `players/`, тестовый стенд.
- ADAPTER: `monsters/`, `items/`, их проверки и отчёт Adam.
- WORLD: `map/`, `objectives/`, `radar/`, `environment/`, сущности заданий.
- CLIENT: `client/`, `entities/weapons/weapon_rq_radar/`, companion главного меню.

Общие файлы и данный контракт изменяет LEAD. Модули используют обычный Lua 5.1
без расширенных операторов GLua; это позволяет исполнять чистую логику в тестах.

## Настройки C1

`RQ.Schema` возвращает определения плоских ключей без `rq_`.
ConVar имеет имя `rq_<key>`. Снимок `RQ.Config.Get()` содержит значения
под этими же ключами. Структурированные данные содержатся в полях
`runner_loadout`, `sf_loadout`, `world_items`, `radar_targets` (таблицы).
Пресет JSON: `{schemaVersion=1, name=string, settings=table, layout=string?}`.

Списки сохраняются отдельно в `data/run_quest/current_lists.json`:
`{schemaVersion=1, lists={runner_loadout, sf_loadout, world_items, radar_targets}}`.
Их ConVar служат runtime-зеркалами без `FCVAR_ARCHIVE`; `SetString` устанавливает
полный JSON после создания. При отсутствии валидного сохранения переносится
валидное значение соответствующего `rq_`-ключа из `cfg/server.vdf`.
`Config.Apply` проверяет запись / чтение списков до изменения ConVar.

Основные ключи:

| Ключ | Тип / значения |
| --- | --- |
| monster_control | `player` / `ai` |
| monster_provider | `adam` для обоих вариантов, `pill:<имя>` для игрока, `npc:<ключ>` или `nextbot:<класс>` для ИИ. До 128 байт. |
| monster_health | положительное число |
| monster_weapon_mode | `damage` / `stun` / `immune` |
| monster_death | `runners_win` / `respawn` |
| monster_respawn_delay | секунды |
| runner_hits | положительное целое |
| bunnyhop_enabled | bool; ручной прыжок с сохранением скорости |
| death_mode | `spectate` / `rescue` / `respawn` / `special_forces` |
| respawn_delay, sf_respawn_delay | секунды |
| rescue_mode | `in_place` / `safe_zone` / `item` |
| rescue_duration, rescue_item | секунды / класс предмета |
| round_duration | секунды; при `death_mode=respawn` должно быть больше нуля |
| use_round_timer | bool; обычное возрождение принудительно требует таймер |
| evacuation_duration, evacuation_radius | секунды / единицы карты |
| placement_mode | `manual` / `auto` |
| objective_cargo, objective_generators | bool |
| cargo_count, generator_count | целые |
| cargo_model | путь модели |
| objective_combine | `all` / `any` |
| objective_finish | `evacuate` / `instant_win` |
| carry_mode | `hands` / `inventory` |
| carry_limit, carry_slowdown | целое / доля замедления 0..0.9 |
| puzzle_levels, puzzle_size, puzzle_difficulty | целые / `easy`, `normal`, `hard` |
| generator_signal | `none` / `sound` / `marker` / `both` |
| radar_enabled, radar_radius | bool / единицы карты |
| radar_mode | `position` (точки с расстоянием) / `direction` (только направление) |
| radar_targets | список `cargo`, `generator`, `monster`, `evacuation` |
| fists_enabled | bool, автоматическая выдача штатного `weapon_fists` убегающим и спецназу |
| lighting | `day` / `night` |
| interference_enabled, interference_strength | bool / 0..1 |
| interference_trigger | `always` / `near_monster` / `damage` / `chase` |
| runner_loadout, sf_loadout | список `{class=string, ammo=number?}` |
| world_items | список `{class=string, count=number, respawn=number?}` |

Начальные значения и ещё не утверждённые частные политики маркируются в схеме
как инженерные настройки прототипа. Они не добавляются к подтверждённым
игровым требованиям без основания в обсуждении.

## Фазы и записи игрока C2

`RQ.Round` — чистый Lua-модуль с `new(config, randomIndex)`.
Фазы: `preparation`, `waiting`, `active`, `extraction`, `withdrawal`, `ended`.
Роли: `observer`, `runner`, `monster`, `special_forces`.

Запись игрока: `id`, `name`, `connected`, `human`, `ready`, `role`,
`alive`, `initialRunner`, `runnerEscaped`, `sfEscaped`, `result`,
`respawnAt`, `hitsRemaining`. Результат: `pending`, `win`, `lose`.
`runnerEscaped` и победа не обнуляются при переходе в спецназ.

Чистый модуль выдаёт очередь событий. Серверный мост применяет изменения
к сущностям GMod и вызывает `hook.Run("RunQuestEvent", event)`.
Событие — таблица `{type, roundId, playerId?, reason?, ...}`.
Типы: `phase_changed`, `round_started`, `role_changed`, `player_respawn`,
`runner_escaped`, `sf_escaped`, `round_deadline`, `round_ended`, `notice`.

Серверные точки доступа:

- `RQ.Game.GetState()` — текущий объект состояния раунда.
- `RQ.Game.GetPlayer(ply)` — запись состояния для сущности игрока.
- `RQ.Game.GetEntity(playerId)` — сущность игрока или nil.
- `RQ.Game.GetSnapshot(ply?)` — представление для клиента.
- `RQ.Game.ObjectivesComplete()` — сигнал о выполнении выбранных заданий.
- `RQ.Game.Escape(ply)` — завершить выдержанный отсчёт эвакуации.
- `RQ.Game.SendSnapshot(ply?)` — синхронизация.
- `RQ.Game.Try(where, fn)` — `xpcall` с диагностикой, возвращает `ok, result`.
- `RQ.Game.RecordError(where, message)` — последняя ошибка с картой / фазой /
  roundId, запись в `data/run_quest/last_error.txt` с ограничением частоты.

`RQ.PlayerRules` — чистая политика `IsRunning(phase)`,
`CanNoclip(phase, isAdmin, wantsOn)`, `CanInteract(phase, record, engineAlive, noclip)`.
`GM:PlayerNoClip` запрещает включение в `active` / `extraction` / `withdrawal`.
`Players.EnforceMovement` возвращает живых убегающих / спецназ из принудительного
`MOVETYPE_NOCLIP` в `MOVETYPE_WALK`; внутреннее движение Pill не заменяет.
`rq_debug_state` доступна администратору и показывает состояние его персонажа,
заданий и последнюю ошибку, без списка идентификаторов участников.

## WORLD C3

- `RQ.Map.GetLayout()` — `{schemaVersion=1, map, points, cargo={}, generators={}, world={}}`.
- `points`: `evacuation`, `dropoff`, `sf_spawn`, `runner_spawn`, `monster_spawn`, `safe_zone`.
- В сохранении позиция — `{x,y,z}`, угол — `{p,y,r}`; в runtime допускается Vector / Angle.
- `RQ.Map.GetPoint(name)` — Vector или nil.
- `RQ.Map.PrepareRound(config)` — восстановить / создать объекты раунда.
- `RQ.Map.CleanupRound()` — убрать принадлежащие раунду объекты.
- `RQ.Objectives.Start(config)` / `Cleanup()` — задания.
- `RQ.Objectives.GetSnapshot(ply?)` — счётчики и цели.
- `RQ.Objectives.GetTargets()` — список `{id, kind, pos, entity?, completed?}`.
- `RQ.Environment.Apply(mode)` / `Restore()` — освещение и небо на `gm_construct`.
  При отсутствии профиля сервер предупреждает хоста. Клиент применяет ночной
  фильтр перед HUD по `snapshot.config.lighting` только в активных фазах,
  включая эвакуацию и отход. Сообщение `rq_lightmap` обновляет карты освещения.
- `RQ.Radar.GetTargets(ply)` — разрешённые для радара цели в радиусе.
- `RQ.RadarMath.Bearing(dx, dy)` возвращает мировой угол в градусах либо nil для нулевой горизонтали.
  `ScreenDirection(bearing, viewYaw)` переводит угол в направление на экране.
  `Pointers(targets)` группирует совпадающие указатели и отдельно считает цели в центре.

Сущности заданий используют `Use` и серверную проверку расстояния / роли.
Также проверяются активная фаза, живое состояние движка / записи и ноуклип.
`Objectives.GetSnapshot` добавляет `carried`, `carryLimit`, `ready`;
`NW2Int("rq_carried")` обновляется при изменении груза. При Lua-refresh
сохраняются текущие сущности, конфигурация и счётчик сессий.
Генератор хранит завершённые уровни на сервере; клиент присылает только
линии и ID действующей сессии, не назначает себе выполнение.

## ADAPTER C4 / C5

- `RQ.Monsters.GetProviders(pillNames?)` возвращает каталог с `id`, `name`,
  `category`, необязательным `icon`, `installed` и `capabilities.player/ai`.
  Варианты с одинаковым классом NPC могут иметь разные ключи и параметры.
- `RQ.Monsters.Resolve(id, control)` возвращает запись или `nil, reason`.
  При применении настроек, сохранении пресета и запуске сервер проверяет
  доступность формы в Pill Base, ключ в `list.Get("NPC")` или возможность
  создать зарегистрированного NextBot. Отдельная обработка Adam сохраняется.
- `RQ.OpenMonsterPicker(control, selectedId, onPick)` возвращает клиентское
  окно выбора. Нажатие вызывает `onPick(id)` без спавна или превращения.
- `RQ.Monsters.Start(config, monsterPlayer?)` — создать Pill / AI; вернуть `ok, message?`.
- `RQ.Monsters.GetEntity()` — фактическая сущность монстра либо игрок.
- `RQ.Monsters.Cleanup()` — завершить превращение / удалить созданного ИИ.
- `RQ.Monsters.Respawn(config, monsterPlayer?)` — возврат монстра.
- `RQ.Items.GetCatalog()` — `{weapons={}, entities={}, models={}}`.
- `RQ.Items.GiveLoadout(ply, role, config)` — выдать соответствующий набор.
- `RQ.Items.SpawnWorld(config, layout)` / `CleanupWorld()` — предметы карты.

`GiveLoadout` после выбранного оружия выдаёт «Кулаки» и радар по их флагам.
При наличии класса в инвентаре повторно он не выдаётся. Отключение автоматической
выдачи сохраняет явные записи наборов. Для пресетов v1 без новых полей
используются `fists_enabled=true` и `radar_mode=position`. Оба поля входят в
общую схему настроек, сохраняя исходные пользовательские списки.

Монстр связывается с записью роли, а не только с классом сущности.
Серверный мост предоставляет `RQ.Game.IsMonsterEntity(ent)` и
`RQ.Game.RegisterMonsterEntity(ent)` для сопоставления атаки.

## Сеть и CLIENT C6 / C7

Имена сообщений (регистрируются LEAD): `rq_snapshot`, `rq_action`,
`rq_notice`, `rq_puzzle_open`, `rq_puzzle_result`, `rq_radar`, `rq_lightmap`,
`rq_catalog`, `rq_cargo_feedback`.
`rq_action` несёт таблицу с `action`, `roundId` и данными действия.
Действие администратора `request_catalog` принимает необязательные `pillNames`
из категорий Pills, до 512 имён. Клиент ограничивает размер подсказок до 20 000
байт с учётом ключей. Сервер самостоятельно проверяет каждое имя. Данные иконок,
параметры NPC и функции атак из запроса не принимаются.
Действия: `puzzle_submit`, `puzzle_close`, `drop_cargo`, `request_snapshot`.
LEAD-мост маршрутизирует запрос через `hook.Run("RunQuestAction", ply, data)`;
WORLD / CLIENT не создают собственный обработчик того же `net.Receive`.

`RQ.ClientState` содержит последний снимок. После получения вызывается
`hook.Run("RunQuestSnapshot", snapshot)`.

Снимок: `roundId`, `phase`, `enabled`, `deadline`, `now`, `reason`,
`players` (список записей C2), `selfId`, `config` (без служебных данных),
`objectives`, `evacuation` (`position`, `duration`, `progress`), `monster`.

Клиент показывает интерфейс по снимку. Общая готовность F4 обрабатывается
серверным `GM:ShowSpare2`, а не прямым изменением клиентского состояния.
Пакет `rq_radar` содержит `{roundId, mode, targets, status}`.
Сервер фильтрует цели по категориям, завершению и трёхмерному радиусу.
В режиме `position` каждая цель имеет формат `{kind, id, pos}`. В режиме
`direction` передаётся `{kind, id, bearing?}` без координат и дальности.
Если горизонтальные координаты совпадают, угол отсутствует. Клиент поворачивает
стрелки относительно текущего взгляда. Устаревший roundId отбрасывается.
У пакета предыдущего формата без mode подразумевается `position`.
Статусы: `ok`, `empty`, `inactive`, `objectives_unavailable`, `error`.
Ошибка одного получателя не прерывает обработку остальных. Клиент также
распознаёт старый пакет-массив, устаревшие данные показывает как отсутствие сигнала.

`rq_cargo_feedback` — серверный пакет для владельца груза:
`{roundId, sequence, kind, carried, delivered, total}`.
`kind`: `picked_up`, `dropped`, `delivered`. Клиент проверяет roundId и
монотонную sequence, обновляет счётчик и показывает уведомление; сдача
сопровождается звуком. Сервер сразу отправляет актуальный снимок получателю.

Большой каталог передаётся отдельно через `rq_catalog`: сжатый JSON порциями
до 60 000 байт; поля `UInt32 transferId`, `UInt16 index`, `UInt16 total`,
`UInt16 length`, затем `WriteData`. Каталог не включается в частые снимки раунда.

Администраторские `preset_save` (`name`, `settings?`) и `round_enable`
(`settings?`) принимают полный типизированный черновик формы. Пресет сначала
проверяется и записывается; лишь успешная запись применяет черновик.
`round_enable` применяет валидный черновик перед подготовкой карты. Пакеты
обрабатываются только с правами администратора и между раундами.

Клиентский `RQ.LoadoutEditor` — чистая модель трёх списков C1; обновление
каталога не заменяет выбранные значения. `RQ.CreateEquipmentEditor` — VGUI-форма.
`RQ.OpenSpawnPicker(kind, onPick)` открывает собственный
`SpawnmenuContentPanel`: `kind=model|weapon|world`. Callback получает путь модели
или класс; `false` оставляет окно открытым. Перехватываются только иконки
внутри своего окна, включая лениво созданные. Клики выбирают запись, перетаскивание
и контекстный спавн отключены. Поиск принадлежит окну; фиксированные хуки
штатного Q-поиска не переназначаются. Выбранные классы / модели проходят
обычную серверную проверку при применении настроек.
`bunnyhop_enabled` передаётся в движение живых убегающих / спецназа как
серверный `NW2Bool("rq_bhop_enabled")`. Монстр и наблюдатели его не получают.

## Управление модулем

Корневые загрузчики включают файлы явным списком. Исполнитель сообщает LEAD
имя каждого файла и realm (`shared`, `server`, `client`). Не редактирует
`init.lua`, `cl_init.lua`, `shared.lua` самостоятельно.
