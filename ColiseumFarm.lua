local VERSION = "0.6"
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
local cameraRestore, airFacingRestore = nil, nil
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
    -- Release the held serve before touching the camera or the other controls.
    if down then down = false pcall(IC.PrimaryUp) end
    moving, facingRight = false, false
    pcall(function() RunService:UnbindFromRenderStep("FolyahFarmRight") end)
    local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if hum then pcall(function() hum:Move(Vector3.zero, false) end) end
    if cameraRestore then IC._airFacingXZ = airFacingRestore end
    airFacingRestore = nil
    local previous = cameraRestore
    cameraRestore = nil
    if previous then
        pcall(function()
            local cam = workspace.CurrentCamera
            if cam and cam == previous.camera then
                local focus = cam.Focus.Position
                if previous.distance > 0.2 then
                    cam.CFrame = CFrame.lookAt(focus - previous.look * previous.distance, focus)
                else
                    cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + previous.look)
                end
            end
        end)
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
    log("Meu saque: aguardando personagem e controles...")
    -- The match can report the local serve before the character finishes spawning.
    -- Require a live character and stable serve state before sending input.
    local stableSince
    local ready = waitFor(token, 12, function()
        if not getMatch() or IC.Serving ~= true or IC.Enabled ~= true then
            stableSince = nil
            return nil
        end
        local char = LP.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not char or not hum or hum.Health <= 0 or not root then
            stableSince = nil
            return nil
        end
        stableSince = stableSince or os.clock()
        if os.clock() - stableSince >= 0.45 then return true end
    end)
    if not ready then
        local char = LP.Character
        log(("Saque ainda nao pronto apos carregar (Serving=%s, Enabled=%s, personagem=%s)."):format(
            tostring(IC.Serving), tostring(IC.Enabled), tostring(char ~= nil)))
        return false
    end
    log("Personagem pronto; iniciando saque para a direita...")
    -- Prevent the Eze Hub aim controller from fighting the right-facing setup.
    setPlay(false, true)
    local cam = workspace.CurrentCamera
    local right = cam and cam.CFrame.RightVector
    if not right then log("Camera indisponivel") return false end
    local dir = Vector3.new(right.X, 0, right.Z)
    if dir.Magnitude < 0.01 then log("Direita da camera indisponivel") return false end
    dir = dir.Unit
    -- Lock the camera 90 degrees to its original RIGHT, rather than merely
    -- turning the avatar. The game's serving ray uses the camera viewpoint.
    local originalLook = cam.CFrame.LookVector
    local pitch = math.clamp(originalLook.Y, -0.95, 0.95)
    local horizontal = math.sqrt(1 - pitch * pitch)
    local cameraLook = Vector3.new(dir.X * horizontal, pitch, dir.Z * horizontal).Unit
    local focusAtStart = cam.Focus.Position
    local cameraDistance = (cam.CFrame.Position - focusAtStart).Magnitude
    local function faceCameraRight()
        local camera = workspace.CurrentCamera
        if not camera then return end
        -- The native camera updates Focus as the player moves. Orbit around
        -- that moving focus and retain the original viewing pitch/distance.
        local focus = camera.Focus.Position
        if cameraDistance > 0.2 then
            camera.CFrame = CFrame.lookAt(focus - cameraLook * cameraDistance, focus)
        else
            camera.CFrame = CFrame.lookAt(camera.CFrame.Position, camera.CFrame.Position + cameraLook)
        end
    end
    cameraRestore = {
        camera = cam,
        look = cam.CFrame.LookVector,
        distance = (cam.CFrame.Position - cam.Focus.Position).Magnitude,
    }
    airFacingRestore = IC._airFacingXZ
    moving, facingRight = false, true
    RunService:BindToRenderStep("FolyahFarmRight", Enum.RenderPriority.Last.Value + 20, function()
        if not alive(token) or not facingRight then return end
        local char = LP.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if root then
            root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
            IC._airFacingXZ = dir
        end
        if hum then
            if moving then
                hum:Move(dir, false)
            else
                hum:Move(Vector3.zero, false)
            end
        end
        -- RenderPriority.Last runs after the default Roblox camera controller.
        faceCameraRight()
    end)
    -- Apply the viewpoint before pressing the serve button, too.
    faceCameraRight()
    local ok,err = pcall(IC.PrimaryDown)
    if not ok then release() log("Falha ao segurar ataque: " .. tostring(err)) return false end
    down = true
    -- Start moving only after the press call succeeds. Keep the hold for the
    -- full configured interval even if the game's Serving flag changes mid-serve.
    task.wait(0.1)
    if not alive(token) or not getMatch() then
        release()
        return false
    end
    local pressedAt = os.clock()
    moving = true
    while alive(token) and getMatch() and os.clock() - pressedAt < 3 do
        task.wait(0.025)
    end
    moving = false
    if down then down = false pcall(IC.PrimaryUp) end
    -- Keep the camera aimed right briefly after releasing.
    local releasedAt = os.clock()
    while alive(token) and getMatch() and os.clock() - releasedAt < 0.3 do task.wait(0.025) end
    release()
    if not alive(token) then return false end
    -- Always restore the hub controls after the serve attempt, including when
    -- the match state changes during the release window.
    setPlay(true)
    if not getMatch() then return false end
    log("Saque concluido; camera original restaurada; Approach ativo.")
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
