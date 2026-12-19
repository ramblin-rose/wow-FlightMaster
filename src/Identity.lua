local AddOn = _G[select(1, ...)]
--------------------------------
function AddOn:GetClientFamily()
	local build = select(4, GetBuildInfo())
	if type(build) ~= "number" or build < 20000 then
		return "classic-era"
	end
	if build < 50000 then
		return "tbc"
	end
	return "mop"
end
--------------------------------
function AddOn:GetPlayerFaction()
	local faction = UnitFactionGroup("player")
	if faction == "Alliance" or faction == "Horde" then
		return faction
	end
	return "Neutral"
end
--------------------------------
function AddOn:GetSyncFaction()
	local faction = UnitFactionGroup("player")
	if faction == "Alliance" or faction == "Horde" then
		return faction
	end
end
