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
-- 整件材料只收剩餘次數滿的（吃過的、挖過的土袋、用過的噴槍不算一件；一般物品 1／1）：拆掉照一件全新的退
local function whole(item) return usable(item) and item:getCurrentUses() >= item:getMaxUses() end
-- 另要全新：管理員逐項覆寫寫進來、這一項自動成本不收的種類（cost.strict，Cost.forItem）。工具類收磨損的、拆掉退全新的。
-- 全新＝本體耐久滿，有工具頭的工具頭耐久也滿，有鋒利度的鋒利度滿（新品 1.0，InventoryItem.hasHeadCondition／hasSharpness；
-- 修理次數只有 get、沒有新品值可比，不看）
local function full(item)
    return item:getCondition() >= item:getConditionMax()
        and (not item:hasHeadCondition() or item:getHeadCondition() >= item:getHeadConditionMax())
        and (not item:hasSharpness() or item:getSharpness() >= 1)
end
local function pristine(item) return whole(item) and full(item) end
local function predOf(cost, ft) return cost.strict and cost.strict[ft] and pristine or whole end
-- 摘要裡「耐久也滿」那一份的鍵（Materials.short 與建造視窗的材料列照 cost.strict 讀這一份）
local FULL = "full:"
local function keyOf(cost, ft) return cost.strict and cost.strict[ft] and FULL .. ft or ft end
Materials.keyOf = keyOf
-- 照圖蓋從材料箱搬材料照同一套判斷（Runner）
Materials.whole, Materials.pristine, Materials.FULL = whole, pristine, FULL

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

