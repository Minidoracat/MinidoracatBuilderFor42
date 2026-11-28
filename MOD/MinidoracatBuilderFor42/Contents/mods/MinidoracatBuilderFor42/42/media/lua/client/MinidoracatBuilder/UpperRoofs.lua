-- 樓上的屋頂（ModOptions「UpperRoofs」，預設半透明）：站在屋裡、地下室或玩家蓋的結構下面時，引擎把玩家那一層以上整層不畫
-- （FBORenderCutaways.java:801-837 shouldRenderBuildingSquare）。這裡在 OnPostRender 用 RenderGhostTileColor（IsoSprite.java:519-556）
-- 把那些被藏起來的屋頂片畫成半透明虛影，不改世界、不改型別。
-- 觸發跟同層屋頂（RoofShow）共用同一個開關與按鍵：RS.wanted(pn, idle)，拿著本工具游標那一幀 idle=false（RS.held）。
-- 兩個屋頂選項都關、或這個選項是「不顯示」時，回呼全部摘掉（sync）。
--
-- 只畫引擎這一幀藏起來的（站屋外時引擎照畫樓上的屋頂，不能再疊一層）。Lua 讀不到引擎的 collapse 名單，照引擎的算法取它一定
-- 包含的那一部分（下限）：
-- - 玩家 z < 0：上面每一層都藏（:815-816）。
-- - 玩家所在格這個關注點的 GetBuildingsInFrontOfCharacter（IsoCell.java:3805-3845，FBORenderCutaways.java:617-633 一定算它）：
--   玩家那一格，以及上一層右下的四格（不在就再往上一層、右下 3 格找）各自的遮擋資料（IsoGridOcclusionData.java:85-114：四條
--   共用的右下斜上掃描線，加左或右三條），先用左濾鏡，一棟建築都沒碰到才再用右濾鏡（:621-626）。碰到的建築一定 collapse，格子的
--   associatedBuilding 是其中一棟、z 高於玩家就藏（:805）。玩家在屋裡時自己那一棟就在第一條線的第一格。
-- - 同一組掃描線碰到孤立結構（玩家蓋的地板、整棟空的 roofHide 建築）時全域旗標一定是開的（FBORenderCutaways.java:636），
--   孤立結構格與它的八個鄰格、z 高於玩家就藏（:820-832、1795-1866）。
-- 漏掉的（引擎有藏、這裡不畫）：玩家以外的關注點（爬窗、看得到的同棟格、瞄準時的游標）、從窗戶探頭的那一棟。
-- 屋頂片（RS.piece，和同層屋頂同一份判定）：斜屋頂片、原版屋頂圖塊（roofs_）的平屋頂與山牆板等，加上依附在被藏格的屋簷封板
-- （isFascia＋getFasciaAttachedSquare，引擎藏封板的判定 FBORenderCell.java:4560-4563）。
-- 清單照 RoofShow 的節奏重掃：換層立刻、換格或有 touch 滿 500 ms、拿游標時每 500 ms；每幀只走清單。
require "MinidoracatBuilder/PlanLibrary"
MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local UR = B.UpperRoofs or {}
B.UpperRoofs = UR

-- 下拉第幾項（getValue 回 1 起算的序號）→ 模式。只往後加（之後的「真的屋頂」接第三項），存過的序號才不會錯位
UR.MODES = { "off", "ghost" }

-- 半徑（格）、往上最多看到第幾層（IsoCell.maxHeight，IsoCell.java:121）、清單上限、重掃間隔（ms）
local R, MAXH, MAX, EVERY = 20, 32, 400, 500
-- 透明度、屋簷封板（原圖偏白）的亮度倍數、最暗時的亮度
local ALPHA, FASCIA, NIGHT = 0.5, 0.6, 0.3

-- per[pn]：list[i] = 清單一片（見 add）、n、上次掃描的時間與位置 at、x、y、z
local per = {}
local mode, live, fresh = "off", false, false

local function getOpt(id)
    local o = B.Window and B.Window.options
    return o and o:getOption(id)
end

