-- 室內缺口查詢（issue #13）：只看區域牆位元的「牆端延伸」法，找出圍合缺口並分類；伺服器與單機共用。
require "MinidoracatBuilder/Place"
require "MinidoracatBuilder/Dismantle"

MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local Gaps = B.Gaps or {}
B.Gaps = Gaps

-- MS＝客戶端兩次查詢的間隔；SRV_MS＝伺服器限速，比 MS 短，客戶端照自己的時鐘算好的下一次不會剛好撞在限速內被丟掉
-- （同 Admin LEDGER_GAP_MS 3000／Server LEDGERS_MS 1000）
Gaps.R, Gaps.MAX_W, Gaps.REACH, Gaps.MS, Gaps.SRV_MS, Gaps.MAX_SEGS = 20, 8, 40, 2000, 1000, 32

local LOG = "[MinidoracatBuilderFor42] "
local DX = { [0] = 0, -1, 0, 1 } -- 0 北 1 西 2 南 3 東
local DY = { [0] = -1, 0, 1, 0 }

local function has(f, b) return f >= 0 and math.floor(f / b) % 2 == 1 end

-- 純函式：從 (x0, y0) 找圍合缺口。flagsAt(x, y) 回區域位元（-1＝沒資料）。
-- 回 { v = "closed"|"wide"|"gaps", cells, edges = { x, y, side, inner, ... } }；side 1＝北邊、2＝西邊
function Gaps.find(flagsAt, x0, y0)
    local R, MAXW = Gaps.R, Gaps.MAX_W
    local lo = R + MAXW + 2
    local span = 2 * lo + 1
    local fc = {}
    local function ck(x, y) return (y - y0 + lo) * span + (x - x0 + lo) end
    local function F(x, y)
        local k = ck(x, y)
        local v = fc[k]
        if v == nil then v = flagsAt(x, y); fc[k] = v end
        return v
    end
    if F(x0, y0) < 0 then return { v = "wide" } end
    local function wall(x, y, side) return has(F(x, y), side) end
    local virt, top = {}, 0 -- 邊 → 第幾級才算牆；top＝用到的最高級
    -- 從 (sx,sy) 走：不穿牆、不穿 lv 級以內的虛擬牆。set[格]=id。回 走出框或走到沒資料的格、撞到的虛擬牆、格數
    local function flood(sx, sy, lv, set, id, stop)
        local q, head, hits, hn, hitSeen, cells, esc = { sx, sy }, 1, {}, 0, {}, 1, false
        set[ck(sx, sy)] = id
        while head <= #q do
            local x, y = q[head], q[head + 1]
            head = head + 2
            for d = 0, 3 do
                local ex, ey, es
                if d == 0 then ex, ey, es = x, y, 1
                elseif d == 1 then ex, ey, es = x, y, 2
                elseif d == 2 then ex, ey, es = x, y + 1, 1
                else ex, ey, es = x + 1, y, 2 end
                if not wall(ex, ey, es) then
                    local nx, ny = x + DX[d], y + DY[d]
                    local k = ck(ex, ey) * 2 + es
                    local v = virt[k]
                    if v and v <= lv then
                        if not hitSeen[k] then
                            hitSeen[k] = true
                            hits[hn + 1], hits[hn + 2], hits[hn + 3], hits[hn + 4], hits[hn + 5] = ex, ey, es, nx, ny
                            hn = hn + 5
                        end
                    elseif math.abs(nx - x0) > R or math.abs(ny - y0) > R or F(nx, ny) < 0 then
                        if stop then return true end
                        esc = true
                    elseif not set[ck(nx, ny)] then
                        set[ck(nx, ny)] = id
                        q[#q + 1], q[#q + 2] = nx, ny
                        cells = cells + 1
                    end
                end
            end
        end
        return esc, hits, hn, cells
    end
    local esc, hits, hn, cells = flood(x0, y0, 0, {}, 1, true)
    if not esc then return { v = "closed", cells = cells } end

    local function vedge(vx, vy, d) -- 頂點（格子左上角）往 d 方向那條邊：哪一格的哪一邊
        if d == 0 then return vx, vy - 1, 2
        elseif d == 1 then return vx - 1, vy, 1
        elseif d == 2 then return vx, vy, 2 end
        return vx, vy, 1
    end
    local function deg(vx, vy)
        local n, w = 0, nil
        for d = 0, 3 do
            local ex, ey, es = vedge(vx, vy, d)
            if wall(ex, ey, es) then n, w = n + 1, d end
        end
        return n, w
    end
    local function mark(vx, vy, d, steps, lv)
        if lv > top then top = lv end
        for _ = 1, steps do
            local ex, ey, es = vedge(vx, vy, d)
            local k = ck(ex, ey) * 2 + es
            if not virt[k] or virt[k] > lv then virt[k] = lv end
            vx, vy = vx + DX[d], vy + DY[d]
        end
    end
    for vy = y0 - R, y0 + R + 1 do
        for vx = x0 - R, x0 + R + 1 do
            local n, w = deg(vx, vy)
            if n == 1 then -- 牆端：牆從 w 方向來，往 e 延伸
                local e = (w + 2) % 4
                local hit = false
                for i = 1, MAXW do -- 直行：碰到另一個牆端＝1 級，碰到牆身＝3 級
                    local n2 = deg(vx + DX[e] * i, vy + DY[e] * i)
                    if n2 > 0 then mark(vx, vy, e, i, n2 == 1 and 1 or 3); hit = true; break end
                end
                for s = 1, 3, 2 do -- 橫接：錯開一格的反向牆端＝1 級，同向的牆端（一整面沒蓋）＝2 級
                    local p = (e + s) % 4
                    for j = 1, MAXW do
                        local n2, w2 = deg(vx + DX[p] * j, vy + DY[p] * j)
                        if n2 > 0 then
                            if n2 == 1 and j == 1 and w2 == e then mark(vx, vy, p, 1, 1)
                            elseif n2 == 1 and w2 == w then mark(vx, vy, p, j, 2) end
                            break
                        end
                    end
                end
                if not hit then -- 轉角：直行 i 步再轉 j 步，碰到朝這邊來的牆端＝1 級
                    for i = 1, MAXW - 1 do
                        local cx, cy = vx + DX[e] * i, vy + DY[e] * i
                        local done = false
                        for s = 1, 3, 2 do
                            local p = (e + s) % 4
                            for j = 1, MAXW - i do
                                local n2, w2 = deg(cx + DX[p] * j, cy + DY[p] * j)
                                if n2 > 0 then
                                    if n2 == 1 and w2 == p then mark(vx, vy, e, i, 1); mark(cx, cy, p, j, 1); done = true end
                                    break
                                end
                            end
                        end
                        if done then break end
                    end
                end
            end
        end
    end
    local lv, set = 0, nil
    repeat
        lv, set = lv + 1, {}
        if lv > top then return { v = "wide" } end
        esc, hits, hn, cells = flood(x0, y0, lv, set, 1, true)
    until not esc
    local edges, n, open, id = {}, 0, {}, 1
    for i = 1, hn, 5 do
        local ox, oy = hits[i + 3], hits[i + 4]
        local c = set[ck(ox, oy)]
        if c ~= 1 then -- 另一側也在這一區裡的虛擬牆不擋路
            if c == nil then
                if math.abs(ox - x0) > R or math.abs(oy - y0) > R or F(ox, oy) < 0 then
                    c = 0
                else
                    id = id + 1
                    c = id
                    open[c] = flood(ox, oy, lv, set, c, false)
                end
            end
            edges[n + 1], edges[n + 2], edges[n + 3], edges[n + 4] = hits[i], hits[i + 1], hits[i + 2], c ~= 0 and not open[c]
            n = n + 4
        end
    end
    return { v = "gaps", cells = cells, edges = edges, lv = lv }
end

local function edgeKey(x, y, side)
    return x .. "," .. y .. "," .. side
end

local function segBefore(a, b)
    if a[5] ~= b[5] then return a[5] < b[5] end
    if a[3] ~= b[3] then return a[3] < b[3] end
    if a[2] ~= b[2] then return a[2] < b[2] end
    return a[1] < b[1]
end

-- 純函式：同類、同一條牆線上相連的邊併成段。回 { x, y, side, len, kind, ... }, more
function Gaps.segments(edges, kinds)
    if not edges or #edges == 0 then return {}, false end
    local kindAt, used = {}, {}
    local idx = 0
    for i = 1, #edges, 4 do
        idx = idx + 1
        kindAt[edgeKey(edges[i], edges[i + 1], edges[i + 2])] = (kinds and kinds[idx]) or 1
    end
    local segs = {}
    for i = 1, #edges, 4 do
        local x, y, side = edges[i], edges[i + 1], edges[i + 2]
        local k = edgeKey(x, y, side)
        if not used[k] then
            local kd = kindAt[k]
            local dx, dy = 1, 0
            if side == 2 then dx, dy = 0, 1 end
            while true do
                local pk = edgeKey(x - dx, y - dy, side)
                if kindAt[pk] == kd and not used[pk] then
                    x, y = x - dx, y - dy
                else
                    break
                end
            end
            local sx, sy, len = x, y, 0
            while true do
                local ck = edgeKey(x, y, side)
                if kindAt[ck] == kd and not used[ck] then
                    used[ck] = true
                    len = len + 1
                    x, y = x + dx, y + dy
                else
                    break
                end
            end
            segs[#segs + 1] = { sx, sy, side, len, kd }
        end
    end
    -- 不用 table.sort（verify_mod 禁止）：迭代插入排序，依 (kind, side, y, x) 排定
    for i = 2, #segs do
        local cur, j = segs[i], i - 1
        while j >= 1 and segBefore(cur, segs[j]) do
            segs[j + 1] = segs[j]
            j = j - 1
        end
        segs[j + 1] = cur
    end
    local more = #segs > Gaps.MAX_SEGS
    local limit = more and Gaps.MAX_SEGS or #segs
    local out, on = {}, 0
    for i = 1, limit do
        local s = segs[i]
        out[on + 1], out[on + 2], out[on + 3], out[on + 4], out[on + 5] = s[1], s[2], s[3], s[4], s[5]
        on = on + 5
    end
    return out, more
end

-- 缺口那條邊上的門（照 Safehouse doorOn 重寫，不依賴它）
local function doorOn(sq, side)
    local objs = sq:getSpecialObjects()
    local north = side == 1
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        if (instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor())) and o:getNorth() == north then
            return o
        end
    end
    return nil
end

-- 原版雙開門打開時，第 2、3 片從門洞搬到斜對角那一格（IsoDoor.java:139-148,2711-2716），門洞中間兩條邊上找不到門：
-- 照 Dismantle.DOUBLE_POS 推「關著時在這條邊上」的那一片開著時在哪一格，那裡有同方向、開著、照片號對得上的門就是它
local function movedDoor(cell, x, y, z, side)
    local north = side == 1
    local P = B.Dismantle.DOUBLE_POS[north]
    local shut, open = P[false], P[true]
    for j = 2, 3 do
        local sq = cell:getGridSquare(x - shut[1][j] + open[1][j], y - shut[2][j] + open[2][j], z)
        local o = sq and doorOn(sq, side)
        if o and o:IsOpen() and IsoDoor.getDoubleDoorIndex(o) == j then return o end
    end
    return nil
end

-- 讀取世界物件分類缺口：6 有牆但引擎沒記；2 門開著（雙開門搬走的片也算）；3 門關著也不算牆；4 柱子讓同格西牆不算；
-- 5 只有柱子類圖塊；7 通到隔壁另一區；1 其餘或格子沒載入。回 kind, unloaded
function Gaps.kindOf(cell, x, y, z, side, inner)
    local sq = cell and cell:getGridSquare(x, y, z)
    if sq == nil then return 1, true end
    if has(B.Place.flagsOf(sq), side) then return 6, false end
    local door = doorOn(sq, side)
    if door ~= nil then
        return door:IsOpen() and 2 or 3, false
    end
    if movedDoor(cell, x, y, z, side) then return 2, false end
    if sq:has(IsoFlagType.WallSE) then
        if side == 2 and B.Place.wallOn(sq, false) ~= nil then return 4, false end
        return 5, false
    end
    if inner then return 7, false end
    return 1, false
end

-- 20 格內有已載入、引擎還沒算過的 chunk（getDataChunk 回 nil，同 Place.recheck）：走不出結論是因為沒資料。回那個 chunk 裡
-- 一格有地板的格子，由 Server.gaps 推它喚醒（squareChanged 只收旗標不是 0 的格，IsoRegions.java:309-317；沒發現過的 chunk
-- 會連周圍 7×7 一起讀，IsoRegionWorker.java:380-395）；都沒有（沒載入、沒地板）回 nil
local function cold(cell, x, y)
    for cy = math.floor(math.max(0, y - Gaps.R) / 8), math.floor((y + Gaps.R) / 8) do
        for cx = math.floor(math.max(0, x - Gaps.R) / 8), math.floor((x + Gaps.R) / 8) do
            if IsoRegions.getDataChunk(cx, cy) == nil then
                for i = 0, 63 do
                    local sq = cell:getGridSquare(cx * 8 + i % 8, cy * 8 + math.floor(i / 8), 0)
                    if sq and sq:getFloor() then return sq end
                end
            end
        end
    end
    return nil
end

-- 伺服器計算並組好回傳表（wide 時帶 cold＝要推的格子，Server.gaps 推過後拿掉、改回 wait）
function Gaps.answer(n, x, y, z)
    local t0 = getTimestampMs()
    local function finish(res)
        local ms = getTimestampMs() - t0
        if ms >= 50 then
            print(LOG .. "GAPS slow ms=" .. tostring(ms) .. " v=" .. tostring(res.v)
                .. " at=" .. tostring(x) .. "," .. tostring(y) .. "," .. tostring(z))
        end
        return res
    end
    local r = IsoRegions.getIsoWorldRegion(x, y, z)
    if r and r:isEnclosed() then
        return finish({ n = n, v = "closed", c = r:getSquareSize() })
    end
    local function flagsAt(gx, gy)
        if gx < 0 or gy < 0 then return -1 end
        return IsoRegions.getSquareFlags(gx, gy, z)
    end
    local found = Gaps.find(flagsAt, x, y)
    if found.v == "closed" then
        return finish({ n = n, v = "closed", c = found.cells })
    end
    if found.v == "wide" then
        return finish({ n = n, v = "wide", cold = cold(getCell(), x, y) })
    end
    local cell = getCell()
    local edges, kinds, far, fix = found.edges, {}, 0, 0
    local idx = 0
    for i = 1, #edges, 4 do
        idx = idx + 1
        local ex, ey, side, inner = edges[i], edges[i + 1], edges[i + 2], edges[i + 3]
        local kd, unloaded = Gaps.kindOf(cell, ex, ey, z, side, inner)
        kinds[idx] = kd
        if unloaded then far = far + 1 end
        if kd == 6 then
            fix = fix + 1
            B.Place.recheck(ex, ey, z)
        end
    end
    local g, more = Gaps.segments(edges, kinds)
    return finish({
        n = n,
        v = "gaps",
        g = g,
        c = found.cells,
        more = more and true or nil,
        far = far,
        fix = fix,
    })
end

return Gaps
