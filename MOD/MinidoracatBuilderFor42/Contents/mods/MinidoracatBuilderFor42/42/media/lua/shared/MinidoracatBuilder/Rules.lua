-- 圖塊分類規則：客戶端目錄與伺服器重算共用這一份。
-- 只看 tile 屬性與型別，不看貼圖（專用伺服器的 sprite 沒有貼圖，hasNoTextures() 一律 true）。
-- 順序照設計稿 Rules.classify：排除先跑，第一條成立的規則決定種類。
-- 目錄每個有貼圖的 sprite 都會跑一次（約 5.7 萬次），所以盡量少呼叫 Java：
--   型別查表一次（不逐一比較：兩個不同的 Java 物件比 == 要查兩次 metatable，KahluaThread.java:545-560）、
--   列舉值與 MoveType 各取一次。
MinidoracatBuilder = MinidoracatBuilder or {}
local Rules = MinidoracatBuilder.Rules or {}
MinidoracatBuilder.Rules = Rules

local T, F = IsoObjectType, IsoFlagType
local EntityScript, vegitation, canBeCut, canBeRemoved = F.EntityScript, F.vegitation, F.canBeCut, F.canBeRemoved
local doorN, doorW, windowN, windowW = F.doorN, F.doorW, F.windowN, F.windowW
local HoppableN, HoppableW, TallHoppableN, TallHoppableW = F.HoppableN, F.HoppableW, F.TallHoppableN, F.TallHoppableW
local WallSE, solidfloor, WallOverlay, FloorOverlay = F.WallSE, F.solidfloor, F.WallOverlay, F.FloorOverlay
local attachedFloor, cutN, cutW, solid, solidtrans = F.attachedFloor, F.cutN, F.cutW, F.solid, F.solidtrans
local attachedN, attachedS, attachedE, attachedW = F.attachedN, F.attachedS, F.attachedE, F.attachedW
local attachedNW, attachedSE, attachedCeiling = F.attachedNW, F.attachedSE, F.attachedCeiling
local invincible, doorOpen, collideN, collideW = F.makeWindowInvincible, F.open, F.collideN, F.collideW
local waterFlag, diamondFloor = F.water, F.diamondFloor

-- IsoObjectType → 分類代碼；其餘型別（normal、wall、isMoveAbleObject…）查不到＝nil
local TYPE = {}
for _, k in ipairs({ "stairsTW", "stairsMW", "stairsBW", "stairsTN", "stairsMN", "stairsBN" }) do TYPE[T[k]] = "stairs" end
for _, k in ipairs({ "curtainN", "curtainS", "curtainW", "curtainE" }) do TYPE[T[k]] = "curtain" end
for _, k in ipairs({ "WestRoofB", "WestRoofM", "WestRoofT" }) do TYPE[T[k]] = "roof" end
TYPE[T.tree] = "tree"
TYPE[T.lightswitch] = "light"
-- 往西爬的樓梯片（W 型：沿 +x 排、平台在 x−1；原版叫 north，ISBuildIsoEntity.lua:18-20）
local WEST_STAIRS = { [T.stairsTW] = true, [T.stairsMW] = true, [T.stairsBW] = true }
function Rules.westStairs(t)
    return WEST_STAIRS[t] == true
end

-- 線路認的開關（p＝light 種類 sprite 的屬性）：沒有 lightR 的 IsoLightSwitch 引擎都當開關，但帶 streetlight 的是招牌、外牆字
-- （有亮圖的只在夜裡有市電時疊上，IsoLightSwitch.java:874-886），能搬的是菜單板、霓虹招牌，都不是開關。
-- 原版＋正式服 13 個 tiledef MOD 的 507 個裡只剩 lighting_indoor_01_0..7（E2E builder-rooms-1029e）。兩端共用
function Rules.switchProps(p)
    return not p:has("lightR") and not p:has("streetlight") and not p:has("IsMoveAble")
end