local function ticked(id)
    local t = getOpt(id)
    return t ~= nil and t:getValue() == true
end

-- 引擎「孤立結構」用的玩家蓋的格子（FBORenderCutaways.java:1868-1870）
local function built(sq)
    return sq:getPlayerBuiltFloor() ~= nil or sq:HasStairs() or sq:getStairPillar() ~= nil
end

local function side(sq)
    return sq ~= nil and sq:getBuilding() == nil and (built(sq) or sq:HasStairsBelow())
end

-- calculateOrphanStructureSquare（FBORenderCutaways.java:1795-1866）照抄；square.associatedBuilding 由 metagrid 算出來
-- （IsoChunk.java:3091、WorldRegionToMetaGrid.java:638），這裡直接問 metagrid
local function orphan(c, sq)
    if not sq then return false end
    local hit = c.memo[sq]
    if hit ~= nil then return hit end
    local b = sq:getBuilding()
    local res
    if not b then
        b = sq:getRoofHideBuilding()
        if b and b:isEntirelyEmptyOutside() then res = true end
    end
    if res == nil then
        local x, y = sq:getX(), sq:getY()
        local d = sq:getZ() - 1
        while not b and d >= 0 do
            local u = c.cell:getGridSquare(x, y, d)
            if u then b = u:getBuilding() or u:getRoofHideBuilding() end
            d = d - 1
        end
        if b or c.mg:getAssociatedBuildingAt(x, y) then
            res = false
        elseif built(sq) then
            res = true
        else
            local cell, z = c.cell, sq:getZ()
            res = side(cell:getGridSquare(x, y - 1, z)) or side(cell:getGridSquare(x - 1, y, z))
                or (sq:has(IsoFlagType.WallSE) and side(cell:getGridSquare(x - 1, y - 1, z)))
        end
    end
    c.memo[sq] = res
    return res
end

-- 引擎這一幀一定藏起來的格子（見檔頭）：回原因 "basement"（玩家 z < 0）、"building"（被收起的建築）、"orphan"（孤立結構），
-- 沒藏回 nil。x、y、z 是 sq 的座標（掃描時已知，省三次呼叫）。引擎照畫的例外一律當沒藏：少畫不疊畫
local function hidden(c, sq, x, y, z)
    if z <= c.z then return nil end
    if c.all then return "basement" end
    if c.nd > 0 then
        -- 同一欄每層問的都一樣，記一次（值 false＝不歸任何建築）
        local k = x * 100000 + y
        local d = c.col[k]
        if d == nil then
            d = c.mg:getAssociatedBuildingAt(x, y) or false
            c.col[k] = d
        end
        if d and c.defs[d] then
            -- 跨層物件的底在玩家這層以下時整格照畫（FBORenderCutaways.java:806-812）；不分是哪一層的底，有跨層物件就不畫
            if sq:has("SpriteGridPos") then return nil end
            return "building"
        end
    end
    -- 玩家上一層的樓梯頂照畫（FBORenderCutaways.java:817-818）
    if z == c.z + 1 and sq:hasFloorAtTopOfStairs() then return nil end
    if not c.orphan then return nil end
    if orphan(c, sq) then return "orphan" end
    -- 引擎先看這格所在 chunk（8×8）那層有沒有孤立結構（FBORenderCutaways.java:821-828），
    -- 鄰格在隔壁 chunk 時這邊不知道本 chunk 有沒有，不算
    local cx, cy = math.floor(x / 8), math.floor(y / 8)
    for i = x - 1, x + 1 do
        for j = y - 1, y + 1 do
            if (i ~= x or j ~= y) and math.floor(i / 8) == cx and math.floor(j / 8) == cy
                and orphan(c, c.cell:getGridSquare(i, j, z)) then return "orphan" end
        end
    end
    return nil
end

