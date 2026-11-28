-- Guild Union - lectura de la configuración desde la Información de hermandad
local _, HU = ...
local L = HU.L

HU:Saved({ char = { "infoBackup", "myOfficerRanks", "quickCfg" } })

-- (descripción del protocolo y detalles: ARCHITECTURE.md)

HU.ADDON_TITLE = "Guild Union"

function HU.CleanTitle(t)
    t = HU.Trim((tostring(t or "")):gsub("[%%|~:\r\n]", ""))
    if #t > 40 then t = HU.Utf8Cut(t, 40) end
    return t
end

-- Título de la comunidad: la línea GU:t:Nombre, o si no, la primera hermandad de la lista
function HU:Title()
    local cfg = self.cfg
    if cfg then
        if cfg.title and cfg.title ~= "" then return cfg.title end
        if cfg.guilds and cfg.guilds[1] then return HU.CleanTitle(cfg.guilds[1].name) end
    end
    return HU.ADDON_TITLE
end

-- GU:v:5.4.8 en la Información de la hermandad: versión mínima del addon (solo cifras y puntos)
function HU.ParseMinVersion(text)
    for raw in (text or ""):gmatch("[^\r\n]+") do
        local v = HU.Trim(raw):match("^[Gg][Uu]:[Vv]:%s*([%d%.]+)%s*$")
        if v and #v < 12 then return v end
    end
    return nil
end

-- (copia 150) Sala del canal fijada: una línea «GU:l:N» en la Información de MI hermandad
function HU.ParseLaneLock(text)
    for raw in (text or ""):gmatch("[^\r\n]+") do
        local v = HU.Trim(raw):match("^[Gg][Uu]:[Ll]:%s*(%d)%s*$")
        if v then return tonumber(v) end
    end
    return nil
end

-- Líneas GU: pegadas («GU:t:NombreGU:g:...», p. ej. de una nota de oficial cortada): cada una en la suya
function HU.SplitGlued(text)
    return (tostring(text or ""):gsub("([^\r\n])[ \t]*([Gg][Uu]:%a:)", "%1\n%2"))
end

