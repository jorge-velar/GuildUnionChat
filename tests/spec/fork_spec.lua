-- No federar con otra versión distinta a la oficial (Jorge, 29/11: «We Union PvP», un fork de este addon que se anuncia
-- como 5.4.46.1/.4). Mi addon reconoce a su cliente por la versión de su saludo y, desde entonces, no lo trata como
-- compañero (ni enlace, ni ayudante, ni destino del chat) ni usa nada de lo que manda. No se le hace nada a él.
-- HU.ForkVersion (Core.lua) y Fork (Net/Security.lua)
local red = require("lib.red")
local addon = require("lib.addon")
local A = assert_

local INFO = "GU:t:Comunidad\nGU:c:CanalUno:clave\nGU:g:Hermandad Uno:UNO\nGU:g:Hermandad Dos:DOS"

-- (los eventos que ve un jugador, por quién los creó)
local function Creators(HU)
    local out = {}
    for _, e in ipairs(HU:Proposals("EV")) do
        if e.k:sub(1, 1) == "e" and e.d ~= "" then out[#out + 1] = e.n end
    end
    table.sort(out)
    return out
end

describe("No federar con otra versión distinta a la oficial (fork)", function()
    it("ForkVersion: las de cuatro números con el cuarto por debajo de 300; las mías no", function()
        local HU = addon.Load():Login(1).HU
        for _, v in ipairs({ "5.4.46.1", "5.4.46.4", "5.4.47.12" }) do A.truthy(HU.ForkVersion(v), v) end
        for _, v in ipairs({ "5.4.46", "5.4.47", "5.4.46.351", "5.4.43.326", "20.0.6" }) do A.falsy(HU.ForkVersion(v), v) end
        A.falsy(HU.ForkVersion(nil))
    end)

    it("mi hermandad: un cliente fork no cuenta como compañero, su chat y sus eventos no se usan, y no se le manda el chat", function()
        local net = red.New({ step = 0.5, info = INFO, guilds = { UNO = "Hermandad Uno", DOS = "Hermandad Dos" } })
        local ana = net:Player("Ana", "UNO", { rankIndex = 1 })
        local fork = net:Player("Fork", "UNO", { version = "5.4.46.4" })
        local bea = net:Player("Bea", "UNO", { version = "5.4.47.351" })
        for _, p in ipairs({ ana, fork, bea }) do net:Login(p) end
        net:Advance(150)
        -- (no es compañero de Ana: ni en guildPeers)
        A.is_nil(ana.HU.guildPeers["fork-reino"], "el fork no es compañero")
        A.truthy(ana.HU.guildPeers["bea-reino"], "un cliente mío de prueba sí")
        -- (lo que crea el fork no lo usa Ana; lo de Bea sí)
        A.truthy(fork.HU:ProposeEvent("f1", { t = fork.env.time() + 86400, kind = "pvp", title = "Del fork" }))
        A.truthy(bea.HU:ProposeEvent("b1", { t = bea.env.time() + 86400, kind = "pvp", title = "De Bea" }))
        net:Advance(10)
        A.same({ "Bea-Reino" }, Creators(ana.HU), "Ana no ve el evento del fork, sí el de Bea")
        A.same({}, net:Errors())
    end)

    it("el chat de mi hermandad no va a un cartero del fork (no se le susurra ni cuenta como enlace)", function()
        local net = red.New({ step = 0.5, info = INFO, guilds = { UNO = "Hermandad Uno", DOS = "Hermandad Dos" } })
        -- (en DOS solo hay un cliente fork: a esa hermandad no se le puede pasar el chat por él)
        local ana = net:Player("Ana", "UNO", { rankIndex = 1 })
        local dosfork = net:Player("Dosfork", "DOS", { rankIndex = 1, version = "5.4.46.4" })
        net:Login(ana); net:Login(dosfork)
        net:Advance(150)
        local i0 = #net.log
        ana:Say("hola unión")
        net:Advance(5)
        for i = i0 + 1, #net.log do
            local m = net.log[i]
            if m.target and m.target:lower() == "dosfork-reino" then A.truthy(false, "le susurró al fork: " .. m.text) end
        end
        A.same({}, net:Errors())
    end)

    it("si ese cliente se actualiza a una versión mía, vuelve a federar", function()
        local net = red.New({ step = 0.5, info = INFO, guilds = { UNO = "Hermandad Uno", DOS = "Hermandad Dos" } })
        local ana = net:Player("Ana", "UNO", { rankIndex = 1 })
        local fork = net:Player("Fork", "UNO", { version = "5.4.46.4" })
        net:Login(ana); net:Login(fork)
        net:Advance(150)
        A.is_nil(ana.HU.guildPeers["fork-reino"])
        -- (se actualiza: su saludo ahora trae una versión mía)
        net:Logout(fork)
        fork.opts.version = nil
        net:Login(fork)
        net:Advance(150)
        A.truthy(ana.HU.guildPeers["fork-reino"], "ya con una versión mía, vuelve a ser compañero")
        A.same({}, net:Errors())
    end)
end)