-- GetBuildingFloorsProjectedOnSquare（IsoGridOcclusionData.java:117-160）照抄：從 (x, y, z) 起每升一層往右下斜走 3 格，
-- 碰到的建築記進 c.defs；回這條線碰沒碰到孤立結構
local function project(c, x, y, z)
    local found = false
    local cell = c.cell
    while z < MAXH do
        local t = cell:getGridSquare(x, y, z)
        if t then
            local b = t:getBuilding()
            if not b then
                b = t:getRoofHideBuilding()
                if z > 0 and b and b:isEntirelyEmptyOutside() then b, found = nil, true end
            end
            local d = z - 1
            while not b and d >= 0 do
                local u = cell:getGridSquare(x, y, d)
                if u then b = u:getBuilding() or u:getRoofHideBuilding() end
                d = d - 1
            end
            if b then
                local def = b:getDef()
                if def and not c.defs[def] then
                    c.defs[def] = true
                    c.nd = c.nd + 1
                end
            elseif z ~= 0 and t:getPlayerBuiltFloor() then
                found = true
            end
        end
        z, x, y = z + 1, x + 3, y + 3
    end
    return found
end

-- 一格的遮擋資料（IsoGridOcclusionData.java:85-114）：四條共用線，加左濾鏡的左三條或右濾鏡的右三條；回碰沒碰到孤立結構
local LEFT, RIGHT = { 0, 1, 1, 2, 2, 3 }, { 1, 0, 2, 1, 3, 2 }
local function occl(c, x, y, z, right)
    local found = false
    for k = 0, 3 do
        if project(c, x + k, y + k, z) then found = true end
    end
    local d = right and RIGHT or LEFT
    for i = 1, 5, 2 do
        if project(c, x + d[i], y + d[i + 1], z) then found = true end
    end
    return found
end

-- GetBuildingsInFrontOfCharacterSquare（IsoCell.java:3826-3845）：格子不在就往上一層、右下 3 格再找
local function front(c, x, y, z, right)
    while z < MAXH do
        if c.cell:getGridSquare(x, y, z) then return occl(c, x, y, z, right) end
        x, y, z = x + 3, y + 3, z + 1
    end
    return false
end

-- GetBuildingsInFrontOfCharacter（IsoCell.java:3805-3824）：玩家那一格，加上一層的四格（兩格用另一邊的濾鏡）
local function inFront(c, x, y, z, right)
    local found = front(c, x, y, z, right)
    if front(c, x + 2, y + 2, z + 1, right) then found = true end
    if front(c, x + 1, y + 1, z + 1, right) then found = true end
    if right then
        if front(c, x + 3, y + 2, z + 1, false) then found = true end
        if front(c, x + 2, y + 1, z + 1, false) then found = true end
    else
        if front(c, x + 2, y + 3, z + 1, true) then found = true end
        if front(c, x + 1, y + 2, z + 1, true) then found = true end
    end
    return found
end

-- 清單一片 = { sprite, x, y, z, 調暗（封板）, 原因（hidden 回的）, 類別（RS.piece 回的，或 "fascia"） }
local function add(s, spr, x, y, z, dim, why, kind)
    if s.n >= MAX then return end
    s.n = s.n + 1
    s.list[s.n] = { spr, x, y, z, dim, why, kind }
end

-- 依附在被藏格的屋簷封板：封板在依附格的下一層、旁邊一格（IsoObject.java:6633-6700）
local function fascia(c, s, x, y, z)
    for i = x - 1, x + 1 do
        for j = y - 1, y + 1 do
            local sq = c.cell:getGridSquare(i, j, z)
            if sq and not c.seen[sq] then
                c.seen[sq] = true
                local objs = sq:getObjects()
                for k = 0, objs:size() - 1 do
                    local o = objs:get(k)
                    local a = o:getSprite() and o:isFascia() and o:getFasciaAttachedSquare()
                    local why = a and hidden(c, a, a:getX(), a:getY(), a:getZ())
                    if why then add(s, o:getSprite(), i, j, z, true, why, "fascia") end
                end
            end
        end
    end
end

local function order(a, b)
    if a[4] ~= b[4] then return a[4] < b[4] end
    local sa, sb = a[2] + a[3], b[2] + b[3]
    if sa ~= sb then return sa < sb end
    return a[2] < b[2]
end

