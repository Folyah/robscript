-- Coliseum Probe v1.0: passive, local-only diagnostics.
-- Does not start matches, click buttons, move the player, or send remotes.
local G = getgenv and getgenv() or _G
if G.FolyahColiseumProbe and G.FolyahColiseumProbe.Stop then
    pcall(G.FolyahColiseumProbe.Stop)
end
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CoreGui = game:GetService("CoreGui")
local LP = Players.LocalPlayer
local pg = LP:WaitForChild("PlayerGui")
local active, buffer, recent = true, {}, {}
local probe = {}
G.FolyahColiseumProbe = probe

local function short(v, max)
    v = tostring(v or "")
    v = v:gsub("[%c]", " ")
    return #v > (max or 130) and (v:sub(1, (max or 130) - 3) .. "...") or v
end
local function describe(v, depth)
    depth = depth or 0
    local tv = typeof(v)
    if tv == "Instance" then return short(v:GetFullName(), 140) end
    if tv == "Vector3" or tv == "CFrame" then return short(v, 100) end
    if tv == "string" then return '"' .. short(v, 65) .. '"' end
    if tv == "table" then
        if depth > 0 then return "{...}" end
        local parts, count = {}, 0
        for k, x in pairs(v) do
            count += 1
            if count > 10 then table.insert(parts, "..."); break end
            table.insert(parts, short(k, 25) .. "=" .. describe(x, depth+1))
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    return short(v, 65)
end
local function log(kind, message)
    if not active then return end
    local entry = string.format("[%s] %s %s", os.date("%H:%M:%S"), kind, short(message, 420))
    table.insert(buffer, entry)
    if #buffer > 160 then table.remove(buffer, 1) end
    table.insert(recent, entry)
    if #recent > 24 then table.remove(recent, 1) end
    warn("[Coliseum Probe] " .. entry)
    if probe.Refresh then pcall(probe.Refresh) end
end

local gui = Instance.new("ScreenGui")
gui.Name = "Folyah_Coliseum_Probe"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
local parentOk, parent = pcall(function() return gethui and gethui() end)
gui.Parent = parentOk and parent or CoreGui
local frame = Instance.new("Frame", gui)
frame.Size = UDim2.fromOffset(470, 305)
frame.Position = UDim2.new(0, 18, 0, 85)
frame.BackgroundColor3 = Color3.fromRGB(23, 28, 36)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
local corner = Instance.new("UICorner", frame)
corner.CornerRadius = UDim.new(0, 8)
local header = Instance.new("TextLabel", frame)
header.Size = UDim2.new(1, -16, 0, 32)
header.Position = UDim2.fromOffset(8, 4)
header.Text = "COLISEUM PROBE  |  Local-only monitor"
header.Font = Enum.Font.GothamBold
header.TextSize = 14
header.TextColor3 = Color3.fromRGB(240,245,252)
header.BackgroundTransparency = 1
header.TextXAlignment = Enum.TextXAlignment.Left
local result = Instance.new("TextBox", frame)
result.Position = UDim2.fromOffset(9, 41)
result.Size = UDim2.new(1, -18, 1, -92)
result.BackgroundColor3 = Color3.fromRGB(14,18,24)
result.TextColor3 = Color3.fromRGB(202,232,216)
result.Font = Enum.Font.Code
result.TextSize = 12
result.MultiLine = true
result.TextWrapped = true
result.TextEditable = false
result.ClearTextOnFocus = false
result.TextXAlignment = Enum.TextXAlignment.Left
result.TextYAlignment = Enum.TextYAlignment.Top
result.Text = "Carregando diagnostico..."
local c = Instance.new("UICorner", result)
c.CornerRadius = UDim.new(0, 5)
local function button(name, x, width)
    local b = Instance.new("TextButton", frame)
    b.Size = UDim2.fromOffset(width, 32)
    b.Position = UDim2.new(0, x, 1, -41)
    b.Text = name
    b.BackgroundColor3 = Color3.fromRGB(50,94,126)
    b.TextColor3 = Color3.fromRGB(255,255,255)
    b.TextSize = 13
    b.Font = Enum.Font.GothamBold
    local co = Instance.new("UICorner", b)
    co.CornerRadius = UDim.new(0, 5)
    return b
end
probe.Refresh = function()
    if result.Parent then result.Text = table.concat(recent, "\n") end
end

local keywords = {
    "colis", "arena", "stage", "park", "twins", "start", "play", "queue",
    "retry", "replay", "leave", "exit", "back", "continue", "tournament",
    "sair", "iniciar", "jogar", "voltar", "repetir", "proximo",
}
local function relevant(value)
    value = tostring(value or ""):lower()
    for _, token in ipairs(keywords) do
        if value:find(token, 1, true) then return true end
    end
    return false
