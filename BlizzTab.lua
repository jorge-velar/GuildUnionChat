-- Guild Union Reduce - todo dentro de la ventana de hermandad de Blizzard: [+ARCHITECTURE.md]
local _, HU = ...
local L = HU.L

-- Formato de texto del chat (botones de Ajustes): delante del nombre, "dot" (punto del color de la
-- hermandad) o "tag" (<ETIQUETA>)
HU:Saved({ account = { chatMark = "dot", "chatLevel" } })

local tab, panel
local KEEP = 60                 -- últimas líneas de otras hermandades que se repintan al volver al chat
local recent = { main = {}, off = {} }   -- (las del chat general y las del de oficiales, cada una con el suyo)

local function Win() return _G.CommunitiesFrame end

-- ¿Qué chat de mi hermandad enseña la ventana? «main» (el general), «off» (el de oficiales) o nil
local function ShownKind()
    local f = Win()
    if not (f and f:IsShown() and f.Chat and f.Chat:IsShown() and f.Chat.MessageFrame) then return nil end
    local clubId = f.GetSelectedClubId and f:GetSelectedClubId()
    local streamId = f.GetSelectedStreamId and f:GetSelectedStreamId()
    if not (clubId and streamId and C_Club) then return nil end
    local ok, info = pcall(C_Club.GetClubInfo, clubId)
    if not ok or not info or info.clubType ~= Enum.ClubType.Guild then return nil end
    local ok2, s = pcall(C_Club.GetStreamInfo, clubId, streamId)
    if not (ok2 and type(s) == "table") then return nil end
    if s.streamType == Enum.ClubStreamType.Guild then return "main" end
    if s.streamType == Enum.ClubStreamType.Officer then return "off" end
    return nil
end
-- ¿Está la ventana enseñando el chat general de mi hermandad?
local function GuildChatShown() return ShownKind() == "main" end

---------------------------------------------------------------------------
-- El chat de las otras hermandades en el chat de la ventana: el general con el general y el de oficiales con el de
-- oficiales (Jorge, 24/11: «el chat de oficiales es solo de los de tu guild, tiene que ser de todos») [+ARCHITECTURE.md]
---------------------------------------------------------------------------
local function AddToWindow(kind, line, r, g, b)
    if ShownKind() ~= kind then return end
    pcall(Win().Chat.MessageFrame.AddMessage, Win().Chat.MessageFrame, line, r, g, b)
end

local origDisplay = HU.Display
function HU:Display(kind, tag, author, msg, guid)
    origDisplay(self, kind, tag, author, msg, guid)
    if (kind ~= "main" and kind ~= "off") or not tag or tag == self.myTag then return end
    -- (sin «[Guild]» delante: en esta ventana las líneas de Blizzard tampoco lo llevan)
    local mentioned = author and author:lower() ~= (self:MeKey() or "") and self:MentionsMe(msg, author, tag)
    local head, body = self:FormatLineParts(kind, tag, author, self:HighlightMentions(msg, author, tag), guid, "blizz", nil, HU.MENTION_MARK[mentioned])
    local line = head .. body
    local r, g, b = self:KindColor(kind)
    local list = recent[kind]
    list[#list + 1] = { line, r, g, b, t = (GetServerTime and GetServerTime()) or time() }
    if #list > KEEP then table.remove(list, 1) end
    AddToWindow(kind, line, r, g, b)
end

-- Cuando Blizzard rehace su chat (al abrir la ventana o cambiar de canal), borra lo nuestro. Para [+ARCHITECTURE.md]
local rebuild   -- { epochs = {...}, k = 0, ptr = 1 } mientras Blizzard repinta
local function PutOurs(mf, upto)
    local list = recent[rebuild.kind]
    while rebuild.ptr <= #list and list[rebuild.ptr].t * 1000000 < upto do
        local e = list[rebuild.ptr]
        pcall(mf.AddMessage, mf, e[1], e[2], e[3], e[4])
        rebuild.ptr = rebuild.ptr + 1
    end
end
local function OnClear()
    rebuild = nil
    local kind = ShownKind()
    if not kind or #recent[kind] == 0 then return end
    local chat = Win().Chat
    local ok, msgs = pcall(chat.GetMessagesToDisplay, chat)
    local epochs = {}
    for i, m in ipairs(ok and msgs or {}) do epochs[i] = m.messageId and m.messageId.epoch or 0 end
    rebuild = { kind = kind, epochs = epochs, k = 0, ptr = 1 }
    -- (lo nuestro más viejo que su primer mensaje, arriba del todo)
    PutOurs(chat.MessageFrame, epochs[1] or math.huge)
end
local function OnBlizzLine(_, _, _, _, backfill)
    if not rebuild or backfill then return end
    rebuild.k = rebuild.k + 1
    PutOurs(Win().Chat.MessageFrame, rebuild.epochs[rebuild.k + 1] or math.huge)
end
---------------------------------------------------------------------------
-- Mensaje fijado de los oficiales: una franja arriba del chat de la ventana (solo en el chat de la
-- hermandad). Los mensajes del chat bajan lo que mida la franja.
---------------------------------------------------------------------------
local pinBar
local PIN_BG, PIN_FLASH = { 0.30, 0.20, 0.04, 0.92 }, { 0.55, 0.38, 0.06, 0.97 }
local function UpdatePinBar()
    local f = Win()
    if not (f and f.Chat and f.Chat.MessageFrame) then return end
    local mf = f.Chat.MessageFrame
    if not pinBar then
        pinBar = CreateFrame("Frame", "GuildUnionPinBar", f.Chat, "BackdropTemplate")
        pinBar:SetPoint("TOPLEFT", f.Chat, "TOPLEFT", -4, 2)
        pinBar:SetPoint("TOPRIGHT", f.Chat, "TOPRIGHT", 8, 2)
        pinBar:SetFrameLevel(mf:GetFrameLevel() + 5)
        if pinBar.SetBackdrop then
            pinBar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            pinBar:SetBackdropColor(unpack(PIN_BG))
            pinBar:SetBackdropBorderColor(1, 0.82, 0.1, 1)
        end
        pinBar.icon = pinBar:CreateTexture(nil, "ARTWORK")
        pinBar.icon:SetSize(16, 16)
        pinBar.icon:SetPoint("TOPLEFT", pinBar, "TOPLEFT", 8, -6)
        pinBar.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_02")
        pinBar.text = pinBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        pinBar.text:SetPoint("TOPLEFT", pinBar.icon, "TOPRIGHT", 6, -1)
        pinBar.text:SetPoint("RIGHT", pinBar, "RIGHT", -8, 0)
        pinBar.text:SetJustifyH("LEFT")
        pinBar.text:SetWordWrap(true)
        pinBar.text:SetTextColor(1, 0.86, 0.45)
    end
    -- (/gu test: una franja de prueba solo en mi ventana, que no se manda ni se guarda)
    local p = HU.pinPreview or (HU.db and HU.db.pinned)
    local show = p and (p.text or "") ~= "" and GuildChatShown()
    if show then
        local who = HU:Nice(p.author or "?") .. ((p.tag and p.tag ~= HU.myTag) and (" <" .. p.tag .. ">") or "")
        pinBar.text:SetText(p.text .. "  |cffa89f8a— " .. who .. ", " .. HU.SafeDate("%d/%m %H:%M", p.t) .. "|r")
        local h = math.max(28, math.floor((pinBar.text:GetStringHeight() or 14) + 14))
        pinBar:SetHeight(h)
        pinBar:Show()
        mf:ClearAllPoints()
        mf:SetPoint("TOPLEFT", f.Chat, "TOPLEFT", 0, -(h + 2))
        mf:SetPoint("BOTTOMRIGHT", f.Chat, "BOTTOMRIGHT", 0, 0)
    else
        pinBar:Hide()
        mf:ClearAllPoints()
        mf:SetPoint("TOPLEFT", f.Chat, "TOPLEFT", 0, 0)
        mf:SetPoint("BOTTOMRIGHT", f.Chat, "BOTTOMRIGHT", 0, 0)
    end
end
-- (al abrir, el ancho aún no está calculado y el alto del texto sale mal: se repite un instante después)
local function UpdatePinBarSoon() UpdatePinBar(); HU.After(0.05, UpdatePinBar) end
local function PinChanged() HU:SafeCall("fijado", UpdatePinBarSoon) end
if HU.UI then
    HU.UI.UpdatePinned = PinChanged
    HU.UI.FlashPinned = function()
        if not (pinBar and pinBar:IsShown() and pinBar.SetBackdropColor) then return end
        pinBar:SetBackdropColor(unpack(PIN_FLASH))
        HU.After(1.2, function() if pinBar.SetBackdropColor then pinBar:SetBackdropColor(unpack(PIN_BG)) end end)
    end
end

local function Repaint()
    if rebuild then PutOurs(Win().Chat.MessageFrame, math.huge) end
    rebuild = nil
end

---------------------------------------------------------------------------
-- La pestaña
---------------------------------------------------------------------------
local function Whisper(name)
    local target = HU:FullName(name) or name
    if ChatFrame_SendTell then pcall(ChatFrame_SendTell, target)
    elseif ChatFrameUtil and ChatFrameUtil.SendTell then pcall(ChatFrameUtil.SendTell, target) end
end

-- Menú del clic derecho sobre un jugador (con el menú de Blizzard, MenuUtil): susurrar, invitar al
-- grupo, añadir amigo, ignorar y, para oficiales, silenciar. Son llamadas que el juego deja a los addons
-- (extra: una función que añade más opciones al final, como cambiar rango o echar en UnionRoster.lua)
local function PlayerMenu(owner, e, extra)
    if not (e and MenuUtil and MenuUtil.CreateContextMenu) then return Whisper(e and e.name) end
    local target = HU:FullName(e.name) or e.name
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(HU:Nice(e.name))
        root:CreateButton(L("Susurrar"), function() Whisper(e.name) end)
        root:CreateButton(L("Invitar al grupo"), function()
            local fn = C_PartyInfo and C_PartyInfo.InviteUnit
            if fn then pcall(fn, target) end
        end)
        if C_FriendList and C_FriendList.AddFriend then
            root:CreateButton(L("Añadir a amigos"), function() pcall(C_FriendList.AddFriend, target) end)
        end
        if C_FriendList and C_FriendList.AddIgnore then
            root:CreateButton(L("Ignorar"), function() pcall(C_FriendList.AddIgnore, target) end)
        end
        if HU:CanPin() then
            root:CreateDivider()
            root:CreateButton(L("Silenciar 10 min"), function() HU:SetMute(e.name, 600, L("desde el menú")) end)
            root:CreateButton(L("Quitar silencio"), function() HU:SetMute(e.name, -1) end)
            root:CreateButton(L("Buscar lo que ha dicho"), function() HU:HistSearch(e.name, nil) end)
        end
        if extra then root:CreateDivider(); extra(root) end
    end)
