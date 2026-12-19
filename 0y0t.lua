local t0 = os.clock()
repeat task.wait() until game:IsLoaded() or os.clock() - t0 > 5

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local GuiService = game:GetService("GuiService")
local RS = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer

for _, p in ipairs({lp:FindFirstChild("PlayerGui"), game:GetService("CoreGui")}) do
    local old = p and p:FindFirstChild("0y0tHub")
    if old then old:Destroy() end
end

----------------------------------------------------------------
-- CONFIG (chỉ lưu ESP / Chest / TP mode / vị trí GUI)
-- Observe, Enhance, Random KHÔNG lưu để tránh tự bật khi vào game
----------------------------------------------------------------
local CFG_FILE = "0y0tHub_config.json"
local cfg = {esp = false, tpMode = "Tween", chest = false, autosave = true, win = nil, btn = nil}

local function loadCfg()
    pcall(function()
        if isfile and isfile(CFG_FILE) then
            local d = HttpService:JSONDecode(readfile(CFG_FILE))
            for k, v in pairs(d) do
                if k ~= "buso" and k ~= "ken" and k ~= "rand" then cfg[k] = v end
            end
        end
    end)
end

local function saveCfg(force)
    if not force and cfg.autosave == false then return end
    pcall(function()
        if writefile then writefile(CFG_FILE, HttpService:JSONEncode(cfg)) end
    end)
end

local function posToTable(p) return {p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset} end
local function tableToPos(t) return UDim2.new(t[1], t[2], t[3], t[4]) end

loadCfg()

----------------------------------------------------------------
-- LOGIC
----------------------------------------------------------------
local espOn = cfg.esp == true
local tpMode = cfg.tpMode or "Tween"
local chestOn = cfg.chest == true
local busoOn = false
local kenOn = false
local randOn = false

local gui -- ScreenGui của hub (gán ở phần GUI)
local tags = {}
local cache = {}
local chestCache = {}
local chestFail = {}
local busy = false
local statusLabels = {}
local countLabel, chestLabel
local setRandUI

local function setStatus(t)
    for _, l in ipairs(statusLabels) do l.Text = t end
end

local BAD_WORDS = {"dealer", "seller", "npc", "shop", "gacha", "merchant", "trader", "cousin", "chest", "vendor", "store"}
local FRUIT_LIST = {
    "spin", "chop", "spring", "bomb", "smoke", "spike", "flame", "ice", "sand",
    "dark", "falcon", "diamond", "light", "rubber", "revive", "magma", "quake", "human: buddha", "love",
    "creation", "spider", "sound", "phoenix", "door", "rumble", "paw", "blizzard", "gravity",
    "mammoth", "t-rex", "trex", "dough", "shadow", "venom", "control", "soul", "dragon",
    "leopard", "kitsune", "gas", "yeti"
}
local FRUIT_SET = {}
for _, w in ipairs(FRUIT_LIST) do FRUIT_SET[w] = true end

local function getHRP()
    local c = lp.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function getPart(f)
    if f:IsA("BasePart") then return f end
    return f:FindFirstChild("Handle")
        or f.PrimaryPart
        or f:FindFirstChildWhichIsA("BasePart", true)
end

local function getRemote(name)
    local r = RS:FindFirstChild("Remotes")
    return r and r:FindFirstChild(name)
end

----------------------------------------------------------------
-- BẤM NÚT GUI CỦA GAME (không phụ thuộc tên remote)
----------------------------------------------------------------
local VIM
pcall(function() VIM = game:GetService("VirtualInputManager") end)

local function cleanText(s)
    return (tostring(s):lower():gsub("%s+", ""))
end

local function isVisible(o, pg)
    local x = o
    while x and x ~= pg do
        if x:IsA("GuiObject") and not x.Visible then return false end
        if x:IsA("ScreenGui") and not x.Enabled then return false end
        x = x.Parent
    end
    return o.AbsoluteSize.X > 0 and o.AbsoluteSize.Y > 0
end

local function findGuiButton(word, exact)
    local pg = lp:FindFirstChild("PlayerGui")
    if not pg then return end
    for _, o in ipairs(pg:GetDescendants()) do
        if (o:IsA("TextLabel") or o:IsA("TextButton")) and not (gui and o:IsDescendantOf(gui)) then
            local t = cleanText(o.Text)
            if t ~= "" and ((exact and t == word) or (not exact and t:find(word, 1, true))) then
                if isVisible(o, pg) then
                    local target = o:IsA("GuiButton") and o or o:FindFirstAncestorWhichIsA("GuiButton") or o
                    return target
                end
            end
        end
    end
end

local function press(target)
    local fired = false
    if getconnections then
        for _, sig in ipairs({"MouseButton1Click", "Activated", "MouseButton1Down", "MouseButton1Up"}) do
            pcall(function()
                if target:IsA("GuiButton") then
                    for _, cn in ipairs(getconnections(target[sig])) do
                        if cn.Fire then
                            cn:Fire()
                            fired = true
                        elseif cn.Function then
                            task.spawn(cn.Function)
                            fired = true
                        end
                    end
                end
            end)
        end
    end
    if not fired and VIM then
        pcall(function()
            local p = target.AbsolutePosition + target.AbsoluteSize / 2
            local inset = GuiService:GetGuiInset()
            local x, y = p.X, p.Y + inset.Y
            VIM:SendMouseButtonEvent(x, y, 0, true, game, 0)
            task.wait(0.05)
            VIM:SendMouseButtonEvent(x, y, 0, false, game, 0)
            fired = true
        end)
    end
    return fired
end

local function clickGui(word, exact)
    local b = findGuiButton(word, exact)
    if not b then return false end
    return press(b)
end

-- FRUIT -------------------------------------------------------
local function nameLooksLikeFruit(v, n)
    if n:find("fruit") then return true end
    if v:IsA("Tool") and FRUIT_SET[n] then return true end
    return false
end