-- 周圍 3×3 可拿的固定家具容器，逐個交給 fn(c, obj, sq)，fn 回 true 就停。同原版拿取視窗（ISInventoryPage.lua:1726-1745）：
-- 格上物件的每個容器都算，上鎖的不算（ItemContainer.isLockedToCharacter 轉給 IsoThumpable，ItemContainer.java:3888）。
-- 順序固定：北到南、西到東，格內照物件順序，物件內照容器順序。
-- 家族安全屋（MinidoracatSafehouse）不另外問：它底下就有一間原版安全屋，名單是有成員資格的人（它的 docs/public-api.md），
-- eachSquare 的原版檢查已經只准成員；它也沒有管開箱拿東西的權限位元，成員本來就能用原版拿取視窗從這些箱子拿。
-- 在安全屋裡能不能蓋照舊由 Check.item 查 BUILD 位元
local function eachBox(player, fn)
    eachSquare(player, function(sq)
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

-- 只收 want（fullType → 還缺幾個，會被扣）裡的種類與數量，跳過 reserved 裡的（plan 這次已預留的）、記進 reserved。
-- 回 fullType → { IsoWorldInventoryObject, ... }
local function groundItems(player, want, cost, reserved)
    local out = {}
    eachGround(player, function(wo, item)
        local ft = item:getFullType()
        local need = want[ft]
        if need and need > 0 and not reserved[item] and predOf(cost, ft)(item) then
            reserved[item] = true
            local bucket = out[ft] or {}
            out[ft] = bucket
            bucket[#bucket + 1] = wo
            want[ft] = need - 1
        end
    end)
    return out
end

-- 每種幾個（FULL 字首的是耐久也滿的）。summary 用：地上掃一次，不是每種材料各掃一次（視窗每秒重算，查過的材料常有 25 種）。
local function groundCounts(player)
    local out = {}
    eachGround(player, function(_, item)
        if not whole(item) then return end
        local ft = item:getFullType()
        out[ft] = (out[ft] or 0) + 1
        if full(item) then out[FULL .. ft] = (out[FULL .. ft] or 0) + 1 end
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

-- 照次數收的（Cost 的 uses：硬核「原版材料」、天然地面的袋子、管理員寫成照次數收的）：背包（含袋子）先、周圍 3×3 地上再、旁邊的
-- 容器最後（原版 consumeMaterial 的 use: 只到地上，ISBuildUtil.lua:196-224）；同一處先用剩一部分的，滿的留給收整件的。
-- tag:base:concrete 照標籤找（黏土漿、混凝土，鐵桶木桶都算），其他鍵是 fullType。
local USE_TAG = { ["tag:base:concrete"] = "CONCRETE" }
local function isUse(key, item)
    local tag = USE_TAG[key]
    if not tag then return item:getFullType() == key end
    return ItemTag[tag] ~= nil and item:hasTag(ItemTag[tag])
end
-- 找到 n 次為止：身上 → 地上 → 旁邊的容器（頂層，不進箱裡的袋子）。回 { { item, n＝用幾次, 在哪（c＝所在容器，
-- 家具容器的另有 o、sq；地上的是 wo、sq）}, ... }, 找到幾次。summary 傳 math.huge 數全部；carried＝不找容器（同 summary）。
-- reserved＝plan 這次已預留的物品（跳過，用到的也記進去：同一件不會同時是整件材料又是耗材）；summary 傳 nil
local function findUses(player, key, n, carried, reserved)
    local out, got = {}, 0
    local some, full, nSome, nFull = {}, {}, 0, 0 -- 這一處找到的：剩一部分的、滿的，各幾次（夠了就不再收）
    local function add(item, wo, o, sq)
        if nSome >= n - got then return end
        local u = not (reserved and reserved[item]) and item:getCurrentUses() or 0
        if u <= 0 then return end
        local list = some
        if u < item:getMaxUses() then
            nSome = nSome + u
        elseif nFull < n - got then
            list, nFull = full, nFull + u
        else
            return
        end
        list[#list + 1] = { item = item, n = u, c = not wo and item:getContainer() or nil, o = o, wo = wo,
            sq = sq or wo and wo:getSquare() or nil }
    end
    local function take() -- 這一處找完了，從裡面拿到夠為止；夠了回 true
        for _, list in ipairs({ some, full }) do
            for _, e in ipairs(list) do
                if got >= n then return true end
                e.n = math.min(e.n, n - got)
                got = got + e.n
                out[#out + 1] = e
                if reserved then reserved[e.item] = true end
            end
        end
        some, full, nSome, nFull = {}, {}, 0, 0
        return got >= n
    end
    local inv, tag = player:getInventory(), USE_TAG[key]
    local tagObj = tag and ItemTag[tag]
    if tag and tagObj == nil then return out, got end
    local list = tag and inv:getAllTagRecurse(tagObj, ArrayList.new()) or inv:getAllTypeRecurse(key)
    for i = 0, list:size() - 1 do add(list:get(i), nil, nil, nil) end
    if take() then return out, got end
    eachGround(player, function(wo, item)
        if isUse(key, item) then add(item, wo, nil, nil) end
    end)
    if take() or carried then return out, got end
    eachBox(player, function(c, o, sq)
        local l = tag and c:getAllTag(tagObj, ArrayList.new()) or c:getAllType(key)
        for i = 0, l:size() - 1 do add(l:get(i), nil, o, sq) end
    end)
    take()
    return out, got
end

local function anyShort(short)
    for _, k in pairs(short) do if k > 0 then return true end end
    return false
end

-- cost＝Cost.sum 的結果。回 plan，或 nil, missing（fullType → 還差幾個；耗材 use:鍵 → 還差幾次）, tools（缺的 ItemTag 欄位名）。
-- plan.from 記下每一件（take、boxes）在哪個容器（家具容器的另記家具 o 與格子 sq）、地上的在哪一格，給 held 重驗、log 用。
-- 同一件物品只用一次（reserved，物品當鍵）：整件材料先挑、再拆釘子盒、最後耗材，後面的找法跳過前面挑走的
function Materials.plan(player, cost)
    local inv = player:getInventory()
    local missingTools = Materials.missingTools(player, cost.tools)
    local take, from, short, nearby, reserved, preds = {}, {}, {}, false, {}, {}
    local function free(ft) -- 這種材料的條件（predOf），而且這次還沒預留
        local p = preds[ft]
        if not p then
            local base = predOf(cost, ft)
            p = function(item) return not reserved[item] and base(item) end
            preds[ft] = p
        end
        return p
    end
    local function keep(into, item, o, sq)
        reserved[item] = true
        into[#into + 1] = item
        from[#from + 1] = { item = item, c = item:getContainer(), o = o, sq = sq }
        nearby = nearby or o ~= nil
    end
    for ft, n in pairs(cost.items) do
        local got = inv:getSomeTypeEvalRecurse(ft, free(ft), n)
        for i = 0, got:size() - 1 do keep(take, got:get(i), nil, nil) end
        if got:size() < n then short[ft] = n - got:size() end
    end
    local ground, boxes, left = {}, {}, 0
    if anyShort(short) then
        local want = {}
        for ft, k in pairs(short) do want[ft] = k end
        for ft, list in pairs(groundItems(player, want, cost, reserved)) do
            for _, wo in ipairs(list) do
                ground[#ground + 1] = wo
                from[#from + 1] = { wo = wo, sq = wo:getSquare() }
            end
            short[ft] = short[ft] - #list
        end
        local nails = short[NAILS]
        if nails and nails > 0 then
            local got = inv:getSomeTypeEvalRecurse(NAILS_BOX, free(NAILS_BOX), math.ceil(nails / PER_BOX))
            for i = 0, got:size() - 1 do keep(boxes, got:get(i), nil, nil) end
            short[NAILS] = nails - got:size() * PER_BOX
        end
    end
    -- 旁邊的容器（eachBox 的順序）：先拿同種物品，釘子還不夠再拆容器裡的釘子盒
    if anyShort(short) then
        eachBox(player, function(c, o, sq)
            for ft, k in pairs(short) do
                if k > 0 then
                    local got = c:getSomeTypeEval(ft, free(ft), k)
                    for i = 0, got:size() - 1 do keep(take, got:get(i), o, sq) end
                    short[ft] = k - got:size()
                end
            end
            return not anyShort(short)
        end)
    end
    if (short[NAILS] or 0) > 0 then
        eachBox(player, function(c, o, sq)
            local got = c:getSomeTypeEval(NAILS_BOX, free(NAILS_BOX), math.ceil(short[NAILS] / PER_BOX))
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
        local found, got = findUses(player, key, n, nil, reserved)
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
-- （ExtraInfoPacket.java:275-278），客戶端的 Lua 全域伺服器看不到。單機另認原版的 ISBuildMenu.cheat：debug 模式預設開
-- （ISBuildMenu.lua:2），原版舊式建造也認它（ISBuildingObject.lua:386-389）。42.22.2 單機的開關只剩 debug 選單「作弊」
-- 視窗（ISAdminPowerUI）的「建造作弊模式」：那格顯示的是 ISBuildMenu.cheat（debug 一開就打勾），按「保存」才同時
-- setBuildCheat（ISAdminPowerUI.lua:104-112）。建造配方項目照原版只認 isBuildCheat（Recipes.state）。
function Materials.cheat(player)
    if player:isBuildCheat() then return true end
    return not isClient() and not isServer() and ISBuildMenu ~= nil and ISBuildMenu.cheat == true
end

-- 玩家此刻可用材料的摘要（客戶端預覽、目錄變暗用；不動任何東西）。和 plan 同一套找法：背包（含袋子）＋周圍 3×3
-- 走得到、可拿的地上物品＋旁邊可拿的家具容器（頂層），Base.Nails 另加背包與容器裡的釘子盒每盒 100 根。
-- S.items[fullType]＝數量（整件的條件同 plan：剩餘次數滿；FULL 字首的鍵另要耐久滿，cost.strict 的種類讀它）、
-- S.uses[耗材鍵]＝次數、S.tools[ItemTag 欄位名]＝true|false、S.levels[技能 ID]＝等級（硬核
-- 「需要技能」，Check.affordable 讀），都是第一次讀到才查（每種一次 Java 查詢，之後讀表），所以 pairs(S.items) 只列出
-- 查過的種類。S.parts[鍵]、S.useParts[耗材鍵]＝{ 身上, 地上, 旁邊的容器 }（讀過那一種才有）。S.per[fullType]＝那種物品
-- 一件全新的次數（成本同一種又是整件又是耗材時才讀）。S.cheat＝建造作弊
-- （Materials.cheat；伺服器不扣料，Check 看它）。容器清單第一次讀材料時走一次，之後每種材料每個容器一次 Java 查詢。
-- 第二個參數 carried＝true：不算旁邊的容器（照圖蓋挑批與藍圖每片的缺料預覽：蓋的位置不一定搆得到現在旁邊的箱子，
-- 照圖蓋照自己的材料箱去拿；兩邊用同一份才不會預覽夠、照圖蓋卻跳過）。
-- 背包用 getCountTypeEvalRecurse：和 plan 的 getSomeTypeEvalRecurse 走同一套遞迴、同一個 predicate
-- （ItemContainer.java:1315-1348,1364-1391,1405-1408,1483-1486）；容器用不遞迴的 getCountTypeEval／getSomeTypeEval。
function Materials.summary(player, ...)
    local carried = ...
    local inv = player:getInventory()
    local ground, boxes
    local parts, useParts = {}, {}
    local items = setmetatable({}, { __index = function(t, k)
        ground = ground or groundCounts(player)
        boxes = boxes or (carried and EMPTY or boxList(player))
        local strict = k:sub(1, #FULL) == FULL
        local ft, pred = strict and k:sub(#FULL + 1) or k, strict and pristine or whole
        local mine, box = inv:getCountTypeEvalRecurse(ft, pred), 0
        for _, c in ipairs(boxes) do box = box + c:getCountTypeEval(ft, pred) end
        if ft == NAILS then
            mine = mine + inv:getCountTypeEvalRecurse(NAILS_BOX, whole) * PER_BOX
            for _, c in ipairs(boxes) do box = box + c:getCountTypeEval(NAILS_BOX, whole) * PER_BOX end
        end
        local floor = ground[k] or 0
        parts[k] = { mine, floor, box }
        local n = mine + floor + box
        rawset(t, k, n)
        return n
    end })
    local uses = setmetatable({}, { __index = function(t, key)
        local found, n = findUses(player, key, math.huge, carried, nil)
        local p = { 0, 0, 0 }
        for _, u in ipairs(found) do
            local i = u.wo and 2 or u.o and 3 or 1
            p[i] = p[i] + u.n
        end
        useParts[key] = p
        rawset(t, key, n)
        return n
    end })
    local per = setmetatable({}, { __index = function(t, ft)
        local it = inv:getFirstTypeEvalRecurse(ft, whole)
        if not it then
            eachGround(player, function(_, i)
                if i:getFullType() == ft and whole(i) then it = i end
                return it ~= nil
            end)
        end
        if not it and not carried then
            eachBox(player, function(c)
                local l = c:getSomeTypeEval(ft, whole, 1)
                if l:size() > 0 then it = l:get(0) end
                return it ~= nil
            end)
        end
        local v = it and it:getMaxUses() or 0
        rawset(t, ft, v)
        return v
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
    return { items = items, uses = uses, tools = tools, levels = levels, parts = parts, useParts = useParts, per = per,
        cheat = Materials.cheat(player), player = player }
end

-- 一個箱子頂層可當材料的件數，讀到才查（每種一次 Java 查詢）：鍵同摘要的 items（Base.Nails 只算散釘），USE 字首＝剩餘次數合計
function Materials.count(c)
    return setmetatable({}, { __index = function(t, k)
        local n = 0
        if k:sub(1, #USE) == USE then
            local l = c:getAllType(k:sub(#USE + 1))
            for i = 0, l:size() - 1 do n = n + l:get(i):getCurrentUses() end
        elseif k:sub(1, #FULL) == FULL then
            n = c:getCountTypeEval(k:sub(#FULL + 1), pristine)
        else
            n = c:getCountTypeEval(k, whole)
        end
        rawset(t, k, n)
        return n
    end })
end

-- 摘要 S 加上照圖蓋的材料箱（boxes＝{ { c＝容器, n＝Materials.count(c) }… }）的副本，讀到才查；扣它（take）不動 S，但 S 要
-- 等它用完才能扣。箱子算進 parts、useParts 的「旁邊的容器」。工具與照圖蓋不去箱子拿的耗材（Cost.boxable）照 S；boxed＝那些
-- 耗材在箱子裡的件數（wholeUses 用）
function Materials.with(S, boxes)
    local boxable = MinidoracatBuilder.Cost.boxable
    local parts, useParts, boxed = {}, {}, {}
    local function sum(k)
        local n = 0
        for _, b in ipairs(boxes) do n = n + b.n[k] end
        return n
    end
    local items = setmetatable({}, { __index = function(t, k)
        local n, box = S.items[k], sum(k)
        if k == NAILS then box = box + sum(NAILS_BOX) * PER_BOX end
        local p = S.parts[k]
        parts[k] = { p[1], p[2], p[3] + box }
        if not boxable(k:sub(1, #FULL) == FULL and k:sub(#FULL + 1) or k) then boxed[k] = box end
        rawset(t, k, n + box)
        return n + box
    end })
    local uses = setmetatable({}, { __index = function(t, key)
        local n, box = S.uses[key], boxable(key) and sum(USE .. key) or 0
        local p = S.useParts[key]
        useParts[key] = { p[1], p[2], p[3] + box }
        rawset(t, key, n + box)
        return n + box
    end })
    local per = setmetatable({}, { __index = function(t, ft)
        local v = S.per[ft]
        for _, b in ipairs(boxes) do
            if v > 0 then break end
            local l = b.c:getSomeTypeEval(ft, whole, 1)
            if l:size() > 0 then v = l:get(0):getMaxUses() end
        end
        rawset(t, ft, v)
        return v
    end })
    return { items = items, uses = uses, tools = S.tools, levels = S.levels, parts = parts, useParts = useParts, per = per,
        boxed = boxed, cheat = S.cheat, player = S.player }
end

-- n 照 plan 的順序（身上 → 地上 → 容器）分給 p（{ 身上, 地上, 容器 }）：回各處分到的 { 身上, 地上, 容器 }
local function spread(n, p)
    local a = math.max(0, math.min(n, p[1]))
    local b = math.max(0, math.min(n - a, p[2]))
    return { a, b, math.max(0, math.min(n - a - b, p[3])) }
end

-- 拖曳預覽用掉的材料與耗材（摘要 S 與照順序扣過的副本 work 的差）裡，身上與地上不夠、要從旁邊容器拿的：fullType → 數量、
-- use:耗材鍵 → 次數；沒有回 nil。照 plan 的順序（身上 → 地上 → 容器）。要全新的（cost.strict）只能用全新的那幾件：
-- 先照全新那一份分，剩下的一般用量再分給各處還沒分走的；釘子與釘子盒、整件和次數互相影響的照 take 記的餘額（work.nails、
-- work.drain）
function Materials.fromBoxes(S, work)
    local out
    local function put(k, n)
        if n > 0 then
            out = out or {}
            out[k] = n
        end
    end
    local nails, drain = rawget(work, "nails"), rawget(work, "drain") or EMPTY
    for ft, st in pairs(drain) do
        put(ft, st.items)
        put(USE .. ft, st.uses)
    end
    for k, left in pairs(work.items) do
        local p = S.parts[k]
        if k:sub(1, #FULL) ~= FULL and p and not drain[k] and not (nails and (k == NAILS or k == NAILS_BOX)) then
            local used, strict = S.items[k] - left, rawget(work.items, FULL .. k)
            local s = { 0, 0, 0 }
            if strict then s = spread(S.items[FULL .. k] - strict, S.parts[FULL .. k]) end
            local su = s[1] + s[2] + s[3]
            put(k, s[3] + spread(used - su, { p[1] - s[1], p[2] - s[2], p[3] - s[3] })[3])
        end
    end
    if nails then
        put(NAILS, nails.nb)
        put(NAILS_BOX, nails.bb)
    end
    for key, left in pairs(work.uses) do
        local p = not drain[key] and S.useParts[key]
        if p then put(USE .. key, spread(S.uses[key] - left, p)[3]) end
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

-- 釘子的餘額 { 散釘 身上, 地上, 容器, 整盒 身上, 地上, 容器 }：take 照順序扣過的副本記在 S.nails（散釘與整盒互相影響，
-- 只扣總數會算錯：前一格用掉的盒、後一格就不能再拆）；還沒扣過照摘要算（摘要的 Base.Nails＝散釘加上身上、容器的盒 ×100，
-- 地上的盒不拆，同 plan）。S.nails.nb／bb＝累計從旁邊容器拿的散釘（含拆盒）／整盒（fromBoxes 用）
local function nailState(S)
    local st = rawget(S, "nails")
    if st then return st end
    local _ = S.items[NAILS] + S.items[NAILS_BOX] -- 讀過才有 parts
    local n, b = S.parts[NAILS], S.parts[NAILS_BOX]
    return { n[1] - PER_BOX * b[1], n[2], n[3] - PER_BOX * b[3], b[1], b[2], b[3], nb = 0, bb = 0 }
end

-- 照 plan 的順序從餘額付 b 盒與 n 根散釘：整盒（身上 → 地上 → 容器）；散釘用身上、地上的 → 拆身上的盒 → 容器的散釘 →
-- 拆容器的盒，拆開用剩的放回身上（plan.left）。改 st，回還差幾盒、幾根
local function payNails(st, b, n)
    for i = 4, 6 do
        local t = math.min(b, st[i])
        st[i], b = st[i] - t, b - t
        if i == 6 then st.bb = (st.bb or 0) + t end
    end
    local function loose(i)
        local t = math.min(n, st[i])
        st[i], n = st[i] - t, n - t
        if i == 3 then st.nb = (st.nb or 0) + t end
    end
    local function open(i)
        local t = math.min(st[i], math.ceil(n / PER_BOX))
        if i == 6 then st.nb = (st.nb or 0) + math.min(n, t * PER_BOX) end
        st[i], n = st[i] - t, n - t * PER_BOX
    end
    loose(1)
    loose(2)
    if n > 0 then open(4) end
    if n > 0 then loose(3) end
    if n > 0 then open(6) end
    if n < 0 then st[1], n = st[1] - n, 0 end
    return b, n
end

-- 成本同一種又是整件又是耗材：整件先挑（都是全新的，一件 S.per 次），那幾件的次數不能再當耗材用。手邊的先挑；材料箱裡的
-- （S.boxed）次數沒算進 uses，不扣
local function wholeUses(S, cost, key)
    local k = cost.items[key]
    if not k then return 0 end
    local ft = keyOf(cost, key)
    local hand = S.items[ft] - (S.boxed and S.boxed[ft] or 0)
    return math.max(0, math.min(k, hand)) * S.per[key]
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
    local nb, nn = cost.items[NAILS_BOX], cost.items[NAILS]
    local boxShort, nailShort = 0, 0
    if nb or nn then
        local st = {}
        for i, v in ipairs(nailState(S)) do st[i] = v end
        boxShort, nailShort = payNails(st, nb or 0, nn or 0)
    end
    for ft, n in pairs(cost.items) do
        local miss
        if ft == NAILS then
            miss = nailShort
        elseif ft == NAILS_BOX then
            miss = boxShort
        else
            miss = n - S.items[keyOf(cost, ft)]
        end
        if miss > 0 then
            missing = missing or {}
            missing[ft] = miss
        end
    end
    for key, n in pairs(cost.uses or EMPTY) do
        local have = S.uses[key] - wholeUses(S, cost, key)
        if have < n then
            missing = missing or {}
            missing[USE .. key] = n - have
        end
    end
    return missing, missingTools
end

local function deduct(t, k, n)
    local left = t[k] - n
    t[k] = left > 0 and left or 0
end
-- 一種物品有時收整件、有時照次數收（管理員寫成照次數收的、天然地面的袋子、硬核的噴槍與焊條）：拿走的整件不能再算次數，用掉的
-- 次數會讓滿的變成不滿。餘額 S.drain[fullType]＝{ 滿件 身上, 地上, 容器, 次數 身上, 地上, 容器, full＝{ 滿件裡全新的 身上, 地上,
-- 容器 } }，照 plan 的順序一處一處付：整件先（strict＝只收全新的），次數在每一處先用剩一部分的（findUses），所以不能只看各處
-- 加起來的次數。items／uses＝累計從旁邊容器拿的整件／次數（fromBoxes 用）。手邊沒有滿的（S.per 是 0）回 false：沒有互相影響，
-- 照一般的扣
local function payDrain(S, ft, items, uses, strict)
    local per = MinidoracatBuilder.Cost.drain[ft] and S.per[ft] or 0
    if per <= 0 then return false end
    local all = rawget(S, "drain")
    if not all then
        all = {}
        rawset(S, "drain", all)
    end
    local st = all[ft]
    if not st then
        local _ = S.items[ft] + S.items[FULL .. ft] + S.uses[ft] -- 讀過才有 parts、useParts
        local w, f, u = S.parts[ft], S.parts[FULL .. ft], S.useParts[ft]
        st = { w[1], w[2], w[3], u[1], u[2], u[3], full = { f[1], f[2], f[3] }, items = 0, uses = 0 }
        all[ft] = st
    end
    local full = st.full
    for i = 1, 3 do
        local t = math.min(items, strict and full[i] or st[i])
        st[i], items = st[i] - t, items - t
        if strict then full[i] = full[i] - t end
        st[i + 3] = math.max(0, st[i + 3] - t * per)
        if i == 3 then st.items = st.items + t end
    end
    for i = 1, 3 do
        local t = math.min(uses, st[i + 3])
        if t > 0 then
            st[i + 3], uses = st[i + 3] - t, uses - t
            st[i] = math.min(st[i], math.floor(st[i + 3] / per))
            if i == 3 then st.uses = st.uses + t end
        end
        full[i] = math.min(full[i], st[i])
    end
    S.items[ft], S.items[FULL .. ft] = st[1] + st[2] + st[3], full[1] + full[2] + full[3]
    S.uses[ft] = st[4] + st[5] + st[6]
    return true
end
-- 從摘要扣掉 cost.items 與耗材（拖曳、照圖蓋與藍圖合計照順序逐片累計：前面的用掉的，後面的不能再算）；不夠的扣到 0。
-- 釘子與釘子盒照餘額扣（nailState），又收整件又照次數收的照 payDrain
function Materials.take(S, cost)
    local uses, strict, paid = cost.uses or EMPTY, cost.strict or EMPTY, {}
    for ft in pairs(strict) do
        if cost.items[ft] then deduct(S.items, FULL .. ft, cost.items[ft]) end -- payDrain 付的那幾種由它重寫
    end
    for key, n in pairs(uses) do
        paid[key] = payDrain(S, key, cost.items[key] or 0, n, strict[key])
        if not paid[key] then deduct(S.uses, key, n) end
    end
    local nb, nn = cost.items[NAILS_BOX], cost.items[NAILS]
    if nb or nn then
        local st = nailState(S)
        rawset(S, "nails", st)
        payNails(st, nb or 0, nn or 0)
        S.items[NAILS] = st[1] + st[2] + st[3] + PER_BOX * (st[4] + st[6])
        S.items[NAILS_BOX] = st[4] + st[5] + st[6]
    end
    for ft, n in pairs(cost.items) do
        if ft ~= NAILS and ft ~= NAILS_BOX and not paid[ft] and not payDrain(S, ft, n, 0, strict[ft]) then deduct(S.items, ft, n) end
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

-- 從一件耗材扣 u.n 次。原版的 buildUtil.useDrainable（ISBuildUtil.lua:114-120）一次一次扣：每次送一個同步封包、地上剩一部分的
-- 不同步（DrainableComboItem.java:380-394 只送身上的）、地上用完還留著的噴槍一次都不扣（ItemUser.java:26-28）、身上的用到 0 時
-- 重量少算一次（DrainableComboItem.java:354-359）。所以這裡一次扣完再同步剩的，只有用光會不見的最後一次交給它（移除、換空桶）
local function useUp(player, u)
    local item = u.item
    local left = item:getCurrentUses() - u.n
    local kept = left > 0 or item:isKeepOnDeplete()
    item:setCurrentUses(kept and math.max(0, left) or 1)
    if not kept then buildUtil.useDrainable(item, 1) end
    if u.wo or u.o then
        -- 地上、家具容器的送給附近的客戶端（GameServer.java:3071-3095）；移除、換空桶的 useDrainable 自己送
        if kept or u.o and item:getContainer() then sendItemStats(item) end
    elseif kept then
        syncItemFields(player, item) -- 身上的送整數次數；sendItemStats 送比例，每件 25、50、100 次的還原時會少 1
    end
end

-- 照 plan 扣掉。拆開的釘子盒，用剩的釘子放回背包（buildUtil.openNailsBox）。耗材照次數用（useUp）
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
    for _, u in ipairs(uses) do useUp(player, u) end
    -- 單機地上、旁邊容器的少了，物品欄要重畫（ISBuildUtil.lua:290-296）；MP 由移除封包觸發 OnContainerUpdate
    -- （RemoveItemFromSquarePacket.java:83-94；容器的 sendRemoveItemFromContainer 對家具容器送給附近的客戶端，GameServer.java:2487-2503）
    if (#plan.ground > 0 or #uses > 0 or plan.nearby) and not isServer() and ISInventoryPage then ISInventoryPage.dirtyUI() end
end

return Materials