-- 看一格：格子在就回 true；被藏就收上面的屋頂片（先問圖塊名，是屋頂片才問 isFascia）與依附在它上面的封板。
-- 圖塊類別每次掃描照圖塊記一次（c.kind，false＝不是屋頂片；地面一格好幾個草、樹、牆，同一張圖重複很多）。
-- 有孤立結構時先找屋頂片、有才問藏不藏：孤立結構的判定每格要問十幾次引擎（perf4 孤立結構旁重掃約 8.5 ms）
local function visit(c, s, RS, i, j, zz)
    local b = c.box
    if b and (i < b[1] or i > b[3] or j < b[2] or j > b[4]) then return false end
    local sq = c.cell:getGridSquare(i, j, zz)
    if not sq then return false end
    local why
    if not c.orphan then
        why = hidden(c, sq, i, j, zz)
        if not why then return true end
    end
    local objs, got, kinds = sq:getObjects(), false, c.kind
    for k = 0, objs:size() - 1 do
        local o = objs:get(k)
        local spr = o:getSprite()
        local kind = spr and kinds[spr]
        if kind == nil and spr then
            kind = RS.piece(spr) or false
            kinds[spr] = kind
        end
        if kind and not o:isFascia() then
            if not why then
                why = hidden(c, sq, i, j, zz)
                if not why then return true end
            end
            add(s, spr, i, j, zz, false, why, kind)
            got = true
        end
    end
    if got then fascia(c, s, i, j, zz - 1) end
    return true
end

local function scan(s, x, y, z)
    s.list, s.n = {}, 0 -- 每次換一份
    local RS = B.RoofShow
    local c = { cell = getCell(), mg = getWorld():getMetaGrid(), z = z, all = z < 0, defs = {}, nd = 0, orphan = false,
        memo = {}, seen = {}, col = {}, kind = {} }
    if not c.all then
        -- 玩家站的格子不在（例如正在掉下去）時引擎不收起建築（IsoCell.java:3808）
        if not c.cell:getGridSquare(x, y, z) then return end
        -- 先左濾鏡；一棟都沒碰到才再算右濾鏡（FBORenderCutaways.java:621-626），孤立結構旗標兩次的都算
        c.orphan = inFront(c, x, y, z, false)
        if c.nd == 0 and inFront(c, x, y, z, true) then c.orphan = true end
        if c.nd == 0 and not c.orphan then return end -- 引擎沒藏任何一層（站屋外、旁邊沒有孤立結構）
        -- 只收起建築、旁邊沒有孤立結構時，藏起來的格都在那幾棟的關聯範圍裡：getAssociatedBuildingAt 照房間矩形往西、北
        -- 各多 1 格算（IsoMetaChunk.java:312-329），房間與 emptyoutside 的外框是 BuildingDef 的 x..x2、y..y2
        -- （BuildingDef.java:225-279）。範圍外的格不拿出來看：半徑 20 一層 1681 格，原版兩層屋的範圍只有 160 格
        -- （實機重掃一次約 4 ms，uproof-4）；「這層附近一格都沒有」也只看範圍內
        if not c.orphan then
            local x1, y1, x2, y2
            for d in pairs(c.defs) do
                local a, b2, e, f = d:getX() - 1, d:getY() - 1, d:getX2(), d:getY2()
                x1 = x1 and math.min(x1, a) or a
                y1 = y1 and math.min(y1, b2) or b2
                x2 = x2 and math.max(x2, e) or e
                y2 = y2 and math.max(y2, f) or f
            end
            c.box = { x1, y1, x2, y2 }
        end
    end
    -- 有範圍框時，離玩家比框最遠的邊還遠的圈整圈都在框外，不必走（perf3：剪掉框外的格之後重掃仍約 3.3 ms）
    local rings = R
    local bx = c.box
    if bx then rings = math.min(R, math.max(x - bx[1], bx[3] - x, y - bx[2], bx[4] - y)) end
    -- 每層從玩家頭上一圈一圈往外收：清單滿了留下的是離玩家近的，而且整個停掉不再掃
    for zz = z + 1, MAXH - 1 do
        local any = visit(c, s, RS, x, y, zz)
        for d = 1, rings do
            if s.n >= MAX then break end
            for k = -d, d - 1 do
                if visit(c, s, RS, x + k, y - d, zz) then any = true end
                if visit(c, s, RS, x + d, y + k, zz) then any = true end
                if visit(c, s, RS, x - k, y + d, zz) then any = true end
                if visit(c, s, RS, x - d, y - k, zz) then any = true end
            end
        end
        if s.n >= MAX then break end
        -- 地上這一層附近一格都沒有，再上面也不會有（地下室上面那層可能整片沒有格子，照樣往上看）
        if not any and zz >= 0 then break end
    end
    -- 由下往上、由後往前畫，前面的蓋住後面的（家族規則不用 table.sort：Kahlua 的是遞迴快排）
    B.PlanLibrary.sort(s.list, order)
