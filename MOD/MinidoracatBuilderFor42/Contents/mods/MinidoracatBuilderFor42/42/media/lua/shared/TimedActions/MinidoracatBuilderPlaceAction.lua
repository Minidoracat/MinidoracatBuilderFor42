require "TimedActions/ISBaseTimedAction"

-- 蓋一項（建造請求裡的第 i 項）。參數只放 nonce 與第幾項；項目、朝向、座標都在伺服器收到的請求裡（Server.intent），
-- complete() 只在伺服器跑（單機在本機），交給 MinidoracatBuilder.Server.complete。
-- 這個檔頂層不 require server 的檔（客戶端載不到）：用到時才從全域表找。
MinidoracatBuilderPlaceAction = ISBaseTimedAction:derive("MinidoracatBuilderPlaceAction")

-- 客戶端自己送出的那筆請求（畫面用：轉身、進度條）；伺服器上沒有
local function pending(self)
    local C = MinidoracatBuilder and MinidoracatBuilder.Client
    local b = C and C.pending
    if b and b.n == self.n then return b end
    return nil
end

function MinidoracatBuilderPlaceAction:isValid()
    return self.character:getVehicle() == nil
end

function MinidoracatBuilderPlaceAction:waitToStart()
    local b = pending(self)
    local c = b and b.cells[self.i]
    if c then self.character:faceLocation(c[1], c[2]) end
    return self.character:shouldBeTurning()
end

-- 挖地下室（入口、挖一格）、種在地上的植物與種樹照原版鏟土（ISShovelGround.lua:45-46、BuildingHelper.lua:71-87）：
-- 鏟子只要帶在身上，手上畫它不必裝備（引擎有 override 就畫動作指定的，ModelManager.java:651-663）。override 要在
-- setActionAnim 之前設：狀態封包在 setActionAnim 當下讀手上模型，MP 別人才看得到鏟子（StatePacket.java:60-70）。
-- 建造作弊沒帶鏟子時 shovel 是 nil：徒手挖（getShovelAnim(nil) 回 Dig）。pending 只有送出的那台有，伺服器不跑 start
local function digTag(b)
    if b.kind == "dig" then return "DIG_GRAVE" end
    if b.kind ~= "plant" and b.kind ~= "tree" then return nil end
    for _, t in ipairs(MinidoracatBuilder.Cost.of(b.kind, b.entry.spr, 1).tools) do
        if t == "DIG_PLOW" then return t end
    end
    return nil
end

function MinidoracatBuilderPlaceAction:start()
    local b = pending(self)
    local tag = b and digTag(b)
    if tag then
        local shovel = MinidoracatBuilder.Materials.tool(self.character, tag)
        self:setOverrideHandModels(shovel, nil)
        self:setActionAnim(BuildingHelper.getShovelAnim(shovel))
        self.sound = self.character:playSound("Shoveling")
        return
    end
    self:setActionAnim("Build")
    self.sound = self.character:playSound("Hammering")
end

local function stopSound(self)
    if self.sound and self.sound ~= 0 then self.character:stopOrTriggerSound(self.sound) end
    self.sound = nil
end

function MinidoracatBuilderPlaceAction:stop()
    stopSound(self)
    ISBaseTimedAction.stop(self)
end

function MinidoracatBuilderPlaceAction:perform()
    stopSound(self)
    ISBaseTimedAction.perform(self)
end

function MinidoracatBuilderPlaceAction:complete()
    local S = MinidoracatBuilder and MinidoracatBuilder.Server
    return S ~= nil and S.complete(self.character, self.n, self.i) == true
end

-- 伺服器（與單機）照請求算（即時動作也要等區域系統喚醒）；MP 客戶端照自己送出的項目算，只給進度條用，
-- 完成時間由伺服器決定
function MinidoracatBuilderPlaceAction:getDuration()
    local S = MinidoracatBuilder and MinidoracatBuilder.Server
    if S then return S.duration(self.character, self.n, self.i) end
    if self.character:isTimedActionInstant() then return 1 end
    local b = pending(self)
    return MinidoracatBuilder.Entry.duration(b and b.kind, self.character, b and b.e, b and b.cells[self.i])
end

function MinidoracatBuilderPlaceAction:new(character, n, i)
    local o = ISBaseTimedAction.new(self, character)
    o.n, o.i = n, i
    -- new() 只存欄位；伺服器另外呼叫 getDuration（NetTimedAction.java:70-83）
    if not isServer() then o.maxTime = o:getDuration() end
    return o
end
