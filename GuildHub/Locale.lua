-- GuildHub :: idiomas
-- Los textos del código están en español; H.L(texto) devuelve la traducción
-- al idioma elegido (por ahora inglés, en Locale_en.lua). Las tablas de nombres
-- que se arman al cargar el archivo se registran con H.LT y se traducen en el
-- lugar cuando se conoce la preferencia (al cargar la base de datos).
local _, H = ...

H.EN = {}
H.lang = "es"

local active          -- diccionario en uso (nil = español)
local pending = {}    -- tablas registradas antes de saber el idioma

function H.L(s)
	if active and s ~= nil then return active[s] or s end
	return s
end

local function Translate(t, seen)
	seen = seen or {}
	if seen[t] then return end
	seen[t] = true
	for k, v in pairs(t) do
		if type(v) == "string" then
			local tr = active[v]
			if tr then t[k] = tr end
		elseif type(v) == "table" then
			Translate(v, seen)
		end
	end
end

function H.LT(t)
	if active then Translate(t) else pending[#pending + 1] = t end
	return t
end

-- Idioma del cliente: es si el juego está en español, en si no.
function H.ClientLang()
	local loc = GetLocale and GetLocale() or "enUS"
	return (loc == "esES" or loc == "esMX") and "es" or "en"
end

function H.ResolveLang(pref)
	if pref == "es" or pref == "en" then return pref end
	return H.ClientLang()
end

-- Se llama una sola vez, antes de GH_DB_READY. Cambiar de idioma requiere /reload.
function H.SetupLocale(pref)
	H.lang = H.ResolveLang(pref)
	if H.lang == "en" then
		active = H.EN
		for _, t in ipairs(pending) do Translate(t) end
	end
	pending = {}
end

H.LANGS = {
	{ value = "auto", text = "Automático (idioma del juego)" },
	{ value = "es", text = "Español" },
	{ value = "en", text = "English" },
}
H.LT(H.LANGS)
