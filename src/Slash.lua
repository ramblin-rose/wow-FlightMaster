-- Slash command dispatch. Options UI lives in Config.lua.
local AddOn = _G[select(1, ...)]
--------------------------------
function AddOn:InitSlash()
	AddOn:RegisterChatCommand(AddOn.String.CommandName, "OnSlashCommand")
end
--------------------------------
function AddOn:OnSlashCommand(...)
	local arg1 = ...
	if type(arg1) == "string" then
		arg1 = arg1:match("^(%S+)") or arg1
		arg1 = arg1:lower()
	end
	if arg1 == "w" then
		if AddOn.WipeFactionFlightTimes then
			AddOn:WipeFactionFlightTimes()
		end
	elseif arg1 == "sync" then
		if AddOn.PrintSyncStatus then
			AddOn:PrintSyncStatus()
		end
	elseif arg1 == "count" then
		AddOn:PrintFlightDataCount()
	elseif arg1 == "view" then
		AddOn:ShowFlightDataView()
	elseif arg1 == "syncinfo" then
		AddOn:ToggleSyncInfo()
	elseif arg1 == "synctest" then
		if AddOn.RunSyncConvergeTest then
			AddOn:RunSyncConvergeTest()
		end
	else
		AddOn:OpenOptions()
	end
end
