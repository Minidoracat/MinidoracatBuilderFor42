-- 本 MOD 挖的地下室的格子帳本（只在伺服器）：一格一筆，鍵＝Store.pos、
-- 值＝{ r＝房號?, l＝房間燈? }：r 同一塊裡號碼一樣又連在一起的格子是同一間（Basement.saved），沒有＝沒記房號（只有一間的塊不記）；
-- l＝那一間最後一次被切的房間燈（只記在牆上開關那格，Basement.setLit；不是 boolean 當沒記）。同樣的值
-- 整本共用一個對照表項。算不算室內、哪裡是外邊以這裡為準；鍵只由伺服器寫（Server.complete → commit），
-- 不收客戶端指令。開服載入進 Basement 的集合、當下登錄進引擎；挖了就延後一起登錄、推給附近的玩家。
-- 存檔在 Store（gos_MinidoracatBuilderBasements_<n>.bin，跟世界一起存檔、一起回溯）。
if isClient() then return end
require "Map/SGlobalObjectSystem"
require "MinidoracatBuilder/Store"
require "MinidoracatBuilder/Basement"

MinidoracatBuilder = MinidoracatBuilder or {}
local NAME = "MinidoracatBuilderBasements"
local LOG = "[MinidoracatBuilderFor42] "
local Store, Basement, Place = MinidoracatBuilder.Store, MinidoracatBuilder.Basement, MinidoracatBuilder.Place
local BasementLedger = SGlobalObjectSystem:derive(NAME)
MinidoracatBuilder.BasementLedger = BasementLedger

local S -- 這一場的帳本（initSystem 開）
local EMPTY = {}
local Z = -1
local DUG = { top = true, mid = true, bottom = true, dig = true } -- 記進帳本的角色（樓梯三格也算已挖）
local DIRS = { { 0, -1 }, { -1, 0 }, { 1, 0 }, { 0, 1 } }

function BasementLedger:new()
    return SGlobalObjectSystem.new(self, NAME)
end

-- 值收任何表：r 不是正整數的當成沒記房號（不因為讀不懂房號丟掉那一格）
local function valid(v) return type(v) == "table" end
local function roomOf(v)
    local r = v.r
    return type(r) == "number" and r >= 1 and r == math.floor(r) and r or nil
end
local function litOf(v)
    local l = v.l
    if type(l) == "boolean" then return l end
    return nil
end
local function sig(v)
    local l = litOf(v)
    return "b" .. (roomOf(v) or "") .. (l == nil and "" or l and "+" or "-")
end
local VAL = {} -- 簽名 → 值（共用，記進去之後不改）
local function val(r, l)
    local v = { r = r, l = l }
    local s = sig(v)
    VAL[s] = VAL[s] or v
    return VAL[s]
end

-- 開服分房與分房變了之後寫回（Basement.splitAll、refresh）用的房號讀寫，與房間燈（Basement.setLit、clearLit）。只換帳本裡
-- 已經有的格子（鍵只由 commit 加）；換房號保留那格的 l、設 l 保留房號
local function savedRooms()
    return {
        get = function(x, y)
            local k = Store.pos(x, y, Z)
            local v = k and S:get(k)
            return v and roomOf(v)
        end,
        put = function(x, y, r)
            local k = Store.pos(x, y, Z)
            local v = k and S:get(k)
            if not v then return true end
            return S:put(k, val(r, litOf(v)))
        end,
        lit = function(x, y, l)
            local k = Store.pos(x, y, Z)
            local v = k and S:get(k)
            if not v then return false end
            if litOf(v) == l then return true end
            return S:put(k, val(roomOf(v), l))
        end,
    }
end

