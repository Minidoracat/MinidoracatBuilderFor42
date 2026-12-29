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
-- - 身邊看得到的格（玩家右下 10×10 裡）各是一個關注點，算法同玩家那格；窗邊探頭的那一棟（見 model）。
-- 漏掉的（引擎有藏、這裡不畫）：爬牆、爬窗的目標格。瞄準時的游標不算（FBORenderCutaways.java:619 跳過 mousePointer）。
-- 屋頂片（RS.piece，和同層屋頂同一份判定）：斜屋頂片、原版屋頂圖塊（roofs_）的平屋頂與山牆板等，加上依附在被藏格的屋簷封板
-- （isFascia＋getFasciaAttachedSquare，引擎藏封板的判定 FBORenderCell.java:4560-4563）。
-- 另收屋簷補藏（EaveHide）關掉 doRender 的格（自建房歸屬範圍外接著的屋頂，原因 "eave"）：只畫虛影、不進 real；
-- 「真的屋頂」換上時，從 real 格長出去的補藏格由 EaveHide 照畫實體（E.real），那幾片不畫虛影。
-- 清單照 RoofShow 的節奏重掃：換層立刻、換格或有 touch 滿 500 ms、拿游標時每 500 ms；每幀只走清單。
require "MinidoracatBuilder/PlanLibrary"
MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local UR = B.UpperRoofs or {}
B.UpperRoofs = UR

-- 下拉第幾項（getValue 回 1 起算的序號）→ 模式。只往後加，存過的序號才不會錯位
UR.MODES = { "off", "ghost", "real" }

-- 半徑（格）、往上最多看到第幾層（IsoCell.maxHeight，IsoCell.java:121）、清單上限、重掃間隔（ms）、
-- 「真的屋頂」玩家離上次掃描點幾格內才換（傳送、跑太遠先停，等重掃；格子回收要走出約 30 格才會）
local R, MAXH, MAX, EVERY, NEAR = 20, 32, 400, 500, 8
-- 透明度、屋簷封板（原圖偏白）的亮度倍數、最暗時的亮度
local ALPHA, FASCIA, NIGHT = 0.5, 0.6, 0.3

