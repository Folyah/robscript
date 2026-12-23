local VERSION = "Replay 1.1"
local G = getgenv and getgenv() or _G
if G.FolyahFarm and G.FolyahFarm.Stop then pcall(G.FolyahFarm.Stop) end
-- Clear the obsolete match-ID observer from the old auto-farm if present.
if G.FolyahFarmHook then G.FolyahFarmHook.observe = nil end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local LP = Players.LocalPlayer
local Menu = RS:WaitForChild("VBRemotes"):WaitForChild("Menu")
local IC = require(RS:WaitForChild("VBClient"):WaitForChild("InputCtl"))

local farm = {run=false, token=0, rounds=0, retries=0, status="Pronto"}
G.FolyahFarm = farm

local function getMatch()
    local m = IC.Match
    return m and m.mode == "match" and m or nil
end
local function log(message)
    farm.status = message
    warn("[Folyah Replay] " .. message)
    if farm.label then
        farm.label.Text = message
            .. "\nPartidas: " .. farm.rounds .. " | Tentativas: " .. farm.retries
    end
end
local function alive(token)
    return farm.run and farm.token == token and G.FolyahFarm == farm
end
local function waitFor(token, maxTime, condition)
    local start = os.clock()
    while alive(token) and os.clock() - start < maxTime do
        local ok, result = pcall(condition)
        if ok and result then return result end
        RunService.Heartbeat:Wait()
    end
    return nil
end

function farm.Stop()
    farm.run = false
    farm.token += 1
    log("Replay parado.")
end

local function replayLoop(token)
    while alive(token) do
        if not getMatch() then
            log("Replay: entrando no Coliseu 1 / Arena 1 / Stage 4...")
            local ok, ret = pcall(function()
                return Menu:InvokeServer({
                    op="coliseumPlay",
                    arenaIdx=1, arena=1, stage=4, stageIdx=4
                })
            end)
            if not ok or (type(ret) == "table" and ret.success == false) then
                farm.retries += 1
                log("Entrada recusada; tentando o replay novamente.")
                task.wait(0.5)
                continue
            end
            if not waitFor(token, 16, getMatch) then
                farm.retries += 1
                log("Partida nao apareceu; tentando o replay novamente.")
                task.wait(0.5)
                continue
            end
        end

        farm.rounds += 1
        log("Partida em andamento. Replay automatico ao terminar.")

        -- No serve automation, no movement, no camera adjustment,
        -- no automatic spike/jump and no interaction with the Eze Hub.
        -- Read match state every frame and replay immediately when it leaves "match".
        local activeMatch = getMatch()
        while alive(token) and getMatch() == activeMatch do
            RunService.Heartbeat:Wait()
        end
        if not alive(token) then break end
        log("Partida encerrada ou substituida. Replay imediato.")
        -- No extra sleep: start the next round as soon as client match state clears.
    end
end

function farm.Start()
    if farm.run then return end
    farm.token += 1
    local token = farm.token
    farm.run = true
    task.spawn(function()
        local ok, err = xpcall(function() replayLoop(token) end, function(e) return tostring(e) end)
        if not ok and alive(token) then
            log("Erro: " .. tostring(err))
            farm.Stop()
        end
    end)
end

local pg = LP:WaitForChild("PlayerGui")
local oldGui = pg:FindFirstChild("FolyahColiseumFarm")
if oldGui then oldGui:Destroy() end
local ui = Instance.new("ScreenGui")
ui.Name = "FolyahColiseumFarm"
ui.ResetOnSpawn = false
ui.Parent = pg

local frame = Instance.new("Frame", ui)
frame.Size = UDim2.fromOffset(390,160)
frame.Position = UDim2.fromOffset(20,115)
frame.BackgroundColor3 = Color3.fromRGB(29,34,42)
frame.Active = true
frame.Draggable = true
Instance.new("UICorner", frame).CornerRadius = UDim.new(0,8)

local title = Instance.new("TextLabel", frame)
title.Position = UDim2.fromOffset(10,5)
title.Size = UDim2.new(1,-20,0,25)
title.BackgroundTransparency = 1
title.TextColor3 = Color3.new(1,1,1)
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "Folyah | Replay do Coliseu"

local label = Instance.new("TextLabel", frame)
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

local function button(titleText, x, color, callback)
    local b = Instance.new("TextButton", frame)
    b.Position = UDim2.fromOffset(x,110)
    b.Size = UDim2.fromOffset(115,37)
    b.Text = titleText
    b.Font = Enum.Font.GothamBold
    b.TextSize = 13
    b.TextColor3 = Color3.new(1,1,1)
    b.BackgroundColor3 = color
    Instance.new("UICorner", b).CornerRadius = UDim.new(0,6)
    b.MouseButton1Click:Connect(callback)
end

button("INICIAR", 10, Color3.fromRGB(45,129,80), farm.Start)
button("PARAR", 135, Color3.fromRGB(179,75,69), farm.Stop)
button("FECHAR", 260, Color3.fromRGB(80,90,108), function()
    farm.Stop()
    ui:Destroy()
end)

log("Replay pronto. Inicio automatico em 1s.")
task.delay(1,function()
    if G.FolyahFarm == farm and not farm.run and ui.Parent then farm.Start() end
end)