local function isFruit(v)
    if not (v:IsA("Tool") or v:IsA("Model")) then return false end
    local n = v.Name:lower()
    for _, w in ipairs(BAD_WORDS) do
        if n:find(w, 1, true) then return false end
    end
    if not nameLooksLikeFruit(v, n) then return false end
    if v:FindFirstChildWhichIsA("Humanoid", true) then return false end
    local a = v.Parent
    while a and a ~= workspace do
        if a:FindFirstChildOfClass("Humanoid") then return false end
        local an = a.Name:lower()
        if an:find("npc") or an:find("dealer") or an:find("shop") then return false end
        if a:IsA("Tool") then return false end
        a = a.Parent
    end
    if v.Parent and Players:GetPlayerFromCharacter(v.Parent) then return false end
    return getPart(v) ~= nil
end

-- CHEST -------------------------------------------------------
local function isChest(v)
    if not (v:IsA("Model") or v:IsA("BasePart")) then return false end
    local n = v.Name:lower()
    if not n:find("chest") then return false end
    if n:find("npc") or n:find("dealer") or n:find("shop") or n:find("cousin") then return false end
    if v:FindFirstChildWhichIsA("Humanoid", true) then return false end
    local p = v.Parent
    if p and p:IsA("Model") and p.Name:lower():find("chest") then return false end
    if p and Players:GetPlayerFromCharacter(p) then return false end
    return getPart(v) ~= nil
end

local function tryAdd(v)
    if not cache[v] and isFruit(v) then cache[v] = true end
    if not chestCache[v] and isChest(v) then chestCache[v] = true end
end

local scanning = false
local function scan()
    if scanning then return end
    scanning = true
    task.spawn(function()
        for i, v in ipairs(workspace:GetDescendants()) do
            pcall(tryAdd, v)
            if i % 500 == 0 then task.wait() end
        end
        scanning = false
    end)
end

scan()
workspace.DescendantAdded:Connect(function(v)
    task.spawn(function()
        for _ = 1, 4 do
            task.wait(0.4)
            if not v.Parent then return end
            pcall(tryAdd, v)
            if cache[v] or chestCache[v] then return end
        end
    end)
end)

local function getFruits()
    local list = {}
    for f in pairs(cache) do
        if f.Parent and f:IsDescendantOf(workspace) and getPart(f) then
            table.insert(list, f)
        else
            cache[f] = nil
        end
    end
    return list
end

local function getChests()
    local list = {}
    for c in pairs(chestCache) do
        if c.Parent and c:IsDescendantOf(workspace) and getPart(c) then
            table.insert(list, c)
        else
            chestCache[c] = nil
            chestFail[c] = nil
        end
    end
    return list
end

local function nearestFruit()
    local hrp = getHRP()
    if not hrp then return end
    local best, bd = nil, math.huge
    for _, f in ipairs(getFruits()) do
        local d = (getPart(f).Position - hrp.Position).Magnitude
        if d < bd then best, bd = f, d end
    end
    return best
end

-- ESP ---------------------------------------------------------
local function addESP(f)
    if tags[f] then return end
    local part = getPart(f)
    if not part then return end

    local hl = Instance.new("Highlight")
    hl.FillColor = Color3.fromRGB(255, 80, 80)
    hl.FillTransparency = 0.5
    hl.Adornee = f
    hl.Parent = f

    local bb = Instance.new("BillboardGui")
    bb.Size = UDim2.new(0, 110, 0, 18)
    bb.AlwaysOnTop = true
    bb.StudsOffset = Vector3.new(0, 2.5, 0)
    bb.Adornee = part
    bb.Parent = part

    local t = Instance.new("TextLabel", bb)
    t.Size = UDim2.new(1, 0, 1, 0)
    t.BackgroundTransparency = 1
    t.TextColor3 = Color3.new(1, 1, 1)
    t.TextStrokeTransparency = 0.3
    t.TextScaled = false
    t.TextSize = 11
    t.Font = Enum.Font.GothamBold

    tags[f] = {hl = hl, bb = bb, label = t}
end

local function clearESP()
    for _, o in pairs(tags) do
        o.hl:Destroy()
        o.bb:Destroy()
    end
    tags = {}
end

task.spawn(function()
    local tick = 0
    while task.wait(0.5) do
        tick += 1
        if tick % 8 == 0 then scan() end

        local fruits = getFruits()
        if countLabel then countLabel.Text = "Trái trong map: " .. #fruits end
        if chestLabel then chestLabel.Text = "Rương trong map: " .. #getChests() end

        if espOn then
            local hrp = getHRP()
            for _, f in ipairs(fruits) do addESP(f) end
            for f, o in pairs(tags) do
                local part = f.Parent and getPart(f)
                if not part then
                    o.hl:Destroy()
                    o.bb:Destroy()
                    tags[f] = nil
                elseif hrp then
                    local d = math.floor((part.Position - hrp.Position).Magnitude)
                    o.label.Text = f.Name .. " [" .. d .. "m]"
                end
            end
        end
    end
end)

-- TELEPORT ----------------------------------------------------
local function goTo(cf)
    local hrp = getHRP()
    if not hrp then return end
    if tpMode == "Instant" then
        hrp.CFrame = cf
    else
        local dist = (hrp.Position - cf.Position).Magnitude
        local tw = TweenService:Create(hrp, TweenInfo.new(math.max(dist / 250, 0.1), Enum.EasingStyle.Linear), {CFrame = cf})
        tw:Play()
        tw.Completed:Wait()
    end
end

local function tpFruit()
    if busy then return "Đang dịch chuyển..." end
    local hrp = getHRP()
    if not hrp then return "Chưa có nhân vật" end
    local f = nearestFruit()
    if not f then
        scan()
        return "Không có trái nào"
    end
    busy = true
    local back = hrp.CFrame
    local name = f.Name
    goTo(getPart(f).CFrame)
    task.wait(0.7)
    goTo(back)
    busy = false
    return "Đã lấy " .. name
