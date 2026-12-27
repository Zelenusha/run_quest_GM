# R0-MENU host companion spike

Изолированный исследовательский прототип. К установленной игре **не применён**.
Итог исследования и границы доказанного —
[docs/research/R0-MENU.md](../../docs/research/R0-MENU.md).

Он добавляет вкладку Run Quest к стандартной странице New game через отдельный
menu-state bridge. Это требует явной модификации внутреннего `menu.lua` хоста;
обычная подписка на gamemode такой установки не выполняет.
Прототип сохраняет диагностический JSON, но пока не применяет настройки C1.

Требуется PowerShell 7. Все команды запускать из этого каталога.

Просмотр точного плана установки без записи:

```powershell
.\Install-MenuCompanion.ps1 -GameRoot 'E:\SteamLibrary\steamapps\common\GarrysMod'
```

Только после review, при закрытой игре, явное применение:

```powershell
.\Install-MenuCompanion.ps1 -GameRoot 'E:\SteamLibrary\steamapps\common\GarrysMod' -Apply
```

Сохраните выведенный `manifest.json` и соседний `menu.lua.original`.
Резервная копия точная, побайтовая; manifest содержит SHA-256 до/после и
фиксированный список трёх затрагиваемых файлов. Собственные файлы пакета
не перезаписывают существующие. StateRoot по умолчанию — `.install-state`
в этом каталоге, его можно явно перенести через `-StateRoot`.
При ошибке частичной установки те же manifest и uninstall применимы для
восстановления. Backup и manifest сохраняются после удаления.

Просмотр плана удаления, затем явное восстановление:

```powershell
.\Uninstall-MenuCompanion.ps1 -ManifestPath '.\.install-state\<id>\manifest.json'
.\Uninstall-MenuCompanion.ps1 -ManifestPath '.\.install-state\<id>\manifest.json' -Apply
```

При изменении `menu.lua` после установки (например, обновлении Steam) или
изменении payload удаление остановится до первой записи. Нужно сравнить
текущий файл с backup вручную. Автоматически откатывать новую версию игры
поверх старой копии нельзя. Пустые созданные каталоги и пользовательские
`data/run_quest/menu_spike/*.json` намеренно сохраняются.

Проверка install/uninstall на одноразовом fixture **в репозитории**, без игры:

```powershell
.\Verify-Installer.ps1
```

Файлы payload устанавливаются в:

- `garrysmod/lua/menu/run_quest/menu_companion.lua`;
- `garrysmod/html/js/run_quest/menu_companion.js`.

В `garrysmod/lua/menu/menu.lua` добавляется только guard/include block.
JS рисует вкладку при выбранном `run_quest`, полученные строки вставляет через
`textContent`, а каталог стороннего Lua не исполняется. Имена weapon/entity
из файлов подписаны как кандидаты; динамические регистрации в них не входят.

Игра здесь не запускалась. Lua compilation, JS syntax check и fixture install
проверяют только часть поведения; реальный CEF/GLua прогон ещё необходим.