end

-- (también los usa «Unión» en la lista de miembros, UnionRoster.lua)
function HU.WhisperTo(name) return Whisper(name) end
function HU.PlayerMenu(owner, e, extra) return PlayerMenu(owner, e, extra) end

-- Clic derecho en la lista de miembros de Blizzard: las opciones de oficial de GuildUnion, al final
local function AddToGuildMemberMenu(_, root, ctx)
    local name = ctx and ctx.name
    if type(name) ~= "string" or (issecretvalue and issecretvalue(name)) or ctx.isSelf or not HU:CanPin() then return end
    root:CreateDivider()
    root:CreateTitle("GuildUnion")
    root:CreateButton(L("Silenciar 10 min"), function() HU:SetMute(name, 600, L("desde el menú")) end)
    root:CreateButton(L("Quitar silencio"), function() HU:SetMute(name, -1) end)
    root:CreateButton(L("Buscar lo que ha dicho"), function() HU:HistSearch(name, nil) end)
end
HU:OnStart(function()
    if Menu and Menu.ModifyMenu then
        Menu.ModifyMenu("MENU_UNIT_COMMUNITIES_GUILD_MEMBER", function(...) HU:SafeCall("menú de miembro", AddToGuildMemberMenu, ...) end)
    end
end)

local function Header(parent, text, anchor, y)
    local h = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y or -14)
    h:SetText(text)
    return h
end

local function Box(parent, w, anchor, x, y)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(w, 20)
    e:SetAutoFocus(false)
    e:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x or 6, y or -6)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    return e
end

local function Button(parent, text, w, anchor, x)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(text)
    b:SetPoint("LEFT", anchor, "RIGHT", x or 8, 0)
    return b
end

