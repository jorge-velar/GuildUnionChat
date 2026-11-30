-- Hermandades donde GuildUnion se queda callado (Jorge, 28/11). En «We Love PvP», «We Løve PvP» y «We Lôve PvP» el addon
-- arranca como siempre (ventana, configuración, comunidad), pero no sale nada de él, salvo la respuesta «tengo el addon» (PA),
-- para que sus oficiales no den por «sin addon» a quien lo tiene; y sin decir nada. En cualquier otra hermandad, como
-- siempre. HU.BlockedGuild (Config.lua) y los cortes de Net/Transport.lua y Channel.lua
local addon = require("lib.addon")
local red = require("lib.red")
local A = assert_

local UNION = "GU:t:Comunidad\nGU:c:CanalWlp:clave\nGU:g:We Love PvP:WLP\nGU:g:We Løve PvP:WLP2\nGU:g:We Lôve PvP:WLP3"
local TAGS = { ["We Love PvP"] = "WLP", ["We Løve PvP"] = "WLP2", ["We Lôve PvP"] = "WLP3" }

local function Guild(name, info, rankIndex)
    local rank = (rankIndex == 0) and "Maestro" or "Oficial"
    local a = addon.Load({ guild = { name = name, rank = rank, rankIndex = rankIndex or 1, members = {
        { name = "Tester-Reino", rank = rank, rankIndex = rankIndex or 1 },
        { name = "Jefe-Reino", rank = "Maestro", rankIndex = 0 } } }, guildInfo = info or UNION }):Login(60)
    a.HU:RefreshConfig(true)
    a.w:Advance(120)
    return a
end
local function Said(a, text)
    local n = 0
    for _, l in ipairs(a.w.chat) do if tostring(l.msg):find(text, 1, true) then n = n + 1 end end
    return n
end
-- (los mensajes del addon que han salido; de una orden, si se dice cuál)
local function AddonSent(a, cmd)
    local n = 0
    for _, s in ipairs(a.w.sent) do
        if (s.prefix == a.HU.PREFIX or s.prefix == a.HU.PREFIX_B) and (not cmd or s.text:sub(1, #cmd) == cmd) then n = n + 1 end
    end
    return n
end

describe("Hermandades donde GuildUnion se queda callado", function()
    it("en «We Love PvP», «We Løve PvP» y «We Lôve PvP» arranca como siempre, pero no sale nada de él ni dice nada", function()
        for name, tag in pairs(TAGS) do
            local a = Guild(name)
            local HU = a.HU
            A.truthy(HU.BlockedGuild(name), name)
            A.equal(name, HU.blockedGuild, name)
            A.equal(tag, HU.myTag, name .. ": con su comunidad, como siempre")
            A.truthy(HU:HasCommunity(), name)
            A.equal(0, AddonSent(a), name .. ": no sale nada (ni saludos)")
            A.truthy(HU:ProposeEvent("ab1", { t = a.env.time() + 86400, kind = "pvp", title = "Solo mío" }), name .. ": el evento, en su ventana")
            a.w:Advance(10)
            A.equal(0, AddonSent(a), name .. ": pero no sale")
            A.equal(0, Said(a, "disponible") + Said(a, "bloque"), name .. ": sin un aviso que lo diga")
            A.same({}, a:Errors(), name)
        end
    end)

    it("solo contesta «tengo el addon» (PA): sus oficiales no lo dan por «sin addon» ni lo echan por error", function()
        local a = Guild("We Love PvP", "Bienvenidos.")
        A.equal(0, AddonSent(a))
        a.w:Receive(a.HU.PREFIX, "PG~Tester-Reino", "GUILD", "Jefe-Reino")
        a.w:Advance(2)
        A.equal(1, AddonSent(a, "PA"), "la respuesta sale")
        A.equal(1, AddonSent(a), "y nada más")
        A.same({}, a:Errors())
    end)

    it("entre dos de la misma hermandad: lo que crea uno no le llega al otro", function()
        local net = red.New({ step = 0.5, info = "Bienvenidos.", guilds = { WLP = "We Love PvP" } })
        local ana = net:Player("Ana", "WLP", { rankIndex = 1 })
        local bea = net:Player("Bea", "WLP")
        net:Login(ana); net:Login(bea)
        net:Advance(150)
        A.truthy(ana.HU:IsSolo())
        A.truthy(ana.HU:ProposeEvent("ab1", { t = ana.env.time() + 86400, kind = "pvp", title = "No llega" }))
        net:Advance(30)
        A.equal(0, #bea.HU:Proposals("EV"), "a Bea no le llega nada")
        A.same({}, net:Errors())
    end)

    it("la pestaña se ve como siempre: ni una palabra del bloqueo, y el maestro ve «Crear comunidad» como en cualquier hermandad sola", function()
        local a = Guild("We Love PvP", "Bienvenidos.", 0)
        a.HU:OpenMainWindow()
        local panel = a.env.GuildUnionReducePanel
        panel:GetScript("OnShow")(panel)
        A.matches("Hermandad sola", panel.status:GetText())
        A.truthy(panel.createBtn:IsShown())
        A.same({}, a:Errors())
    end)

    it("con el arranque rápido guardado también se queda callado desde el primer momento", function()
        local a = Guild("We Love PvP", "Bienvenidos.")
        a.HU.db.quickCfg = { guild = "We Love PvP", text = UNION, t = a.env.time() }
        a.HU.cfg, a.HU.blockedGuild = nil, nil
        A.truthy(a.HU:QuickConfig())
        A.equal("WLP", a.HU.myTag)
        A.equal("We Love PvP", a.HU.blockedGuild)
        A.same({}, a:Errors())
    end)

    it("en cualquier otra hermandad, como siempre (también en una de nombre parecido)", function()
        for _, name in ipairs({ "Los Valientes del Bosque", "We Love PvE", "We Love PvP Two" }) do
            local a = Guild(name, "Bienvenidos.")
            A.falsy(a.HU.BlockedGuild(name), name)
            A.is_nil(a.HU.blockedGuild, name)
            A.truthy(AddonSent(a) > 0, name .. ": manda como siempre")
            A.same({}, a:Errors(), name)
        end
    end)

    it("quien sale de una de ellas y entra en otra hermandad vuelve a hablar", function()
        local a = Guild("We Love PvP", "Bienvenidos.")
        a.w.guild = { name = "Los Valientes del Bosque", rank = "Miembro", rankIndex = 4, members = {
            { name = "Tester-Reino", rank = "Miembro", rankIndex = 4 } } }
        a.w.guildInfo = "Bienvenidos."
        a.HU:RefreshConfig(true)
        A.is_nil(a.HU.blockedGuild)
        a.w:Advance(300)
        A.truthy(AddonSent(a) > 0)
        A.same({}, a:Errors())
    end)
end)