-- 開服登錄，兩本帳本（本帳本與燈的帳本 Ledger）都開了才做一次：兩邊的 initSystem 結尾各叫一次，不靠系統的啟動順序。
-- 專用伺服器先從燈的帳本記下開關格（z＝-1、在集合裡、圖是牆上開關 Rules.switchProps，Basement.setSwitchTile），再分房
-- （Basement.splitAll）、全部登錄。單機這時世界已經載完、玩家周圍的 chunk 都在（GameLoadingState.java:308-317 先
-- IsoWorld.init 才 initSystems），照牆分；專用伺服器這時還沒有 chunk，照帳本記的房號分（沒記房號的格子算同一間，chunk
-- 載入後巡查照牆分），之後載入時有 .lotheader 的地圖格引擎自己照 metaGrid 設房間（IsoChunk.java:3588-3591），沒有的由
-- Basement.onChunk 掛回
local started = false
function BasementLedger.start()
    local Ledger = MinidoracatBuilder.Ledger
    if started or not (BasementLedger.instance and Ledger and Ledger.instance) then return end
    started = true
    if isServer() then
        local scan, e = pcall(function()
            local named = IsoSpriteManager.instance:getNamedMap()
            Ledger.eachLight(function(x, y, z, name)
                local spr = z == Z and Basement.has(x, y, z) and named:get(name)
                if spr and MinidoracatBuilder.Rules.switchProps(spr:getProperties()) then Basement.setSwitchTile(x, y, true) end
            end)
        end)
        if not scan then print(LOG .. "basement switch scan failed: " .. tostring(e)) end
    end
    local split, serr = pcall(Basement.splitAll)
    if not split then print(LOG .. "basement split failed: " .. tostring(serr)) end
    local ok, err = pcall(Basement.registerAll)
    if not (ok and err) then print(LOG .. "basement register failed: " .. tostring(err)) end
end

