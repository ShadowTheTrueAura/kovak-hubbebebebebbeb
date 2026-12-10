-- Kovak HUB v19 - techs
-- Techs são sequências de remotes GRAVADAS por você: toque em Gravar, faça a tech no jogo
-- dentro do tempo, e o hub guarda exatamente o que o jogo enviou (com os intervalos).
-- Executar reproduz a sequência. Nada aqui inventa a sequência de uma tech.
-- Limite: o que não passa pelo remote "Communicate" (segurar tecla de direção, mira de
-- câmera) não é gravado.

local K = shared.Kovak
local S = {}
K.mods.techs = S

local CFG = K.CFG

S.PRESETS = {
    "Oreo", "King", "Supa", "Twisted", "Uppercut", "Kiba", "Humbled",
    "InstantLee", "InstantLethal", "TrueM1Reset", "LoopDash", "Micro",
    "Backdash", "ShiftLockLoop", "Custom1", "Custom2", "Custom3", "Custom4",
}

local RECORD_SECONDS = 8
local running = false
local autoHandler

local function slotId(name)
    return "tech:" .. name
end

function S.has(name)
    return K.hasSlot(slotId(name))
end

function S.status(name)
    local s = K.Slots[slotId(name)]
    if not s or #s.calls == 0 then return "❌ não gravada" end
    local total = 0
    for _, c in ipairs(s.calls) do total = total + (c.dt or 0) end
    local txt = string.format("✅ %d chamada(s), %.2fs", #s.calls, total)
    if s.partial then txt = txt .. " (parcial)" end
    return txt
end

function S.record(name)
    return K.recordSlot(slotId(name), "Tech " .. name, "Faça a tech inteira, do começo ao fim", RECORD_SECONDS)
end

function S.clear(name)
    K.clearSlot(slotId(name))
end

function S.play(name)
    if running then return false end
    local s = K.Slots[slotId(name)]
    if not s or #s.calls == 0 then
        K.notify("Techs", name .. ": grave primeiro (botão Gravar).", 5)
        return false
    end
    running = true
    K.seqCancel = false
    task.spawn(function()
        local ok, err = pcall(K.replay, s.calls, 1, #s.calls, true)
        if not ok then K.log("tech " .. name .. ": " .. tostring(err)) end
        running = false
    end)
    return true
end

function S.cancel()
    K.seqCancel = true
end

function S.isRunning()
    return running
end

-- Auto-tech: quando você faz um uppercut (animação aprendida na aba Calibração),
-- executa a tech escolhida depois de OreoStart segundos.
function S.startAutoUppercutTech(techName)
    S.stopAutoUppercutTech()
    techName = techName or "Oreo"
    if K.countSet(K.UPPERCUT_ANIMS) == 0 then
        K.notify("Techs", "Aprenda a animação do uppercut na aba Calibração, senão a auto-tech nunca dispara.", 7)
    end
    autoHandler = function()
        K.techWait(CFG.OreoStart)
        S.play(techName)
    end
    K.on("UPPERCUT", autoHandler)
end

function S.stopAutoUppercutTech()
    if autoHandler then
        K.off("UPPERCUT", autoHandler)
        autoHandler = nil
    end
end

-- Supa Tech automática: ao detectar o SEU uppercut (animação aprendida na Calibração),
-- dá dash para o inimigo mais próximo e te mantém colado nele por SupaTime segundos
-- (o dash gravado em "Dash" é repetido a cada SupaGap).
local supaHandler
local supaBusy = false

function S.startSupaTech()
    S.stopSupaTech()
    if K.countSet(K.UPPERCUT_ANIMS) == 0 then
        K.notify("Techs", "Aprenda seu uppercut na aba Calibração, senão a Supa Tech nunca dispara.", 7)
    end
    if not K.hasSlot("Dash") then K.needSlot("Dash") end
    supaHandler = function()
        if supaBusy then return end
        supaBusy = true
        task.spawn(function()
            local t0 = os.clock()
            local lastDash = 0
            while supaBusy and os.clock() - t0 < (CFG.SupaTime or 0.8) do
                local root = K.getRoot()
                local e = K.closestEnemy(CFG.SupaRange or 25)
                if not root or not e then break end
                local flat = Vector3.new(e.root.Position.X, root.Position.Y, e.root.Position.Z)
                if (flat - root.Position).Magnitude > (CFG.SupaStick or 3.5) then
                    root.CFrame = CFrame.lookAt(root.Position, flat)
                    if os.clock() - lastDash >= (CFG.SupaGap or 0.15) then
                        lastDash = os.clock()
                        K.dash("fwd")
                    end
                    -- cola: aproxima um pouco por frame
                    root.CFrame = root.CFrame + (flat - root.Position).Unit * 1.2
                else
                    root.CFrame = CFrame.lookAt(root.Position, flat)
                end
                task.wait()
            end
            supaBusy = false
        end)
    end
    K.on("UPPERCUT", supaHandler)
end

function S.stopSupaTech()
    supaBusy = false
    if supaHandler then
        K.off("UPPERCUT", supaHandler)
        supaHandler = nil
    end
end

function S.stopAll()
    S.stopSupaTech()
    S.cancel()
    S.stopAutoUppercutTech()
    K.cancelRecording()
    running = false
end

return S
