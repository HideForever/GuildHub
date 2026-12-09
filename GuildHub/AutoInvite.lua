-- GuildHub :: auto-invitar por susurro con palabras clave configurables
-- Nota: dentro de encuentros el cliente vuelve "secreto" el texto de los
-- susurros; en ese caso no se puede leer la palabra clave y se ignora.
local _, H = ...
local L = H.L
local Plain = H.Plain

local keywordSet, keywordSrc = {}, nil
local function Keywords()
	local cfg = H.db.autoinv
	if keywordSrc ~= cfg.keywords then
		keywordSrc = cfg.keywords
		wipe(keywordSet)
		for word in (cfg.keywords or ""):gmatch("[^,;]+") do
			word = H.Trim(word):lower()
			if word ~= "" then keywordSet[#keywordSet + 1] = word end
		end
	end
	return keywordSet
end

local function Matches(text)
	text = H.Trim(text):lower()
	local exact = H.db.autoinv.exact
	for _, kw in ipairs(Keywords()) do
		if exact then
			if text == kw then return true end
		elseif text:find(kw, 1, true) then
			return true
		end
	end
	return false
end

local function IsFriend(name)
	if C_FriendList and C_FriendList.GetFriendInfo then
		local ok, res = pcall(C_FriendList.GetFriendInfo, H.Short(name))
		if ok and res then return true end
	end
	return false
end

local function SenderAllowed(name)
	if H.IsBanned and H.IsBanned(name) then
		H.Print(L("No invito a %s: está en la lista negra."), H.Short(name))
		return false
	end
	local who = H.db.autoinv.who
	if who == "all" then return true end
	if who == "guild" then return H.InMyGuild(name) end
	if who == "guildfriends" then return H.InMyGuild(name) or IsFriend(name) end
	return false
end

local function CanInviteNow()
	if IsInGroup() and not (UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player"))) then
		return false, L("no sos líder ni asistente")
	end
	return true
end

local recent = {}

H:On("CHAT_MSG_WHISPER", function(text, sender)
	local cfg = H.db and H.db.autoinv
	if not cfg or not cfg.enabled then return end
	text, sender = Plain(text), Plain(sender)
	if not text or not sender then return end      -- texto secreto (encuentro activo)
	if not Matches(text) then return end
	local name = H.FullName(sender)
	if not SenderAllowed(name) then return end
	local now = GetTime()
	if recent[name] and now - recent[name] < 5 then return end
	recent[name] = now

	local ok, why = CanInviteNow()
	if not ok then H.Print(L("No puedo invitar a %s: %s."), H.Short(name), why) return end
	local size = GetNumGroupMembers()
	if size >= (cfg.maxSize or 40) then H.Print(L("Grupo lleno (%d): no invito a %s."), size, H.Short(name)) return end

	if IsInGroup() and not IsInRaid() and size >= 5 then
		if cfg.autoRaid then
			local okc = pcall(C_PartyInfo.ConvertToRaid)
			if not okc or not IsInRaid() then
				-- el cambio a banda puede tardar un instante; reintentar la invitación
				C_Timer.After(1, function()
					if IsInRaid() then C_PartyInfo.InviteUnit(name)
					else H.Print(L("Convertí el grupo en banda para invitar a %s."), H.Short(name)) end
				end)
				return
			end
		else
			H.Print(L("El grupo está completo. Activá 'convertir en banda' para invitar a %s."), H.Short(name))
			return
		end
	end
	C_PartyInfo.InviteUnit(name)
end)

-- Invitación masiva: lista de nombres (del organizador de raid).
function H.InviteList(names)
	local ok, why = CanInviteNow()
	if not ok then H.Print(L("No puedo invitar: %s."), why) return end
	local i = 0
	for _, name in ipairs(names) do
		i = i + 1
		C_Timer.After(i * 0.25, function()
			if IsInGroup() and not IsInRaid() and GetNumGroupMembers() >= 5 then pcall(C_PartyInfo.ConvertToRaid) end
			C_PartyInfo.InviteUnit(name)
		end)
	end
	if i > 0 then H.Print(L("Invitando a %d jugadores..."), i) end
end