-- per[pn]：list[i] = 清單一片（見 add）、n、上次掃描的時間與位置 at、x、y、z；「真的屋頂」另有 rs／rg（要掛 grid 的 sprite 與它的
-- grid）、rq／rc（real 格與它們的座標 x, y, z, …）、rk（同序的內容鍵）、rn（real 格數）、zs（real 格的層）、sig（內容鍵串）、
-- rf（real 格上的天花板片）、was（上一次 UR.on 有沒有換）、dq／dk／dsig（已經標髒、烤進繪製快取的那組格）、
-- swapped（這一幀換了，UR.draw 不畫 real 片）、solid（上一次 UR.draw 沒畫 real 片，UR.seer 用）
local per = {}
local mode, live, fresh = "off", false, false
-- 換著的那一次：{ spr、g = 這次真的掛上的 sprite 與 grid, sq、n = 這次真的 set 了 SpriteGridPos 的格與掃描時的物件數,
-- obj = 這次真的關掉 doRender 的天花板片, s = 哪一份, q = idle 換上那一幀標髒的格（含欠的）, pn、idle = 哪個窗口 }；UR.off 換回
local swap
local grids = {} -- sprite → 它的假 grid（離開「真的屋頂」才清）
local gens = 0 -- 候選格內容的代數（realize：要藏的天花板片換了實例就換一個）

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
            -- 跨層物件的底在玩家這層以下時整格照畫（FBORenderCutaways.java:806-812）；不分是哪一層的底，有跨層物件就不畫。
            -- 「真的屋頂」：這格掛著假 grid 的同款 sprite 也會被引擎當成跨層物件、整格照畫（:739-755），記下來給 realize 排除
            if sq:has("SpriteGridPos") then
                c.gp[sq] = true
                return nil
            end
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
-- 碰到的建築記進 c.defs 與這個關注點的 c.cur（碰到任何一棟設 c.hit）；回這條線碰沒碰到孤立結構。同一條線（起點相同）
-- 只走一次（關注點很多、線大多重疊），記在 ceiling 那一筆、跨掃描沿用，走到 c.top（地圖最高層）為止
local function project(c, x, y, z)
    local k = (x * 100000 + y) * 64 + z
    local m = c.lines[k]
    if not m then
        m = { false }
        local cell = c.cell
        while z <= c.top do
            local t = cell:getGridSquare(x, y, z)
            if t then
                local b, w = t:getBuilding(), t
                if not b then
                    b = t:getRoofHideBuilding()
                    if z > 0 and b and b:isEntirelyEmptyOutside() then b, m[1] = nil, true end
                end
                local d = z - 1
                while not b and d >= 0 do
                    local u = cell:getGridSquare(x, y, d)
                    if u then b, w = u:getBuilding() or u:getRoofHideBuilding(), u end
                    d = d - 1
                end
                if b then
                    local def = b:getDef()
                    if def then
                        m[#m + 1] = def
                        -- 自建房的建築物件會被引擎重配（model 驗）：記一格見證，給出這棟的那一格
                        if c.wit[def] == nil and def:isUserDefined() then c.wit[def] = w end
                    end
                elseif z ~= 0 and t:getPlayerBuiltFloor() then
                    m[1] = true
                end
            end
            z, x, y = z + 1, x + 3, y + 3
        end
        c.lines[k] = m
    end
    for i = 2, #m do
        local def = m[i]
        c.hit = true
        c.cur[def] = true
        if not c.defs[def] then
            c.defs[def] = true
            c.nd = c.nd + 1
        end
    end
    return m[1]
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
    while z <= c.top do
        if c.cell:getGridSquare(x, y, z) then return occl(c, x, y, z, right) end
        x, y, z = x + 3, y + 3, z + 1
    end
    return false
end

-- GetBuildingsInFrontOfCharacter（IsoCell.java:3805-3824）：那一格，加上一層的四格（兩格用另一邊的濾鏡）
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

-- 一個關注點（FBORenderCutaways.java:617-633）：先左濾鏡；這個點一棟都沒碰到才再算右濾鏡，孤立結構旗標兩次的都算。
-- 結果（碰到的建築、旗標）跟掃描線一起記在 ceiling 那一筆、跨掃描沿用；看不看得到（isCouldSee）每次照問
local function poi(c, x, y, z)
    local k = (x * 100000 + y) * 64 + z
    local r = c.pois[k]
    if not r then
        c.hit, c.cur = false, {}
        local o = inFront(c, x, y, z, false)
        if not c.hit and inFront(c, x, y, z, true) then o = true end
        r = { c.cur, o }
        c.pois[k] = r
    end
    for def in pairs(r[1]) do
        if not c.defs[def] then
            c.defs[def] = true
            c.nd = c.nd + 1
        end
    end
    if r[2] then c.orphan = true end
end

-- 玩家 chunk map 裡最高的一層（IsoChunkMap.calculateZExtentsForChunkMap 算的 maxHeight 是欄位，Lua 讀不到，照它的算法算）：
-- 掃描線再往上碰不到格子。這一筆也記著掃描線（lines）與關注點（pois）的結果：換 chunk、過 5 秒、世界的形狀變了（UR.reshape：
-- 蓋了、拆了、建築成形）整筆重來；載入格子、補藏換了（UR.touch）不重來：走進新區域時每載入一格都 touch，一次要問整個
-- chunk map（最多 19×19 塊），而且載入的格子在 chunk map 邊上、碰不到掃描線。拿不到 chunk map 時不剪
local tops = {}
local function ceiling(cell, pn, x, y)
    local t = tops[pn]
    local cx, cy, now = math.floor(x / 8), math.floor(y / 8), getTimestampMs()
    if not t or t.cx ~= cx or t.cy ~= cy or math.abs(now - t.at) >= 5000 then
        local v = MAXH - 1
        local cm = cell:getChunkMap(pn)
        if cm then
            v = 0
            local w = math.floor(cm:getWidthInTiles() / 8)
            for i = 0, w - 1 do
                for j = 0, w - 1 do
                    local ch = cm:getChunk(i, j)
                    if ch then v = math.max(v, ch:getMaxLevel()) end
                end
            end
        end
        t = { cx = cx, cy = cy, at = now, v = v, lines = {}, pois = {}, wit = {} }
        tops[pn] = t
    end
    return t
end

-- 窗邊探頭（FBORenderCell.java:252-268、IsoCell.java:3853-3908）：玩家不在建築裡、面向的鄰格（N、W、S、E 依序，斜向兩邊都算）
-- 有建築且視線沒被擋，那一棟也收起。Lua 讀不到視線結果與房間 ID：引擎說有探頭（IsPlayerWindowPeeking）時，朝向對得上、
-- 鄰格有建築的候選都是同一棟才算（不同棟時不知道是哪一棟，少收不多收）
local PEEK = {
    { 0, -1, { NW = true, N = true, NE = true } },
    { -1, 0, { SW = true, W = true, NW = true } },
    { 0, 1, { SE = true, S = true, SW = true } },
    { 1, 0, { NE = true, E = true, SE = true } },
}
local function peek(c, p, pn, x, y, z)
    if not c.cell:IsPlayerWindowPeeking(pn) then return end
    local dir = tostring(IsoDirections.fromAngle(p:getForwardDirection()))
    local def
    for _, d in ipairs(PEEK) do
        if d[3][dir] then
            local t = c.cell:getGridSquare(x + d[1], y + d[2], z)
            local b = t and t:getBuilding()
            local bd = b and b:getDef()
            if bd then
                if def and def ~= bd then return end
                def = bd
            end
        end
    end
    if def and not c.defs[def] then
        c.defs[def] = true
        c.nd = c.nd + 1
    end
end

-- 引擎這一幀的收起名單（c.defs、c.nd）與孤立結構旗標（c.orphan）的下限：玩家那格、身邊看得到的格（CalculatePointsOfInterest，
-- FBORenderCutaways.java:864-909；GetSquaresAroundPlayerSquare，IsoCell.java:3910-3940：玩家右下 10×10 裡斜向 4.5 格內、
-- 看得到、不在別棟裡的格）各是一個關注點，加上窗邊探頭的那一棟。玩家站的格子不在（例如正在掉下去）時引擎不收起建築
-- （IsoCell.java:3808），回 false。漏掉的：爬繩、爬梯時的目標格（FBORenderCutaways.java:870-874；ClimbData 沒開放給 Lua，
-- 引擎只在進場那一刻算一次，Lua 事後重算可能不同格，多收比少收糟，不加）
local function model(c, x, y, z, pn)
    local sq = c.cell:getGridSquare(x, y, z)
    if not sq then return false end
    local t = ceiling(c.cell, pn, x, y)
    -- 區域一變（地板、牆、門窗、樓梯增減，IsoRegions.java:206-214,309-349），那個 metacell 和周圍 8 個的自建房全丟掉重建，
    -- BuildingDef 走物件池（WorldRegionToMetaGrid.java:58-92,205-232,237,550），沒有事件：記著的建築物件可能變成另一棟或空殼。
    -- 見證格的建築對不上就整筆重來
    for def, w in pairs(t.wit) do
        local b = w:getBuilding() or w:getRoofHideBuilding()
        if not b or b:getDef() ~= def then
            t.lines, t.pois, t.wit = {}, {}, {}
            break
        end
    end
    c.lines, c.pois, c.wit, c.top = t.lines, t.pois, t.wit, t.v
    poi(c, x, y, z)
    local p = getSpecificPlayer(pn)
    if not p then return true end
    local px, py = p:getX(), p:getY()
    local b0 = sq:getBuilding()
    local sx, sy = math.floor(px - 4), math.floor(py - 4)
    for j = sy, sy + 9 do
        for i = sx, sx + 9 do
            if (i >= x or j >= y) and (i ~= x or j ~= y) then
                local d = (j - py) - (i - px)
                if d < 4.5 and d > -4.5 then
                    local t = c.cell:getGridSquare(i, j, z)
                    if t and t:isCouldSee(pn) then
                        local b = t:getBuilding()
                        if b == nil or b == b0 then poi(c, i, j, z) end
                    end
                end
            end
        end
    end
    if not b0 then peek(c, p, pn, x, y, z) end
    return true
end

-- model 讀的格子（關注點、掃描線、探頭）都在玩家格的 -4 到 +101 格內：關注點 x-4..x+5（探頭 ±1）；之後 inFront +3、
-- front 每往上找一層 +3、occl +3、project 每升一層 +3，走到 c.top（≤ MAXH - 1）為止，合計 8 + 3 × (c.top - z)（8 ＝ 關注點 5 ＋ occl 3），
-- z = 0、c.top = 31 時是 101。屋簷補藏（EaveHide）照這個範圍查有沒有自建房：x - MODEL_LO 起 MODEL_SPAN 格（-5..+106）。
-- 改關注點的範圍、掃描線的走法或 MAXH 時一起改（harness「收起模型讀的格都在範圍內」）
UR.MODEL_LO, UR.MODEL_SPAN = 5, 112

-- 引擎這一幀一定收起的建築（BuildingDef → true；下限，同 hidden）。屋簷補藏（EaveHide）用；z < 0 時回空表（上面每層都藏）
function UR.collapsed(x, y, z, pn)
    local c = { cell = getCell(), defs = {}, nd = 0 }
    if z >= 0 then model(c, x, y, z, pn or 0) end
    return c.defs
end

-- 清單一片 = { sprite, x, y, z, 調暗（封板）, 原因（hidden 回的）, 類別（RS.piece 回的，或 "fascia"）,
-- 「真的屋頂」時引擎照畫（real 格上的片、依附 real 格的封板；掃描結尾 realize 填） }。回這一片，滿了回 nil
local function add(s, spr, x, y, z, dim, why, kind)
    if s.n >= MAX then return nil end
    s.n = s.n + 1
    s.list[s.n] = { spr, x, y, z, dim, why, kind }
    return s.list[s.n]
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
                    local a = o:getSprite() and not c.eh[o] and o:isFascia() and o:getFasciaAttachedSquare()
                    local why = a and hidden(c, a, a:getX(), a:getY(), a:getZ())
                    local e = why and add(s, o:getSprite(), i, j, z, true, why, "fascia")
                    if e then c.att[e] = a end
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
-- 有孤立結構時先找屋頂片、有才問藏不藏：孤立結構的判定每格要問十幾次引擎（perf4 孤立結構旁重掃約 8.5 ms）。
-- 封板也算屋頂片：isFascia 看那格邊上有沒有牆（IsoObject.java:6587-6630），同一張圖塊在別格可能不是封板；
-- hidden 順便把本來有 SpriteGridPos 的格記進 c.gp（realize 據此不掛同款），只看非封板會漏掉這種格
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
        if kind then
            if not why then
                why = hidden(c, sq, i, j, zz)
                if not why then return true end
            end
            if not o:isFascia() then
                -- 屋簷補藏（EaveHide）藏的片在掃描結尾一起收（原因 "eave"），這裡不重複收（南、東那一圈也可能判成孤立結構）。
                -- 清單滿了：這格只收到一半，realize 看不到沒收進來的片，整格不收 real
                if not c.eh[o] and not add(s, spr, i, j, zz, false, why, kind) then c.cut[i .. "," .. j .. "," .. zz] = true end
                got = true
            end
        end
    end
    if got then fascia(c, s, i, j, zz - 1) end
    return true
end

-- 「真的屋頂」玩家看得到自己：引擎算哪些建築擋住玩家用的那幾條線（IsoGridOcclusionData.java:85-114：玩家格往右下的四條
-- 共用線，加左、右各三條；每升一層往右下斜走 3 格，同 project）經過的樓上格不收 real，照畫虛影。左右兩邊都算（引擎只取
-- 一邊判哪棟收起；角色的圖左右各佔半格）；再往左上多兩格（-1、-2）：角色約兩格高，頭和上身疊在玩家格左上那兩格的畫面
-- 位置（實機 G2：只有遮擋線時二樓的玩家只露出腿）。玩家格的偏移 x, y 成對排
local HOLE = { -2, -2, -1, -1, -2, -1, -1, 0, -1, -2, 0, -1 }
for a = 0, 3 do HOLE[#HOLE + 1], HOLE[#HOLE + 2] = a, a end
for i = 1, #LEFT do HOLE[#HOLE + 1] = LEFT[i] end
for i = 1, #RIGHT do HOLE[#HOLE + 1] = RIGHT[i] end
-- 回洞的鍵表與座標（每格 x, y, z，不重複）
local function hole(x, y, z)
    local h, q = {}, {}
    for d = 1, 7 do
        for i = 1, #HOLE, 2 do
            local a, b, c = x + HOLE[i] + 3 * d, y + HOLE[i + 1] + 3 * d, z + d
            local k = a .. "," .. b .. "," .. c
            if not h[k] then
                h[k] = true
                q[#q + 1], q[#q + 2], q[#q + 3] = a, b, c
            end
        end
    end
    return h, q
end

-- 「真的屋頂」的 real 格：被收起的建築（"building"）裡有屋頂片（斜屋頂、平屋頂、山牆板等，封板除外）的格子。引擎只要格子
-- 有 SpriteGridPos、格上第一個多層 grid 的物件 z − 它在 grid 的層 ≤ 玩家 z，就整格照畫（FBORenderCutaways.java:801-813），
-- 但 MinusFloor 層的物件沒有多層 grid 的不畫（FBORenderCell.java:2463-2484；Floor 層不分照畫），所以格上每一片屋頂片都掛：
-- sprite 放在 8 層 grid 的第 7 層（第 0 層空著：getAnchorSprite 只看第 0 層），只收比玩家高 7 層以內的。格上有一片掛不了
-- （本來就有 grid 的多格物件、能搬的：搬動游標讀 grid 判多格）整格不收。依附 real 格的封板引擎一起畫
-- （FBORenderCell.java:4560-4563）。這裡只記候選格（掃描時算一次）；玩家的洞（hole）在 pick 挖，玩家換格就重挑。
-- 格上不是屋頂片的地板（solidfloor：下一層的天花板 ceilings_*）在 Floor 層也照畫（FBORenderCell.java:2259-2271），洞旁邊
-- 露成黑板（realroof-4 拿掉 68 片 ceilings_01_0 後黑板消失），記進 rf，換上時暫時 setDoRender(false)：getDoRender 為 false
-- 的物件不分層、不畫（FBORenderCell.java:1696-1697）；doRender 不存檔（IsoObject.java 只有 reset 設回 true）
local function realize(s, c, old)
    -- 本來就有 SpriteGridPos 的被藏格上出現的款不能掛（掛了那格就整格照畫）；別人的 grid、能搬的也不能
    local ban, ok = {}, {}
    for sq in pairs(c.gp) do
        local objs = sq:getObjects()
        for j = 0, objs:size() - 1 do
            local spr = objs:get(j):getSprite()
            if spr then ban[spr] = true end
        end
    end
    for i = 1, s.n do
        local e = s.list[i]
        -- e[9]：這片畫在哪一格（封板是它依附的格）；那格 real 時引擎照畫這片
        local a = c.att[e]
        e[9] = a and (a:getX() .. "," .. a:getY() .. "," .. a:getZ()) or (e[2] .. "," .. e[3] .. "," .. e[4])
        if e[6] == "building" and e[7] ~= "fascia" then
            local v = ok[e[9]]
            if v == nil then v = e[4] - c.z <= 7 and not c.cut[e[9]] end
            if v then v = e[1]:getSpriteGrid() == nil and not ban[e[1]] and not e[1]:getProperties():has("IsMoveAble") end
            ok[e[9]] = v
        end
    end
    -- 每個候選格一筆：格子、格上的屋頂 sprite、天花板片（rf）、物件數（UR.off 比對用）、內容鍵 ck（物件數＋各 sprite 的 ID
    -- ＋代數 g：座標沒變、內容變了（多一片天花板、換一款屋頂）也要重烤）
    local cq, at, RS = {}, {}, B.RoofShow
    for i = 1, s.n do
        local e = s.list[i]
        if e[7] ~= "fascia" and ok[e[9]] then
            local r = at[e[9]]
            if r == nil then
                local sq = c.cell:getGridSquare(e[2], e[3], e[4])
                r = sq and { k = e[9], sq = sq, x = e[2], y = e[3], z = e[4], spr = {}, rf = {} } or false
                at[e[9]] = r
                if r then cq[#cq + 1] = r end
            end
            if r then r.spr[#r.spr + 1] = e[1] end
        end
    end
    -- 上一份同一格（old＝上次掃描的候選格）：格子、要藏的天花板片實例都一樣才沿用代數。同款天花板拆掉重蓋（數量、ID、順序
    -- 都一樣）時 ID 串不變，快取裡烤的是舊片那一份、新片沒關，換代數讓 changed 標髒那格
    local prev = {}
    for i = 1, old and #old or 0 do prev[old[i].k] = old[i] end
    for i = 1, #cq do
        local r = cq[i]
        local objs = r.sq:getObjects()
        r.n = objs:size()
        local ck = { r.k, "#", r.n }
        for j = 0, r.n - 1 do
            local o = objs:get(j)
            local spr = o:getSprite()
            ck[#ck + 1] = spr and spr:getID() or "-"
            if spr and not RS.piece(spr) and spr:getProperties():has(IsoFlagType.solidfloor) then r.rf[#r.rf + 1] = o end
        end
        local p = prev[r.k]
        local same = p and p.sq == r.sq and #p.rf == #r.rf
        for j = 1, same and #r.rf or 0 do
            if p.rf[j] ~= r.rf[j] then same = false break end
        end
        if same then
            r.g = p.g
        else
            gens = gens + 1
            r.g = gens
        end
        ck[#ck + 1] = "g" .. r.g
        r.ck = table.concat(ck, ",")
    end
    s.cq = cq
end

-- 照玩家現在站的格（hx, hy）挖洞，從候選格挑出這一份 real 格（引擎照畫的片標 e[8]）；掃描完、玩家換格、世界有異動通知
-- （UR.touch）後的下一次換上時叫（洞跟人走）
local function pick(s, hx, hy)
    -- 附近沒有候選格：不挖洞、不查洞格（空地走動每換一格省一百多次 getGridSquare），清單、位置照常更新
    local h, hq = {}, {}
    if #s.cq > 0 then h, hq = hole(hx, hy, s.z) end
    -- 洞裡本來就有 SpriteGridPos 的格（多格家具）：格上出現的款這次不掛（掛了那格就整格照畫、遮住玩家），用到它的候選格不收。
    -- 直接問世界、不靠掃描的 ban：清單滿 400 片後上面的層不掃，洞格最遠偏移 24 格也超過半徑 R。叫的時候都還沒換上
    -- （scan 在 UR.draw 的 RS.restore 之後、UR.on 在寫入之前），格上的旗標都是本來的。
    -- 這種格上有上一次挑中（掛過）的款：它在洞外時被引擎整格照畫過、烤進繪製快取，剛進洞這次不掛了也要重烤一次（記進 s.hn，
    -- 下一次換上或改畫虛影時標髒）。上一次挑中的款不會在當時的 hb 裡，所以這裡碰到的都是剛進洞（或剛冒出旗標）的格
    local hb, was, hn, cell = {}, {}, s.hn, getCell()
    for i = 1, s.rs and #s.rs or 0 do was[s.rs[i]] = true end
    for i = 1, #hq, 3 do
        local sq = cell:getGridSquare(hq[i], hq[i + 1], hq[i + 2])
        if sq and sq:has("SpriteGridPos") then
            local objs = sq:getObjects()
            local hit = false
            for j = 0, objs:size() - 1 do
                local spr = objs:get(j):getSprite()
                if spr then
                    hb[spr] = true
                    hit = hit or was[spr] == true
                end
            end
            if hit then
                hn = hn or {}
                hn[#hn + 1], hn[#hn + 2], hn[#hn + 3] = hq[i], hq[i + 1], hq[i + 2]
            end
        end
    end
    s.hn = hn
    local rs, rg, rq, rc, rk, zs, rf, rsz, keys, seen = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
    for i = 1, #s.cq do
        local r = s.cq[i]
        local v = not h[r.k]
        for j = 1, v and #r.spr or 0 do
            if hb[r.spr[j]] then v = false break end
        end
        if v then
            keys[r.k] = true
            rq[#rq + 1], rsz[#rsz + 1] = r.sq, r.n
            rc[#rc + 1], rc[#rc + 2], rc[#rc + 3] = r.x, r.y, r.z
            rk[#rk + 1] = r.ck
            zs[r.z] = true
            for j = 1, #r.rf do rf[#rf + 1] = r.rf[j] end
            for j = 1, #r.spr do
                local spr = r.spr[j]
                if not seen[spr] then
                    seen[spr] = true
                    local g = grids[spr]
                    if not g then
                        g = IsoSpriteGrid.new(1, 1, 8)
                        g:setSprite(0, 0, 7, spr)
                        grids[spr] = g
                    end
                    rs[#rs + 1], rg[#rg + 1] = spr, g
                end
            end
        end
    end
    for i = 1, s.n do
        local e = s.list[i]
        e[8] = keys[e[9]] == true
    end
    s.hx, s.hy, s.repick = hx, hy, false
    s.rs, s.rg, s.rq, s.rc, s.rk, s.zs, s.rn, s.sig, s.rf, s.rsz = rs, rg, rq, rc, rk, zs, #rq, table.concat(rk, " "), rf, rsz
    s.keys, s.h = keys, h -- 屋簷補藏（E.real）照這一份 real 格與洞決定補藏格亮不亮
end

local function scan(s, x, y, z, pn)
    local old = s.cq
    s.list, s.n, s.rn, s.cq, s.stale = {}, 0, 0, {}, nil -- 每次換一份
    local RS = B.RoofShow
    local c = { cell = getCell(), mg = getWorld():getMetaGrid(), x = x, y = y, z = z, all = z < 0, defs = {}, nd = 0,
        orphan = false, memo = {}, seen = {}, col = {}, att = {}, gp = {}, cut = {}, kind = {},
        eh = B.EaveHide and B.EaveHide.pieces() or {} }
    if not c.all then
        if not model(c, x, y, z, pn) then return end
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
    -- 屋簷補藏藏起來的格（自建房歸屬範圍外接著的屋頂，引擎照畫、EaveHide 關掉 doRender）上屋頂片與封板也畫虛影；不進 real
    -- （realize 只收 "building"）。第 10 欄記補藏格：「真的屋頂」換上時那格亮著（引擎照畫實體）就不畫虛影
    for _, e in pairs(c.eh) do
        if e[5] then
            local le = add(s, e[1], e[2], e[3], e[4], e[5] == "fascia", "eave", e[5])
            if le then le[10] = e[7] end
        end
    end
    -- 由下往上、由後往前畫，前面的蓋住後面的（家族規則不用 table.sort：Kahlua 的是遞迴快排）
    B.PlanLibrary.sort(s.list, order)
    if mode == "real" then
        realize(s, c, old)
        pick(s, x, y)
    end
end

local dirtied = 0 -- 標髒過幾格（給檢查用：UR.dirtied）
local function dirty(q)
    if not q then return end
    local cell = getCell()
    for i = 1, #q, 3 do
        local sq = cell:getGridSquare(q[i], q[i + 1], q[i + 2])
        if sq then
            sq:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_REDRAW)
            dirtied = dirtied + 1
        end
    end
end

-- real 格變了（重掃、玩家的洞跟著走）：只標髒進出 real 的格與內容變了的格，兩次一樣的烤出來一樣不重烤。
-- aq／bq 是座標（每格 3 個數），ak／bk 是同序的內容鍵（座標＋內容，realize 的 ck）
local function changed(aq, ak, bq, bk)
    local ka, kb, at, q = {}, {}, {}, {}
    for j = 1, #ak do ka[ak[j]] = true end
    for j = 1, #bk do
        kb[bk[j]] = true
        if not ka[bk[j]] then
            local i = j * 3 - 2
            q[#q + 1], q[#q + 2], q[#q + 3] = bq[i], bq[i + 1], bq[i + 2]
            at[bq[i] .. "," .. bq[i + 1] .. "," .. bq[i + 2]] = true
        end
    end
    for j = 1, #ak do
        local i = j * 3 - 2
        if not kb[ak[j]] and not at[aq[i] .. "," .. aq[i + 1] .. "," .. aq[i + 2]] then
            q[#q + 1], q[#q + 2], q[#q + 3] = aq[i], aq[i + 1], aq[i + 2]
        end
    end
    dirty(q)
    return q
end

-- RS.before 換上同層屋頂時叫（同一個時機、同一個換回 RS.restore → UR.off）。「真的屋頂」：real 格的屋頂片 sprite 暫時掛
-- 8 層的 grid、格子 set SpriteGridPos，引擎就整格照畫（見 realize）。restart＝RoofShow 的層剛 flush 過。
-- 有換回 real 格的層（set，併進 RoofShow 停的時候要 flush 的層），沒換回 nil
function UR.on(pn, idle, restart)
    if mode ~= "real" then return nil end
    local s = per[pn]
    if not s then return nil end
    -- restart：停著時 UR.draw 不重掃，chunk 卸載再載入後 realize 記的格子、天花板片可能是回收的舊物件
    -- （IsoChunk.doReuseGridsquares，IsoChunk.java:3351-3381）。候選格跟現在 getGridSquare 拿到的不是同一個物件、或天花板片
    -- 已經不在那一格的物件清單裡（removeFromSquare 不清 square，IsoObject.java:4580-4585；getObjectIndex 查清單，:4873-4875），
    -- 這幀就不寫、畫虛影，UR.draw 立刻重掃
    if restart then
        s.was = false
        local cell = getCell()
        for i = 1, s.cq and #s.cq or 0 do
            local r = s.cq[i]
            local ok = cell:getGridSquare(r.x, r.y, r.z) == r.sq
            for j = 1, ok and #r.rf or 0 do
                local o = r.rf[j]
                if o:getSquare() ~= r.sq or o:getObjectIndex() < 0 then ok = false break end
            end
            if not ok then
                s.stale = true
                break
            end
        end
    end
    local p = getSpecificPlayer(pn)
    -- 分割畫面（拿本工具時 RS.wanted 照換同層，但 grid 掛在全場共用的 sprite 上、幾位玩家的換回順序沒驗）、離掃描點太遠：
    -- 這幀改畫虛影
    local ghost = s.stale or not p or getNumActivePlayers() > 1 or math.floor(p:getZ()) ~= s.z
        or math.abs(math.floor(p:getX()) - s.x) > NEAR or math.abs(math.floor(p:getY()) - s.y) > NEAR
    local taken = false
    if not ghost then
        -- 玩家換格（還沒到重掃）、或世界有異動通知（洞格可能剛載入、剛放了多格家具）：洞與排除名單照現在重挑（不重掃）
        local hx, hy = math.floor(p:getX()), math.floor(p:getY())
        if s.cq and (s.repick or s.hx ~= hx or s.hy ~= hy) then pick(s, hx, hy) end
        -- 掃描之後才冒出別人的 grid：這幀不換（不覆寫），下一次重掃就不收
        for i = 1, (s.rn or 0) > 0 and #s.rs or 0 do
            if s.rs[i]:getSpriteGrid() ~= nil then taken = true break end
        end
        if taken then fresh = true end
    end
    -- 沒有 real 格：也畫虛影
    ghost = ghost or taken or (s.rn or 0) == 0
    -- 手上拿著工具（搬家具這類游標會在 idle 窗口內讀 sprite 的 grid）：idle 窗口不換，但先不標髒——拿的是本工具時游標那條
    -- （RS.before）這一幀就換上；拿別的游標、這幀沒換上的，UR.draw 再標髒
    if not ghost and idle and getCell():getDrag(pn) ~= nil then
        s.swapped, s.pend = false, true
        return nil
    end
    if ghost then
        s.swapped, s.redo = false, nil
        if B.EaveHide then B.EaveHide.real(pn, nil, nil) end
        if s.hn then
            dirty(s.hn) -- 剛進洞的格烤過整格照畫的屋頂：重畫一次
            s.hn = nil
        end
        if s.was then
            dirty(s.dq) -- 快取裡烤著屋頂：重畫一次
            s.was, s.dq, s.dsig = false, nil, nil
        end
        return nil
    end
    -- 繪製快取（FBORenderChunk）只在格子髒了才重烤：換上的第一幀標全部，real 格變了的那一幀標進出的。
    -- 上一次 idle 換上在世界繪製前就被換回（UR.off 記 redo）：那一幀引擎烤的是原版，同一批再標一次。欠的跟著這次的 swap.q
    -- 走，這一窗口真的走到繪後（UR.off(true)）才算還清，又在繪前被換回就繼續欠；游標那條在繪製前一刻換上，標了就算數
    local owe = s.was and s.redo or nil
    if owe then dirty(owe) end
    s.redo = nil
    local q
    if not s.was then
        q = s.rc
        dirty(q)
        s.dq, s.dk, s.dsig = s.rc, s.rk, s.sig
    elseif s.dsig ~= s.sig then
        q = changed(s.dq, s.dk, s.rc, s.rk)
        s.dq, s.dk, s.dsig = s.rc, s.rk, s.sig
    end
    -- 剛進洞、烤過整格照畫的格（pick 記的 s.hn）跟這次進出的格一起標髒一次；併進 q 讓繪前被換回時照樣欠著
    if s.hn then
        dirty(s.hn)
        local m = {}
        for i = 1, q and #q or 0 do m[i] = q[i] end
        for i = 1, #s.hn do m[#m + 1] = s.hn[i] end
        q, s.hn = m, nil
    end
    -- 全部寫完才算換上：中途出錯時這一幀照畫虛影，下一次換上整批重烤
    s.was, s.swapped = false, false
    local spr, gs, set, cnt, hid = {}, {}, {}, {}, {}
    -- 先記、只記真的寫過的：中途出錯 UR.off 也換得乾淨，沒輪到的不碰
    local wq
    if idle then
        wq = q
        if owe then
            wq = {}
            for i = 1, #owe do wq[i] = owe[i] end
            for i = 1, q and #q or 0 do wq[#wq + 1] = q[i] end
        end
    end
    swap = { spr = spr, g = gs, sq = set, n = cnt, obj = hid, s = s, q = wq, pn = pn, idle = idle }
    for i = 1, #s.rs do
        s.rs[i]:setSpriteGrid(s.rg[i])
        spr[i], gs[i] = s.rs[i], s.rg[i]
    end
    for i = 1, #s.rq do
        local sq = s.rq[i]
        if not sq:has("SpriteGridPos") then -- 本來就有的（多格家具）不碰
            sq:set("SpriteGridPos")
            set[#set + 1], cnt[#cnt + 1] = sq, s.rsz[i]
        end
    end
    for i = 1, #s.rf do
        local o = s.rf[i]
        if o:getDoRender() then -- 本來就不畫的不碰
            o:setDoRender(false)
            hid[#hid + 1] = o
        end
    end
    s.was, s.swapped = true, true
    if B.EaveHide then B.EaveHide.real(pn, s.keys, s.h) end
    return s.zs
end

-- 格上有沒有自帶 SpriteGridPos 的物件（格子的屬性是格上物件 sprite 屬性的合集，IsoGridSquare.java:7237-7264）
local function native(objs)
    for i = 0, objs:size() - 1 do
        local spr = objs:get(i):getSprite()
        if spr and spr:getProperties():has("SpriteGridPos") then return true end
    end
    return false
end

-- 換回 UR.on 換上的；可重複叫。grid 被別人換掉的不清；格上物件數跟掃描時不同、又多了自帶 SpriteGridPos 的物件
-- （窗口內 RecalcProperties 從物件重算過）時旗標留著
function UR.off(...)
    local w = swap
    if not w then return end
    local after = ...
    for i = 1, #w.spr do
        if w.spr[i]:getSpriteGrid() == w.g[i] then w.spr[i]:setSpriteGrid(nil) end
    end
    for i = 1, #w.sq do
        local sq = w.sq[i]
        local objs = sq:getObjects()
        if objs:size() == w.n[i] or not native(objs) then sq:unset("SpriteGridPos") end
    end
    for i = 1, #w.obj do w.obj[i]:setDoRender(true) end
    swap = nil
    -- idle 換上、這一幀標過髒，卻在世界繪製前就被換回（晚掛的 OnTick 處理器第一次執行先 RS.restore；after 不是 true）：
    -- 引擎這一幀烤的是原版，下一次換上同一批再標一次，這一幀照畫虛影
    if w.q and not after then w.s.redo, w.s.swapped = w.q, false end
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
    RS.restore(true)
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
    -- idle 窗口因為拿著游標延後、這一幀游標那條也沒換上（別的游標）：快取裡烤著屋頂，重畫一次
    if s.pend then
        s.pend = false
        if not s.swapped then
            if B.EaveHide then B.EaveHide.real(pn, nil, nil) end
            if s.was then
                dirty(s.dq)
                s.was, s.dq, s.dsig = false, nil, nil
            end
        end
    end
    -- 這一幀「真的屋頂」換了：引擎已經照畫 real 片，不再疊虛影。
    -- shortcut: 這一幀剛重掃、real 格變了時照新清單跳過，少畫或疊畫一幀；看得出閃再改成記住換上時的清單
    local skip = s.swapped
    s.swapped, s.solid = false, skip
    local now = getTimestampMs()
    -- stale：停過再開（UR.on 收到 restart），上次掃描的格子可能已經隨 chunk 卸載回收，不等 EVERY 立刻重掃
    if s.stale or s.z ~= z or (math.abs(now - s.at) >= EVERY and (not idle or fresh or s.x ~= x or s.y ~= y)) then
        s.at, s.x, s.y, s.z, fresh = now, x, y, z, false
        scan(s, x, y, z, pn)
    end
    if s.n == 0 then return end
    local v = light()
    local f = v * FASCIA
    for i = 1, s.n do
        local e = s.list[i]
        if not (skip and e[8]) and not (e[10] and e[10].lit) then
            local c = e[5] and f or v
            e[1]:RenderGhostTileColor(e[2], e[3], e[4], c, c, c, ALPHA)
        end
    end
end

local function draw() UR.draw() end

-- 附近的屋頂可能變了：自己蓋好（RS.touch ← Queue.onResult）、拆掉（OnTileRemoved，IsoGridSquare.java:5770）、多人別人蓋好
-- （OnObjectAdded）、載入了格子（RoofShow 的 LoadGridsquare 回呼叫 RS.touch）、屋簷補藏換了。重掃要等 EVERY 到期；洞格的
-- 排除名單在下一次換上前就重挑（s.repick）
function UR.touch()
    fresh = true
    for _, s in pairs(per) do s.repick = true end
end

-- 世界的形狀變了（Queue.onResult、OnObjectAdded、OnTileRemoved、屋簷補藏看到建築數變了）：可能多一層、掃描線碰到的建築
-- 不一樣，chunk map 的最高層與掃描線、關注點的記憶下次重來
function UR.reshape()
    tops = {}
    UR.touch()
end

-- 讀選項時（RS.sync：進遊戲、套用選項、按切換鍵）叫
function UR.sync()
    local t = getOpt("UpperRoofs")
    local was = mode
    mode = t and UR.MODES[t:getValue()] or "off"
    local on = mode ~= "off" and (ticked("ShowRoofs") or ticked("ShowRoofsAlways"))
    -- 離開「真的屋頂」：換著的當下就換回（UR.draw 不再跳過這一幀換上的片），繪製快取裡烤著屋頂的格子重畫一次
    if was == "real" and (mode ~= "real" or not on) then
        UR.off()
        if B.EaveHide then B.EaveHide.real(nil, nil, nil) end
        for _, s in pairs(per) do
            if s.was then dirty(s.dq) end
            dirty(s.hn)
            s.was, s.dq, s.dsig, s.rn, s.cq, s.swapped, s.pend, s.hn, s.solid = false, nil, nil, 0, nil, false, false, nil, false
        end
        grids = {}
    elseif swap and not B.RoofShow.wanted(swap.pn, swap.idle) then
        -- 還在「真的屋頂」、但換著的那個窗口已不符合 RS.wanted（兩個都勾、沒拿工具、idle 窗口換著時只關「一直顯示」）：
        -- 當下換回，烤過的格重畫一次；仍合法的窗口不動
        local s = swap.s
        UR.off()
        if s.was then dirty(s.dq) end
        s.was, s.dq, s.dsig, s.swapped, s.redo, s.solid = false, nil, nil, false, nil, false
    end
    fresh = true
    if on ~= live then
        live = on
        local f = on and "Add" or "Remove"
        Events.OnPostRender[f](draw)
        Events.OnTileRemoved[f](UR.reshape)
        Events.OnObjectAdded[f](UR.reshape)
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

-- 收起的建築裡、有多格家具的格（c.gp）上的 o 引擎照不照畫：格上第一件跨層的物件底在玩家這層以下才照畫，而且只畫地板與
-- 跨層的物件（FBORenderCutaways.java:739-775、FBORenderCell.java:2370-2386）
local function forced(c, o, sq)
    local objs = sq:getObjects()
    for k = 0, objs:size() - 1 do
        local q = objs:get(k)
        local g = q:getSpriteGrid()
        if g and g:getLevels() > 1 then
            local own = o:getSpriteGrid()
            return sq:getZ() - g:getSpriteGridPosZ(q:getSprite()) <= c.z and (o:isFloor() or own ~= nil and own:getLevels() > 1)
        end
    end
    return false
end

-- 右鍵選單找滑鼠指的那片屋頂時問每一件畫不畫得出來（Menu.roofAt，issue #45）。回 fn, 這一幀有沒有虛影；
-- fn(o, sq, x, y, z) → 怎麼畫, 是不是屋頂：2＝畫成虛影（疊在整個畫面上面）；1＝引擎照畫；nil＝看不到。屋頂＝屋頂片
-- （RS.piece）與屋簷封板：引擎收起來又沒畫虛影、關掉 doRender、淡到快看不見（同層屋頂 0.05，FBORenderCell.java:2104）都算
-- 看不到。其他東西只用來判斷有沒有擋在屋頂前面：半透明的、那一面被引擎切開的牆（旗標 1＝北、2＝西，FBORenderCell.java:2093-2095）、
-- 隱形地板不算擋。收起的建築裡有多格家具的格 hidden 一律說沒藏，這裡再分（forced）
function UR.seer(pn)
    local p = getSpecificPlayer(pn)
    local x, y, z = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local c = { cell = getCell(), mg = getWorld():getMetaGrid(), x = x, y = y, z = z, all = z < 0, defs = {}, nd = 0,
        orphan = false, memo = {}, col = {}, gp = {} }
    if not c.all then model(c, x, y, z, pn) end
    -- 這一幀有畫的虛影（條件同 UR.draw；沒在畫時 per 裡留著的是舊的）：ghosts[sprite]["x,y,z"]
    local RS, s, ghosts = B.RoofShow, per[pn], {}
    local n = s and mode ~= "off" and RS.wanted(pn, not RS.held(pn)) and s.n or 0
    for i = 1, n do
        local e = s.list[i]
        local g = ghosts[e[1]] or {}
        ghosts[e[1]] = g
        g[e[2] .. "," .. e[3] .. "," .. e[4]] = (s.solid and e[8] or e[10] and e[10].lit) and 1 or 2
    end
    return function(o, sq, i, j, k)
        local spr = o:getSprite()
        if not spr then return nil end
        local g = ghosts[spr]
        g = g and g[i .. "," .. j .. "," .. k]
        if g then return g, true end
        local at = RS.piece(spr) and sq or (o:isFascia() and o:getFasciaAttachedSquare()) or nil
        if at == nil then
            local p, cut = spr:getProperties(), sq:getPlayerCutawayFlag(pn, 0)
            if spr:getName() == B.Entry.SEAL or p:has(IsoFlagType.cutN) and cut % 2 == 1 or p:has(IsoFlagType.cutW) and cut >= 2 then
                return nil
            end
        end
        if o:getTargetAlpha(pn) < (at and 0.1 or 1) or not o:getDoRender() then return nil end
        local h = at or sq
        if hidden(c, h, h:getX(), h:getY(), h:getZ()) or c.gp[h] and not forced(c, o, h) then return nil end
        return 1, at ~= nil
    end, n > 0
end

-- 給檢查用：開機以來標髒過幾格（「真的屋頂」換上、real 格變了、換回時讓繪製快取重烤的格數）
function UR.dirtied() return dirtied end

return UR