function BasementLedger:initSystem()
    if BasementLedger.instance == self then return end
    SGlobalObjectSystem.initSystem(self)
    self.system:setModDataKeys({})
    self.system:setObjectModDataKeys({})
    self.system:setObjectSyncKeys({})
    S = Store.open(NAME, { id = "basements", label = "basement", valid = valid, sig = sig })
    Basement.saved = savedRooms()
    local tiles, lit = {}, {}
    S:each(function(k, v)
        local x, y, z, edge = Store.unpos(k)
        if z == Z and edge == 0 then
            tiles[#tiles + 1] = { x, y }
            local l = litOf(v)
            if l ~= nil then lit[#lit + 1] = { x, y, l } end
        end
    end)
    Basement.add(tiles)
    Basement.loadLit(lit)
    S:summary()
    BasementLedger.instance = self
    started = false
    BasementLedger.start()
end

-- GOS 會對系統表呼叫這幾個（SGlobalObjectSystem.java:96-162）；本系統不持有全域物件、不收客戶端指令
function BasementLedger:getInitialStateForClient() return nil end
function BasementLedger:isValidIsoObject() return false end
function BasementLedger:newLuaObject() error("MinidoracatBuilder basements own no global objects") end
function BasementLedger:OnChunkLoaded() end
function BasementLedger:OnClientCommand() end

SGlobalObjectSystem.RegisterSystemClass(BasementLedger)

local function areaOf(x, y) return math.floor(x / Basement.AREA), math.floor(y / Basement.AREA) end

-- 所在大區與 tiles 任一格的大區相距不到一區（3×3）的連線玩家，每人呼叫一次 fn(玩家)
local function eachNear(tiles, fn)
    local areas, seen = {}, {}
    for _, t in ipairs(tiles) do
        local ax, ay = areaOf(t[1], t[2])
        local k = ax .. "," .. ay
        if not seen[k] then seen[k], areas[#areas + 1] = true, { ax, ay } end
    end
    local players = getOnlinePlayers()
    for i = 0, players:size() - 1 do
        local p = players:get(i)
        local px, py = areaOf(p:getX(), p:getY())
        for _, a in ipairs(areas) do
            if math.abs(px - a[1]) <= 1 and math.abs(py - a[2]) <= 1 then
                fn(p)
                break
            end
        end
    end
end

-- 指令推給所在大區與 tiles 任一格的大區相距不到一區（3×3）的連線玩家
local function sendNear(cmd, args, tiles)
    local Server = MinidoracatBuilder.Server
    eachNear(tiles, function(p) Server.send(p, cmd, args) end)
end

-- 洞那格：拿掉地板與草、可移除的植物（上下才看得到、走得通），格邊的牆與掛件留著
-- （Basement.checkCell 已經擋掉其他東西）。本工具蓋的地板照拆除退料（Place.refundOf），真的拆掉了才算
-- （transmitRemoveItemFromSquare 回 -1＝沒拆，IsoGridSquare.java:5929-5960）。拆掉地板時補推區域資料
-- （Place.repush；洞在 z=0，引擎的區域資料只收 z ≥ 0，IsoRegionWorker.java:379）。回退料表或 nil
local function openHole(sq)
    local had, gone, objects = nil, false, sq:getObjects()
    for i = objects:size() - 1, 0, -1 do
        local o = objects:get(i)
        local p = o:getProperties()
        local floor = p and p:has(IsoFlagType.solidfloor)
        local tex = o:getTextureName()
        if floor or (p and (p:has(IsoFlagType.canBeRemoved)
            or (p:has(IsoFlagType.vegitation) and o:getType() ~= IsoObjectType.tree)))
            or (tex and tex:find("blends_grassoverlays", 1, true)) then
            local refund = floor and Place.refundOf(o)
            if sq:transmitRemoveItemFromSquare(o) >= 0 and floor then
                gone = true
                if refund then had = refund end
            end
        end
    end
    sq:RecalcAllWithNeighbours(true)
    if gone then Place.repush(sq, nil) end
    return had
end

-- 補洞（openHole 的反向；拆入口樓梯、回填入口格時用）：sq＝z=0 那格。已經有地板回 true；沒有就鋪泥土地（Place.DIRT），
-- 確認真的放上去了才算（引擎丟的例外 Kahlua 只記 log、回 nil，同 Place 的 layFloor；半套的拿掉），重算、補推區域資料。
-- 回 true, 新鋪的地板（本來就有地板時 nil；呼叫端要復原時拆它）或 false, 原因
function BasementLedger.closeHole(sq)
    if sq:getFloor() then return true, nil end
    local obj = sq:addFloor(Place.DIRT)
    if not (obj and sq:getObjects():contains(obj)) then
        local left = sq:getFloor()
        if left then sq:transmitRemoveItemFromSquare(left, false) end
        return false, "hole not closed at " .. sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()
    end
    sq:RecalcAllWithNeighbours(true)
    Place.repush(sq, nil)
    return true, obj
end

-- 帳本寫好之後的一步：出錯只記 log、不丟錯。回 pcall 的結果
local function step(what, fn, ...)
    local ok, res = pcall(fn, ...)
    if not ok then print(LOG .. "basement " .. what .. " failed: " .. tostring(res)) end
    return ok, res
end

-- 從這次要挖的格子 new 往外找地板有、帳本沒有的格子（當機時 chunk 存了、帳本沒存）：z=-1、格子在、有地板、沒有房間
-- （地圖的地下室與別的 MOD 登錄的都有房間）。沿著找到的繼續找，併起來那一塊不超過 Basement.MAX。回 { { x, y, z }, ... }。
-- 每一格照直接挖那一格的同一套檢查（那一格的安全屋、Basement.opens）：不過的不收，也不從它往外找。
-- 只在玩家挖到旁邊時順手收，不掃描、不載入格子。Basement Building 開著時挖不了（Basement.pre 回 DIG_BD），不會走到這裡
local function orphans(player, new)
    local cell, grid, Check = getCell(), getWorld():getMetaGrid(), MinidoracatBuilder.Check
    local seen, ids, size, queue, out, taken = {}, {}, #new, {}, {}, {}
    -- 併進 (x, y) 四鄰的塊之後多幾格（還沒算過的塊）；mark＝記成算過
    local function blocksNear(x, y, mark)
        local n, got = 0, {}
        for _, d in ipairs(DIRS) do
            local id, bn = Basement.blockOf(x + d[1], y + d[2], Z)
            if id and not ids[id] and not got[id] then got[id], n = true, n + bn end
        end
        if mark then
            for id in pairs(got) do ids[id] = true end
        end
        return n
    end
    for _, c in ipairs(new) do
        local k = Place.key(c.x, c.y, Z)
        seen[k], taken[k], queue[#queue + 1] = true, true, c
        size = size + blocksNear(c.x, c.y, true)
    end
    local i = 1
    while queue[i] and size < Basement.MAX do
        local q = queue[i]
        for _, d in ipairs(DIRS) do
            local x, y = q.x + d[1], q.y + d[2]
            local k = Place.key(x, y, Z)
            if not seen[k] then
                seen[k] = true
                local sq = Basement.inRange(x, y) and not Basement.has(x, y, Z) and cell:getGridSquare(x, y, Z)
                if sq and sq:getFloor() and not grid:getRoomAt(x, y, Z) then
                    local grow = 1 + blocksNear(x, y, false)
                    local c = { x = x, y = y, z = Z, sq = sq }
                    if size + grow <= Basement.MAX and not Check.safehouse(player, c, nil)
                        and not Basement.opens(player, c, nil, taken) then
                        blocksNear(x, y, true)
                        c.sq, taken[k] = nil, true
                        out[#out + 1], queue[#queue + 1], size = c, c, size + grow
                    end
                end
            end
        end
        i = i + 1
    end
    if #out > 0 then print(LOG .. "basement: " .. #out .. " dug tiles missing from the ledger were added back") end
    return out
end

-- 修訂號：每推一次 block、每回填一次加 1，快照與 dug 帶當下的值；客戶端照它略過較舊的（指令不保序，PacketTypes.java:508）。
-- 不存檔：客戶端連線時 Lua 整個重來（ConnectToServerState.java:126），伺服器重開後沒有客戶端留著舊的
local rev = 0

-- Server.complete 在 Place.build 成功後呼叫（cells＝Check.item 的格子，帶 role）；回 holes＝洞格地板的退料表清單、
-- partial＝加進集合、補牆、開洞有一步出錯（玩家看得到的部分沒做完；給蓋的人一句提示）。
-- 帳本寫成功之前不做拿不回來的事（開洞在後）；有一格寫不進去就把這次寫的拿掉並丟錯（Server.complete 撤回、不扣料）。
-- 帳本寫好了就算蓋成（Server.complete 照常扣料、磨鏟子）：之後每一步（加進集合、補牆、開洞、登錄、同步）出錯只記 log、
-- 不丟錯，漏掉的登錄與畫面在下一次開服或進場時照帳本補上。
-- 當機後帳本和地板可能對不上（chunk 隨時寫、帳本跟整體存檔）：帳本有、地板沒有的格子（Basement.pre 當成沒挖過、准它重挖）
-- 不重寫帳本，照樣補牆；地板有、帳本沒有的（orphans）收進這一批
function BasementLedger.commit(player, cells, anchor)
    local new, again = {}, {}
    for _, c in ipairs(cells) do
        if DUG[c.role] and c.z == Z then
            if Basement.has(c.x, c.y, c.z) then again[#again + 1] = { c.x, c.y } else new[#new + 1] = c end
        end
    end
    local found, more = step("adopt", orphans, player, new)
    for _, c in ipairs(found and more or {}) do new[#new + 1] = c end
    local written = {}
    for _, c in ipairs(new) do
        local k = Store.pos(c.x, c.y, c.z)
        if not (k and S and S:put(k, EMPTY)) then
            for _, w in ipairs(written) do S:del(w) end
            error("basement ledger not recorded at " .. c.x .. "," .. c.y .. "," .. c.z)
        end
        written[#written + 1] = k
    end
    local tiles = {}
    for i, c in ipairs(new) do tiles[i] = { c.x, c.y } end
    local ok, added = step("add", Basement.add, tiles)
    local partial = not ok
    if not ok then added = {} end
    for _, t in ipairs(again) do added[#added + 1] = t end
    for _, t in ipairs(added) do
        partial = not step("edges", function()
            Basement.fixEdges(t[1], t[2], Z)
            Basement.fixEdges(t[1] + 1, t[2], Z)
            Basement.fixEdges(t[1], t[2] + 1, Z)
            Basement.fixEdges(t[1] + 1, t[2] + 1, Z) -- 這格是外凸轉角缺的那格時，東南那格的牆角柱拆掉
        end) or partial
    end
    local holes, cell = {}, getCell()
    for _, c in ipairs(cells) do
        local sq = c.role == "hole" and (c.sq or cell:getGridSquare(c.x, c.y, c.z))
        if sq then
            local opened, h = step("hole", openHole, sq)
            if opened then holes[#holes + 1] = h else partial = true end
        end
    end
    -- 登錄延後一起做（Basement.growLater）：一次拖曳挖很多格只登錄一次。重挖的格子在集合裡，growLater 照「還沒登錄」篩
    if #added > 0 then step("grow", Basement.growLater, added) end
    step("sync", function()
        if not isServer() then return Basement.recalcZ() end
        if #added == 0 then return end
        local flat = {}
        for _, t in ipairs(added) do flat[#flat + 1], flat[#flat + 2] = t[1], t[2] end
        sendNear("dug", { t = flat, v = rev }, added) -- v：客戶端丟掉比已收齊的快照舊的（晚到、那幾格可能已經填掉）
    end)
    return holes, partial
end

-- 一個 basements 封包最多帶幾個矩形：同一塊不拆開，塞不下就換下一段
local SEGMENT = 500

-- 一塊的房間 { { { x, y }, ... }, ... } → { { x, y, w, h, x, y, w, h, ... }, ... }（每間一組矩形）、矩形數
local function roomRects(rooms)
    local out, n = {}, 0
    for i, list in ipairs(rooms) do
        local flat = {}
        for _, r in ipairs(Basement.rects(list)) do
            for j = 1, 4 do flat[#flat + 1] = r[j] end
        end
        out[i], n = flat, n + #flat / 4
    end
    return out, n
end

-- 一塊的房間（同上）→ 每間的房間燈 L：0 沒記過、1 關、2 開（和房間清單平行；Basement.lits 每塊只掃一次）
local function litCodes(rooms)
    local out, cache = {}, {}
    for i, list in ipairs(rooms) do
        local t, L = list[1], nil
        local id, r = nil, nil
        if t then id, r = Basement.roomOf(t[1], t[2], Z) end
        if id then
            cache[id] = cache[id] or Basement.lits(id)
            L = cache[id][r]
        end
        out[i] = L == nil and 0 or (L and 2 or 1)
    end
    return out
end

-- 這位玩家所在大區與周圍一圈（3×3）的地下室，一塊一個房間清單 { { x, y, w, h, ... }, ... }（每間一組矩形），分段送（指令
-- basements：{ ax, ay, i＝第幾段, n＝共幾段, v＝修訂號（每段一樣）, b＝這一段的塊, l＝每塊的房間燈（litCodes，和 b 平行） }；
-- 沒有地下室也送一段空的 i＝1、n＝1、b＝{}、l＝{}）。位置只用連線玩家自己的座標。選用的第二個參數 filled＝true（回填之後推的）：每段多帶 f＝true，客戶端連還在等 block
-- 的格子一起照快照換（Basement.reset 的 force）
function BasementLedger.send(player, ...)
    local filled = ... == true or nil
    local ax, ay = areaOf(player:getX(), player:getY())
    local segs, lsegs, cur, lcur, count = {}, {}, {}, {}, 0
    for _, list in ipairs(Basement.area(ax, ay)) do
        local byRoom = Basement.byRoom(list)
        local rooms, n = roomRects(byRoom)
        if count > 0 and count + n > SEGMENT then
            segs[#segs + 1], lsegs[#lsegs + 1], cur, lcur, count = cur, lcur, {}, {}, 0
        end
        cur[#cur + 1], lcur[#lcur + 1], count = rooms, litCodes(byRoom), count + n
    end
    segs[#segs + 1], lsegs[#lsegs + 1] = cur, lcur
    local Server = MinidoracatBuilder.Server
    for i, b in ipairs(segs) do
        Server.send(player, "basements", { ax = ax, ay = ay, i = i, n = #segs, v = rev, b = b, l = lsegs[i], f = filled })
    end
end

-- Server.complete 回填（Basement.fillPre 驗過：格子都在集合、那一塊整塊載入、填了不切斷、格上只剩本 MOD 挖出來的和地板拆剩的泥土片）。
-- unstair(物件, cells)＝拆這一組入口樓梯（Server 的 fillStairs：照拆除先把正上方的洞補成泥土地、拆三片與平台，回退料表；同一組有
-- 別人的片、或有片不在 cells 裡時動手前就丟錯）。
-- 帳本刪掉之前不做別的：拆樓梯出錯往上丟（Server.complete 回 INTERNAL、不磨鏟子）。帳本刪了就算填好：之後每一步（拿掉泥土地、
-- 集合拿掉、補土牆、同步）出錯只記 log，漏掉的照帳本在下一次開服補上。同步：單機重算畫面高度；專用伺服器修訂號加 1、
-- 附近的玩家各推一份快照（帶 f，剛挖還在等 block 的格子也照它拿掉；之後到的舊 block 照修訂號丟掉）。回退料表（沒拆樓梯是 nil）
function BasementLedger.fill(player, cells, unstair)
    local cell, tiles, piece = getCell(), {}, nil
    for i, c in ipairs(cells) do
        tiles[i] = { c.x, c.y }
        piece = piece or MinidoracatBuilder.Entry.digStairOn(cell:getGridSquare(c.x, c.y, Z))
    end
    local refund = piece and unstair(piece, cells) or nil
    for _, t in ipairs(piece and tiles or {}) do -- 樓梯有一片沒拆掉（不是本工具的）：不填，免得埋在土裡
        if MinidoracatBuilder.Entry.digStairOn(cell:getGridSquare(t[1], t[2], Z)) then
            error("entrance stairs left at " .. t[1] .. "," .. t[2])
        end
    end
    for _, t in ipairs(tiles) do
        local k = Store.pos(t[1], t[2], Z)
        if k then S:del(k) end
    end
    for _, t in ipairs(tiles) do
        step("unfloor", function() -- 挖的時候鋪的泥土地、地板拆剩的泥土片（fillPre 驗過）
            local sq = cell:getGridSquare(t[1], t[2], Z)
            local objects = sq and sq:getObjects()
            for i = (objects and objects:size() or 0) - 1, 0, -1 do
                local o = objects:get(i)
                local spr = o:getSprite()
                -- false＝只拿這一片：別的 MOD 的多格地板拆剩的，整組移除認不得換過的圖，會什麼都不拿（IsoGridSquare.java:5897-5922）
                if spr and spr:getName() == Place.DIRT and o:isFloor() then sq:transmitRemoveItemFromSquare(o, false) end
            end
        end)
    end
    step("remove", Basement.remove, tiles)
    step("edges", Basement.fixAround, tiles)
    step("sync", function()
        if not isServer() then return Basement.recalcZ() end
        rev = rev + 1
        eachNear(tiles, function(p) BasementLedger.send(p, true) end)
    end)
    return refund
end

-- 一塊有新格子、分房或房間燈變了、伺服器那一批登錄之後（Basement.growLater／patrol／setLit）：修訂號加 1，整塊推給附近的玩家（指令 block：
-- { v＝修訂號, r = { 每間一組矩形 }, l = 每間的房間燈（litCodes） }）。單機的集合與登錄是同一份，不送
function BasementLedger.sendBlock(rooms)
    if not isServer() then return end
    local all = {}
    for _, list in ipairs(rooms) do
        for _, t in ipairs(list) do all[#all + 1] = t end
    end
    rev = rev + 1
    sendNear("block", { v = rev, r = (roomRects(rooms)), l = litCodes(rooms) }, all)
end

Events.EveryTenMinutes.Add(function() Basement.patrol() end)

-- 帳本現在的樣子（離線測試與管理面板）：筆數、每一片的筆數與估計 bytes
function BasementLedger.stats()
    return S:stats()
end

return BasementLedger
