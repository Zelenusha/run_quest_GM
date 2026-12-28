-- Helicopter and departure camera are deferred by the author for the first version.
-- Invoke the old closure before removing hooks so a live Lua refresh removes its model too.
local cleanup=(hook.GetTable().ShutDown or {})["RunQuest.HelicopterCleanup"]
if cleanup then pcall(cleanup) end
hook.Remove("RunQuestSnapshot","RunQuest.Helicopter")
hook.Remove("Think","RunQuest.HelicopterPosition")
hook.Remove("CalcView","RunQuest.DepartureCamera")
hook.Remove("ShutDown","RunQuest.HelicopterCleanup")