-- Lista de oficiales de las otras hermandades (la lista pequeña que va por dentro)
-- (ROWS: las filas que se crean; se enseñan solo las que caben en la altura de la lista)
local ROW_H, ROWS = 18, 30
local function OfficerEntries(withOwn)
    local out = {}
    -- (los de mi hermandad, de la lista del juego: maestro y oficiales conectados)
    if withOwn and HU.myTag then
        for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
            local name, rank, ri, _, _, _, _, _, online, _, class = GetGuildRosterInfo(i)
            if name and online and HU:RankRole(HU.myTag, ri) then
                out[#out + 1] = { name = name, tag = HU.myTag, rank = rank or "", class = class, online = true, ri = ri or 99 }
            end
        end
    end
    for _, tag in ipairs(HU:OtherTags()) do
        local r = HU.remoteRoster and HU.remoteRoster[tag]
        for _, e in ipairs(r and r.members or {}) do
            -- (solo los conectados: así se llama la lista)
            if e.online and HU:RankRole(tag, e.rankIndex) then
                local rank = (e.rank and e.rank ~= "") and e.rank or (e.rankIndex and HU:RankName(tag, e.rankIndex)) or ""
                out[#out + 1] = { name = e.name, tag = tag, rank = rank, class = e.class, online = e.online, ri = e.rankIndex or 99 }
            end
        end
    end
    -- Primero por rango (maestro, administrador, oficial; el papel, no el número de rango, que cambia
    -- de una hermandad a otra) y, dentro de cada uno, por orden alfabético (Jorge, 14/11)
    local ORDER = { gm = 1, admin = 2, officer = 3 }
    for _, e in ipairs(out) do
        e.order = ORDER[HU:RoleOf(e.name, e.tag, e.ri)] or 9
        e.sortName = HU:Nice(e.name):lower()
    end
    table.sort(out, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        if a.sortName ~= b.sortName then return a.sortName < b.sortName end
        return tostring(a.tag) < tostring(b.tag)
    end)
    return out
end

-- La columna derecha enseña «Oficiales» (lo que ya llega solo) o «Miembros» (todos los conectados de
-- las otras hermandades, que se piden al mirarlos: UnionMembers.lua). memberTag: la hermandad elegida
-- (nil = todas)
local view, memberTag = "officers", nil
local function RefreshOfficers()
    if not (panel and panel:IsShown()) then return end
    local list
    if view == "members" then
        HU:WantUnionMembers(memberTag)
        list = HU:UnionMemberEntries(memberTag)
        local parts = {}
        for _, t in ipairs(memberTag and { memberTag } or HU:OtherTags()) do
            local s = HU:UnionMembersStatus(t)
            if s ~= "" then parts[#parts + 1] = "|cff" .. HU:GuildColorHex(t) .. t .. "|r " .. s end
        end
        panel.memStatus:SetText(table.concat(parts, "  ·  "))
        panel.memPick:SetText(memberTag or L("Todas"))
        -- (el /who es de una hermandad: con «Todas» no sale)
        panel.whoBtn:SetShown(memberTag ~= nil)
    else
        list = OfficerEntries(true)
    end
    panel.offEmpty:SetText(view == "members" and L("Pidiendo la lista a las otras hermandades…") or L("Todavía no ha llegado ninguno."))
    local sf = panel.offScroll
    -- (solo las filas que caben: antes siempre 18, y con la ventana más baja las últimas se salían por
    -- debajo, encima de lo que hubiera. Noe, 23/11)
    local visible = ROWS
    local h = sf:GetHeight()
    if type(h) == "number" and h > 0 then visible = math.max(1, math.min(ROWS, math.floor(h / ROW_H))) end
    FauxScrollFrame_Update(sf, #list, visible, ROW_H)
    local off = FauxScrollFrame_GetOffset(sf)
    for i = 1, ROWS do
        local row, e = panel.offRows[i], i <= visible and list[off + i] or nil
        if e then
            local c = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
            local hex = c and string.format("%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) or "ffffff"
            row.name:SetText("|cff" .. hex .. HU:Nice(e.name) .. "|r")
            -- (corona para el maestro, espadas rojas para el admin y normales para el oficial; los
            -- miembros, sin nada)
            if e.ri == 0 then
                row.icon:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon"); row.icon:SetTexCoord(0, 1, 0, 1)
                row.icon:SetVertexColor(1, 1, 1)
            elseif not HU:RankRole(e.tag, e.ri) then
                row.icon:SetTexture(nil)
            else
                row.icon:SetTexture("Interface\\CharacterFrame\\UI-StateIcon"); row.icon:SetTexCoord(34 / 64, 62 / 64, 2 / 64, 30 / 64)
                if HU:IsAdminRank(e.tag, e.ri) then row.icon:SetVertexColor(unpack(HU.ADMIN_COLOR)) else row.icon:SetVertexColor(1, 1, 1) end
            end
            -- (la etiqueta; si mi hermandad aún no tiene, su nombre)
            local gtxt = e.tag or (IsInGuild() and GetGuildInfo("player")) or ""
            row.guild:SetText("|cff" .. HU:GuildColorHex(e.tag) .. gtxt .. "|r")
            row.rank:SetText(e.rank)
            row.name:SetAlpha(e.online and 1 or 0.45)
            row.entry = e
            row:Show()
        else
            row.entry = nil
            row:Hide()
        end
    end
    panel.offEmpty:SetShown(#list == 0)
end

-- Un clic del jugador en la pestaña: el único momento en que el juego deja hacer /who. Si alguna
-- hermandad de las que se miran no tiene lista, se busca con /who sin abrir la ventana del juego
local function WhoTick()
    if view == "members" and panel and panel:IsShown() and HU:UnionWhoTick(memberTag) then RefreshOfficers() end
end

local function RefreshStatus()
    if not panel then return end
    local chan = HU:IsJoined("main")
    local relay = (HU:IsRelay()) and L("tú") or (HU:RelayName()) or "?"
    -- (cuenta también la mía: con WLP, WLP2 y WLP3 son 3, no 2. Jorge, 12/11)
    local n = #HU:OtherTags() + (HU.myTag and 1 or 0)
    if HU.blockedGuild then
        -- (una hermandad donde GuildUnion no funciona: HU.BlockedGuild, Config.lua)
        panel.status:SetText("|cffff4444" .. string.format(L("GuildUnion no está disponible para la hermandad %s."), HU.blockedGuild) .. "|r")
    elseif HU:IsSolo() then
        -- (sin comunidad no hay canal ni otras hermandades: Config.lua)
        panel.status:SetText("|cff33ff99" .. L("Hermandad sola.") .. "|r " .. L("Para juntaros con otras hermandades, el maestro pulsa «Crear comunidad»."))
    else
        panel.status:SetText(
            L("Canal: ") .. (chan and "|cff44ff44" .. L("conectado") .. "|r" or "|cffff4444" .. L("sin conectar") .. "|r")
            .. "    " .. L("Enlace: ") .. "|cffffffff" .. HU:Nice(relay) .. "|r"
            .. "    " .. L("Hermandades unidas: ") .. "|cffffffff" .. n .. "|r")
    end
    local officer = HU:CanPin()
    for _, f in ipairs(panel.officerOnly) do f:SetShown(officer) end
    -- (la lista negra, debajo de los buscadores de los oficiales; sin ellos, arriba, donde empiezan)
    panel.blackHead:ClearAllPoints()
    if officer then panel.blackHead:SetPoint("TOPLEFT", panel.blackAfter, "BOTTOMLEFT", -6, -12)
    else panel.blackHead:SetPoint("TOPLEFT", panel.status, "BOTTOMLEFT", 0, -16) end
    if panel.createBtn then
        local has = HU:HasCommunity()
        panel.createBtn:SetText(has and L("Invitar a la comunidad") or L("Crear comunidad"))
        panel.createBtn:SetShown(not HU.blockedGuild and (has and HU:CanInvite() or (not has and IsInGuild() and HU:IsMaster())))
        panel.manageBtn:SetShown(has and officer)
    end
end

-- El panel es uno solo y vive en dos sitios (Jorge, 10/11): en la pestaña de la ventana de hermandad
-- de Blizzard (J) o en la ventana propia de GuildUnion (minimapa, /gu). La propia no es de Blizzard:
-- abrirla no «contamina» nada, así que cambiar rangos y notas sigue funcionando
local main
local function AttachBlizz()
    local f = Win()
    if not (panel and f and f.Chat) or panel.where == "blizz" then return end
    panel:SetParent(f)
    panel:ClearAllPoints()
    -- (tapa toda la zona de contenido: chat y lista de miembros de la derecha; y también la franja
    -- de arriba, la de los desplegables, el buscador y «N/M conectados»: lo que hay en ella depende
    -- de la pestaña de la que se venga y se quedaba a la vista, cada vez distinto. Jorge, 12/11.
    -- La barra del título, con la X, mide HEADER_TOP y no se tapa)
    local HEADER_TOP = 24
    local up = 6
    local top, chatTop = f:GetTop(), f.Chat:GetTop()
    if top and chatTop then up = math.max(6, math.min(80, (top - HEADER_TOP) - chatTop)) end
    panel:SetPoint("TOPLEFT", f.Chat, "TOPLEFT", -6, up)
    panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 28)
    -- (DIALOG: la ventana de hermandad ya va en HIGH y su chat quedaba por encima)
    panel:SetFrameStrata("DIALOG")
    panel:SetToplevel(true)
    panel.where = "blizz"
    if main then main:Hide() end
end

-- (con el panel abierto encima de la ventana del juego, solo nuestra pestaña se ve marcada (Jorge, 24/11: «el otro que
-- tenía pulsado se queda también en amarillo»): las demás —las del juego y las de Comercio y Calendario— siguen marcadas
-- por dentro, como las deja el juego, pero sin su brillo de marcada; al cerrarlo, vuelve) [+ARCHITECTURE.md]
local GAME_TABS = { "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }
local function OtherChecks(show)
    local f = Win()
    local list = {}
    for _, key in ipairs(GAME_TABS) do if f and type(f[key]) == "table" then list[#list + 1] = f[key] end end
    for _, b in ipairs(HU.sideTabs) do list[#list + 1] = b end
    for _, b in ipairs(list) do
        local t = b:GetCheckedTexture()
        if type(t) == "table" then t:SetAlpha(show and 1 or 0) end
    end
end

local function ShowPanel(on)
    if not panel then return end
    -- (lo que cierra la pestaña de Blizzard no cierra la ventana propia)
    if not on and panel.where == "own" then
        if tab then tab:SetChecked(false) end
        OtherChecks(true)
        return
    end
    if on then AttachBlizz() end
    panel:SetShown(on)
    if tab then tab:SetChecked(on) end
    OtherChecks(not on)
    if HU.SyncCharSearch then HU.SyncCharSearch() end
    if on then RefreshStatus(); RefreshOfficers(); WhoTick() end
end

local function BuildPanel()
    panel = CreateFrame("Frame", "GuildUnionReducePanel", UIParent, "InsetFrameTemplate")
    panel:SetToplevel(true)
    panel:EnableMouse(true)
    panel:Hide()
    local bg = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    bg:SetColorTexture(0.04, 0.04, 0.05, 1)
    if panel.Bg then panel.Bg:SetAlpha(1) end
    panel.officerOnly = {}

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    -- (el nombre y la versión de verdad, la misma que CurseForge y /gu errores: Jorge, 10/11)
    title:SetText(HU.ADDON_TITLE .. " " .. tostring(HU.version))
    panel.status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.status:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    panel.status:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
    panel.status:SetJustifyH("LEFT")
    -- (la columna izquierda no pasa de la mitad, para no pisar la de los oficiales)
    local mid = panel:CreateTexture(nil, "ARTWORK")
    mid:SetColorTexture(1, 1, 1, 0.08)
    mid:SetWidth(1)
    mid:SetPoint("TOP", panel, "TOP", 0, -66)
    mid:SetPoint("BOTTOM", panel, "BOTTOM", 0, 10)

    -- (lo que está pero no se ve: su código sigue igual. Ver más abajo y «Lista negra») [+ARCHITECTURE.md]
    local stash = CreateFrame("Frame", nil, panel)
    stash:Hide()

    -- Columna izquierda: buscar (oficiales), la lista negra y ajustes
    local h1 = Header(panel, L("Buscar en el chat"), panel.status, -16)
    local qText = Box(panel, 160, h1)
    local b1 = Button(panel, L("Buscar"), 70, qText)
    b1:SetScript("OnClick", function() HU:HistSearch(nil, qText:GetText()) end)
    -- (Intro = pulsar «Buscar»: lo mismo, por el mismo botón)
    qText:SetScript("OnEnterPressed", function(s) s:ClearFocus(); b1:Click() end)

    local h2 = Header(panel, L("Buscar jugador"), qText, -12)
    h2:SetPoint("TOPLEFT", qText, "BOTTOMLEFT", -6, -12)
    local qName = Box(panel, 160, h2)
    local b2 = Button(panel, L("Buscar"), 70, qName)
    b2:SetScript("OnClick", function() HU:HistSearch(qName:GetText(), nil) end)
    qName:SetScript("OnEnterPressed", function(s) s:ClearFocus(); b2:Click() end)

    local h3 = Header(panel, L("Silenciar"), qName, -12)
    h3:SetPoint("TOPLEFT", qName, "BOTTOMLEFT", -6, -12)
    local mName = Box(panel, 120, h3)
    local mName2 = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    mName2:SetPoint("BOTTOMLEFT", mName, "TOPLEFT", 120, 2)
    mName2:SetText(L("nombre"))
    local mMin = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    mMin:SetSize(40, 20); mMin:SetAutoFocus(false); mMin:SetNumeric(true)
    mMin:SetPoint("LEFT", mName, "RIGHT", 10, 0)
    mMin:SetText("10")
    local mMinL = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    mMinL:SetPoint("LEFT", mMin, "RIGHT", 4, 0)
    mMinL:SetText(L("min"))
    local mWhy = Box(panel, 180, mName)
    mWhy:SetPoint("TOPLEFT", mName, "BOTTOMLEFT", 0, -8)
    local mWhyL = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    mWhyL:SetPoint("LEFT", mWhy, "RIGHT", 6, 0)
    mWhyL:SetText(L("motivo"))
    local bMute = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bMute:SetSize(110, 22); bMute:SetText(L("Silenciar"))
    bMute:SetPoint("TOPLEFT", mWhy, "BOTTOMLEFT", -6, -8)
    bMute:SetScript("OnClick", function()
        local mins = tonumber(mMin:GetText()) or 10
        HU:SetMute(mName:GetText(), mins * 60, mWhy:GetText())
    end)
    local bUnmute = Button(panel, L("Quitar"), 80, bMute)
    bUnmute:SetScript("OnClick", function() HU:SetMute(mName:GetText(), -1) end)
    HU:NameSuggest(qName, function(s) s:ClearFocus(); b2:Click() end)
    HU:NameSuggest(mName)
    for _, w in ipairs({ h1, qText, b1, h2, qName, b2 }) do
        panel.officerOnly[#panel.officerOnly + 1] = w
    end
    -- «Silenciar», fuera por ahora (Jorge, 25/11: «la parte de Mute la quitamos momentáneamente»): guardado, sin verse.
    -- Silenciar sigue en los menús de clic derecho [+ARCHITECTURE.md]
    for _, w in ipairs({ h3, mName, mName2, mMin, mMinL, mWhy, mWhyL, bMute, bUnmute }) do w:SetParent(stash) end
    -- «Lista negra», en su sitio: «Ver lista negra» abre la de la comunidad en su ventana, que se mueve (Blacklist.lua;
    -- hasta el 25/11 iba en Configuración). La ven todos; añadir y quitar, el maestro y los oficiales [+ARCHITECTURE.md]
    panel.blackHead = Header(panel, L("Lista negra"), qName, -12)
    panel.blackHead:SetPoint("TOPLEFT", qName, "BOTTOMLEFT", -6, -12)
    panel.blackBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.blackBtn:SetSize(150, 22)
    panel.blackBtn:SetText(L("Ver lista negra"))
    panel.blackBtn:SetPoint("TOPLEFT", panel.blackHead, "BOTTOMLEFT", 0, -6)
    panel.blackBtn:SetScript("OnClick", function() HU:ShowBlacklist() end)
    panel.blackAfter = qName

    -- Ajustes (para todos)
    local h4 = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h4:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 92)
    h4:SetText(L("Ajustes"))
    -- (copia 97: raya de división encima, como la que separa las dos columnas)
    local setLine = panel:CreateTexture(nil, "ARTWORK")
    setLine:SetColorTexture(1, 1, 1, 0.08)
    setLine:SetHeight(1)
    setLine:SetPoint("LEFT", panel, "BOTTOMLEFT", 14, 114)
    setLine:SetPoint("RIGHT", panel, "BOTTOM", -10, 114)
    -- Formato de texto del chat (para todos): punto o etiqueta delante del nombre, y [Hermandad] en
    -- el color de cada hermandad o en el normal. Vale para las líneas nuevas
    local fmtLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    fmtLabel:SetPoint("LEFT", h4, "RIGHT", 8, 0)
    fmtLabel:SetText(L("Formato de texto"))
    local function Tip(btn, tipTitle, text)
        btn:SetScript("OnEnter", function(s)
            GameTooltip:SetOwner(s, "ANCHOR_TOP")
            GameTooltip:AddLine(tipTitle)
            GameTooltip:AddLine(text, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    -- (copia 96: casillas en vez de botones. Dos filas: «Marca  (o) Etiqueta  (o) Punto» y
    -- «Hermandad  [v] En color»)
    -- (copia 97: letra de tamaño normal, casillas más grandes y una tercera fila, «Emoticonos»)
    local COL = 96
    local function RowLabel(text, y)
        local fs = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("TOPLEFT", h4, "BOTTOMLEFT", 0, y)
        fs:SetText(text)
        return fs
    end
    -- (casilla o redondel con su texto a la derecha; devuelve la casilla y el texto)
    local function Option(template, size, text, anchor, relPoint, x)
        local cb = CreateFrame("CheckButton", nil, panel, template)
        cb:SetSize(size, size)
        cb:SetPoint("LEFT", anchor, relPoint, x, 0)
        local fs = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("LEFT", cb, "RIGHT", 3, 0)
        fs:SetText(text)
        return cb, fs
    end
    local lMark = RowLabel(L("Marca"), -10)
    local rTag, rTagText = Option("UIRadioButtonTemplate", 20, L("Etiqueta"), lMark, "LEFT", COL)
    local rDot = Option("UIRadioButtonTemplate", 20, L("Punto"), rTagText, "RIGHT", 14)
    local lGuild = RowLabel(L("Hermandad"), -36)
    local cColor = Option("UICheckButtonTemplate", 26, L("En color"), lGuild, "LEFT", COL - 3)
    -- (tercera fila: «Mostrar  [v] Emoticonos  [v] Nivel»: el nivel de quien escribe, delante de su nombre (Jorge, 24/11);
    -- una cuarta fila no cabe con las herramientas de oficial encima)
    local lShow = RowLabel(L("Mostrar"), -62)
    local cEmotes, cEmotesText = Option("UICheckButtonTemplate", 26, L("Emoticonos"), lShow, "LEFT", COL - 3)
    local cLevel = Option("UICheckButtonTemplate", 26, L("Nivel"), cEmotesText, "RIGHT", 14)
    panel.levelCheck = cLevel
    local function FormatText()
        rTag:SetChecked(HU.db.chatMark == "tag")
        rDot:SetChecked(HU.db.chatMark ~= "tag")
        cColor:SetChecked(HU.db.chatGuildColor and true or false)
        cEmotes:SetChecked(not HU.db.emotesOff)
        cLevel:SetChecked(HU.db.chatLevel and true or false)
    end
    cEmotes:SetScript("OnClick", function(s) HU.db.emotesOff = (not s:GetChecked()) or nil end)
    -- (al ponerlo se piden las listas completas de las otras hermandades que falten: de ahí sale el nivel de todos,
    -- HU:LevelOf. Las que ya están, no)
    cLevel:SetScript("OnClick", function(s)
        HU.db.chatLevel = s:GetChecked() and true or nil
        if HU.db.chatLevel then for _, t in ipairs(HU:OtherTags()) do HU:PackNeed(t, "MB") end end
    end)
    Tip(cLevel, L("Formato de texto"), L("El nivel de quien escribe, delante de su nombre en el chat, si se sabe (de las listas de las hermandades)."))
    rTag:SetScript("OnClick", function() HU.db.chatMark = "tag"; FormatText() end)
    rDot:SetScript("OnClick", function() HU.db.chatMark = "dot"; FormatText() end)
    cColor:SetScript("OnClick", function(s) HU.db.chatGuildColor = s:GetChecked() and true or false end)
    cColor:SetScript("OnShow", FormatText)
    local markTip = L("Qué sale delante del nombre en el chat de hermandad: un punto del color de su hermandad o su etiqueta, como <ABC>.")
    Tip(rTag, L("Formato de texto"), markTip)
    Tip(rDot, L("Formato de texto"), markTip)
    Tip(cColor, L("Formato de texto"), L("El [Hermandad] de cada línea: en el color de la hermandad que habla o en el color normal del chat."))
    FormatText()
    -- Comunidad (arriba a la derecha): «Crear comunidad» sin comunidad (el maestro), «Invitar a la
    -- comunidad» con ella (principal y gestores), y «Gestionar comunidad» (oficiales)
    panel.manageBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.manageBtn:SetSize(150, 22); panel.manageBtn:SetText(L("Gestionar comunidad"))
    panel.manageBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, -10)
    panel.manageBtn:SetScript("OnClick", function() HU:ShowGuildsWindow() end)
    panel.createBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.createBtn:SetSize(170, 22)
    panel.createBtn:SetPoint("RIGHT", panel.manageBtn, "LEFT", -6, 0)
    panel.createBtn:SetScript("OnClick", function() HU:OpenWizard() end)

    -- Columna derecha: «Oficiales conectados» (los de todas las hermandades) o «Miembros» (todos los
    -- conectados de las otras, que se piden al mirarlos)
    -- (debajo de la línea de estado, que ocupa todo el ancho: antes se pisaban)
    local bOff = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bOff:SetSize(150, 20); bOff:SetText(L("Oficiales conectados"))
    bOff:SetPoint("TOPLEFT", panel, "TOP", 10, -66)
    local bMem = Button(panel, L("Miembros"), 100, bOff, 4)
    bMem:SetHeight(20)
    panel.offBtn, panel.memBtn = bOff, bMem
    -- (la hermandad que se mira, con un menú; y cómo va su lista)
    panel.memPick = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.memPick:SetSize(90, 20)
    panel.memPick:SetPoint("TOPLEFT", bOff, "BOTTOMLEFT", 0, -4)
    -- (con /who, para una hermandad en la que nadie tiene Miembros: solo con un clic, como pide el juego)
    panel.whoBtn = Button(panel, L("Buscar con /who"), 120, panel.memPick, 4)
    panel.whoBtn:SetHeight(20)
    panel.whoBtn:SetScript("OnClick", function()
        if memberTag then HU:WhoUnionMembers(memberTag); RefreshOfficers() end
    end)
    panel.whoBtn:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:AddLine(L("Buscar con /who"))
        GameTooltip:AddLine(L("Los conectados de esa hermandad según el juego, aunque nadie de ella tenga esta versión. Sin rangos; se abre la ventana de búsqueda del juego."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.whoBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel.memStatus = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.memStatus:SetPoint("LEFT", panel.whoBtn, "RIGHT", 6, 0)
    panel.memStatus:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
    panel.memStatus:SetJustifyH("LEFT"); panel.memStatus:SetWordWrap(false)
    -- (copia 97: la casilla de emoticonos va abajo, en Ajustes)
    -- (cabecera de columnas, como la lista de miembros de Blizzard)
    -- (anchos que caben en media ventana: antes «Hermandad» se salía por la derecha)
    local COL_NAME, COL_RANK = 118, 78
    local hdr = CreateFrame("Frame", nil, panel)
    hdr:SetHeight(16)
    hdr:SetPoint("RIGHT", panel, "RIGHT", -30, 0)
    local function SetView(v)
        view = v
        HU.DJ.PickRed(bMem, v == "members"); HU.DJ.PickRed(bOff, v ~= "members")
        panel.memPick:SetShown(v == "members"); panel.memStatus:SetShown(v == "members")
        panel.whoBtn:SetShown(v == "members" and memberTag ~= nil)
        hdr:ClearAllPoints()
        hdr:SetPoint("TOPLEFT", v == "members" and panel.memPick or bOff, "BOTTOMLEFT", 0, -6)
        hdr:SetPoint("RIGHT", panel, "RIGHT", -30, 0)
        if panel.offScroll then FauxScrollFrame_SetOffset(panel.offScroll, 0); RefreshOfficers() end
    end
    bOff:SetScript("OnClick", function() SetView("officers") end)
    bMem:SetScript("OnClick", function() SetView("members"); WhoTick() end)
    local function PickTag(t)
        memberTag = t
        if panel.offScroll then FauxScrollFrame_SetOffset(panel.offScroll, 0) end
        RefreshOfficers()
        WhoTick()
    end
    panel.memPick:SetScript("OnClick", function(s)
        local tags = HU:OtherTags()
        if not (MenuUtil and MenuUtil.CreateContextMenu) then
            -- (sin el menú del juego: cada clic, la siguiente)
            local i = 0
            for j, t in ipairs(tags) do if t == memberTag then i = j end end
            return PickTag(tags[i + 1])
        end
        MenuUtil.CreateContextMenu(s, function(_, root)
            root:CreateButton(L("Todas"), function() PickTag(nil) end)
            for _, t in ipairs(tags) do
                root:CreateButton("|cff" .. HU:GuildColorHex(t) .. t .. "|r  " .. HU:GuildName(t), function() PickTag(t) end)
            end
        end)
    end)
    local hbg = hdr:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints(); hbg:SetColorTexture(1, 1, 1, 0.06)
    local function Col(text, x)
        local c = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        c:SetPoint("LEFT", x, 0); c:SetText(text)
    end
    Col(L("Nombre"), 22); Col(L("Rango"), 22 + COL_NAME); Col(L("Herm."), 22 + COL_NAME + COL_RANK)
    local sf = CreateFrame("ScrollFrame", "GuildUnionReduceOffScroll", panel, "FauxScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2)
    sf:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -30, 12)
    sf:SetScript("OnVerticalScroll", function(s, offset) FauxScrollFrame_OnVerticalScroll(s, offset, ROW_H, RefreshOfficers); WhoTick() end)
    -- (la ventana cambia de alto, o la lista empieza más abajo en «Miembros»: caben otras filas)
    sf:SetScript("OnSizeChanged", function() RefreshOfficers() end)
    panel.offScroll = sf
    panel.offRows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, panel)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", sf, "TOPLEFT", 0, -(i - 1) * ROW_H)
        row:SetPoint("RIGHT", sf, "RIGHT", 0, 0)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        -- (filas alternas, una línea cada columna, sin cortes)
        if i % 2 == 0 then
            local stripe = row:CreateTexture(nil, "BACKGROUND")
            stripe:SetAllPoints(); stripe:SetColorTexture(1, 1, 1, 0.03)
        end
        row.icon = row:CreateTexture(nil, "OVERLAY")
        row.icon:SetSize(14, 14)
        row.icon:SetPoint("LEFT", 4, 0)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 22, 0)
        row.name:SetWidth(COL_NAME - 4); row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
        row.rank = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.rank:SetPoint("LEFT", 22 + COL_NAME, 0)
        row.rank:SetWidth(COL_RANK - 4); row.rank:SetJustifyH("LEFT"); row.rank:SetWordWrap(false)
        row.rank:SetTextColor(0.75, 0.75, 0.75)
        row.guild = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.guild:SetPoint("LEFT", 22 + COL_NAME + COL_RANK, 0)
        row.guild:SetPoint("RIGHT", row, "RIGHT", -4, 0); row.guild:SetJustifyH("LEFT"); row.guild:SetWordWrap(false)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(s, button)
            if not s.entry then return end
            WhoTick()
            if button == "RightButton" then PlayerMenu(s, s.entry) else Whisper(s.entry.name) end
        end)
        row:SetScript("OnEnter", function(s)
            if not s.entry then return end
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:SetText(HU:Nice(s.entry.name))
            GameTooltip:AddLine(HU:GuildName(s.entry.tag) .. " · " .. s.entry.rank, 1, 1, 1)
            local e = s.entry
            if e.level and e.level > 0 then
                local cls = e.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.class] or e.class or ""
                GameTooltip:AddLine(L("Nivel ") .. e.level .. " " .. cls, 1, 1, 1)
            end
            if e.zone and e.zone ~= "" then GameTooltip:AddLine(e.zone, 1, 1, 1) end
            GameTooltip:AddLine((e.online and L("Conectado") or L("Desconectado")) .. (e.afk and (" · " .. L("Ausente")) or ""), 0.6, 0.6, 0.6)
            GameTooltip:AddLine(L("Clic: susurrar · Clic derecho: más"), 0, 1, 0)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        panel.offRows[i] = row
    end
    panel.offEmpty = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    panel.offEmpty:SetPoint("TOPLEFT", sf, "TOPLEFT", 4, -4)
    panel.offEmpty:SetText(L("Todavía no ha llegado ninguno."))
    panel:SetScript("OnShow", function()
        -- (se pide la lista de la hermandad al juego: si no, puede estar vieja y faltar alguien, como el maestro)
        if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
        RefreshStatus(); RefreshOfficers()
    end)
    panel:RegisterEvent("GUILD_ROSTER_UPDATE")
    -- (un clic en cualquier parte de la pestaña también vale para el /who)
    panel:HookScript("OnMouseDown", function() WhoTick() end)
    panel:SetScript("OnEvent", function() RefreshOfficers() end)
    -- (copia 266: la mitad derecha es la configuración de la hermandad, UnionConfig.lua. Oficiales y Miembros se
    -- guardan en el marco escondido: su código sigue igual, pero no se ven) [+ARCHITECTURE.md]
    for _, w in ipairs({ bOff, bMem, panel.memPick, panel.whoBtn, hdr, sf }) do w:SetParent(stash) end
    for _, row in ipairs(panel.offRows) do row:SetParent(stash) end
    panel.memStatus:SetParent(stash); panel.offEmpty:SetParent(stash)
    panel.config = HU:BuildUnionConfig(panel)
    -- (viendo «Miembros»: lo que llega se pinta al momento, y cada 2 s se mira si toca pedir otra vez)
    HU:Listen("CHANGED", function(what) if what == "unionMembers" and view == "members" then RefreshOfficers() end end)
    local acc = 0
    panel:SetScript("OnUpdate", function(_, dt)
        acc = acc + dt
        if acc > 2 then acc = 0; if view == "members" then RefreshOfficers() end end
    end)
    SetView("officers")
end

---------------------------------------------------------------------------
-- Buscador de personajes en la pestaña de miembros de Blizzard, junto a su filtro (como el de [+ARCHITECTURE.md]
---------------------------------------------------------------------------
local ACCENTS = { ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ú"] = "u", ["ü"] = "u", ["ñ"] = "n",
    ["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ú"] = "u", ["Ü"] = "u", ["Ñ"] = "n" }
local function Fold(s)
    s = tostring(s or ""):lower()
    for a, b in pairs(ACCENTS) do s = s:gsub(a, b) end
    return s
end

-- ¿Encaja el nombre con lo escrito, en orden? Tiene que empezar por ello el nombre (2) o el
-- apellido (1): «ma» encuentra «Masomenos Furra» y «Monaguillo Mamut», pero no «Rast Rero»
local function Match(name, q)
    local n = Fold(HU:Nice(name))
    if n:sub(1, #q) == q then return 2 end
    for word in n:gmatch("%s(%S+)") do
        if word:sub(1, #q) == q then return 1 end
    end
    -- (si escribe nombre y apellido con espacio, también vale tal cual)
    if q:find(" ", 1, true) and n:sub(1, #q) == q then return 2 end
    return nil
end

local function FindChars(query)
    local q = Fold(HU.Trim(query or ""))
    local out = {}
    if #q < 1 then return out end
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local name, rank, _, level, _, _, _, _, online, _, class = GetGuildRosterInfo(i)
        local m = name and Match(name, q)
        if m then
            out[#out + 1] = { name = name, rank = rank or "", level = level, online = online, class = class, tag = HU.myTag, own = true, m = m }
        end
    end
    -- (de las otras hermandades: sus oficiales y todos los conectados que se sepan, de Miembros o del /who)
    local seen = {}
    for _, e in ipairs(OfficerEntries()) do
        local m = Match(e.name, q)
        if m then
            seen[e.name:lower()] = true
            out[#out + 1] = { name = e.name, rank = e.rank, online = true, class = e.class, tag = e.tag, m = m }
        end
    end
    for _, e in ipairs(HU:UnionMemberEntries(nil)) do
        local m = not seen[e.name:lower()] and Match(e.name, q)
        if m then
            seen[e.name:lower()] = true
            out[#out + 1] = { name = e.name, rank = e.rank or "", online = true, class = e.class, tag = e.tag, m = m }
        end
    end
    -- (primero TODOS los conectados y luego los desconectados, sin mezclarlos; dentro de cada grupo,
    -- primero los que empiezan por ello en el nombre y luego en el apellido)
    table.sort(out, function(a, b)
        if (a.online and true or false) ~= (b.online and true or false) then return a.online and true or false end
        if a.m ~= b.m then return a.m > b.m end
        return HU:Nice(a.name) < HU:Nice(b.name)
    end)
    return out
end

---------------------------------------------------------------------------
-- Sugerencias de nombres al escribir en un cuadro (mi hermandad y todos los de las listas de las otras)
---------------------------------------------------------------------------
local SUGG_MAX = 8
local function FindNames(query)
    local q = Fold(HU.Trim(query or ""))
    local out, seen = {}, {}
    if #q < 1 then return out end
    local function add(name, class, tag, online)
        local k = HU:Key(name) or ""
        local m = not seen[k] and Match(name, q)
        if m then seen[k] = true; out[#out + 1] = { name = name, class = class, tag = tag, online = online, m = m } end
    end
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local name, _, _, _, _, _, _, _, online, _, class = GetGuildRosterInfo(i)
        if name then add(name, class, HU.myTag, online) end
    end
    for _, tag in ipairs(HU:OtherTags()) do
        local r = HU.remoteRoster and HU.remoteRoster[tag]
        for _, e in ipairs(r and r.members or {}) do
            if e.name then add(e.name, e.class, tag, e.online) end
        end
    end
    table.sort(out, function(a, b)
        if (a.online and true or false) ~= (b.online and true or false) then return a.online and true or false end
        if a.m ~= b.m then return a.m > b.m end
        return HU:Nice(a.name) < HU:Nice(b.name)
    end)
    return out
end

local sugg
local function SuggFrame()
    if sugg then return sugg end
    sugg = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    sugg:SetFrameStrata("FULLSCREEN_DIALOG")
    sugg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    sugg:SetBackdropColor(0.05, 0.05, 0.08, 0.97)
    sugg.rows = {}
    for i = 1, SUGG_MAX do
        local b = CreateFrame("Button", nil, sugg)
        b:SetHeight(16)
        b:SetPoint("TOPLEFT", 6, -5 - (i - 1) * 16)
        b:SetPoint("RIGHT", -6, 0)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetPoint("LEFT", 2, 0)
        b.text:SetPoint("RIGHT", -2, 0)
        b.text:SetJustifyH("LEFT")
        b:SetScript("OnClick", function(self)
            local box = sugg.owner
            if box then box:SetText(HU:Nice(self.name)); box:SetCursorPosition(#box:GetText()) end
            sugg:Hide()
            -- (el cuadro puede pedir hacer algo al elegir, p. ej. buscar ya: «Buscar jugador»)
            if box and box.guOnPick then box.guOnPick(box) end
        end)
        sugg.rows[i] = b
    end
    sugg:Hide()
    return sugg
end

local function ShowSuggestions(box)
    local f = SuggFrame()
    local list = FindNames(box:GetText())
    if #list == 0 or (#list == 1 and Fold(HU:Nice(list[1].name)) == Fold(HU.Trim(box:GetText()))) then f:Hide(); return end
    f.owner = box
    local n = math.min(SUGG_MAX, #list)
    for i, b in ipairs(f.rows) do
        local e = list[i]
        if i <= n then
            local r, g, bl = HU.ClassRGB(e.class)
            local hex = r and string.format("%02x%02x%02x", math.floor(r * 255), math.floor(g * 255), math.floor(bl * 255)) or "ff9933"
            local where = (e.tag and e.tag ~= HU.myTag) and ("  |cff" .. HU:GuildColorHex(e.tag) .. "<" .. e.tag .. ">|r") or ""
            b.text:SetText("|cff" .. hex .. HU:Nice(e.name) .. "|r" .. where .. (e.online and "" or "  |cff808080·|r"))
            b.name = e.name
            b:Show()
        else
            b:Hide()
        end
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -2)
    f:SetSize(math.max(200, box:GetWidth() + 40), 10 + n * 16)
    f:Show()
end

-- Engancha las sugerencias a un cuadro: aparecen al escribir; clic o Tab para coger una
function HU:NameSuggest(box, onPick)
    if not box or box.guSuggest then return end
    box.guSuggest = true
    box.guOnPick = onPick
    local function close() if sugg and sugg.owner == box then sugg:Hide() end end
    box:HookScript("OnTextChanged", function(_, user) if user then ShowSuggestions(box) end end)
    box:HookScript("OnTabPressed", function()
        if sugg and sugg:IsShown() and sugg.owner == box and sugg.rows[1]:IsShown() then sugg.rows[1]:Click() end
    end)
    box:HookScript("OnEnterPressed", close)
    box:HookScript("OnEscapePressed", close)
    -- (con un poco de margen: si se pierde el foco por hacer clic en una sugerencia, que el clic llegue)
    box:HookScript("OnEditFocusLost", function()
        HU.After(0.2, function() if not box:HasFocus() then close() end end)
    end)
    box:HookScript("OnHide", close)
end

-- Marca a ese miembro en la lista de Blizzard SIN moverla: solo mira (ver ARCHITECTURE.md, «El buscador
-- no mueve la lista de Blizzard»)
local offFlash
-- Quita la marca y el aviso (al borrar lo escrito en el buscador)
local function ClearMark()
    local hl, arrow = _G.GuildUnionReduceHL, _G.GuildUnionReduceArrow
    if hl then
        if hl.ticker then hl.ticker:Cancel(); hl.ticker = nil end
        hl:Hide()
    end
    if arrow then arrow:Hide() end
    if _G.GuildUnionReduceNums then _G.GuildUnionReduceNums:Hide() end
    if offFlash then offFlash:Hide() end
    HU.pendingFind = nil
end
local ScrollTo
ScrollTo = function(name)
    local f = Win()
    local box = f and f.MemberList and f.MemberList.ScrollBox
    if not box then return end
    local k = HU:Key(name)
    local function IsHim(data)
        local info = type(data) == "table" and data.memberInfo
        return info and info.name and HU:Key(info.name) == k or false
    end
    -- (desconectado y la lista no enseña desconectados: no se marca la casilla desde el addon —eso [+ARCHITECTURE.md]
    local found = box.FindElementDataByPredicate and select(2, pcall(box.FindElementDataByPredicate, box, IsHim))
    local chk = f.MemberList.ShowOfflineButton
    if not found and chk and chk:IsShown() and not chk:GetChecked() then
        HU.pendingFind = name
        if not offFlash then
            offFlash = chk:CreateTexture(nil, "OVERLAY")
            offFlash:SetTexture("Interface\\Buttons\\CheckButtonHilight")
            offFlash:SetBlendMode("ADD")
            offFlash:SetAllPoints()
            chk:HookScript("OnClick", function(s)
                offFlash:Hide()
                local who = HU.pendingFind
                HU.pendingFind = nil
                if who and s:GetChecked() then HU.After(0.3, function() ScrollTo(who) end) end
            end)
        end
        offFlash:Show()
        HU:Print(HU:Nice(name) .. L(" está desconectado: marca «Show Offline Members» (brilla) y te lo marco."))
        return
    end
    -- (su fila se resalta, como seleccionada, mientras siga escrito lo que buscaste. No se usa la
    -- selección de Blizzard: si la pone un addon, sus botones de ascender o expulsar quedan bloqueados)
    local hl = _G.GuildUnionReduceHL
    if not hl then
        hl = CreateFrame("Frame", "GuildUnionReduceHL", f)
        local t = hl:CreateTexture(nil, "OVERLAY")
        t:SetAllPoints(); t:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight"); t:SetBlendMode("ADD")
        t:SetVertexColor(1, 0.85, 0.2, 0.9)
    end
    -- aviso fijo en el borde de la lista hacia donde está, con su posición (solo se lee la lista, no se
    -- mueve). Con el borde de las fichas del juego, sin parpadear
    local arrow = _G.GuildUnionReduceArrow
    if not arrow then
        arrow = CreateFrame("Frame", "GuildUnionReduceArrow", f, "BackdropTemplate")
        arrow:SetSize(240, 28)
        arrow:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        arrow:SetBackdropColor(0.05, 0.05, 0.07, 0.92)
        arrow:SetBackdropBorderColor(1, 0.82, 0, 0.9)
        arrow.icon = arrow:CreateTexture(nil, "OVERLAY")
        arrow.icon:SetSize(16, 16); arrow.icon:SetPoint("LEFT", 9, 0)
        arrow.text = arrow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        arrow.text:SetPoint("LEFT", arrow.icon, "RIGHT", 6, 0)
    end
    -- (la lista estrecha de la vista del chat: solo la flecha; la ancha de Miembros: flecha y texto)
    local function Wide() return (box:GetWidth() or 0) >= 300 end
    local function ShowArrow(down, pos, total)
        arrow:ClearAllPoints()
        if down then
            arrow:SetPoint("BOTTOM", box, "BOTTOM", 0, 6)
            arrow.icon:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
        else
            arrow:SetPoint("TOP", box, "TOP", 0, -6)
            arrow.icon:SetTexture("Interface\\Buttons\\Arrow-Up-Up")
        end
        -- (sin borde dorado: con él parecía un botón, y pulsarlo no puede hacer nada sin bloquear la
        -- lista. Solo un fondo oscuro suave con el texto, o la flecha sola en la lista estrecha)
        arrow:SetBackdropBorderColor(0, 0, 0, 0)
        if Wide() then
            arrow.text:SetText(string.format(L("%s: %s · %d de %d"), "|cffffd100" .. HU:Nice(name) .. "|r",
                down and L("más abajo") or L("más arriba"), pos, total))
            arrow.text:Show()
            arrow.icon:SetSize(16, 16)
            arrow:SetBackdropColor(0, 0, 0, 0.6)
            arrow:SetWidth(36 + arrow.text:GetStringWidth())
        else
            arrow.text:Hide()
            arrow.icon:SetSize(22, 22)
            arrow:SetBackdropColor(0, 0, 0, 0)
            arrow:SetWidth(34)
        end
        arrow:EnableMouse(false)
        arrow:SetFrameStrata(box:GetFrameStrata())
        arrow:SetFrameLevel(box:GetFrameLevel() + 20)
        arrow:Show()
    end
    local function HideArrow() arrow:Hide() end
    -- (dónde está en la lista y qué parte se ve: lecturas, sin tocar nada)
    local function Where()
        if not (box.FindElementDataIndexByPredicate and box.GetDataIndexBegin and box.GetDataIndexEnd) then return nil end
        local ok, idx = pcall(box.FindElementDataIndexByPredicate, box, IsHim)
        if not ok or not idx then return nil end
        local ok2, first = pcall(box.GetDataIndexBegin, box)
        local ok3, last = pcall(box.GetDataIndexEnd, box)
        local ok4, total = pcall(box.GetDataProviderSize, box)
        if not (ok2 and ok3 and first and last) then return nil end
        return idx, idx > last, (ok4 and total) or last
    end

    -- números de posición en las filas que se ven (solo en la lista ancha de Miembros), para que el
    -- «183 de 690» del aviso sirva de algo: Blizzard no los pone. Solo se leen las filas
    local nums = _G.GuildUnionReduceNums
    if not nums then
        nums = CreateFrame("Frame", "GuildUnionReduceNums", f)
        nums.fs = {}
    end
    local function ShowNumbers()
        local n = 0
        if Wide() and box.GetFrames and box.FindFrameElementDataIndex then
            local ok, frames = pcall(box.GetFrames, box)
            for _, fr in ipairs(ok and type(frames) == "table" and frames or {}) do
                local ok2, idx = pcall(box.FindFrameElementDataIndex, box, fr)
                if ok2 and idx and fr:IsVisible() then
                    n = n + 1
                    local fs = nums.fs[n]
                    if not fs then
                        fs = nums:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                        fs:SetJustifyH("RIGHT")
                        nums.fs[n] = fs
                    end
                    fs:ClearAllPoints()
                    fs:SetPoint("RIGHT", fr, "RIGHT", -8, 0)
                    fs:SetText(idx)
                    fs:Show()
                end
            end
        end
        for i = n + 1, #nums.fs do nums.fs[i]:Hide() end
        nums:SetFrameStrata(box:GetFrameStrata())
        nums:SetFrameLevel(box:GetFrameLevel() + 15)
        nums:SetShown(n > 0)
    end

    if hl.ticker then hl.ticker:Cancel() end
    local told = false
    local function Mark()
        ShowNumbers()
        local ok, row = false, nil
        if f:IsShown() and box.FindFrameByPredicate then
            ok, row = pcall(box.FindFrameByPredicate, box, function(fr, data) return IsHim(data or (fr and fr.GetElementData and fr:GetElementData())) end)
        end
        if not (ok and row) then
            hl:Hide()
            local pos, down, total
            if f:IsShown() then pos, down, total = Where() end
            if pos then
                ShowArrow(down, pos, total)
            else
                HideArrow()
                if found and not told and f:IsShown() then
                    told = true
                    HU:Print(HU:Nice(name) .. L(" está en la lista pero no se ve: baja con la rueda y lo verás marcado."))
                end
            end
            return
        end
        HideArrow()
        -- (pegado a su fila, sin meterse dentro de ella: las filas son de Blizzard)
        hl:ClearAllPoints(); hl:SetAllPoints(row)
        hl:SetFrameStrata(row:GetFrameStrata())
        hl:SetFrameLevel(row:GetFrameLevel() + 5)
        hl:Show()
    end
    Mark()
    -- (mientras su nombre siga en el buscador: lo quita ClearMark al borrarlo, al esconderse el
    -- buscador o al buscar a otro)
    hl.ticker = HU:Every(0.25, "pestana-resaltar", function() if f:IsShown() then Mark() end end)
end


local search
HU.charSearchOff = false    -- (UnionRoster.lua: en Comercio, Calendario y Banco no sale el buscador)
HU.chatSearchSpot = false   -- (UnionRoster.lua: el sitio de siempre del desplegable «Guild»: ahí va el buscador, en las dos vistas)
HU.sideTabs = {}            -- (UnionRoster.lua: Comercio y Calendario, pestañas de la derecha: con nuestro panel abierto, sin su marca)
HU.SyncCharSearch = function() end
-- Elegir a alguien en el buscador: de mi hermandad, se marca en la lista; de otra, solo se dice de
-- dónde es (antes se abría un susurro con él: Jorge, 10/11). Para susurrar, el clic derecho
local function Pick(e)
    -- (con la lista de toda la unión a la vista, UnionRoster.lua: se va allí, sea de la hermandad que sea)
    if HU.UnionRosterPick(e) then return end
    if e.own then return ScrollTo(e.name) end
    HU:Print(string.format(L("%s es de %s: no sale en esta lista. Clic derecho en su nombre para susurrarle."),
        HU:Nice(e.name), "|cff" .. HU:GuildColorHex(e.tag) .. HU:GuildName(e.tag) .. "|r"))
end
local function BuildCharSearch(f)
    local ml = f.MemberList
    local anchor = ml and ml.ShowOfflineButton
    if search or not anchor then return end
    local box = CreateFrame("EditBox", "GuildUnionReduceSearch", f, "SearchBoxTemplate")
    search = box
    box:SetSize(170, 20)
    box:SetFrameLevel(anchor:GetFrameLevel() + 2)
    if box.Instructions then box.Instructions:SetText(L("Buscar personaje")) end
    local pop = CreateFrame("Frame", nil, box, "BackdropTemplate")
    pop:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -2)
    pop:SetWidth(300)
    pop:SetFrameStrata("DIALOG")
    pop:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    pop:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
    pop:Hide()
    pop.rows = {}
    for i = 1, 10 do
        local r = CreateFrame("Button", nil, pop)
        r:SetHeight(18)
        r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 18)
        r:SetPoint("RIGHT", -6, 0)
        r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        r.name = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 4, 0)
        r.info = r:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        r.info:SetPoint("RIGHT", -4, 0)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(s, button)
            if not s.e then return end
            if button == "RightButton" then return PlayerMenu(s, s.e) end
            pop:Hide(); box:ClearFocus()
            Pick(s.e)
        end)
        pop.rows[i] = r
    end
    pop.more = pop:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    local function Fill()
        -- (buscando en el chat no hay lista de personajes: se busca al pulsar Intro)
        if box.forChat then return pop:Hide() end
        local list = FindChars(box:GetText())
        if HU.Trim(box:GetText() or "") == "" then ClearMark(); return pop:Hide() end
        local shown = math.min(#list, 10)
        for i, r in ipairs(pop.rows) do
            local e = list[i]
            r.e = e
            if e then
                local c = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
                r.name:SetText((c and ("|c" .. c.colorStr) or "|cffffffff") .. HU:Nice(e.name) .. "|r")
                local where = e.own and "" or ("|cff" .. HU:GuildColorHex(e.tag) .. HU:GuildName(e.tag) .. "|r  ·  ")
                r.info:SetText(where .. e.rank .. "  ·  " .. (e.online and "|cff40ff40" .. L("conectado") .. "|r" or L("desconectado")))
                r:Show()
            else
                r:Hide()
            end
        end
        pop.more:ClearAllPoints()
        if #list == 0 then
            pop.more:SetPoint("TOPLEFT", 10, -8)
            pop.more:SetText(L("Nadie con ese nombre."))
            pop.more:Show(); pop:SetHeight(28)
        elseif #list > shown then
            pop.more:SetPoint("TOPLEFT", 10, -8 - shown * 18)
            pop.more:SetText(string.format(L("y %d más: escribe más letras"), #list - shown))
            pop.more:Show(); pop:SetHeight(30 + shown * 18)
        else
            pop.more:Hide(); pop:SetHeight(12 + shown * 18)
        end
        pop:Show()
    end
    -- (si cambias lo escrito, la marca del que buscaste antes se quita)
    box:HookScript("OnTextChanged", function(_, user) if user then ClearMark() end; Fill() end)
    -- (al empezar a buscar se pide la lista de la hermandad al juego, por si estaba vieja o vacía)
    box:HookScript("OnEditFocusGained", function()
        if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
    end)
    box:RegisterEvent("GUILD_ROSTER_UPDATE")
    box:HookScript("OnEvent", function() if box:HasFocus() then Fill() end end)
    box:HookScript("OnEditFocusLost", function() HU.After(0.2, function() if not box:HasFocus() then pop:Hide() end end) end)
    box:SetScript("OnEscapePressed", function(s) s:SetText(""); pop:Hide(); s:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(s)
        -- (en la vista de chat, quien puede ver el historial busca en el chat: HistSearch, History.lua. Jorge, 24/11)
        if s.forChat then
            local text = HU.Trim(s:GetText() or "")
            pop:Hide(); s:ClearFocus()
            if text ~= "" then HU:HistSearch(nil, text) end
            return
        end
        local first = FindChars(s:GetText())[1]
        pop:Hide(); s:ClearFocus()
        if first then Pick(first) end
    end)
    -- (en la vista de miembros, a la derecha de «Mostrar desconectados»; en la del chat, a la derecha
    -- del desplegable «Guild». No sale en Información ni en nuestra pestaña: Jorge, 10/11. IsVisible
    -- y no IsShown: la casilla sigue «puesta» aunque su lista esté escondida)
    local dd = f.StreamDropdown
    -- (busca personajes o, en la vista de chat y con permiso para ver el historial, en el chat)
    local function ForChat(on)
        on = on and HU:CanPin() and HU:HistEnabled() or false
        if box.forChat == on then return end
        box.forChat = on
        if box.Instructions then box.Instructions:SetText(on and L("Buscar en el chat") or L("Buscar personaje")) end
        pop:Hide()
    end
    local function Sync()
        box:ClearAllPoints()
        local ours = panel and panel.where == "blizz" and panel:IsShown()
        if HU.charSearchOff then
            box:Hide()
            ClearMark()
        elseif not ours and anchor:IsVisible() then
            -- (en el mismo sitio que en la vista de chat: donde el desplegable «Guild», que en esta vista está escondido
            -- pero sigue en su sitio; las casillas van a la derecha, UnionRoster.lua. Jorge, 24/11)
            local spot = HU.chatSearchSpot or dd
            if spot then box:SetPoint("LEFT", spot, "LEFT", 0, 0)
            else box:SetPoint("BOTTOMRIGHT", ml, "TOPRIGHT", -108, 30) end
            ForChat(false)
            box:Show()
        elseif not ours and dd and dd:IsVisible() then
            -- (en la vista de chat, en el mismo sitio: el desplegable se fue a la derecha, UnionRoster.lua. Jorge, 24/11)
            box:SetPoint("LEFT", HU.chatSearchSpot or dd, "LEFT", 0, 0)
            ForChat(true)
            box:Show()
        else
            box:Hide()
            ClearMark()
        end
    end
    HU.SyncCharSearch = function() HU.After(0, Sync) end
    for _, w in ipairs({ anchor, ml, dd }) do
        if w then w:HookScript("OnShow", HU.SyncCharSearch); w:HookScript("OnHide", HU.SyncCharSearch) end
    end
    if f.SetDisplayMode then hooksecurefunc(f, "SetDisplayMode", HU.SyncCharSearch) end
    f:HookScript("OnShow", HU.SyncCharSearch)
    Sync()
end

local function SyncTab()
    local f = Win()
    if not (f and tab) then return end
    -- (solo con la hermandad elegida: va debajo de su pestaña de Información)
    -- (ya no depende de que la configuración esté leída: al entrar tarda y la pestaña se quedaba escondida)
    local show = f.GuildInfoTab and f.GuildInfoTab:IsShown()
    -- (debajo de la última pestaña del juego que esté a la vista: la de preferencias de juego de la
    -- hermandad va justo debajo de la de Información, y la nuestra la tapaba. Jorge, 13/11)
    -- (las de Comercio y Calendario van más arriba, debajo de la de miembros: UnionRoster.lua)
    local prefs = f.GuildPreferredPlaySettingsTab
    local anchor = (prefs and prefs:IsShown()) and prefs or f.GuildInfoTab
    if anchor and tab.anchoredTo ~= anchor then
        tab.anchoredTo = anchor
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -20)
    end
    tab:SetShown(show and true or false)
    if tab.officersBtn then tab.officersBtn:SetShown(show and true or false) end
    if not show then ShowPanel(false) end
end

local function Setup()
    local f = Win()
    if tab or not f or not f.GuildInfoTab then return end
    tab = CreateFrame("CheckButton", "GuildUnionReduceTab", f, "CommunitiesFrameTabTemplate")
    tab:SetPoint("TOPLEFT", f.GuildInfoTab, "BOTTOMLEFT", 0, -20)
    tab.anchoredTo = f.GuildInfoTab
    tab.Icon:SetTexture("Interface\\Icons\\INV_Shirt_GuildTabard_01")
    tab.tooltip = "GuildUnion"
    -- (nuestro clic: no llama a SetDisplayMode de Blizzard)
    tab:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        ShowPanel(not (panel and panel.where == "blizz" and panel:IsShown()))
    end)
    -- «Oficiales» (InviteLog.lua: Peticiones de oficiales y Ver registro, en su desplegable), a la izquierda del botón
    -- de invitar del juego. Cuelga de ese botón, así que se ve y se esconde con él; y solo con la hermandad elegida
    -- (SyncTab)
    if f.InviteButton then
        local b = HU:OfficersButton(f.InviteButton, "GuildUnionChatOfficers")
        b:SetPoint("RIGHT", f.InviteButton, "LEFT", -4, 0)
        tab.officersBtn = b
    end
    -- (cada parte por separado: si una falla, las demás siguen y el fallo queda en /gu errores)
    if not panel then HU:SafeCall("pestaña", BuildPanel) end
    HU:SafeCall("buscador", BuildCharSearch, f)
    -- (al pulsar una pestaña suya o cambiar de vista, se cierra la nuestra)
    hooksecurefunc(f, "SetDisplayMode", function() ShowPanel(false) end)
    for _, key in ipairs({ "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }) do
        if f[key] then f[key]:HookScript("OnClick", function() ShowPanel(false) end) end
    end
    if f.UpdateCommunitiesTabs then hooksecurefunc(f, "UpdateCommunitiesTabs", SyncTab) end
    f:HookScript("OnShow", SyncTab)
    f:HookScript("OnHide", function() ShowPanel(false) end)
    if f.Chat and f.Chat.DisplayChat then
        hooksecurefunc(f.Chat, "DisplayChat", Repaint)
        hooksecurefunc(f.Chat, "DisplayChat", PinChanged)
        f.Chat:HookScript("OnShow", PinChanged)
        f.Chat:HookScript("OnSizeChanged", PinChanged)
        if f.Chat.MessageFrame then hooksecurefunc(f.Chat.MessageFrame, "Clear", OnClear) end
        if f.Chat.AddMessage then hooksecurefunc(f.Chat, "AddMessage", OnBlizzLine) end
    end
    -- (abrirla con nuestra pestaña, con /gu tecla on)
    f:HookScript("OnShow", function() HU.After(0.1, function() if HU:WantsTab() then SyncTab(); if tab and tab:IsShown() then ShowPanel(true) end end end) end)
    SyncTab()
    if f:IsShown() and HU:WantsTab() then HU.After(0.1, function() SyncTab(); if tab and tab:IsShown() then ShowPanel(true) end end) end
    HU:Every(5, "pestana-al-dia", function()
        if f:IsShown() then SyncTab() end
        if panel and panel:IsShown() then RefreshStatus(); RefreshOfficers() end
    end)
end

HU:On("ADDON_LOADED", function(name) if name == "Blizzard_Communities" then HU:SafeCall("ventana", Setup) end end)
HU:OnStart(function()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Blizzard_Communities")
    if loaded then Setup() end
end)

---------------------------------------------------------------------------
-- Sin panel grande: la ventana de hermandad la abre SIEMPRE el juego (la J o su botón de Hermandad; el
-- del minimapa es un botón seguro que pulsa ese, Minimap.lua). Si la abría el addon (ToggleGuildFrame
-- desde nuestro código), toda la ventana quedaba «contaminada» y el juego bloqueaba lo que solo puede
-- hacer su interfaz: cambiar el rango de un miembro (SetGuildRankOrder) o guardar una nota (SetNote).
---------------------------------------------------------------------------
-- ¿Hay que abrir la pestaña GuildUnion al abrirse la ventana? (/gu tecla on. El botón del minimapa ya no la pide desde la
-- 5.4.29: pulsa el de Hermandad del juego, Minimap.lua)
function HU:WantsTab()
    return (self.db and self.db.keyJ) or false
end
function HU:OpenReduce()
    local f = Win()
    -- (abierta: nuestra pestaña se abre y se cierra, sin tocar la ventana)
    if f and f:IsShown() then
        Setup(); SyncTab()
        if tab and tab:IsShown() then ShowPanel(not (panel and panel.where == "blizz" and panel:IsShown())) return end
    end
    -- (cerrada: la ventana propia de GuildUnion)
    self:OpenMainWindow()
end

-- Ventana propia de GuildUnion: el mismo panel, fuera de la ventana de Blizzard (minimapa y /gu)
function HU:OpenMainWindow()
    if main and main:IsShown() and panel and panel.where == "own" then main:Hide() return end
    if not main then
        main = CreateFrame("Frame", "GuildUnionMain", UIParent, "BackdropTemplate")
        main:SetSize(700, 454)
        main:SetPoint("CENTER")
        -- (sin «toplevel»: al pulsarla el juego la subía por encima de su propio panel y lo tapaba)
        main:SetFrameStrata("DIALOG")
        main:SetMovable(true); main:EnableMouse(true); main:RegisterForDrag("LeftButton")
        main:SetScript("OnDragStart", main.StartMoving)
        main:SetScript("OnDragStop", main.StopMovingOrSizing)
        main:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        main:SetBackdropColor(0.04, 0.04, 0.05, 0.97)
        tinsert(UISpecialFrames, "GuildUnionMain")
        local close = HU.CloseButton(main)
        close:SetPoint("TOPRIGHT", -2, -2)
        close:SetFrameLevel(main:GetFrameLevel() + 20)
        local head = main:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        head:SetPoint("TOPLEFT", 12, -9)
        head:SetText("GuildUnion")
        main:SetScript("OnHide", function() if panel and panel.where == "own" then panel:Hide() end end)
        main:Hide()
    end
    if not panel then BuildPanel() end
    panel:SetParent(main)
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", main, "TOPLEFT", 4, -28)   -- (arriba queda la barra con el título y la X)
    panel:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", -4, 4)
    panel:SetFrameStrata("DIALOG")
    -- (sin «toplevel» aquí: al pulsar el panel el juego lo subía por encima de la X de la ventana)
    panel:SetToplevel(false)
    panel.where = "own"
    if tab then tab:SetChecked(false) end
    OtherChecks(true)
    main:Show()
    panel:Show()
    -- (el panel siempre encima del fondo de la ventana; se pone después de enseñarla)
    panel:SetFrameLevel(main:GetFrameLevel() + 2)
    RefreshStatus(); RefreshOfficers()
end
---------------------------------------------------------------------------
-- Gestión de hermandades (Jorge, 10/11): quién es la principal, quiénes son los gestores, invitar y
-- quitar hermandades. Invitan el maestro de la principal y los gestores; nombra gestores el maestro.
---------------------------------------------------------------------------
local gw
local function GuildsText()
    local lines = {}
    local principal = HU:PrincipalTag()
    for _, g in ipairs((HU.cfg and HU.cfg.guilds) or {}) do
        local mark = (g.tag == principal) and ("  |cffffd100" .. L("(principal)") .. "|r") or ""
        local how = g.net and ("  |cff808080" .. L("(por invitación)") .. "|r") or ""
        lines[#lines + 1] = "|cff" .. HU:GuildColorHex(g.tag) .. "<" .. HU:TagLabel(g.tag) .. ">|r  " .. g.name .. mark .. how
    end
    return #lines > 0 and table.concat(lines, "\n") or L("Sin configurar.")
end
local function RefreshGuildsWindow()
    if not (gw and gw:IsShown()) then return end
    local list = HU:Managers()
    gw.guilds:SetText(GuildsText())
    gw.managers:SetText(L("Gestores: ") .. (#list > 0 and ("|cffffffff" .. table.concat(list, ", ") .. "|r") or ("|cff808080" .. L("ninguno") .. "|r")))
    local canInvite, isBoss = HU:CanInvite(), HU:IsPrincipalMaster()
    for _, w in ipairs(gw.inviteParts) do w:SetShown(canInvite) end
    for _, w in ipairs(gw.bossParts) do w:SetShown(isBoss) end
    gw.status:SetText(HU.inviteStatus or "")
    gw.who:SetText(isBoss and L("Eres el maestro de la hermandad principal: invitas y nombras gestores.")
        or canInvite and L("Eres gestor: puedes invitar y quitar hermandades.")
        or L("Solo el maestro de la hermandad principal y sus gestores pueden invitar hermandades."))
end
function HU:ShowGuildsWindow()
    if not gw then
        gw = CreateFrame("Frame", "GuildUnionGuildsFrame", UIParent, "BackdropTemplate")
        gw:SetSize(460, 420)
        gw:SetPoint("CENTER")
        -- (por encima de la ventana de GuildUnion y de la de hermandad, que van en DIALOG)
        gw:SetFrameStrata("FULLSCREEN_DIALOG")
        gw:SetMovable(true); gw:EnableMouse(true); gw:RegisterForDrag("LeftButton")
        gw:SetScript("OnDragStart", gw.StartMoving)
        gw:SetScript("OnDragStop", gw.StopMovingOrSizing)
        gw:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        gw:SetBackdropColor(0.05, 0.05, 0.08, 0.96)
        tinsert(UISpecialFrames, "GuildUnionGuildsFrame")
        local title = gw:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText(L("Gestión de hermandades"))
        local close = HU.CloseButton(gw)
        close:SetPoint("TOPRIGHT", -2, -2)
        gw.who = gw:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        gw.who:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
        gw.who:SetWidth(430); gw.who:SetJustifyH("LEFT")
        local hG = Header(gw, L("Hermandades de la comunidad"), gw.who, -12)
        gw.guilds = gw:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        gw.guilds:SetPoint("TOPLEFT", hG, "BOTTOMLEFT", 4, -6)
        gw.guilds:SetWidth(420); gw.guilds:SetJustifyH("LEFT")
        gw.managers = gw:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        gw.managers:SetPoint("TOPLEFT", gw.guilds, "BOTTOMLEFT", -4, -10)
        gw.managers:SetWidth(430); gw.managers:SetJustifyH("LEFT")

        -- Invitar (y quitar) — maestro de la principal y gestores
        local hI = Header(gw, L("Invitar una hermandad"), gw.managers, -14)
        local note = gw:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        note:SetPoint("TOPLEFT", hI, "BOTTOMLEFT", 0, -2)
        note:SetText(L("Al maestro (u oficial que pueda editar la Información) de esa hermandad, y su etiqueta"))
        local who = Box(gw, 170, note, 6, -6)
        local tagBox = CreateFrame("EditBox", nil, gw, "InputBoxTemplate")
        tagBox:SetSize(60, 20); tagBox:SetAutoFocus(false); tagBox:SetMaxLetters(6)
        tagBox:SetPoint("LEFT", who, "RIGHT", 12, 0)
        tagBox:SetScript("OnEscapePressed", tagBox.ClearFocus)
        local bInv = Button(gw, L("Invitar"), 80, tagBox, 10)
        bInv:SetScript("OnClick", function()
            local ok, why = HU:InviteGuild(who:GetText(), tagBox:GetText())
            if not ok and why then HU.inviteStatus = "|cffff6060" .. why .. "|r" end
            RefreshGuildsWindow()
        end)
        gw.status = gw:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        gw.status:SetPoint("TOPLEFT", who, "BOTTOMLEFT", -6, -6)
        gw.status:SetWidth(430); gw.status:SetJustifyH("LEFT")
        local hR = gw:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hR:SetPoint("TOPLEFT", gw.status, "BOTTOMLEFT", 0, -10)
        hR:SetText(L("Quitar una hermandad añadida por invitación (etiqueta):"))
        local remBox = Box(gw, 60, hR, 6, -6)
        remBox:SetMaxLetters(6)
        local bRem = Button(gw, L("Quitar"), 80, remBox, 10)
        bRem:SetScript("OnClick", function()
            local ok, why = HU:RemoveNetGuild(remBox:GetText())
            HU.inviteStatus = ok and (L("Hermandad quitada de la comunidad: <") .. remBox:GetText():upper() .. ">") or ("|cffff6060" .. (why or "?") .. "|r")
            RefreshGuildsWindow()
        end)
        gw.inviteParts = { hI, note, who, tagBox, bInv, gw.status, hR, remBox, bRem }

        -- Gestores — solo el maestro de la principal
        local hM = Header(gw, L("Gestores (pueden invitar)"), remBox, -16)
        hM:SetPoint("TOPLEFT", remBox, "BOTTOMLEFT", -6, -16)
        local mBox = Box(gw, 170, hM, 6, -6)
        HU:NameSuggest(mBox)
        local bAdd = Button(gw, L("Nombrar"), 80, mBox, 10)
        local bDel = Button(gw, L("Quitar"), 80, bAdd, 6)
        local function Set(add)
            local ok, why = HU:SetManager(mBox:GetText(), add)
            HU.inviteStatus = ok and ((add and L("Gestor añadido: ") or L("Gestor quitado: ")) .. HU:Short(HU:FullName(mBox:GetText()) or mBox:GetText()))
                or ("|cffff6060" .. (why or "?") .. "|r")
            RefreshGuildsWindow()
        end
        bAdd:SetScript("OnClick", function() Set(true) end)
        bDel:SetScript("OnClick", function() Set(false) end)
        gw.bossParts = { hM, mBox, bAdd, bDel }
        gw:SetScript("OnShow", RefreshGuildsWindow)
        gw:Hide()
    end
    if gw:IsShown() then gw:Hide() else gw:Show(); gw:Raise() end
end
if HU.UI then HU.UI.UpdateGuildsWindow = function() HU:SafeCall("hermandades", RefreshGuildsWindow) end end

-- Con la ventana ya abierta, el panel de GuildUnion (sin cerrarlo si ya está): clic izquierdo del minimapa
function HU:ShowReducePanel()
    local f = Win()
    if not (f and f:IsShown()) then return end
    Setup(); SyncTab()
    if tab and tab:IsShown() then ShowPanel(true) end
end
HU:OnStart(function()
    if HU.UI then
        HU.UI.Toggle = function() HU:OpenReduce() end
    end
end)

HU:Module("BlizzTab", { "Blacklist", "Channel", "Community", "Config", "Core", "History", "InviteLog", "Net/Packs", "Net/Relay", "Pinned", "Ranks", "Social", "UnionConfig", "UnionMembers", "UnionRoster", "Wizard" })