end

-- TELEPORT: NPC / ĐẢO -----------------------------------------
local ENEMY_HINTS = {"enem", "mob", "monster", "boss"}

local function inEnemyFolder(m)
    local a = m.Parent
    while a and a ~= workspace do
        local n = a.Name:lower()
        for _, h in ipairs(ENEMY_HINTS) do
            if n:find(h, 1, true) then return true end
        end
        a = a.Parent
    end
    return false
end

local function getNPCs()
    local out, seen = {}, {}
    local function add(m)
        if seen[m.Name] or Players:GetPlayerFromCharacter(m) or not getPart(m) then return end
        seen[m.Name] = true
        table.insert(out, {name = m.Name, ref = m})
    end

    local folder = workspace:FindFirstChild("NPCs")
    if folder then
        for _, m in ipairs(folder:GetDescendants()) do
            if m:IsA("Model") and (m.Parent == folder or m:FindFirstChildWhichIsA("Humanoid")) then
                add(m)
            end
        end
    end

    if #out == 0 then
        for i, m in ipairs(workspace:GetDescendants()) do
            if m:IsA("Model") and m:FindFirstChildWhichIsA("Humanoid") and not inEnemyFolder(m) then
                add(m)
            end
            if i % 1500 == 0 then task.wait() end
        end
    end
    return out
end

local function listChildren(container)
    local out, seen = {}, {}
    local function add(c)
        if (c:IsA("Model") or c:IsA("BasePart")) and not seen[c.Name] then
            seen[c.Name] = true
            table.insert(out, {name = c.Name, ref = c})
        end
    end
    for _, c in ipairs(container:GetChildren()) do
        if c:IsA("Folder") then
            for _, c2 in ipairs(c:GetChildren()) do add(c2) end
        else
            add(c)
        end
    end
    return out
end

