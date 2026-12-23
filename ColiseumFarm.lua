local VERSION = "0.2.2"
local G = getgenv and getgenv() or _G
if G.FolyahFarm and G.FolyahFarm.Stop then pcall(G.FolyahFarm.Stop) end
local Players, RS, RunService = game:GetService("Players"), game:GetService("ReplicatedStorage"), game:GetService("RunService")
local LP = Players.LocalPlayer
local Menu = RS:WaitForChild("VBRemotes"):WaitForChild("Menu")
local IC = require(RS:WaitForChild("VBClient"):WaitForChild("InputCtl"))
local HUB = "https://raw.githubusercontent.com/Folyah/robscript/main/SpikeEvolved.lua"
local farm = {run=false, token=0, matchId=nil, rounds=0, retries=0, status="Pronto"}
G.FolyahFarm = farm
local down, moving, facingRight, cfgBackup = false, false, false, nil
local frozenHum, frozenWalkSpeed = nil, nil
local function log(s)
    farm.status = s
    warn("[Coliseum Farm] " .. s)
    if farm.label then farm.label.Text = s .. "\nPartidas: " .. farm.rounds .. " | Reinicios: " .. farm.retries .. " | ID: " .. tostring(farm.matchId or "?") end
end
local function getMatch() local m = IC.Match return m and m.mode == "match" and m or nil end
local function matchIdFrom(obj)
    if type(obj) ~= "table" then return nil end
    for _, key in ipairs({"matchId","matchID","MatchId","match_id"}) do
        if type(obj[key]) == "number" then return obj[key] end
    end
    if type(obj.match) == "table" then return matchIdFrom(obj.match) end
    return nil
end
local function release()
    if moving or facingRight then
        moving, facingRight = false, false
        pcall(function() RunService:UnbindFromRenderStep("FolyahFarmRight") end)
        local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
        if hum then pcall(function() hum:Move(Vector3.zero, false) end) end
    end
    if down then down = false pcall(IC.PrimaryUp) end
    if frozenHum then
        pcall(function() frozenHum.WalkSpeed = frozenWalkSpeed end)
        frozenHum, frozenWalkSpeed = nil, nil
    end
end
local function hubCfg()
    local hub = G.EzeVB
    return hub and hub.cfg
end
local function setPlay(enabled, preparing)
    local cfg = hubCfg()
    if not cfg then return false end
    if not cfgBackup then
        cfgBackup = {}
        for _, k in ipairs({"autoSpike","silentAim","autoApproach","autoBump","autoDive"}) do cfgBackup[k] = cfg[k] end
    end
    cfg.autoSpike, cfg.silentAim = not preparing, not preparing
    cfg.autoBump, cfg.autoDive = not preparing, not preparing
    cfg.autoApproach = enabled and not preparing
    return true
end
local function restore()
    local cfg = hubCfg()
    if cfg and cfgBackup then for k,v in pairs(cfgBackup) do cfg[k] = v end end
    cfgBackup = nil
end
function farm.Stop()
    farm.token += 1
    farm.run = false
    release()
    restore()
    log("Parado.")
end
local function alive(token)
    return farm.run and farm.token == token and G.FolyahFarm == farm
end
local function waitFor(token, time, pred)
    local started = os.clock()
    while alive(token) and os.clock() - started < time do
        local ok, result = pcall(pred)
        if ok and result then return result end
        task.wait(0.025)
    end
    return nil
end
local hookBox = G.FolyahFarmHook
if not hookBox and type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
    hookBox = {}
    local original
    local ok = pcall(function()
        original = hookmetamethod(game, "__namecall", (newcclosure or function(f) return f end)(function(self,...)
            if self == Menu and getnamecallmethod() == "InvokeServer" and hookBox.observe then
                pcall(hookBox.observe, ...)
            end
            return original(self,...)
        end))
    end)
    if ok then G.FolyahFarmHook = hookBox else hookBox = nil end
end
if hookBox then
    hookBox.observe = function(payload)
        if type(payload) == "table" and payload.op == "courtReady" and type(payload.matchId) == "number" then
            farm.matchId = payload.matchId
            log("ID de partida confirmado: " .. farm.matchId)
        end
    end
end
local function invoke(data)
    local ok, ret = pcall(function() return Menu:InvokeServer(data) end)
    return ok, ret
