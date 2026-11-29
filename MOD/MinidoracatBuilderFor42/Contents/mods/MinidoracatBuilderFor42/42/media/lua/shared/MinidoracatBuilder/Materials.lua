-- 材料：自己找，不收客戶端給的清單。
-- 找的順序照原版建造扣料（buildUtil.consumeMaterial，ISBuildUtil.lua:125-237）：背包（含袋子）→ 周圍 3×3 地上 →
-- 釘子還不夠就拆背包裡的釘子盒 → 周圍 3×3 固定家具的容器（eachBox）。差別：以玩家所在格為中心（原版以建造格為中心），
-- 隔牆、隔關著的門窗的不拿；車廂、屍體、地上的背包不找。
-- 先 plan（只找、不動），物件放好後才 consume，放失敗就不扣。plan／consume 只在伺服器的 complete() 跑，
-- MP 只發生一次。客戶端只用 summary／short／take 給畫面看（同一套找法），伺服器照樣重算。

MinidoracatBuilder = MinidoracatBuilder or {}
local Materials = MinidoracatBuilder.Materials or {}
MinidoracatBuilder.Materials = Materials

local NAILS, NAILS_BOX, PER_BOX = "Base.Nails", "Base.NailsBox", 100 -- 拆盒配方一盒 100 根（recipes_packing.txt:230-260）
-- 缺的耗材（Cost 的 uses）在 missing 裡的鍵＝這個字首＋耗材鍵（例 use:Base.WeldingRods），和 fullType 分開；Messages 照它寫「次」
Materials.USE = "use:"
local USE = Materials.USE
local EMPTY = {}

local function notBroken(item) return not item:isBroken() end
-- 裝著東西的袋子不能當材料（buildUtil.predicateMaterial）；裝著液體的容器也不收（水井收的水桶：原版配方要空容器時寫
-- flags[IsEmpty]，例 recipes_blacksmith_furnaces_i.txt:83；isEmptyOfFluid 沒有流體元件時回 false，InventoryItem.java:5122-5132）
local function usable(item)
    if instanceof(item, "InventoryContainer") then return item:getInventory():getItems():isEmpty() end
    return not item:isFluidContainer() or item:isEmptyOfFluid()
end

-- 玩家所在格與同層周圍 8 格裡走得到、原版安全屋規則准這位玩家拿的格子，逐格交給 fn(sq)，fn 回 true 就停。
-- canReachTo：超過 1 格、不同層、牆、關著的門窗都不算（IsoGridSquare.java:934-956）；isSafehouseAllowLoot 同伺服器搬運
-- 查來源容器（SafeHouse.java:262-264、TransactionManager.java:109-115）。地上物品與容器都走這裡，兩邊才不會判斷不同
local function eachSquare(player, fn)
    local here = player:getCurrentSquare()
    if not here then return end
    local cell, x, y, z = getCell(), here:getX(), here:getY(), here:getZ()
    for dy = -1, 1 do
        for dx = -1, 1 do
            local sq = cell:getGridSquare(x + dx, y + dy, z)
            if sq and here:canReachTo(sq) and SafeHouse.isSafehouseAllowLoot(sq, player) and fn(sq) then return end
        end
    end
end

-- 走得到的地上物品，逐個交給 fn(wo, item)，fn 回 true 就停。裝著東西的袋子不算。plan、summary 都走這裡
local function eachGround(player, fn)
    eachSquare(player, function(sq)
        local list = sq:getWorldObjects()
        for i = 0, list:size() - 1 do
            local wo = list:get(i)
            local item = wo:getItem()
            if item and usable(item) and fn(wo, item) then return true end
        end
    end)
end

-- 家族安全屋（MinidoracatSafehouse.v1）准不准拿這格的容器：API 有拿取位元就照它問；現在只有 USE／MOVE／BUILD／FARM，
-- 分不出能不能拿，所以那格在安全屋裡就只給屋主拿。沒裝那個 MOD 只照原版（eachSquare）
local TAKE_OPTS = { label = "MinidoracatBuilder:take", preview = true }
local function familyAllows(player, sq)
    local api = MinidoracatSafehouse and MinidoracatSafehouse.v1
    if not (api and api.API_MAJOR == 1) then return true end
    local bit = type(api.BITS) == "table" and api.BITS.TAKE
    if bit and type(api.CAPABILITIES) == "table" and api.CAPABILITIES.denies == true then
        return not api.denies(player, sq:getX(), sq:getY(), sq:getZ(), bit, TAKE_OPTS)
    end
    local sh = SafeHouse.getSafeHouse(sq)
    return sh == nil or sh:getOwner() == player:getUsername()