local function getIslands()
    local candidates = {}
    local function addC(x) if x then candidates[#candidates + 1] = x end end

    local wo = workspace:FindFirstChild("_WorldOrigin")
    if wo then addC(wo:FindFirstChild("Locations")) end
    addC(workspace:FindFirstChild("Locations"))
    addC(workspace:FindFirstChild("Islands"))
    addC(workspace:FindFirstChild("Map"))

    for _, c in ipairs(candidates) do
        local out = listChildren(c)
        if #out > 0 then return out end
    end

    for i, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("Folder") or d:IsA("Model") then
            local n = d.Name:lower()
            if n == "locations" or n == "location" or n == "islands" or n == "island" then
                local out = listChildren(d)
                if #out > 0 then return out end
            end
        end
        if i % 1500 == 0 then task.wait() end
    end
    return {}
end

local function targetCF(ref)
    if ref:IsA("BasePart") then return ref.CFrame end
    local ok, cf = pcall(function() return ref:GetPivot() end)
    if ok and cf then return cf end
    local p = getPart(ref)
    return p and p.CFrame
end

local function tpSelected(sel, isNPC)
    if not sel then return "Chưa chọn " .. (isNPC and "NPC" or "đảo") end
    local ref = sel.ref
    if not (ref and ref:IsDescendantOf(workspace)) then return "Không còn trong map, hãy chọn lại" end
    if busy then return "Đang dịch chuyển..." end
    if not getHRP() then return "Chưa có nhân vật" end
    local cf = targetCF(ref)
    if not cf then return "Không lấy được vị trí" end

    local dest
    if isNPC then
        local pos = cf.Position + cf.LookVector * 4
        dest = CFrame.lookAt(pos, cf.Position)
    else
        dest = CFrame.new(cf.Position + Vector3.new(0, 25, 0))
    end

    busy = true
    local ok, err = pcall(goTo, dest)
    busy = false
    if not ok then return "Lỗi: " .. tostring(err) end
    return "Đã tới " .. sel.name
end

-- AUTO RANDOM FRUIT -------------------------------------------
local cousinCache
local function findCousin()
    if cousinCache and cousinCache.Parent then return cousinCache end
    for _, v in ipairs(workspace:GetDescendants()) do
        if v:IsA("Model") and v.Name:lower():find("cousin") and v:FindFirstChildWhichIsA("Humanoid") then
            cousinCache = v
            return v
        end
    end
end

local function buyRandom()
    -- Cách 1: remote (nếu map dùng đúng tên)
    local comm = getRemote("CommF_")
    if comm and comm:IsA("RemoteFunction") then
        local ok, res = pcall(function() return comm:InvokeServer("Cousin", "Buy") end)
        if ok and res then return true, "remote: " .. tostring(res) end
    end

    -- Cách 2: đi tới NPC, tương tác, bấm "Alright"
    if busy then return false, "đang bận dịch chuyển" end
    local npc = findCousin()
    if not npc then return false, "không thấy NPC Cousin" end
    local hrp = getHRP()
    local part = getPart(npc)
    if not (hrp and part) then return false, "chưa có nhân vật" end

    busy = true
    local back = hrp.CFrame
    hrp.CFrame = part.CFrame * CFrame.new(0, 0, 4)
    task.wait(0.5)

    for _, d in ipairs(npc:GetDescendants()) do
        if d:IsA("ProximityPrompt") and fireproximityprompt then
            pcall(fireproximityprompt, d)
        elseif d:IsA("ClickDetector") and fireclickdetector then
            pcall(fireclickdetector, d)
        end
    end

    local clicked = false
    for _ = 1, 6 do
        task.wait(0.4)
        if clickGui("alright", true) then
            clicked = true
            break
        end
    end
    if clicked then
        task.wait(0.8)
        for _, w in ipairs({"yes", "buy", "confirm", "ok"}) do
            clickGui(w, true)
            task.wait(0.2)
        end
    end

    task.wait(0.5)
    hrp = getHRP()
    if hrp then hrp.CFrame = back end
    busy = false

    if clicked then return true, "đã bấm Alright" end
    return false, "không thấy hộp thoại / nút Alright"
end

local randFails = 0
task.spawn(function()
    while task.wait(3) do
        if randOn then
            local ok, res = buyRandom()
            setStatus("Random: " .. tostring(res))
            if ok then
                randFails = 0
                task.wait(20) -- NPC bán theo thời gian, không spam
            else
                randFails += 1
                if randFails >= 3 then
                    randOn = false
                    randFails = 0
                    if setRandUI then setRandUI(false, true) end
                    setStatus("Dừng Auto Random: " .. tostring(res))
                end
            end
        end
    end
end)

-- AUTO CHEST --------------------------------------------------
local function touchParts(c)
    local out = {}
    if c:IsA("BasePart") then table.insert(out, c) end
    for _, d in ipairs(c:GetDescendants()) do
        if d:IsA("BasePart") and d:FindFirstChildWhichIsA("TouchTransmitter") then
            table.insert(out, d)
        end
    end
    if #out == 0 then
        local p = getPart(c)
        if p then table.insert(out, p) end
    end
    return out
end

local function collectChest(c)
    local hrp = getHRP()
    if not hrp then return end
    if firetouchinterest then
        for _, p in ipairs(touchParts(c)) do
            pcall(firetouchinterest, hrp, p, 0)
            task.wait()
            pcall(firetouchinterest, hrp, p, 1)
        end
        task.wait(0.2)
    end
    if c.Parent and not busy then
        local part = getPart(c)
        hrp = getHRP()
        if part and hrp then
            busy = true
            local back = hrp.CFrame
            hrp.CFrame = part.CFrame
            task.wait(0.3)
            hrp = getHRP()
            if hrp then hrp.CFrame = back end
            busy = false
        end
        if c.Parent then chestFail[c] = os.clock() + 15 end
    end
end

task.spawn(function()
    while task.wait(0.5) do
        if chestOn and getHRP() then
            for _, c in ipairs(getChests()) do
                if not chestOn then break end
                if not (chestFail[c] and chestFail[c] > os.clock()) then
                    pcall(collectChest, c)
                end
            end
        end
    end
end)

-- AUTO ENHANCEMENT (Buso) -------------------------------------
local busoTries = 0

local function hasBuso(c)
    if c:FindFirstChild("HasBuso") then return true end
    for _, ch in ipairs(c:GetChildren()) do
        if ch.Name:lower():find("buso") then return true end
    end
    return false
end

local function pressBuso()
    if clickGui("enhan") then return true end
    local comm = getRemote("CommF_")
    if comm and comm:IsA("RemoteFunction") then
        pcall(function() comm:InvokeServer("Buso") end)
        return true
    end
    return false
end

task.spawn(function()
    while task.wait(3) do
        if busoOn then
            local c = lp.Character
            if c and c:FindFirstChild("HumanoidRootPart") then
                if hasBuso(c) then
                    busoTries = 0
                elseif busoTries < 3 then
                    busoTries += 1
                    local ok = pressBuso()
                    setStatus(ok and "Enhance: đã bấm" or "Không thấy nút Enhance")
                end
            end
        end
    end
end)

-- AUTO OBSERVATION (Ken) --------------------------------------
local kenActive = false -- trạng thái Observe mà script biết

local function setKen(on)
    if on == kenActive then return true end
    local ok = clickGui("observ")
    if not ok then
        local comE = getRemote("CommE")
        if comE then
            pcall(function() comE:FireServer("Ken", on) end)
            ok = true
        end
    end
    if ok then kenActive = on end
    return ok
end

lp.CharacterAdded:Connect(function()
    busoTries = 0
    kenActive = false -- respawn thì Observe bị tắt
    if kenOn then
        task.delay(4, function()
            if kenOn then setKen(true) end
        end)
    end
end)

----------------------------------------------------------------
-- GUI
----------------------------------------------------------------
local BG      = Color3.fromRGB(24, 24, 24)
local SIDE    = Color3.fromRGB(28, 28, 28)
local ROW     = Color3.fromRGB(36, 37, 42)
local ACTIVE  = Color3.fromRGB(44, 44, 48)
local ACCENT  = Color3.fromRGB(70, 130, 255)
local WHITE   = Color3.fromRGB(240, 240, 240)
local GRAY    = Color3.fromRGB(150, 150, 155)

gui = Instance.new("ScreenGui")
gui.Name = "0y0tHub"
gui.ResetOnSpawn = false
gui.DisplayOrder = 999
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

pcall(function() gui.Parent = lp:WaitForChild("PlayerGui", 5) end)
if not gui.Parent then pcall(function() gui.Parent = gethui() end) end
if not gui.Parent then pcall(function() gui.Parent = game:GetService("CoreGui") end) end
warn("0y0t hub: GUI parent =", gui.Parent)

local function corner(o, r)
    local c = Instance.new("UICorner", o)
    c.CornerRadius = UDim.new(0, r or 8)
    return c
end

local function label(parent, text, size, color, font)
    local l = Instance.new("TextLabel", parent)
    l.BackgroundTransparency = 1
    l.Text = text
    l.TextSize = size or 13
    l.TextColor3 = color or WHITE
    l.Font = font or Enum.Font.GothamMedium
    l.TextXAlignment = Enum.TextXAlignment.Left
    return l
end

local function makeApple(parent, size, pos, color)
    color = color or Color3.new(1, 1, 1)
    local c = Instance.new("Frame", parent)
    c.Size = UDim2.new(0, size, 0, size)
    c.Position = pos
    c.BackgroundTransparency = 1
    c.Active = false

    local body = Instance.new("Frame", c)
    body.Size = UDim2.fromScale(0.84, 0.74)
    body.Position = UDim2.fromScale(0.08, 0.26)
    body.BackgroundColor3 = color
    body.BorderSizePixel = 0
    Instance.new("UICorner", body).CornerRadius = UDim.new(0.5, 0)

    local stem = Instance.new("Frame", c)
    stem.Size = UDim2.fromScale(0.08, 0.22)
    stem.Position = UDim2.fromScale(0.47, 0.06)
    stem.BackgroundColor3 = color
    stem.BorderSizePixel = 0

    local leaf = Instance.new("Frame", c)
    leaf.Size = UDim2.fromScale(0.28, 0.15)
    leaf.Position = UDim2.fromScale(0.55, 0.06)
    leaf.Rotation = -25
    leaf.BackgroundColor3 = color
    leaf.BorderSizePixel = 0
    Instance.new("UICorner", leaf).CornerRadius = UDim.new(0.5, 0)

    return c
end

local function makeHouse(parent, size, pos, color)
    color = color or Color3.new(1, 1, 1)
    local c = Instance.new("Frame", parent)
    c.Size = UDim2.new(0, size, 0, size)
    c.Position = pos
    c.BackgroundTransparency = 1
    c.Active = false

    local roof = Instance.new("Frame", c)
    roof.Size = UDim2.fromScale(0.5, 0.5)
    roof.AnchorPoint = Vector2.new(0.5, 0.5)
    roof.Position = UDim2.fromScale(0.5, 0.36)
    roof.Rotation = 45
    roof.BackgroundColor3 = color
    roof.BorderSizePixel = 0

    local body = Instance.new("Frame", c)
    body.Size = UDim2.fromScale(0.6, 0.5)
    body.Position = UDim2.fromScale(0.2, 0.46)
    body.BackgroundColor3 = color
    body.BorderSizePixel = 0

    local door = Instance.new("Frame", c)
    door.Size = UDim2.fromScale(0.16, 0.28)
    door.Position = UDim2.fromScale(0.42, 0.68)
    door.BackgroundColor3 = BG
    door.BorderSizePixel = 0

    return c
end

local function makeOrb(parent, size, pos, color)
    color = color or Color3.new(1, 1, 1)
    local c = Instance.new("Frame", parent)
    c.Size = UDim2.new(0, size, 0, size)
    c.Position = pos
    c.BackgroundTransparency = 1
    c.Active = false

    local ball = Instance.new("Frame", c)
    ball.Size = UDim2.fromScale(0.82, 0.82)
    ball.Position = UDim2.fromScale(0.09, 0)
    ball.BackgroundColor3 = color
    ball.BorderSizePixel = 0
    Instance.new("UICorner", ball).CornerRadius = UDim.new(0.5, 0)

    local base = Instance.new("Frame", c)
    base.Size = UDim2.fromScale(0.56, 0.16)
    base.Position = UDim2.fromScale(0.22, 0.84)
    base.BackgroundColor3 = color
    base.BorderSizePixel = 0
    Instance.new("UICorner", base).CornerRadius = UDim.new(0.4, 0)

    local shine = Instance.new("Frame", c)
    shine.Size = UDim2.fromScale(0.2, 0.2)
    shine.Position = UDim2.fromScale(0.27, 0.15)
    shine.BackgroundColor3 = Color3.fromRGB(190, 190, 200)
    shine.BorderSizePixel = 0
    Instance.new("UICorner", shine).CornerRadius = UDim.new(0.5, 0)

    return c
end

local function makeFish(parent, size, pos, color)
    color = color or Color3.new(1, 1, 1)
    local c = Instance.new("Frame", parent)
    c.Size = UDim2.new(0, size, 0, size)
    c.Position = pos
    c.BackgroundTransparency = 1
    c.Active = false

    local body = Instance.new("Frame", c)
    body.Size = UDim2.fromScale(0.72, 0.5)
    body.Position = UDim2.fromScale(0, 0.25)
    body.BackgroundColor3 = color
    body.BorderSizePixel = 0
    Instance.new("UICorner", body).CornerRadius = UDim.new(0.5, 0)

    local tail = Instance.new("Frame", c)
    tail.AnchorPoint = Vector2.new(0.5, 0.5)
    tail.Size = UDim2.fromScale(0.3, 0.3)
    tail.Position = UDim2.fromScale(0.8, 0.5)
    tail.Rotation = 45
    tail.BackgroundColor3 = color
    tail.BorderSizePixel = 0

    local eye = Instance.new("Frame", c)
    eye.Size = UDim2.fromScale(0.1, 0.1)
    eye.Position = UDim2.fromScale(0.14, 0.38)
    eye.BackgroundColor3 = Color3.fromRGB(30, 30, 34)
    eye.BorderSizePixel = 0
    Instance.new("UICorner", eye).CornerRadius = UDim.new(0.5, 0)

    return c
end

local function makeGear(parent, size, pos, color)
    color = color or Color3.new(1, 1, 1)
    local c = Instance.new("Frame", parent)
    c.Size = UDim2.new(0, size, 0, size)
    c.Position = pos
    c.BackgroundTransparency = 1
    c.Active = false

    for _, t in ipairs({{0, 1}, {90, 1}, {45, 1.2}, {135, 1.2}}) do
        local tooth = Instance.new("Frame", c)
        tooth.AnchorPoint = Vector2.new(0.5, 0.5)
        tooth.Position = UDim2.fromScale(0.5, 0.5)
        tooth.Size = UDim2.fromScale(0.2, t[2])
        tooth.Rotation = t[1]
        tooth.BackgroundColor3 = color
        tooth.BorderSizePixel = 0
    end

    local ring = Instance.new("Frame", c)
    ring.AnchorPoint = Vector2.new(0.5, 0.5)
    ring.Position = UDim2.fromScale(0.5, 0.5)
    ring.Size = UDim2.fromScale(0.64, 0.64)
    ring.BackgroundColor3 = color
    ring.BorderSizePixel = 0
    Instance.new("UICorner", ring).CornerRadius = UDim.new(0.5, 0)

    local hole = Instance.new("Frame", c)
    hole.AnchorPoint = Vector2.new(0.5, 0.5)
    hole.Position = UDim2.fromScale(0.5, 0.5)
    hole.Size = UDim2.fromScale(0.26, 0.26)
    hole.BackgroundColor3 = Color3.fromRGB(36, 36, 40)
    hole.BorderSizePixel = 0
    Instance.new("UICorner", hole).CornerRadius = UDim.new(0.5, 0)

    return c
end

local function makeDraggable(handle, target, onEnd)
    local dragging, dragStart, startPos
    handle.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = i.Position
            startPos = target.Position
            i.Changed:Connect(function()
                if i.UserInputState == Enum.UserInputState.End then
                    dragging = false
                    if onEnd then onEnd() end
                end
            end)
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement
            or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - dragStart
            target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                        startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
end

local win = Instance.new("Frame", gui)
win.Size = UDim2.new(0, 440, 0, 250)
win.Position = cfg.win and tableToPos(cfg.win) or UDim2.new(0.5, -220, 0.5, -125)
win.BackgroundColor3 = BG
win.ClipsDescendants = true
corner(win, 10)

local header = Instance.new("Frame", win)
header.Size = UDim2.new(1, 0, 0, 44)
header.BackgroundTransparency = 1

makeApple(header, 24, UDim2.new(0, 14, 0, 10))

local title = label(header, "0y0t hub", 14, WHITE, Enum.Font.GothamBold)
title.Size = UDim2.new(0, 200, 0, 18)
title.Position = UDim2.new(0, 48, 0, 6)

local sub = label(header, "by @3qf4", 10, GRAY)
sub.Size = UDim2.new(0, 200, 0, 14)
sub.Position = UDim2.new(0, 48, 0, 24)

local function hbtn(text, x)
    local b = Instance.new("TextButton", header)
    b.Size = UDim2.new(0, 28, 0, 28)
    b.Position = UDim2.new(1, x, 0, 8)
    b.BackgroundTransparency = 1
    b.Text = text
    b.TextColor3 = GRAY
    b.TextSize = 16
    b.Font = Enum.Font.GothamBold
    return b
end
local btnClose = hbtn("✕", -36)
local btnMin = hbtn("–", -68)

makeDraggable(header, win, function()
    cfg.win = posToTable(win.Position)
    saveCfg()
end)

local side = Instance.new("Frame", win)
side.Size = UDim2.new(0, 120, 1, -52)
side.Position = UDim2.new(0, 6, 0, 46)
side.BackgroundColor3 = SIDE
corner(side, 8)

local content = Instance.new("Frame", win)
content.Size = UDim2.new(1, -140, 1, -52)
content.Position = UDim2.new(0, 132, 0, 46)
content.BackgroundColor3 = SIDE
corner(content, 8)

local sec = label(content, "Main", 14, WHITE, Enum.Font.GothamBold)
sec.Size = UDim2.new(1, -20, 0, 32)
sec.Position = UDim2.new(0, 14, 0, 2)

-- Bảng chọn (danh sách NPC / đảo)
local picker = Instance.new("Frame", content)
picker.Size = UDim2.new(1, 0, 1, 0)
picker.BackgroundColor3 = SIDE
picker.Visible = false
picker.Active = true
picker.ZIndex = 20
corner(picker, 8)

local pickTitle = label(picker, "", 14, WHITE, Enum.Font.GothamBold)
pickTitle.Size = UDim2.new(1, -50, 0, 32)
pickTitle.Position = UDim2.new(0, 14, 0, 2)

local pickClose = Instance.new("TextButton", picker)
pickClose.Size = UDim2.new(0, 28, 0, 28)
pickClose.Position = UDim2.new(1, -34, 0, 4)
pickClose.BackgroundTransparency = 1
pickClose.Text = "✕"
pickClose.TextColor3 = GRAY
pickClose.TextSize = 14
pickClose.Font = Enum.Font.GothamBold
pickClose.MouseButton1Click:Connect(function() picker.Visible = false end)

local pickList = Instance.new("ScrollingFrame", picker)
pickList.Size = UDim2.new(1, -16, 1, -38)
pickList.Position = UDim2.new(0, 8, 0, 34)
pickList.BackgroundTransparency = 1
pickList.BorderSizePixel = 0
pickList.ScrollBarThickness = 2
pickList.CanvasSize = UDim2.new(0, 0, 0, 0)
pickList.AutomaticCanvasSize = Enum.AutomaticSize.Y
local pickLayout = Instance.new("UIListLayout", pickList)
pickLayout.Padding = UDim.new(0, 4)

local pickToken = 0

local function clearPick()
    for _, c in ipairs(pickList:GetChildren()) do
        if not c:IsA("UIListLayout") then c:Destroy() end
    end
end

local function pickMsg(text)
    local l = label(pickList, text, 12, GRAY)
    l.Size = UDim2.new(1, 0, 0, 30)
    l.TextWrapped = true
end

local function openPicker(title, getItems, onPick)
    pickToken += 1
    local my = pickToken
    pickTitle.Text = title
    clearPick()
    pickMsg("Đang quét...")
    picker.Visible = true
    task.spawn(function()
        local ok, items = pcall(getItems)
        if my ~= pickToken then return end
        clearPick()
        if not ok or not items or #items == 0 then
            pickMsg("Không tìm thấy")
            return
        end
        table.sort(items, function(a, b) return a.name:lower() < b.name:lower() end)
        for _, it in ipairs(items) do
            local b = Instance.new("TextButton", pickList)
            b.Size = UDim2.new(1, -4, 0, 30)
            b.BackgroundColor3 = ROW
            b.Text = "  " .. it.name
            b.TextColor3 = WHITE
            b.TextSize = 12
            b.Font = Enum.Font.Gotham
            b.TextXAlignment = Enum.TextXAlignment.Left
            b.TextTruncate = Enum.TextTruncate.AtEnd
            b.AutoButtonColor = false
            corner(b, 6)
            b.MouseButton1Click:Connect(function()
                picker.Visible = false
                onPick(it)
            end)
        end
    end)
end

local pages, tabBtns = {}, {}
local curList

local function makePage()
    local l = Instance.new("ScrollingFrame", content)
    l.Size = UDim2.new(1, -16, 1, -38)
    l.Position = UDim2.new(0, 8, 0, 34)
    l.BackgroundTransparency = 1
    l.BorderSizePixel = 0
    l.ScrollBarThickness = 2
    l.CanvasSize = UDim2.new(0, 0, 0, 0)
    l.AutomaticCanvasSize = Enum.AutomaticSize.Y
    l.Visible = false
    local lay = Instance.new("UIListLayout", l)
    lay.Padding = UDim.new(0, 6)
    return l
end

local function selectTab(name)
    picker.Visible = false
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, b in pairs(tabBtns) do
        b.BackgroundColor3 = (n == name) and ACTIVE or SIDE
    end
    sec.Text = name
end

local tabCount = 0
local function addTab(name, iconFn)
    local b = Instance.new("TextButton", side)
    b.Size = UDim2.new(1, -12, 0, 32)
    b.Position = UDim2.new(0, 6, 0, 6 + tabCount * 38)
    b.BackgroundColor3 = SIDE
    b.Text = "       " .. name
    b.TextColor3 = WHITE
    b.TextSize = 13
    b.Font = Enum.Font.GothamMedium
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.AutoButtonColor = false
    corner(b, 6)
    iconFn(b, 16, UDim2.new(0, 10, 0.5, -8))
    tabCount += 1
    tabBtns[name] = b
    pages[name] = makePage()
    b.MouseButton1Click:Connect(function() selectTab(name) end)
    curList = pages[name]
end

local function newRow(name)
    local r = Instance.new("Frame", curList)
    r.Size = UDim2.new(1, -4, 0, 36)
    r.BackgroundColor3 = ROW
    corner(r, 8)
    if name then
        local l = label(r, name, 13)
        l.Size = UDim2.new(0.62, 0, 1, 0)
        l.Position = UDim2.new(0, 12, 0, 0)
    end
    return r
end

local function addToggle(name, default, cb)
    local r = newRow(name)
    local pill = Instance.new("TextButton", r)
    pill.Size = UDim2.new(0, 38, 0, 20)
    pill.Position = UDim2.new(1, -48, 0.5, -10)
    pill.Text = ""
    pill.AutoButtonColor = false
    corner(pill, 10)
    local knob = Instance.new("Frame", pill)
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.BackgroundColor3 = Color3.new(1, 1, 1)
    corner(knob, 7)

    local on = default
    local function render(animate)
        local kp = on and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
        local pc = on and ACCENT or Color3.fromRGB(70, 70, 76)
        if animate then
            TweenService:Create(knob, TweenInfo.new(0.15), {Position = kp}):Play()
            TweenService:Create(pill, TweenInfo.new(0.15), {BackgroundColor3 = pc}):Play()
        else
            knob.Position = kp
            pill.BackgroundColor3 = pc
        end
    end
    render(false)
    pill.MouseButton1Click:Connect(function()
        on = not on
        render(true)
        cb(on)
    end)
    return function(v, silent)
        on = v
        render(true)
        if not silent then cb(v) end
    end
end

local function addDropdown(name, options, default, cb)
    local r = newRow(name)
    local idx = 1
    for i, o in ipairs(options) do
        if o == default then idx = i end
    end
    local d = Instance.new("TextButton", r)
    d.Size = UDim2.new(0, 100, 0, 26)
    d.Position = UDim2.new(1, -108, 0.5, -13)
    d.BackgroundColor3 = Color3.fromRGB(46, 47, 54)
    d.Text = "  " .. options[idx]
    d.TextColor3 = WHITE
    d.TextSize = 12
    d.Font = Enum.Font.Gotham
    d.TextXAlignment = Enum.TextXAlignment.Left
    d.AutoButtonColor = false
    corner(d, 6)
    local arrow = label(d, "⇅", 12, GRAY)
    arrow.Size = UDim2.new(0, 20, 1, 0)
    arrow.Position = UDim2.new(1, -22, 0, 0)
    d.MouseButton1Click:Connect(function()
        idx = idx % #options + 1
        d.Text = "  " .. options[idx]
        cb(options[idx])
    end)
end

local function addButton(name, cb)
    local r = newRow(name)
    local b = Instance.new("TextButton", r)
    b.Size = UDim2.new(0, 70, 0, 26)
    b.Position = UDim2.new(1, -78, 0.5, -13)
    b.BackgroundColor3 = ACCENT
    b.Text = "Run"
    b.TextColor3 = Color3.new(1, 1, 1)
    b.TextSize = 12
    b.Font = Enum.Font.GothamBold
    corner(b, 6)
    b.MouseButton1Click:Connect(function()
        task.spawn(function()
            local msg = cb()
            if msg then setStatus(msg) end
        end)
    end)
end

local function addInfo(text)
    local fr = Instance.new("Frame", curList)
    fr.Size = UDim2.new(1, -4, 0, 20)
    fr.BackgroundTransparency = 1
    local l = label(fr, text, 11, GRAY)
    l.Size = UDim2.new(1, 0, 1, 0)
    l.Position = UDim2.new(0, 6, 0, 0)
    return l
end

---------------- TAB: Main ----------------
local function addSelector(name, placeholder, onClick)
    local r = newRow(name)
    local d = Instance.new("TextButton", r)
    d.Size = UDim2.new(0, 124, 0, 26)
    d.Position = UDim2.new(1, -132, 0.5, -13)
    d.BackgroundColor3 = Color3.fromRGB(46, 47, 54)
    d.Text = placeholder
    d.TextColor3 = WHITE
    d.TextSize = 12
    d.Font = Enum.Font.Gotham
    d.TextXAlignment = Enum.TextXAlignment.Left
    d.TextTruncate = Enum.TextTruncate.AtEnd
    d.AutoButtonColor = false
    corner(d, 6)
    local pad = Instance.new("UIPadding", d)
    pad.PaddingLeft = UDim.new(0, 8)
    pad.PaddingRight = UDim.new(0, 22)
    local arrow = label(r, "▾", 12, GRAY)
    arrow.Size = UDim2.new(0, 20, 0, 26)
    arrow.Position = UDim2.new(1, -30, 0.5, -13)
    arrow.TextXAlignment = Enum.TextXAlignment.Center
    d.MouseButton1Click:Connect(onClick)
    return function(text) d.Text = text end
end

local function addWideButton(text, cb)
    local r = newRow(nil)
    local b = Instance.new("TextButton", r)
    b.Size = UDim2.new(1, -16, 0, 26)
    b.Position = UDim2.new(0, 8, 0.5, -13)
    b.BackgroundColor3 = ACCENT
    b.Text = text
    b.TextColor3 = Color3.new(1, 1, 1)
    b.TextSize = 12
    b.Font = Enum.Font.GothamBold
    corner(b, 6)
    b.MouseButton1Click:Connect(function()
        task.spawn(function()
            local msg = cb()
            if msg then setStatus(msg) end
        end)
    end)
end

addTab("Main", makeHouse)

addToggle("Auto Chest", chestOn, function(on)
    chestOn = on
    cfg.chest = on
    saveCfg()
    setStatus(on and "Auto Chest: bật" or "Auto Chest: tắt")
end)

addToggle("Auto Enhancement", false, function(on)
    busoOn = on
    busoTries = 0
    if not on then
        local c = lp.Character
        if c and hasBuso(c) then
            task.spawn(function()
                pressBuso()
                setStatus("Enhance: tắt")
            end)
        end
    else
        setStatus("Enhance: bật")
    end
end)

addToggle("Auto Observation", false, function(on)
    kenOn = on
    task.spawn(function()
        local ok = setKen(on)
        if ok then
            setStatus(on and "Observe: bật" or "Observe: tắt")
        else
            setStatus("Không thấy nút Observe")
        end
    end)
end)

chestLabel = addInfo("Rương trong map: 0")
table.insert(statusLabels, addInfo("Sẵn sàng"))

---------------- TAB: Devil Fruit ----------------
addTab("Devil Fruit", makeApple)

addToggle("ESP Fruit", espOn, function(on)
    espOn = on
    cfg.esp = on
    saveCfg()
    if not on then clearESP() end
end)

addDropdown("Teleport Mode", {"Tween", "Instant"}, tpMode, function(v)
    tpMode = v
    cfg.tpMode = v
    saveCfg()
end)

addButton("TP tới trái", tpFruit)

setRandUI = addToggle("Auto Random Fruit", false, function(on)
    randOn = on
    randFails = 0
    if on then setStatus("Auto Random: đang chạy...") end
end)

countLabel = addInfo("Trái trong map: 0")
table.insert(statusLabels, addInfo("Sẵn sàng"))

---------------- TAB: Teleport ----------------
addTab("Teleport", makeOrb)

table.insert(statusLabels, addInfo("Sẵn sàng"))

local selNPC, selIsland
local setNPCText, setIslandText

setNPCText = addSelector("Tp tới NPC", "Chọn NPC", function()
    openPicker("Chọn NPC", getNPCs, function(it)
        selNPC = it
        setNPCText(it.name)
        setStatus("Đã chọn NPC: " .. it.name)
    end)
end)
addWideButton("Dịch chuyển", function() return tpSelected(selNPC, true) end)

setIslandText = addSelector("Tp tới đảo", "Chọn đảo", function()
    openPicker("Chọn đảo", getIslands, function(it)
        selIsland = it
        setIslandText(it.name)
        setStatus("Đã chọn đảo: " .. it.name)
    end)
end)
addWideButton("Dịch chuyển", function() return tpSelected(selIsland, false) end)

---------------- TAB: Sea ----------------
addTab("Sea", makeFish)

local comingSoon = label(curList, "Coming soon", 16, GRAY, Enum.Font.GothamBold)
comingSoon.Size = UDim2.new(1, 0, 0, 90)
comingSoon.TextXAlignment = Enum.TextXAlignment.Center

---------------- TAB: Settings ----------------
addTab("Settings", makeGear)

addToggle("Auto lưu config", cfg.autosave ~= false, function(on)
    cfg.autosave = on
    saveCfg(true)
    setStatus(on and "Auto lưu config: bật" or "Auto lưu config: tắt")
end)

addInfo("File: " .. CFG_FILE)
table.insert(statusLabels, addInfo("Sẵn sàng"))

selectTab("Main")

---------------- Nút bật/tắt GUI ----------------
local toggleBtn = Instance.new("TextButton", gui)
toggleBtn.Size = UDim2.new(0, 34, 0, 34)
toggleBtn.Position = cfg.btn and tableToPos(cfg.btn) or UDim2.new(0, 10, 0.3, 0)
toggleBtn.BackgroundColor3 = BG
toggleBtn.Text = ""
toggleBtn.AutoButtonColor = false
corner(toggleBtn, 17)
local stroke = Instance.new("UIStroke", toggleBtn)
stroke.Color = ACCENT
stroke.Thickness = 1.5
makeApple(toggleBtn, 18, UDim2.new(0.5, -9, 0.5, -9))
makeDraggable(toggleBtn, toggleBtn, function()
    cfg.btn = posToTable(toggleBtn.Position)
    saveCfg()
end)

toggleBtn.MouseButton1Click:Connect(function()
    win.Visible = not win.Visible
end)
btnClose.MouseButton1Click:Connect(function() win.Visible = false end)

local minimized = false
btnMin.MouseButton1Click:Connect(function()
    minimized = not minimized
    side.Visible = not minimized
    content.Visible = not minimized
    win.Size = minimized and UDim2.new(0, 440, 0, 44) or UDim2.new(0, 440, 0, 250)
end)
