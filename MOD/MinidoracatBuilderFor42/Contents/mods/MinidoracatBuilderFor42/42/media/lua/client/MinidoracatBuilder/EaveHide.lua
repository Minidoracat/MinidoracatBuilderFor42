-- 屋簷補藏（常駐、沒有選項；issue #20）：站在自建房裡時，引擎只藏歸屬被收起建築的格（房間矩形四邊各多 1 格，
-- FBORenderCutaways.java:801-837、IsoMetaChunk.java:312-329）。地圖房子另有 emptyoutside 房間把範圍推到屋簷外
-- （IsoMetaGrid.java:2308），自建房（WorldRegionToMetaGrid.java:238,258）沒有，伸出去的屋簷就懸在半空照畫。
-- 這裡替被收起的自建房補上：從引擎已藏的歸屬範圍邊上、比玩家高的格出發，往外一格一格找接著的屋頂格（上下差一層也算），
-- 整格 setDoRender(false) 並標髒（FBORenderCell.java:1696-1697 不畫 doRender 為 false 的物件；doRender 不存檔，
-- IsoObject.java:2161 reset 設回 true），依附在這些格上的封板也藏；不收起就還原。收起名單用樓上的屋頂的下限模型
-- （UR.collapsed）：引擎因其他關注點收起、這裡沒認出時照畫（等於原版）。
-- OnTick 在世界更新之後、繪製之前，換格那一幀就藏；檔案載入時註冊，排在 RoofShow 換替身的 frame 前面，讀到的是原型別。
-- 不在載入時 require RoofShow／UpperRoofs：檔名排在前面，會把它們的事件註冊提前。
-- 這裡什麼都沒藏、收起模型讀得到的範圍裡也沒有自建房時不問收起模型（E.tick；它每 5 秒整個重算，實測一次 1.5–2.75 ms）。
MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local E = B.EaveHide or {}
B.EaveHide = E

local EVERY = 500 -- 站著不動、在車上時多久重掃一次（ms）：加蓋併進同一棟這類變化沒有事件，只能輪詢
local REACH = 4 -- shortcut: 從歸屬範圍邊上往外最多 4 格，更深的外擴照畫；有人回報再加
local CAP = 256 -- shortcut: 一次最多補藏 256 格（接著屋頂的大露台），超過的照畫；有人回報卡或缺再調
local CELL = 256 -- metacell 邊長（IsoCell.CELL_SIZE_IN_SQUARES）

-- want：這裡管的物件 obj → { sprite, x, y, z, 類別（RS.piece 回的、封板 "fascia"、其他 nil）, 物件所在格, 補藏格 }
-- （樓上的屋頂據此畫虛影；補藏格 lit 時引擎照畫、不畫虛影）。hid：現在由這裡關著的 obj → 格子。
-- cells：補藏格 "x,y,z" → { key, src（從哪一格種子長出來）, lit, objs, sq, x, y, z }
local want, hid, cells = {}, {}, {}
local at, lx, ly, lz, lpn = 0, nil, nil, nil, nil
-- 換了就當下重掃（建築成形不發事件，WorldRegionToMetaGrid 沒有 triggerEvent）：玩家那格的建築、那個 metacell 的建築數、
-- 窗邊探頭（收起名單會多那一棟）
local lb, lnb, lpk = nil, nil, nil
-- 被收起各棟房間矩形的簽章 → 歸屬範圍 own 與邊上的欄 edge（換格重掃時簽章一樣就沿用）；欄的歸屬、是不是房間欄（跨掃描記著，
-- 簽章變、建築變、定時重掃才清）
local gsig, gown, gedge = nil, {}, {}
local memo, roomm = {}, {}
-- 「真的屋頂」：called＝上次繪製以來有人叫過 E.real；drew＝畫過一幀了；anyLit＝有亮著的補藏格；
-- rk、rh、rgen＝上次 E.real 用的 real 格、洞、掃描代數
local called, drew, anyLit, rk, rh, rgen, gen = false, false, false, nil, nil, nil, 0
-- 補藏的結果只看收起名單、玩家那層與世界（跟玩家站哪格無關）：ldefs、lz2＝上次往外長用的名單與層；full＝上次清記憶整個重來的時間；
-- dirty＝之後世界可能變了（E.touch：OnObjectAdded、OnTileRemoved、LoadGridsquare、自己蓋好、建築變了）
local ldefs, lz2, full, dirty = nil, nil, 0, true
local FULL = 5000 -- shortcut: 沒有事件的變化（單機原版建造只改格子、不發事件）最多晚 5 秒補藏；有人回報再縮

