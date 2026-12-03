-- 屋簷補藏（常駐、沒有選項；issue #20）：站在自建房裡時，引擎只藏歸屬被收起建築的格（房間矩形四邊各多 1 格，
-- FBORenderCutaways.java:801-837、IsoMetaChunk.java:312-329）。地圖房子另有 emptyoutside 房間把範圍推到屋簷外
-- （IsoMetaGrid.java:2308），自建房（WorldRegionToMetaGrid.java:238,258）沒有，外圈再外一格的屋簷飾件就懸在半空照畫。
-- 這裡替被收起的自建房補上那一圈：比玩家高、不歸屬任何建築的欄（歸屬隔壁沒被收起的自建房的欄另看 reaches）上的屋頂片
-- （RS.piece，同樓上的屋頂）setDoRender(false)
-- 並標髒那格（FBORenderCell.java:1696-1697 不畫 doRender 為 false 的物件；doRender 不存檔，IsoObject.java:2161 reset 設回 true），
-- 不收起就還原。收起名單用樓上的屋頂的下限模型（UR.collapsed）：引擎因其他關注點收起、這裡沒認出時照畫（等於原版）。
-- OnTick 在世界更新之後、繪製之前，換格那一幀就藏；檔案載入時註冊，排在 RoofShow 換替身的 frame 前面，讀到的是原型別。
-- 不在載入時 require RoofShow／UpperRoofs：檔名排在前面，會把它們的事件註冊提前。
MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local E = B.EaveHide or {}
B.EaveHide = E

local EVERY = 500 -- 站著不動、在車上時多久重掃一次（ms）：建築成形沒有事件（WorldRegionToMetaGrid 不 triggerEvent），只能輪詢

-- want：這裡關掉 doRender、還關著的片 obj → { sprite, x, y, z, RS.piece 的類別, 格子 }（樓上的屋頂據此畫虛影）；
-- hid：這裡關掉的 obj → 格子
local want, hid = {}, {}
local at, lx, ly, lz = 0, nil, nil, nil

-- 被收起的自建房，每個房間矩形歸屬範圍外那一圈（含四角）裡不歸屬地圖房子的欄：x, y, 歸屬的自建房（沒有是 false）三個一組；
-- 另回 own（被收起的歸屬範圍）。歸屬自建房的那棟一定沒被收起：被收起的自建房歸屬範圍都在 own
-- 自建房的房間照 8×8 chunk 切成好幾塊，接縫兩邊互為歸屬範圍：先把每塊的歸屬範圍記進 own，在裡面的不問引擎
local function ring(defs, mg)
    local q, own, seen, cols = {}, {}, {}, {}
    for d in pairs(defs) do
        if d:isUserDefined() then
            local rooms = d:getRooms()
            for i = 0, rooms:size() - 1 do
                local rects = rooms:get(i):getRects()
                for j = 0, rects:size() - 1 do
                    local r = rects:get(j)
                    local x1, y1, x2, y2 = r:getX() - 1, r:getY() - 1, r:getX2(), r:getY2()
                    q[#q + 1], q[#q + 2], q[#q + 3], q[#q + 4] = x1, y1, x2, y2
                    for x = x1, x2 do
                        for y = y1, y2 do own[x * 100000 + y] = true end
                    end
                end
            end
        end
    end
    local function put(x, y)
        local k = x * 100000 + y
        if own[k] or seen[k] then return end
        seen[k] = true
        local b = mg:getAssociatedBuildingAt(x, y)
        if not b or b:isUserDefined() then cols[#cols + 1], cols[#cols + 2], cols[#cols + 3] = x, y, b or false end
    end
    -- shortcut: 只補 1 格，外擴 2 格以上的回報出現再定圈數
    for i = 1, #q, 4 do
        local x1, y1, x2, y2 = q[i] - 1, q[i + 1] - 1, q[i + 2] + 1, q[i + 3] + 1
        for x = x1, x2 do
            put(x, y1)
            put(x, y2)
        end
        for y = y1 + 1, y2 - 1 do
            put(x1, y)
            put(x2, y)
        end
    end
    return cols, own
end

-- 這格有沒有屋頂片（RS.piece 認得、不是封板）
local function roofed(sq, RS)
    if not sq then return false end
    local objs = sq:getObjects()
    for k = 0, objs:size() - 1 do
        local o = objs:get(k)
        local spr = o:getSprite()
        if spr and RS.piece(spr) and not o:isFascia() then return true end
    end
    return false
end

-- 夾在兩棟中間的欄（歸屬隔壁沒被收起的自建房 b）：同一層接著被收起那棟歸屬範圍邊上的屋頂片、又不接著 b 房間上的屋頂片
-- 才藏。分不出是誰的（兩邊都接著）照畫，不在隔壁照畫的屋頂邊挖洞；欄在 b 的房間裡時最近的那欄就是自己，一定照畫。
-- 這種欄上的平屋頂片（"flat"）一律照畫（scan）：隔壁房間上是一般樓板時 b 那側認不出，平屋頂多半是隔壁外擴的屋頂邊
-- shortcut: 隔壁頂是一般樓板、房間外 1 格同層放斜片或飾條時，站被收起那棟裡照樣會藏；有回報再照隔壁房間格有沒有地板分
local function reaches(cell, RS, own, b, x, y, z)
    local rooms = b:getRooms()
    for i = 0, rooms:size() - 1 do
        local rects = rooms:get(i):getRects()
        for j = 0, rects:size() - 1 do
            local r = rects:get(j)
            local x1, y1, x2, y2 = r:getX(), r:getY(), r:getX2() - 1, r:getY2() - 1
            if x >= x1 - 1 and x <= x2 + 1 and y >= y1 - 1 and y <= y2 + 1 then
                local cx, cy = math.max(x1, math.min(x, x2)), math.max(y1, math.min(y, y2))
                if roofed(cell:getGridSquare(cx, cy, z), RS) then return false end
            end
        end
    end
    for dx = -1, 1 do
        for dy = -1, 1 do
            if own[(x + dx) * 100000 + y + dy] and roofed(cell:getGridSquare(x + dx, y + dy, z), RS) then return true end
        end
    end
    return false
end

-- 照 w（這次該藏的片）藏或還原：以物件現在的 doRender 為準。本來就不畫的不碰、不記；
-- 還原前確認物件還在那格（chunk 卸載後物件回池再用，IsoChunk.java:3352-3381）
local function apply(w)
    local keep, changed = {}, false
    for o, sq in pairs(hid) do
        if w[o] then
            keep[o] = sq
        else
            if o:getSquare() == sq and o:getObjectIndex() >= 0 and not o:getDoRender() then
                o:setDoRender(true)
                sq:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_REDRAW)
            end
            changed = true
        end
    end
    hid = keep
    local cur = {}
    for o, e in pairs(w) do
        if o:getDoRender() then
            hid[o] = e[6]
            o:setDoRender(false)
            e[6]:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_REDRAW)
            changed = true
        end
        if hid[o] then cur[o] = e end
    end
    want = cur
    if changed then B.UpperRoofs.touch() end