-- Función pura (sin API del juego) para poder probarla fuera del juego
function HU.ParseConfigText(text)
    local cfg = { guilds = {}, byTag = {}, byName = {}, errors = {} }
    local exact = {}
    local found = false
    local function err(msg) table.insert(cfg.errors, msg) end

    for raw in HU.SplitGlued(text):gmatch("[^\r\n]+") do
        local line = HU.Trim(raw)
        -- vale "GU:c:..." y también el formato antiguo "HU:c:..."
        local kind, rest = line:match("^[Gg][Uu]:(%a):(.*)$")
        if not kind then kind, rest = line:match("^[Ww][Ll][Pp]:(%a):(.*)$") end
        if not kind then kind, rest = line:match("^[Hh][Uu]:(%a):(.*)$") end
        if kind then
            kind = kind:lower()
            -- (GU:v, el freno de versión, y GU:l, la sala fijada, se leen aparte: solas no hacen una comunidad, y una
            -- hermandad sola que las pone sigue siéndolo)
            found = found or (kind ~= "v" and kind ~= "l")
            if kind == "c" then
                local name, pass = rest:match("^([^:]*):?(.*)$")
                name, pass = HU.Trim(name), HU.Trim(pass)
                if name == "" then
                    err(L("Falta el nombre del canal en la línea GU:c"))
                elseif not name:match("^[%w]+$") then
                    err(L("El nombre del canal solo puede tener letras y números: ") .. name)
                elseif #name > 26 then
                    -- (el juego admite 31 letras y el carril le añade 5: LaneSuffix en Channel.lua)
                    err(L("El nombre del canal es demasiado largo (como mucho 26 letras)"))
                else
                    cfg.channel = name
                    cfg.password = (pass ~= "") and pass or nil
                end
            elseif kind == "t" then
                -- nombre de la comunidad (título del panel). Si no está, el de la primera hermandad
                local t = HU.CleanTitle(rest)
                if t ~= "" then cfg.title = t end
            elseif kind == "p" then
                -- hermandad principal: su maestro (y los gestores que nombre) son los que invitan
                local tag = HU.Trim(rest):upper()
                if tag:match("^%w+$") and #tag <= 6 then cfg.principal = tag end
            elseif kind == "e" then
                -- eco en /g (Echo.lua): GU:e:1 lo enciende para esta hermandad
                cfg.echo = HU.Trim(rest) == "1"
            elseif kind == "n" then
                -- cuántas líneas de la comunidad hay en notas de oficial (para pedirlas)
                cfg.noteLines = tonumber(rest:match("^(%d+)"))
            elseif kind == "r" then
                local tag, n = rest:match("^(%w+):(%d+)$")
                if tag and tonumber(n) then
                    cfg.officerMax = cfg.officerMax or {}
                    cfg.officerMax[tag:upper()] = tonumber(n)
                else
                    err(L("Línea GU:r no válida (ej.: GU:r:HU1:2): ") .. line)
                end
            elseif kind == "g" then
                local gname, tag = rest:match("^(.*):([^:]*)$")
                gname, tag = HU.Trim(gname), HU.Trim(tag):upper()
                if gname == "" or tag == "" then
                    err(L("Línea GU:g incompleta: ") .. line)
                elseif not tag:match("^%w+$") or #tag > 6 then
                    err(L("Etiqueta no válida (hasta 6 letras o números): ") .. tag)
                elseif cfg.byTag[tag] then
                    err(L("Etiqueta repetida: ") .. tag)
                elseif exact[gname] then
                    err(L("Hermandad repetida: ") .. gname)
                else
                    local g = { name = gname, tag = tag }
                    table.insert(cfg.guilds, g)
                    cfg.byTag[tag] = g
                    cfg.byName[gname:lower()] = g
                    exact[gname] = true
                end
            end
        end
    end

    if not found then return nil end
    if not cfg.channel then
        cfg.missingChannel = true
        err(L("Falta el canal: pon GU:c:Canal:clave en la nota de oficial del maestro"))
    end
    if #cfg.guilds == 0 then err(L("Falta al menos una línea GU:g:Nombre:ETIQ")) end
    cfg.ok = (#cfg.errors == 0)
    return cfg
end

-- GU:c:Canal:clave en una nota de oficial (así la contraseña no la ve cualquiera) [+ARCHITECTURE.md]
function HU.ParseChannelNote(note)
    if type(note) ~= "string" then return nil end
    local name, pass, e = note:match("[Gg][Uu]:[Cc]:(%w+):?(%w*)()")
    if not name then name, pass, e = note:match("[Ww][Ll][Pp]:[Cc]:(%w+):?(%w*)()") end
    if not name then
        if note:find("[Gg][Uu]:[Cc]:") or note:find("[Ww][Ll][Pp]:[Cc]:") then return nil, nil, true end
        return nil
    end
    local after = note:sub(e, e)
    if after ~= "" and not after:match("%s") then return nil, nil, true end
    return name, (pass ~= "" and pass or nil)
end

function HU.ParseOfficerNote(note)
    if type(note) ~= "string" then return nil end
    local name, pass = note:match("[Gg][Uu]:[Oo]:(%w+):?(%S*)")
    if not name then name, pass = note:match("[Ww][Ll][Pp]:[Oo]:(%w+):?(%S*)") end
    if not name then name, pass = note:match("[Hh][Uu]:[Oo]:(%w+):?(%S*)") end
    if not name then return nil end
    return name, (pass ~= "" and pass or nil)
end

local lastKey
local lastErrors
local INFO_WAIT, infoRetry = 45, false

-- Una lectura que rompería una configuración que funcionaba no se cree a la primera: se le pide la
-- lista de hermandad al servidor y solo vale si, cuando la vuelve a dar, la Información sigue igual. [+ARCHITECTURE.md]
local DOUBT_MIN, DOUBT_MAX, DOUBT_RETRY = 20, 120, 25
local doubt -- { sig, t, v }: la lectura dudosa, cuándo se vio y con qué entrega de la lista
local function Doubt(self, sig)
    local now = GetTime()
    if not doubt or doubt.sig ~= sig then
        doubt = { sig = sig, t = now, v = self.rosterVersion or 0 }
        self:RequestRoster(true)
    else
        local waited = now - doubt.t
        local delivered = (self.rosterVersion or 0) > doubt.v
        if (waited >= DOUBT_MIN and delivered) or waited >= DOUBT_MAX then
            doubt = nil
            return false
        end
    end
    self:Debug("Información de hermandad dudosa: se espera a que el servidor la vuelva a dar")
    if not doubt.timer then
        doubt.timer = true
        local d = doubt
        HU.After(DOUBT_RETRY, function()
            d.timer = nil
            if doubt ~= d then return end
            HU:RequestRoster(true)
            HU:RefreshConfig()
        end)
    end
    return true
end

-- El canal y la contraseña: los reparte el addon desde la nota de oficial (lo más nuevo manda).
-- Si alguien los sigue teniendo en la Información de hermandad, valen hasta que llegue lo de la nota.
local function UseNetChannel(cfg, net)
    cfg.chanInInfo = cfg.channel ~= nil
    if not (net and net.channel) then return end
    cfg.channel, cfg.password = net.channel, net.pass
    cfg.chanFromNote = true
    if cfg.missingChannel then
        for i = #cfg.errors, 1, -1 do
            if cfg.errors[i]:find(L("Falta el canal"), 1, true) then table.remove(cfg.errors, i) end
        end
        cfg.ok = (#cfg.errors == 0)
    end
end

---------------------------------------------------------------------------
-- Hermandad sola (Jorge, 27/11): sin líneas GU: en la Información, la hermandad funciona igual dentro de sí misma
-- (Eventos, Comercio, encargos, Oficiales), con una etiqueta propia y sin canal [+ARCHITECTURE.md]
---------------------------------------------------------------------------
local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local soloName, soloTag -- (la última calculada: TagLabel la pide en cada línea del chat)
function HU.SoloTag(gname)
    gname = tostring(gname or ""):lower()
    if gname == soloName then return soloTag end
    local h = 5381
    for i = 1, #gname do h = (h * 33 + gname:byte(i)) % 2147483647 end
    h = h % 60466176 -- (36^5: cinco letras)
    local out = {}
    for i = 5, 1, -1 do
        local d = h % 36
        out[i] = B36:sub(d + 1, d + 1)
        h = math.floor(h / 36)
    end
    soloName, soloTag = gname, "S" .. table.concat(out):upper()
    return soloTag
end
-- (lo que se enseña de la etiqueta de mi hermandad sola, que no le dice nada a nadie: las iniciales de su nombre)
local function Initials(gname)
    local out = {}
    for w in tostring(gname or ""):gmatch("%S+") do
        local c = w:match("%w")
        if c and #out < 6 then out[#out + 1] = c:upper() end
    end
    return #out > 0 and table.concat(out) or "?"
end
function HU:TagLabel(tag)
    if tag ~= nil and self.guildName and tag == HU.SoloTag(self.guildName) then return Initials(self.guildName) end
    return tag
end
function HU:IsSolo() return self.cfg ~= nil and self.cfg.solo == true end
function HU:HasCommunity() return self.myTag ~= nil and self.cfg ~= nil and not self.cfg.solo end

-- (lo de mi hermandad, a la etiqueta de ahora: lo de la hermandad sola, siempre; lo de la etiqueta de antes, si es la
-- misma hermandad. Quien cambia de hermandad no se lleva nada)
local function MoveMine(self, wasTag, wasGuild, gname)
    if not self.myTag then return end
    if wasTag and wasGuild == gname then self:MovePackTag(wasTag, self.myTag) end
    self:MovePackTag(HU.SoloTag(gname), self.myTag)
end

local function UseSolo(self, gname, wasTag, wasGuild, quick)
    local tag = HU.SoloTag(gname)
    local g = { name = gname, tag = tag }
    self.cfg = { guilds = { g }, byTag = { [tag] = g }, byName = { [gname:lower()] = g }, errors = {}, ok = true, solo = true,
        quick = quick }
    self.myTag, self.guildName = tag, gname
    self:Debug("Hermandad sola (sin líneas GU: en la Información). Etiqueta:", tag)
    -- (la próxima vez, ya al entrar: con la Información vacía se esperaba hasta 45 s. Si esta hermandad tenía comunidad,
    -- una vez, el aviso: puede que alguien haya borrado las líneas sin querer, y sin ellas no llega el chat de las otras)
    local q = self.db.quickCfg
    if type(q) == "table" and not q.solo and q.guild == gname then
        self:Print(L("Tu hermandad ya no tiene las líneas de la comunidad (GU:g) en la Información de hermandad: sigues con el addon como hermandad sola, sin las otras hermandades. Si no es a propósito, avisa a tu maestro o a un oficial."))
    end
    if not (type(q) == "table" and q.solo and q.guild == gname) then self.db.quickCfg = { guild = gname, solo = true, t = time() } end
    MoveMine(self, wasTag, wasGuild, gname)
    self:ApplyChannels()
    self:Changed("config")
end

---------------------------------------------------------------------------
-- Hermandades donde GuildUnion no funciona (Jorge, 28/11: le echaron de ellas y subieron una copia de su addon como
-- suya). Ahí el addon no arranca: sin configuración, sin mandar nada y con un aviso, una vez [+ARCHITECTURE.md]
---------------------------------------------------------------------------
local BLOCKED = { ["we love pvp"] = true, ["we løve pvp"] = true, ["we lôve pvp"] = true }
function HU.BlockedGuild(gname) return type(gname) == "string" and BLOCKED[gname:lower()] == true end
local blockSaid
local function Block(self, gname)
    self.cfg, self.myTag, self.guildName, self.blockedGuild = nil, nil, gname, gname
    self:ApplyChannels()
    self:Changed("config")
    if blockSaid ~= gname then
        blockSaid = gname
        self:Print(string.format(L("GuildUnion no está disponible para la hermandad %s."), gname))
    end
end

-- Arranque rápido: al entrar, el juego tarda unos segundos en dar la Información de hermandad y la [+ARCHITECTURE.md]
function HU:QuickConfig()
    if self.cfg or not IsInGuild() then return false end
    local q = self.db.quickCfg
    if type(q) ~= "table" or type(q.guild) ~= "string" then return false end
    -- (si el juego ya dice la hermandad y no es la de entonces, no vale. Si es la misma, vale [+ARCHITECTURE.md]
    local gname = GetGuildInfo("player")
    if gname and gname ~= q.guild then return false end
    if not gname and time() - (tonumber(q.t) or 0) > 7 * 86400 then return false end
    if HU.BlockedGuild(q.guild) then return false end
    if q.solo then
        UseSolo(self, q.guild, nil, nil, true)
        return true
    end
    if type(q.text) ~= "string" then return false end
    local cfg = HU.ParseConfigText(q.text)
    if not cfg then return false end
    self:MergeNetGuilds(cfg)
    UseNetChannel(cfg, self.db.netChan)
    local mine = cfg.byName[q.guild:lower()]
    if not cfg.ok or not cfg.channel or not mine then return false end
    cfg.quick = true
    self.cfg, self.myTag, self.guildName = cfg, mine.tag, q.guild
    MoveMine(self, nil, nil, q.guild)
    self:Debug("Arranque rápido con la configuración guardada. Canal:", HU.MaskChannel(cfg.channel))
    self:ApplyChannels()
    self:Changed("config")
    return true
end

-- Migración 1 del personaje: versiones de antes guardaban esto para toda la cuenta; pasa a este
-- personaje solo si es de su hermandad. Necesita la Información (la de RefreshConfig)
HU:RegisterMigration("char", 1, "de la cuenta al personaje", function(adb, cdb, info)
    if cdb.migrated then return true end -- (ya lo hizo una versión de antes)
    if not info then return false end
    local gname, text = info.guild, info.text
    cdb.migrated = true -- (lo siguen mirando las versiones de antes: no lo repiten si se vuelve a una)
    if adb.netCfg and adb.netCfg.guild == gname then cdb.netCfg = adb.netCfg end
    if adb.infoBackup and adb.infoBackup.guild == gname then cdb.infoBackup = adb.infoBackup end
    local c0 = HU.ParseConfigText(text)
    if adb.netChan and c0 and c0.byName[gname:lower()] and c0.byTag[adb.netChan.tag or ""] then cdb.netChan = adb.netChan end
    if adb.pinned and c0 and c0.byName[gname:lower()] then cdb.pinned = adb.pinned end
    if type(adb.extraChans) == "table" and next(adb.extraChans) and c0 then cdb.extraChans = adb.extraChans end
    return true
end)

function HU:RefreshConfig(force)
    if not IsInGuild() then
        self:Debug("Sin hermandad")
        self:SetGuildMin(nil)
        self.cfg, self.myTag, self.guildName, self.blockedGuild = nil, nil, nil, nil
        lastKey = nil
        self:ApplyChannels()
        self:Changed("config")
        return
    end

    local gname = GetGuildInfo("player")
    if not gname then return end -- todavía no ha cargado
    if HU.BlockedGuild(gname) then lastKey = nil; return Block(self, gname) end
    self.blockedGuild = nil
    local wasTag, wasGuild = self.myTag, self.guildName
    local text = self:GuildInfoText()
    if not text then return end -- (restricción del juego: se mantiene lo que había)
    -- al entrar, el juego da la Información vacía unos segundos: se espera a que llegue (antes se tiraba
    -- de la copia guardada o recibida, que podía ser vieja, y salían errores falsos que luego se iban)
    if not text:find("%S") and GetTime() - (HU.loginT or GetTime()) < INFO_WAIT then
        if not infoRetry then
            infoRetry = true
            HU.After(3, function() infoRetry = false; HU:RefreshConfig() end)
        end
        return
    end
    -- (versión mínima: solo de la Información de MI hermandad, tal cual, antes de juntarle nada)
    self:SetGuildMin(HU.ParseMinVersion(text))
    -- (y la sala fijada, igual: de la Información de MI hermandad)
    self:SetLaneLock(HU.ParseLaneLock(text))
    -- (las migraciones que esperan a la Información de la hermandad: ver «de la cuenta al personaje»)
    self:RunMigrations({ guild = gname, text = text })
    -- recién unida a la comunidad: el juego puede tardar en devolver la Información nueva
    if self.joinedText and not HU.ParseConfigText(text) then text = self.joinedText end
    -- más líneas de la comunidad en las notas de oficial (las leen los oficiales y las reparten)
    -- (copia de lo que el juego no dejó escribir en la Información: ver CheckInfoWritten)
    local bk = self.db.infoBackup
    if bk and bk.guild == gname and not text:find("[Gg][Uu]:[Gg]:") then text = bk.text end
    local nc = self.db.netCfg
    if nc and nc.guild and nc.guild ~= gname then nc = nil end -- (era de otra hermandad)
    local extra = self.noteCfgText or (nc and nc.text)
    if extra and HU.MergeConfigText then text = HU.MergeConfigText(text, extra) end
    local net = self.db.netChan
    local key = gname .. "\0" .. text .. "\0" .. (net and (net.channel .. (net.pass or "") .. (net.t or 0)) or "")
        .. "\0" .. (self:NetGuildsKey() or "")
    if not force and key == lastKey then return end
    lastKey = key

    self.guildName = gname
    local cfg = HU.ParseConfigText(text)
    if cfg and self.MergeNetGuilds then self:MergeNetGuilds(cfg) end
    -- (sin hermandades, o sin la mía, teniendo una configuración buena: puede ser que el juego haya dado
    -- la Información vacía o a medias, p. ej. al cambiar de zona. Se espera a la siguiente entrega)
    local broken = not cfg or #cfg.guilds == 0 or not cfg.byName[gname:lower()]
    if broken and self.cfg and self.cfg.ok and not self.cfg.solo and self.myTag then
        if Doubt(self, gname .. "\0" .. text) then
            lastKey = nil
            return
        end
    else
        doubt = nil
    end
    if not cfg then
        -- (recién entrado con la configuración guardada: la Información de hermandad aún puede venir
        -- vacía. No se sale del canal por eso en los primeros 30 s)
        if self.cfg and self.cfg.quick and GetTime() - (HU.loginT or 0) < 30 then return end
        return UseSolo(self, gname, wasTag, wasGuild)
    end

    UseNetChannel(cfg, net)

    local mine = cfg.byName[gname:lower()]
    if not mine then
        table.insert(cfg.errors, L("Tu hermandad (") .. gname .. L(") no aparece en ninguna línea GU:g"))
        cfg.ok = false
    end
    self.cfg = cfg
    self.myTag = mine and mine.tag or nil
    MoveMine(self, wasTag, wasGuild, gname)

    -- solo falta el canal: no es un error, llegará de un oficial conectado
    local onlyWaiting = cfg.missingChannel and not cfg.chanFromNote and #cfg.errors == 1
    if onlyWaiting then
        self:Debug("Esperando a que un oficial pase el canal")
    elseif not cfg.ok then
        local errText = table.concat(cfg.errors, " | ")
        if errText ~= lastErrors then
            lastErrors = errText
            self:Print(L("|cffff4444Hay errores en la configuración:|r"))
            for _, e in ipairs(cfg.errors) do self:Print("  - " .. e) end
        end
    else
        lastErrors = nil
        self:Debug("Config OK. Canal:", HU.MaskChannel(cfg.channel), "Hermandades:", #cfg.guilds, "Mi etiqueta:", self.myTag)
        -- (para el arranque rápido de la próxima vez; solo se escribe si ha cambiado)
        local q = self.db.quickCfg
        if mine and cfg.channel and (type(q) ~= "table" or q.text ~= text or q.guild ~= gname or time() - (q.t or 0) > 86400) then
            self.db.quickCfg = { guild = gname, text = text, t = time() }
        end
    end
    self:ApplyChannels()
    self:Changed("config")
end

function HU:OtherTags()
    local out = {}
    if not self.cfg then return out end
    for _, g in ipairs(self.cfg.guilds) do
        if g.tag ~= self.myTag then out[#out + 1] = g.tag end
    end
    return out
end

---------------------------------------------------------------------------
-- Nombre y color de cada hermandad (para el chat y el panel)
---------------------------------------------------------------------------
local GUILD_COLORS = {
    { 0.20, 1.00, 0.60 }, { 0.40, 0.72, 1.00 }, { 1.00, 0.70, 0.30 },
    { 0.90, 0.50, 0.95 }, { 1.00, 0.90, 0.40 }, { 0.45, 1.00, 0.95 },
    { 1.00, 0.50, 0.50 }, { 0.70, 0.90, 0.40 },
}

function HU:GuildColor(tag)
    -- color elegido por los oficiales (se reparte a todos)
    local c = tag and self.db and self.db.guildColors and self.db.guildColors[tag]
    if c and c.hex then
        local r, g, b = tonumber(c.hex:sub(1, 2), 16), tonumber(c.hex:sub(3, 4), 16), tonumber(c.hex:sub(5, 6), 16)
        if r and g and b then return r / 255, g / 255, b / 255 end
    end
    if self.cfg and tag then
        for i, g in ipairs(self.cfg.guilds) do
            if g.tag == tag then
                local col = GUILD_COLORS[((i - 1) % #GUILD_COLORS) + 1]
                return col[1], col[2], col[3]
            end
        end
    end
    return 0.8, 0.8, 0.8
end

function HU:GuildColorHex(tag)
    local r, g, b = self:GuildColor(tag)
    return string.format("%02x%02x%02x", math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

function HU:GuildName(tag)
    local g = self.cfg and tag and self.cfg.byTag[tag]
    return g and g.name or (tag or "")
end

---------------------------------------------------------------------------
-- Maestro y oficiales
---------------------------------------------------------------------------
-- Rangos de oficial fijados a mano: del 1 al N con GU:r:ETIQ:N (si está, manda)
function HU:OfficerMax(tag)
    return (self.cfg and self.cfg.officerMax and tag and self.cfg.officerMax[tag]) or nil
end

-- Rangos de oficial por permisos: en mi hermandad, los que tienen marcada la casilla «Oficial» del
-- Control de hermandad; en las otras, lo que manda su enlace con los nombres de los rangos (RN) [+ARCHITECTURE.md]
local OFFICER_FLAG = 22
local myOfficers, myOfficersT = nil, -1e9
HU.officerRanks = HU.officerRanks or {}   -- [tag] = { [rankIndex] = true }

local function ReadMyOfficerRanks()
    local get = C_GuildInfo and C_GuildInfo.GuildControlGetRankFlags
    if not (get and IsInGuild() and GuildControlGetNumRanks) then return nil end
    local set, any = {}, false
    for order = 2, GuildControlGetNumRanks() do
        local ok, flags = pcall(get, order)
        if ok and type(flags) == "table" then
            any = true
            if flags[OFFICER_FLAG] then set[order - 1] = true end
        end
    end
    return any and set or nil
end

function HU:MyOfficerRanks()
    if GetTime() - myOfficersT > 30 then
        myOfficersT = GetTime()
        local set = ReadMyOfficerRanks()
        if set then
            myOfficers = set
            if self.db then self.db.myOfficerRanks = set end
        elseif not myOfficers and self.db and type(self.db.myOfficerRanks) == "table" then
            myOfficers = self.db.myOfficerRanks
        end
    end
    return myOfficers
end
function HU:ForgetMyOfficerRanks() myOfficersT = -1e9 end

function HU:OfficerRanksOf(tag)
    if not tag then return nil end
    if tag == self.myTag then return self:MyOfficerRanks() end
    return self.officerRanks[tag]
end

-- "1,2": los rangos de oficial de mi hermandad, para mandarlos. "0": ninguno aparte del maestro.
-- "": no se saben (no he podido leer los permisos)
function HU:MyOfficerRanksText()
    local set = self:MyOfficerRanks()
    if not set then return "" end
    local out = {}
    for idx in pairs(set) do out[#out + 1] = idx end
    if #out == 0 then return "0" end
    table.sort(out)
    return table.concat(out, ",")
end

-- Aviso para el asistente: qué rangos de mi hermandad cuentan como oficiales en GuildUnion
function HU:OfficerRanksNote()
    local names, set, list = self:MyRankNames(), self:MyOfficerRanks(), {}
    local max = self:OfficerMax(self.myTag)
    for i = 2, #names do
        local idx = i - 1
        if (max and idx <= max) or (not max and set and set[idx]) then list[#list + 1] = names[i] end
    end
    local who = #list > 0 and ("|cffffd100" .. table.concat(list, ", ") .. "|r") or L("ninguno (solo el maestro)")
    if not set and not max then who = L("no se pueden leer los permisos de los rangos; de momento, el rango justo debajo del maestro") end
    return L("Oficiales de tu hermandad en GuildUnion: ") .. who
        .. L("\n|cff999999(los rangos con la casilla «Oficial» marcada en Control de hermandad; para cambiarlo, cambia esa casilla)|r")
end

-- "gm", "officer" o nil
function HU:RankRole(tag, rankIndex)
    if rankIndex == nil then return nil end
    if rankIndex == 0 then return "gm" end
    local max = self:OfficerMax(tag)
    if max then return rankIndex <= max and "officer" or nil end
    local set = self:OfficerRanksOf(tag)
    if set then return set[rankIndex] and "officer" or nil end
    -- (sin saberlo todavía, o la otra hermandad lleva una versión sin esto: como antes, solo el 1)
    return rankIndex == 1 and "officer" or nil
end

HU:On("GUILD_RANKS_UPDATE", function() HU:ForgetMyOfficerRanks(); HU:Changed("members") end)
HU:OnStart(function()
    for tag, set in pairs(HU.db.officerRanks or {}) do
        if type(set) == "table" and not HU.officerRanks[tag] then HU.officerRanks[tag] = set end
    end
end)

-- maestro: corona; admin: dos espadas cruzadas en rojo; oficial: las espadas normales [+ARCHITECTURE.md]
HU.ICON_GM = "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:15:15:0:-1|t"
HU.ICON_OFFICER = "|TInterface\\CharacterFrame\\UI-StateIcon:16:16:0:-1:64:64:34:62:2:30|t"
HU.ICON_ADMIN = "|TInterface\\CharacterFrame\\UI-StateIcon:16:16:0:-1:64:64:34:62:2:30:255:70:60|t"
HU.ADMIN_COLOR = { 1, 0.27, 0.24 }

function HU:RoleIcon(role)
    if role == "gm" then return self.ICON_GM end
    if role == "admin" then return self.ICON_ADMIN end
    if role == "officer" then return self.ICON_OFFICER end
    return ""
end

-- Admin: el rango de oficial más alto bajo el maestro, solo si la hermandad tiene más de un rango de
-- oficial (con uno solo, todos son oficiales sin más) (Jorge, 12/11: «gm, admin, ofi»)
function HU:IsAdminRank(tag, rankIndex)
    if not rankIndex or self:RankRole(tag, rankIndex) ~= "officer" then return false end
    local max = self:OfficerMax(tag)
    if max then return max >= 2 and rankIndex == 1 end
    local set = self:OfficerRanksOf(tag)
    if not set then return false end
    local first, n
    n = 0
    for idx, on in pairs(set) do
        local i = tonumber(idx)
        if i and on then
            n = n + 1
            if not first or i < first then first = i end
        end
    end
    return n >= 2 and rankIndex == first
end

-- ¿Es moderador del canal del chat unido? (lo dice su addon al saludar, o lo veo en el canal)
function HU:IsChannelMod(name)
    local k = self:Key(name)
    if not k then return false end
    -- (la forma rápida: la completa monta la lista entera del canal, y esto se mira al pintar)
    if k == self:MeKey() then return self:AmIModFast() or false end
    if self.chanMods and self.chanMods[k] then return true end
    local p = (self.guildPeers and self.guildPeers[k]) or (self.remote and self.remote[k])
    return p and p.mod and true or false
end

-- "gm", "admin", "officer" o nil, para un jugador concreto (solo para pintar: lo que puede hacer cada
-- uno lo sigue diciendo RankRole, que no distingue admin de oficial)
function HU:RoleOf(_, tag, rankIndex)
    local role = self:RankRole(tag, rankIndex)
    if role == "officer" and self:IsAdminRank(tag, rankIndex) then return "admin" end
    return role
end

-- Pone la corona o las espadas en una textura (las filas de la lista) [+ARCHITECTURE.md]
local rankMemo, rankMemoN, RANK_MEMO_SECS = {}, 0, 5
local RankInfoSlow
function HU:RankInfoOf(name)
    local k = self:Key(name)
    if not k then return nil end
    local e = self.roster[k]
    if e then return self.myTag, e.rankIndex end
    local now = GetTime()
    local m = rankMemo[k]
    if m and now - m.t < RANK_MEMO_SECS then return m.tag, m.idx end
    local tag, idx = RankInfoSlow(self, k)
    if rankMemoN > 2000 then rankMemo, rankMemoN = {}, 0 end
    if not m then rankMemoN = rankMemoN + 1 end
    rankMemo[k] = { t = now, tag = tag, idx = idx }
    return tag, idx
end
function RankInfoSlow(self, k)
    for tag, r in pairs(self.remoteRoster) do
        local m = r.byKey and r.byKey[k]
        if m and not m.weak then return tag, m.rankIndex end
        if not r.byKey then
            for _, m2 in ipairs(r.members) do
                if m2.name:lower() == k and not m2.weak then return tag, m2.rankIndex end
            end
        end
    end
    -- (db.rankCache, los rangos vistos antes, solo se leía aquí si además salía en la lista completa de
    -- su hermandad, que ya no existe: hoy se guarda pero no se usa. Ver docs/fallos-conocidos.md, 2)
    return nil
end

-- Los niveles de las listas completas de las otras hermandades (paquete MB, Packs/Members.lua), por nombre: el índice
-- se rehace solo si cambian esos paquetes, no con cada línea del chat (son miles de miembros) [+ARCHITECTURE.md]
local mbLevels, mbDirty, mbSig = {}, true, nil
HU:Listen("CHANGED", function(what) if what == "unionMembers" or what == "config" then mbDirty = true end end)
-- (lo que forma el índice: de cada hermandad, las huellas de los trozos de su paquete y cuántos están comprobados)
local function MBSig()
    local parts = {}
    for _, tag in ipairs(HU:OtherTags()) do
        local p = HU:PackGet(tag, "MB")
        parts[#parts + 1] = tag .. ":" .. tostring((HU:PackProgress(tag, "MB"))) .. ":" .. table.concat(p and p.h or {}, ".")
    end
    return table.concat(parts, "|")
end
local function MBLevels()
    if not mbDirty then return mbLevels end
    mbDirty = false
    local sig = MBSig()
    if sig == mbSig then return mbLevels end
    mbSig, mbLevels = sig, {}
    for _, tag in ipairs(HU:OtherTags()) do
        for _, m in ipairs(HU:PackedMembers(tag)) do
            if m.level > 0 then mbLevels[m.name:lower()] = m.level end
        end
    end
    return mbLevels
end

local function GoodLevel(v) return type(v) == "number" and not HU.Secret(v) and v > 0 end
-- El nivel de alguien de la unión, si se sabe: de la lista de mi hermandad, de las ligeras de las otras (RB) o de sus
-- listas completas (MB). Para el chat, con db.chatLevel (Jorge, 24/11; 25/11: «de todos los pj de la guild»)
-- [+ARCHITECTURE.md]
function HU:LevelOf(name)
    local k = self:Key(name)
    if not k then return nil end
    local e = self.roster[k]
    local lv = e and e.level
    if lv == nil then
        for _, r in pairs(self.remoteRoster) do
            local m = r.byKey and r.byKey[k]
            if not r.byKey then
                for _, m2 in ipairs(r.members or {}) do if m2.name:lower() == k then m = m2; break end end
            end
            if m then lv = m.level; break end
        end
    end
    if not GoodLevel(lv) then lv = MBLevels()[k] end
    return GoodLevel(lv) and lv or nil
end

HU:Module("Config", { "Channel", "Community", "Core", "Guard", "Net/Packs", "NoteConfig", "Packs/Members", "Popup", "Ranks", "Roster" })