end
local function clickable(obj)
    local p = obj
    for _ = 1, 7 do
        if not p then return "-" end
        if p:IsA("TextButton") or p:IsA("ImageButton") then
            return short(p:GetFullName(), 125)
        end
        p = p.Parent
    end
    return "-"
end
local function scanUI()
    local n, matched, seen = 0, 0, {}
    for _, base in ipairs({pg, CoreGui}) do
        for _, obj in ipairs(base:GetDescendants()) do
            n += 1
            if n > 12000 then break end
            local text = ""
            local ok = pcall(function()
                if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                    text = obj.Text
                end
            end)
            local name = obj.Name
            if ok and (relevant(text) or relevant(name)) and not obj:IsDescendantOf(gui) then
                local path = short(obj:GetFullName(), 150)
                if not seen[path] then
                    seen[path] = true
                    matched += 1
                    log("UI", "path=" .. path .. " text=" .. short(text, 68) .. " button=" .. clickable(obj))
                    if matched >= 55 then return end
                end
            end
        end
    end
    log("UI", "scan complete; objects=" .. n .. " matches=" .. matched)
end
local IC
pcall(function()
    IC = require(RS:WaitForChild("VBClient", 6):WaitForChild("InputCtl", 6))
end)
local function gameSnapshot()
    if not IC then
        log("STATE", "InputCtl not available")
        return
    end
    local M = IC.Match
    local mode = "?"
    pcall(function() mode = IC.GetMode and IC.GetMode() or "?" end)
    local bi
    pcall(function() bi = IC.BallInfo and IC.BallInfo() end)
    log("STATE", "Serving=" .. describe(IC.Serving) ..
        " Tossed=" .. describe(IC.Tossed) ..
        " GetMode=" .. describe(mode) ..
        " MatchMode=" .. describe(M and M.mode) ..
        " MyTeam=" .. describe(M and M.myTeam) ..
        " BallTeam=" .. describe(bi and bi.team) ..
        " ToPlay=" .. describe(bi and bi.toPlay) ..
        " Touches=" .. describe(bi and bi.touches))
    if type(M) == "table" then
        local fields = {}
        for k, v in pairs(M) do
            if relevant(k) or tostring(k):lower():find("mode") then
                table.insert(fields, short(k, 30) .. "=" .. describe(v))
                if #fields >= 12 then break end
            end
        end
        log("MATCH", table.concat(fields, " | "))
    end
end

button("Ler tela + estado", 10, 170).MouseButton1Click:Connect(function()
    log("SCAN", "Manual snapshot")
    gameSnapshot()
    scanUI()
end)
button("Copiar relatorio", 191, 157).MouseButton1Click:Connect(function()
    local clip = setclipboard or toclipboard
    if type(clip) == "function" then
        local ok, err = pcall(clip, table.concat(buffer, "\n"))
        log("COPY", ok and "Copiado. Cole no chat." or ("Error: " .. tostring(err)))
    else
        log("COPY", "Clipboard unsupported. Logs also in executor console.")
    end
end)
button("Desligar", 359, 101).MouseButton1Click:Connect(function()
    active = false
    gui:Destroy()
end)
probe.Stop = function() active = false if gui.Parent then gui:Destroy() end end

if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
    local original
    local ok, err = pcall(function()
        original = hookmetamethod(game, "__namecall", (newcclosure or function(fn) return fn end)(function(self, ...)
            local method = getnamecallmethod()
            if active and (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance"
                and (self:IsA("RemoteEvent") or self:IsA("RemoteFunction")) then
                local path = self:GetFullName()
                -- Exclude high-frequency spike/aim remote traffic; record match controls.
                if (path:find("VB") or relevant(path)) and self.Name ~= "Input" and self.Name ~= "Aim" then
                    local packed = table.pack(...)
                    local parts = {}
                    for i = 1, math.min(packed.n, 8) do parts[i] = describe(packed[i]) end
                    task.defer(log, "NET", short(path, 130) .. "." .. method .. "(" .. table.concat(parts, ", ") .. ")")
                end
            end
            return original(self, ...)
        end))
    end)
    log("HOOK", ok and "Remote monitor active" or ("Monitor unavailable: " .. tostring(err)))
else
    log("HOOK", "This executor does not support passive remote monitoring")
end
log("INFO", "Open Coliseum I / Arena 1 / Park Twins, click stage Start once, then Leave once.")
log("INFO", "Press [Ler tela + estado] at the selection menu and inside the match.")
gameSnapshot()
scanUI()
task.spawn(function()
    local last = ""
    while active do
        local s = "missing"
        if IC then
            pcall(function()
                local M = IC.Match
                s = tostring(IC.Serving) .. "|" .. tostring(IC.Tossed) .. "|" .. tostring(M and M.mode) .. "|" .. tostring(M and M.myTeam)
            end)
        end
        if s ~= last then
            last = s
            log("CHANGE", s)
        end
        task.wait(0.4)
    end
end)