end

local function scan(x, y, z)
    local UR, RS, w = B.UpperRoofs, B.RoofShow, {}
    -- 「真的屋頂」一直顯示時，被收起的屋頂整片照畫，外圈那一圈也照畫才一致；手上拿著別的游標時屋頂不換（畫虛影，
    -- UpperRoofs 的 idle 窗口遇到 getDrag 不換上），這一圈照藏
    if UR.mode() == "real" and RS.wanted(0, true) and getCell():getDrag(0) == nil then
        apply(w)
        return
    end
    local cell = getCell()
    local cols, own = ring(UR.collapsed(x, y, z), getWorld():getMetaGrid())
    for i = 1, #cols, 3 do
        local bx, by, b = cols[i], cols[i + 1], cols[i + 2]
        local ch = cell:getChunkForGridSquare(bx, by, 0)
        -- 屋簷可能懸空（下面幾層沒有格子），所以照這欄所在 chunk 的最高層往上找（IsoChunk.java:3109；chunk 沒載入回 nil）
        for zz = z + 1, ch and ch:getMaxLevel() or z do
            local sq = cell:getGridSquare(bx, by, zz)
            if sq and (not b or (roofed(sq, RS) and reaches(cell, RS, own, b, bx, by, zz))) then
                local objs = sq:getObjects()
                for k = 0, objs:size() - 1 do
                    local o = objs:get(k)
                    local spr = o:getSprite()
                    local kind = spr and RS.piece(spr)
                    if kind and not o:isFascia() and not (b and kind == "flat") then w[o] = { spr, bx, by, zz, kind, sq } end
                end
            end
        end
    end
    apply(w)
end

-- 換格、換層當下就掃；站著不動或在車上每 EVERY 掃一次。分割畫面不作用（doRender 是物件層級，幾位玩家共用），
-- 全部還原（shortcut: 只剩玩家 1 時也不作用）
function E.tick()
    local p = getNumActivePlayers() == 1 and getSpecificPlayer(0) or nil
    if not p then
        if lx then
            lx = nil
            apply({})
        end
        return
    end
    local x, y, z = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local now = getTimestampMs()
    if math.abs(now - at) < EVERY and ((x == lx and y == ly and z == lz) or p:getVehicle() ~= nil) then return end
    at, lx, ly, lz = now, x, y, z
    scan(x, y, z)
end

-- 現在由這裡關著的片（唯讀；樓上的屋頂畫虛影用）
function E.pieces() return want end

Events.OnTick.Add(E.tick)

return E
