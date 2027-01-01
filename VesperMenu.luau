-- Luau | VesperMenu.luau | Roblox "Ugc" (cell-block-b / Vesper) | Real executor
-- Menu Maclib + barre de defilement verticale + outils farm / combat / escape / deplacement.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local LP = Players.LocalPlayer

local function child(parent, name, timeout)
	if not parent then
		return nil
	end
	local existing = parent:FindFirstChild(name)
	if existing then
		return existing
	end
	local ok, inst = pcall(function()
		return parent:WaitForChild(name, timeout or 8)
	end)
	if ok then
		return inst
	end
	return parent:FindFirstChild(name)
end

local Shared = child(ReplicatedStorage, "Shared", 5)
local EconomyRemote = child(ReplicatedStorage, "PrisonEconomy", 10)
local PunchRemote = child(ReplicatedStorage, "PrisonPunch", 5)
local UtensilRemote = child(ReplicatedStorage, "PrisonUtensilUse", 5)
local BookRemote = child(ReplicatedStorage, "PrisonBookRead", 5)

local S = {
	speedOn = false,
	speedVal = 30,
	jumpOn = false,
	jumpVal = 60,
	infJump = false,
	noclip = false,
	fly = false,
	flySpeed = 70,
	autoPeel = false,
	autoRead = false,
	autoSteal = false,
	autoPresent = false,
	autoDice = false,
	autoPunch = false,
	punchRange = 10,
	autoUtil = false,
	utilRange = 10,
	autoDig = false,
	autoEscape = false,
	antiAfk = false,
	-- Auto Play (cycle complet)
	autoPlay = false,
	apJobs = true,
	apQuests = true,
	apShop = true,
	apDig = true,
	apEscape = false,
	apBribe = true,
	espGuards = false,
}

-- state of the DIG/swing counter, server expects a monotonic swing counter
local utilCounter = 0

-- etat partage de l'Auto Play (l'UI lit AP.status / AP.stats / AP.quests)
local AP = {
	status = "Pret",
	stats = {},
	quests = {},
	log = {},
	ready = false,
}

local function getChar()
	return LP.Character
end

local function getHRP()
	local c = LP.Character
	if not c then
		return nil
	end
	return c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso")
end

local function getHum()
	local c = LP.Character
	return c and c:FindFirstChildOfClass("Humanoid") or nil
end

local function tpTo(pos)
	local hrp = getHRP()
	if not hrp then
		return false
	end
	hrp.CFrame = CFrame.new(pos + Vector3.new(0, 3.5, 0))
	return true
end

local function anchorPos(inst)
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst.Position
	end
	local ok, cf = pcall(function()
		return inst:GetPivot()
	end)
	if ok and cf then
		return cf.Position
	end
	return nil
end

local function findDeep(parent, name)
	if not parent then
		return nil
	end
	return parent:FindFirstChild(name, true)
end

local function nearestTarget(range)
	local hrp = getHRP()
	if not hrp then
		return nil
	end
	local best, bestDist = nil, range
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LP then
			local c = plr.Character
			local target = c and (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("Head"))
			if target and target:IsA("BasePart") then
				local d = (target.Position - hrp.Position).Magnitude
				if d <= bestDist then
					best, bestDist = target, d
				end
			end
		end
	end
	return best, bestDist
end

local function serverNow()
	return workspace:GetAttribute("ServerClockNow") or os.time()
end

-- ============================================================
-- NOCLIP / COLLISION RESTORE
-- ============================================================
local flipped = {}

local function noclipStep()
	local c = LP.Character
	if not c then
		return
	end
	for _, d in ipairs(c:GetDescendants()) do
		if d:IsA("BasePart") and d.CanCollide then
			flipped[d] = true
			d.CanCollide = false
		end
	end
end

local function restoreCollisions()
	for part in pairs(flipped) do
		if part.Parent ~= nil then
			pcall(function()
				part.CanCollide = true
			end)
		end
	end
	table.clear(flipped)
end

RunService.Stepped:Connect(function()
	if S.noclip or S.fly then
		noclipStep()
	elseif next(flipped) ~= nil then
		restoreCollisions()
	end
end)

-- ============================================================
-- SPEED / JUMP APPLY LOOP
-- ============================================================
local applyClock = 0
RunService.Heartbeat:Connect(function(dt)
	applyClock += dt
	if applyClock < 0.25 then
		return
	end
	applyClock = 0
	local h = getHum()
	if not h then
		return
	end
	if S.speedOn then
		h.WalkSpeed = S.speedVal
	end
	if S.jumpOn then
		h.UseJumpPower = true
		h.JumpPower = S.jumpVal
	end
end)

UserInputService.JumpRequest:Connect(function()
	if not S.infJump then
		return
	end
	local hrp = getHRP()
	if not hrp then
		return
	end
	local v = hrp.AssemblyLinearVelocity
	hrp.AssemblyLinearVelocity = Vector3.new(v.X, math.max(S.jumpVal, 50), v.Z)
end)

-- ============================================================
-- FLY
-- ============================================================
local flyConn = nil

local function startFly()
	if flyConn then
		return
	end
	local h = getHum()
	if h then
		h.PlatformStand = true
	end
	flyConn = RunService.RenderStepped:Connect(function(dt)
		local hrp = getHRP()
		local cam = workspace.CurrentCamera
		if not (hrp and cam) then
			return
		end
		local look = cam.CFrame.LookVector
		look = Vector3.new(look.X, 0, look.Z)
		if look.Magnitude < 0.01 then
			look = Vector3.new(0, 0, -1)
		else
			look = look.Unit
		end
		local right = cam.CFrame.RightVector
		right = Vector3.new(right.X, 0, right.Z)
		if right.Magnitude < 0.01 then
			right = Vector3.new(1, 0, 0)
		else
			right = right.Unit
		end
		local dir = Vector3.zero
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then
			dir += look
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then
			dir -= look
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then
			dir += right
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then
			dir -= right
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
			dir += Vector3.yAxis
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
			dir -= Vector3.yAxis
		end
		if dir.Magnitude > 0.01 then
			hrp.CFrame = hrp.CFrame + dir.Unit * S.flySpeed * dt
			hrp.AssemblyLinearVelocity = Vector3.zero
		else
			hrp.AssemblyLinearVelocity = Vector3.zero
		end
	end)
end

local function stopFly()
	if flyConn then
		flyConn:Disconnect()
		flyConn = nil
	end
	local h = getHum()
	if h then
		h.PlatformStand = false
	end
end

