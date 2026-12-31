local VERSION = "1.6.48-kore.3"
local CFG_FILE = "vb_hub_cfg.json"

local G = getgenv and getgenv() or _G
local TOKEN = {}
G.EzeVBToken = TOKEN
if G.EzeVB and G.EzeVB.Unload then pcall(G.EzeVB.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end
if G.EzeVBToken ~= TOKEN then return end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Http = game:GetService("HttpService")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer

local Remotes = RS:WaitForChild("VBRemotes")
local InputR = Remotes:WaitForChild("Input")
local AimR = Remotes:FindFirstChild("Aim")
local function say(text)
	warn("[Eze Hub] " .. text)
	pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Eze Hub", Text = text, Duration = 12 }) end)
end
local loaded, IC, Config, BallMath = pcall(function()
	return require(RS:WaitForChild("VBClient"):WaitForChild("InputCtl")), require(RS:WaitForChild("VB"):WaitForChild("Config")), require(RS.VB:WaitForChild("BallMath"))
end)
if not loaded then
	say("Your executor can't load this game's modules (require), so the hub can't run on it.")
	return
end

local cfg = { silentAim = false, aimServe = true, curve = true, redirect = true, autoSpike = false, serveM1Pulse = false, minCloseness = 0.6, autoThunderTap = false, thunderTapT = 0.43, thunderJumpLead = 1.06, jumpControlHold = 0.35, azureHold = true, longReach = false, reachRange = 24, autoBump = false, autoDive = false, diveReach = 45, diveLead = 0.65, diveSpeedThreshold = 100, autoMove = false, jumpBoost = 1, instantTurn = false, autoApproach = false, setHoldKey = "Q", jumpLead = 0.62, edgePriority = true, openCourtAim = true, adaptiveDefenseAim = false, adaptiveTrajectoryAim = false, smoothAimTurn = true, smoothTurnSpeed = 300, aimStyle = "Open Spot", approachSpikeMode = "Off", azureOpenOnly = false, autoReload = false, infStamina = false, snipeTech = false, instantServeAnyTouch = false }
pcall(function() for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do if cfg[k] ~= nil then cfg[k] = v end end end)
-- Custom build: the original teleport reload fetched the upstream GitHub file and
-- would silently replace these fixes. Keep it off even if an old config enabled it.
cfg.autoReload = false
local function saveCfg() pcall(function() writefile(CFG_FILE, Http:JSONEncode(cfg)) end) end

local S = { conns = {}, cfg = cfg, instantDive = false, skillSpam = false, aimed = 0, autoSwings = 0, reachHits = 0, bumps = 0, dives = 0, spikeSpeed = 75, scanCost = 0, lastSpot = "-", lastLand = "-" }
G.EzeVB = S
local function alive() return G.EzeVB == S end
local function conn(c) table.insert(S.conns, c) return c end

-- Local visual heading only: no input, physics, prediction or camera reading.
do
    local markers = {}
    local oldMatch, oldTeam, oldCharacter
    local nextFrame = 0
    local function destroyMarker(marker)
        for i = #marker.objects, 1, -1 do
            pcall(function() marker.objects[i]:Destroy() end)
        end
    end
    function S.clearFacingArrows()
        for char, marker in pairs(markers) do
            destroyMarker(marker)
            markers[char] = nil
        end
        oldMatch, oldTeam, oldCharacter = nil, nil, nil
        nextFrame = 0
    end
    local function makeMarker(root)
        local marker = {root = root, objects = {}, points = {}, beams = {}}
        local function new(class)
            local obj = Instance.new(class)
            table.insert(marker.objects, obj)
            return obj
        end
        local ok = pcall(function()
            for i = 1, 4 do
                local point = new("Attachment")
                point.Name = "FolyahFacingPoint" .. i
                point.Visible = false
                point.Parent = root
                marker.points[i] = point
            end
            for i, pair in ipairs({{1,2},{2,3},{2,4}}) do
                local beam = new("Beam")
                beam.Name = "FolyahFacingArrow" .. i
                beam.Attachment0, beam.Attachment1 = marker.points[pair[1]], marker.points[pair[2]]
                beam.FaceCamera = true
                beam.Color = ColorSequence.new(Color3.fromRGB(255, 226, 35))
                beam.Transparency = NumberSequence.new(0)
                beam.LightEmission, beam.LightInfluence = 0.55, 0
                beam.Width0, beam.Width1 = 0.65, 0.65
                beam.CurveSize0, beam.CurveSize1 = 0, 0
                beam.Segments = 1
                beam.Enabled = false
                beam.Parent = marker.points[1]
                marker.beams[i] = beam
            end
        end)
        if not ok then destroyMarker(marker) return nil end
        return marker
    end
    local function updateMarker(marker)
        local root = marker.root
        local heading = root.CFrame.LookVector
        local dir = Vector3.new(heading.X, 0, heading.Z)
        local visible = dir.Magnitude > 0.01
        if visible then
            dir = dir.Unit
            local right = Vector3.new(-dir.Z, 0, dir.X)
            local start = root.Position + Vector3.new(0, 3.2, 0) + dir * 1.25
            local tip = start + dir * 8
            local base = tip - dir * 2.8
            local points = {start, tip, base + right * 1.8, base - right * 1.8}
            for i, point in ipairs(marker.points) do
                point.Position = root.CFrame:PointToObjectSpace(points[i])
            end
        end
        for _, beam in ipairs(marker.beams) do beam.Enabled = visible end
    end
    local facingConn
    facingConn = conn(RunService.RenderStepped:Connect(function()
        if not alive() then
            S.clearFacingArrows()
            facingConn:Disconnect()
            return
        end
        local M, mine = IC.Match, LP.Character
        local team = M and M.myTeam
        if M ~= oldMatch or team ~= oldTeam or mine ~= oldCharacter then
            S.clearFacingArrows()
            oldMatch, oldTeam, oldCharacter = M, team, mine
        end
        local teams = M and M.teams
        local ours = type(teams) == "table" and teams[team]
        local theirs = type(teams) == "table" and teams[team == 1 and 2 or 1]
        if (team ~= 1 and team ~= 2) or not mine or not mine.Parent
            or type(ours) ~= "table" or type(ours.members) ~= "table"
            or type(theirs) ~= "table" or type(theirs.members) ~= "table" then
            if next(markers) then S.clearFacingArrows() end
            return
        end
        local now = os.clock()
        if now < nextFrame then return end
        nextFrame = now + 1 / 30
        local excluded, targets = {[mine] = true}, {}
        for _, member in ipairs(ours.members) do
            if type(member) == "table" and member.char then excluded[member.char] = true end
        end
        local count = 0
        for _, member in ipairs(theirs.members) do
            local char = type(member) == "table" and member.char
            if count >= 12 then break end
            if typeof(char) == "Instance" and char:IsA("Model") and char:IsDescendantOf(workspace)
                and not excluded[char] and not targets[char] then
                local root = char:FindFirstChild("HumanoidRootPart")
                if root and root:IsA("BasePart") then
                    targets[char] = root
                    count = count + 1
                end
            end
        end
        for char, marker in pairs(markers) do
            if targets[char] ~= marker.root then
                destroyMarker(marker)
                markers[char] = nil
            end
        end
        for char, root in pairs(targets) do
            local marker = markers[char] or makeMarker(root)
            if marker then
                markers[char] = marker
                if not pcall(updateMarker, marker) then
                    destroyMarker(marker)
                    markers[char] = nil
                end
            end
        end
    end))
end

-- Instant Dive is initialized with the hub core, before the external UI library.
-- This keeps the shortcut available even if the main UI fails to finish loading.
local SKILL_SPAM_KEY = Enum.KeyCode.G
local SKILL_SPAM_INTERVAL = 0.08
local SKILL_SPAM_HOLD = 0.03
local VIM
pcall(function() VIM = game:GetService("VirtualInputManager") end)

local function sendSkillKey(down)
    if VIM then
        local ok = pcall(function() VIM:SendKeyEvent(down, SKILL_SPAM_KEY, false, game) end)
        if not ok then ok = pcall(function() VIM:SendKeyEvent(down, SKILL_SPAM_KEY, false) end) end
        if ok then return end
    end
    if down then
        local fn = keypress or (syn and syn.keypress)
        if fn then pcall(fn, SKILL_SPAM_KEY) end
    else
        local fn = keyrelease or (syn and syn.keyrelease)
        if fn then pcall(fn, SKILL_SPAM_KEY) end
    end
end

local function updateInstantButton()
    local b = S.instantButton
    if b and b.Parent then
        b.Text = S.instantDive and "INSTANT DIVE\nZ | ON" or "INSTANT DIVE\nZ | OFF"
        b.BackgroundColor3 = S.instantDive
            and Color3.fromRGB(37, 143, 88)
            or Color3.fromRGB(112, 61, 61)
    end
    local sb = S.skillButton
    if sb and sb.Parent then
        sb.Text = S.skillSpam and "SKILL SPAM (G)\nX | ON" or "SKILL SPAM (G)\nX | OFF"
        sb.BackgroundColor3 = S.skillSpam
            and Color3.fromRGB(37, 143, 88)
            or Color3.fromRGB(112, 61, 61)
    end
end

local function toggleInstantDive()
    if not alive() then return end
    S.instantDive = not S.instantDive
    updateInstantButton()
end

local function toggleSkillSpam()
    if not alive() then return end
    S.skillSpam = not S.skillSpam
    if not S.skillSpam then
        if S.skillSpamDown then
            S.skillSpamDown = false
            sendSkillKey(false)
        end
        S.nextSkillSpam, S.skillSpamReleaseAt = nil, nil
    end
    updateInstantButton()
end

local function makeInstantButton(parent, name, text, position, callback)
    local button = Instance.new("TextButton")
    button.Name = name
    button.Size = UDim2.fromOffset(144, 52)
    button.Position = position
    button.Text = text
    button.TextColor3 = Color3.new(1, 1, 1)
    button.Font = Enum.Font.GothamBold
    button.TextSize = 14
    button.BorderSizePixel = 0
    button.AutoButtonColor = true
    button.ZIndex = 10
    button.Parent = parent
    Instance.new("UICorner", button).CornerRadius = UDim.new(0, 9)
    conn(button.MouseButton1Click:Connect(callback))
    return button
end

local function ensureInstantButton()
    if not alive() then return end
    local playerGui = LP:FindFirstChildOfClass("PlayerGui")
    if not playerGui then return end
    if S.instantGui and S.instantGui.Parent == playerGui
        and S.instantButton and S.instantButton.Parent == S.instantGui
        and S.skillButton and S.skillButton.Parent == S.instantGui then
        if not S.instantGui.Enabled then S.instantGui.Enabled = true end
        updateInstantButton()
        return
    end

    if S.instantGui then pcall(function() S.instantGui:Destroy() end) end
    local old = playerGui:FindFirstChild("FolyahInstantDive")
    if old then old:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "FolyahInstantDive"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 10000
    gui.IgnoreGuiInset = true
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Enabled = true

    S.instantGui = gui
    S.instantButton = makeInstantButton(gui, "InstantDiveToggle", "INSTANT DIVE\nZ | OFF", UDim2.new(0, 14, 0.52, 0), toggleInstantDive)
    S.skillButton = makeInstantButton(gui, "SkillSpamToggle", "SKILL SPAM (G)\nX | OFF", UDim2.new(0, 14, 0.52, 60), toggleSkillSpam)
    updateInstantButton()
    gui.Parent = playerGui
end

-- Bind Z/X independently of the visual UI: losing the GUI never loses the shortcuts.
conn(UIS.InputBegan:Connect(function(input, processed)
    if processed or UIS:GetFocusedTextBox() then return end
    if input.KeyCode == Enum.KeyCode.Z then toggleInstantDive() end
    if input.KeyCode == Enum.KeyCode.X then toggleSkillSpam() end
end))

-- Skill spam loop: repeats the skill key (G) while X-toggled ON; X again stops it.
conn(RunService.Heartbeat:Connect(function()
    if not alive() then return end
    local now = os.clock()
    if not S.skillSpam then
        if S.skillSpamDown then
            S.skillSpamDown = false
            sendSkillKey(false)
        end
        return
    end
    if S.skillSpamDown then
        if now >= (S.skillSpamReleaseAt or 0) then
            S.skillSpamDown = false
            sendSkillKey(false)
            S.nextSkillSpam = now + SKILL_SPAM_INTERVAL
        end
    elseif now >= (S.nextSkillSpam or 0) then
        S.skillSpamDown = true
        S.skillSpamReleaseAt = now + SKILL_SPAM_HOLD
        sendSkillKey(true)
    end
end))

local firstOK, firstErr = pcall(ensureInstantButton)
if not firstOK then warn("[Eze Hub] Instant Dive GUI: " .. tostring(firstErr)) end

-- Recreate the button if Roblox or another UI removes it, including on respawns.
conn(RunService.Heartbeat:Connect(function()
    if not alive() then return end
    local now = os.clock()
    if now < (S.nextInstantUICheck or 0) then return end
    S.nextInstantUICheck = now + 1
    local ok, err = pcall(ensureInstantButton)
    if not ok then warn("[Eze Hub] Instant Dive GUI: " .. tostring(err)) end
end))

local function geo()
	local M = IC.Match
	if not M or not M.origin then return end
	return M, M.origin, M.myTeam == 1 and 1 or -1, M.depth or 33.5, (M.width or 37.5) / 2
end

local INSET = 0.6
local SAFE = 0.3
local RUN = 24
local REACT = 0.25

local function enemies(o, side, depth, hw)
	local list, seen = {}, {}
	local match = IC.Match
	local teams = match and match.teams
	local ours = teams and teams[match.myTeam]
	local theirs = teams and teams[match.myTeam == 1 and 2 or 1]
	local teammates, opponents = {}, {}
	local identified = false
	for _, member in ipairs(ours and ours.members or {}) do
		if member.char then teammates[member.char] = true end
	end
	for _, member in ipairs(theirs and theirs.members or {}) do
		if member.char then opponents[member.char] = true identified = true end
	end
	local function consider(m)
		if m == LP.Character or seen[m] or teammates[m] or
			(identified and not opponents[m]) or not m:IsA("Model") then return end
		local r = m:FindFirstChild("HumanoidRootPart")
		if not r then return end
		seen[m] = true
		local v = r.AssemblyLinearVelocity
		local pos = r.Position - o
		local d = r.Position + Vector3.new(v.X, 0, v.Z) * REACT - o
		if d.X * side > -1.5 and math.abs(d.X) < depth + 12 and math.abs(d.Z) < hw + 12 and math.abs(d.Y) < 40 then
			local hum = m:FindFirstChildOfClass("Humanoid")
			local hx, hz
			if cfg.adaptiveTrajectoryAim then
				local look = r.CFrame.LookVector
				local flat = math.sqrt(look.X * look.X + look.Z * look.Z)
				if flat > 0.01 then hx, hz = look.X * side / flat, look.Z / flat end
			end
			table.insert(list, {
				x = d.X * side, z = d.Z, nowX = pos.X * side, nowZ = pos.Z,
				vx = v.X * side, vz = v.Z, y = pos.Y, hx = hx, hz = hz,
				air = pos.Y > 5 or (hum and hum.FloorMaterial == Enum.Material.Air),
			})
		end
	end
	-- The match roster is authoritative even when character models are nested.
	for _, member in ipairs(theirs and theirs.members or {}) do
		if member.char then consider(member.char) end
	end
	local function scan(parent)
		for _, m in ipairs(parent:GetChildren()) do consider(m) end
	end
	scan(workspace)
	local vc = workspace:FindFirstChild("VBCharacters")
	if vc then scan(vc) end
	return list
end

local function contactY(root, o)
	local ok, bi = pcall(IC.BallInfo)
	local mode = IC.GetMode and IC.GetMode()
	if ok and type(bi) == "table" and bi.traj and (mode == "air" or mode == "serveAir") then
		return BallMath.PosAt(bi.traj, workspace:GetServerTimeNow()).Y - o.Y
	end
	return math.max(root.Position.Y - o.Y + 4, IC.Serving and 0 or 16)
end

local candX, candZ, candS, candGap, candTier, candRisk, candClear = {}, {}, {}, {}, {}, {}, {}
local function computeSpot()
	local M, o, side, depth, hw = geo()
	local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	if not M or not root then S.spot = nil return end
	local foes = enemies(o, side, depth, hw)
	local ex, sz = depth - INSET, hw - INSET
	local cy = contactY(root, o)
	local meters = Config.StudsToContactMeters(cy)
	local minX = meters >= 4 and 2.5 or meters >= 3.6 and 4 or 7.6
	local mx, mz = (root.Position.X - o.X) * side, root.Position.Z - o.Z
	local speed = math.max(IC.Serving and cfg.adaptiveDefenseAim and cfg.aimServe and (S.serveSpeed or 75) or S.spikeSpeed, 30)
	local netClear = Config.NetHeight + Config.Ball.Radius + 1.6
	local serving = IC.Serving == true
	-- Azure Spike: optionally target vacant landing spots without solving
	-- a path around net-side defenders; legal net clearance still applies.
	local azureOpenOnly = false
	if (not serving or not cfg.adaptiveDefenseAim or not cfg.aimServe) and cfg.azureOpenOnly and cfg.approachSpikeMode == "Azure Spike" then
		local ok, mods = pcall(Config.ComputeTraitModifiers, LP.Character)
		azureOpenOnly = ok and type(mods) == "table" and not not mods.hasAngelicGrace
	end
	if serving then minX = 16 end
	local classic = serving or cfg.aimStyle == "Corners & Lines"
	local high = not serving and meters >= 3.6
	-- Re-evaluate every visible defender for each landing spot.
	-- Without a defender model, Adaptive Aim uses legal safety margins.
	local adaptive = cfg.adaptiveDefenseAim and (not serving or cfg.aimServe)
	local trajectory = adaptive and cfg.adaptiveTrajectoryAim and #foes > 0
	if S.scanCost > 0.003 then S.coarse = true
	elseif adaptive and S.scanCost < 0.0015 then S.coarse = false end
	-- On an actual contact, use the ball's X/Z as well as its height when
	-- it is plausibly close to the player (long-reach contacts included).
	if adaptive and not serving and IC.GetMode and IC.GetMode() ~= "ground" then
		local ok, bi = pcall(IC.BallInfo)
		if ok and type(bi) == "table" and bi.traj then
			local posOK, ball = pcall(BallMath.PosAt, bi.traj, workspace:GetServerTimeNow())
			if posOK and typeof(ball) == "Vector3" and (ball - root.Position).Magnitude <= 30 then
				mx, mz, cy = (ball.X - o.X) * side, ball.Z - o.Z, ball.Y - o.Y
				meters = Config.StudsToContactMeters(cy)
				minX = meters >= 4 and 2.5 or meters >= 3.6 and 4 or 7.6
			end
		end
	end
	-- Confidence check for the optional hypothetical trajectory ranker.
	local function finite(v) return type(v) == "number" and v == v and math.abs(v) < math.huge end
	if trajectory then
		trajectory = finite(mx) and finite(mz) and finite(cy) and cy > 0 and finite(speed) and speed > 0
		for _, e in ipairs(foes) do
			if not finite(e.nowX) or not finite(e.nowZ) or not finite(e.y)
				or not finite(e.vx) or not finite(e.vz) then trajectory = false break end
		end
	end
	local step = trajectory and (S.coarse and 3 or 2) or (S.coarse and 2 or 1)
	local gravity = trajectory and tonumber(Config.WorldGravity) or nil
	if not finite(gravity) or gravity <= 0 then gravity = 0 end
	-- Precompute bounded motion once per scan, rather than per grid cell.
	if adaptive then
		for _, e in ipairs(foes) do
			local vx, vz = e.vx or 0, e.vz or 0
			local magnitude = math.sqrt(vx * vx + vz * vz)
			local scale = magnitude > RUN and RUN / magnitude or 1
			e.aimVX, e.aimVZ = vx * scale, vz * scale
			e.aimMoving = magnitude >= 2.5
			e.aimMotionX = e.aimMoving and vx / magnitude or 0
			e.aimMotionZ = e.aimMoving and vz / magnitude or 0
		end
	end
	local function arrival(e, px, pz, time)
		local reaction = math.min(REACT, time)
		local dx0, dz0 = e.nowX - px, e.nowZ - pz
		local pd = math.sqrt(dx0 * dx0 + dz0 * dz0)
		local dx1, dz1 = dx0 + e.aimVX * reaction, dz0 + e.aimVZ * reaction
		local fd = math.sqrt(dx1 * dx1 + dz1 * dz1)
		local stationary = pd <= 4.5 and 0 or reaction + (pd - 4.5) / RUN
		local momentum = reaction + math.max(0, fd - 4.5) / RUN
		return math.min(stationary, momentum), math.min(pd, fd)
	end
	-- Approximate receiver clearance for a nominal straight path plus a
	-- plausible curved-height envelope. This is NOT native ball physics.
	-- Reaction, ordinary run and standing-contact estimates are hypothetical
	-- offline sensitivity parameters, not verified native measurements.
	local function trajectoryMargins(e, x, z, flight, arc, landingOnly)
		local dx, dz = x - mx, z - mz
		if dx <= 0.1 or flight <= 0 then return 99, 99 end
		local first = math.clamp(-mx / dx, 0, 1)
		local stationary, runMargin = 99, 99
		local minH = math.max(0, e.y - 7)
		local maxH = e.y + (e.air and 10 or 8)
		local function sample(f)
			if f < first or f > 1 then return end
			local px, pz = mx + dx * f, mz + dz * f
			local low = cy * (1 - f)
			local highY = low + arc * 4 * f * (1 - f)
			if f < 1 and (highY < minH or low > maxH) then return end
			local t = f * flight
			local reaction = math.min(REACT, t)
			local u = math.max(0, t - REACT)
			local rx, rz = px - e.nowX, pz - e.nowZ
			local pd = math.sqrt(rx * rx + rz * rz)
			local carry = (not serving and e.aimMoving) and reaction or 0
			local fx, fz = rx - e.aimVX * carry, rz - e.aimVZ * carry
			local closest = math.min(pd, math.sqrt(fx * fx + fz * fz))
			stationary = math.min(stationary, pd - 4.5)
			local ordinary = 4.5 + RUN * u
			-- Heading is a weak movement cue only. A stationary bump radius
			-- remains unaffected even if the avatar faces the other way.
			local turn = 0
			if pd > 4.5 and closest > 4.5 then
				local hasHeading = finite(e.hx) and finite(e.hz)
				local headingDot = hasHeading and math.clamp((rx * e.hx + rz * e.hz) / pd, -1, 1) or 0
				local alignment = headingDot
				if e.aimMoving and not serving then
					-- Actual motion is a better cue than direction of the avatar.
					local motionDot = math.clamp((rx * e.aimMotionX + rz * e.aimMotionZ) / pd, -1, 1)
					alignment = hasHeading and (0.75 * motionDot + 0.25 * headingDot) or motionDot
				elseif not hasHeading then
					alignment = 1 -- missing heading supplies no turn bonus
				end
				turn = math.min(0.35, 0.175 * (1 - alignment), RUN * u * 0.1)
			end
			runMargin = math.min(runMargin, closest - ordinary + turn)
		end
		-- Uniform samples across receiving half plus closest approach and
		-- height-band entrance. Landing always included even with an air foe.
		if landingOnly then
			sample(1)
		else
			for k = 0, 6 do sample(first + (1 - first) * k / 6) end
			sample((e.nowX - mx) / dx)
			local closestF = ((e.nowX - mx) * dx + (e.nowZ - mz) * dz) / (dx * dx + dz * dz)
			sample(closestF)
			-- Analytic closest point on the linear receive-height interval:
			-- catches a standing receiver between uniform sample positions.
			local lowF = math.max(first, 1 - maxH / cy)
			local highF = math.min(1, 1 - minH / cy)
			if lowF <= highF then sample(math.clamp(closestF, lowF, highF)) end
			sample(math.clamp(1 - maxH / cy, first, 1))
		end
		return stationary, runMargin
	end
	local n, bestI, bestScore = 0, nil, nil
	local courtDiagonal = math.sqrt(depth * depth + (2 * hw) ^ 2)
	-- Legal unblocked targets first. In the experimental model prefer a
	-- nominal stationary-clear path, then maximize the distance to the
	-- NEAREST currently visible opposing player. Run and safety break ties.
	local function better(i, j)
		if not j then return true end
		if not adaptive then return candS[i] > candS[j] end
		if candTier[i] ~= candTier[j] then return candTier[i] > candTier[j] end
		if trajectory and candTier[i] == 2 and candClear[i] ~= candClear[j] then
			-- Prefer a nominal path without standing-contact obstruction.
			return candClear[i] > candClear[j]
		end
		if candTier[i] == 2 and candGap[i] ~= candGap[j] then
			-- The current nearest-defender gap is primary within the clear tier.
			return candGap[i] > candGap[j]
		end
		if trajectory and candTier[i] == 2 and candRisk[i] ~= candRisk[j] then
			return candRisk[i] > candRisk[j]
		end
		return candS[i] > candS[j]
	end
	local function eligible(i)
		return not adaptive or candTier[i] > 0
	end
	local seenCandidate = adaptive and {} or nil
	local function evaluateSpot(x, z)
		if seenCandidate then
			local key = string.format("%.3f:%.3f", x, z)
			if seenCandidate[key] then return end
			seenCandidate[key] = true
		end
		local clears = serving or mx >= -0.5 or cy * x / (x - mx) >= netClear
		local depthPart = (x - minX) / math.max(ex - minX, 0.001)
		local flight = math.sqrt((x - mx) ^ 2 + (z - mz) ^ 2 + cy * cy) / speed
		local reach, gap, blocked, blockMargin = 99, 60, false, 99
		local adaptiveReach, adaptiveGap, uncovered = 99, 60, 1
		local pathRisk = 0
		local openCourt = not adaptive and cfg.openCourtAim == true
		local nearestNowSq = math.huge
		local stationaryPath, runPath = 99, 99
		local arc = trajectory and math.min(10, gravity * flight * flight / 8) or 0
		local blockThreat, pathThreat = 0, 0
		local occupied, occupationDistance = false, 99
		for i = 1, #foes do
			local e = foes[i]
			local d = math.sqrt((e.x - x) ^ 2 + (e.z - z) ^ 2)
			if d < gap then gap = d end
			local t = REACT + math.max(0, d - 4.5) / RUN
			if adaptive then
				-- Two conservative motion scenarios: a defender can stop/turn,
				-- or carry capped momentum through the initial reaction. Never
				-- credit the same interval twice or clamp a defender into court.
				local vx = e.aimVX
				if trajectory then
					-- A verified Azure bypass only suppresses the airborne
					-- net blocker interception; always score the landing.
					local landingOnly = azureOpenOnly and e.air and e.nowX < 8
					local st, run = trajectoryMargins(e, x, z, flight, arc, landingOnly)
					stationaryPath = math.min(stationaryPath, st)
					runPath = math.min(runPath, run)
				end
				nearestNowSq = math.min(nearestNowSq, (e.nowX - x)^2 + (e.nowZ - z)^2)
				local recovery, closest = arrival(e, x, z, flight)
				occupationDistance = math.min(occupationDistance, closest)
				if closest < 7 then occupied = true end
				adaptiveGap = math.min(adaptiveGap, closest)
				adaptiveReach = math.min(adaptiveReach, recovery)
				local margin = recovery - flight
				local escape = 0.5 + 0.5 * margin / (math.abs(margin) + 0.25)
				uncovered *= escape
				-- Estimate interception along the nominal path, independent of
				-- landing coverage. Sample the nearest point and the defender's
				-- current/short-momentum rows; do not assume every grounded
				-- receiver is a blocker. Serve uses the same receive model.
				local dx, dz = x - mx, z - mz
				local bypass = azureOpenOnly and e.air and e.nowX < 8
				if dx > 0.1 and not bypass then
					local function pathAt(f)
						if f <= 0.05 or f >= 0.95 then return end
						local height = cy * (1 - f)
						if height < math.max(0, e.y - 7) or height > e.y + (e.air and 10 or 8) then return end
						local at = f * flight
						local t = arrival(e, mx + dx * f, mz + dz * f, at)
						pathThreat = math.max(pathThreat, math.clamp((0.18 - (t - at)) / 0.5, 0, 1))
					end
					local f = (e.nowX - mx) / dx
					pathAt(f)
					pathAt((e.nowX + vx * math.min(REACT, math.max(0, f * flight)) - mx) / dx)
					pathAt(((e.nowX - mx) * dx + (e.nowZ - mz) * dz) / (dx * dx + dz * dz))
				end
			end
			if adaptive and not serving and not azureOpenOnly and (e.x > -1.5 and e.x < 8 or e.nowX > -1.5 and e.nowX < 8) then
				-- Estimate where a blocker will be when the shot crosses
				-- their row, using both their present position and velocity.
				local dx = x - mx
				if dx > 0.1 then
					-- A narrower lateral miss is relevant only at a reachable height.
					-- Check each crossing independently, then keep the tightest valid one.
					local minHeight = e.air and e.y - 8 or 0
					local maxHeight = e.y + (e.air and 9 or 15)
					local miss = math.huge
					local fNow = (e.nowX - mx) / dx
					if fNow > 0 and fNow < 1 then
						local height = cy * (1 - fNow)
						if height >= minHeight and height <= maxHeight then
							miss = math.abs(mz + (z - mz) * fNow - e.nowZ)
						end
					end
					local atX = math.clamp(e.nowX + e.vx * math.min(flight * 0.35, 0.5), 0, 8)
					local f = (atX - mx) / dx
					local crossT = math.clamp(f * flight, 0, 0.5)
					local projectedX = e.nowX + e.vx * crossT
					local fCross = (projectedX - mx) / dx
					if fCross > 0 and fCross < 1 then
						local height = cy * (1 - fCross)
						if height >= minHeight and height <= maxHeight then
							local projectedZ = e.nowZ + e.vz * crossT
							local projectedMiss = math.abs(mz + (z - mz) * fCross - projectedZ)
							miss = math.min(miss, projectedMiss)
						end
					end
					if miss < math.huge then
						local width = e.air and 6.5 or 4.5
						local clearance = miss - width
						blockMargin = math.min(blockMargin, clearance)
						if e.air and clearance <= 0 then blocked = true end
						-- A grounded player by the net could jump, but is not
						-- treated as an airborne blocker yet.
						local threat = math.clamp((width + 3 - miss) / 3, 0, 1)
						blockThreat = math.max(blockThreat, threat * (e.air and 1 or 0.45))
					end
				end
			elseif not adaptive and not azureOpenOnly and cfg.edgePriority and not serving and (e.x > -1.5 and e.x < 7 or e.nowX > -1.5 and e.nowX < 7) then
				-- Preserve existing blocker scoring outside Adaptive Defense Aim.
				local dx = x - mx
				if dx > 0.1 then
					local atX, atNowX = math.max(0, e.x), math.max(0, e.nowX)
					local f, fn = (atX - mx) / dx, (atNowX - mx) / dx
					local miss, ballHeight = 99, nil
					if f > 0 and f < 1 then
						miss, ballHeight = math.abs(mz + (z - mz) * f - e.z), cy * (1 - f)
					end
					if fn > 0 and fn < 1 then
						local nowMiss = math.abs(mz + (z - mz) * fn - e.nowZ)
						if nowMiss < miss then miss, ballHeight = nowMiss, cy * (1 - fn) end
					end
					local canReachHeight = ballHeight and
						ballHeight <= e.y + (e.air and 9 or 15) and
						ballHeight >= (e.air and e.y - 8 or 0)
					if canReachHeight then
						local width = e.air and 6.5 or 4.5
						local clearance = miss - width
						blockMargin = math.min(blockMargin, clearance)
						if clearance <= 0 then blocked = true end
					end
				end
			elseif not adaptive and not azureOpenOnly and e.air and e.x < 5 then
				-- Preserve original blocker behavior for legacy aim modes.
				local f = (e.x - mx) / (x - mx)
				if f > 0 and f < 1 then
					local miss = math.abs(mz + (z - mz) * f - e.z)
					if miss < 3.5 then blocked = true t = -1 end
					gap = math.min(gap, miss * 2)
				end
			end
			if t < reach then reach = t end
			if openCourt and not serving then
				-- Smart open-court: treat every defender as a possible path interceptor
				-- at the height the ball actually passes them, not only blockers at the net.
				local dx, dz = x - mx, z - mz
				if dx > 0.1 then
					local f = (e.nowX - mx) / dx
					local tCross = f * flight - REACT
					if f > 0.04 and f < 0.96 and tCross > -0.05 then
						local ballHeight = cy * (1 - f)
						local lowH = math.max(0, e.y - 7)
						local highH = e.y + (e.air and 10 or 8)
						if ballHeight >= lowH and ballHeight <= highH then
							local crossZ = mz + dz * f
							local travel = math.max(0, tCross) * RUN * 0.85
							local lateralGap = math.max(0, math.abs(crossZ - e.nowZ) - travel)
							if lateralGap < 5.5 then
								pathRisk = math.max(pathRisk, math.clamp((5.5 - lateralGap) / 5.5, 0, 1))
							end
						end
					end
				end
			end
		end
		local score
		if cfg.edgePriority or adaptive then
			-- Entire boundary: near net (safe minX), back line and both sidelines.
			-- First pick realistically defensible, legal perimeter points;
			-- if all perimeter targets are covered, prefer a safer interior point.
			local sideDist = math.max(0, sz - math.abs(z))
			local frontDist = math.max(0, x - minX)
			local backDist = math.max(0, ex - x)
			local boundaryDist = math.min(sideDist, frontDist, backDist)
			local edgeAffinity = math.clamp(1 - boundaryDist / 3, 0, 1)
			local sideAffinity = math.clamp(1 - sideDist / 3, 0, 1)
			local endAffinity = math.max(math.clamp(1 - frontDist / 3, 0, 1), math.clamp(1 - backDist / 3, 0, 1))
			local cornerAffinity = sideAffinity * endAffinity
			if adaptive then
				-- Secondary safety score; it may break an exact distance tie
				-- but cannot outweigh the maximin distance of a legal opening.
				local margin = adaptiveReach - flight
				-- Accuracy first: any legal region can win. Do not give
				-- near-net, deep, sideline or corner shots a bonus.
				local openScore = uncovered * (1 - blockThreat * 0.85) * (1 - pathThreat * 0.80)
				local courtMargin = math.min(x, depth - x, hw - math.abs(z))
				local netMargin = not serving and mx < -0.5 and cy * x / (x - mx) - netClear or 10
				local lineRisk = math.max(0, 2 - courtMargin) * 10
				local netRisk = math.max(0, 1.5 - netMargin) * 18
				local signed = margin / (math.abs(margin) + 0.4)
				score = openScore * 700 + signed * 160 + math.min(adaptiveGap, 32) * 0.75
					- blockThreat * 100 - pathThreat * 180 - flight * 4 - lineRisk - netRisk
				if #foes == 0 then
					-- No identified opponents: favor generous legal margins.
					score = math.min(courtMargin, 8) * 10
						+ math.clamp(netMargin, 0, 5) * 5 - flight * 12
				end
				-- Occupation is a penalty, not a reset that erases other risks.
				if occupied then score -= math.max(0, 7 - occupationDistance) * 12 end
			else
				local defenseMargin = reach - flight
				if openCourt then
					-- Smart open-court aims by real defensive margin first and only uses
					-- edges/corners as a tie-breaker, so an open corner with almost no
					-- margin never beats a much safer interior lane when nobody blocks.
					local open = not blocked and gap >= 5.5 and defenseMargin >= 0.05
					local tier = open and 2 or (not blocked and 1 or 0)
					local boundaryBonus = edgeAffinity * 2.5 + cornerAffinity * 1.2
					local courtMargin = math.min(x, depth - x, hw - math.abs(z))
					local netMargin = not serving and mx < -0.5 and cy * x / (x - mx) - netClear or 10
					local lineRisk = math.max(0, 1.5 - courtMargin) * 4
					local netRisk = math.max(0, 1.0 - netMargin) * 6
					local spread = math.min(gap, 18) * 3 + math.min(reach, 2.5) * 45
					score = tier * 1000 + math.clamp(defenseMargin, -0.5, 1.5) * 180
						+ spread + boundaryBonus - flight * 4 - lineRisk - netRisk - pathRisk * 320
					if #foes == 0 then
						-- No visible defender: favour generous legal margins and corners.
						score = tier * 1000 + math.min(courtMargin, 8) * 12
							+ math.clamp(netMargin, 0, 5) * 6 + boundaryBonus - flight * 10
					end
				else
					-- Legacy behavior remains byte-for-byte equivalent when OFF.
					local open = not blocked and gap >= 5.5 and defenseMargin >= 0.05
					local tier = open and (boundaryDist <= 2.5 and 3 or 2) or (not blocked and 1 or 0)
					score = tier * 1000 + math.clamp(defenseMargin, -0.5, 0.6) * 12
					score += math.min(gap, 18) * 0.15 + edgeAffinity * 5 + cornerAffinity * 1.5 - flight * 1.5
				end
			end
			-- Keep existing blocker rejection as the first priority.
			if blocked then score = (adaptive and -2000 or -500) + math.clamp(blockMargin, -10, 0) * 30 - flight end
			if not clears then score = -1e8 end
		elseif classic then
			score = math.min(gap, 16) + gap * 0.1 + 1.5 * (math.abs(z) / sz) ^ 4
			if high then
				score += 4 * (1 - depthPart)
			else
				score += 1.5 * (x / ex) ^ 4
			end
		else
			score = math.min(reach - flight, SAFE) * 4 - flight
			if high then score += 1.2 * (1 - depthPart) end
		end
		if not clears then score -= 100 end
		n += 1
		candX[n], candZ[n], candS[n] = x, z, score
		if adaptive then
			candTier[n] = not clears and 0 or blocked and 1 or 2
			candGap[n] = #foes > 0 and nearestNowSq or 0
			if trajectory then
				local courtMargin = math.min(x, depth - x, hw - math.abs(z))
				local netMargin = not serving and mx < -0.5 and cy * x / (x - mx) - netClear or 10
				local safety = 1.7 * math.max(0, 2.5 - courtMargin) + 1.5 * math.max(0, 1.5 - netMargin)
				candClear[n] = stationaryPath > 0 and 1 or 0
				candRisk[n] = runPath - safety - 2 * blockThreat
			end
		end
		if eligible(n) and better(n, bestI) then bestI, bestScore = n, score end
	end
	local x = minX
	while x <= ex + 0.001 do
		local z = -sz
		while z <= sz + 0.001 do
			evaluateSpot(x, z)
			if z >= sz then break end
			z = math.min(z + step, sz)
		end
		if x >= ex then break end
		x = math.min(x + step, ex)
	end
	if adaptive and #foes > 0 and #foes <= 12 then
		-- Include exact vertices of the clipped nearest-defender Voronoi
		-- diagram. Grid/refinement still covers nonlinear blocker rules.
		-- This also exposes interior gaps that are between several players.
		local front = minX
		if not serving and mx < -0.5 then
			front = cy > netClear and math.max(front, -mx * netClear / (cy - netClear)) or math.huge
		end
		local function vertex(px, pz)
			if px >= front - 1e-7 and px <= ex + 1e-7 and pz >= -sz - 1e-7 and pz <= sz + 1e-7 then
				evaluateSpot(math.clamp(px, front, ex), math.clamp(pz, -sz, sz))
			end
		end
		if front <= ex then
			vertex(front, -sz) vertex(front, sz) vertex(ex, -sz) vertex(ex, sz)
			for i = 1, #foes - 1 do
				local a = foes[i]
				for j = i + 1, #foes do
					local b = foes[j]
					local u, v = 2 * (b.nowX - a.nowX), 2 * (b.nowZ - a.nowZ)
					local w = b.nowX^2 + b.nowZ^2 - a.nowX^2 - a.nowZ^2
					if math.abs(v) > 1e-8 then
						vertex(front, (w - u * front) / v)
						vertex(ex, (w - u * ex) / v)
					end
					if math.abs(u) > 1e-8 then
						vertex((w + v * sz) / u, -sz)
						vertex((w - v * sz) / u, sz)
					end
					for k = j + 1, #foes do
						local c = foes[k]
						local p, q = 2 * (c.nowX - a.nowX), 2 * (c.nowZ - a.nowZ)
						local r = c.nowX^2 + c.nowZ^2 - a.nowX^2 - a.nowZ^2
						local det = u * q - v * p
						if math.abs(det) > 1e-8 then vertex((w * q - v * r) / det, (u * r - w * p) / det) end
					end
				end
			end
		end
	end
	if adaptive and bestI then
		-- Refine several distinct openings, not just a single corner from
		-- the coarse grid. A small interior opening can beat every edge.
		local gridCount = n
		local seeds = {}
		for _ = 1, 4 do
			local seed = nil
			for i = 1, gridCount do
				if eligible(i) and better(i, seed) then
					local distinct = true
					for _, k in ipairs(seeds) do
						if (candX[i] - candX[k]) ^ 2 + (candZ[i] - candZ[k]) ^ 2 < 16 then
							distinct = false break
						end
					end
					if distinct then seed = i end
				end
			end
			if not seed then break end
			table.insert(seeds, seed)
		end
		for _, i in ipairs(seeds) do
			local sx, zz = candX[i], candZ[i]
			for dx = -1.5, 1.5, 0.5 do
				for dz = -1.5, 1.5, 0.5 do
					local tx, tz = sx + dx, zz + dz
					if tx >= minX and tx <= ex and tz >= -sz and tz <= sz then
						evaluateSpot(tx, tz)
					end
				end
			end
		end
	end
	-- Validate whichever candidate will actually be selected, including
	-- the previous target reused by hysteresis. Approximate physics is only
	-- applied when the projection is close enough to the requested aim.
	local checked = {}
	local function validProjection(i)
		if not adaptive or serving then return true end
		if checked[i] ~= nil then return checked[i] end
		local tx, tz = candX[i], candZ[i]
		local gravity = tonumber(Config.WorldGravity)
		local target = Vector3.new(o.X + tx * side, o.Y, o.Z + tz)
		local ok, pitch = pcall(Config.ComputeAimPitchRad, root.Position, target)
		local dx, dz = tx - mx, tz - mz
		local horizontal = math.sqrt(dx * dx + dz * dz)
		local safe = true
		if gravity and gravity > 0 and speed > 0 and ok and type(pitch) == "number" and horizontal > 0.1 then
			local vy = speed * math.sin(pitch)
			local discriminant = vy * vy + 2 * gravity * math.max(cy, 0)
			local t = (vy + math.sqrt(math.max(discriminant, 0))) / gravity
			if t > 0 and t < 3 then
				local travel = speed * math.cos(pitch) * t
				local lx, lz = mx + dx / horizontal * travel, mz + dz / horizontal * travel
				local drift = math.sqrt((lx - tx) ^ 2 + (lz - tz) ^ 2)
				if drift <= 10 then
					if lx < INSET or lx > ex or math.abs(lz) > sz then safe = false end
					-- Reject an otherwise open request only if a credible drift
					-- puts it within actual contact reach of a defender. Do not
					-- reject every merely covered target in a contested court.
					if safe and drift > 1.5 then
						for _, e in ipairs(foes) do
							local _, projectedGap = arrival(e, lx, lz, t)
							local _, requestedGap = arrival(e, tx, tz, t)
							if projectedGap <= 4.5 and requestedGap > 5.5 then
								safe = false break
							end
						end
					end
				end
			end
		end
		checked[i] = safe
		return safe
	end
	if adaptive then
		-- Never let a rejected candidate return to the shortlist or win a
		-- close tie. Stop overriding manual aim if no credible target remains.
		for _ = 1, 32 do
			if not bestI or bestScore <= -1e7 or validProjection(bestI) then break end
			candS[bestI], candTier[bestI] = -math.huge, 0
			bestI, bestScore = nil, nil
			for i = 1, n do
				if eligible(i) and better(i, bestI) then bestI, bestScore = i, candS[i] end
			end
		end
		if bestI and not validProjection(bestI) then
			-- Dense refinement may exhaust the first budget. Keep global
			-- maximin order for the remaining candidates, never jump to a
			-- lower-ranked region ahead of a higher-ranked credible point.
			local remaining = {}
			for i = 1, n do
				if eligible(i) and i ~= bestI then table.insert(remaining, i) end
			end
			table.sort(remaining, better)
			bestI, bestScore = nil, nil
			for j = 1, math.min(#remaining, 64) do
				local i = remaining[j]
				if validProjection(i) then bestI, bestScore = i, candS[i] break end
			end
		end
	end
	if not bestI or ((cfg.edgePriority or adaptive) and bestScore <= -1e7) then S.spot, S.pitch, S.curveFrom, S.lastSpot = nil, nil, nil, "-" return end
	local floor = bestScore - (adaptive and 0 or cfg.edgePriority and 0.25 or classic and 2.5 or 0.25)
	local jump = S.jumpId or 0
	if adaptive then
		-- No stale-target score tolerance; recompute the maximum gap on
		-- every scan and at the hit. Visual smoothing remains separate.
		S.pickSpot = Vector2.new(candX[bestI], candZ[bestI])
		S.pickJump = jump
	elseif S.pickJump ~= jump or not S.pickSpot then
		local pool, fresh = {}, {}
		for i = 1, n do
			if candS[i] >= floor then
				table.insert(pool, i)
				if not S.lastPick or (candX[i] - S.lastPick.X) ^ 2 + (candZ[i] - S.lastPick.Y) ^ 2 > 64 then table.insert(fresh, i) end
			end
		end
		local i
		if cfg.edgePriority then
			-- Best unblocked lane is deterministic, not randomly selected.
			i = bestI
		else
			local from = #fresh > 0 and fresh or pool
			i = from[math.random(1, #from)]
		end
		S.pickSpot = Vector2.new(candX[i], candZ[i])
		S.pickJump = jump
	end
	local px, pz, near, nd = S.pickSpot.X, S.pickSpot.Y, bestI, math.huge
	if not adaptive then
		for i = 1, n do
			if candS[i] >= floor then
				local d = (candX[i] - px) ^ 2 + (candZ[i] - pz) ^ 2
				if d < nd then near, nd = i, d end
			end
		end
	end
	local bx, bz = candX[near], candZ[near]
	S.pickSpot = Vector2.new(bx, bz)
	local out = bz >= 0 and 1 or -1
	S.spot = Vector3.new(o.X + bx * side, o.Y, o.Z + bz)
	S.pitch = Config.ComputeAimPitchRad(root.Position, S.spot)
	S.curveFrom = bx >= 12 and Vector3.new(o.X + (bx - 12) * side, o.Y, o.Z + bz + out * 10) or nil
	local sideEdge = sz - math.abs(bz) <= 2.5
	local frontEdge = bx - minX <= 2.5
	local backEdge = ex - bx <= 2.5
	local zone = sideEdge and (frontEdge and "front corner" or backEdge and "back corner" or "sideline")
		or (frontEdge and "near net" or backEdge and "back line" or "open interior")
	S.lastSpot = string.format("depth %.1f, side %.1f, contact %.2fm, zone %s", bx, bz, meters, zone)
	if adaptive and #foes > 0 and courtDiagonal > 0 then
		S.lastSpot ..= string.format(" | nearest defender %.1f%% of court diagonal", math.sqrt(candGap[near]) / courtDiagonal * 100)
		if trajectory then S.lastSpot ..= string.format(" | stationary path %s | run/safety %.1f (estimated)", candClear[near] == 1 and "clear" or "covered", candRisk[near]) end
	end
end

local function faceDir()
	local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	local spot = S.spot
	if not root or not spot then return end
	local d = Vector3.new(spot.X - root.Position.X, 0, spot.Z - root.Position.Z)
	return d.Magnitude > 0.1 and d.Unit or nil, root
end

-- Track a smoothed target independently from HumanoidRootPart.CFrame.
-- Native InputCtl can update the root after Heartbeat, so writing CFrame here
-- fights the game's orientation controller and appears like an instant snap.
local function smoothFacing(root, desired, dt)
	local from = S.visualDir
	if not from or from.Magnitude < 0.01 then
		local look = root.CFrame.LookVector
		from = Vector3.new(look.X, 0, look.Z)
	end
	if from.Magnitude < 0.01 then return desired end
	local start = math.atan2(from.Z, from.X)
	local finish = math.atan2(desired.Z, desired.X)
	local delta = math.atan2(math.sin(finish - start), math.cos(finish - start))
	local maxStep = math.rad(math.clamp(tonumber(cfg.smoothTurnSpeed) or 300, 90, 720))
		* math.clamp(dt or 1 / 60, 1 / 240, 0.05)
	if math.abs(delta) <= maxStep then return desired end
	local yaw = start + math.clamp(delta, -maxStep, maxStep)
	return Vector3.new(math.cos(yaw), 0, math.sin(yaw))
end

local function snapSpikeFacing()
	if not cfg.smoothAimTurn or not cfg.silentAim or not alive() then return end
	local dir, root = faceDir()
	if not dir or not root then return end
	S.snapDir, S.snapUntil = dir, os.clock() + 0.12
	S.dir, S.visualDir = dir, dir
	root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
	IC._airFacingXZ = dir
	if S.pitch then IC._airPitchRad = S.pitch end
end

local canAim = hookmetamethod ~= nil and getnamecallmethod ~= nil

local function attacking()
	if IC.GetMode() ~= "ground" then return true end
	local M, bi = IC.Match, IC.BallInfo()
	return M and type(bi) == "table" and bi.live and bi.team == M.myTeam and bi.toPlay == M.myTeam and (bi.touches or 0) >= 1 and (bi.touches or 0) < 3 and bi.lastHitter ~= LP.Character
end

conn(RunService.Heartbeat:Connect(function(dt)
	if not cfg.silentAim or not canAim then S.attacking = false return end
	local now = os.clock()
	local grounded = not IC.GetMode or IC.GetMode() == "ground"
	local okA, att = pcall(attacking)
	att = okA and att and true or false
	if att and not S.attacking then
		S.lastPick = S.pickSpot
		S.jumpId = (S.jumpId or 0) + 1
		S.scanT = 0
	end
	if not grounded and S.wasGrounded then S.scanT = 0 end
	S.attacking = att
	S.wasGrounded = grounded
	local serving = IC.Serving == true
	if serving and not S.wasServing then
		S.lastPick = S.pickSpot
		S.jumpId = (S.jumpId or 0) + 1
		S.scanT = 0
	end
	S.wasServing = serving
	local rate = math.max(grounded and (cfg.adaptiveDefenseAim and 0.1 or 0.25) or 0.05, S.scanCost * 20)
	if (S.attacking or serving) and now - (S.scanT or 0) >= rate then
		S.scanT = now
		local ok = pcall(computeSpot)
		if not ok then S.spot, S.dir, S.pitch, S.curveFrom, S.lastSpot = nil, nil, nil, nil, "-" end
		S.scanCost = S.scanCost * 0.5 + (os.clock() - now) * 0.5
	end
	local dir, root = faceDir()
	S.dir = dir
	if IC.GetMode and IC.GetMode() ~= "ground" and not (IC.Serving and not IC.Tossed) then
		if dir then
			local facing = dir
			if cfg.smoothAimTurn then
				if S.snapDir and now < (S.snapUntil or 0) then
					facing = S.snapDir
				else
					facing = smoothFacing(root, dir, dt)
				end
				-- Let InputCtl apply the gradual facing using its own rotation
				-- and animation code; do not teleport the root on every frame.
			else
				root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
			end
			S.visualDir = facing
			IC._airFacingXZ = facing
			if S.pitch then IC._airPitchRad = S.pitch end
		end
	else
		S.visualDir = nil
	end
end))

local swung, peak, azHold = false, 0, nil
-- Special actions belong to one actual non-serving jump, whether manual or automatic.
local jumpActionMode, specialJump = nil, nil
local specialGroundChar, specialGroundMatch = nil, nil
local fakeTapPending = false
-- Opt-in diagnostic: fixed window, bounded memory, no remote upload or player names.
local function spikeTraceActive()
    return S.spikeTraceUntil and os.clock() < S.spikeTraceUntil
end
local function spikeTrace(stage, detail, force)
    if not spikeTraceActive() then return end
    local now = os.clock()
    local seen = S.spikeTraceSeen
    local prev = seen[stage]
    if not force and prev and now - prev < 0.4 then return end
    seen[stage] = now
    local log = S.spikeTraceLog
    log[#log+1] = string.format("%.3fs %s %s", now - S.spikeTraceStart, stage, detail or "")
    if #log > 100 then table.remove(log, 1) end
end
local function spikeTraceResult(stage, ok, result)
    if not spikeTraceActive() then return end
    local status = not ok and "error" or result == nil and "nil" or result == false and "false" or result == true and "true" or "returned"
    spikeTrace(stage, status, true)
end
local function spikeGate(reason, mode, bi, M, q, qn, best, leaving)
    if not spikeTraceActive() then return end
    local function role(v)
        if v == nil then return "-" end
        return M and v == M.myTeam and "own" or "other"
    end
    local m = (mode == "air" or mode == "ground" or mode == "serveAir" or mode == "serveToss") and mode or "other"
    local detail = string.format("mode=%s swing=%s enabled=%s fake=%s auto=%s total=%d",
        m, tostring(swung), tostring(not not IC.Enabled), tostring(fakeTapPending),
        tostring(not not cfg.autoSpike), S.autoSwings)
    if type(bi) == "table" then
        local hitter = bi.lastHitter == nil and "-" or bi.lastHitter == LP.Character and "self" or "other"
        detail = detail .. string.format(" live=%s to=%s team=%s touches=%s hitter=%s traj=%s",
            tostring(not not bi.live), role(bi.toPlay), role(bi.team), tostring(tonumber(bi.touches) or "-"),
            hitter, tostring(bi.traj ~= nil))
    end
    if q ~= nil then
        detail = detail .. string.format(" q=%.2f qn=%.2f best=%s leaving=%s", q, qn, tostring(best), tostring(leaving))
    end
    spikeTrace("gate:" .. reason, detail)
end
local function tracedSpikeInput(stage, f)
    if not spikeTraceActive() then return f() end
    local ok, result = pcall(f)
    spikeTraceResult(stage, ok, result)
    if not ok then error(result, 0) end
    return result
end
local function swing()
	if swung then return end
	swung = true
	S.autoSwings += 1
	spikeTrace("normal:selected", "", true)
	task.spawn(function()
		-- One confirmation retry if the controller rejected the first press;
		-- nil/true counts as accepted, so a normal swing never double-fires.
		for attempt = 1, 2 do
			local ok, pressed = pcall(tracedSpikeInput, "normal:down", IC.PrimaryDown)
			if ok and pressed ~= false then
				task.wait()
				pcall(tracedSpikeInput, "normal:up", IC.PrimaryUp)
				if attempt > 1 then S.swingRetries = (S.swingRetries or 0) + 1 end
				return
			end
			spikeTrace("normal:retry", "attempt=" .. attempt .. " result=" .. tostring(ok and pressed or pressed), true)
			if attempt < 2 then
				task.wait()
				if not alive() then return end
				local biOK, bi = pcall(IC.BallInfo)
				if biOK and type(bi) == "table" and bi.lastHitter == LP.Character then return end
			end
		end
	end)
end

local function reachBounds(char, root, M)
	local mods = Config.ComputeTraitModifiers(char) or {}
	local reach, low, high = Config.GetSpikeReachBounds(mods, M.mode, false, false, root.Position.Y - M.origin.Y, IC.DeviceMode == "touch", IC.DeviceMode == "gamepad", 0, 0)
	return mods, reach, low, high
end

local reaching = false
local function sniping() return cfg.snipeTech and S.hasSnipe == true end
local function useReach() return cfg.longReach or sniping() end
local function reachSwing(root, traj, M, mods, reach, low, high, press)
	reaching = true
	swung = true
	S.reachHits += 1
	local side = M.myTeam == 1 and 1 or -1
	local dir = S.dir or Vector3.new(side, 0, 0)
	local back = root.CFrame
	local function place()
		local bp = BallMath.PosAt(traj, workspace:GetServerTimeNow())
		local pos = Vector3.new(bp.X - side * 1.5, root.Position.Y, bp.Z)
		root.CFrame = CFrame.lookAt(pos, pos + dir)
	end
	task.spawn(function()
		for _ = 1, 5 do place() RunService.Heartbeat:Wait() end
		pcall(press)
		for _ = 1, 4 do place() RunService.Heartbeat:Wait() end
		root.CFrame = back
		reaching = false
	end)
end

local function longReachReady(traj, root, M, reach, low, high)
	local now = workspace:GetServerTimeNow()
	local function inNormal(t)
		local r = BallMath.PosAt(traj, t) - root.Position
		return Vector3.new(r.X, 0, r.Z).Magnitude <= reach + 0.35 and r.Y >= low and r.Y <= high
	end
	for i = 0, 18 do
		if inNormal(now + i / 30) then return false end
	end
	local bp = BallMath.PosAt(traj, now)
	local dy = bp.Y - root.Position.Y
	return Vector3.new(bp.X - root.Position.X, 0, bp.Z - root.Position.Z).Magnitude <= (sniping() and 30 or cfg.reachRange) and dy >= low and dy <= high, dy
end

local origDown, origUp = IC.PrimaryDown, IC.PrimaryUp
local heldUp = false
IC.PrimaryDown = function(...)
	local args = table.pack(...)
	if alive() and useReach() and not cfg.autoSpike and not reaching and IC.GetMode and IC.GetMode() == "air" then
		local ok, bi = pcall(IC.BallInfo)
		local M = IC.Match
		local char = LP.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if ok and type(bi) == "table" and bi.traj and bi.live and M and M.origin and root and bi.toPlay == M.myTeam then
			local mods, reach, low, high = reachBounds(char, root, M)
			if longReachReady(bi.traj, root, M, reach, low, high) then
				heldUp = false
				reachSwing(root, bi.traj, M, mods, reach, low, high, function()
					origDown(table.unpack(args, 1, args.n))
					task.wait()
					if heldUp then heldUp = false origUp() end
				end)
				return
			end
		end
	end
	return origDown(...)
end
IC.PrimaryUp = function(...)
	if reaching then heldUp = true return end
	return origUp(...)
end

-- Activate an Azure Spike when the actual jump command runs, regardless
-- of whether it came from Auto Approach or the player's jump key.
-- Thunder timing also supports Jump Control, which can omit the twoTap cue.
S.thunderTaps = 0
local function tossedServeMode(mode)
    return IC.Serving and (mode == "serveAir" or (mode == "serveToss" and IC.Tossed))
end
local function thunderTrace(stage, reason, char, force)
    if not spikeTraceActive() then return end
    local modeOK, mode = pcall(function() return IC.GetMode and IC.GetMode() end)
    if not modeOK then mode = nil end
    local modeLabel = (mode == "air" or mode == "ground" or mode == "serveAir" or mode == "serveToss") and mode or "other"
    local floorOK, material = pcall(function()
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        return hum and hum.FloorMaterial
    end)
    local floor = (not floorOK or material == nil) and "missing" or material == Enum.Material.Air and "air" or "ground"
    spikeTrace("thunder:" .. stage, string.format("%s mode=%s floor=%s serve=%s tossed=%s enabled=%s total=%d",
        reason, modeLabel, floor, tostring(not not IC.Serving), tostring(not not IC.Tossed),
        tostring(not not IC.Enabled), S.thunderTaps), force)
end
local function queueThunderTap(char, serveFirstIntent, source)
    thunderTrace("intent", source or "cue", char, true)
    if not alive() or not cfg.autoThunderTap or not IC.Enabled
        or not char or char ~= LP.Character or S.thunderDispatching then
        thunderTrace("skip", "inactive-or-duplicate", char, true)
        return
    end
    local serving = not not IC.Serving
    local serveMatch = IC.Match
    if serving then
        local mode = IC.GetMode and IC.GetMode()
        if not serveMatch or not tossedServeMode(mode) then
            thunderTrace("skip", "serve-mode-or-match", char, true) return
        end
        if not serveFirstIntent then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if mode ~= "serveAir" or not hum or hum.FloorMaterial ~= Enum.Material.Air then
                thunderTrace("skip", "serve-no-first-jump", char, true) return
            end
        end
    end
    local ok, mods = pcall(Config.ComputeTraitModifiers, char)
    if not ok or type(mods) ~= "table" or not mods.hasThunder then
        thunderTrace("skip", "no-thunder-trait", char, true) return
    end
    local now = os.clock()
    if now < (S.thunderNextEligible or 0) then
        thunderTrace("skip", "cooldown", char, true) return
    end
    S.thunderNextEligible = now + 1.1
    S.tapSeq = (S.tapSeq or 0) + 1
    local seq = S.tapSeq
    local delay = math.clamp(tonumber(cfg.thunderTapT) or 0.43, 0.12, 0.95)
    -- Jump Control needs the first button press released before the
    -- next JumpDown. The second press waits if the chosen hold is longer.
    if mods.hasJumpControl and S.thunderAutoFirstReleaseAt then
        delay = math.max(delay, S.thunderAutoFirstReleaseAt - now + 0.06)
    end
    thunderTrace("scheduled", string.format("delay=%.3f", delay), char, true)
    task.delay(delay, function()
        if not alive() or not cfg.autoThunderTap or S.tapSeq ~= seq
            or LP.Character ~= char or not IC.Enabled or (not not IC.Serving) ~= serving then
            thunderTrace("cancel", "state-or-serve-changed", char, true) return
        end
        if serving then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if IC.Match ~= serveMatch or not IC.GetMode or IC.GetMode() ~= "serveAir"
                or not hum or hum.FloorMaterial ~= Enum.Material.Air then
                thunderTrace("cancel", "not-same-airborne-serve", char, true) return
            end
        end
        thunderTrace("dispatch", "second-down", char, true)
        S.thunderDispatching = true
        local tapped, err = pcall(IC.JumpDown)
        spikeTraceResult("thunder:down", tapped, err)
        if tapped then
            task.wait()
            local released, result = pcall(IC.JumpUp)
            spikeTraceResult("thunder:up", released, result)
            S.thunderTaps += 1
        else
            warn("[Eze Hub] Thunder second tap: " .. tostring(err))
        end
        S.thunderDispatching = false
    end)
end

local origJumpDown, origJumpUp = IC.JumpDown, IC.JumpUp

local function specialHumanoid(char)
    return char and char:FindFirstChildOfClass("Humanoid")
end
local function specialGrounded(char)
    local hum = specialHumanoid(char)
    local mode = IC.GetMode and IC.GetMode()
    return (not IC.Serving and mode == "ground" or tossedServeMode(mode) and mode == "serveToss")
        and hum and hum.FloorMaterial ~= Enum.Material.Air
end
-- Optional grounded serve-only pulse. One window per serve; no deferred tasks.
do
    local pulse
    function S.releaseServeM1Pulse()
        if not pulse or not pulse.held then return end
        pulse.held = false
        local ok, result = pcall(origUp)
        spikeTraceResult("serve-pulse:up", ok, result)
    end
    function S.stopServeM1Pulse()
        S.releaseServeM1Pulse()
        if pulse then pulse.done = true end
    end
    function S.stepServeM1Pulse(mode, char, specialHandled)
        local M = IC.Match
        if not alive() or not IC.Serving or not M or not char or char ~= LP.Character then
            S.stopServeM1Pulse()
            pulse = nil
            return
        end
        if pulse and (pulse.char ~= char or pulse.match ~= M) then
            S.stopServeM1Pulse()
            pulse = nil
        end
        if not cfg.serveM1Pulse or not IC.Enabled then
            S.stopServeM1Pulse()
            return
        end
        if pulse and pulse.done then return end
        local hum = specialHumanoid(char)
        local material = hum and hum.FloorMaterial
        local grounded = material ~= nil and material ~= Enum.Material.Air
            and (mode == "ground" or mode == "serveToss")
        if not grounded then
            if pulse then
                S.stopServeM1Pulse()
            elseif material == Enum.Material.Air or mode == "air" or mode == "serveAir" then
                -- Never start a fresh auto window after landing in the same serve.
                pulse = {char = char, match = M, done = true}
            end
            return
        end
        local now = os.clock()
        if pulse and (now >= pulse.deadline or pulse.count >= 10) then
            S.stopServeM1Pulse()
            return
        end
        -- Wait for input ownership before starting; abort an active window on manual input.
        local inputOK, manual = pcall(function()
            return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
                or UIS:GetFocusedTextBox() ~= nil
        end)
        if not inputOK or manual or reaching or azHold or specialHandled or fakeTapPending then
            if pulse then S.stopServeM1Pulse() end
            return
        end
        if not pulse then
            pulse = {char = char, match = M, deadline = now + 1, nextDown = now, count = 0}
        end
        if now < pulse.nextDown then return end
        pulse.nextDown = now + 0.10
        pulse.count = pulse.count + 1
        pulse.held = true
        local ok, result = pcall(origDown)
        spikeTraceResult("serve-pulse:down", ok, result)
        if not ok then S.stopServeM1Pulse() end
    end
end

-- Complete exactly one fake-shot pulse; no spawned release can survive a reset.
local function releaseFakeTap()
    if not fakeTapPending then return end
    fakeTapPending = false
    local ok, result = pcall(origUp)
    spikeTraceResult("fake:up", ok, result)
end
local function clearSpecialJump()
    releaseFakeTap()
    specialJump = nil
    if jumpActionMode == "Azure Spike" and azHold then
        azHold = nil
        pcall(origUp)
    end
    jumpActionMode = nil
end
local function armSpecialJump(char, confirmedGround, wasGrounded)
    if not alive() or not IC.Enabled or not IC.Match
        or not char or char ~= LP.Character or reaching or S.thunderDispatching then return end
    local mode = IC.GetMode and IC.GetMode()
    local serving = not not IC.Serving
    if serving then
        if cfg.approachSpikeMode ~= "Fake Spike" or not tossedServeMode(mode) then return end
    elseif mode ~= "ground" and mode ~= "air" then return end
    local sampledGround = specialGroundChar == char and specialGroundMatch == IC.Match
    if not (confirmedGround or wasGrounded or sampledGround) then return end
    if specialJump then
        if specialJump.char ~= char or specialJump.match ~= IC.Match or specialJump.serving ~= serving
            or confirmedGround and specialJump.seenAir then
            clearSpecialJump()
        else
            return
        end
    end
    local action = cfg.approachSpikeMode
    if action ~= "Fake Spike" and action ~= "Azure Spike" then return end
    if action == "Azure Spike" then
        local ok, mods = pcall(Config.ComputeTraitModifiers, char)
        if not ok or type(mods) ~= "table" or not mods.hasAngelicGrace then return end
    end
    swung, peak = false, 0
    specialJump = { char = char, match = IC.Match, action = action, serving = serving,
        deadline = os.clock() + 2, seenAir = false }
end
-- Run before normal auto spike/reach logic. A controller may report "air"
-- before the character leaves the floor; defer its M1 until both agree.
local function stepSpecialJump(mode, char)
    releaseFakeTap()
    local hum = specialHumanoid(char)
    local serving = not not IC.Serving
    local groundMode = not serving and mode == "ground" or tossedServeMode(mode) and mode == "serveToss"
    local airMode = not serving and mode == "air" or tossedServeMode(mode) and mode == "serveAir"
    local grounded = groundMode and hum and hum.FloorMaterial ~= Enum.Material.Air
    local airborne = airMode and hum and hum.FloorMaterial == Enum.Material.Air
    specialGroundChar, specialGroundMatch = grounded and char or nil, grounded and IC.Match or nil
    local jump = specialJump
    if not jump then return false end
    if not alive() or not IC.Enabled or not IC.Match
        or jump.char ~= char or jump.match ~= IC.Match or jump.serving ~= serving or not hum
        or not (groundMode or airMode) then
        clearSpecialJump()
        return false
    end
    if jump.seenAir then
        if grounded then clearSpecialJump() end
        -- Do not reset the special action on a transient mode mismatch in flight.
        return groundMode and not grounded
    end
    if not airborne then
        if grounded and os.clock() > jump.deadline then clearSpecialJump() end
        return airMode
    end
    jump.seenAir = true
    if cfg.approachSpikeMode ~= jump.action or os.clock() > jump.deadline
        or reaching or azHold then return false end
    if jump.action == "Fake Spike" then
        -- The fake is latched by specialJump.seenAir; reserve swung for real spike contact.
        jumpActionMode = "Fake Spike"
        fakeTapPending = true
        spikeTrace("fake:selected", "", true)
        local pressed, err = pcall(origDown)
        spikeTraceResult("fake:down", pressed, err)
        if not pressed then
            releaseFakeTap()
            warn("[Eze Hub] Fake Spike tap failed: " .. tostring(err))
        end
        return true
    end
    local ok, mods = pcall(Config.ComputeTraitModifiers, char)
    if not ok or type(mods) ~= "table" or not mods.hasAngelicGrace then return false end
    local pressed, err = pcall(origDown)
    if pressed then
        azHold = os.clock()
        jumpActionMode = "Azure Spike"
    else
        warn("[Eze Hub] Azure Spike jump charge failed: " .. tostring(err))
    end
    return true
end

IC.JumpDown = function(...)
    local char = LP.Character
    local servingFirstJump = specialGrounded(char) and IC.Serving and IC.Tossed
    if not S.thunderDispatching then thunderTrace("first-down", servingFirstJump and "serve-intent" or "public", char, true) end
    if specialGrounded(char) then pcall(armSpecialJump, char, true, true) end
    local results = table.pack(origJumpDown(...))
    -- Without a twoTap animation, Jump Control uses the first jump input.
    if cfg.autoThunderTap and not S.thunderDispatching then
        local char = LP.Character
        if char then
            local ok, mods = pcall(Config.ComputeTraitModifiers, char)
            if ok and type(mods) == "table" and mods.hasThunder and (mods.hasJumpControl or servingFirstJump) then
                queueThunderTap(char, servingFirstJump, "public")
            end
        end
    end
    return table.unpack(results, 1, results.n)
end
IC.JumpUp = function(...)
    if not S.thunderDispatching then thunderTrace("first-up", "public", LP.Character, true) end
    return origJumpUp(...)
end

-- Fallback for games which dispatch the jump through an internal InputCtl
-- function rather than through the public IC.JumpDown member.
local function watchSpecialManualJump(char)
    local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 5)
    if not hum or not alive() then return end
    conn(hum.StateChanged:Connect(function(oldState, state)
        if state == Enum.HumanoidStateType.Jumping then
            local fromGround = oldState == Enum.HumanoidStateType.Running
                or oldState == Enum.HumanoidStateType.RunningNoPhysics
                or oldState == Enum.HumanoidStateType.Landed
            local sampledGround = specialGroundChar == char and specialGroundMatch == IC.Match
            thunderTrace("native-jump", (fromGround or sampledGround) and "ground-observed" or "no-ground-observed", char, true)
            pcall(armSpecialJump, char, false, fromGround)
            -- Fallback for native manual jump calls bypassing IC.JumpDown.
            if cfg.autoThunderTap then
                local ok, mods = pcall(Config.ComputeTraitModifiers, char)
                local serveFirstIntent = (fromGround or sampledGround) and tossedServeMode(IC.GetMode and IC.GetMode())
                if ok and type(mods) == "table" and mods.hasThunder
                    and (mods.hasJumpControl or serveFirstIntent) then
                    queueThunderTap(char, serveFirstIntent, "native")
                end
            end
        end
    end))
end
if LP.Character then task.spawn(watchSpecialManualJump, LP.Character) end
conn(LP.CharacterAdded:Connect(watchSpecialManualJump))

conn(RunService.Heartbeat:Connect(function()
	local mode = IC.GetMode and IC.GetMode()
	S.releaseServeM1Pulse()
	local specialHandled = stepSpecialJump(mode, LP.Character)
	S.stepServeM1Pulse(mode, LP.Character, specialHandled)
	if specialHandled then spikeGate("special", mode) return end
	if mode ~= "air" and mode ~= "serveAir" and mode ~= "serveToss" then
		jumpActionMode = nil
		swung, peak = false, 0
		if azHold then azHold = nil pcall(IC.PrimaryUp) end
		spikeGate("mode", mode)
		return
	end
	local azureApproach = jumpActionMode == "Azure Spike" and azHold ~= nil
	if swung or not IC.Enabled or not (cfg.autoSpike or useReach() or azureApproach) then
		spikeGate(swung and "swung" or not IC.Enabled and "controller-disabled" or "auto-off", mode)
		return
	end
	local ok, bi = pcall(IC.BallInfo)
	if not ok or type(bi) ~= "table" then spikeGate("ball-info", mode) return end
	local M = IC.Match
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not M or not M.origin then spikeGate("root-or-match", mode, bi, M) return end
	-- Do not hit during the toss; let the user jump before auto-swing.
	if mode == "serveToss" then spikeGate("serve-toss", mode, bi, M) return end
	local close = tonumber(bi.reticleCloseness) or 0
	local ready = bi.reticleIdeal == true or (peak >= cfg.minCloseness and close < peak - 0.04)
	local traj = bi.traj or (mode == "serveAir" and IC._lastTossTraj)
	if not traj then spikeGate("no-traj", mode, bi, M) return end
	local now = workspace:GetServerTimeNow()
	if mode == "serveAir" then
		if not IC.Serving or not cfg.autoSpike then return end
		local humanoid = char:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.FloorMaterial ~= Enum.Material.Air then return end
		local H = Config.Hit
		local function inReach(t)
			local r = BallMath.PosAt(traj, t) - root.Position
			return Vector3.new(r.X, 0, r.Z).Magnitude <= H.JumpServeReachH and r.Y >= H.JumpServeLow and r.Y <= H.JumpServeHigh
		end
		if inReach(now) and (ready or not inReach(now + 1 / 20)) then swing() end
		if close > peak then peak = close end
		return
	end
	if not bi.live or bi.toPlay ~= M.myTeam or bi.team == nil or bi.lastHitter == char then
		spikeGate(not bi.live and "not-live" or bi.toPlay ~= M.myTeam and "not-our-play" or bi.team == nil and "no-team" or "self-last-hitter", mode, bi, M)
		return
	end
	if bi.team == M.myTeam and (bi.touches or 0) >= 3 then spikeGate("touch-limit", mode, bi, M) return end
	local mods = Config.ComputeTraitModifiers(char) or {}
	local reach, low, high = Config.GetSpikeReachBounds(mods, M.mode, false, false, root.Position.Y - M.origin.Y, IC.DeviceMode == "touch", IC.DeviceMode == "gamepad", 0, 0)
	local vel = root.AssemblyLinearVelocity
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	local g = Config.WorldGravity
	local function quality(dt)
		local bp = BallMath.PosAt(traj, now + dt)
		local rp = root.Position + Vector3.new(vel.X * dt, vel.Y * dt - 0.5 * g * dt * dt, vel.Z * dt)
		local r = bp - rp
		local flat = Vector3.new(r.X, 0, r.Z)
		if flat.Magnitude > reach + 0.35 or r.Y < low or r.Y > high then return 0, false end
		local fwd = look.Magnitude > 0.05 and flat:Dot(look.Unit) or 0
		local ok2, q, ideal = pcall(Config.EvalSpikeSweetSpot, flat.Magnitude, r.Y, fwd, vel.Y - g * dt, reach, low, high, mods, nil, bp.Y - M.origin.Y, 0, false)
		if not ok2 then return 0, false end
		return tonumber(q) or 0, ideal == true
	end
	local q, ideal = quality(0)
	local qn = quality(1 / 30)
	S.lastQ = q
	local best = ideal or (q >= cfg.minCloseness and qn < q)
	local leaving = q > 0.05 and qn <= 0.01
	spikeGate((best or leaving) and "ready" or "wait-quality", mode, bi, M, q, qn, best, leaving)

	if not azureApproach and useReach() and cfg.autoSpike and q <= 0 and not reaching and longReachReady(traj, root, M, reach, low, high) then
		local mid = (low + high) / 2
		local nx = BallMath.PosAt(traj, now + 1 / 30).Y - (root.Position.Y + vel.Y / 30)
		local _, dy = longReachReady(traj, root, M, reach, low, high)
		if dy <= mid or nx < low or nx > high then
			spikeTrace("reach:selected", "", true)
			if azHold then
				reachSwing(root, traj, M, mods, reach, low, high, function() azHold = nil origUp() end)
			else
				reachSwing(root, traj, M, mods, reach, low, high, function() origDown() task.wait() origUp() end)
			end
			return
		end
	end
	if not cfg.autoSpike and not azureApproach then spikeGate("auto-off-after-reach", mode, bi, M) return end

	if (cfg.azureHold or azureApproach) and mods.hasAngelicGrace then
		local A = Config.AzureDragon or {}
		local full = (Config.Charge and Config.Charge.Spike or 0.44) * (mods.spikeChargeMult or 1)
		local dragon = full + (A.ChargeTime or 0.38) * (A.HardHitOvercharge or 0.36) + 0.03
		local limit = full + (A.HoverLimit or 0.74) - 0.08
		if not azHold then
			azHold = os.clock()
			IC.PrimaryDown()
			return
		end
		local held = os.clock() - azHold
		if held >= limit or leaving or (held >= dragon and best) then
			azHold = nil
			swung = true
			S.autoSwings += 1
			IC.PrimaryUp()
		end
		return
	end
	if best or leaving then swing() end
end))

local function hookChar(char)
    conn(char:GetAttributeChangedSignal("ApproachAnim"):Connect(function()
        if cfg.autoThunderTap and char:GetAttribute("ApproachAnim") == "twoTap" then
            queueThunderTap(char, false, "cue")
        end
    end))
end
if LP.Character then hookChar(LP.Character) end
conn(LP.CharacterAdded:Connect(hookChar))

local AIM_VERBS = { spike = true, spikeAim = true, spikeStart = true, curveAim = true }

local function redirect(snapshot)
	task.wait(0.085)
	if not alive() or not cfg.silentAim or not AimR then return end
	if snapshot then
		-- Ignore a stale redirect once another rally/jump has started.
		if IC.Match ~= snapshot.match or S.jumpId ~= snapshot.jump then return end
		local ok, bi = pcall(IC.BallInfo)
		if not ok or type(bi) ~= "table" or bi.lastHitter ~= LP.Character then return end
		S.adaptiveRedirect = true
		local sent = pcall(function()
			AimR:FireServer("curveAim", snapshot.spot, { airFaceXZ = snapshot.dir, airPitchRad = snapshot.pitch })
		end)
		S.adaptiveRedirect = false
		if not sent then return end
	else
		if not S.spot then return end
		AimR:FireServer("curveAim", S.spot, { airFaceXZ = S.dir, airPitchRad = S.pitch })
	end
	S.redirects = (S.redirects or 0) + 1
end

local function trackSpeed()
	task.wait(0.12)
	local ok, bi = pcall(IC.BallInfo)
	if ok and type(bi) == "table" and bi.traj and bi.traj.V and bi.lastHitter == LP.Character then
		local v = bi.traj.V.Magnitude
		if v > 20 and v < 400 then S.spikeSpeed = S.spikeSpeed * 0.6 + v * 0.4 end
	end
end

local function trackServeSpeed(match, char, prior, side)
	task.wait(0.12)
	if not alive() or IC.Match ~= match or LP.Character ~= char then return end
	local ok, bi = pcall(IC.BallInfo)
	if ok and type(bi) == "table" and bi.traj and bi.traj ~= prior
		and bi.traj.V and bi.lastHitter == char and bi.traj.V.X * side > 12 then
		local v = bi.traj.V.Magnitude
		if v > 20 and v < 400 then S.serveSpeed = (S.serveSpeed or 75) * 0.6 + v * 0.4 end
	end
end

local function rewrite(self, verb, vec, opts)
	-- Existing observation hook only; never log targets, payloads or user data.
	if spikeTraceActive() and (verb == "spike" or verb == "spikeStart" or verb == "spikeAim" or verb == "bump") then
		spikeTrace("native:" .. verb, self == InputR and "input" or "aim", verb == "spike" or verb == "bump")
	end
	if not alive() or not cfg.silentAim or typeof(vec) ~= "Vector3" then return end
	if verb == "curveAim" and S.adaptiveRedirect then return end
	if not AIM_VERBS[verb] and not (cfg.aimServe and verb == "bump" and IC.Serving and IC.Tossed) then return end
	-- Update the aim from the latest defender positions at the actual hit.
	if cfg.adaptiveDefenseAim and (verb == "spike"
		or (verb == "bump" and cfg.aimServe and IC.Serving and IC.Tossed)) then
		S.spot, S.dir, S.pitch, S.curveFrom = nil, nil, nil, nil
		local ok = pcall(computeSpot)
		if not ok or not S.spot then return end
		local dir = faceDir()
		if not dir then return end
		S.dir = dir
	end
	local spot = S.spot
	if not spot then return end
	-- The game's actual spike event: align precisely at contact, not during setup.
	if verb == "spike" then snapSpikeFacing() end
	if type(opts) == "table" and verb ~= "bump" then
		if S.dir then opts.airFaceXZ = S.dir end
		if S.pitch then opts.airPitchRad = S.pitch end
	end
	if verb == "spike" or verb == "bump" then
		S.aimed += 1
		if type(opts) == "table" and not opts.dumpSpike then
			opts.curveFrom = cfg.curve and S.hasCurve and S.curveFrom or nil
		end
		if verb == "bump" and cfg.adaptiveDefenseAim and cfg.aimServe and IC.Serving and IC.Tossed then
			local match = IC.Match
			local ok, before = pcall(IC.BallInfo)
			if match and ok and type(before) == "table" then
				task.defer(trackServeSpeed, match, LP.Character, before.traj, match.myTeam == 1 and 1 or -1)
			end
		end
		if verb == "spike" then
			task.defer(trackSpeed)
			if cfg.redirect and S.hasCurve then
				if cfg.adaptiveDefenseAim then
					task.defer(redirect, {spot = spot, dir = S.dir, pitch = S.pitch, match = IC.Match, jump = S.jumpId})
				else
					task.defer(redirect)
				end
			end
		end
	end
	return spot
end

if canAim then
	local box = G.EzeVBBox
	if not box then
		box = {}
		local wrap = newcclosure or function(f) return f end
		local oldNC
		local ok, err = pcall(function()
			oldNC = hookmetamethod(game, "__namecall", wrap(function(self, ...)
				if box.rewrite and (self == box.input or self == box.aim) and getnamecallmethod() == "FireServer" then
					local verb, vec, opts = ...
					local good, spot = pcall(box.rewrite, self, verb, vec, opts)
					if good and spot then return oldNC(self, verb, spot, opts, select(4, ...)) end
				end
				return oldNC(self, ...)
			end))
		end)
		if ok and oldNC then G.EzeVBBox = box else canAim = false warn("[Eze Hub] hook failed: " .. tostring(err)) end
	end
	box.input, box.aim, box.rewrite = InputR, AimR, rewrite
end
if not canAim then say("Silent Aim is off: your executor doesn't support hookmetamethod. Everything else still works.") end

local moveGoal, moveT = nil, 0
RunService:BindToRenderStep("EzeVBMove", Enum.RenderPriority.Last.Value, function()
	if not moveGoal or os.clock() - moveT > 0.3 then return end
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then return end
	local d = Vector3.new(moveGoal.X - root.Position.X, 0, moveGoal.Z - root.Position.Z)
	if d.Magnitude > 0.8 then hum:Move(d.Unit) end
end)

local approachJumped = 0
local function holdingSet()
	local keyName = cfg.setHoldKey or "Q"
	if keyName == "MouseButton2" then
		return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	end
	local key = Enum.KeyCode[keyName]
	return key ~= nil and UIS:IsKeyDown(key)
end
conn(RunService.Heartbeat:Connect(function()
	if holdingSet() then
		moveGoal = nil
		return
	end
	if not cfg.autoApproach or not IC.Enabled or IC.Serving then return end
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local M = IC.Match
	local ok, bi = pcall(IC.BallInfo)
	if not root or not M or not M.origin or not ok or type(bi) ~= "table" or not bi.live or not bi.traj then return end
	if bi.toPlay ~= M.myTeam or bi.team ~= M.myTeam or ((bi.touches or 0) < 1 or (bi.touches or 0) >= 3) or bi.lastHitter == char then return end
	if IC.GetMode() ~= "ground" or os.clock() - approachJumped < 1.2 then return end
	local side = M.myTeam == 1 and 1 or -1
	local tc = BallMath.TimeToHeight(bi.traj, M.origin.Y + 16)
	if not tc then return end
	local p = BallMath.PosAt(bi.traj, bi.traj.T + tc)
	if (p.X - M.origin.X) * side > 0 then return end
	local dt = bi.traj.T + tc - workspace:GetServerTimeNow()
	if dt <= 0 then return end
	local mods = Config.ComputeTraitModifiers(char) or {}
	local thunder = mods.hasThunder == true
	local spot = Vector3.new(p.X - side * 1, 0, p.Z)
	local snipe = sniping()
	if snipe then spot = Vector3.new(M.origin.X - side * math.min((M.depth or 33.5) - 1, math.abs(p.X - M.origin.X) + 27), 0, p.Z) end
	-- Thunder uses its own adjustable timing, even with Jump Control.
	local lead = thunder and math.clamp(tonumber(cfg.thunderJumpLead) or 1.06, 0.35, 1.8) or cfg.jumpLead
	local runUp = mods.hasBeastPounce and 14 or 0
	local goal = (runUp > 0 and dt > lead + 0.75) and spot - Vector3.new(side * runUp, 0, 0) or spot
	moveGoal, moveT = goal, os.clock()
	local flat = Vector2.new(spot.X - root.Position.X, spot.Z - root.Position.Z).Magnitude
	if dt <= lead and (flat < 4 or snipe and (M.origin.X - root.Position.X) * side > 13) then
		approachJumped = os.clock()
		task.spawn(function()
			local fwd = S.dir or Vector3.new(side, 0, 0)
			for _ = 1, 3 do
				moveGoal = nil
				if not cfg.smoothAimTurn then root.CFrame = CFrame.lookAt(root.Position, root.Position + fwd) end
				RunService.Heartbeat:Wait()
			end
			if holdingSet() then return end
			-- Jump Control must HOLD the first jump button, not pulse it for
			-- one frame. Mark the release deadline before JumpDown so the
			-- Thunder double-tap scheduler waits until the first release.
			local holdTime = mods.hasJumpControl and math.clamp(tonumber(cfg.jumpControlHold) or 0.35, 0.10, 1.20) or nil
			if holdTime then S.thunderAutoFirstReleaseAt = os.clock() + holdTime end
			IC.JumpDown()
			if holdTime then
				task.wait(holdTime)
			else
				task.wait()
			end
			IC.JumpUp()
			if holdTime then S.thunderAutoFirstReleaseAt = nil end
			if thunder and not mods.hasJumpControl and not cfg.autoThunderTap then
				task.wait(cfg.thunderTapT)
				IC.JumpDown()
				task.wait()
				IC.JumpUp()
			end
		end)
	end
end))

local origStep = Config.StepAirFacingXZ
Config.StepAirFacingXZ = function(cur, desired, ...)
	if S.attacking and S.dir and alive() and cfg.silentAim and not IC.Serving then
		if cfg.smoothAimTurn then
			if S.visualDir then desired = S.visualDir end
		else
			desired = S.dir
		end
	end
	return origStep(cur, desired, ...)
end

local busy, lastDive, boosted = false, 0, false
local TURN_KEYS = { "GroundTurnSpeed", "AirTurnSpeed", "AirPitchSpeed" }
local turnBackup = {}
local function applyTurn()
	local P = Config.Player
	if not P then return end
	for _, k in ipairs(TURN_KEYS) do
		if turnBackup[k] == nil then turnBackup[k] = P[k] end
		P[k] = cfg.instantTurn and not cfg.smoothAimTurn and 1000 or turnBackup[k]
	end
end
applyTurn()

local function incoming(M, bi, o)
	local side = M.myTeam == 1 and -1 or 1
	if bi.team == M.myTeam or (bi.team == nil and M.mode ~= "practice") then return end
	local mates = M.teams and M.teams[M.myTeam]
	for _, m in ipairs(mates and mates.members or {}) do
		if m.char and m.char == bi.lastHitter then return end
	end
	local now = workspace:GetServerTimeNow()
	if bi.team == nil and (BallMath.PosAt(bi.traj, now).X - o.X) * side > 0 then return end
	for _, h in ipairs({ 2.45, 1.35, 0.85, 3.6 }) do
		local tt = BallMath.TimeToHeight(bi.traj, o.Y + h)
		local left = tt and bi.traj.T + tt - now
		if left and left >= -0.07 then
			local p = BallMath.PosAt(bi.traj, math.max(now, now + left))
			if (p.X - o.X) * side >= 0.45 then return p, math.max(left, 0) end
			return
		end
	end
end

-- Instant dive: prefer exact action types; only infer a finished attack
-- from an observed rally transition, never from the touch count alone.
local function instantOpponent(M, bi)
    local hitter = bi.lastHitter
    if not hitter or hitter == LP.Character then return false end
    local ours = M.teams and M.teams[M.myTeam]
    for _, m in ipairs(ours and ours.members or {}) do
        if m.char == hitter then return false end
    end
    local theirs = M.teams and M.teams[M.myTeam == 1 and 2 or 1]
    for _, m in ipairs(theirs and theirs.members or {}) do
        if m.char == hitter then return true end
    end
    return bi.team ~= nil and bi.team ~= M.myTeam
end

local function serviceDepth(M, hitter)
    if not hitter then return nil end
    local ok, r = pcall(function() return hitter:FindFirstChild("HumanoidRootPart") end)
    if not ok or not r then return nil end
    return (r.Position.X - M.origin.X) * (M.myTeam == 1 and 1 or -1)
end

local function observeInstantFlight(M, bi)
    local traj = bi.traj
    local stamp = type(traj) == "table" and traj.T or nil
    local old = S.instantObserved
    if not old or old.match ~= M then
        S.instantPrevious = nil
    elseif old.stamp ~= stamp or old.live ~= (not not bi.live) then
        S.instantPrevious = old
    end
    local hitterDepth = serviceDepth(M, bi.lastHitter)
    -- Preserve the service-line position during a toss, even if the
    -- server has the same trajectory while the hitter runs/jumps forward.
    if old and old.match == M and old.stamp == stamp and old.hitter == bi.lastHitter
        and old.hitterDepth then
        hitterDepth = math.max(hitterDepth or old.hitterDepth, old.hitterDepth)
    end
    local now = workspace:GetServerTimeNow()
    local opponent = instantOpponent(M, bi)
    local toward = type(traj) == "table" and typeof(traj.V) == "Vector3"
        and traj.V.X * (M.myTeam == 1 and -1 or 1) > 6 or false
    local toss = S.instantToss
    if toss and (toss.match ~= M or now - toss.at > 3
        or (bi.lastHitter and bi.lastHitter ~= toss.hitter)) then
        S.instantToss = nil
    end
    if opponent and tonumber(bi.touches) == 0 and not toward and stamp
        and hitterDepth and hitterDepth >= (tonumber(M.depth) or 33.5) - 4.5 then
        S.instantToss = {match = M, hitter = bi.lastHitter, stamp = stamp, at = now, hitterDepth = hitterDepth}
    end
    S.instantObserved = {
        match = M, stamp = stamp, live = not not bi.live,
        toPlay = bi.toPlay, touches = tonumber(bi.touches),
        opponent = opponent, hitter = bi.lastHitter,
        hitterDepth = hitterDepth, toward = toward,
    }
    return S.instantPrevious
end

local instantAttackNames = { spike = true, smash = true, serve = true, jumpserve = true, standingserve = true, normalserve = true, floatserve = true, powerserve = true }
local instantOtherNames = { pass = true, set = true, receive = true, dig = true, block = true,
    spikeaim = true, spikestart = true, curveaim = true, servetoss = true, toss = true,
    receiveserve = true, blockspike = true, serveset = true }

-- The point boundary is independent of the ball's possibly delayed ownership.
-- This path only recognizes the first service flight, not ordinary rally hits.
local function serveState(M)
    if not S.serveState or S.serveState.match ~= M then
        S.serveState = {match = M}
    end
    return S.serveState
end

local function armServe(M, source, stamp)
    local a = serveState(M)
    a.armed, a.source, a.at, a.blocked = true, source, workspace:GetServerTimeNow(), stamp
    a.toss, a.hit, a.reason, a.hitActive = nil, nil, nil, nil
    -- A new point starts here: the previous opponent-serve rally is over.
    S.serveAnyMatch, S.serveAnyStamp = nil, nil
end

local function serveRole(M, hitter)
    if not hitter then return "nil" end
    if hitter == LP.Character then return "ours" end
    for _, m in ipairs(M.teams and M.teams[M.myTeam] and M.teams[M.myTeam].members or {}) do
        if m.char == hitter then return "ours" end
    end
    local theirs = M.teams and M.teams[M.myTeam == 1 and 2 or 1]
    for _, m in ipairs(theirs and theirs.members or {}) do
        if m.char == hitter then return "theirs" end
    end
    return "unknown"
end

local function observeServe(M, bi)
    local a = serveState(M)
    local now = workspace:GetServerTimeNow()
    if type(bi) ~= "table" then
        a.missingSince = a.missingSince or now
        return false
    end
    local traj = bi.traj
    local stamp = type(traj) == "table" and traj.T or nil
    local missing = a.missingSince and now - a.missingSince >= 0.5
    a.missingSince = nil
    if bi.live == false and a.lastLive ~= false and (a.hit == nil or a.hit ~= stamp) and not a.armed then
        armServe(M, "dead ball", stamp)
    elseif missing and a.lastLive == true and not a.armed and stamp ~= a.lastStamp then
        armServe(M, "ball gap", a.lastStamp)
    end
    if bi.live ~= nil then a.lastLive = bi.live == true end
    if stamp then a.lastStamp = stamp end
    if a.armed and now - a.at > 45 then a.armed = false end
    if type(stamp) ~= "number" or typeof(traj.V) ~= "Vector3" then return false end
    if a.hit == stamp then return a.hitActive == true and now - stamp <= 2 end
    if not a.armed or stamp == a.blocked then return false end
    if now - stamp > 2 or stamp - now > 0.4 then return false end

    local ok, launch = pcall(BallMath.PosAt, traj, stamp)
    if not ok or typeof(launch) ~= "Vector3" then return false end
    local side = M.myTeam == 1 and 1 or -1
    local depth = tonumber(M.depth) or 33.5
    local from = (launch.X - M.origin.X) * side
    local vx = traj.V.X * side
    local role = serveRole(M, bi.lastHitter)
    local hitterDepth = serviceDepth(M, bi.lastHitter)
    local raw = traj.hitType or traj.hitKind or traj.action
    local action = type(raw) == "string" and raw:lower():gsub("[%s_%-%>]", "") or nil
    local touches = tonumber(bi.touches)
    local tossAction = action == "servetoss" or action == "toss"
    -- Only preserve a toss on the service side. It may have no hitter or count.
    if from >= depth - 5 and (math.abs(vx) <= 6 or tossAction) then
        if not a.toss or a.toss.stamp ~= stamp then
            a.toss = {stamp = stamp, depth = from, at = now}
        end
        return false
    end
    if math.abs(vx) <= 6 or tossAction then return false end
    local enemyLaunch = from >= depth - (a.toss and now - a.toss.at <= 5 and a.toss.stamp ~= stamp and 12 or 7)
        or (role == "theirs" and from >= depth - 12 and hitterDepth and hitterDepth >= depth - 5)
    local ownLaunch = from <= -(depth - 7)
    local explicitOther = action and instantOtherNames[action] == true
    -- A genuine launch must travel inward from a service position. The
    -- first shot (from either team) consumes the token, including Z OFF.
    if not (enemyLaunch or ownLaunch or bi.live == true) then return false end
    -- Do not consume the token on a low dead-ball tail or non-live setup.
    if bi.live ~= true and (launch.Y - M.origin.Y < 1.5 or explicitOther) then return false end
    a.armed = false
    if not enemyLaunch or vx >= -6 or explicitOther then return false end
    if a.source == "ball gap" and ((touches and touches > 1) or (from < depth - 3 and not a.toss)
        or (role ~= "theirs" and not a.toss and (bi.team == nil or bi.team == M.myTeam))) then return false end
    -- A roster hit on our own half can be stale across points. A nearby
    -- own hitter, however, is affirmative evidence that this is not theirs.
    if role == "ours" and (not hitterDepth or math.abs(hitterDepth - from) < 12) then return false end
    -- Fresh launches from the service zone can precede the live bit.
    a.hit, a.reason, a.hitActive = stamp, "serve: " .. a.source, S.instantDive == true
    -- Mark this point as the opponent's serve (option: any opponent touch then counts as a spike).
    S.serveAnyMatch, S.serveAnyStamp = M, stamp
    return a.hitActive
end

-- Local, bounded diagnostic for real-game verification. No player names
-- or external upload; the user can copy it explicitly from Defense.
local function recordServeTrace(M, bi, result, diveResult)
    if not S.instantDive or type(bi) ~= "table" then return end
    local a = serveState(M)
    local tr = type(bi.traj) == "table" and bi.traj or {}
    local v = typeof(tr.V) == "Vector3" and tr.V or nil
    local ok, p = pcall(BallMath.PosAt, tr, tr.T)
    local x = ok and typeof(p) == "Vector3" and (p.X-M.origin.X)*(M.myTeam==1 and 1 or -1) or nil
    local action = tr.hitType or tr.hitKind or tr.action or bi.hitType or bi.hitKind or bi.lastHitType or bi.lastAction
    local modeOK, mode = pcall(IC.GetMode)
    local line = string.format("T=%s live=%s team=%s toPlay=%s touches=%s hitter=%s act=%s X=%s Vx=%s Vy=%s arm=%s enabled=%s serving=%s mode=%s result=%s",
        tostring(tr.T), tostring(bi.live), tostring(bi.team), tostring(bi.toPlay), tostring(bi.touches),
        serveRole(M, bi.lastHitter), type(action) == "string" and action:sub(1,30) or type(action),
        x and string.format("%.1f",x) or "-", v and string.format("%.1f",v.X) or "-", v and string.format("%.1f",v.Y) or "-",
        a.armed and a.source or "-", tostring(IC.Enabled), tostring(IC.Serving), modeOK and tostring(mode) or "-", tostring(result or "-"))
    if diveResult ~= nil then line = line .. " dive=" .. tostring(diveResult) end
    if line == S.lastServeTrace then return end
    S.lastServeTrace = line
    S.serveTrace = S.serveTrace or {}
    table.insert(S.serveTrace, line)
    if #S.serveTrace > 60 then table.remove(S.serveTrace, 1) end
end

local function opponentSpikeOrServe(M, bi, previous)
    local traj = bi.traj
    if not bi.live or type(traj) ~= "table" or not instantOpponent(M, bi) then return false end
    if typeof(traj.V) ~= "Vector3" then return false end
    local side = M.myTeam == 1 and -1 or 1
    if traj.V.X * side <= 0 then return false end

    -- Prefer metadata attached to this flight over potentially stale
    -- lastAction/lastHitType fields. Unknown types use the conservative gate.
    local rawAction = traj.hitType or traj.hitKind or traj.action or bi.hitType or bi.hitKind
    local action = type(rawAction) == "string" and string.lower(rawAction):gsub("[%s_%-%>]", "") or nil
    if action and instantOtherNames[action] then return false end
    if action and instantAttackNames[action] then return true end
    local bump = action == "bump"

    local touches = tonumber(bi.touches)
    local depth = tonumber(M.depth) or 33.5
    local hitterDepth = serviceDepth(M, bi.lastHitter)
    local previousToss = previous and previous.live and previous.opponent
        and previous.touches == 0 and not previous.toward
        and previous.hitter == bi.lastHitter
    local toss = S.instantToss
    local recentToss = toss and toss.match == M and toss.hitter == bi.lastHitter
        and toss.stamp ~= traj.T and workspace:GetServerTimeNow() - toss.at <= 3
    local atServiceLine = (hitterDepth and hitterDepth >= depth - 4.5)
        or (previousToss and previous.hitterDepth and previous.hitterDepth >= depth - 4.5)
        or (recentToss and toss.hitterDepth >= depth - 4.5)
    -- A jump serve may cross the baseline by contact and toPlay/landing
    -- metadata can lag. Require the earlier toss/rally start and the
    -- service position, but do not wait for a predicted receiving point.
    local rallyStart = (previous and (not previous.live or previousToss)) or recentToss
    if atServiceLine and rallyStart and touches and touches >= 0 and touches <= 1 then
        S.instantToss = nil
        return true
    end

    -- Keep the strict previous receiving-side gate for inferred spikes.
    if bi.toPlay ~= M.myTeam then return false end
    local predictedOK, land = pcall(incoming, M, bi, M.origin)
    if not predictedOK or not land then return false end
    if bump then return false end
    -- Missing action type: an enemy setup must have preceded the
    -- downward crossing attack. A random first/third/zero touch isn't enough.
    return previous ~= nil and previous.live and previous.opponent
        and previous.toPlay ~= M.myTeam
        and previous.touches == 2 and traj.V.Y < 0
        and (touches == 0 or touches == 3)
end

-- Optional (cfg.instantServeAnyTouch): while the current point is the
-- opponent's serve, every new opponent touch counts as an opponent spike for
-- the Instant Dive. Our own touches and normal rallies keep the old filtering;
-- touches, hitType and direction are ignored only for this serve window.
local function serveAnyTouch(M, bi)
    if not cfg.instantServeAnyTouch then return false end
    local a = serveState(M)
    if not S.serveAnyMatch or S.serveAnyMatch ~= M or not S.serveAnyStamp or S.serveAnyStamp ~= a.hit then return false end
    if IC.Serving or not bi.live then return false end
    if type(bi.traj) ~= "table" or type(bi.traj.T) ~= "number" then return false end
    if not instantOpponent(M, bi) then return false end
    return true
end

-- Predicted point where the dive should meet the ball: the low descending
-- crossing on our side first, then the regular receive heights, then landing.
local function diveTarget(M, bi, root)
	local traj = bi.traj
	if type(traj) ~= "table" or typeof(traj.V) ~= "Vector3" then return nil end
	local o = M.origin
	local now = workspace:GetServerTimeNow()
	local recvSide = M.myTeam == 1 and -1 or 1
	for _, h in ipairs({ 1.4, 0.9, 0.5 }) do
		local dtOK, dt = pcall(BallMath.TimeToHeight, traj, o.Y + h)
		if dtOK and type(dt) == "number" then
			local tHit = traj.T + dt
			local left = tHit - now
			if left >= -0.08 then
				local pOK, p = pcall(BallMath.PosAt, traj, math.max(now, tHit))
				if pOK and typeof(p) == "Vector3" and (p.X - o.X) * recvSide >= -0.5 then
					return p, math.max(left, 0)
				end
			end
		end
	end
	local inOK, p, left = pcall(incoming, M, bi, o)
	if inOK and p then return p, left end
	local dtOK, dt = pcall(BallMath.TimeToHeight, traj, o.Y)
	if dtOK and type(dt) == "number" then
		local tHit = traj.T + dt
		local pOK, gp = pcall(BallMath.PosAt, traj, math.max(now, tHit))
		if pOK and typeof(gp) == "Vector3" and (gp.X - o.X) * recvSide >= -0.5 then
			return gp, math.max(tHit - now, 0)
		end
	end
	local pOK, lp = pcall(BallMath.PosAt, traj, now + 0.25)
	if pOK and typeof(lp) == "Vector3" then return lp, 0.25 end
	return nil
end

local function attemptInstantDive(M, bi, pending, root, target, left)
	if not alive() or not S.instantDive or not IC.Enabled or IC.Serving then return false end
	-- No mode/humanoid-state preconditions here: the upstream Instant Dive
	-- deliberately called IC.Dive() without waiting for ground mode.
	if typeof(target) ~= "Vector3" then
		local okT, t, l = pcall(diveTarget, M, bi, root)
		if okT and typeof(t) == "Vector3" then target, left = t, l end
	end
	if typeof(target) == "Vector3" then
		local dir = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
		if dir.Magnitude > 0.01 then
			dir = dir.Unit
			root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
		end
	end
	local ok, res = pcall(IC.Dive)
	pending.tries = (pending.tries or 0) + 1
	pending.lastTry = os.clock()
	if ok and res ~= false then
		S.dives += 1
		S.instantDiveDoneMatch, S.instantDiveDoneT = M, pending.stamp
		S.instantPending = nil
		return true, res
	end
	if not ok then warn("[Eze Hub] Instant Dive: " .. tostring(res)) end
	if pending.tries >= 6 or (type(left) == "number" and left <= -0.1) then
		S.instantPending = nil
	end
	return false, res
end

conn(RunService.Heartbeat:Connect(function()
	if cfg.infStamina and IC.GetStamina and IC.SetStaminaForTest and IC.GetStamina() < 1 then IC.SetStaminaForTest(1) end
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then return end
	if os.clock() - (S.modsT or 0) > 0.5 then
		S.modsT = os.clock()
		local mods = Config.ComputeTraitModifiers(char) or {}
		S.hasCurve, S.hasSnipe = mods.hasCurve == true, mods.hasSnipe == true
	end
	if cfg.instantTurn ~= S.turnOn or cfg.smoothAimTurn ~= S.smoothTurnOn then
		S.turnOn, S.smoothTurnOn = cfg.instantTurn, cfg.smoothAimTurn
		applyTurn()
	end

	if cfg.jumpBoost > 1 then
		local v = root.AssemblyLinearVelocity
		if not boosted and v.Y > 20 and hum.FloorMaterial == Enum.Material.Air then
			boosted = true
			root.AssemblyLinearVelocity = Vector3.new(v.X, v.Y * cfg.jumpBoost, v.Z)
		elseif hum.FloorMaterial ~= Enum.Material.Air then
			boosted = false
		end
	end

	local M = IC.Match
	local ok, bi = pcall(IC.BallInfo)
	if not M or not M.origin then return end
	local service = observeServe(M, ok and bi or nil)
	if not ok or type(bi) ~= "table" then return end

	local previous = observeInstantFlight(M, bi)
	if not IC.Enabled or IC.Serving then
		S.instantPending = nil
		recordServeTrace(M, bi, "controller blocked")
		return
	end
	if S.instantDive then
		local traj = bi.traj
		if type(traj) ~= "table" or type(traj.T) ~= "number" then
			S.instantPending = nil
			return
		end
		local stamp = traj.T
		local pending = S.instantPending
		if pending and (pending.match ~= M or pending.stamp ~= stamp) then
			-- A different flight started; drop the old pending without consuming the new one.
			S.instantPending, pending = nil, nil
		end
		local anyTouch = false
		if not pending and not (S.instantDiveDoneMatch == M and S.instantDiveDoneT == stamp)
			and not (S.instantShotMatch == M and S.instantShotT == stamp) then
			local attack = service or opponentSpikeOrServe(M, bi, previous)
			if not attack and cfg.instantServeAnyTouch then
				anyTouch = serveAnyTouch(M, bi)
				attack = anyTouch
			end
			if not attack then recordServeTrace(M, bi, "not classified") return end
			recordServeTrace(M, bi, service and "serve" or anyTouch and "serve: opponent any touch -> spike" or "spike/legacy")
			S.instantToss = nil
			pending = { match = M, stamp = stamp, since = os.clock(), tries = 0, lastTry = 0 }
			S.instantPending = pending
		end
		if pending then
			moveGoal = nil
			-- Aim at the predicted interception/landing point. Fast balls fire on the
			-- classification frame; slow balls keep the aim updated and fire when the
			-- ball reaches the reaction window. Never expire silently: any bad or
			-- missing prediction falls back to firing immediately like upstream.
			local okT, target, left = pcall(diveTarget, M, bi, root)
			if not okT or typeof(target) ~= "Vector3" or type(left) ~= "number" or left ~= left then
				target, left = nil, nil
			end
			local lead = math.clamp(tonumber(cfg.diveLead) or 0.65, 0.2, 1.2)
			local elapsed = os.clock() - pending.since
			local inWindow = left == nil or left <= lead or left <= 0.05
			if left and left > 4 then inWindow = true end -- absurd prediction: do not wait
			if elapsed > 2.5 and pending.tries == 0 then inWindow = true end
			if left and left < -0.8 then
				-- Ball is already past the player; consume this flight.
				S.instantPending = nil
				S.instantShotMatch, S.instantShotT = M, stamp
				return
			end
			if inWindow and os.clock() - (pending.lastTry or 0) >= 0.033 then
				local fired, res = attemptInstantDive(M, bi, pending, root, target, left)
				if fired then
					lastDive = os.clock()
					S.instantShotMatch, S.instantShotT = M, stamp
					recordServeTrace(M, bi, service and "serve command" or anyTouch and "serve any-touch command" or "spike/legacy command", res == nil and "called (nil)" or tostring(res))
				elseif S.instantPending == nil then
					S.instantShotMatch, S.instantShotT = M, stamp
				else
					recordServeTrace(M, bi, "dive waiting/retry", tostring(res or "nil"))
				end
			end
		end
		return
	end
	S.instantPending = nil

	-- Z OFF: preserve the original timed Auto Dive / Auto Bump behavior.
	if not bi.live or not bi.traj or bi.toPlay ~= M.myTeam or IC.GetMode() ~= "ground" then return end
	if busy or not (cfg.autoBump or cfg.autoDive or cfg.autoMove) then return end
	local land, left = incoming(M, bi, M.origin)
	if not land then return end
	if cfg.autoMove and left <= 3 then moveGoal, moveT = land, os.clock() end
	local near = left <= 0.42 and land
	local flat = function(p) return Vector2.new(p.X - root.Position.X, p.Z - root.Position.Z).Magnitude end
	if cfg.autoBump and near and flat(near) < 4.6 then
		busy = true
		task.spawn(function()
			pcall(IC.PrimaryDown)
			local t0 = os.clock()
			repeat
				task.wait()
				local b = IC.BallInfo()
			until os.clock() - t0 > 0.55 or (b and b.team == M.myTeam and (b.touches or 0) > 0)
			pcall(IC.PrimaryUp)
			S.bumps += 1
			task.wait(0.35)
			busy = false
		end)
		return
	end
	if cfg.autoDive and os.clock() - lastDive > 0.8 then
		local range = math.clamp(tonumber(cfg.diveReach) or 45, 0, 100)
		if range <= 0 then return end
		local d = flat(land)
		if d < 5 or d > range then return end
		local walk = hum.WalkSpeed * math.max(left - 0.05, 0)
		if left > 1.2 or d - 4.5 <= walk then return end
		moveGoal, moveT = land, os.clock()
		if left <= math.clamp(tonumber(cfg.diveLead) or 0.65, 0.2, 1.2) then
			lastDive = os.clock()
			busy = true
			local dir = Vector3.new(land.X - root.Position.X, 0, land.Z - root.Position.Z).Unit
			root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
			task.spawn(function()
				task.wait()
				pcall(IC.Dive)
				S.dives += 1
				task.wait(0.6)
				busy = false
			end)
		end
	end
end))

local queueTp = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
if queueTp then
	conn(LP.OnTeleport:Connect(function(state)
		if state == Enum.TeleportState.Failed then S.queued = false end
		if state == Enum.TeleportState.Started and cfg.autoReload and alive() and not S.queued then
			S.queued = true
			pcall(queueTp, 'loadstring(game:HttpGet("https://raw.githubusercontent.com/Folyah/robscript/main/SpikeEvolved.lua?ts=" .. os.time()))()')
		end
	end))
end

conn(Remotes:WaitForChild("Event").OnClientEvent:Connect(function(kind, data)
	if kind ~= "point" then return end
	local M, o, side = geo()
	if not M then return end
	local a = serveState(M)
	armServe(M, "point event", a.lastStamp)
	if type(data) ~= "table" or typeof(data.at) ~= "Vector3" then return end
	S.lastLand = string.format("depth %.1f, side %.1f (%s)", (data.at.X - o.X) * side, data.at.Z - o.Z, data.inCourt and "in" or "out")
end))

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local function setCfg(key)
	return function(v)
		if cfg[key] ~= v then
			cfg[key] = v
			if key == "serveM1Pulse" and not v then S.stopServeM1Pulse() end
			if key == "azureOpenOnly" or key == "edgePriority" or key == "openCourtAim" or key == "adaptiveDefenseAim" or key == "adaptiveTrajectoryAim" then
				S.pickSpot, S.pickJump, S.scanT = nil, nil, 0
			end
			saveCfg()
		end
	end
end
local function toggle(sec, name, key)
	return sec:Toggle({ name = name, default = cfg[key], Callback = setCfg(key) })
end
local function liveLabel(sec, getText)
	local l = sec:Label({ name = getText() })
	task.spawn(function()
		local shown
		while alive() do
			local currentWindow = win.screen and win.screen:FindFirstChild("Window")
			local visible = currentWindow and currentWindow.Visible
			if visible then
				local ok, text = pcall(getText)
				if ok and text ~= shown then
					shown = text
					pcall(l.set, text)
				end
			end
			task.wait(visible and 0.65 or 1.5)
		end
	end)
end

local win = Library:window({ name = "Eze Hub" })

-- Lightweight menu open/close: the external UI library animates UIScale
-- and may enable a BlurEffect. Direct visibility avoids the expensive
-- animation/layout work when opening or minimizing the menu.
do
    local screen = win.screen
    local main = screen and screen:FindFirstChild("Window")
    if main then
        local visualBlur = game:GetService("Lighting"):FindFirstChild("EzeBlur")
        if visualBlur then visualBlur.Enabled = false end
        local uiScale = main:FindFirstChildOfClass("UIScale")
        if uiScale then
            local desiredScale = 1
            pcall(function()
                local settings = Http:JSONDecode(readfile("eze_ui.json"))
                desiredScale = math.clamp(tonumber(settings.scale) or 100, 70, 130) / 100
            end)
            -- Cancel the loading tween by giving UIScale a zero-time tween.
            pcall(function()
                game:GetService("TweenService"):Create(uiScale, TweenInfo.new(0), { Scale = desiredScale }):Play()
            end)
        end
        win.toggle_menu = function(a, b)
            local state
            if type(a) == "boolean" then state = a
            elseif type(b) == "boolean" then state = b
            else state = not main.Visible end
            local overlay = screen:FindFirstChild("Overlay")
            if overlay then overlay.Visible = false end
            if visualBlur then visualBlur.Enabled = false end
            main.Visible = state
        end
    end
end

local atk = win:Tab({ name = "Attack", icon = "lucide:crosshair" })
local sa = atk:Section({ name = "Silent Aim", side = "left" })
toggle(sa, "Silent Aim", "silentAim")
toggle(sa, "Prioritize Edges & Corners", "edgePriority")
toggle(sa, "Adaptive Defense Aim", "adaptiveDefenseAim")
sa:Label({ name = "Adaptive Defense Aim: distance to the nearest defender. Requires Silent Aim." })
toggle(sa, "Smart Open-Court Aiming", "openCourtAim")
sa:Label({ name = "Default ON for standard aim: when no blocker is in the lane, picks the spot with the largest arrival margin against every defender using a height-aware path check; corners only break ties. Blockers are still avoided first." })
toggle(sa, "Adaptive Trajectory Aim (Experimental)", "adaptiveTrajectoryAim")
sa:Label({ name = "Practice model: nominal stationary-clear path first, nearest defender gap second, running/safety break ties. No dive prediction; not calibrated to native physics. OFF restores distance mode; serves require Aim Serves Too." })
toggle(sa, "Aim Serves Too", "aimServe")
sa:Dropdown({ name = "Aim Style", items = { "Open Spot", "Corners & Lines" }, default = cfg.aimStyle, Callback = function(v)
	if type(v) == "table" then v = v[1] end
	if v and cfg.aimStyle ~= v then cfg.aimStyle = v saveCfg() end
end })
sa:Label({ name = "Open Spot: the quickest spot nobody can reach in time. Corners & Lines: the corner, line or cut furthest from everyone, steep past the net when your contact is high." })
toggle(sa, "Curve", "curve")
toggle(sa, "Mid-Spike Redirect", "redirect")
sa:Label({ name = "Curve trait only: bends deep spikes out and back in, then re-aims the ball right after contact to wherever is most open at that moment." })
toggle(sa, "Smooth Turn Until Spike", "smoothAimTurn")
sa:Slider({ name = "Smooth Turn Speed (deg/s)", min = 90, max = 720, default = math.clamp(tonumber(cfg.smoothTurnSpeed) or 300, 90, 720), decimals = 0, Callback = setCfg("smoothTurnSpeed") })
sa:Label({ name = "Smooth mode feeds a gradual target to the game’s native air-turn controller, without forcing CFrame every frame. It snaps precisely only on spike contact; takes precedence over Instant Turn." })
toggle(sa, "Instant Turn", "instantTurn")
sa:Label({ name = "Legacy immediate turning when Smooth Turn Until Spike is disabled." })
local st = atk:Section({ name = "Spike", side = "right" })
toggle(st, "Auto Spike Timing", "autoSpike")
toggle(st, "Serve M1 Pulse (1s)", "serveM1Pulse")
st:Label({ name = "Optional: taps M1 for up to 1 second only while grounded during your own serve. Stops on jump, manual M1 or serve end." })
st:Slider({ name = "Min Contact Quality", min = 0.2, max = 1, default = cfg.minCloseness, decimals = 2, Callback = setCfg("minCloseness") })
st:Label({ name = "Jump as usual. For jump serves, toss and jump manually; Auto Spike waits for airborne contact." })
toggle(st, "Auto Approach + Jump", "autoApproach")
st:Dropdown({ name = "Jump Spike Mode", items = { "Off", "Azure Spike", "Fake Spike" }, default = cfg.approachSpikeMode, Callback = function(v)
	if type(v) == "table" then v = v[1] end
	if v == "Off" or v == "Azure Spike" or v == "Fake Spike" then
		if cfg.approachSpikeMode ~= v then
			cfg.approachSpikeMode = v
			S.pickSpot, S.pickJump, S.scanT = nil, nil, 0
			saveCfg()
		end
	end
end })
st:Label({ name = "Works with manual or automatic jumps, even with Auto Approach off. Azure Spike: hold M1 in the air (Azure trait), using original release timing. Fake Spike: one M1 tap after takeoff. Off: normal jump behavior." })
st:Dropdown({ name = "Hold Set To Pause Approach", items = { "Q", "E", "F", "R", "MouseButton2" }, default = cfg.setHoldKey, Callback = function(v)
	if type(v) == "table" then v = v[1] end
	if v and cfg.setHoldKey ~= v then cfg.setHoldKey = v saveCfg() end
end })
st:Label({ name = "Holding the set key pauses Auto Approach movement and automatic jumps. Default: Q." })
st:Slider({ name = "Jump Lead (s)", min = 0.35, max = 0.9, default = cfg.jumpLead, decimals = 2, Callback = setCfg("jumpLead") })
st:Label({ name = "Jump Lead applies to styles other than Thunder. Thunder First Jump Lead is under Style > Thunder. Beast Pounce begins farther back for momentum." })
toggle(st, "Long Reach", "longReach")
st:Slider({ name = "Reach Range", min = 8, max = 30, default = cfg.reachRange, decimals = 0, Callback = setCfg("reachRange") })
st:Label({ name = "Hits the ball from far away in the air by snapping next to it for the contact and back. With Auto Spike Timing on it waits for the highest contact in range; otherwise it fires when you click." })
liveLabel(st, function() return "Target: " .. S.lastSpot end)
liveLabel(st, function() return "Last ball landed: " .. S.lastLand end)
liveLabel(st, function() return string.format("Contact quality: %.2f  |  Spike speed: %.0f", S.lastQ or 0, S.spikeSpeed) end)
liveLabel(st, function() return "Aimed: " .. S.aimed .. "  |  Auto swings: " .. S.autoSwings .. "  |  Long reach: " .. S.reachHits .. "  |  Redirects: " .. (S.redirects or 0) end)
st:Button({ name = "Start Auto Spike Debug (20s)", Callback = function()
    S.spikeTraceLog, S.spikeTraceSeen = {"Spike Evolved v" .. VERSION}, {}
    S.spikeTraceStart = os.clock()
    S.spikeTraceUntil = S.spikeTraceStart + 20
    local selection = cfg.approachSpikeMode == "Fake Spike" and "Fake Spike" or cfg.approachSpikeMode == "Azure Spike" and "Azure Spike" or "Off"
    spikeTrace("start", "mode=" .. selection .. " auto=" .. tostring(not not cfg.autoSpike)
        .. " aim-hook=" .. tostring(not not canAim) .. " thunder=" .. tostring(not not cfg.autoThunderTap), true)
    say("Auto Spike debug started. Reproduce once, then copy.")
end })
st:Button({ name = "Copy Auto Spike Debug", Callback = function()
    S.spikeTraceUntil = nil
    local log = table.concat(S.spikeTraceLog or {}, "\n")
    if log == "" then say("Start Auto Spike Debug first.") return end
    local ok = pcall(function() setclipboard(log) end)
    if ok then say("Auto Spike debug copied.") else warn(log) end
end })

local def = win:Tab({ name = "Defense", icon = "lucide:shield" })
local dsec = def:Section({ name = "Receive", side = "left" })
toggle(dsec, "Auto Bump", "autoBump")
toggle(dsec, "Auto Dive", "autoDive")
dsec:Slider({ name = "Dive Reach (studs)", min = 0, max = 100, default = math.clamp(tonumber(cfg.diveReach) or 45, 0, 100), decimals = 0, Callback = setCfg("diveReach") })
dsec:Slider({ name = "Dive Reaction (seconds)", min = 0.2, max = 1.2, default = math.clamp(tonumber(cfg.diveLead) or 0.65, 0.2, 1.2), decimals = 2, Callback = setCfg("diveLead") })
dsec:Label({ name = "Instant Dive (Z): reacts globally and immediately to new OPPONENT SPIKES and SERVES only, not bumps or sets. Uses rally-start and trajectory signals for serves; spike filtering is unchanged. Z OFF restores normal timed dives." })
toggle(dsec, "Instant Dive: Opponent Serve Any Touch", "instantServeAnyTouch")
dsec:Label({ name = "Optional, Instant Dive (Z) ON only: during the opponent serve of the point, every new touch by the opponent counts as an opponent spike and triggers the dive. Your own touches and normal rallies are unchanged. OFF keeps normal serve and spike filtering." })
dsec:Label({ name = "Skill Spam (X): toggles a repeating G press on and off. Press X again to stop; the button next to Instant Dive shows the state." })
dsec:Label({ name = "Opponent heading arrows are always visible in a match (avatar heading, not aiming camera)." })
dsec:Label({ name = "Reach sets the maximum distance; Reaction determines how early the dive starts. Too early may miss the ball." })
toggle(dsec, "Auto Move To Ball", "autoMove")
toggle(dsec, "Infinite Stamina", "infStamina")
dsec:Label({ name = "Bump passes the ball when it reaches you, Dive throws you at balls you can't walk to, Move runs you to where the ball will drop." })
liveLabel(dsec, function() return "Bumps: " .. S.bumps .. "  |  Dives: " .. S.dives end)
dsec:Button({ name = "Copy Instant Dive Debug", Callback = function()
	local log = table.concat(S.serveTrace or {}, "\n")
	if log == "" then say("No instant dive observations yet.") return end
	local ok = pcall(function() setclipboard(log) end)
	if ok then say("Instant Dive debug copied.") else warn(log) end
end })

local styleTab = win:Tab({ name = "Style", icon = "lucide:zap" })
local th = styleTab:Section({ name = "Thunder", side = "left" })
th:Label({ name = "Folyah Normal v" .. VERSION .. " | Thunder" })
toggle(th, "Auto Double-Tap", "autoThunderTap")
th:Slider({ name = "Thunder First Jump Lead (s)", min = 0.35, max = 1.8, default = math.clamp(tonumber(cfg.thunderJumpLead) or 1.06, 0.35, 1.8), decimals = 2, Callback = setCfg("thunderJumpLead") })
th:Slider({ name = "Jump Control Hold Time (s)", min = 0.10, max = 1.20, default = math.clamp(tonumber(cfg.jumpControlHold) or 0.35, 0.10, 1.20), decimals = 2, Callback = setCfg("jumpControlHold") })
th:Slider({ name = "Thunder Second Tap Delay (s)", min = 0.12, max = 0.95, default = math.clamp(tonumber(cfg.thunderTapT) or 0.43, 0.12, 0.95), decimals = 2, Callback = setCfg("thunderTapT") })
th:Label({ name = "First Jump Lead: how early Auto Approach jumps. Jump Control Hold: how long it keeps the first jump pressed; 0.35s by default instead of one frame. Second Tap Delay: when the second press starts; if shorter than the first hold, it waits until 0.06s after release. The game must still accept the Thunder double tap with Jump Control." })
local sn = styleTab:Section({ name = "Snipe", side = "left" })
toggle(sn, "Snipe Tech", "snipeTech")
sn:Label({ name = "Snipe trait only: jump far from the net and the hub snaps you to the ball for the hit, so you get the long-distance power up close. With Auto Approach on it runs back and jumps for you." })
local az = styleTab:Section({ name = "Azure / Movement", side = "right" })
toggle(az, "Azure Charge + Release", "azureHold")
toggle(az, "Azure Open Spot Only", "azureOpenOnly")
az:Label({ name = "With Jump Spike Mode = Azure Spike, Open Spot Only aims where defenders are absent without checking the spike path against net-side blockers. OFF keeps the original blocker avoidance. Azure Spike also holds M1 from manual jumps." })
az:Label({ name = "With Auto Spike Timing on: starts charging as you take off and releases in the Dragon zone at the best contact, before the hover runs out." })
az:Slider({ name = "Jump Boost", min = 1, max = 1.5, default = cfg.jumpBoost, decimals = 2, Callback = setCfg("jumpBoost") })
liveLabel(az, function()
	local char = LP.Character
	local mods = char and Config.ComputeTraitModifiers(char) or {}
	local list = {}
	for _, k in ipairs({ "hasThunder", "hasAngelicGrace", "hasCurve", "hasBeastPounce", "hasRazorWind", "hasSnipe" }) do
		if mods[k] then table.insert(list, (k:gsub("has", ""))) end
	end
	return "Your traits: " .. (#list > 0 and table.concat(list, ", ") or "none") .. "  |  Thunder taps: " .. S.thunderTaps
end)

local miscTab = win:Tab({ name = "Misc", icon = "lucide:info" })
local actions = miscTab:Section({ name = "Script", side = "left" })
actions:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI" })
actions:Label({ name = "Auto Load After Teleport is off in this custom build: the upstream reload fetched the GitHub original and would erase these fixes. Re-run SpikeEvolved_v1.6.48_kore.lua after teleporting." })
actions:Button({ name = "Unload Script", Callback = function() S.Unload() end })

function S.Unload()
	S.instantPending = nil
	S.skillSpam = false
	if S.skillSpamDown then S.skillSpamDown = false pcall(sendSkillKey, false) end
	if G.EzeVB == S then G.EzeVB = nil end
	S.clearFacingArrows()
	if G.EzeVBBox and G.EzeVBBox.rewrite == rewrite then G.EzeVBBox.rewrite = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	pcall(function() RunService:UnbindFromRenderStep("EzeVBMove") end)
	S.stopServeM1Pulse()
	releaseFakeTap()
	specialJump, jumpActionMode = nil, nil
	if azHold then azHold = nil pcall(origUp) end
	IC.PrimaryDown, IC.PrimaryUp, IC.JumpDown, IC.JumpUp = origDown, origUp, origJumpDown, origJumpUp
	Config.StepAirFacingXZ = origStep
	cfg.instantTurn = false
	pcall(applyTurn)
	pcall(function() if S.instantGui then S.instantGui:Destroy() S.instantGui = nil S.instantButton = nil S.skillButton = nil end end)
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub loaded - RightControl to toggle", duration = 4 })

