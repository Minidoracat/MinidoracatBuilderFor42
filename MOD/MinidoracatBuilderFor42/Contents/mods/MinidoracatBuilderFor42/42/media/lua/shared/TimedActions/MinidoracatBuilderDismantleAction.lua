require "TimedActions/ISBaseTimedAction"

-- 拆一件（拆除請求清單裡的第 i 件）。參數只放 nonce 與第幾件；拆哪一件在伺服器收到的拆除請求裡（Server.dismantleIntent），
-- complete() 只在伺服器跑（單機在本機），交給 MinidoracatBuilder.Server.dismantle。
-- 這個檔頂層不 require server 的檔（客戶端載不到）：用到時才從全域表找。
MinidoracatBuilderDismantleAction = ISBaseTimedAction:derive("MinidoracatBuilderDismantleAction")

-- 客戶端自己送出的那筆拆除請求裡的第 i 件（Client.pendingUnbuild.list[i]：畫面用，轉身、進度條、動作外觀）；伺服器上沒有
local function pending(self)
    local C = MinidoracatBuilder and MinidoracatBuilder.Client
    local b = C and C.pendingUnbuild
    if b and b.n == self.n then return b.list[self.i] end
    return nil
end

local function wireRoute(it)
    local r = it and it.route
    if r == "scrap" or r == "s" then return "s" end
    if r == "h" then return "h" end
    return nil
end

local function findTarget(it)
    if not it then return nil, nil end
    local sq = getCell():getGridSquare(it.x, it.y, it.z)
    if not sq then return nil, nil end
    local o = it.obj
    if o and sq:getObjects():contains(o) then
        local spr = o:getSprite()
        if spr and spr:getName() == it.name then return o, sq end
    end
    local r = wireRoute(it)
    if r then
        local D = MinidoracatBuilder.Dismantle
        return D and D.findVanilla(sq, it.name, r) or nil, sq
    end
    return o, sq
end

-- 那件已經不在（被別人拆了）也不算無效：isValid 回 false 時引擎停下動作、清掉整個佇列（ISBaseTimedAction.stop →
-- resetQueue），一區拆除後面的就都不拆了。照樣進 complete()，伺服器回 GONE 跳過這一件（施工時間見 Server.dismantleDuration）。
function MinidoracatBuilderDismantleAction:isValid()
    return self.character:getVehicle() == nil
end

function MinidoracatBuilderDismantleAction:waitToStart()
    local it = pending(self)
    if it then self.character:faceLocation(it.x, it.y) end
    return self.character:shouldBeTurning()
end

function MinidoracatBuilderDismantleAction:start()
    local it = pending(self)
    local r = wireRoute(it)
    self._route = r
    if r == "s" then
        local obj = findTarget(it)
        local props = obj and ISMoveableSpriteProps and ISMoveableSpriteProps.fromObject(obj)
        if props and props.getScrapSound then self.sound = props:getScrapSound(self.character) end
        local isFloor = obj and obj:isFloor()
        if props and props.startScrapAction and props:startScrapAction(self) then
            -- 由原版屬性設定動作與手上工具
        elseif self.character:hasEquippedTag(ItemTag.BLOW_TORCH) then
            self:setActionAnim(isFloor and "BlowTorchFloor" or "BlowTorch")
            self:setOverrideHandModels(self.character:getPrimaryHandItem(), nil)
        elseif self.character:hasEquippedTag(ItemTag.HAMMER) then
            self:setActionAnim(isFloor and "BuildLow" or "Build")
            self:setOverrideHandModels(self.character:getPrimaryHandItem(), nil)
        else
            self:setActionAnim(CharacterActionAnims.Disassemble)
            self:setOverrideHandModels("Screwdriver", nil)
        end
        return
    elseif r == "h" then
        self.caloriesModifier = 8
        local obj = findTarget(it)
        local p = obj and obj:getProperties()
        if p and p:has(IsoFlagType.solidfloor) then
            self:setActionAnim("DestroyFloor")
        else
            self:setActionAnim(CharacterActionAnims.Destroy)
        end
        addSound(self.character, self.character:getX(), self.character:getY(), self.character:getZ(), 20, 10)
        return
    end
    self:setActionAnim("Build")
    self.sound = self.character:playSound("Hammering")
