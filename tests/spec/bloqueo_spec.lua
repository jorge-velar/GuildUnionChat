-- Hermandades donde GuildUnion no funciona (Jorge, 28/11: le echaron y subieron una copia de su addon como suya). En «We Love
-- PvP», «We Løve PvP» y «We Lôve PvP» el addon no arranca: sin configuración y sin mandar nada, sin decir nada. En
-- cualquier otra hermandad, como siempre. HU.BlockedGuild (Config.lua)
local addon = require("lib.addon")
local A = assert_

local UNION = "GU:t:Comunidad\nGU:c:CanalWlp:clave\nGU:g:We Love PvP:WLP\nGU:g:We Løve PvP:WLP2\nGU:g:We Lôve PvP:WLP3"

local function Guild(name, info)
    local a = addon.Load({ guild = { name = name, rank = "Oficial", rankIndex = 1, members = {
        { name = "Tester-Reino", rank = "Oficial", rankIndex = 1 } } }, guildInfo = info or UNION }):Login(60)
    a.HU:RefreshConfig(true)
    a.w:Advance(120)
    return a
end
local function Said(a, text)
    local n = 0
    for _, l in ipairs(a.w.chat) do if tostring(l.msg):find(text, 1, true) then n = n + 1 end end
    return n
end
local function AddonSent(a)
    local n = 0
    for _, s in ipairs(a.w.sent) do if s.prefix == a.HU.PREFIX or s.prefix == a.HU.PREFIX_B then n = n + 1 end end
    return n
end

describe("Hermandades donde GuildUnion no funciona", function()
    it("en «We Love PvP», «We Løve PvP» y «We Lôve PvP» no arranca: sin etiqueta ni canal, sin mandar nada y sin decir nada", function()
        for _, name in ipairs({ "We Love PvP", "We Løve PvP", "We Lôve PvP" }) do
            local a = Guild(name)
            local HU = a.HU
            A.truthy(HU.BlockedGuild(name), name)
            A.equal(name, HU.blockedGuild, name)
            A.is_nil(HU.myTag, name .. ": sin etiqueta")
            A.is_nil(HU.cfg, name .. ": sin configuración")
            A.falsy(HU:IsSolo(), name .. ": tampoco como hermandad sola")
            A.equal(0, AddonSent(a), name .. ": no manda nada")
            A.falsy(HU:ProposeEvent("ab1", { t = a.env.time() + 86400, kind = "pvp", title = "No" }), name .. ": ni eventos")
            A.equal(0, Said(a, "disponible") + Said(a, "bloque") + Said(a, name), name .. ": ni un aviso que lo diga")
            -- (sin comunidad a la vista: ni la línea de estado del canal ni «Crear comunidad» para el maestro)
            A.same({}, a:Errors(), name)
        end
    end)

    it("aunque su Información no tenga comunidad (sola), ni con el arranque rápido guardado de antes", function()
        local a = Guild("We Love PvP", "Bienvenidos.")
        A.is_nil(a.HU.myTag)
        A.falsy(a.HU:IsSolo())
        -- (lo guardado de cuando funcionaba: el arranque rápido no lo usa)
        a.HU.db.quickCfg = { guild = "We Love PvP", text = UNION, t = a.env.time() }
        a.HU.cfg = nil
        A.falsy(a.HU:QuickConfig())
        A.is_nil(a.HU.myTag)
        A.same({}, a:Errors())
    end)

    it("en cualquier otra hermandad, como siempre (también en una de nombre parecido)", function()
        for _, name in ipairs({ "Los Valientes del Bosque", "We Love PvE", "We Love PvP Two" }) do
            local a = Guild(name, "Bienvenidos.")
            A.falsy(a.HU.BlockedGuild(name), name)
            A.is_nil(a.HU.blockedGuild, name)
            A.truthy(a.HU:IsSolo(), name)
            A.equal(0, Said(a, "no está disponible"), name)
            A.same({}, a:Errors(), name)
        end
    end)

    it("la pestaña de GuildUnion no lo dice, y su maestro no ve «Crear comunidad»", function()
        local a = addon.Load({ guild = { name = "We Love PvP", rank = "Maestro", rankIndex = 0, members = {
            { name = "Tester-Reino", rank = "Maestro", rankIndex = 0 } } }, guildInfo = "Bienvenidos." }):Login(60)
        a.HU:RefreshConfig(true)
        a.HU:OpenMainWindow()
        local panel = a.env.GuildUnionReducePanel
        panel:GetScript("OnShow")(panel)
        A.falsy(panel.status:GetText():find("disponible") or panel.status:GetText():find("We Love PvP", 1, true), panel.status:GetText())
        A.falsy(panel.createBtn:IsShown())
        A.same({}, a:Errors())
    end)

    it("quien sale de una de ellas y entra en otra hermandad vuelve a tener GuildUnion", function()
        local a = Guild("We Love PvP")
        a.w.guild = { name = "Los Valientes del Bosque", rank = "Miembro", rankIndex = 4, members = {
            { name = "Tester-Reino", rank = "Miembro", rankIndex = 4 } } }
        a.w.guildInfo = "Bienvenidos."
        a.HU:RefreshConfig(true)
        A.is_nil(a.HU.blockedGuild)
        A.truthy(a.HU:IsSolo())
        A.same({}, a:Errors())
    end)
end)