end

-- 周圍 3×3 可拿的固定家具容器，逐個交給 fn(c, obj, sq)，fn 回 true 就停。同原版拿取視窗（ISInventoryPage.lua:1726-1745）：
-- 格上物件的每個容器都算，上鎖的不算（ItemContainer.isLockedToCharacter 轉給 IsoThumpable，ItemContainer.java:3888）。
-- 順序固定：北到南、西到東，格內照物件順序，物件內照容器順序
local function eachBox(player, fn)
    eachSquare(player, function(sq)
        if not familyAllows(player, sq) then return end
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            for k = 0, o:getContainerCount() - 1 do
                local c = o:getContainerByIndex(k)
                if c and not c:isLockedToCharacter(player) and fn(c, o, sq) then return true end
            end
        end
    end)
end

-- 可拿的容器清單（summary 懶查用，一次摘要只走一次）
local function boxList(player)
    local out = {}
    eachBox(player, function(c) out[#out + 1] = c end)
    return out
end

-- 只收 want（fullType → 還缺幾個，會被扣）裡的種類與數量。回 fullType → { IsoWorldInventoryObject, ... }
local function groundItems(player, want)
    local out = {}
    eachGround(player, function(wo, item)
        local ft = item:getFullType()
        local need = want[ft]
        if need and need > 0 then
            local bucket = out[ft] or {}
            out[ft] = bucket
            bucket[#bucket + 1] = wo
            want[ft] = need - 1
        end
    end)
    return out
end

-- 每種幾個。summary 用：地上掃一次，不是每種材料各掃一次（視窗每秒重算，查過的材料常有 25 種）。
local function groundCounts(player)
    local out = {}
    eachGround(player, function(_, item)
        local ft = item:getFullType()
        out[ft] = (out[ft] or 0) + 1
    end)
    return out
end

-- 帶著沒壞的這種工具（ItemTag 欄位名；這個版本沒有的標籤當沒帶）。plan 與 summary 共用，兩邊才不會判斷不同。
-- 噴槍另外照型別找：42.21 的 item BlowTorch 沒有 Tags（scripts/generated/items/drainable.txt），沒有物品帶這個標籤，
-- 原版自己也照型別找（ISMoveableSpriteProps.lua:4-6、ISVehicleMenu.lua:880）。原版拆解還要燃料（uses ≥ 1）；
-- 這裡工具不消耗（使用者 2026-10-27 決定），所以不看燃料，空的噴槍也算。硬核「原版材料」打開時燃料另照耗材
-- （Cost 的 uses、findUses）扣，那裡才看次數。
local BY_TYPE = { BLOW_TORCH = "BlowTorch" }
local function hasTool(inv, name)
    local tag = ItemTag[name]
    if tag ~= nil and inv:getFirstTagEvalRecurse(tag, notBroken) ~= nil then return true end
    local ty = BY_TYPE[name]
    return ty ~= nil and inv:getFirstTypeEvalRecurse(ty, notBroken) ~= nil
end

-- 缺的工具（ItemTag 欄位名陣列）；都帶著回 nil。拆除也用（和蓋的時候一樣的工具，使用者 2026-10-28 選）
function Materials.missingTools(player, tools)
    local inv, out = player:getInventory(), nil
    for _, name in ipairs(tools) do
        if not hasTool(inv, name) then
            out = out or {}
            out[#out + 1] = name
        end
    end
    return out
end

-- 背包（含袋子）裡第一把沒壞、帶這個標籤（ItemTag 欄位名）的工具，同 hasTool 的找法；沒有回 nil。
-- 挖地下室的動作畫在手上的鏟子（PlaceAction:start）與 wear 磨的是同一把
function Materials.tool(player, name)
    local tag = ItemTag[name]
    return tag ~= nil and player:getInventory():getFirstTagEvalRecurse(tag, notBroken) or nil
end

-- 挖地下室磨鏟子（使用者 2026-11-25；其他工具照舊不消耗）：Materials.tool 找到的那把
-- 擲 n 次 damageCheck(0, 2, false)，同原版十字鎬、大鎚（ISPickAxeGroundCoverItem.lua:150：每次以 1／(ConditionLowerChance×2)
-- 的機率掉 1 點，InventoryItem.java:4553-4570）；有掉就同步給客戶端（同 ISShovelGround.lua:109）。建造作弊不擲
function Materials.wear(player, name, n)
    if Materials.cheat(player) then return end
    local item = Materials.tool(player, name)
    if not item then return end
    local lost = false
    for _ = 1, n do
        if item:damageCheck(0, 2, false) then lost = true end
    end
    if lost then sendItemStats(item) end
end

-- 硬核「原版材料」的耗材（Cost 的 uses）：照次數用，背包（含袋子）先、周圍 3×3 地上再、旁邊的容器最後（原版 consumeMaterial
-- 的 use: 只到地上，ISBuildUtil.lua:196-224）。tag:base:concrete 照標籤找（黏土漿、混凝土，鐵桶木桶都算），其他鍵是 fullType。
local USE_TAG = { ["tag:base:concrete"] = "CONCRETE" }
local function isUse(key, item)
    local tag = USE_TAG[key]
    if not tag then return item:getFullType() == key end
    return ItemTag[tag] ~= nil and item:hasTag(ItemTag[tag])
end
-- 找到 n 次為止：身上 → 地上 → 旁邊的容器（頂層，不進箱裡的袋子）。回 { { item, n＝用幾次, 在哪（c＝所在容器，
-- 家具容器的另有 o、sq；地上的是 wo、sq）}, ... }, 找到幾次。summary 傳 math.huge 數全部；carried＝不找容器（同 summary）
local function findUses(player, key, n, carried)
    local out, got = {}, 0
    local function take(item, wo, o, sq)
        local u = item:getCurrentUses()
        if u > 0 then
            local k = math.min(u, n - got)
            out[#out + 1] = { item = item, n = k, c = not wo and item:getContainer() or nil, o = o, wo = wo,
                sq = sq or wo and wo:getSquare() or nil }
            got = got + k
        end
        return got >= n
    end
    local inv, tag = player:getInventory(), USE_TAG[key]
    local tagObj = tag and ItemTag[tag]
    if tag and tagObj == nil then return out, got end
    local list = tag and inv:getAllTagRecurse(tagObj, ArrayList.new()) or inv:getAllTypeRecurse(key)
    for i = 0, list:size() - 1 do
        if take(list:get(i), nil, nil, nil) then return out, got end
    end
    local done = false
    eachGround(player, function(wo, item)
        done = isUse(key, item) and take(item, wo, nil, nil)
        return done
    end)
    if done or carried then return out, got end
    eachBox(player, function(c, o, sq)
        local l = tag and c:getAllTag(tagObj, ArrayList.new()) or c:getAllType(key)
        for i = 0, l:size() - 1 do
            if take(l:get(i), nil, o, sq) then return true end
        end
    end)
    return out, got
end

local function anyShort(short)
    for _, k in pairs(short) do if k > 0 then return true end end
    return false
end

-- cost＝Cost.sum 的結果。回 plan，或 nil, missing（fullType → 還差幾個；耗材 use:鍵 → 還差幾次）, tools（缺的 ItemTag 欄位名）。
-- plan.from 記下每一件（take、boxes）在哪個容器（家具容器的另記家具 o 與格子 sq）、地上的在哪一格，給 held 重驗、log 用
function Materials.plan(player, cost)
    local inv = player:getInventory()
    local missingTools = Materials.missingTools(player, cost.tools)
    local take, from, short, nearby = {}, {}, {}, false
    local function keep(into, item, o, sq)
        into[#into + 1] = item
        from[#from + 1] = { item = item, c = item:getContainer(), o = o, sq = sq }
        nearby = nearby or o ~= nil
    end
    for ft, n in pairs(cost.items) do
        local got = inv:getSomeTypeEvalRecurse(ft, usable, n)
        for i = 0, got:size() - 1 do keep(take, got:get(i), nil, nil) end
        if got:size() < n then short[ft] = n - got:size() end
    end
    local ground, boxes, left = {}, {}, 0
    if anyShort(short) then
        local want = {}
        for ft, k in pairs(short) do want[ft] = k end
        for ft, list in pairs(groundItems(player, want)) do
            for _, wo in ipairs(list) do
                ground[#ground + 1] = wo
                from[#from + 1] = { wo = wo, sq = wo:getSquare() }
            end
            short[ft] = short[ft] - #list
        end
        local nails = short[NAILS]
        if nails and nails > 0 then
            local got = inv:getSomeTypeEvalRecurse(NAILS_BOX, usable, math.ceil(nails / PER_BOX))
            for i = 0, got:size() - 1 do keep(boxes, got:get(i), nil, nil) end
            short[NAILS] = nails - got:size() * PER_BOX
        end
    end
    -- 旁邊的容器（eachBox 的順序）：先拿同種物品，釘子還不夠再拆容器裡的釘子盒
    if anyShort(short) then
        eachBox(player, function(c, o, sq)
            for ft, k in pairs(short) do
                if k > 0 then
                    local got = c:getSomeTypeEval(ft, usable, k)
                    for i = 0, got:size() - 1 do keep(take, got:get(i), o, sq) end
                    short[ft] = k - got:size()
                end
            end
            return not anyShort(short)
        end)
    end
    if (short[NAILS] or 0) > 0 then
        eachBox(player, function(c, o, sq)
            local got = c:getSomeTypeEval(NAILS_BOX, usable, math.ceil(short[NAILS] / PER_BOX))
            for i = 0, got:size() - 1 do keep(boxes, got:get(i), o, sq) end
            short[NAILS] = short[NAILS] - got:size() * PER_BOX
            return short[NAILS] <= 0
        end)
    end
    if (short[NAILS] or 0) < 0 then left = -short[NAILS] end -- 拆開的盒子用剩的釘子
    local missing
    for ft, k in pairs(short) do
        if k > 0 then
            missing = missing or {}
            missing[ft] = k
        end
    end
    local uses = {}
    for key, n in pairs(cost.uses or EMPTY) do
        local found, got = findUses(player, key, n, nil)
        for _, u in ipairs(found) do
            uses[#uses + 1] = u
            nearby = nearby or u.o ~= nil
        end
        if got < n then
            missing = missing or {}
            missing[USE .. key] = n - got
        end
    end
    if missing or missingTools then return nil, missing, missingTools end
    return { take = take, ground = ground, boxes = boxes, left = left, uses = uses, from = from, nearby = nearby }
end

-- 那一件還在 plan 找到它的地方嗎：地上的還在那一格；容器裡的還在那個容器，家具容器的那件家具也還在格上
local function there(e)
    if e.wo then return e.sq ~= nil and e.sq:getWorldObjects():contains(e.wo) end
    return e.item:getContainer() == e.c and (e.o == nil or e.o:getObjectIndex() ~= -1)
end

-- plan 找到的每一件此刻都還在原處、耗材次數還夠嗎。Server.complete 在物件放好、舊的拆掉之後，扣料之前問：
-- 不成立就撤回這一項、回缺料，不會蓋了沒扣，也不會扣到別處的東西
function Materials.held(plan)
    for _, e in ipairs(plan.from) do
        if not there(e) then return false end
    end
    for _, u in ipairs(plan.uses) do
        if not there(u) or u.item:getCurrentUses() < u.n then return false end
    end
    return true
end

-- 從旁邊容器拿的（伺服器 log 用）："x,y,z:fullTypexN+...;..."，格子與種類都照拿的順序；沒有回 ""
function Materials.boxLine(plan)
    local order, at = {}, {}
    local function add(sq, ft, n)
        local k = sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()
        local t = at[k]
        if not t then
            t = { keys = {}, n = {} }
            at[k], order[#order + 1] = t, k
        end
        if not t.n[ft] then t.keys[#t.keys + 1] = ft end
        t.n[ft] = (t.n[ft] or 0) + n
    end
    for _, e in ipairs(plan.from) do
        if e.o then add(e.sq, e.item:getFullType(), 1) end
    end
    for _, u in ipairs(plan.uses) do
        if u.o then add(u.sq, USE .. u.item:getFullType(), u.n) end
    end
    local parts = {}
    for i, k in ipairs(order) do
        local t, list = at[k], {}
        for j, ft in ipairs(t.keys) do list[j] = ft .. "x" .. t.n[ft] end
        parts[i] = k .. ":" .. table.concat(list, "+")
    end
    return table.concat(parts, ";")
end

-- 建造作弊（不扣料、不要工具）。多人兩端都只認 isBuildCheat：伺服器上要 UseBuildCheat 能力才開得了
-- （ExtraInfoPacket.java:275-278），客戶端的 Lua 全域伺服器看不到。單機另認原版的 ISBuildMenu.cheat：debug 選單
-- 「Build Cheat」和管理面板的按鈕只設它（ISGeneralCheats.lua:16、ISAdminPanelUI.lua:255），debug 模式預設開
-- （ISBuildMenu.lua:2），原版建造也認它（ISBuildingObject.lua:386-389）。
function Materials.cheat(player)
    if player:isBuildCheat() then return true end
    return not isClient() and not isServer() and ISBuildMenu ~= nil and ISBuildMenu.cheat == true
end

-- 玩家此刻可用材料的摘要（客戶端預覽、目錄變暗用；不動任何東西）。和 plan 同一套找法：背包（含袋子）＋周圍 3×3
-- 走得到、可拿的地上物品＋旁邊可拿的家具容器（頂層），Base.Nails 另加背包與容器裡的釘子盒每盒 100 根。
-- S.items[fullType]＝數量、S.uses[耗材鍵]＝次數、S.tools[ItemTag 欄位名]＝true|false、S.levels[技能 ID]＝等級（硬核
-- 「需要技能」，Check.affordable 讀），都是第一次讀到才查（每種一次 Java 查詢，之後讀表），所以 pairs(S.items) 只列出
-- 查過的種類。S.parts[fullType]＝{ 身上, 地上, 旁邊的容器 }（讀過 S.items 那一種才有）。S.cheat＝建造作弊
-- （Materials.cheat；伺服器不扣料，Check 看它）。容器清單第一次讀材料時走一次，之後每種材料每個容器一次 Java 查詢。
-- 第二個參數 carried＝true：不算旁邊的容器（照圖蓋挑批：蓋的位置不一定搆得到現在旁邊的箱子，它照自己的材料箱去拿）。
-- 背包用 getCountTypeEvalRecurse：和 plan 的 getSomeTypeEvalRecurse 走同一套遞迴、同一個 predicate
-- （ItemContainer.java:1315-1348,1364-1391,1405-1408,1483-1486）；容器用不遞迴的 getCountTypeEval／getSomeTypeEval。
function Materials.summary(player, ...)
    local carried = ...
    local inv = player:getInventory()
    local ground, boxes
    local parts = {}
    local items = setmetatable({}, { __index = function(t, ft)
        ground = ground or groundCounts(player)
        boxes = boxes or (carried and EMPTY or boxList(player))
        local mine, box = inv:getCountTypeEvalRecurse(ft, usable), 0
        for _, c in ipairs(boxes) do box = box + c:getCountTypeEval(ft, usable) end
        if ft == NAILS then
            mine = mine + inv:getCountTypeEvalRecurse(NAILS_BOX, usable) * PER_BOX
            for _, c in ipairs(boxes) do box = box + c:getCountTypeEval(NAILS_BOX, usable) * PER_BOX end
        end
        local floor = ground[ft] or 0
        parts[ft] = { mine, floor, box }
        local n = mine + floor + box
        rawset(t, ft, n)
        return n
    end })
    local uses = setmetatable({}, { __index = function(t, key)
        local _, n = findUses(player, key, math.huge, carried)
        rawset(t, key, n)
        return n
    end })
    local tools = setmetatable({}, { __index = function(t, name)
        local v = hasTool(inv, name)
        rawset(t, name, v)
        return v
    end })
    local levels = setmetatable({}, { __index = function(t, perk)
        local v = player:getPerkLevel(Perks.FromString(perk))
        rawset(t, perk, v)
        return v
    end })
    return { items = items, uses = uses, tools = tools, levels = levels, parts = parts, cheat = Materials.cheat(player),
        player = player }
end

-- 拖曳預覽用掉的材料（摘要 S 與照順序扣過的副本 work 的差）裡，身上與地上不夠、要從旁邊容器拿的：fullType → 數量；
-- 沒有回 nil。照 plan 的順序（身上 → 地上 → 容器）
function Materials.fromBoxes(S, work)
    local out
    for ft, left in pairs(work.items) do
        local p = S.parts[ft]
        local n = p and math.min(S.items[ft] - left - p[1] - p[2], p[3]) or 0
        if n > 0 then
            out = out or {}
            out[ft] = n
        end
    end
    return out
end

-- 兩份摘要對已經查過的東西一樣嗎：只比 a 查過的種類、耗材、工具與技能等級（b 照樣懶查）。介面用它判斷要不要清掉
-- 缺料標示（升級後技能不夠的標示要跟著消）。換了角色（死掉重生）不算一樣：懶查表綁著建它的那個角色。
function Materials.same(a, b)
    if not a or not b or a.cheat ~= b.cheat or a.player ~= b.player then return false end
    for k, v in pairs(a.items) do
        if b.items[k] ~= v then return false end
    end
    for k, v in pairs(a.tools) do
        if b.tools[k] ~= v then return false end
    end
    for k, v in pairs(a.uses) do
        if b.uses[k] ~= v then return false end
    end
    for k, v in pairs(a.levels or {}) do
        if b.levels[k] ~= v then return false end
    end
    return true
end

-- 摘要夠不夠付 cost（Cost.sum 的結果）。回 missing（fullType → 還差幾個；耗材是 use:鍵 → 還差幾次）或 nil、
-- tools（缺的 ItemTag 欄位名）或 nil；同一個玩家狀態下，和 plan 的 missing、tools 相同（plan 成功時兩個都是 nil）。
-- 不看建造作弊。
function Materials.short(S, cost)
    local missingTools, missing
    for _, name in ipairs(cost.tools) do
        if not S.tools[name] then
            missingTools = missingTools or {}
            missingTools[#missingTools + 1] = name
        end
    end
    for ft, n in pairs(cost.items) do
        local have = S.items[ft]
        if have < n then
            missing = missing or {}
            missing[ft] = n - have
        end
    end
    for key, n in pairs(cost.uses or EMPTY) do
        local have = S.uses[key]
        if have < n then
            missing = missing or {}
            missing[USE .. key] = n - have
        end
    end
    return missing, missingTools
end

-- 從摘要扣掉 cost.items 與耗材（拖曳時照順序逐格累計：前面的格子用掉的，後面的不能再算）；不夠的扣到 0
function Materials.take(S, cost)
    for ft, n in pairs(cost.items) do
        local left = S.items[ft] - n
        S.items[ft] = left > 0 and left or 0
    end
    for key, n in pairs(cost.uses or EMPTY) do
        local left = S.uses[key] - n
        S.uses[key] = left > 0 and left or 0
    end
end

-- 伺服器上 sendRemoveItemFromContainer 只送封包，要先 Remove（pitfalls：伺服器端 send 不動容器）
local function removeItem(player, item)
    player:removeFromHands(item)
    local c = item:getContainer()
    if c then
        c:Remove(item)
        sendRemoveItemFromContainer(c, item)
    end
end

-- 照 plan 扣掉。拆開的釘子盒，用剩的釘子放回背包（buildUtil.openNailsBox）。耗材照次數用：原版建造同一個函式
-- （buildUtil.useDrainable，ISBuildUtil.lua:114-120；UseAndSync 同步給客戶端，用完照原版換成空桶）
function Materials.consume(player, plan)
    for _, item in ipairs(plan.take) do removeItem(player, item) end
    for _, wo in ipairs(plan.ground) do
        local sq = wo:getSquare()
        if sq then sq:transmitRemoveItemFromSquare(wo) end
    end
    for _, box in ipairs(plan.boxes) do removeItem(player, box) end
    if plan.left > 0 then
        local inv = player:getInventory()
        sendAddItemsToContainer(inv, inv:AddItems(NAILS, plan.left))
    end
    local uses = plan.uses or EMPTY
    for _, u in ipairs(uses) do
        buildUtil.useDrainable(u.item, u.n)
        -- 家具容器裡用掉一部分的：UseAndSync 只同步玩家身上的（DrainableComboItem.java:388-398），另照所在格送給附近的客戶端
        -- （GameServer.java:3172-3200）；用完換空桶的 UseAndSync 自己送（sendReplaceItemInContainer，GameServer.java:2463-2485）
        if u.o and u.item:getContainer() then sendItemStats(u.item) end
    end
    -- 單機地上、旁邊容器的少了，物品欄要重畫（ISBuildUtil.lua:290-296）；MP 由移除封包觸發 OnContainerUpdate
    -- （RemoveItemFromSquarePacket.java:83-94；容器的 sendRemoveItemFromContainer 對家具容器送給附近的客戶端，GameServer.java:2487-2503）
    if (#plan.ground > 0 or #uses > 0 or plan.nearby) and not isServer() and ISInventoryPage then ISInventoryPage.dirtyUI() end
end

return Materials