-- 依名稱不列的圖塊（kindOf 第一行查，一次表查詢）：
-- 1. 原版每次載入 chunk 都會跑 Lua 改寫的圖塊（MapObjects.OnLoadWithSprite，server/Map/MapObjects/*.lua）。
--    玩家放的同名物件下次載入會被改掉，所以不列。只收 OnLoad：OnNew 只處理地圖原本的物件。
--    設計稿不包 MapObjects 的原版函式，改用清單；其他 MOD 可以 Rules.addLuaSprites 補。
-- 2. 其他 MOD 照 sprite 名稱給功能的圖塊：MapObjects 的登記表是 Java 私有欄位（MapObjects.java:23-24），
--    名稱比對寫在各 MOD 自己的 Lua 裡，查不到，只能列清單。MOD 自己的 tileset 一律不列；原版圖塊只在有啟用那個 MOD
--    時不列（BY_MOD；沒裝時只是原版裝飾）。2026-10-27 用 audit_mods.py 掃正式服 147 個 MOD 找到的見下方。
-- 3. 引擎內部用的圖塊。
local UNLISTED = {}
local function unlist(names)
    for i = 1, #names do UNLISTED[names[i]] = true end
end
Rules.addLuaSprites = unlist
local function addRange(tileset, from, to)
    for i = from, to do UNLISTED[tileset .. "_" .. i] = true end
end
unlist({ "crafted_04_120", "camping_01_4", "camping_01_5", "camping_01_6",
    "vegetation_farming_01_13", "vegetation_farming_01_14" })
addRange("location_farm_accesories_01", 4, 7)      -- MOFeedingTrough.lua:131-158
addRange("location_farm_accesories_01", 14, 29)
addRange("location_farm_accesories_01", 32, 35)
addRange("constructedobjects_01", 2, 13)           -- server/Traps/TrapDefinition.lua（MOTrap.lua:131-135）
addRange("constructedobjects_01", 16, 19)
-- PSR（正式服有裝）與 Immersive Solar Arrays 共用的太陽能 tileset（兩者都是 40 格）：面板接上電池組就照面板數發電，
-- 認的只是 sprite 名稱（PSR shared/PSR/WorldUtilities.lua 的 PSRTypes、PowerBankObject_Server.lua 的 checkPanels）
addRange("solarmod_tileset_01", 0, 39)
-- 引擎內部：地底方塊（IsoGridSquare.java:4821-4831）、挖一格借的 invisible_01_1、回填借的 invisible_01_2。屋頂修補的隱形地板
-- invisible_01_0（IsoRoofFixer.java:23,242）照 solidfloor 當地板：它是封頂（Entry.SEAL），目錄另外濾掉
unlist({ "invisible_01_1", "invisible_01_2", "underground_01_0", "underground_01_1" })
-- 地下室外凸轉角的牆角柱（Basement.POST）：挖出來時自己長的，補丁給了 WallSE，不列成柱子
unlist({ "underground_01_11" })
-- 照原版圖塊名稱給功能的 MOD（Workshop 路徑 content/108600/<ID>）：{ tileset, 起, 迄, ... }
local BY_MOD = {
    -- 丙烷補充站：右鍵就能補丙烷，第一次用時照沙盒給初始量（3786849936 ArcadiaRefillablePropane_Shared.lua:55-194、
    -- ArcadiaRefillablePropane_Server.lua:83-121）
    -- industry_02 那 12 張是原版工業儲罐，丙烷 MOD 也會把這些圖當成補充站
    ArcadiaRefillablePropaneTanks_B42 = { "location_shop_fossoil_01", 80, 111, "location_shop_gas2go_01", 64, 95,
        "industry_02", 64, 71, "industry_02", 280, 283 },
    -- ATM：2 格內就開通交易（3801482125 ECCore.lua:91-127）
    MinidoracatEconomyFor42 = { "location_business_bank_01", 64, 67 },
    -- 電梯門與呼叫鈕：每層一片、有電就能在樓層間傳送（3780306632 ELV_Core.lua:32-46,70-79）
    Elevators = { "fixtures_escalators_01", 48, 51, "fixtures_escalators_01", 56, 57 },
    -- 液壓機（綠、藍各兩幀）：接電就有機器面板（3780027195 Registry.lua:262-285、HydraulicPress.lua:105）
    Machinery = { "industry_03", 48, 63 },
}
function Rules.unlistModSprites()
    local mods = getActivatedMods()
    for i = 0, mods:size() - 1 do
        local list = BY_MOD[mods:get(i)]
        if list then
            for k = 1, #list, 3 do addRange(list[k], list[k + 1], list[k + 2]) end
        end
    end
end
Rules.unlistModSprites()

function Rules.unlistedByName(name)
    return UNLISTED[name] == true
end

-- 窗開著、破了、拆了玻璃的三種狀態圖不列。引擎建 IsoWindow 時把關著那張的屬性與型別整份加到這三張
-- （IsoWindow.java:106-128），所以它們像不像窗，要看這次開服載入過哪些窗：同一份 MOD 兩次開服，目錄差 8 項、
-- 20 張在窗與附著物之間換（E2E ui-mp 1027f／g），客戶端與伺服器也可能不同。圖塊定義剛載入、還沒載入任何
-- chunk 時（OnLoadedTileDefinitions，IsoWorld.java:1990-1991，chunk 在 :2188 才載）照關著那張的偏移記下來。
-- 「關著那張」逐步確認：有窗旗標、有偏移，而且指到它的都已確定是狀態圖（一開始＝沒被任何一張指到）；
-- 確認後它的偏移目標記成狀態圖，那些目標自己的偏移就不再算。被引擎改過的狀態圖、作者把關著那張的屬性
-- 複製過去的狀態圖，都帶著關著那張的旗標與偏移，這樣算才不會讓它們的偏移影響下一扇窗（不誤記、不漏記），
-- chunk 載入後才補記也得到同一份。本機 312 個 tiledef 檔（原版＋Workshop＋Zomboid/mods，2026-10-27 離線讀）：
-- 照這個算 33,065 張狀態圖，沒有互相指到、確認不完的窗；原版 276 張窗都是一開始就確認。
local STATE_KEYS = { "OpenTileOffset", "SmashedTileOffset", "GlassRemovedOffset" }
-- 集合放在 Rules 表上：只重載這個檔案（不是整個 Lua 重設）時沿用圖塊剛載入時記的那份
local WINDOW_STATE = Rules.windowStateSet or {}
Rules.windowStateSet = WINDOW_STATE
-- Rules.windowStates：記了幾張；nil＝還沒記
function Rules.recordWindowStates(sprites, ...)
    local late = ...
    local t0 = getTimestampMs()
    local wins, targets, idx, indeg, wn = {}, {}, {}, {}, 0
    for i = 0, sprites:size() - 1 do
        local spr = sprites:get(i)
        local p = spr:getProperties()
        if p:has(windowN) or p:has(windowW) then
            local name = spr:getName()
            local tileset, num
            if name then tileset, num = name:match("^(.*)_(%d+)$") end
            if tileset then
                local list
                for k = 1, 3 do
                    local off = tonumber(p:get(STATE_KEYS[k]))
                    if off and off ~= 0 then
                        local target = tileset .. "_" .. (tonumber(num) + off)
                        indeg[target] = (indeg[target] or 0) + 1
                        list = list or {}
                        list[#list + 1] = target
                    end
                end
                if list then
                    wn = wn + 1
                    wins[wn], targets[wn], idx[name] = name, list, wn
                end
            end
        end
    end
    local stack, sn, gone, n = {}, 0, {}, 0 -- gone[j]：已確認是關著那張，或已確定是狀態圖
    for j = 1, wn do
        if not indeg[wins[j]] then
            sn = sn + 1
            stack[sn] = j
        end
    end
    local closed = 0
    while sn > 0 do
        local j = stack[sn]
        stack[sn], sn = nil, sn - 1
        if not gone[j] then
            gone[j] = true
            closed = closed + 1
            local list = targets[j]
            for k = 1, #list do
                local t = list[k]
                if not WINDOW_STATE[t] then
                    WINDOW_STATE[t] = wins[j] -- 記關著那張的名稱：搜狀態圖時改選它（Entry.why）
                    n = n + 1
                end
                local s = idx[t]
                if s and not gone[s] then -- 狀態圖：它的偏移不算，指到的窗少一個來源
                    gone[s] = true
                    local sl = targets[s]
                    for m = 1, #sl do
                        local u = sl[m]
                        indeg[u] = indeg[u] - 1
                        local uj = idx[u]
                        if indeg[u] == 0 and uj and not gone[uj] then
                            sn = sn + 1
                            stack[sn] = uj
                        end
                    end
                end
            end
        end
    end
    Rules.windowStates = (Rules.windowStates or 0) + n
    print("[MinidoracatBuilderFor42] window state sprites: " .. n .. " from " .. closed .. " closed of " .. wn
        .. " windows, " .. sprites:size() .. " sprites in " .. (getTimestampMs() - t0) .. " ms" .. (late and " (late)" or ""))
end

-- 牆配方指定的轉角柱（原版蓋牆時自動補的那根，ISBuildUtil.lua:89-100；名稱照 ISBuildIsoEntity.lua:922 取）。
-- 圖塊定義載入時記：ScriptManager 的 PostTileDefinitions 先建好 SpriteConfig（IsoWorld.java:1989-1991、
-- ScriptManager.java:363-366）。只用在 kindOf 走到最後還沒有種類的圖（沒有牆鍵、沒有撞車屬性的柱子，
-- 例：constructedobjects_01_60）。集合放在 Rules 表上，理由同 WINDOW_STATE。
local CORNER = Rules.cornerSet or {}
Rules.cornerSet = CORNER
-- Rules.corners：記了幾個名稱；nil＝還沒記
function Rules.recordCorners()
    CORNER = {}
    Rules.cornerSet = CORNER
    local n, infos = 0, SpriteConfigManager.GetObjectInfoList()
    for i = 0, infos:size() - 1 do
        local script = infos:get(i):getScript()
        local name = script and script:getCornerSprite()
        if name and not CORNER[name] then
            CORNER[name] = true
            n = n + 1
        end
    end
    Rules.corners = n
end

-- 原版沒給任何種類屬性的柵欄立柱，照名稱列成柱子：帶刺高圍欄（fencing_01_48–52）那組的立柱（B 站 3t47k 2026-11-11：吸管認不出）
local POST = { fencing_01_53 = true }

-- 圖塊定義（重新）載入：屬性是新的、還沒被改過，照這份重記
function Rules.onTileDefinitions(manager)
    WINDOW_STATE = {}
    Rules.windowStateSet = WINDOW_STATE
    Rules.windowStates = nil
    Rules.recordWindowStates(ArrayList.new(manager:getNamedMap():values()))
    Rules.recordCorners()
end
Events.OnLoadedTileDefinitions.Add(function(manager) MinidoracatBuilder.Rules.onTileDefinitions(manager) end)

-- 沒趕上 OnLoadedTileDefinitions（整個 Lua 在世界載入後才重設）時，第一次分類前照現在的屬性補記窗的狀態圖與轉角柱
function Rules.ensure()
    if Rules.windowStates == nil then
        Rules.recordWindowStates(ArrayList.new(IsoSpriteManager.instance:getNamedMap():values()), true)
    end
    if Rules.corners == nil then Rules.recordCorners() end
end

function Rules.isWindowState(name)
    return WINDOW_STATE[name] ~= nil
end

-- 窗的狀態圖對到的關著那張（不是狀態圖回 nil）
function Rules.windowOf(name)
    local w = WINDOW_STATE[name]
    return type(w) == "string" and w or nil
end

-- 型別代碼："stairs"／"curtain"／"roof"／"tree"／"light"／nil
function Rules.typeCode(t)
    return TYPE[t]
end

-- 名稱前綴：侵蝕疊圖 e_（積雪屋頂、草）、植物 vegetation_、樹叢 f_bushes、巨樹 jumbo_。回 true＝不列（PREFIX）；
-- 只收植物的前綴（使用者 2026-11-13 選新種類「植物」，見 Rules.kindOf）回 "e"（只收草）、"bush"（只收能搬的觀賞植物）、
-- PLANT_SET 的值（vegetation_ 的觀賞植物組：植物照收，能搬卻不是植物的往下照一般屬性分）；其他回 nil。
-- 農作物（vegetation_farming／gardening／farm）、晾架、樹、積雪圖照舊不列。先看第一個字元再比字串：避免多數名稱建子字串。
-- vegetation_groundcover_ 不收：這組帶植物鍵又能搬的只有 _18..23，引擎說有貼圖（hasNoTextures 是 false）、實際拿不到
-- （getTexture 是 nil），列出來是空白的格子（E2E builder-wg-catalog-1113b）
local PLANT_SET = { vegetation_indoor_ = "indoor", vegetation_ornamental_ = "set", vegetation_foliage_ = "set" }
local function namePrefix(name)
    local c = name:byte(1)
    if c == 101 then -- e
        if name:byte(2) == 95 then return "e" end
    elseif c == 118 then -- v
        if name:sub(1, 11) == "vegetation_" then return PLANT_SET[name:match("^vegetation_%a+_") or ""] or true end
    elseif c == 102 then -- f
        if name:sub(1, 8) == "f_bushes" then return "bush" end
    elseif c == 106 then -- j
        if name:sub(1, 6) == "jumbo_" then return true end
    end
    return name:find("_on_", 1, true) ~= nil and name:find("_on_%d+$") ~= nil or nil -- 開燈時疊上去的圖
end

-- 疊放圖不列（使用者 2026-10-30 選）：讀格子時引擎把 StackReplaceTileOffset 不是 0 的物件換成「編號＋偏移」那張
-- （IsoGridSquare.java:9712-9720，不看有沒有疊著），放下去讀檔就變成另一張圖。離線讀本機 313 個 tiledef 檔（186 萬格）
-- 有 172 個名稱：160 個容器、8 個實心物件（CustomMapBridge）、4 個 vegetation_，所以只在容器、實心物件與植物候選
-- （plantKind：vegetation_ 的觀賞植物組現在照列）查。
local function stackReplaced(p)
    local s = p:get("StackReplaceTileOffset")
    return s ~= nil and (tonumber(s) or 0) ~= 0
end

-- 照圖名歸疊圖的裝飾：屬性看不出種類，原本 NO_KIND。獨立物件、不佔格邊、不擋路、殭屍不打。同一組其他圖不動
--   牆面裝飾細柱 walls_detailing_02_0..7（issue #8）：沒有屬性（4..7 只有 MaterialType=Stone）。不當柱子：柱子擋斜走、
--     算轉角（Place 的 thumpable）
--   門廊橫樑 carpentry_03_16..39（卡 #661）：柱子 _0..15 頂端那一圈，16..19 四個方向，20..39 是帶金屬接頭的同一根
--     （原版門廊轉角用 32..35）。只寫能拆、木頭＋釘子。40 起是貼地的底樑與三角架，不列
--   浴室玻璃隔板 fixtures_bathroom_01_34（西）、_35（北）（卡 #661）：只寫能拆、玻璃。原版沒有碰撞旗標，人走得過去
--   工業水管 industry_02_20、21（紅色橫管）、232..263（立管、彎頭、接頭、閥門）（issue #40）：只寫能拆、多半有金屬材質，
--     人走得過去。同組 224..231 帶 BlocksPlacement，照舊是實心物件
local DECOR = { fixtures_bathroom_01_34 = true, fixtures_bathroom_01_35 = true, industry_02_20 = true, industry_02_21 = true }
for i = 0, 7 do DECOR["walls_detailing_02_" .. i] = true end
for i = 16, 39 do DECOR["carpentry_03_" .. i] = true end
for i = 232, 263 do DECOR["industry_02_" .. i] = true end
-- 礦脈與燧石、石灰岩巨石：原版照 CustomName 當成礦（IsoObject.isOre，IsoObject.java:6815-6823），十字鎬敲得出礦石與
-- 石工經驗（ISPickAxeGroundCoverItem.lua:70-143），收什麼料都換得到，所以不列
local ORE = { "ironOre", "copperOre", "FlintBoulder", "LimestoneBoulder" }
local function isOre(p)
    local cn = p:get("CustomName")
    if not cn then return false end
    for _, s in ipairs(ORE) do
        if cn:find(s, 1, true) then return true end
    end
    return false
end

-- 前面的種類都不符時：掛牆物、窗上物件、地面覆蓋、牆面疊圖、附著物、實心物件、疊圖、柱子；都不符就不列
local function decor(name, p, mt)
    if mt == "WallObject" or p:has(WallOverlay) then return "wallObject" end
    if mt == "WindowObject" then return "windowObject" end
    if mt == "FloorRug" or p:has(FloorOverlay) or p:has(attachedFloor) then return "floorOverlay" end
    if p:has(cutN) or p:has(cutW) then -- 牆鍵已在前面判斷過
        if p:has(invincible) then return nil, "INVINCIBLE" end
        return "wallOverlay"
    end
    if p:has(attachedN) or p:has(attachedS) or p:has(attachedE) or p:has(attachedW)
        or p:has(attachedNW) or p:has(attachedSE) or p:has(attachedCeiling) then
        return "attached"
    end
    if p:has("BlocksPlacement") or p:has(solid) or p:has(solidtrans) then
        if stackReplaced(p) then return nil, "STACK" end
        -- shortcut: 只在實心分支查（現有 34 張都在這），出現能搬的礦石圖時搬到 kindOfProps 開頭
        if isOre(p) then return nil, "LUA" end
        return "solid"
    end
    if p:has("TileOverlay") or DECOR[name] then return "overlay" end
    -- 擋一條格邊卻不是牆的（只有 collideN／collideW 的欄杆收尾）不列（使用者 2026-10-31 選）：原生尋路只把帶牆旗標或轉角的
    -- 當成打得穿的邊（nativeCode/SquareUpdateTask.java:356-381），放下後殭屍不會規劃路線來打，圍得出打不壞的牆
    -- （E2E builder-place-1031z）。柱子一律不擋格邊，所以這條排在柱子前面
    if p:has(collideN) or p:has(collideW) then return nil, "BLOCKS_EDGE" end
    -- 柵欄柱、收尾柱（沒有牆鍵，只有撞車）與牆配方指定的轉角柱（使用者 2026-10-31 選新增「柱子」）。
    -- 只動原本不列的圖：已經列出的項目不換種類。撞車是字串屬性（IsoPropertyType.java:212，原版 GameClient.java:1060 同查法）
    if p:has("HitByCar") or CORNER[name] or POST[name] then return "post" end
    return nil, "NO_KIND"
end

-- 加油機、專用類別、發電機、物品 entity、家電，以及不收的植物（樹、canBeCut、不是草的不能搬植物）。結構類種類（樓梯到地板）
-- 不帶這些鍵，所以只在結構類之後才查，每個牆、窗框、地板省 12 次 Java 呼叫。正式服 147 個 MOD（離線讀 tiledef）與 E2E 載的
-- 18 個 tiledef 組合（遊戲內和逐一照設計稿順序判斷的版本逐格比對）都沒有同時帶結構鍵與這些鍵的圖塊，結果不變。
-- CustomItem（撿起來變成專用物品）只放過床：行軍床、擔架床撿起來是 Mov_Cot／Mov_Gurney，放下就是一般的床
-- （使用者 2026-11-07 選列出，Workshop ThatFatCat）。原版帶 CustomItem 的還有帳篷、睡袋、收音機、丙烷罐等 80 多種物品。
-- MoveType=Vegitation 不算植物（使用者 2026-11-13）：原版墓碑、停車標誌、停車收費表、郵筒都帶它。mov＝能搬：能搬的
-- vegitation／Bush 已經在 ornamental 判斷過，不再查
local BED_ITEM = { ["Base.Mov_Cot"] = true, ["Base.Mov_Gurney"] = true, Mov_Gurney = true }
local function objectKeys(p)
    return p:has("fuelAmount") or p:has("IsoType") or p:has("GeneratorSound")
        or (p:has("CustomItem") and not BED_ITEM[p:get("CustomItem")])
        or p:has("TV") or p:has("Microwave") or p:has("signal")
end
local function plantOrObject(p, mov)
    return p:has("tree") or p:has(canBeCut) or (not mov and (p:has(vegitation) or p:has("Bush"))) or objectKeys(p)
end

-- 植物（使用者 2026-11-13 選新種類 plant，沙盒 KindPlant 預設開）：
--   能搬的觀賞植物（ornamental，呼叫端已確定 IsMoveAble）：帶 vegitation 或 Bush；vegetation_ 的觀賞植物組（set）另收
--     MoveType=Vegitation 的（花圃）與 vegetation_indoor_ 整組（盆栽沒有植物鍵）。回 true＝植物、false＝有植物鍵卻不收
--     （有容器、樹、canBeCut：PLANT）、nil＝沒有植物鍵。照原版撿起（Cost.refund 的 pickup）。
--   草與野花（grass，呼叫端已確定不能搬）：canBeRemoved（旗標）＋MoveWithWind（字串鍵）。不帶 WallOverlay（牆上的藤蔓
--     f_wallvines 照舊是掛牆物）；帶 attachedFloor 的要帶 vegitation（地面裂縫 d_streetcracks 照舊是地面覆蓋）。原版
--     「移除草」拿得掉（ISRemoveGrass.lua:45-50 拿掉整格帶 canBeRemoved 的物件）。canBeRemoved 放第一個：多數圖第一次就不符
local function ornamental(p, set)
    if not (p:has(vegitation) or p:has("Bush") or (set and (set == "indoor" or p:get("MoveType") == "Vegitation"))) then
        return nil
    end
    return not (p:has("container") or p:has("tree") or p:has(canBeCut))
end
local function grass(p)
    return p:has(canBeRemoved) and p:has("MoveWithWind") and not p:has(WallOverlay)
        and (not p:has(attachedFloor) or p:has(vegitation)) and not (p:has(canBeCut) or p:has("tree"))
end

-- 植物裡的草與野花（不能搬的植物）：Cost 收草屑、Place 不擋整格、建造視窗詳情換說明 plantGrass。p＝getProperties()
function Rules.isGrass(kind, p)
    return kind == "plant" and not p:has("IsMoveAble")
end

-- 水井與手壓水泵（使用者 2026-11-13 選新種類 well，沙盒 KindWell 預設關）：引擎照圖名寫死給乾淨的無限水
-- （IsoObject.java:2664-2676 getInfiniteWaterType），其他無限水的圖給髒水、照舊不列（WATER）。camping_01_16 帶 EntityScript
-- （原版 entity_well.txt，沒有建造配方）也照列：本工具蓋成 IsoThumpable，水是引擎照圖名給的（isWaterInfinite 看 waterAmount）
local WELL = { camping_01_16 = true, camping_01_64 = true, camping_01_65 = true, camping_01_66 = true, camping_01_67 = true }
-- 有限水（沙盒 FiniteWellWater，issue #34）放的圖：同屬性、沒有 waterAmount 的本 MOD 圖（scripts/gen_well_tiles.py，tiledef 檔號
-- WELL_FILE；對照順序就是那份檔的格號，存檔記 sprite ID，不能改）。項目 ID、目錄、藍圖照用原版圖名，只有 Place 放下時換
local WELL_FINITE = { camping_01_16 = "mdcbuilder_well_0", camping_01_64 = "mdcbuilder_well_1",
    camping_01_65 = "mdcbuilder_well_2", camping_01_66 = "mdcbuilder_well_3", camping_01_67 = "mdcbuilder_well_4" }
local WELL_BASE = {}
for base, finite in pairs(WELL_FINITE) do WELL_BASE[finite] = base end
Rules.WELL_FILE = 5887
-- 原版圖名 → 有限水放的圖名；不是水井、水泵回 nil
function Rules.wellFinite(name) return WELL_FINITE[name] end
-- 有限水的圖名 → 原版圖名（拆除、吸管、藍圖、名稱都照原版那項認）；不是回 nil
function Rules.wellBase(name) return WELL_BASE[name] end

-- 有限水的 5 張圖可以用：都是 WELL_FILE 登錄的真圖、沒有 waterAmount；會畫圖的那一端（單機、多人客戶端；專服 sprite 沒有貼圖）
-- 另把原版那張貼圖借給它（同 Indoor 的虛影，IsoSprite.LoadSingleTexture 只換這張 sprite 的貼圖）。檔號被別的 MOD 先用掉時
-- 引擎整份略過（ZomboidFileSystem.java:1036-1056），名稱查不到。圖塊定義還沒載入（主選單）回 false、不記結果。nil＝還沒查
local LOG = "[MinidoracatBuilderFor42] "
function Rules.checkWellTiles()
    local named = IsoSpriteManager.instance:getNamedMap()
    if not named:containsKey("camping_01_16") then return false end
    local why
    for base, finite in pairs(WELL_FINITE) do
        local spr = named:containsKey(finite) and named:get(finite)
        local id = spr and spr:getID() or -1
        if id < 1048576 or math.floor((id - 1048576) / 262144) + 2 ~= Rules.WELL_FILE then
            why = why or (finite .. " is not from tiledef " .. Rules.WELL_FILE)
        elseif spr:getProperties():get("waterAmount") then
            why = why or (finite .. " has waterAmount")
        elseif not isServer() and spr:hasNoTextures() and not spr:LoadSingleTexture(base) then
            why = why or ("no texture " .. base)
        end
    end
    if why and Rules.wellOk ~= false then
        print(LOG .. "well tiles: finite wells and pumps cannot be built (" .. why
            .. "); another mod may use tiledef file number " .. Rules.WELL_FILE)
    end
    Rules.wellOk = why == nil
    return Rules.wellOk
end
function Rules.wellReady()
    if Rules.wellOk == nil then return Rules.checkWellTiles() end
    return Rules.wellOk
end
Events.OnLoadedTileDefinitions.Add(function() MinidoracatBuilder.Rules.checkWellTiles() end)
-- 挖地下室的三個項目（種類 dig，使用者 2026-11-25）：名稱只在 Entry（Entry.DIG_S 等）定義，Entry 載入時填進來。
-- 照名稱認，要排在 UNLISTED 前面（:70 把同三張當引擎內部圖不列）
Rules.DIG = {}

-- 無限水（waterAmount ≥ 9999）不列（使用者 2026-10-27 決定；水井與手壓水泵另列，見 WELL）：引擎只看這個值，不看停水與房間
-- （IsoObject.java:2639-2644），放一格就有永遠用不完的水。離線讀 314 個 tiledef 檔（187 萬格）有 535 格，
-- 只出現在樓梯、地板與非結構類，沒有門窗、門框、窗框、柵欄、牆，所以只在這三處與植物候選（plantKind）查，每個牆、窗框省一次
-- Java 呼叫。
local function infiniteWater(p)
    local w = p:get("waterAmount")
    return w ~= nil and (tonumber(w) or 0) >= 9999
end

-- 判斷成植物的圖照樣過後面那幾關：專用物件、集水、無限水、疊放圖不因為帶植物鍵就列成植物。
-- 只有植物候選才多這幾次 Java 呼叫
local function plantKind(p)
    if objectKeys(p) then return nil, "PLANT" end
    if p:has("IsWaterCollector") then return nil, "COLLECTOR" end
    if infiniteWater(p) then return nil, "WATER" end
    if stackReplaced(p) then return nil, "STACK" end
    return "plant"
end

-- 車庫門、雙開門的片（引擎照這兩個屬性認整組：IsoDoor.getGarageDoorIndex、getDoubleDoorIndex，IsoDoor.java:2756-2783,3035-3062）
function Rules.grouped(p)
    return p:has("GarageDoor") or p:has("DoubleDoor")
end

-- 種類判斷本體（不看 entity），回種類，或 nil 與原因碼
local function kindOfProps(name, p, t)
    local tc = TYPE[t]
    if tc == "tree" then return nil, "TREE" end
    if tc == "stairs" then -- 目錄只收湊得成三格的（Rules.stairsSet）
        if infiniteWater(p) then return nil, "WATER" end
        -- 能搬或能拆成零件的樓梯片，原版拆解照一般搬動只拆那一片（ISMoveableSpriteProps.lua:41-44），不整組拆，
        -- 和三片都寫整組退料表的做法不合（Place.placeStairs）
        if p:has("CanScrap") or p:has("IsMoveAble") then return nil, "STAIRS_PART" end
        return "stairs"
    end
    -- 車庫門、雙開門的每一片（含開著的）都歸門：拆除照現在的圖認種類（Dismantle.classOf）。目錄只收湊得成整組的頭片、
    -- 第 1 片（Entry.doorSet），整組一起蓋（Place.build）
    if Rules.grouped(p) then return "door" end
    if p:has(doorN) or p:has(doorW) then
        -- 開著的門：關著那張 +2，載入圖塊時引擎替它補上門旗標與 open（IsoWorld.java:1489-1517），和關著那張是同一扇門
        if p:has(doorOpen) then return nil, "DOOR_OPEN" end
        return "door"
    end
    -- 打不破的窗不列：窗自己帶 makeWindowInvincible，或同一格同方向帶 cutN/W 的物件帶它，窗就打不破、爬不過，
    -- 殭屍也不開（IsoWindow.java:1144-1166,429,1104-1128,1308）。原版 tiledef 帶它的 10 張是 8 扇窗與 2 片商場鐵捲門
    -- （location_shop_mall_01_18／19）。旗標只影響窗：牆帶它照列（使用者 2026-11-03 選列鐵捲門），本工具蓋的牆是
    -- IsoThumpable，殭屍打得壞；副作用只有同一格的窗不能用互動鍵開關、爬過（IsoPlayer.java:5234-5237）。同一條邊的
    -- 窗洞早就被牆占走，引擎也只替 WallN 加 cutN、WallW 加 cutW（IsoWorld.java:906-939）。只在窗、窗框、柱子、
    -- 牆面疊圖查（不每格多一次 Java 呼叫），別的種類帶它由 catalog-sp audit 抓。
    if p:has(windowN) or p:has(windowW) then -- 窗一定也帶 WindowN/W，所以先判斷
        if p:has(invincible) then return nil, "INVINCIBLE" end
        return "window"
    end
    if p:has("WindowN") or p:has("WindowW") then
        if p:has(invincible) then return nil, "INVINCIBLE" end
        return "windowFrame"
    end
    if p:has("DoorWallN") or p:has("DoorWallW") or p:has("DoorWallNTrans") or p:has("DoorWallWTrans") then
        return "doorFrame"
    end
    if p:has(HoppableN) or p:has(HoppableW) or p:has(TallHoppableN) or p:has(TallHoppableW) then
        return "fence" -- 先於牆：低柵欄也帶牆鍵
    end
    if p:has("WallN") or p:has("WallW") or p:has("WallNW") or p:has("WallNTrans") or p:has("WallWTrans")
        or p:has("WallNWTrans") then
        -- 帶 makeWindowInvincible 的照列（商場鐵捲門，見上面窗那段）
        return "wall"
    end
    -- 牆角補洞的柱子（WallSE）：使用者 2026-10-31 選新增「柱子」種類，照原版補的轉角柱放（Place.thumpable）
    if p:has(WallSE) then
        if p:has(invincible) then return nil, "INVINCIBLE" end
        if p:has(collideN) or p:has(collideW) then return nil, "BLOCKS_EDGE" end -- 柱子不擋格邊（見 decor）
        return "post"
    end
    -- 地毯（MoveType=FloorRug）照原版搬動放在地板上面、不換掉地板（ISMoveableSpriteProps.lua:2508-2516）。圖塊包的地毯
    -- 也有帶 solidfloor 的（UMCTP、Constown 53 張，2026-11-07 Workshop keke），不當地板：往下照能不能搬分到家具或地面覆蓋。
    -- 帶 FloorOverlay、不帶 diamondFloor 的半格地板（原版 76 張）也不當地板：地圖只把帶 diamondFloor 的換成地板
    -- （CellLoader.java:71），其他掛到原本的地板上（:256-264）；當地板蓋會換掉整格地板，另一半變黑
    local mt = p:get("MoveType")
    if p:has(solidfloor) and mt ~= "FloorRug" and not (p:has(FloorOverlay) and not p:has(diamondFloor)) then -- 平屋頂地板也在這
        -- 坡道（帶斜面屬性的地板片，原版 ramps_01；引擎照圖塊屬性算斜面，IsoGridSquare.java:10202-10268）。照屬性認，
        -- 不寫死名稱；同一組裡沒有斜面屬性的平片照舊是地板。目錄只收湊得成整組的頭片（Entry.rampSet）
        if p:has("SlopedSurfaceDirection") then return "ramp" end
        -- 水面（帶 water 旗標的地板，原版 blends_natural_02_0／5／6／7；使用者 2026-11-13 選做成種類 water，預設關）。照屬性認，
        -- 不寫死名稱：別的 MOD 的水面地板也收。岸邊疊圖片沒有 water 旗標、不是地板，照舊走下面的無限水
        if p:has(waterFlag) then return "water" end
        if infiniteWater(p) then return nil, "WATER" end
        return "floor"
    end
    -- 植物（ornamental、grass）。IsMoveAble 在這裡查一次，後面家具那行沿用
    local mov = p:has("IsMoveAble")
    if mov then
        local o = ornamental(p, nil) -- 明傳 nil：Kahlua 少傳的參數不保證是 nil（殘值為真時墓碑會又被當成植物）
        if o then return plantKind(p) end
        if o == false then return nil, "PLANT" end
    elseif grass(p) then
        return plantKind(p)
    end
    if plantOrObject(p, mov) then return nil, "PLANT" end
    -- 集水的（IsWaterCollector：集雨桶、金屬桶）：B42 只有 entity 的液體容器會接雨水、裝水（FluidContainer 的 RainFactor），
    -- 蓋成 IsoThumpable 是空殼（E2E builder-bili-1109a）；地圖上的集雨桶是生成地圖時才換成 entity
    -- （MORainCollectorBarrel.lua:100-103）。不列，說明寫用原版選單蓋（使用者 2026-11-09 選）
    if p:has("IsWaterCollector") then return nil, "COLLECTOR" end
    if infiniteWater(p) then return nil, "WATER" end
    if p:has("container") then -- 冰箱帶燈，容器優先
        if stackReplaced(p) then return nil, "STACK" end
        return "container"
    end
    if tc == "light" or p:has("LightRadius") then
        -- 不是開關、又沒有 lightR 的不會亮（IsoLightSwitch 只依 lightR 建光源）。有 lightR 就要三色都有：
        -- 建構子三色都照字串轉數字，缺一個就丟錯（IsoLightSwitch.java:77-84；原版 lighting_indoor_03_5 只有 lightR）
        if tc ~= "light" and not p:has("lightR") then return nil, "LIGHT" end
        if p:has("lightR") and not (p:has("lightG") and p:has("lightB")) then return nil, "LIGHT" end
        return "light"
    end
    -- 窗簾只列打開的那張：IsoCurtain 把給的那張當開著、編號 −4 當關著（IsoCurtain.java:91-96）。床單、帳篷布不列
    if tc == "curtain" and mt == "WindowObject" then
        if p:has("IsClosedState") then return nil, "CURTAIN_CLOSED" end
        return "curtain"
    end
    if mov then return "furniture" end -- 可搬的遮雨棚也在這
    if tc == "roof" or p:has("RoofGroup") then return "roof" end -- 屋簷也算
    return decor(name, p, mt)
end

-- 回種類字串；不列時回 nil 與原因碼（建造視窗說明為什麼搜不到，Entry.why；翻譯 IGUI_MBLD_Why_<碼>）：
--   LUA 依名稱不列、WINDOW_STATE 窗的狀態圖、PREFIX 名稱前綴（農作物、非原版白名單或雪景／樹頂／樹幹／燒焦的樹圖、積雪圖這類；前綴裡的觀賞植物、草與白名單原版樹照收）、
--   ENTITY 建造配方的圖、TREE 不列進樹白名單的樹、PLANT 不收的植物（不符白名單的樹、canBeCut、農作物這類不能搬又不是草的、有容器的樹叢）與有功能的
--   物件、COLLECTOR 蓋了裝不了水的集水桶、DOOR_OPEN 開著的門、INVINCIBLE 打不破、WATER 無限水
--   （水井與手壓水泵、水面地板以外）、STACK 疊放圖、STAIRS_PART 能搬或能拆的樓梯片、LIGHT 不會亮或顏色不全的燈、CURTAIN_CLOSED
--   拉上的窗簾、BLOCKS_EDGE 擋一條格邊卻不是牆、NO_KIND 沒有能判斷種類的屬性。
-- name＝sprite 名稱、p＝getProperties()、t＝getType()；呼叫端已經拿到的就直接傳，不再取一次。spr 是 sprite 本身（看多格）。
-- 建造配方的圖（原版或 MOD 的 entity 腳本替它加 EntityScript 旗標與 EntityScriptName，SpriteConfigManager.java:134-140）
-- 只收地板與地面覆蓋（使用者 2026-10-31 選）：放下的是本工具的物件，不是配方的 entity——地圖物件只有讀地圖時才建
-- entity（CellLoader.java:529,539），本工具照種類建 IsoThumpable。其他種類走原版建造。水井（WELL）例外，在前面就回。
-- 帶 solidfloor 的地面覆蓋（實心地毯 FloorRug、半格地板）只有掛得上地板的（單格、帶 FloorOverlay，同 Rules.onFloor）才當
-- 地面覆蓋；多格或沒有 FloorOverlay 的要建成物件，一樓帶 solidfloor 的物件又不能記退料（Place.groundFloor），付了拆不回：
-- 照 0.5.0 當地板（正式服組合 0 張）
local function solidRug(kind, p, spr) -- spr 必填：漏傳時目錄和伺服器會分得不一樣
    return kind == "floorOverlay" and p:has(solidfloor) and not (p:has(FloorOverlay) and spr:getSpriteGrid() == nil)
end
-- 原版可種的樹白名單：照樹種＋表＋編號認（NatureTrees.java:29-41,219-241、IsoTreeJumbo.java:12-57）。本體圖：一般表 0–3、
-- JUMBO 0–1、XL／XXL 0，落葉樹的 XL／XXL 另有 2–5（原版是掛在 0 號上的四季圖；引擎替它們登記了樹頂、樹幹、樹樁，
-- IsoTreeJumbo.java:12-57，直接當本體放得出來）；季節葉圖只有落葉樹有：一般表 8–23
-- （base＝num % 4）、JUMBO 4–11（base＝num % 2），一般葉圖 type＝MAX 且無 tree 屬性，改查 base 圖的 tree 屬性
-- （同時確認 base 是 TYPE=tree，避免 e_newgrass_1_8 這類草圖誤認）。擋掉雪景、XL／XXL 樹頂樹幹燒焦、無貼圖 vegetation_trees_01，
-- 以及不在原版 11 種裡的樹（別的 MOD 照同樣命名加的樹沒驗過）。回 1..8 整數大小, base 名稱（葉圖才有），不合回 nil
local TREE_LAST = { [""] = 3, JUMBO = 1, JUMBOXL = 5, JUMBOXXL = 5 }
local TREE_LEAF_MIN = { [""] = 8, JUMBO = 4 }
local TREE_LEAF_MAX = { [""] = 23, JUMBO = 11 }
local TREE_LEAF_MOD = { [""] = 4, JUMBO = 2 }
-- 原版 11 種：true＝常綠（沒有季節葉圖，XL／XXL 只有 0 號本體）
local TREE_SPECIES = { americanholly = true, canadianhemlock = true, virginiapine = true, riverbirch = false,
    cockspurhawthorn = false, dogwood = false, carolinasilverbell = false, yellowwood = false, easternredbud = false,
    redmaple = false, americanlinden = false }
function Rules.treeSize(name, p)
    local pre, species, fam, num = name:match("^(e_(%l+)(%u*)_1_)(%d+)$")
    local evergreen = TREE_SPECIES[species]
    local last = fam and TREE_LAST[fam]
    num = tonumber(num)
    if evergreen == nil or not last or not num then return nil end
    local base, props
    if num <= last then
        if last == 5 and (num == 1 or (evergreen and num > 1)) then return nil end
        props = p
    else
        if evergreen then return nil end
        local lo = TREE_LEAF_MIN[fam]
        if not lo or num < lo or num > TREE_LEAF_MAX[fam] then return nil end
        base = pre .. (num % TREE_LEAF_MOD[fam])
        local mgr = IsoSpriteManager and IsoSpriteManager.instance
        local named = mgr and mgr:getNamedMap()
        if not (named and named:containsKey(base)) then return nil end
        local bspr = named:get(base)
        if not bspr or TYPE[bspr:getType()] ~= "tree" then return nil end
        props = bspr:getProperties()
    end
    local v = props and props:get("tree")
    local size = v and tonumber(v)
    if size and size >= 1 and size <= 8 and size % 1 == 0 then return size, base end
    return nil
end
function Rules.kindOf(name, p, t, spr)
    if not name then return nil, "NO_KIND" end
    if Rules.DIG[name] then return "dig" end
    if UNLISTED[name] then return nil, "LUA" end
    if WELL[name] or WELL_BASE[name] then return "well" end
    if WINDOW_STATE[name] then return nil, "WINDOW_STATE" end
    local kind, why
    local pre = namePrefix(name)
    if pre then
        -- 只收植物與原版白名單樹的前綴（namePrefix）：e_ 只收草與合白名單的樹；f_bushes 只收能搬的觀賞植物；vegetation_ 的觀賞植物組照兩種植物收，
        -- 能搬卻不是植物的（火鶴、地精、鳥浴盆）往下照一般屬性分。其他一律 PREFIX
        if pre == true then return nil, "PREFIX" end
        if pre == "e" then
            local sz, base = Rules.treeSize(name, p)
            if sz and (base or TYPE[t] == "tree") then return "tree" end
        end
        local set = pre ~= "e" and pre ~= "bush" and pre
        if p:has("IsMoveAble") then
            if pre ~= "e" and ornamental(p, set) then
                kind = "plant"
            elseif not set then
                return nil, "PREFIX"
            end
        elseif pre ~= "bush" and TYPE[t] ~= "tree" and grass(p) then
            kind = "plant"
        else
            return nil, "PREFIX"
        end
        if kind then
            kind, why = plantKind(p)
            if not kind then return nil, why end
        end
    end
    if not kind then kind, why = kindOfProps(name, p, t) end
    if solidRug(kind, p, spr) then kind = "floor" end
    if not p:has(EntityScript) then return kind, why end
    if kind == "floor" or kind == "floorOverlay" then return kind end
    return nil, "ENTITY"
end

function Rules.classify(spr)
    return Rules.kindOf(spr:getName(), spr:getProperties(), spr:getType(), spr)
end

-- 建造配方的主圖放哪個種類的頁籤（client Recipes.lua；使用者 2026-11-09 選照本 MOD 的頁籤）：配方由原版蓋，這裡只決定
-- 列在哪裡，所以只照屬性分（kindOfProps），不跑名稱排除與「配方的圖只收地板」那一關。分不出種類回 nil（Recipes 放家具）
function Rules.recipeKind(spr)
    local p = spr:getProperties()
    local kind = kindOfProps(spr:getName(), p, spr:getType())
    if solidRug(kind, p, spr) then kind = "floor" end
    return kind
end

-- 地面覆蓋裡帶 FloorOverlay 的單格圖：照地圖讀檔的做法掛在那格的地板上（CellLoader.java:256-264），不建物件。
-- 獨立物件的話，原版 tileGeometry.txt 標 Translucent 的（交通標線、污漬、血跡這類）排進半透明層、深度和地板打平，
-- 畫出來只剩一段一段（IsoSprite.java:1073,1118-1125；FBORenderCell.java:1709-1711,1923-1925）。Lua 讀不到這個旗標
-- （IsoSprite.depthFlags 沒有 getter），所以照地圖：FloorOverlay 一律掛。只有 attachedFloor 的（地上的雜物、石頭）
-- 地圖也是獨立物件，照舊。ponytail：多格的地面覆蓋（正式服 14 個 tiledef MOD 都沒有）照舊建物件；有了再逐格掛。
function Rules.onFloor(kind, spr)
    return kind == "floorOverlay" and spr:getSpriteGrid() == nil and spr:getProperties():has(FloorOverlay)
end

-- 牆面疊圖（地腳線、污垢、塗鴉這類，帶 WallOverlay 的掛牆物）：照地圖讀檔掛在那條邊的牆上（CellLoader.java:201-251，
-- 旗標照它的順序看 attachedSE → attachedW → attachedN），獨立物件會和牆的深度打架、畫出斜條紋（2026-11-11 B 站回報）。
-- 回那條邊（"SE"／"W"／"N"），不掛的回 nil。能搬的（IsMoveAble：招牌、掛畫）照舊建物件：原版搬動撿不起附加圖；
-- 多格的照舊（同 Rules.onFloor）。那條邊沒有牆時照舊建物件（Place.wallAt，地圖同一條退路）
function Rules.onWall(kind, spr)
    if kind ~= "wallObject" or spr:getSpriteGrid() ~= nil then return nil end
    local p = spr:getProperties()
    if not p:has(WallOverlay) or p:has("IsMoveAble") then return nil end
    if p:has(attachedSE) then return "SE" end
    if p:has(attachedW) then return "W" end
    if p:has(attachedN) then return "N" end
    return nil
end

-- 固定的貼牆裝飾（窗飾、招牌字、欄杆配件、牆角的線條）：附著物與掛牆物裡單格、不能搬、不擋路，也不會被當成牆（不帶 cut，
-- 帶的話 Place.wallOn 會拿它撐上一層）或地板（帶 solidfloor 的能讓旁邊接著鋪）的。樓上沒有地板的格子也能貼在真的有的那面
-- 牆上（Place.trimSide）
local BULKY = { solid, solidtrans, solidfloor, "BlocksPlacement", collideN, collideW, cutN, cutW }
function Rules.trim(kind, spr)
    if (kind ~= "attached" and kind ~= "wallObject") or spr:getSpriteGrid() ~= nil then return false end
    local p = spr:getProperties()
    if p:has("IsMoveAble") then return false end
    for i = 1, #BULKY do
        if p:has(BULKY[i]) then return false end
    end
    return true
end

-- 貼在格子北邊或西邊那條邊上的（不佔邊）：照地圖掛在那條邊牆上的牆面疊圖（Rules.onWall 的 "N"／"W"），以及帶 cutN 或
-- cutW 的牆面裝飾（wallOverlay）。回那條邊（"N"／"W"），其他回 nil：掛在東南角的、兩條邊都佔的，貼牆放在自己那格的
-- 家具（attached、能搬的掛牆物）也不算。這些和佔格邊的種類一樣從那條邊的任一側動手（Place.edgeSide）：牆的另一側
-- 常是沒挖的土或屋外，要走到目標格本身旁邊就得繞路，或根本到不了
function Rules.wallSide(kind, spr)
    local side = Rules.onWall(kind, spr)
    if side == "N" or side == "W" then return side end
    if kind ~= "wallOverlay" then return nil end
    local p = spr:getProperties()
    local n, w = p:has(cutN), p:has(cutW)
    if n == w then return nil end
    return n and "N" or "W"
end

-- 牆型窗：窗本身就是一整面牆、不用另放窗框（地圖照 IsoWindow 建、不另放窗框，CellLoader.java:128-137），成本照窗框＋窗收。
-- 兩種來源：一、tiledef 寫 wall 型別（例 walls_commercial_01_96，窗和窗框畫在同一張），一律算（使用者裁定）；二、型別不是
-- wall、只寫 windowN/W 的整面玻璃（例 walls_commercial_02_48..55，issue #22），認 GrimeType（引擎不讀，IsoPropertyType.java:82；
-- 原版只寫在這類窗上）。也帶配件記號的（attachedN/W 旗標、WindowShape、MoveType＝Window）是要窗框的一般窗。一般的窗型別是
-- MAX（引擎替帶 windowN/W 的補 WindowN/W 旗標，IsoWorld.java:919-926，不能看旗標分）。只看 tiledef 屬性：伺服器沒有貼圖。
-- 沒寫 GrimeType 的第三方整面玻璃會漏，靠 catalog-sp 的 windowAudit 抓
function Rules.framedWindow(spr)
    if spr:getType() == T.wall then return true end
    local p = spr:getProperties()
    return p:get("GrimeType") ~= nil and p:get("WindowShape") == nil and p:get("MoveType") ~= "Window"
        and not (p:has(attachedN) or p:has(attachedW))
end

-- 沒有窗框牆（帶 WindowN/W 的牆）可配的 WindowShape → 它的框是哪一種（詳情指路、預覽提醒用；放置規則不靠這張表）。
-- 42.22.2 tiledef 統計（2026-11-21）：cut 牆飾（wallOverlay）有形狀 8、3、4，雙開門框牆（doorFrame）有 11、12
Rules.TALL_WINDOW = { ["3"] = "wallOverlay", ["4"] = "wallOverlay", ["8"] = "wallOverlay", ["11"] = "doorFrame", ["12"] = "doorFrame" }

-- 柵欄門：不用門框就能蓋的門。原版配方寫 dontNeedFrame（entity_wood_fencegate.txt 等），地圖上的也沒有門框；圖塊沒有
-- 這個欄位，照「能翻過去」或 CustomName 帶 gate 認（原版 18 張單片柵欄門都叫 Fence gate；圖塊包另有 Fence Gate、
-- Railing Gate、Cell Gate）。p＝門的屬性；只在放門時查，不進目錄迴圈
function Rules.gate(p)
    if p:has(HoppableN) or p:has(HoppableW) or p:has(TallHoppableN) or p:has(TallHoppableW) then return true end
    local name = p:get("CustomName")
    return name ~= nil and name:lower():find("gate", 1, true) ~= nil
end

-- 滑動玻璃門：除了門框，也能裝在牆頂橫條（形狀 SLIDING_FRAME 的 cut 牆飾）底下，不露出門框牆（Workshop 2026-11-23
-- 回報；每款門框牆都開一般門洞，會疊在玻璃後面）。照 DoorSound 認：引擎自己拿這個字串分支（IsoDoor.java:3398-3411），
-- 原版兩組（fixtures_doors_01_108/109、_116/117）與少數圖塊包（例 pert_doors_01_28/29）有寫；沒寫 DoorSound 的滑門認不到。
-- p＝關著那張的屬性（開門圖不帶）
Rules.SLIDING_FRAME = "8"
function Rules.slidingDoor(p)
    return p:get("DoorSound") == "SlidingGlassDoor"
end

-- 這張圖能當哪個形狀的框（Place.lua 的 tallFrame／shapedFrame 認的那種：全高窗、滑門的牆頂橫條）：回 WindowShape，
-- 不能回 nil。和放置同一組條件：帶 cutN／cutW、不是牆角柱，自己不擋那條邊（tallFrame 不認有 collide 的邊）。建成窗的圖
-- 呼叫端不要傳（shapedFrame 跳過 IsoWindow）。建造視窗「找可用的框」用（W.framesOf）；改放置規則時這裡一起改，
-- harness「框清單和 Place.check 對拍」會擋。p＝getProperties()
function Rules.frameOf(p)
    local s = p:get("WindowShape")
    if s == nil or p:has(WallSE) then return nil end
    if (p:has(cutN) and not p:has(collideN)) or (p:has(cutW) and not p:has(collideW)) then return s end
    return nil
end

-- 樓梯一個項目＝同一 tileset 連號三格（B、M、T 同方向，遞增或遞減）。中片、頂片也要照 kindOf
-- 是樓梯：實體腳本、無限水、能搬或能拆成零件、不列清單只寫在某一片時整組不收（目錄只分類底片）。
-- named＝getNamedMap()；只用 get，不用全域 getSprite（查不到會新增空 sprite）。湊不成組回 nil。
function Rules.stairsSet(named, bName)
    local spr = named:get(bName)
    if not spr then return nil end
    local bt = spr:getType()
    if bt ~= T.stairsBN and bt ~= T.stairsBW then return nil end
    local north = bt == T.stairsBN
    local base, n = bName:match("^(.*)_(%d+)$")
    n = tonumber(n)
    if not n then return nil end
    local mt = north and T.stairsMN or T.stairsMW
    local tt = north and T.stairsTN or T.stairsTW
    for _, d in ipairs({ 1, -1 }) do
        local m = named:get(base .. "_" .. (n + d))
        local tp = named:get(base .. "_" .. (n + 2 * d))
        if m and tp and m:getType() == mt and tp:getType() == tt
            and Rules.classify(m) == "stairs" and Rules.classify(tp) == "stairs" then
            return { b = bName, m = m:getName(), t = tp:getName(), dir = north and "N" or "W" }
        end
    end
    return nil
end

-- 格組有空位：寬×高×層數裡有位置沒有圖（L 形的辦公桌、原版那盞跨兩層的吊燈）。引擎移除多格物件與原版拿起都要求每個位置
-- 找得到一片（IsoObjectUtils.getSpriteGridMultiTileObjects、ISMoveableSpriteProps:getSpriteGridCache），有空位就整組失敗：
-- 大錘、原版拿起都拿不掉，所以這類一律由本工具拆（Cost.refund）。沒有格組的圖第一行就返回
function Rules.gridHoles(spr)
    local grid = spr:getSpriteGrid()
    if not grid then return false end
    local w, h, l = grid:getWidth(), grid:getHeight(), grid:getLevels()
    for z = 0, l - 1 do
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                if not grid:getSprite(x, y, z) then return true end
            end
        end
    end
    return false
end

-- 原版圖塊定義的格位拼不起來的多格項目（照原點的名稱），不列：
--   lighting_indoor_03_0：水晶吊燈，四片裡兩片排在上一層樓，照格位放出來是半圈燈座加兩段分開的垂飾
Rules.BAD_GRID = { lighting_indoor_03_0 = true }

return Rules