end

function MinidoracatBuilderDismantleAction:animEvent(event, parameter)
    if self._route ~= "h" then return end
    if event == "PlaySwingSound" then
        local sledge = self.character:getPrimaryHandItem()
        if sledge and sledge.getSwingSound then self.character:playSound(sledge:getSwingSound()) end
    elseif event == "PlayHitSound" then
        local sledge = self.character:getPrimaryHandItem()
        if not instanceof(sledge, "HandWeapon") then return end
        self.character:setMeleeHitSurface("Default")
        self.character:playSound(sledge:getDoorHitSound())
        self.character:addCombatMuscleStrain(sledge)
    end
end

local function stopSound(self)
    if self.sound and self.sound ~= 0 then self.character:stopOrTriggerSound(self.sound) end
    self.sound = nil
end

function MinidoracatBuilderDismantleAction:stop()
    stopSound(self)
    ISBaseTimedAction.stop(self)
end

function MinidoracatBuilderDismantleAction:perform() -- 只在客戶端（與單機）跑
    stopSound(self)
    MinidoracatBuilder.Client.performed(self.n, self.i)
    ISBaseTimedAction.perform(self)
end

function MinidoracatBuilderDismantleAction:complete()
    local S = MinidoracatBuilder and MinidoracatBuilder.Server
    return S ~= nil and S.dismantle(self.character, self.n, self.i) == true
end

-- 伺服器（與單機）照請求算（Server.dismantleDuration：原版路線收下時就不在、或綁的那件已不在時 1）；MP 客戶端照自己送出的
-- 那件算，只給進度條用，完成時間由伺服器決定：本工具與原版拆解找不到那件時 1，大鎚只看角色
function MinidoracatBuilderDismantleAction:getDuration()
    local S = MinidoracatBuilder and MinidoracatBuilder.Server
    if S then return S.dismantleDuration(self.character, self.n, self.i) end
    if self.character:isTimedActionInstant() then return 1 end
    local it = pending(self)
    if it and it.route == "repair" then
        return MinidoracatBuilder.Client.still(it) and MinidoracatBuilder.Entry.duration(it.kind, self.character) or 1
    end
    local r = wireRoute(it)
    if r == "h" then
        -- 原版大鎚的時間只看角色（ISDestroyStuffAction:getDuration）：角落牆第二面排隊時還不存在，也照這個算
        local ok, ticks = pcall(ISDestroyStuffAction.getDuration, { character = self.character })
        return (ok and type(ticks) == "number" and ticks >= 1) and ticks or 1
    end
    if r then
        local obj, sq = findTarget(it)
        if not obj then return 1 end
        local ok, ticks = pcall(function() return ISMoveablesAction:new(self.character, sq, "scrap", nil, obj, nil, nil, nil):getDuration() end)
        return (ok and type(ticks) == "number" and ticks >= 1) and ticks or 1
    end
    local D = MinidoracatBuilder.Dismantle
    local sq = it and getCell():getGridSquare(it.x, it.y, it.z)
    if not (sq and (D.find(sq, it.name) or D.hung(sq, it.name))) then return 1 end
    return MinidoracatBuilder.Entry.duration(it.kind, self.character)
end

function MinidoracatBuilderDismantleAction:new(character, n, i)
    local o = ISBaseTimedAction.new(self, character)
    o.n, o.i = n, i
    -- new() 只存欄位；伺服器另外呼叫 getDuration（NetTimedAction.java:70-83）
    if not isServer() then
        local it = pending(o)
        if wireRoute(it) == "h" then o.caloriesModifier = 8 end
        o.maxTime = o:getDuration()
    end
    return o
end