end
local function leaveMatch(token)
    release()
    setPlay(false, true)
    local id = farm.matchId or matchIdFrom(IC.Match)
    if not id then log("Sem matchId atual: interrompido para nao usar ID antigo.") return false end
    log("Saindo da partida " .. id)
    local ok,err = invoke({op="leave",matchId=id,force=true})
    if not ok then log("Falha ao sair: " .. tostring(err)) return false end
    local exited = waitFor(token,4,function() return not getMatch() end)
    if not exited then
        log("Servidor ainda nao encerrou a partida anterior.")
        return false
    end
    farm.matchId = nil
    return true
end
local function serveSetup(token)
    log("Meu saque: segurando a bola parado por 3 segundos...")
    -- The original v0.2 detector/restart remain intact. This section
    -- explicitly blocks player movement until PrimaryUp succeeds.
    setPlay(false, true)
    local cam = workspace.CurrentCamera
    local look = cam and cam.CFrame.LookVector
    if not look then log("Camera indisponivel") return false end
    local dir = Vector3.new(look.X, 0, look.Z)
    if dir.Magnitude < 0.01 then log("Direcao frontal indisponivel") return false end
    dir = dir.Unit

    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then
        log("Personagem ainda nao esta pronto para segurar o saque.")
        return false
    end

    -- Freeze WalkSpeed AND counter other client movers during the hold.
    -- This overrides a lingering goal from EzeVBMove, controller input,
    -- and horizontal sliding; restores WalkSpeed on any cancellation.
    frozenHum, frozenWalkSpeed = hum, hum.WalkSpeed
    hum.WalkSpeed = 0
    moving, facingRight = false, true
    RunService:BindToRenderStep("FolyahFarmRight", Enum.RenderPriority.Last.Value + 50, function()
        if not alive(token) or not facingRight then return end
        local currentHum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
        if not currentHum then return end
        if moving then
            currentHum:Move(dir, false)
        else
            currentHum:Move(Vector3.zero, false)
            local root = LP.Character:FindFirstChild("HumanoidRootPart")
            if root then
                local vel = root.AssemblyLinearVelocity
                root.AssemblyLinearVelocity = Vector3.new(0, vel.Y, 0)
            end
        end
    end)

    down = true
    local ok,err = pcall(IC.PrimaryDown)
    if not ok then
        release()
        log("Falha ao segurar o saque: " .. tostring(err))
        return false
    end
    local rootTime = os.clock()
    while alive(token) and getMatch() and os.clock() - rootTime < 3 do
        task.wait(0.025)
    end

    -- The 1s forward run begins ONLY after releasing the left mouse action.
    if down then down = false pcall(IC.PrimaryUp) end
    if not alive(token) or not getMatch() then release() return false end
    if frozenHum then
        pcall(function() frozenHum.WalkSpeed = frozenWalkSpeed end)
        frozenHum, frozenWalkSpeed = nil, nil
    end
    log("Bola solta: agora andando para frente por 1 segundo...")
    local walkStart = os.clock()
    moving = true
    while alive(token) and getMatch() and os.clock() - walkStart < 1 do
        task.wait(0.025)
    end
    release()
    if not alive(token) or not getMatch() then return false end

    setPlay(true)
    log("Terminou caminhada: pulando. Auto Spike + Approach ativos.")
    local jumped,jumpErr = pcall(IC.JumpDown)
    if not jumped then
        log("Falha ao iniciar salto: " .. tostring(jumpErr))
        return false
    end
    task.wait()
    pcall(IC.JumpUp)
    return true