local function K(x, y) return x * 100000 + y end

-- 被收起的自建房：每個房間矩形的歸屬範圍（x-1..x2、y-1..y2）聯集 own，與 own 裡 8 鄰有 own 外的格 edge（x, y 兩個一組）。
-- 自建房的房間照 8×8 chunk 切成好幾塊，接縫兩邊互為歸屬範圍，都在 own 裡；邊上的格只會在某塊矩形的外框上
local function geom(defs)
    local q, s1, s2, n = {}, 0, 0, 0
    for d in pairs(defs) do
        if d:isUserDefined() then
            local rooms = d:getRooms()
            for i = 0, rooms:size() - 1 do
                local rects = rooms:get(i):getRects()
                for j = 0, rects:size() - 1 do
                    local r = rects:get(j)
                    local x1, y1, x2, y2 = r:getX() - 1, r:getY() - 1, r:getX2(), r:getY2()
                    q[#q + 1], q[#q + 2], q[#q + 3], q[#q + 4] = x1, y1, x2, y2
                    s1, s2, n = s1 + K(x1, y1), s2 + K(x2, y2), n + 1
                end
            end
        end
    end
    local sig = s1 .. ":" .. s2 .. ":" .. n
    if sig == gsig then return false end
    local own, edge, seen = {}, {}, {}
    for i = 1, #q, 4 do
        for x = q[i], q[i + 2] do
            for y = q[i + 1], q[i + 3] do own[K(x, y)] = true end
        end
    end
    local function look(x, y)
        local k = K(x, y)
        if seen[k] then return end
        seen[k] = true
        for dx = -1, 1 do
            for dy = -1, 1 do
                if not own[K(x + dx, y + dy)] then
                    edge[#edge + 1], edge[#edge + 2] = x, y
                    return
                end
            end
        end
    end
    for i = 1, #q, 4 do
        local x1, y1, x2, y2 = q[i], q[i + 1], q[i + 2], q[i + 3]
        for x = x1, x2 do
            look(x, y1)
            look(x, y2)
        end
        for y = y1 + 1, y2 - 1 do
            look(x1, y)
            look(x2, y)
        end
    end
    gsig, gown, gedge = sig, own, edge
    return true
end

-- 照 w（這次管的物件）與 nc（這次的補藏格）藏或還原：亮著的格（真的屋頂照畫）不藏；以物件現在的 doRender 為準，
-- 本來就不畫的不碰、不記；還原前確認物件還在那格（chunk 卸載後物件回池再用，IsoChunk.java:3352-3381）
local function restore(o, sq)
    if o:getSquare() == sq and o:getObjectIndex() >= 0 and not o:getDoRender() then
        o:setDoRender(true)
        sq:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_REDRAW)
    end
end

local function apply(w, nc)
    local changed = false
    for o, sq in pairs(hid) do
        if not w[o] then
            restore(o, sq)
            hid[o] = nil
            changed = true
        end
    end
    local cur = {}
    for o, e in pairs(w) do
        if e[7].lit then
            if hid[o] then
                restore(o, hid[o])
                hid[o] = nil
                changed = true
                cur[o] = e
            elseif o:getDoRender() then
                cur[o] = e
            end
        else
            if o:getDoRender() then
                hid[o] = e[6]
                o:setDoRender(false)
                e[6]:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_REDRAW)
                changed = true
            end
            if hid[o] then cur[o] = e end
        end
    end
    want, cells = cur, nc
    for _, c in pairs(nc) do c.objs = {} end
    for o, e in pairs(cur) do
        local objs = e[7].objs
        objs[#objs + 1] = o
    end
    if changed then B.UpperRoofs.touch() end
end

local function clear()
    gsig, memo, roomm, ldefs = nil, {}, {}, nil
    apply({}, {})
end

local D4 = { 1, 0, -1, 0, 0, 1, 0, -1 }
local D8 = { 1, 1, 1, -1, -1, 1, -1, -1 }

-- 兩個收起名單是不是同一組建築
local function same(a, b)
    if not b then return false end
    local n = 0
    for d in pairs(a) do
        if not b[d] then return false end
        n = n + 1
    end
    for _ in pairs(b) do n = n - 1 end
    return n == 0
end

local function scan(pn, x, y, z, now)
    local UR, RS = B.UpperRoofs, B.RoofShow
    local cell, mg = getCell(), getWorld():getMetaGrid()
    local defs = UR.collapsed(x, y, z, pn)
    -- 名單、層都沒變、世界沒動、5 秒內：結果一樣，不重長（站著不動、在屋裡走動都只問收起模型）
    local stale = dirty or math.abs(now - full) >= FULL
    if not stale and z == lz2 and same(defs, ldefs) then return end
    if stale then gsig, memo, roomm, full = nil, {}, {}, now end
    dirty, ldefs, lz2 = false, defs, z
    if geom(defs) then memo, roomm = {}, {} end
    local own, edge = gown, gedge
    gen = gen + 1
    local w, nc = {}, {}
    if #edge == 0 then
        apply(w, nc)
        return
    end
    -- 每次掃描的記憶：chunk 最高層、欄上各層的格子、格子像不像屋頂、圖塊是不是屋頂構件、是不是封板；
    -- foreign：own 邊上歸屬別棟的欄 → 那一棟（BuildingDef 或 "map"）
    local tops, cols, rf, kinds, fes, foreign = {}, {}, {}, {}, {}, {}
    local function top(cx, cy)
        local k = K(math.floor(cx / 8), math.floor(cy / 8))
        local t = tops[k]
        if t == nil then
            -- 屋簷可能懸空（下面幾層沒有格子），所以照這欄所在 chunk 的最高層往上找（IsoChunk.java:3109；chunk 沒載入回 nil）
            local ch = cell:getChunkForGridSquare(cx, cy, 0)
            t = ch and ch:getMaxLevel() or z
            tops[k] = t
        end
        return t
    end
    local function sqAt(cx, cy, zz)
        local k = K(cx, cy)
        local t = cols[k]
        if not t then
            t = {}
            for z2 = z + 1, top(cx, cy) do t[z2] = cell:getGridSquare(cx, cy, z2) or false end
            cols[k] = t
        end
        return t[zz] or nil
    end
    -- 屋頂構件：RS.piece 認得的，加上圖塊組名含 roofs_ 的（圖塊包的平片、沒型別的飾片；原版另有 walls_exterior_roofs_* 山牆牆面）
    local function roofy(spr)
        local v = kinds[spr]
        if v == nil then
            v = RS.piece(spr) ~= nil
            if not v then
                local n = spr:getName()
                v = n ~= nil and n:find("roofs_", 1, true) ~= nil
            end
            kinds[spr] = v
        end
        return v
    end
    -- 封板（FasciaEdge 在 sprite 欄位，IsoWorld.java:815-816；isFascia 另看那格邊上有沒有牆，IsoObject.java:6587-6630）
    local function fascia(o, spr)
        local v = fes[spr]
        if v == nil then
            v = spr:getFasciaEdge() ~= nil
            fes[spr] = v
        end
        return v and o:isFascia()
    end
    -- 格上有沒有屋頂構件（不算封板）
    local function piece(sq)
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            local spr = o:getSprite()
            if spr and roofy(spr) and not fascia(o, spr) then return true end
        end
        return false
    end
    -- 像屋頂的格：有地板（solidfloor：平屋頂、外擴的樓板）或屋頂構件
    local function roofish(sq)
        local v = rf[sq]
        if v == nil then
            v = sq:has(IsoFlagType.solidfloor) or piece(sq)
            rf[sq] = v
        end
        return v
    end
    -- 欄的歸屬：false＝沒有（自由欄）、true＝被收起那棟、BuildingDef＝隔壁沒被收起的自建房（夾縫欄）、"map"＝地圖房子
    local function kind(cx, cy)
        local k = K(cx, cy)
        local v = memo[k]
        if v == nil then
            local b = mg:getAssociatedBuildingAt(cx, cy)
            if not b then v = false
            elseif defs[b] then v = true
            elseif b:isUserDefined() then v = b
            else v = "map" end
            memo[k] = v
        end
        return v
    end
    -- 別棟的房間欄（哪一層有格子歸屬建築）
    local function room(cx, cy)
        local k = K(cx, cy)
        local v = roomm[k]
        if v == nil then
            v = false
            for z2 = 0, top(cx, cy) do
                local sq = cell:getGridSquare(cx, cy, z2)
                if sq and sq:getBuilding() then
                    v = true
                    break
                end
            end
            roomm[k] = v
        end
        return v
    end
    -- 夾縫欄的格正對著別棟房間欄（先看 4 鄰，沒有房間欄才看 4 個對角），那幾欄上下一層內有屋頂構件：算隔壁的屋頂邊，不藏
    local function faced(cx, cy, zz)
        for pass = 1, 2 do
            local d, any = pass == 1 and D4 or D8, false
            for i = 1, #d, 2 do
                local nx, ny = cx + d[i], cy + d[i + 1]
                local k = K(nx, ny)
                if (not own[k] or foreign[k]) and room(nx, ny) then
                    any = true
                    for z2 = math.max(0, zz - 1), zz + 1 do
                        local sq = cell:getGridSquare(nx, ny, z2)
                        if sq and piece(sq) then return true end
                    end
                end
            end
            if any then return false end
        end
        return false
    end

    -- 種子：own 邊上的欄（歸屬被收起那棟或沒有歸屬：引擎已藏）比玩家高、有物件的格。邊上歸屬別棟的欄（兩棟只隔 1 格、
    -- 引擎算給另一棟；地圖房子）不算 own：自建房的當夾縫欄，往內一格的欄改當邊上
    local qx, qy, qz, qd, qs, qb = {}, {}, {}, {}, {}, {}
    local got, seeded, n = {}, {}, 0
    local function push(cx, cy, zz, d, src, body)
        n = n + 1
        qx[n], qy[n], qz[n], qd[n], qs[n], qb[n] = cx, cy, zz, d, src, body
    end
    local function seed(ex, ey)
        local kd = kind(ex, ey)
        if kd ~= true and kd ~= false then
            foreign[K(ex, ey)] = kd
            return
        end
        seeded[K(ex, ey)] = true
        for zz = z + 1, top(ex, ey) do
            local sq = sqAt(ex, ey, zz)
            if sq and sq:getObjects():size() > 0 then
                local key = ex .. "," .. ey .. "," .. zz
                got[key] = true
                push(ex, ey, zz, 0, key, sq:has(IsoFlagType.solidfloor))
            end
        end
    end
    for i = 1, #edge, 2 do seed(edge[i], edge[i + 1]) end
    for i = 1, #edge, 2 do
        local ex, ey = edge[i], edge[i + 1]
        if foreign[K(ex, ey)] ~= nil then
            for dx = -1, 1 do
                for dy = -1, 1 do
                    local k = K(ex + dx, ey + dy)
                    if own[k] and foreign[k] == nil and not seeded[k] then seed(ex + dx, ey + dy) end
                end
            end
        end
    end
    local taken, bySq = 0, {}
    local function take(cx, cy, zz, sq, key, src)
        taken = taken + 1
        local c = cells[key]
        if not c or c.sq ~= sq then c = { key = key, lit = false } end
        c.src, c.sq, c.x, c.y, c.z = src, sq, cx, cy, zz
        nc[key], got[key], bySq[sq] = c, true, c
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            local spr = o:getSprite()
            if not (spr and fascia(o, spr)) then w[o] = { spr, cx, cy, zz, spr and RS.piece(spr), sq, c } end
        end
    end
    -- 往外長：自由欄的格像屋頂、上下一層內 8 鄰有種子或已收的格、離邊上不超過 REACH 就收，再往外長；夾縫欄的格另要
    -- 來源有地板（被收起那棟的屋頂面，不是飾條接飾條）、不是別棟的房間欄、不正對別棟房間上的屋頂構件，收了不再往外長
    local head = 1
    while head <= n and taken < CAP do
        local ax, ay, az, ad, as, ab = qx[head], qy[head], qz[head], qd[head], qs[head], qb[head]
        head = head + 1
        for dx = -1, 1 do
            for dy = -1, 1 do
                local cx, cy = ax + dx, ay + dy
                local k = K(cx, cy)
                local kd
                if dx == 0 and dy == 0 then kd = nil elseif own[k] then kd = foreign[k] else kd = kind(cx, cy) end
                if kd ~= nil and kd ~= true and kd ~= "map" then
                    for zz = az - 1, az + 1 do
                        local sq = zz > z and sqAt(cx, cy, zz)
                        local key = sq and cx .. "," .. cy .. "," .. zz
                        if sq and not got[key] and roofish(sq) then
                            if kd == false then
                                take(cx, cy, zz, sq, key, as)
                                if ad + 1 < REACH then push(cx, cy, zz, ad + 1, as, sq:has(IsoFlagType.solidfloor)) end
                            elseif ab and not room(cx, cy) and not faced(cx, cy, zz) then
                                take(cx, cy, zz, sq, key, as)
                            end
                        end
                    end
                end
            end
        end
    end
    -- 封板：在依附格的下一層、旁邊一格（IsoObject.java:6633-6700）；依附在補藏格上的，引擎看依附格決定畫不畫
    -- （FBORenderCell.java:2036-2038,4560-4563），照畫，跟著那格藏
    local seen = {}
    for _, c in pairs(nc) do
        for i = c.x - 1, c.x + 1 do
            for j = c.y - 1, c.y + 1 do
                local fsq = cell:getGridSquare(i, j, c.z - 1)
                if fsq and not seen[fsq] then
                    seen[fsq] = true
                    local objs = fsq:getObjects()
                    for k = 0, objs:size() - 1 do
                        local o = objs:get(k)
                        local spr = o:getSprite()
                        local a = spr and fascia(o, spr) and o:getFasciaAttachedSquare()
                        local ac = a and bySq[a]
                        if ac then w[o] = { spr, i, j, c.z - 1, "fascia", fsq, ac } end
                    end
                end
            end
        end
    end
    apply(w, nc)
end

-- 這裡現在什麼都沒藏、沒管（want 的條目都掛在補藏格上，補藏格空的它也是空的）。Kahlua 沒有 next
local function quiet()
    for _ in pairs(cells) do return false end
    for _ in pairs(hid) do return false end
    return true
end

-- 收起模型讀得到的範圍（UR.MODEL_LO、UR.MODEL_SPAN）裡有沒有自建房的房間。格子的建築照 metachunk 登記的房間給
-- （IsoChunk.java:3589、WorldRegionToMetaGrid.java:598-606），這裡用矩形查同一份登記（IsoMetaChunk.java:331-340）。
-- 用五個引數那支：42.21 只有它（六個引數的 42.22 才有）；它不含地圖房子的 emptyoutside 房間，自建房沒有那種房間
-- （WorldRegionToMetaGrid.java:236-262）。IsoMetaGrid 同名那支跨 metacell 時拿地圖的寬高當查詢的寬高
-- （IsoMetaGrid.java:417-427），會漏，所以逐個 metacell 問
local near
local function userNear(mg, x, y)
    local UR = B.UpperRoofs
    local x1, y1, span = x - UR.MODEL_LO, y - UR.MODEL_LO, UR.MODEL_SPAN
    near = near or ArrayList.new()
    near:clear()
    for cy = math.floor(y1 / CELL), math.floor((y1 + span - 1) / CELL) do
        for cx = math.floor(x1 / CELL), math.floor((x1 + span - 1) / CELL) do
            local mc = mg:getCellData(cx, cy)
            if mc then mc:getBuildingsIntersecting(x1, y1, span, span, near) end
        end
    end
    for i = 0, near:size() - 1 do
        if near:get(i):isUserDefined() then return true end
    end
    return false
end

-- 分割畫面（兩位以上本機玩家）不作用：doRender 是物件層級，藏了每個視窗都看不到（FBORenderCell.java:1695-1697）。
-- 只剩一位時（不一定是玩家 1）照常；回那位玩家與編號
local function solo()
    local p, pn
    for i = 0, 3 do
        local q = getSpecificPlayer(i)
        if q then
            if p then return nil end
            p, pn = q, i
        end
    end
    return p, pn
end

-- 換格、換層、換人當下就掃（收起名單沒變就不重長）；玩家那格的建築、metacell 建築數、窗邊探頭變了也當下掃（清記憶）；
-- 站著不動或在車上每 EVERY 掃一次。這裡什麼都沒藏、附近也沒有自建房時不問收起模型（掃了也是空的）
function E.tick()
    local p, pn = solo()
    if not p then
        if lx then
            lx = nil
            clear()
        end
        return
    end
    local x, y, z = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local sq = p:getCurrentSquare()
    local bld = sq and sq:getBuilding()
    local mg = getWorld():getMetaGrid()
    local mc = mg:getCellData(math.floor(x / CELL), math.floor(y / CELL))
    local nb = mc and mc:getBuildingCount() or 0
    local pk = getCell():IsPlayerWindowPeeking(pn)
    local now = getTimestampMs()
    local due = math.abs(now - at) >= EVERY
    local moved = x ~= lx or y ~= ly or z ~= lz or pn ~= lpn
    local hint = bld ~= lb or nb ~= lnb or pk ~= lpk
    if not due and not hint and (not moved or p:getVehicle() ~= nil) then return end
    -- 建築數變了（成形、加蓋，沒有事件）：收起模型記著的掃描線碰到的建築跟著變
    if nb ~= lnb then B.UpperRoofs.reshape() end
    if hint then dirty = true end
    at, lx, ly, lz, lpn, lb, lnb, lpk = now, x, y, z, pn, bld, nb, pk
    -- 收起名單裡不會有自建房，掃了也是 apply({}, {})（geom 只看 isUserDefined）。這段時間沒看世界：下次真的掃描整個重來
    if quiet() and not userNear(mg, x, y) then
        dirty = true
        return
    end
    scan(pn, x, y, z, now)
end

-- 世界可能變了（LoadChunk：一塊載入完；Queue.onResult：自己蓋好）：下次掃描清記憶整個重來
function E.touch() dirty = true end

-- 物件增減（OnObjectAdded：多人收到別人放的；OnTileRemoved：拆掉）：收起模型的記憶也重來（「樓上的屋頂」關著時它沒掛這兩個事件）
local function changed()
    dirty = true
    B.UpperRoofs.reshape()
end

-- 「真的屋頂」換上時（UR.on）告訴這裡哪些格引擎照畫：keys＝這一份 real 格（"x,y,z" → true），h＝玩家的洞。
-- 補藏格的種子是 real 格、自己不在洞裡就亮（doRender 還原，引擎照畫，跟屋頂一樣是實體）；其餘藏、畫虛影。
-- keys 是 nil＝這一幀沒換上（改畫虛影、離開 real）：全部藏
function E.real(pn, keys, h)
    if pn ~= nil and pn ~= lpn then return end
    called = true
    if keys == rk and h == rh and gen == rgen then return end
    rk, rh, rgen = keys, h, gen
    local any = false
    for _, c in pairs(cells) do
        local v = keys ~= nil and keys[c.src] == true and not (h and h[c.key])
        if v ~= c.lit then
            c.lit = v
            for _, o in ipairs(c.objs) do
                local sq = want[o][6]
                if v then
                    if hid[o] then
                        restore(o, sq)
                        hid[o] = nil
                    end
                elseif o:getDoRender() then
                    hid[o] = sq
                    o:setDoRender(false)
                    sq:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_REDRAW)
                end
            end
        end
        if v then any = true end
    end
    anyLit = any
end

-- 上一幀畫完之後沒人叫 E.real（「真的屋頂」這一幀沒換上：選項關了、不在屋裡、游標延後）：亮著的格全部藏回。
-- 換上的時機在 OnTick（RoofShow 不拿游標時）或繪製前（拿游標），這個事件每幀在它們前面
local function net()
    if not drew then return end
    drew = false
    if anyLit and not called then E.real(nil, nil, nil) end
    called = false
end

-- 現在由這裡管的物件（唯讀；樓上的屋頂畫虛影用，條目第 7 欄的補藏格 lit 時跳過）
function E.pieces() return want end

Events.OnTick.Add(E.tick)
Events.OnObjectAdded.Add(changed)
Events.OnTileRemoved.Add(changed)
Events.LoadChunk.Add(E.touch)
Events.OnTickEvenPaused.Add(net)
Events.OnPostRender.Add(function() drew = true end)

return E