end

-- 白天 1、夜裡往 NIGHT 降（ClimateManager.getAmbient，ClimateManager.java:518）；不用格子的 getLightInfo（實機整片變黑）
local function light()
    local cm = getClimateManager()
    local a = cm and cm:getAmbient() or 1
    if a > 1 then a = 1 elseif a < 0 then a = 0 end
    return NIGHT + (1 - NIGHT) * a
end

-- OnPostRender 每位本機玩家各發一次，在那位玩家的世界繪製之後（IngameState.java:1185-1200，renderframe(n) 前
-- IsoPlayer.setInstance，:1288-1302），所以 getPlayer() 就是這一次畫的那一位
function UR.draw()
    local RS = B.RoofShow
    if not RS then return end
    RS.restore()
    local p = getPlayer()
    if not p then return end
    local pn = p:getPlayerNum()
    local idle = not RS.held(pn)
    if not RS.wanted(pn, idle) then return end
    local x, y, z = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local s = per[pn]
    if not s then
        s = { list = {}, n = 0, at = 0 }
        per[pn] = s
    end
    local now = getTimestampMs()
    if s.z ~= z or (math.abs(now - s.at) >= EVERY and (not idle or fresh or s.x ~= x or s.y ~= y)) then
        s.at, s.x, s.y, s.z, fresh = now, x, y, z, false
        scan(s, x, y, z)
    end
    if s.n == 0 then return end
    local v = light()
    local f = v * FASCIA
    for i = 1, s.n do
        local e = s.list[i]
        local c = e[5] and f or v
        e[1]:RenderGhostTileColor(e[2], e[3], e[4], c, c, c, ALPHA)
    end
end

local function draw() UR.draw() end

-- 附近的屋頂可能變了：自己蓋好（RS.touch ← Queue.onResult）、拆掉（OnTileRemoved，IsoGridSquare.java:5770）、多人別人蓋好
-- （OnObjectAdded）、載入了格子（RoofShow 的 LoadGridsquare 回呼叫 RS.touch）
function UR.touch() fresh = true end

-- 讀選項時（RS.sync：進遊戲、套用選項、按切換鍵）叫
function UR.sync()
    local t = getOpt("UpperRoofs")
    mode = t and UR.MODES[t:getValue()] or "off"
    local on = mode ~= "off" and (ticked("ShowRoofs") or ticked("ShowRoofsAlways"))
    fresh = true
    if on ~= live then
        live = on
        local f = on and "Add" or "Remove"
        Events.OnPostRender[f](draw)
        Events.OnTileRemoved[f](UR.touch)
        Events.OnObjectAdded[f](UR.touch)
    end
    if not on then per = {} end
end

function UR.mode() return mode end

-- 給檢查用：pn 這一份清單的片數；給 kind（RS.piece 的類別或 "fascia"）只數那一類
function UR.count(pn, kind)
    local s = per[pn]
    if not s then return 0 end
    if not kind then return s.n end
    local n = 0
    for i = 1, s.n do
        if s.list[i][7] == kind then n = n + 1 end
    end
    return n
end

-- pn 這一份清單（每片見 add）與片數；唯讀
function UR.list(pn)
    local s = per[pn]
    return s and s.list or {}, s and s.n or 0
end

return UR