end
local function loop(token)
    if not hubCfg() then
        log("Carregando Eze Hub...")
        local ok,err = pcall(function() loadstring(game:HttpGet(HUB))() end)
        if not ok then log("Falha no hub: " .. tostring(err)) farm.Stop() return end
    end
    if not hubCfg() then log("Eze Hub indisponivel.") farm.Stop() return end
    while alive(token) do
        if not getMatch() then
            farm.matchId = nil
            log("Entrando: Coliseu 1 / Arena 1 / Stage 4...")
            local ok,ret = invoke({op="coliseumPlay",arenaIdx=1,arena=1,stage=4,stageIdx=4})
            if not ok or (type(ret) == "table" and ret.success == false) then
                log("Entrada recusada: " .. tostring(ret))
                task.wait(4)
                continue
            end
            farm.matchId = matchIdFrom(ret) or farm.matchId
            if not waitFor(token,16,getMatch) then
                log("Partida nao apareceu. Tentando novamente...")
                task.wait(4)
                continue
            end
        end
        farm.rounds += 1
        local m = getMatch()
        log("Partida iniciada; verificando sacador...")
        -- Give the match state a small settling window to avoid a false retry
        -- while the local client still has its initial Serving=false.
        local detectedAt = os.clock()
        local serve = waitFor(token,1.1,function()
            if getMatch() ~= m then return "changed" end
            if IC.Serving == true then return "mine" end
            local elapsed = os.clock() - detectedAt
            if IC.Serving == false and elapsed >= 0.35 and (IC.Enabled == true or elapsed >= 0.8) then
                return "theirs"
            end
        end)
        if not alive(token) then break end
        if serve == "mine" then
            if serveSetup(token) then
                log("Jogando automaticamente ate terminar...")
                waitFor(token,210,function() return not getMatch() or getMatch() ~= m end)
            end
            if not alive(token) then break end
            if getMatch() and not leaveMatch(token) then farm.Stop() return end
        elseif serve == "changed" then
            log("Partida alterada; reiniciando verificacao.")
        else
            farm.retries += 1
            log("Nao sou o sacador. Reinicio #" .. farm.retries)
            if getMatch() and not leaveMatch(token) then farm.Stop() return end
        end
        setPlay(false, true)
        task.wait(0.05)
    end
    release()
    restore()
end
function farm.Start()
    if farm.run then return end
    farm.token += 1
    local token = farm.token
    farm.run = true
    task.spawn(function()
        local ok, err = xpcall(function() loop(token) end, function(e) return tostring(e) end)
        if not ok then log("Erro: " .. tostring(err)) if alive(token) then farm.Stop() end end
    end)
end

local pg = LP:WaitForChild("PlayerGui")
local ui = Instance.new("ScreenGui")
ui.Name = "FolyahColiseumFarm"
ui.ResetOnSpawn = false
ui.Parent = pg
local frame = Instance.new("Frame",ui)
frame.Size = UDim2.fromOffset(390,160)
frame.Position = UDim2.fromOffset(20,115)
frame.BackgroundColor3 = Color3.fromRGB(29,34,42)
frame.Active = true
frame.Draggable = true
Instance.new("UICorner",frame).CornerRadius = UDim.new(0,8)
local title = Instance.new("TextLabel",frame)
title.Position = UDim2.fromOffset(10,5)
title.Size = UDim2.new(1,-20,0,25)
title.BackgroundTransparency = 1
title.TextColor3 = Color3.new(1,1,1)
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "Folyah Auto Farm  |  Park Twins"
local label = Instance.new("TextLabel",frame)
label.Position = UDim2.fromOffset(10,36)
label.Size = UDim2.new(1,-20,0,65)
label.BackgroundTransparency = 1
label.TextColor3 = Color3.fromRGB(174,240,201)
label.Font = Enum.Font.Code
label.TextSize = 12
label.TextWrapped = true
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextYAlignment = Enum.TextYAlignment.Top
farm.label = label
local function button(title,x,color,callback)
    local b=Instance.new("TextButton",frame)
    b.Position=UDim2.fromOffset(x,110)
    b.Size=UDim2.fromOffset(115,37)
    b.Text=title
    b.Font=Enum.Font.GothamBold
    b.TextSize=13
    b.TextColor3=Color3.new(1,1,1)
    b.BackgroundColor3=color
    Instance.new("UICorner",b).CornerRadius=UDim.new(0,6)
    b.MouseButton1Click:Connect(callback)
end
button("INICIAR",10,Color3.fromRGB(45,129,80),farm.Start)
button("PARAR",135,Color3.fromRGB(179,75,69),farm.Stop)
button("FECHAR",260,Color3.fromRGB(80,90,108),function()
    farm.Stop()
    if hookBox then hookBox.observe = nil end
    ui:Destroy()
end)
log("Pronto. Inicio automatico em 1s.")
task.delay(1,function() if G.FolyahFarm == farm and not farm.run and ui.Parent then farm.Start() end end)
