-- GuildHub :: catálogo de bandas y banners de eventos
-- Sólo las bandas disponibles en el servidor (lista fija). Los banners propios viven en Media\Banners
-- (los genera la herramienta tools\ConvertBanners.ps1 y quedan listados en H.BANNERS).
local _, H = ...
local L = H.L
H.BANNERS = H.BANNERS or {}

local BANNER_DIR = "Interface\\AddOns\\GuildHub\\Media\\Banners\\"

-- Bandas confirmadas para el lanzamiento (9/12). Para sumar una nueva, agregarla acá
-- o dejar su imagen en la carpeta Banners: aparece sola en el selector.
local STATIC = {
	{ key = "ony", name = "Guarida de Onyxia", en = "Onyxia's Lair", alias = { "onyxia" } },
	{ key = "hyjal", name = "La Cima Hyjal", en = "Hyjal Summit", alias = { "hyjal", "monte_hyjal", "mount_hyjal" } },
	{ key = "barrow", name = "Barrow Deeps", en = "Barrow Deeps", alias = { "barrow" } },
}

local function Catalog()
	local list = {}
	for _, r in ipairs(STATIC) do list[#list + 1] = { key = r.key, name = L(r.name) } end
	return list
end
-- Igual que la herramienta de conversión: minúsculas, sin tildes, separadores "_".
local ACCENTS = { ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ú"] = "u", ["ü"] = "u", ["ñ"] = "n",
	["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ú"] = "u", ["Ü"] = "u", ["Ñ"] = "n" }
local function Slug(s)
	if not s then return nil end
	for k, v in pairs(ACCENTS) do s = s:gsub(k, v) end
	s = s:lower():gsub("[^a-z0-9]+", "_"):gsub("^_+", ""):gsub("_+$", "")
	return s ~= "" and s or nil
end

-- Banners para tipos de evento (no son bandas): el archivo tiene que contener alguna de estas palabras.
local KIND_BANNER = {
	xmog = { "xmog", "transmog", "transfiguracion", "fashion", "moda" },
	other = { "custom", "personalizado" },
}

local function BannerKind(key)
	for kind, words in pairs(KIND_BANNER) do
		for _, w in ipairs(words) do
			if key == w or key:find(w, 1, true) then return kind end
		end
	end
end

local function BannerPath(key)
	local b = key and H.BANNERS[key]
	if b then return BANNER_DIR .. (b.file or key), b.w or 512, b.h or 256 end
end

-- Claves de archivo posibles para una banda: su clave, su nombre (en los dos idiomas) y alias.
local function RaidBannerKeys(raidKey, raidName)
	local out, seen = {}, {}
	local function Add(k) if k and not seen[k] then seen[k] = true; out[#out + 1] = k end end
	Add(raidKey); Add(Slug(raidName))
	local target = Slug(raidName)
	for _, r in ipairs(STATIC) do
		if r.key == raidKey or (target and (Slug(r.name) == target or Slug(L(r.name)) == target or Slug(r.en) == target)) then
			Add(r.key); Add(Slug(r.name)); Add(Slug(r.en))
			for _, a in ipairs(r.alias or {}) do Add(a) end
		end
	end
	return out
end

-- Opciones para el desplegable de bandas del editor de eventos.
function H.RaidItems()
	local out = { { value = false, text = L("— Elegir banda —") } }
	local used = {}
	for _, r in ipairs(Catalog()) do
		out[#out + 1] = { value = r.key, text = r.name }
		for _, k in ipairs(RaidBannerKeys(r.key, r.name)) do used[k] = true end
	end
	-- banners propios de bandas que no están en la lista (ej.: una banda nueva del servidor)
	local extra = {}
	for key, b in pairs(H.BANNERS) do
		if not used[key] and not BannerKind(key) then extra[#extra + 1] = { value = key, text = b.name or key } end
	end
	table.sort(extra, function(a, b) return a.text < b.text end)
	for _, it in ipairs(extra) do out[#out + 1] = it end
	return out
end

function H.RaidName(key)
	if not key then return nil end
	for _, r in ipairs(Catalog()) do if r.key == key then return r.name end end
	local b = H.BANNERS[key]
	return b and (b.name or key) or nil
end

-- Opciones de imagen: automática (según la banda o el tipo), cada banner propio, o ninguna.
function H.BannerItems()
	local out = { { value = false, text = L("Automática (según la banda o el tipo)") }, { value = "none", text = L("Sin imagen") } }
	local keys = {}
	for key in pairs(H.BANNERS) do keys[#keys + 1] = key end
	table.sort(keys)
	for _, key in ipairs(keys) do out[#out + 1] = { value = key, text = (L("Imagen: %s")):format(H.BANNERS[key].name or key) } end
	return out
end

-- Imagen del banner de un evento: devuelve ruta, ancho y alto de la imagen (o nil).
function H.EventBanner(ev)
	if not ev or ev.banner == "none" then return nil end
	if ev.banner then
		local p, w, h = BannerPath(ev.banner)
		if p then return p, w, h end
	end
	if ev.raid then
		for _, k in ipairs(RaidBannerKeys(ev.raid, H.RaidName(ev.raid) or ev.raidName)) do
			local p, w, h = BannerPath(k)
			if p then return p, w, h end
		end
	end
	-- banner del tipo de evento (transmog, personalizado)
	if ev.kind and KIND_BANNER[ev.kind] then
		local keys = {}
		for key in pairs(H.BANNERS) do keys[#keys + 1] = key end
		table.sort(keys)
		for _, key in ipairs(keys) do
			if BannerKind(key) == ev.kind then return BannerPath(key) end
		end
	end
	return nil
end
-- Pone una imagen en una textura recortándola (centrada) para llenar el marco sin deformarla.
function H.SetBanner(tex, path, iw, ih)
	if not path then tex:Hide() return false end
	tex:SetTexture(path)
	local fw, fh = tex:GetWidth(), tex:GetHeight()
	if not fw or fw <= 0 or not fh or fh <= 0 or not iw or not ih then
		tex:SetTexCoord(0, 1, 0, 1)
	else
		local fa, ia = fw / fh, iw / ih
		if fa > ia then
			local v = (ia / fa) / 2
			tex:SetTexCoord(0, 1, 0.5 - v, 0.5 + v)
		else
			local u = (fa / ia) / 2
			tex:SetTexCoord(0.5 - u, 0.5 + u, 0, 1)
		end
	end
	tex:Show()
	return true
end