-- ============================================================
-- TELEPORT TO CURSOR
-- ============================================================
local function tpToCursor()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local mp = UserInputService:GetMouseLocation()
	local ray = cam:ViewportPointToRay(mp.X, mp.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ch = LP.Character
	params.FilterDescendantsInstances = ch and { ch } or {}
	local result = workspace:Raycast(ray.Origin, ray.Direction * 5000, params)
	if not result then
		return
	end
	tpTo(result.Position)
end

-- ============================================================
-- PROMPTS (steal / presents / peel start / etc.)
-- ============================================================
local function runPrompt(prompt)
	local parent = prompt.Parent
	if not parent or not parent:IsA("BasePart") then
		return
	end
	tpTo(parent.Position)
	task.wait(0.3)
	if not prompt.Enabled then
		return
	end
	pcall(function()
		prompt:InputHoldBegin()
	end)
	task.wait((prompt.HoldDuration or 0) + 0.15)
	pcall(function()
		prompt:InputHoldEnd()
	end)
	task.wait(0.35)
end

local function collectPrompts(actionText, objectMatch)
	local list = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("ProximityPrompt") and d.Enabled and d.ActionText == actionText then
			if not objectMatch or tostring(d.ObjectText):find(objectMatch, 1, true) then
				table.insert(list, d)
			end
		end
	end
	return list
end

local function findPeelPrompt()
	local jobs = workspace:FindFirstChild("PrisonJobs")
	if not jobs then
		return nil
	end
	for _, c in ipairs(jobs:GetChildren()) do
		if c:GetAttribute("PeelingStation") and not c:GetAttribute("VegetableStation") then
			local board = c:FindFirstChild("CuttingBoard")
			local p = board and board:FindFirstChildOfClass("ProximityPrompt")
			if p and p.Enabled then
				return p
			end
		end
	end
	return nil
end

-- ============================================================
-- AUTO PEEL  (PrisonEconomy "PeelStart" -> PeelComplete all keys)
-- ============================================================
local peelBusy = false

local function completePeel(token)
	if peelBusy or type(token) ~= "string" then
		return
	end
	peelBusy = true
	task.spawn(function()
		local n = 5
		if Shared then
			local okCfg, cfg = pcall(require, Shared:FindFirstChild("EconomyConfig"))
			if okCfg and type(cfg) == "table" and type(cfg.Potatoes) == "number" then
				n = cfg.Potatoes
			end
		end
		task.wait(0.15)
		for i = 1, n do
			if not (S.autoPeel or S.autoPlay) then
				break
			end
			EconomyRemote:FireServer("PeelComplete", token, i)
			task.wait(0.06)
		end
		task.wait(0.35)
		EconomyRemote:FireServer("PeelCancel", token)
		peelBusy = false
	end)
end

EconomyRemote.OnClientEvent:Connect(function(text, token, a3, a4, a5, a6)
	if text == "PeelStart" then
		if S.autoPeel or S.autoPlay then
			completePeel(token)
		end
		return
	end
	if not S.autoDice then
		return
	end
	if text == "DiceStart" then
		local nextAt = a3
		task.spawn(function()
			task.wait(math.max(0, (nextAt or 0) - serverNow()) + 0.15)
			if S.autoDice then
				EconomyRemote:FireServer("DiceRoll", token)
			end
		end)
	elseif text == "DiceResult" then
		local nextAt = a5
		task.spawn(function()
			task.wait(math.max(0, (nextAt or 0) - serverNow()) + 0.15)
			if S.autoDice then
				EconomyRemote:FireServer("DiceRoll", token)
			end
		end)
	end
end)

-- auto start peel job when the station prompt is up and the job is not done
task.spawn(function()
	while true do
		task.wait(1.5)
		if S.autoPeel and not peelBusy and not LP:GetAttribute("PeelingPotatoes") and not LP:GetAttribute("PotatoJobDone") then
			local p = findPeelPrompt()
			if p then
				runPrompt(p)
				task.wait(0.5)
			end
		end
	end
end)

-- ============================================================
-- AUTO STEAL / PRESENTS
-- ============================================================
task.spawn(function()
	while true do
		task.wait(0.8)
		if (S.autoSteal or S.autoPresent) and not peelBusy and not LP:GetAttribute("PeelingPotatoes") then
			if S.autoSteal then
				for _, p in ipairs(collectPrompts("Steal")) do
					if not S.autoSteal then
						break
					end
					if p.Enabled then
						runPrompt(p)
					end
				end
			end
			if S.autoPresent then
				for _, p in ipairs(collectPrompts("Open", "present")) do
					if not S.autoPresent then
						break
					end
					if p.Enabled then
						runPrompt(p)
					end
				end
			end
		end
	end
end)

-- ============================================================
-- AUTO READ (book tool in hand)
-- ============================================================
local readCooldown = 2.5
if Shared then
	local ok, BookConfig = pcall(require, Shared:FindFirstChild("BookConfig"))
	if ok and type(BookConfig) == "table" and type(BookConfig.ReadCooldown) == "number" then
		readCooldown = BookConfig.ReadCooldown
	end
end

task.spawn(function()
	while true do
		task.wait(math.max(readCooldown, 1.5))
		if S.autoRead and BookRemote then
			local c = LP.Character
			local tool = c and c:FindFirstChildOfClass("Tool")
			if tool and tool:GetAttribute("PrisonBook") then
				BookRemote:FireServer("Use")
			end
		end
	end
end)

-- ============================================================
-- AUTO PUNCH / AUTO UTENSIL (nearest player aimbot)
-- ============================================================
local nextPunchAt = 0

RunService.Heartbeat:Connect(function()
	if not S.autoPunch then
		return
	end
	local now = os.clock()
	if now < nextPunchAt then
		return
	end
	local hrp = getHRP()
	if not hrp then
		return
	end
	local target = nearestTarget(S.punchRange)
	if not target then
		return
	end
	local dir = target.Position - hrp.Position
	if dir.Magnitude < 0.01 then
		return
	end
	nextPunchAt = now + 0.56
	PunchRemote:FireServer(dir.Unit)
end)

local nextUtilAt = 0

RunService.Heartbeat:Connect(function()
	if not S.autoUtil then
		return
	end
	local now = os.clock()
	if now < nextUtilAt then
		return
	end
	local hrp = getHRP()
	local c = LP.Character
	local tool = c and c:FindFirstChildOfClass("Tool")
	if not (hrp and tool) then
		return
	end
	local target = nearestTarget(S.utilRange)
	if not target then
		return
	end
	local dir = target.Position - hrp.Position
	if dir.Magnitude < 0.01 then
		return
	end
	nextUtilAt = now + 0.55
	utilCounter += 1
	UtensilRemote:FireServer(dir.Unit, utilCounter, nil)
end)

-- ============================================================
-- AUTO DIG (needs a dig tool in hand: Spoon / Trowel / Drill)
-- ============================================================
local function digTarget()
	local cell = workspace:FindFirstChild("Cell13", true)
	local cover = cell and cell:FindFirstChild("DigCover")
	if cover and cover:IsA("BasePart") then
		return cover
	end
	local tile = workspace:FindFirstChild("Cell13FloorTile", true)
	if tile and tile:IsA("BasePart") then
		return tile
	end
	return nil
end

task.spawn(function()
	while true do
		task.wait(0.2)
		if S.autoDig and UtensilRemote then
			local c = LP.Character
			local tool = c and c:FindFirstChildOfClass("Tool")
			local cam = workspace.CurrentCamera
			if tool and cam then
				local t = digTarget()
				if t then
					local cf = CFrame.lookAt(cam.CFrame.Position, t.Position)
					cam.CFrame = cf
					utilCounter += 1
					UtensilRemote:FireServer(cf.LookVector, utilCounter, cf.Position)
				end
			end
		end
	end
end)

-- ============================================================
-- AUTO ESCAPE (shore once the tunnel exit is open)
-- ============================================================
task.spawn(function()
	while true do
		task.wait(1)
		if S.autoEscape then
			local tunnel = workspace:FindFirstChild("PrisonEscapeTunnel")
			local shore = workspace:FindFirstChild("EscapeShore", true)
			if tunnel and shore and shore:IsA("BasePart") and tunnel:GetAttribute("ExitOpen") == true and not LP:GetAttribute("RunEnded") then
				local hrp = getHRP()
				if hrp and (hrp.Position - shore.Position).Magnitude > 8 then
					hrp.CFrame = CFrame.new(shore.Position + Vector3.new(0, 3, 0))
				end
			end
		end
	end
end)

-- ============================================================
-- ANTI AFK
-- ============================================================
LP.Idled:Connect(function()
	if not S.antiAfk then
		return
	end
	local vu = game:FindFirstChild("VirtualUser")
	if vu then
		pcall(function()
			vu:CaptureController()
			vu:ClickButton2(Vector2.new())
		end)
	end
end)

-- ============================================================
-- UI  (Maclib)
-- ============================================================
-- ============================================================
-- NETTOYAGE DES ANCIENNES FENETRES MACLIB (reload)
-- ============================================================
do
	local function isVesperGui(g)
		if not g:IsA("ScreenGui") then
			return false
		end
		if g:FindFirstChild("SectionTabSwitchers", true) then
			return true
		end
		if g:FindFirstChild("TabSwitchersScrollingFrame", true) then
			return true
		end
		if g.DisplayOrder == 2147483647 and g:FindFirstChild("Base") then
			return true
		end
		return false
	end
	local function cleanHost(host)
		if not host then
			return
		end
		for _, g in ipairs(host:GetChildren()) do
			if isVesperGui(g) then
				pcall(function()
					g:Destroy()
				end)
			end
		end
	end
	cleanHost(game:GetService("CoreGui"))
	pcall(function()
		if gethui then
			cleanHost(gethui())
		end
	end)
end

local MacLib = loadstring(game:HttpGet("https://github.com/biggaboy212/Maclib/releases/latest/download/maclib.txt"))()

local Window = MacLib:Window({
	Title = "Vesper",
	Subtitle = "Prisonn: cell-block-b",
	Size = UDim2.fromOffset(820, 560),
	DragStyle = 1,
	ShowUserInfo = true,
	Keybind = Enum.KeyCode.RightShift,
	AcrylicBlur = true,
})

Window:GlobalSetting({
	Name = "Notifications",
	Default = Window:GetNotificationsState(),
	Callback = function(bool)
		Window:SetNotificationsState(bool)
	end,
})

local Group = Window:TabGroup()

local TabAuto = Group:Tab({ Name = "Auto" })
local TabPlayer = Group:Tab({ Name = "Joueur" })
local TabMoney = Group:Tab({ Name = "Argent" })
local TabCombat = Group:Tab({ Name = "Combat" })
local TabEscape = Group:Tab({ Name = "Escape" })
local TabMisc = Group:Tab({ Name = "Divers" })

local function notify(text, life)
	Window:Notify({ Title = "Vesper", Description = text, Lifetime = life or 5 })
end

-- ---------- Joueur ----------
local secMove = TabPlayer:Section({ Side = "Left" })
secMove:Header({ Name = "Deplacement" })

secMove:Toggle({
	Name = "Vitesse custom",
	Default = false,
	Callback = function(v)
		S.speedOn = v
		local h = getHum()
		if h then
			if not v then
				h.WalkSpeed = 16
			else
				h.WalkSpeed = S.speedVal
			end
		end
	end,
}, "speedOn")

secMove:Slider({
	Name = "Vitesse",
	Default = 30,
	Minimum = 16,
	Maximum = 250,
	Precision = 0,
	Callback = function(v)
		S.speedVal = v
		if S.speedOn then
			local h = getHum()
			if h then
				h.WalkSpeed = v
			end
		end
	end,
}, "speedVal")

secMove:Toggle({
	Name = "Saut custom",
	Default = false,
	Callback = function(v)
		S.jumpOn = v
		local h = getHum()
		if h then
			if v then
				h.UseJumpPower = true
				h.JumpPower = S.jumpVal
			else
				h.JumpPower = 50
			end
		end
	end,
}, "jumpOn")

secMove:Slider({
	Name = "Hauteur de saut",
	Default = 60,
	Minimum = 50,
	Maximum = 300,
	Precision = 0,
	Callback = function(v)
		S.jumpVal = v
	end,
}, "jumpVal")

secMove:Toggle({
	Name = "Saut infini",
	Default = false,
	Callback = function(v)
		S.infJump = v
	end,
}, "infJump")

secMove:Toggle({
	Name = "Noclip",
	Default = false,
	Callback = function(v)
		S.noclip = v
	end,
}, "noclip")

secMove:Toggle({
	Name = "Fly (WASD / Espace)",
	Default = false,
	Callback = function(v)
		S.fly = v
		if v then
			startFly()
		else
			stopFly()
		end
	end,
}, "fly")

secMove:Slider({
	Name = "Vitesse fly",
	Default = 70,
	Minimum = 20,
	Maximum = 220,
	Precision = 0,
	Callback = function(v)
		S.flySpeed = v
	end,
}, "flySpeed")

local secTp = TabPlayer:Section({ Side = "Right" })
secTp:Header({ Name = "Teleport" })

secTp:Button({
	Name = "TP au curseur",
	Callback = function()
		tpToCursor()
	end,
})

secTp:Button({
	Name = "TP Cellule 13",
	Callback = function()
		local p = anchorPos(findDeep(workspace, "Cell13"))
		if p then
			tpTo(p)
		end
	end,
})

secTp:Button({
	Name = "TP Cour (Yard)",
	Callback = function()
		local p = anchorPos(findDeep(workspace, "Yard"))
		if p then
			tpTo(p)
		end
	end,
})

secTp:Button({
	Name = "TP Tunnel",
	Callback = function()
		local p = anchorPos(findDeep(workspace, "EscapeLadder"))
		if p then
			tpTo(p)
		end
	end,
})

secTp:Button({
	Name = "TP Plage",
	Callback = function()
		local s = findDeep(workspace, "EscapeShore")
		if s and s:IsA("BasePart") then
			tpTo(s.Position)
		end
	end,
})

secTp:Button({
	Name = "TP Cafeteria",
	Callback = function()
		local p = anchorPos(findDeep(workspace, "Cafeteria"))
		if p then
			tpTo(p)
		end
	end,
})

secTp:Button({
	Name = "TP Bibliotheque",
	Callback = function()
		local p = anchorPos(findDeep(workspace, "Library"))
		if p then
			tpTo(p)
		end
	end,
})

secTp:Button({
	Name = "TP Banque",
	Callback = function()
		local p = anchorPos(findDeep(workspace, "Banker"))
			or anchorPos(findDeep(workspace, "Bank"))
		if p then
			tpTo(p)
		end
	end,
})

secTp:Button({
	Name = "TP Tunnel (DigVolume)",
	Callback = function()
		local p = anchorPos(findDeep(workspace, "DigVolume"))
		if p then
			tpTo(p)
		end
	end,
})

secTp:Button({
	Name = "TP joueurs sur moi",
	Callback = function()
		local hrp = getHRP()
		if not hrp then
			return
		end
		local dest = hrp.CFrame
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LP and plr.Character then
				local root = plr.Character:FindFirstChild("HumanoidRootPart")
				if root then
					pcall(function()
						root.CFrame = dest + Vector3.new(0, 0, 4)
					end)
				end
			end
		end
		notify("Joueurs deplaces (client-side).")
	end,
})

-- ---------- Argent ----------
local secJobs = TabMoney:Section({ Side = "Left" })
secJobs:Header({ Name = "Travaux automatiques" })

secJobs:Toggle({
	Name = "Auto Peel",
	Default = false,
	Callback = function(v)
		S.autoPeel = v
		if v then
			notify("Auto Peel actif : des que PeelStart arrive, les 5 patates sont completees.")
		end
	end,
}, "autoPeel")

secJobs:Toggle({
	Name = "Auto Lecture",
	Default = false,
	Callback = function(v)
		S.autoRead = v
	end,
}, "autoRead")

secJobs:Toggle({
	Name = "Auto Vol",
	Default = false,
	Callback = function(v)
		S.autoSteal = v
	end,
}, "autoSteal")

secJobs:Toggle({
	Name = "Auto Cadeaux",
	Default = false,
	Callback = function(v)
		S.autoPresent = v
	end,
}, "autoPresent")

secJobs:Toggle({
	Name = "Auto Des",
	Default = false,
	Callback = function(v)
		S.autoDice = v
	end,
}, "autoDice")

local secStats = TabMoney:Section({ Side = "Right" })
secStats:Header({ Name = "Etat" })

secStats:Button({
	Name = "Lire l'etat",
	Callback = function()
		local cash = LP:GetAttribute("PrisonCash") or 0
		local map = workspace:GetAttribute("PrisonMapId") or "?"
		local peelDone = tostring(LP:GetAttribute("PotatoJobDone"))
		local yard = tostring(LP:GetAttribute("YardJobAvailable"))
		local lib = tostring(LP:GetAttribute("LibraryJobsDone"))
		notify(string.format("Cash: %s | Map: %s | Patates done: %s | Yard dispo: %s | Library done: %s", tostring(cash), tostring(map), peelDone, yard, lib), 8)
	end,
})

secStats:Paragraph({
	Header = "Comment ca marche",
	Body = "PeelStart debloque un token cote serveur : le script renvoie PeelComplete pour chaque patate puis PeelCancel. Le reste (vol, cadeaux) declenche les ProximityPrompts a distance par teleport.",
})

-- ---------- Combat ----------
local secFight = TabCombat:Section({ Side = "Left" })
secFight:Header({ Name = "Poings" })

secFight:Toggle({
	Name = "Auto Punch",
	Default = false,
	Callback = function(v)
		S.autoPunch = v
	end,
}, "autoPunch")

secFight:Slider({
	Name = "Portee punch",
	Default = 10,
	Minimum = 4,
	Maximum = 30,
	Precision = 0,
	Callback = function(v)
		S.punchRange = v
	end,
}, "punchRange")

local secTool = TabCombat:Section({ Side = "Right" })
secTool:Header({ Name = "Outil" })

secTool:Toggle({
	Name = "Auto Outil",
	Default = false,
	Callback = function(v)
		S.autoUtil = v
	end,
}, "autoUtil")

secTool:Slider({
	Name = "Portee outil",
	Default = 10,
	Minimum = 4,
	Maximum = 25,
	Precision = 0,
	Callback = function(v)
		S.utilRange = v
	end,
}, "utilRange")

secTool:Paragraph({
	Header = "Notes",
	Body = "Auto Punch envoie la direction vers la cible sur PrisonPunch (cooldown 0.55s). Auto Outil fait pareil sur PrisonUtensilUse, outil en main.",
})

-- ---------- Escape ----------
local secTunnel = TabEscape:Section({ Side = "Left" })
secTunnel:Header({ Name = "Tunnel" })

secTunnel:Toggle({
	Name = "Auto Dig",
	Default = false,
	Callback = function(v)
		S.autoDig = v
	end,
}, "autoDig")

secTunnel:Button({
	Name = "Statut tunnel",
	Callback = function()
		local tunnel = workspace:FindFirstChild("PrisonEscapeTunnel")
		local parts = {}
		if tunnel then
			for _, k in ipairs({ "Ready", "ExitOpen", "RemovedCubicStuds" }) do
				table.insert(parts, k .. "=" .. tostring(tunnel:GetAttribute(k)))
			end
		else
			table.insert(parts, "tunnel absent")
		end
		table.insert(parts, "EscapeReady=" .. tostring(LP:GetAttribute("EscapeReady")))
		notify(table.concat(parts, " | "), 8)
	end,
})

local secExit = TabEscape:Section({ Side = "Right" })
secExit:Header({ Name = "Sortie" })

secExit:Toggle({
	Name = "Auto Escape",
	Default = false,
	Callback = function(v)
		S.autoEscape = v
	end,
}, "autoEscape")

secExit:Button({
	Name = "TP Cellule 13",
	Callback = function()
		local p = anchorPos(findDeep(workspace, "Cell13"))
		if p then
			tpTo(p)
		end
	end,
})

secExit:Button({
	Name = "TP Tunnel",
	Callback = function()
		local p = anchorPos(findDeep(workspace, "EscapeLadder"))
		if p then
			tpTo(p)
		end
	end,
})

secExit:Button({
	Name = "TP Plage",
	Callback = function()
		local s = findDeep(workspace, "EscapeShore")
		if s and s:IsA("BasePart") then
			tpTo(s.Position)
		end
	end,
})

secExit:Paragraph({
	Header = "Sequence d'escape",
	Body = "Cellule 13 : vider le lavabo (Unscrew), creuser le DigCover avec un outil, descendre par l'echelle du tunnel, sortir et rejoindre EscapeShore. Auto escape se declenche quand ExitOpen passe a true.",
})

-- ---------- Divers ----------
local secMisc = TabMisc:Section({ Side = "Left" })
secMisc:Header({ Name = "Client" })

secMisc:Toggle({
	Name = "Anti-AFK",
	Default = false,
	Callback = function(v)
		S.antiAfk = v
	end,
}, "antiAfk")

secMisc:Button({
	Name = "Recapitulatif",
	Callback = function()
		notify(string.format("Joueur: %s | Cash: %s | Map: %s | Jobs: peel=%s yard=%s", LP.DisplayName, tostring(LP:GetAttribute("PrisonCash")), tostring(workspace:GetAttribute("PrisonMapId")), tostring(LP:GetAttribute("PotatoJobDone")), tostring(LP:GetAttribute("YardJobAvailable"))), 8)
	end,
})

secMisc:Paragraph({
	Header = "Raccourci",
	Body = "RightShift ouvre / ferme la fenetre. La barre a droite de chaque onglet fait defiler le contenu.",
})

-- ---------- Auto Play ----------
local secAuto = TabAuto:Section({ Side = "Left" })
secAuto:Header({ Name = "Auto Play" })

secAuto:Toggle({
	Name = "Auto Play complet",
	Default = false,
	Callback = function(v)
		S.autoPlay = v
		if v then
			notify("Auto Play ON : jobs, quetes, achats, dig, anti-soupcon...", 7)
		else
			notify("Auto Play OFF.", 4)
		end
	end,
}, "apMaster")

secAuto:Toggle({
	Name = "Jobs livre + peel",
	Default = true,
	Callback = function(v)
		S.apJobs = v
	end,
}, "apJobs")

secAuto:Toggle({
	Name = "Quetes auto",
	Default = true,
	Callback = function(v)
		S.apQuests = v
	end,
}, "apQuests")

secAuto:Toggle({
	Name = "Anti-soupcon (bribe)",
	Default = true,
	Callback = function(v)
		S.apBribe = v
	end,
}, "apBribe")

secAuto:Toggle({
	Name = "Achat auto",
	Default = true,
	Callback = function(v)
		S.apShop = v
	end,
}, "apShop")

secAuto:Toggle({
	Name = "Creusage auto",
	Default = true,
	Callback = function(v)
		S.apDig = v
	end,
}, "apDig")

secAuto:Toggle({
	Name = "Escape auto",
	Default = false,
	Callback = function(v)
		S.apEscape = v
	end,
}, "apEscape")

secAuto:Toggle({
	Name = "ESP Police",
	Default = false,
	Callback = function(v)
		S.espGuards = v
		if v then
			notify("ESP police active : contours rouges + distance.", 5)
		end
	end,
}, "espGuards")

local secAutoInfo = TabAuto:Section({ Side = "Right" })
secAutoInfo:Header({ Name = "Controle" })

secAutoInfo:Button({
	Name = "Statut Auto Play",
	Callback = function()
		local cash = LP:GetAttribute("PrisonCash") or 0
		local susp = math.floor(LP:GetAttribute("Suspicion") or 0)
		local st = AP.stats or {}
		local qtxt = {}
		for _, q in ipairs(AP.quests or {}) do
			qtxt[#qtxt + 1] = string.format("%s %d/%d%s", tostring(q.Id), q.Progress or 0, q.Target or 0, q.Claimed and " ok" or "")
		end
		notify(string.format(
			"%s | $%s | Susp %s | Livres:%s Peel:%s Achats:%s Dig:%s Bribes:%s | %s",
			tostring(AP.status),
			tostring(cash),
			tostring(susp),
			tostring(st.books or 0),
			tostring(st.peel or 0),
			tostring(st.buys or 0),
			tostring(st.digs or 0),
			tostring(st.bribes or 0),
			#qtxt > 0 and table.concat(qtxt, " ; ") or "quetes?"
		), 12)
	end,
})

secAutoInfo:Button({
	Name = "Faire un livre",
	Callback = function()
		if AP.bookNow then
			task.spawn(function()
				local r = AP.bookNow()
				notify("Livre : " .. tostring(r), 7)
			end)
		else
			notify("Auto Play pas encore charge.", 4)
		end
	end,
})

secAutoInfo:Button({
	Name = "Claim quetes",
	Callback = function()
		if AP.questNow then
			task.spawn(function()
				local r = AP.questNow()
				notify("Quetes : " .. tostring(r), 7)
			end)
		end
	end,
})

secAutoInfo:Button({
	Name = "Acheter (shop)",
	Callback = function()
		if AP.shopNow then
			task.spawn(function()
				local r = AP.shopNow()
				notify("Shop : " .. tostring(r), 7)
			end)
		end
	end,
})

secAutoInfo:Button({
	Name = "Creuser 20s",
	Callback = function()
		if AP.digNow then
			task.spawn(function()
				local r = AP.digNow(20)
				notify("Dig : " .. tostring(r), 7)
			end)
		end
	end,
})

secAutoInfo:Button({
	Name = "Bribe un garde",
	Callback = function()
		if AP.bribeNow then
			task.spawn(function()
				local r = AP.bribeNow()
				notify("Bribe : " .. tostring(r), 7)
			end)
		end
	end,
})

secAutoInfo:Paragraph({
	Header = "Cycle automatique",
	Body = "1) Livre de la bibliotheque (livraison au clerk, $13 x3) + peel patates. 2) Claim des quetes journalieres. 3) Bribe un garde si la suspicion monte. 4) Shop OJ : cuillere, truelle, perceuse, soin... 5) Creuse le tunnel Cellule 13. 6) Option : escape vers la plage. ESP police en option.",
})

-- ============================================================
-- SCROLL BAR  (visible, draggable)
-- ============================================================
local function getHudRoot()
	local ok, hui = pcall(function()
		return gethui and gethui() or nil
	end)
	local parent = ok and hui or nil
	if not parent then
		parent = game:GetService("CoreGui")
	end
	for _, g in ipairs(parent:GetChildren()) do
		if g:IsA("ScreenGui") and g.DisplayOrder == 2147483647 then
			return g
		end
	end
	return nil
end

local function attachScrollBar(scrolling)
	if scrolling:GetAttribute("VesperBar") then
		return
	end
	scrolling:SetAttribute("VesperBar", true)
	scrolling.ScrollBarThickness = 0
	scrolling.ScrollingEnabled = true

	local host = scrolling.Parent
	if not host then
		return
	end

	local track = Instance.new("Frame")
	track.Name = "VesperTrack"
	track.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	track.BackgroundTransparency = 0.78
	track.BorderSizePixel = 0
	track.AnchorPoint = Vector2.new(1, 0)
	track.Position = UDim2.new(1, -3, 0, 8)
	track.Size = UDim2.new(0, 7, 1, -16)
	track.ZIndex = 200
	track.Active = true

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track

	local thumb = Instance.new("Frame")
	thumb.Name = "VesperThumb"
	thumb.AnchorPoint = Vector2.new(0.5, 0)
	thumb.Position = UDim2.new(0.5, 0, 0, 0)
	thumb.Size = UDim2.new(1, 0, 0.25, 0)
	thumb.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	thumb.BackgroundTransparency = 0.15
	thumb.BorderSizePixel = 0
	thumb.ZIndex = 201
	thumb.Active = true

	local thumbCorner = Instance.new("UICorner")
	thumbCorner.CornerRadius = UDim.new(1, 0)
	thumbCorner.Parent = thumb

	thumb.Parent = track
	track.Parent = host

	local function refresh()
		local win = scrolling.AbsoluteWindowSize.Y
		local canvas = scrolling.AbsoluteCanvasSize.Y
		if canvas <= 0 or win <= 0 then
			return
		end
		local maxScroll = math.max(1, canvas - win)
		local frac = math.clamp(win / canvas, 0.08, 1)
		thumb.Size = UDim2.new(1, 0, frac, 0)
		local usable = math.max(1, track.AbsoluteSize.Y - thumb.AbsoluteSize.Y)
		local y = math.clamp(scrolling.CanvasPosition.Y / maxScroll, 0, 1)
		thumb.Position = UDim2.new(0.5, 0, 0, usable * y)
	end

	scrolling:GetPropertyChangedSignal("CanvasPosition"):Connect(refresh)
	scrolling:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(refresh)
	scrolling:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)

	local dragging = false
	local grabOffset = 0

	thumb.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			grabOffset = input.Position.Y - thumb.AbsolutePosition.Y
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local trackTop = track.AbsolutePosition.Y
		local usable = math.max(1, track.AbsoluteSize.Y - thumb.AbsoluteSize.Y)
		local rel = math.clamp((input.Position.Y - trackTop - grabOffset) / usable, 0, 1)
		local maxScroll = math.max(0, scrolling.AbsoluteCanvasSize.Y - scrolling.AbsoluteWindowSize.Y)
		scrolling.CanvasPosition = Vector2.new(scrolling.CanvasPosition.X, rel * maxScroll)
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	task.spawn(function()
		while track.Parent do
			refresh()
			task.wait(0.2)
		end
	end)
end

task.spawn(function()
	while true do
		local gui = getHudRoot()
		if gui then
			for _, d in ipairs(gui:GetDescendants()) do
				if d:IsA("ScrollingFrame") and d.Name == "ElementsScrolling" then
					attachScrollBar(d)
				end
			end
		end
		task.wait(0.4)
	end
end)

-- selection de l'onglet "Joueur" au demarrage (les onglets Maclib se selectionnent par clic)
task.spawn(function()
	task.wait(0.6)
	for _ = 1, 30 do
		local gui = getHudRoot()
		if gui then
			local frame = gui:FindFirstChild("TabSwitchersScrollingFrame", true)
			local already = false
			for _, d in ipairs(gui:GetDescendants()) do
				if d:IsA("TextLabel") and d.Text == "Deplacement" then
					already = true
					break
				end
			end
			if frame and not already then
				for _, btn in ipairs(frame:GetDescendants()) do
					if btn:IsA("TextButton") then
						local match = false
						for _, d in ipairs(btn:GetDescendants()) do
							if d:IsA("TextLabel") and d.Text == "Joueur" then
								match = true
								break
							end
						end
						if match then
							local ok, conns = pcall(getconnections, btn.MouseButton1Click)
							if ok and conns then
								for _, c in ipairs(conns) do
									if type(c.Function) == "function" then
										pcall(c.Function)
									end
								end
							end
							break
						end
					end
				end
			end
			if already then
				break
			end
		end
		task.wait(0.3)
	end
end)

notify("Vesper charge. RightShift pour ouvrir / fermer.", 6)

-- ############################################################
-- #                                                          #
-- #   AUTO PLAY ENGINE  (jobs -> quetes -> bribe -> shop     #
-- #                      -> dig -> escape)  +  ESP police    #
-- #                                                          #
-- ############################################################
do
	local CollectionService = game:GetService("CollectionService")

	local questRemotes = ReplicatedStorage:FindFirstChild("DailyQuestRemotes")

	-- etat du shop OJ (token serveur + sequence d'achat)
	local shopState = { token = nil, seq = 0, purchaseAt = 0, lastSeq = nil, lastOk = nil }

	EconomyRemote.OnClientEvent:Connect(function(text, token, a3, a4)
		if text == "Shop" then
			shopState.token = token
		elseif text == "Purchase" then
			shopState.lastSeq = a3
			shopState.lastOk = a4
			shopState.purchaseAt = os.clock()
		end
	end)

	local function apLog(msg)
		AP.status = msg
		table.insert(AP.log, 1, msg)
		if #AP.log > 24 then
			table.remove(AP.log)
		end
	end

	-- ---------- posture / camera / prompts ----------
	local function apStandUp()
		local hum = getHum()
		if hum and hum.Sit then
			hum.Sit = false
			pcall(function()
				hum:ChangeState(Enum.HumanoidStateType.Jumping)
			end)
			task.wait(0.35)
		end
	end

	local function promptWorldPos(p)
		local inst = p and p.Parent
		if not inst then
			return nil
		end
		if inst:IsA("BasePart") then
			return inst.Position
		end
		local ok, wp = pcall(function()
			return inst.WorldPosition
		end)
		if ok and typeof(wp) == "Vector3" then
			return wp
		end
		local ok2, cf = pcall(function()
			return inst:GetPivot()
		end)
		if ok2 and cf then
			return cf.Position
		end
		return nil
	end

	local function camPoint(target, standPos)
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		cam.CameraType = Enum.CameraType.Scriptable
		local eye = standPos + Vector3.new(0, 1.3, 0.6)
		cam.CFrame = CFrame.lookAt(eye, target)
	end

	local function camRestore()
		local cam = workspace.CurrentCamera
		if cam and cam.CameraType == Enum.CameraType.Scriptable then
			cam.CameraType = Enum.CameraType.Custom
		end
	end

	-- Teleporte devant un prompt, le regarde, attend qu'il soit actif, le declenche.
	local function apUsePrompt(p, opts)
		opts = opts or {}
		if not p or not p.Parent then
			return false, "prompt introuvable"
		end
		local pos = promptWorldPos(p)
		local hrp = getHRP()
		if not pos or not hrp then
			return false, "position introuvable"
		end
		apStandUp()
		local back = opts.back or 3.0
		local stand = pos + Vector3.new(0, 0.5, back)
		pcall(function()
			hrp.CFrame = CFrame.new(stand)
		end)
		camPoint(pos, stand)
		local deadline = os.clock() + (opts.enableWait or 2.2)
		while os.clock() < deadline do
			if p.Enabled then
				break
			end
			task.wait(0.1)
		end
		if not p.Enabled then
			camRestore()
			return false, "prompt desactive"
		end
		task.wait(0.12)
		local ok = pcall(function()
			if typeof(fireproximityprompt) == "function" then
				fireproximityprompt(p)
			else
				p:InputHoldBegin()
				task.wait(0.12)
				p:InputHoldEnd()
			end
		end)
		task.wait(opts.after or 0.5)
		camRestore()
		return ok
	end

	-- ---------- BIBLIOTHEQUE (livre demande -> clerk) ----------
	local function isBookTool(t)
		return t and t:IsA("Tool")
			and (t:GetAttribute("PrisonBook") == true or tostring(t.Name):find("Book", 1, true) ~= nil)
	end

	local function findBookPrompt()
		local num = LP:GetAttribute("LibraryJobBook")
		if type(num) ~= "number" then
			return nil
		end
		local want = "#" .. string.format("%03d", num)
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("ProximityPrompt") and tostring(d.ObjectText):find(want, 1, true) then
				return d
			end
		end
		return nil
	end

	local function findClerkPrompt()
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("ProximityPrompt") and tostring(d.ActionText):find("Deliver", 1, true) then
				return d
			end
		end
		return nil
	end

	local function apLibrary()
		local done = LP:GetAttribute("LibraryJobsDone") or 0
		if done >= 3 then
			return "limite 3 livres/jour atteinte"
		end
		local bp = findBookPrompt()
		if not bp then
			return "livre demande introuvable"
		end
		local fired, why = apUsePrompt(bp, { after = 0.35 })
		if not fired then
			return "pickup: " .. tostring(why)
		end
		-- le serveur met StealingBook puis donne le Tool "Book #xxx" dans le sac
		local got = false
		local dl = os.clock() + 7
		while os.clock() < dl do
			local ch = LP.Character
			local tool = ch and ch:FindFirstChildOfClass("Tool")
			if isBookTool(tool) then
				got = true
				break
			end
			local backpack = LP:FindFirstChild("Backpack")
			if backpack then
				for _, t in ipairs(backpack:GetChildren()) do
					if isBookTool(t) then
						got = true
						break
					end
				end
			end
			if got then
				break
			end
			task.wait(0.2)
		end
		if not got then
			return "livre non recupere (assis? distance?)"
		end
		task.wait(0.5)
		local clerk = findClerkPrompt()
		if not clerk then
			return "clerk introuvable"
		end
		local before = LP:GetAttribute("LibraryJobsDone") or 0
		local f2, w2 = apUsePrompt(clerk, { after = 1.0, back = 2.6 })
		if not f2 then
			return "livraison: " .. tostring(w2)
		end
		local dl2 = os.clock() + 6
		while os.clock() < dl2 do
			if (LP:GetAttribute("LibraryJobsDone") or 0) > before then
				return "livre livree (+$13)"
			end
			task.wait(0.25)
		end
		return "livraison sans confirmation"
	end

	-- ---------- PEEL PATATES ----------
	local function findPeelAny()
		local jobs = workspace:FindFirstChild("PrisonJobs")
		if not jobs then
			return nil
		end
		for _, station in ipairs(jobs:GetChildren()) do
			if station:GetAttribute("PeelingStation") and not station:GetAttribute("VegetableStation") then
				local board = station:FindFirstChild("CuttingBoard")
				local p = board and board:FindFirstChildOfClass("ProximityPrompt")
				if p then
					return p
				end
			end
		end
		return nil
	end

	local function apPeel()
		if LP:GetAttribute("PotatoJobDone") == true then
			return "deja fait"
		end
		if peelBusy or LP:GetAttribute("PeelingPotatoes") then
			return "en cours"
		end
		local p = findPeelAny()
		if not p then
			return "station peel introuvable"
		end
		local fired, why = apUsePrompt(p, { after = 0.6, back = 2.6 })
		if not fired then
			return "prompt peel: " .. tostring(why)
		end
		local dl = os.clock() + 12
		while os.clock() < dl and not peelBusy and not LP:GetAttribute("PeelingPotatoes") do
			task.wait(0.15)
		end
		if not peelBusy and not LP:GetAttribute("PeelingPotatoes") then
			return "peel non demarre"
		end
		local dl2 = os.clock() + 12
		while os.clock() < dl2 and (peelBusy or LP:GetAttribute("PeelingPotatoes")) do
			task.wait(0.2)
		end
		task.wait(0.4)
		return "patates pelees"
	end

	-- ---------- QUETES JOURNALIERES ----------
	local function apQuests()
		if not questRemotes then
			return "pas de DailyQuestRemotes"
		end
		local req = questRemotes:FindFirstChild("Request")
		if not req then
			return "pas de Request"
		end
		local ok, snap = pcall(function()
			return req:InvokeServer("Snapshot")
		end)
		if not ok or type(snap) ~= "table" or type(snap.Quests) ~= "table" then
			return "snapshot refuse"
		end
		AP.quests = snap.Quests
		local n = 0
		for _, q in ipairs(snap.Quests) do
			if not q.Claimed and (q.Progress or 0) >= (q.Target or 1) then
				local cok, res = pcall(function()
					return req:InvokeServer("Claim", q.Id)
				end)
				if cok and type(res) == "table" and res.Code ~= "Busy" then
					n += 1
				end
				task.wait(0.45)
			end
		end
		local ok2, snap2 = pcall(function()
			return req:InvokeServer("Snapshot")
		end)
		if ok2 and type(snap2) == "table" and type(snap2.Quests) == "table" then
			AP.quests = snap2.Quests
		end
		return n > 0 and (n .. " quete(s) reclamee(s)") or "rien a reclamer"
	end

	-- ---------- BRIBE GARDE (anti-soupcon) ----------
	local function apBribe()
		local susp = LP:GetAttribute("Suspicion") or 0
		if susp < 15 then
			return "suspicion basse"
		end
		local cash = LP:GetAttribute("PrisonCash") or 0
		local cost = 25
		pcall(function()
			local CCP = require(Shared:FindFirstChild("ClassCashPerks"))
			if CCP and CCP.guardTerms then
				cost = CCP.guardTerms(LP) or cost
			end
		end)
		if cash < cost then
			return "pas assez pour bribe ($" .. tostring(cost) .. ")"
		end
		local hrp = getHRP()
		local best, bestD
		local pop = workspace:FindFirstChild("PrisonPopulation")
		if pop and hrp then
			for _, m in ipairs(pop:GetChildren()) do
				local r = m:FindFirstChild("HumanoidRootPart")
				local hum = m:FindFirstChildOfClass("Humanoid")
				if r and hum and hum.Health > 0 and (m.Name:match("^Guard") or m.Name:find("Police")) then
					local d = (r.Position - hrp.Position).Magnitude
					if d < 45 and (not bestD or d < bestD) then
						best, bestD = r, d
					end
				end
			end
		end
		if not best then
			return "aucun garde proche"
		end
		if bestD > 7 then
			pcall(function()
				hrp.CFrame = CFrame.new(best.Position + Vector3.new(0, 0.5, 3))
			end)
			task.wait(0.6)
		end
		pcall(function()
			EconomyRemote:FireServer("BribeGuard", best)
		end)
		AP.stats.bribes = (AP.stats.bribes or 0) + 1
		task.wait(1.0)
		return "garde bribe ($" .. tostring(cost) .. ")"
	end

	-- ---------- SHOP OJ ----------
	local function findShopPrompt()
		for _, m in ipairs(CollectionService:GetTagged("PrisonAmbientNPC")) do
			local h = m:FindFirstChild("HumanoidRootPart")
			local p = h and h:FindFirstChild("OJCashShop", true)
			if p then
				return p
			end
		end
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("ProximityPrompt") and d.Name == "OJCashShop" then
				return d
			end
		end
		return nil
	end

	local function apShopOpen()
		local p = findShopPrompt()
		if not p then
			return false
		end
		shopState.token = nil
		local fired = apUsePrompt(p, { after = 0.3, enableWait = 2.5, back = 2.4 })
		if not fired then
			return false
		end
		local dl = os.clock() + 4
		while os.clock() < dl and not shopState.token do
			task.wait(0.1)
		end
		return shopState.token ~= nil
	end

	local function apBuy(id)
		if not shopState.token then
			return false, "pas de token shop"
		end
		local EC
		pcall(function()
			EC = require(Shared:FindFirstChild("EconomyConfig"))
		end)
		local kind = id
		if EC and EC.itemForMap then
			local ok, mapped = pcall(function()
				return EC.itemForMap(id, workspace:GetAttribute("PrisonMapId"))
			end)
			if ok and mapped ~= nil then
				kind = mapped
			end
		end
		shopState.seq += 1
		local mySeq = shopState.seq
		local before = shopState.purchaseAt
		pcall(function()
			EconomyRemote:FireServer("Buy", shopState.token, mySeq, kind)
		end)
		local dl = os.clock() + 6
		while os.clock() < dl do
			if shopState.purchaseAt > before and shopState.lastSeq == mySeq then
				return shopState.lastOk == true
			end
			task.wait(0.1)
		end
		return false, "timeout achat"
	end

	local function apFindTool(patterns)
		local ch = LP.Character
		local bp = LP:FindFirstChild("Backpack")
		for _, container in ipairs({ ch, bp }) do
			if container then
				for _, t in ipairs(container:GetChildren()) do
					if t:IsA("Tool") then
						local n = t.Name:lower()
						for _, pat in ipairs(patterns) do
							if n:find(pat, 1, true) then
								return t
							end
						end
					end
				end
			end
		end
		return nil
	end

	local function apDigTool()
		local best, rank
		local function scan(container)
			if not container then
				return
			end
			for _, t in ipairs(container:GetChildren()) do
				if t:IsA("Tool") then
					local n = t.Name:lower()
					local r = (n:find("drill", 1, true) and 3)
						or (n:find("trowel", 1, true) and 2)
						or (n:find("spoon", 1, true) and 1)
					if r and (not rank or r > rank) then
						best, rank = t, r
					end
				end
			end
		end
		scan(LP.Character)
		scan(LP:FindFirstChild("Backpack"))
		return best, rank or 0
	end

	local function apShopRun()
		if not apShopOpen() then
			return "ouverture du shop impossible"
		end
		local EC
		pcall(function()
			EC = require(Shared:FindFirstChild("EconomyConfig"))
		end)
		if not EC then
			return "EconomyConfig introuvable"
		end
		local catalog = {}
		pcall(function()
			catalog = EC.catalogForMap(workspace:GetAttribute("PrisonMapId")) or {}
		end)
		local price = {}
		for _, it in ipairs(catalog) do
			local p = it.Price
			if EC.shopPrice then
				local ok, sp = pcall(function()
					return EC.shopPrice(LP, it.Price)
				end)
				if ok and type(sp) == "number" then
					p = sp
				end
			end
			price[it.Id] = p
		end
		local buys = 0
		local function cash()
			return LP:GetAttribute("PrisonCash") or 0
		end
		local function tryBuy(id, needed)
			if buys >= 4 then
				return
			end
			if needed ~= nil and not needed() then
				return
			end
			local pr = price[id]
			if type(pr) ~= "number" or cash() < pr then
				return
			end
			local ok = apBuy(id)
			if ok then
				buys += 1
				AP.stats.buys = (AP.stats.buys or 0) + 1
				apLog("Achat: " .. id)
				task.wait(0.5)
			end
		end
		-- soin si vie basse
		tryBuy("HealingKit", function()
			return (getHum() and getHum().Health or 100) < 60
		end)
		-- tournevis (objectif OJ + vis des toilettes de la cellule)
		if not apFindTool({ "screwdriver", "tournevis" }) then
			tryBuy("Screwdriver")
		end
		-- outils de dig progressifs
		local _, rank = apDigTool()
		if rank < 1 then
			tryBuy("Spoon")
		end
		local _, rank2 = apDigTool()
		if rank2 < 2 then
			tryBuy("Trowel")
		end
		local _, rank3 = apDigTool()
		if rank3 < 3 then
			tryBuy("Drill")
		end
		-- acces garde / sciage si pas deja possedes
		if not apFindTool({ "keycard", "key card" }) then
			tryBuy("Keycard")
		end
		if not apFindTool({ "saw" }) then
			tryBuy("Saw")
		end
		return buys > 0 and (buys .. " achat(s)") or "rien a acheter"
	end

	-- ---------- DIG / TUNNEL ----------
	local function apUnscrew()
		-- equiper le tournevis si on le possede (vis des toilettes Cellule 13)
		local sd = apFindTool({ "screwdriver", "tournevis" })
		if sd then
			pcall(function()
				getHum():EquipTool(sd)
			end)
			task.wait(0.4)
		end
		for _ = 1, 6 do
			local p
			for _, d in ipairs(workspace:GetDescendants()) do
				if d:IsA("ProximityPrompt") and tostring(d.ActionText):find("Unscrew", 1, true) then
					p = d
					break
				end
			end
			if not p then
				break
			end
			apUsePrompt(p, { after = 0.9, enableWait = 1.6, back = 2.2 })
			task.wait(0.5)
		end
	end

	local function apDig(seconds)
		local tool = apDigTool()
		if not tool then
			return "pas d'outil de dig (achete une cuillere)"
		end
		local hum = getHum()
		if tool.Parent ~= LP.Character then
			pcall(function()
				hum:EquipTool(tool)
			end)
			task.wait(0.7)
		end
		local cover = digTarget()
		if not cover then
			apUnscrew()
			task.wait(1.0)
			cover = digTarget()
		end
		if not cover then
			return "DigCover introuvable"
		end
		local hrp = getHRP()
		if hrp then
			pcall(function()
				hrp.CFrame = CFrame.new(cover.Position + Vector3.new(0, 1.4, 2.4))
			end)
			task.wait(0.4)
		end
		local deadline = os.clock() + seconds
		local swings = 0
		while os.clock() < deadline and S.autoPlay do
			local t = apDigTool()
			if not t then
				break
			end
			if t.Parent ~= LP.Character then
				pcall(function()
					hum:EquipTool(t)
				end)
				task.wait(0.4)
			end
			local target = digTarget() or cover
			local cam = workspace.CurrentCamera
			if target and cam and UtensilRemote then
				local cf = CFrame.lookAt(cam.CFrame.Position, target.Position)
				utilCounter += 1
				pcall(function()
					UtensilRemote:FireServer(cf.LookVector, utilCounter, cf.Position)
				end)
				swings += 1
			end
			task.wait(0.3)
		end
		return swings .. " coups de pioche"
	end

	-- ---------- ESP POLICE ----------
	local espItems = {}

	local function espClear()
		for m, e in pairs(espItems) do
			pcall(function()
				if e.hl then
					e.hl:Destroy()
				end
				if e.bb then
					e.bb:Destroy()
				end
			end)
			espItems[m] = nil
		end
	end

	local function isGuardModel(m)
		if not m:IsA("Model") then
			return false
		end
		local hum = m:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then
			return false
		end
		local n = m.Name
		return n:match("^Guard") ~= nil or n:find("Officer") ~= nil or n:find("Police") ~= nil
	end

	local function espAttach(m)
		local hl = Instance.new("Highlight")
		hl.Name = "VesperGuardESP"
		hl.FillColor = Color3.fromRGB(255, 40, 40)
		hl.FillTransparency = 0.45
		hl.OutlineColor = Color3.fromRGB(255, 220, 90)
		hl.OutlineTransparency = 0
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Parent = m

		local head = m:FindFirstChild("Head") or m:FindFirstChild("HumanoidRootPart")
		local bb = Instance.new("BillboardGui")
		bb.Name = "VesperGuardLabel"
		bb.AlwaysOnTop = true
		bb.Size = UDim2.fromOffset(130, 30)
		bb.StudsOffset = Vector3.new(0, 2.8, 0)
		bb.Adornee = head
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.TextColor3 = Color3.fromRGB(255, 95, 95)
		lbl.TextStrokeTransparency = 0.25
		lbl.Text = "POLICE"
		lbl.Parent = bb
		bb.Parent = head or m

		espItems[m] = { hl = hl, bb = bb, label = lbl }
	end

	task.spawn(function()
		while true do
			task.wait(0.7)
			if not S.espGuards then
				if next(espItems) ~= nil then
					espClear()
				end
			else
				local hrp = getHRP()
				local seen = {}
				local pop = workspace:FindFirstChild("PrisonPopulation")
				if pop then
					for _, m in ipairs(pop:GetChildren()) do
						if isGuardModel(m) then
							seen[m] = true
						end
					end
				end
				-- les gardes sont aussi tagues PrisonAmbientNPC
				for _, m in ipairs(CollectionService:GetTagged("PrisonAmbientNPC")) do
					if isGuardModel(m) then
						seen[m] = true
					end
				end
				for m in pairs(seen) do
					if not espItems[m] then
						pcall(espAttach, m)
					end
				end
				for m, e in pairs(espItems) do
					if not seen[m] or not m.Parent then
						pcall(function()
							if e.hl then
								e.hl:Destroy()
							end
							if e.bb then
								e.bb:Destroy()
							end
						end)
						espItems[m] = nil
					else
						local root = m:FindFirstChild("HumanoidRootPart")
						local dist = (hrp and root) and math.floor((root.Position - hrp.Position).Magnitude) or -1
						if e.label then
							e.label.Text = dist >= 0 and ("POLICE  " .. dist .. "m") or "POLICE"
						end
					end
				end
			end
		end
	end)

	-- ---------- CYCLE PRINCIPAL ----------
	local function apCycle()
		local waited = 0
		while S.autoPlay and waited < 20 do
			local ch = LP.Character
			local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if hrp and hum and hum.Health > 0 then
				break
			end
			task.wait(0.5)
			waited += 0.5
		end
		if not S.autoPlay then
			return
		end

		if LP:GetAttribute("RunEnded") or LP:GetAttribute("DeathPresented") then
			apLog("Run termine / mort - en attente du prochain run...")
			task.wait(4)
			return
		end

		-- 1) JOBS : livre bibliotheque puis peel
		if S.apJobs then
			apStandUp()
			local books = 0
			while S.autoPlay and S.apJobs and books < 2 do
				if (LP:GetAttribute("LibraryJobsDone") or 0) >= 3 then
					break
				end
				local r = apLibrary()
				if r and r:find("livree", 1, true) then
					books += 1
					AP.stats.books = (AP.stats.books or 0) + 1
					apLog("Livre livre (+$13)")
				else
					apLog("Livre: " .. tostring(r))
					break
				end
				task.wait(0.7)
			end

			if S.autoPlay and S.apJobs and LP:GetAttribute("PotatoJobDone") ~= true then
				local r = apPeel()
				if r == "patates pelees" then
					AP.stats.peel = (AP.stats.peel or 0) + 1
				end
				apLog("Peel: " .. tostring(r))
			end
		end

		-- 2) QUETES
		if S.autoPlay and S.apQuests then
			local r = apQuests()
			apLog("Quetes: " .. tostring(r))
		end

		-- 3) ANTI-SOUPCON : bribe le garde le plus proche
		if S.autoPlay and S.apBribe then
			local susp = LP:GetAttribute("Suspicion") or 0
			if susp >= 25 then
				local r = apBribe()
				apLog("Bribe: " .. tostring(r))
			end
		end

		-- 4) SHOP
		if S.autoPlay and S.apShop then
			local cash = LP:GetAttribute("PrisonCash") or 0
			local _, rank = apDigTool()
			local lowHp = (getHum() and getHum().Health or 100) < 60
			local hasScrewdriver = apFindTool({ "screwdriver", "tournevis" }) ~= nil
			local needScrewdriver = not hasScrewdriver and cash >= 25
			if cash >= 5 and (rank < 1 or lowHp or needScrewdriver or cash >= 80) then
				local r = apShopRun()
				apLog("Shop: " .. tostring(r))
			end
		end

		-- 5) DIG
		if S.autoPlay and S.apDig then
			local _, rank = apDigTool()
			if rank >= 1 then
				apLog("Creusage du tunnel Cellule 13...")
				local r = apDig(20)
				AP.stats.digs = (AP.stats.digs or 0) + 1
				apLog("Dig: " .. tostring(r))
				if S.apQuests then
					task.wait(0.4)
					pcall(apQuests)
				end
			else
				apLog("Dig: aucun outil - passage au shop")
			end
		end

		-- 6) ESCAPE (optionnel)
		if S.autoPlay and S.apEscape then
			local tunnel = workspace:FindFirstChild("PrisonEscapeTunnel")
			local shore = workspace:FindFirstChild("EscapeShore", true)
			if tunnel and shore and tunnel:GetAttribute("ExitOpen") == true then
				local hrp = getHRP()
				if hrp then
					apLog("ESCAPE ! Teleport vers la plage...")
					pcall(function()
						hrp.CFrame = CFrame.new(shore.Position + Vector3.new(0, 3, 0))
					end)
					task.wait(4)
				end
			end
		end

		task.wait(1.2)
	end

	-- boutons manuels (fonctionnent meme Auto Play off)
	AP.bookNow = function()
		return apLibrary()
	end
	AP.questNow = function()
		return apQuests()
	end
	AP.shopNow = function()
		return apShopRun()
	end
	AP.digNow = function(secs)
		return apDig(secs or 20)
	end
	AP.bribeNow = function()
		return apBribe()
	end

	task.spawn(function()
		while true do
			task.wait(0.5)
			if S.autoPlay then
				local ok, err = pcall(apCycle)
				if not ok then
					AP.status = "Erreur cycle: " .. tostring(err)
					task.wait(2)
				end
			else
				camRestore()
			end
		end
	end)

	AP.ready = true

	-- exposition pour controle / test via l'executor
	pcall(function()
		getgenv().VesperHub = { AP = AP, S = S, version = "2.2-github" }
	end)
end

-- ============================================================
-- AUTO-RELOAD APRES TELEPORT / NOUVEAU SERVEUR
-- ============================================================
pcall(function()
	if typeof(queue_on_teleport) == "function" then
		queue_on_teleport([[task.wait(2)
pcall(function()
	loadstring(game:HttpGet("https://raw.githubusercontent.com/eliteslaye4-sudo/VesperHub/main/VesperMenu.luau"))()
end)]])
	end
end)
