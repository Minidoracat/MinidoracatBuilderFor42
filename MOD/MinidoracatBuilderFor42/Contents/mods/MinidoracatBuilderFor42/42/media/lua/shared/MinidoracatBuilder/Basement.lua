-- 地下室（本 MOD 挖的，z 固定 -1）：格子集合與連通塊、外邊土牆、向引擎登錄房間、挖掘的判斷。兩端共用：伺服器（單機在本機）
-- 從帳本（server/MinidoracatBuilder/BasementLedger.lua）載入，客戶端從同步來的範圍建。一塊連通的地下＝一棟建物；牆隔開的區域
-- 各算一個房間（伺服器與單機照牆算，Basement.split；客戶端收伺服器分好的，Basement.setRooms）。
-- 外邊土牆的 isOuterEdge、isDirtOnOuterEdge、clearDirt 和 Basement Building 的 aparosa_BD_DirtLayer 同名、同語意（Place 拆土牆
-- 的共用程式兩層都叫），Place 的 dirtLayer 照位置選用哪一層（Basement.near 的格邊歸本 MOD）；能不能蓋本 MOD 的層用 refuses。
-- 外邊只看集合（一格在、一格不在），不看另一格有沒有房間；外來房間由 Basement.pre 的 DIG_ROOM 擋在 1 格外。
-- 不 require Place 以外的東西：Check 在呼叫時才取（Check 載入時本檔可能還沒載入）。
require "MinidoracatBuilder/Place"

MinidoracatBuilder = MinidoracatBuilder or {}
local Basement = MinidoracatBuilder.Basement or {}
MinidoracatBuilder.Basement = Basement
local Place = MinidoracatBuilder.Place
local F, T = IsoFlagType, IsoObjectType
local LOG = "[MinidoracatBuilderFor42] basement "

Basement.ROOM = "mdcbuilderbasement" -- 房間名：認「是不是本 MOD 的房間」時用（登錄、能不能挖、客戶端補切房間燈）
Basement.MAX = 400                   -- 一塊最多幾格（＝Circuits.ROOM_MAX）
-- 外邊土牆的圖：判斷「是不是土牆」一律查這張表。原版的土牆圖沒有屬性，牆屬性來自本 MOD 的圖塊補丁檔
-- media/mdcbuilder_basement.patch.tiles（scripts/gen_basement_tiles.py 寫出，和 Basement Building 的那三格相同）
Basement.DIRT = { W = "underground_01_8", N = "underground_01_9", NW = "underground_01_10" }
-- 外凸轉角的牆角柱（圖塊補丁給它原版轉角柱 walls_exterior_house_02_99 的 WallSE；不擋路、不擋視線、不隔開房間）
Basement.POST = "underground_01_11"
Basement.AREA = 256                  -- 同步用的大區邊長
-- 地下室的 x、y 只收 0 ≤ 值 < LIMIT：格子鍵（Place.key）每軸 5 位數，再大就和別格撞鍵
Basement.LIMIT = 100000
local Z = -1
local BIG = 1e15
local DIRS = { { 0, -1 }, { -1, 0 }, { 1, 0 }, { 0, 1 } }
local EDGE = { N = { 0, -1 }, W = { -1, 0 } }
local OTHER = { N = "W", W = "N" }

-- cells[鍵]＝連通塊編號；blocks[編號]＝{ n＝格數, tiles＝{ [鍵]＝{ x, y } }, box＝{ x0, y0, x1, y1 } 包圍盒（含邊），
-- room＝{ [鍵]＝房號 }（同一個房號＝同一間；號碼不必連續）, rooms＝用過的最大房號, todo＝有還沒登錄的格子或要重建的棟
-- （客戶端 registerNear 只看它、不走格子）；客戶端另有 v＝套用過的伺服器修訂號（block、快照）, wait＝開始等 block 的時間,
-- fresh＝{ [鍵]＝true } 收到 dug 之後還沒等到 block 或快照的格子, stale＝在最近一份快照的範圍外（之後的 dug、block 收不到，
-- 手上的可能是舊的）}
-- bof[鍵]＝這一場這格登錄進的那一棟 { cx, cy＝metaID 的角, lx, ly＝它外框左上角所在的地圖格（256 格一格，引擎照這一格找
-- 同一棟）, tiles＝{ [鍵]＝{ x, y } } }，nil＝還沒登錄；redo[棟]＝下一次登錄要整棟重建。棟跟著格子走，不跟著塊：兩塊併起來
-- 兩邊的棟都留著。unhung[棟]＝{ [鍵]＝{ x, y } }，客戶端與單機：沒有 .lotheader 的地圖格重新讀進後有格子沒掛房間
-- （Basement.onChunk 記那塊 chunk 的中心），或一間的第一個開關（Basement.relight 記開關那格），等有本機玩家走近其中一點
-- 才整棟重登錄（Basement.rehang、registerNear），或它角上那一塊本來就要登錄時順便重建；不放進 redo：單機的巡查、延後批次
-- 在任何距離都會重建 redo。swTiles[鍵]＝專用伺服器上裝了牆上開關的格子（不放進引擎房間，Basement.setSwitchTile）。
-- roomLit[鍵]＝房間燈 L（那一間最後一次被切的房間開關值，Basement.setLit）：伺服器與單機只記在牆上開關那格（帳本 l 的鏡像，
-- 伺服器上 swTiles 包含這些格），多人客戶端是伺服器送來的那一間每格都有（setRooms）
-- Basement.saved＝伺服器與單機的帳本記的房號（BasementLedger 設：get(x, y)＝房號或 nil、put(x, y, 房號)＝記成了沒、
-- lit(x, y, L 或 nil)＝記成了沒，格子不在帳本回 false）；客戶端是 nil
local cells, blocks, bof, redo, unhung, swTiles, lastId = {}, {}, {}, {}, {}, {}, 0
local roomLit = {}
-- 多人客戶端：回填快照只讓棟變小（角在、分法沒變、沒有新格子）時那幾棟延後重建（Basement.reset）。r＝{ [棟]＝true }，
-- first／last＝這一窗第一份、最後一份回填快照的時間，hooked＝掛著 calmTick
local calm = { r = {}, first = 0, last = 0, hooked = false }
local anyCell = false -- 這一份加過格子沒有（Basement.any）：沒有地下室的存檔不讀格子、不排登錄

local function inRange(x, y)
    return x >= 0 and y >= 0 and x < Basement.LIMIT and y < Basement.LIMIT
end
Basement.inRange = inRange

local function key(x, y) return Place.key(x, y, Z) end
local function has(x, y, z) return z == Z and cells[key(x, y)] ~= nil end
Basement.has = has

function Basement.blockOf(x, y, z)
    local id = z == Z and cells[key(x, y)]
    if not id then return nil end
    return id, blocks[id].n
end

-- 這格的北、西兩條邊歸本 MOD 管：這格或它的北、西鄰格在集合裡
function Basement.near(sq)
    if not anyCell then return false end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    return z == Z and (has(x, y, z) or has(x, y - 1, z) or has(x - 1, y, z))
end

-- 兩塊併成一塊：小的那塊重標成大的。兩邊登錄過的棟都留著（bof 照格子記）；修訂號取大的、開始等的時間取早的
local function merge(a, b)
    if blocks[a].n < blocks[b].n then a, b = b, a end
    local A, B = blocks[a], blocks[b]
    for k, t in pairs(B.tiles) do
        A.tiles[k], cells[k], A.room[k] = t, a, B.room[k] + A.rooms
    end
    A.n, A.rooms, A.todo = A.n + B.n, A.rooms + B.rooms, A.todo or B.todo
    local p, q = A.box, B.box
    p[1], p[2], p[3], p[4] = math.min(p[1], q[1]), math.min(p[2], q[2]), math.max(p[3], q[3]), math.max(p[4], q[4])
    if B.v and not (A.v and A.v >= B.v) then A.v = B.v end
    if B.wait and not (A.wait and A.wait <= B.wait) then A.wait = B.wait end
    if B.fresh then
        A.fresh = A.fresh or {}
        for k in pairs(B.fresh) do A.fresh[k] = true end
    end
    blocks[b] = nil
    return a
end

-- tiles＝{ { x, y }, ... }（z 固定 -1）：加進集合、併連通塊；回真的新增的那幾格。範圍外的（inRange）不收。
-- 新格取第一個相鄰已挖格的房號，不改既有格子的房號：中間的牆拆了之後要不要併成一間，等伺服器照牆重算（split）。
-- 加了新格的塊不算範圍外（客戶端只加已同步範圍內的格子：dug、block、快照）
function Basement.add(tiles)
    local added = {}
    for _, t in ipairs(tiles) do
        local x, y = t[1], t[2]
        local k = inRange(x, y) and key(x, y)
        if k and not cells[k] then
            local id
            for _, d in ipairs(DIRS) do
                local o = cells[key(x + d[1], y + d[2])]
                if o and o ~= id then id = id and merge(id, o) or o end
            end
            if not id then
                lastId = lastId + 1
                id = lastId
                blocks[id] = { n = 0, tiles = {}, box = { x, y, x, y }, room = {}, rooms = 1 }
            end
            local b, xy, r = blocks[id], { x, y }, nil
            for _, d in ipairs(DIRS) do
                local o = key(x + d[1], y + d[2])
                r = r or (cells[o] == id and b.room[o])
            end
            cells[k], b.n, b.tiles[k], b.room[k], b.todo, b.stale = id, b.n + 1, xy, r or 1, true, nil
            if not anyCell then -- 沒有地下室的存檔不掛 LoadChunk
                anyCell = true
                Events.LoadChunk.Add(Basement.onChunk)
            end
            local box = b.box
            box[1], box[2], box[3], box[4] = math.min(box[1], x), math.min(box[2], y), math.max(box[3], x), math.max(box[4], y)
            added[#added + 1] = xy
        end
    end
    return added
end

-- 加過格子沒有（之後全拿掉也算加過）：Client.askEveryMinute 沒有就不排登錄
function Basement.any() return anyCell end
-- 集合現在有格子（客戶端只有已同步的範圍）：建造視窗在挖掘關著時列不列回填（Window 的 W.digShown）
function Basement.nonEmpty()
    for _ in pairs(blocks) do return true end
    return false
end

-- 大區 (ax, ay) 與周圍一圈（3×3 個大區）的範圍：x0 ≤ x < x1、y0 ≤ y < y1
local function range(ax, ay)
    local A = Basement.AREA
    return (ax - 1) * A, (ay - 1) * A, (ax + 2) * A, (ay + 2) * A
end

-- 拿掉的格子 (x, y) 摘房間。專用伺服器連掛都是 hang 自己掛，不摘的話舊格一直指著已清掉的舊房間（探針 P3、P5：按那格的開關
-- NPE）。客戶端與單機的引擎登錄（BuildingRoomsEditor.updateSquares，BuildingRoomsEditor.java:369-374,413-436）會照 metaGrid
-- 重設每個已載入的格子，但要等延後批次重建那一棟，這段時間那格還算室內（P3），所以當下摘。角那格被拿掉、或整棟填光的棟沒有
-- 重建，舊棟留在 metaGrid（殘棟，到這一場結束），之後任何一次登錄的 updateSquares 都會把那格掛回殘棟：讀碼找不到後果（進不去、
-- 放不了開關、不生殭屍；原地重挖時新棟優先），列已知限制（basement-rooms.md）。沒載入的不用摘：讀進時沒有本 MOD 的房間會掛到它
-- （onChunk 只掛 bof 的格子）；房號已經是 -1 的也不用（getRoom 照它回 null，IsoGridSquare.java:9220-9222）
local function unhang(x, y)
    local cell = getCell()
    local sq = cell and cell:getGridSquare(x, y, Z)
    if not sq or sq:getRoomID() == -1 then return end
    sq:setRoomID(-1)
    sq:setRoom(nil)
    sq:RecalcProperties()
end

-- 從集合拿掉 gone（鍵的陣列，都在集合裡）：有格子被拿掉的塊（hit）拆掉、剩下的格子重算連通塊（房號照舊分），別的塊不動（連同
-- 修訂號 v：客戶端已套用較新 block 的塊不被較舊的快照蓋回；全服的塊整份重建的話，伺服器每填一格的成本跟著全服格數長）；
-- 拿掉的格子摘房間、不再算開關格、從它登錄進的那一棟移除、不再算登錄過（之後又挖回來要重新登錄），那一棟下一次登錄整棟
-- 重建；角那一格被拿掉的棟換不回原本的角（重建會換 metaID），剩下的格子全部當成沒登錄過、照新格子另起新棟（探針 P3：單機、
-- 多人都換成新棟，原地重挖也不撞殘棟）。角還在、但這一棟被切成好幾塊的（回填走廊中段），不在角那一塊的格子同樣移出、當成沒
-- 登錄過：一棟只跨一塊（棟的格子本來連通，只有拿掉它自己的格子才切得開），之後的重建、掛回、併格子都只看角那一塊。回這樣
-- 清掉的格子
local function drop(gone)
    local was, dead, reborn, hit, cut = {}, {}, {}, {}, {}
    for _, k in ipairs(gone) do hit[cells[k]] = true end
    for id in pairs(hit) do
        local b = blocks[id]
        for k in pairs(b.tiles) do was[k] = id .. ":" .. b.room[k] end
    end
    for _, k in ipairs(gone) do
        local t = blocks[cells[k]].tiles[k]
        dead[k], swTiles[k], roomLit[k] = true, nil, nil
        unhang(t[1], t[2])
        local r = bof[k]
        if r then r.tiles[k], bof[k], redo[r], cut[r] = nil, nil, true, true end
    end
    -- 塊是連通塊（Basement.add 遇到相鄰的就併），被打到的塊剩下的格子不會和別的塊相鄰，重加時只會併成自己的新塊
    local rest = {}
    for id in pairs(hit) do
        for k, t in pairs(blocks[id].tiles) do
            cells[k] = nil
            if not dead[k] then rest[#rest + 1] = t end
        end
        blocks[id] = nil
    end
    Basement.add(rest)
    for r in pairs(redo) do
        if not cells[key(r.cx, r.cy)] then
            redo[r], unhung[r] = nil, nil
            for k, t in pairs(r.tiles) do
                if bof[k] == r then bof[k], reborn[#reborn + 1] = nil, t end
            end
        end
    end
    for r in pairs(cut) do
        local home = redo[r] and cells[key(r.cx, r.cy)]
        for k, t in pairs(home and r.tiles or {}) do
            if cells[k] ~= home then
                r.tiles[k], reborn[#reborn + 1] = nil, t
                if bof[k] == r then bof[k] = nil end
            end
        end
    end
    local newIds = {}
    for _, t in ipairs(rest) do newIds[cells[key(t[1], t[2])]] = true end
    for id in pairs(newIds) do
        local b, map, n = blocks[id], {}, 0
        for k in pairs(b.tiles) do
            local w = was[k]
            if not map[w] then n, map[w] = n + 1, n + 1 end
            b.room[k] = map[w]
        end
        b.rooms = n
    end
    return reborn, cut
end

-- 客戶端回填延後窗口到了沒有：最後一份之後 GROW_QUIET，或第一份之後 GROW_MAX（同伺服器的 flushGrow）
local function calmOver(now) return now - calm.last >= Basement.GROW_QUIET or now - calm.first >= Basement.GROW_MAX end
local function calmTick()
    if not calmOver(getTimestampMs()) then return end
    Events.OnTick.Remove(calmTick)
    calm.r, calm.hooked = {}, false
    local ok, done = pcall(Basement.registerNear, nil)
    if not (ok and done) then print(LOG .. "calm register failed: " .. tostring(done)) end
end

-- 客戶端收到 basements：大區 (ax, ay) 周圍 3×3 範圍內的格子整份換成 tiles（範圍外的不動、tiles 裡範圍外的不收）；還在等
-- block 的格子（fresh，比這份快照新的 dug）留著，範圍內的塊不再等（這一次登錄含它們）。包圍盒碰不到範圍的塊記成範圍外
-- （stale）：之後收不到它的 dug、block，走回去時手上的可能是舊的，等涵蓋它的快照到了才登錄（Basement.registerNear）。
-- 有格子被拿掉（回填、帳本沒了）時照 drop 拿掉。選用的第四個參數 force＝true（回填之後推的快照）：等 block 的格子不在快照裡
-- 也拿掉（剛挖就填掉的那幾格；挖在快照之後的，它的 block 修訂號比快照新，到了再加回來）。回填快照只讓棟變小（沒有另起的新棟、
-- 沒有新格子）時，少了格子的棟延後重建（同伺服器的延後批次：最後一份之後 GROW_QUIET、最晚第一份之後 GROW_MAX，calmTick；
-- 每填一格就整棟重登錄，一次約 130–180 ms）。這段時間引擎的舊棟還含填掉的格子（那格已摘房間；chunk 重讀時引擎可能照 metaGrid
-- 掛回、房間燈照舊矩形），只差明暗。有另起的新棟或新格子時排著的一起當下登錄；分法變了由 renumber 放掉。回真的新增的那幾格，
-- 與有格子被拿掉的塊記過的最大修訂號（drop 重建後丟掉；比快照新＝已套用過較新的 block，呼叫端再要一份）
function Basement.reset(tiles, ax, ay, ...)
    local force = ...
    local x0, y0, x1, y1 = range(ax, ay)
    local keep, inside = {}, {}
    for _, t in ipairs(tiles) do
        if t[1] >= x0 and t[1] < x1 and t[2] >= y0 and t[2] < y1 then
            keep[key(t[1], t[2])] = true
            inside[#inside + 1] = t
        end
    end
    local gone, lost = {}, nil
    for k, id in pairs(cells) do
        local b = blocks[id]
        local t = b.tiles[k]
        if not (keep[k] or (b.fresh and b.fresh[k] and force ~= true) or t[1] < x0 or t[1] >= x1 or t[2] < y0 or t[2] >= y1) then
            gone[#gone + 1] = k
            if b.v then lost = math.max(lost or 0, b.v) end
        end
    end
    local reborn, cut = {}, {}
    if #gone > 0 then reborn, cut = drop(gone) end
    for _, b in pairs(blocks) do
        local box = b.box
        if box[1] < x1 and box[3] >= x0 and box[2] < y1 and box[4] >= y0 then
            b.fresh, b.wait, b.stale = nil, nil, nil
        else
            b.stale = true
        end
    end
    local added = Basement.add(inside)
    if #reborn > 0 or #added > 0 then
        calm.r = {}
    elseif force == true and #gone > 0 then
        local now = getTimestampMs()
        for r in pairs(cut) do calm.r[r] = true end
        calm.last = now
        if not calm.hooked then
            calm.hooked, calm.first = true, now
            Events.OnTick.Add(calmTick)
        end
    end
    return added, lost
end

-- 大區 (ax, ay) 周圍 3×3 範圍內的格子，照連通塊分：{ { { x, y }, ... }, ... }。包圍盒碰不到範圍的塊不逐格看
function Basement.area(ax, ay)
    local x0, y0, x1, y1 = range(ax, ay)
    local out = {}
    for _, b in pairs(blocks) do
        local box = b.box
        if box[1] < x1 and box[3] >= x0 and box[2] < y1 and box[4] >= y0 then
            local list = {}
            for _, t in pairs(b.tiles) do
                if t[1] >= x0 and t[1] < x1 and t[2] >= y0 and t[2] < y1 then list[#list + 1] = t end
            end
            if #list > 0 then out[#out + 1] = list end
        end
    end
    return out
end

-- 啟用的 MOD 清單裡有 Basement Building（同 Rules.unlistModSprites 的讀法）。清單換了引擎會重載 Lua，第一次查完就記在
-- Basement.bdOn（每次檢查都掃一遍 MOD 清單太浪費；測試改清單時清成 nil）
function Basement.bd()
    if Basement.bdOn == nil then
        local on, mods = false, getActivatedMods()
        for i = 0, mods:size() - 1 do
            if mods:get(i) == "aparosa_BasementDig" then on = true end
        end
        Basement.bdOn = on
    end
    return Basement.bdOn
end

-- 圖塊補丁檔生效了：三張土牆圖都帶它那條邊的牆旗標。沒生效（mod.info 的檔號和別的 MOD 重複時引擎跳過後載入的那個，
-- ZomboidFileSystem.java:1000-1002）土牆擋不住人，Entry.kindOn 把挖掘當成種類關掉；已經挖好的照常登錄成室內。
-- 圖塊定義還沒載入（主選單）回 false、不記結果。nil＝還沒查
local WALL_FLAG = { W = F.WallW, N = F.WallN, NW = F.WallNW }
function Basement.checkPatch()
    local named = IsoSpriteManager.instance:getNamedMap()
    if not named:containsKey(Basement.DIRT.W) then return false end
    local ok = true
    for k, name in pairs(Basement.DIRT) do
        local spr = named:containsKey(name) and named:get(name)
        if not (spr and spr:getProperties():has(WALL_FLAG[k])) then ok = false end
    end
    if not ok and Basement.patchOk ~= false then
        print(LOG .. "digging is off: the dirt wall tiles have no wall properties because the tile patch "
            .. "mdcbuilder_basement.patch (tiledef 5886) did not load; another mod may use tiledef file number 5886")
    end
    Basement.patchOk = ok
    return ok
end

function Basement.patched()
    if Basement.patchOk == nil then return Basement.checkPatch() end
    return Basement.patchOk
end
Events.OnLoadedTileDefinitions.Add(function() MinidoracatBuilder.Basement.checkPatch() end)

-- 格子 → 不重疊的矩形 { { x, y, w, h }, ... }：每列切成連續段，由北往南把上一列同一段（同樣的 x0、x1）接下去，矩形數不超過
-- 段數，整塊是矩形時只有 1 個。矩形要少：引擎查一格屬於哪個房間是逐一掃矩形（IsoMetaChunk.java:282-299），每個矩形還建一盞
-- 房間燈（IsoRoom.java:532-534）。給了角 (cx, cy)：角那一列跨過 cx 的段在 cx 左邊切開，左上角是角的矩形排第一——引擎依序走
-- 矩形，左上角「x 不大於、y 小於」目前的角才換（BuildingDef.java:319-348），一棟裡沒有「x ≤ cx 而且 y < cy」的格子（那些另起
-- 一棟），角不變 metaID 就不變。沒給角時第一個矩形的左上角是最北那一列最西的格子，後面的矩形沒有更北的。
-- 不排序（Kahlua 的 table.sort 會溢位）：每列照 x 的範圍掃。shortcut: 格子散得很開時多走空格；一塊最多 Basement.MAX 格、跨度在幾百格內
function Basement.rects(tiles, ...)
    local cx, cy = ...
    local set, rows, y0, y1 = {}, {}, BIG, -BIG
    for _, t in ipairs(tiles) do
        local x, y = t[1], t[2]
        set[key(x, y)] = true
        local r = rows[y]
        if r then
            if x < r[1] then r[1] = x end
            if x > r[2] then r[2] = x end
        else
            rows[y] = { x, x }
        end
        if y < y0 then y0 = y end
        if y > y1 then y1 = y end
    end
    local open, out = {}, {} -- open["x0,x1"]＝底在上一列、還能往下接的矩形
    for y = y0, y1 do
        local r, now = rows[y], {}
        local x, xe = r and r[1] or 1, r and r[2] or 0
        while x <= xe do
            if set[key(x, y)] then
                local x1 = x
                while set[key(x1 + 1, y)] and not (y == cy and x1 + 1 == cx) do x1 = x1 + 1 end
                local k = x .. "," .. x1
                local rect = open[k]
                if rect then
                    rect[4] = rect[4] + 1
                else
                    rect = { x, y, x1 - x + 1, 1 }
                    out[#out + 1] = rect
                end
                now[k], x = rect, x1 + 1
            else
                x = x + 1
            end
        end
        open = now
    end
    for i = 2, cx and #out or 0 do
        if out[i][1] == cx and out[i][2] == cy then
            out[1], out[i] = out[i], out[1]
            break
        end
    end
    return out
end

-- ---------------------------------------------------------------- 外邊土牆層
local function dirtKind(name)
    for k, v in pairs(Basement.DIRT) do
        if v == name then return k end
    end
    return nil
end

local function covers(kind, k) return kind == k or kind == "NW" end

-- 剛回填、已經拿掉的格子（只在 Basement.fixAround 那一次有）：貼著它們的土牆、牆角柱照樣認成本 MOD 的
local ghost = {}
local function owned(x, y) return has(x, y, Z) or ghost[key(x, y)] == true end

-- 這格的這條邊貼著集合（邊的兩側有一格在）
local function mine(x, y, k)
    local d = EDGE[k]
    return owned(x, y) or owned(x + d[1], y + d[2])
end

-- 本 MOD 放的土牆：圖在 Basement.DIRT、不是 IsoThumpable（同一張圖的 IsoThumpable 是玩家蓋的牆），而且佔的邊有一條貼著集合。
-- Basement Building 的土牆是同一組圖：邊不貼著本 MOD 格子的是它的，照實牆算（fix 不會拆掉它）。回 "N"／"W"／"NW" 或 nil
local function dirtOf(o)
    local spr = o:getSprite()
    local k = spr and dirtKind(spr:getName())
    local sq = k and not instanceof(o, "IsoThumpable") and o:getSquare()
    if not sq or sq:getZ() ~= Z then return nil end
    local x, y = sq:getX(), sq:getY()
    if (covers(k, "N") and mine(x, y, "N")) or (covers(k, "W") and mine(x, y, "W")) then return k end
    return nil
end

-- 格點 (x, y)（格子 (x, y) 的西北角）是外凸轉角：西北那格沒挖、其他三格挖了。兩面土牆都在格點收尾，中間的縫由
-- 格子 (x, y) 的牆角柱補上（引擎把 WallSE 畫在所在那格的西北角，IsoGridSquare.java:1729-1731）。其他轉角都有一面牆蓋過格點
function Basement.isCorner(x, y)
    return has(x, y, Z) and has(x - 1, y, Z) and has(x, y - 1, Z) and not has(x - 1, y - 1, Z)
end

-- 本 MOD 放的牆角柱：圖是 Basement.POST、不是 IsoThumpable，所在格點周圍四格有一格在集合裡
function Basement.isPost(o)
    local spr = o:getSprite()
    local sq = spr and spr:getName() == Basement.POST and not instanceof(o, "IsoThumpable") and o:getSquare()
    if not sq or sq:getZ() ~= Z then return false end
    local x, y = sq:getX(), sq:getY()
    return owned(x, y) or owned(x - 1, y) or owned(x, y - 1) or owned(x - 1, y - 1)
end

function Basement.isOuterEdge(x, y, z, k)
    local d = EDGE[k]
    if z ~= Z or not d then return false end
    return has(x, y, z) ~= has(x + d[1], y + d[2], z)
end
local isOuter = Basement.isOuterEdge

local function sqOuter(sq, k) return isOuter(sq:getX(), sq:getY(), sq:getZ(), k) end

function Basement.isDirtOnOuterEdge(obj)
    local kind = dirtOf(obj)
    local sq = kind and obj:getSquare()
    if not sq then return false end
    return (covers(kind, "N") and sqOuter(sq, "N")) or (covers(kind, "W") and sqOuter(sq, "W"))
end

-- 外邊上不准蓋的（回 true）：引擎只護著帶 WallN／WallW／WallNW 的物件不被拆（z < 0、自己那格或鄰格沒有地板時，
-- IsoCell.java:4599-4617），所以外邊上只准蓋引擎會護著、角色又穿不過的東西。圖佔的邊（n、w＝Entry.edges 的原始格邊）是外邊時：
-- 那條邊沒有實牆旗標（門框、窗框、柵欄、透明牆、門）、有實牆旗標但同一條邊也穿得過（窗、門框、柵欄）、或和土牆同一張圖，都擋
local SOLID = { N = F.WallN, W = F.WallW }
local PASS = { N = { F.WindowN, F.DoorWallN, F.HoppableN, F.TallHoppableN },
    W = { F.WindowW, F.DoorWallW, F.HoppableW, F.TallHoppableW } }
local function refusesEdge(sq, p, dirt, k)
    if not sqOuter(sq, k) then return false end
    if dirt or not (p:has(SOLID[k]) or p:has(F.WallNW)) then return true end
    for _, f in ipairs(PASS[k]) do
        if p:has(f) then return true end
    end
    return false
end
function Basement.refuses(sq, spr, n, w)
    local p, dirt = spr:getProperties(), dirtKind(spr:getName()) ~= nil
    return (n == true and refusesEdge(sq, p, dirt, "N")) or (w == true and refusesEdge(sq, p, dirt, "W"))
end

-- 附加圖貼在牆的哪一面（Rules.onWall 同一組旗標）；認不出的回 nil，當成兩面都有
local function faceOf(spr)
    local p = spr:getProperties()
    if p:has(F.attachedW) then return "W" end
    if p:has(F.attachedN) then return "N" end
    return nil
end

-- 土牆 o 要換成 want 那一片（例：西北角那張只剩一面是外邊）：還留著的那一面上的附加圖（本工具的牆面疊圖）記進 hung，
-- 換好後掛到新片。o 移除時覆蓋帳本整件清掉（Overlays.drop），所以先記下那幾筆
local function carry(o, want, hung)
    local list = o:getAttachedAnimSprite()
    if not list or list:size() == 0 then return end
    local Overlays, sq = MinidoracatBuilder.Overlays, o:getSquare()
    if Overlays and not hung.ledger then hung.ledger = { N = Overlays.at(sq, "N"), W = Overlays.at(sq, "W") } end
    local own = o:hasModData() and o:getModData().builderOverlays
    for i = 0, list:size() - 1 do
        local spr = list:get(i):getParentSprite()
        local f = spr and faceOf(spr)
        if spr and (not f or covers(want, f)) then
            hung[#hung + 1] = spr
            if type(own) == "table" and own[spr:getName()] then
                hung.marks = hung.marks or {}
                hung.marks[spr:getName()] = true
            end
        end
    end
end

local function putDirt(sq, kind, hung)
    local obj = IsoObject.new(getCell(), sq, Basement.DIRT[kind])
    sq:AddTileObject(obj)
    obj:transmitCompleteItemToClients()
    if #hung == 0 then return end
    for _, spr in ipairs(hung) do obj:addAttachedAnimSprite(spr) end
    if hung.marks then obj:getModData().builderOverlays = hung.marks end
    obj:transmitUpdatedSpriteToClients()
    obj:transmitModData()
    for e, here in pairs(hung.ledger or {}) do
        for name, items in pairs(here) do
            if covers(kind, e) and hung.marks and hung.marks[name] then MinidoracatBuilder.Overlays.put(sq, name, items, e) end
        end
    end
end

-- 這格北、西兩條邊照外邊補或拆土牆，西北角照外凸轉角補或拆牆角柱。held＝當成已經有實牆的那條邊（clearDirt：玩家的牆剛蓋上）。
-- 實牆＝土牆以外帶 WallN／WallW／WallNW 的物件（引擎護著不讓人穿過的那幾種）。兩條邊都要土牆時放西北角那一張。
-- 牆角柱只放在兩條邊上都沒有東西的格子：牆、門框、窗都會蓋住格點，而且引擎分房時帶 WallSE 的格子不算西邊隔開
-- （IsoRegions.java:336），柱留著會讓玩家在這格西邊蓋的牆不隔開房間
local function fix(sq, held)
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local objects, dirt, posts, wallN, wallW, edged = sq:getObjects(), {}, {}, held == "N", held == "W", false
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local kind = dirtOf(o)
        if kind then
            dirt[#dirt + 1] = { o, kind }
        elseif Basement.isPost(o) then
            posts[#posts + 1] = o
        else
            local p = o:getProperties()
            if p and p:has(F.WallNW) then wallN, wallW = true, true end
            if p and p:has(F.WallN) then wallN = true end
            if p and p:has(F.WallW) then wallW = true end
            edged = edged or (p and (p:has(F.cutN) or p:has(F.cutW) or p:has(F.WallSE))) or false
        end
    end
    local needN = not wallN and isOuter(x, y, z, "N")
    local needW = not wallW and isOuter(x, y, z, "W")
    local want = (needN and needW and "NW") or (needN and "N") or (needW and "W") or nil
    local kept, changed, hung = false, false, {}
    for _, d in ipairs(dirt) do
        if d[2] == want and not kept then
            kept = true
        else
            if want then carry(d[1], want, hung) end
            sq:transmitRemoveItemFromSquare(d[1])
            changed = true
        end
    end
    if want and not kept then
        putDirt(sq, want, hung)
        changed = true
    end
    local post = not (wallN or wallW or edged) and Basement.isCorner(x, y)
    for i, o in ipairs(posts) do
        if not (post and i == 1) then
            sq:transmitRemoveItemFromSquare(o)
            changed = true
        end
    end
    if post and #posts == 0 then
        local obj = IsoObject.new(getCell(), sq, Basement.POST)
        sq:AddTileObject(obj)
        obj:transmitCompleteItemToClients()
        changed = true
    end
    if changed then sq:RecalcAllWithNeighbours(true) end
end

-- 拆這條邊的土牆（玩家的牆蓋上去之後，Place.clearDirt 呼叫）；西北角那張拆掉後，另一條邊還是外邊又沒有實牆就補單邊的
function Basement.clearDirt(sq, k)
    fix(sq, k)
end

-- 只在伺服器與單機：這格北、西兩條邊，是外邊又沒有實牆 → 補土牆；不是外邊 → 拆掉土牆。可重複呼叫。
-- 要補時格子不存在就補建（外邊在已挖那格的東、南鄰格時，那格的格子常常還沒有）
function Basement.fixEdges(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    if not sq then
        if not (isOuter(x, y, z, "N") or isOuter(x, y, z, "W")) then return end
        sq = Place.square(x, y, z)
        if not sq then return end
    end
    fix(sq, nil)
end

-- 只在伺服器與單機（BasementLedger.fill）：回填拿掉 tiles 之後，這幾格與東、南、東南鄰格的土牆、牆角柱照新的外邊重補。
-- 拿掉的格子已經不在集合裡，只貼著它們的土牆、柱照集合認不出是本 MOD 的（會被當成實牆留著）：這一次把它們也算進去認
function Basement.fixAround(tiles)
    for _, t in ipairs(tiles) do ghost[key(t[1], t[2])] = true end
    local ok, err = pcall(function()
        for _, t in ipairs(tiles) do
            for dx = 0, 1 do
                for dy = 0, 1 do Basement.fixEdges(t[1] + dx, t[2] + dy, Z) end
            end
        end
    end)
    ghost = {}
    if not ok then error(err) end
end

-- 排到下一個 tick 跑 fixEdges（移除事件裡還在拆的物件這時已經不在）；沒有待辦時不掛 OnTick。
-- fix 拆土牆、柱時經 Place.onAboutToBeRemoved 又 touch：hooked 還是 true、不重掛，留到下一個 tick 跑完才摘
-- （引擎走訪 OnTick 時，處理器在自己裡面先摘再掛，排在它後面的那一個這個 tick 會被跳過，Event.java:45-47）
local pending, hooked = {}, false
local function flush()
    local list = pending
    pending = {}
    for _, p in pairs(list) do Basement.fixEdges(p[1], p[2], p[3]) end
    for _ in pairs(pending) do return end -- Kahlua 沒有全域 next
    Events.OnTick.Remove(flush)
    hooked = false
end
function Basement.touch(x, y, z)
    if isClient() then return end
    pending[Place.key(x, y, z)] = { x, y, z }
    if not hooked then
        hooked = true
        Events.OnTick.Add(flush)
    end
end

-- ---------------------------------------------------------------- 向引擎登錄
-- 這間不補殭屍。引擎只在 spawnCount == -1 時算要補幾隻（VirtualZombieManager.java:666-673），房間是 emptyoutside 時算成 0
-- （:765-772）；新建的房間 doneSpawn 就是 true（BRERoom.java:11-15），chunk 載入時照 spawnCount 補（IsoChunk.java:4181-4193）。
-- spawnCount 是沒有 setter 的 instance 欄位（RoomDef.java:27），Lua 碰不到（LuaJavaClassExposer.java:299-311 只開放 static
-- 欄位），所以暫時改名成 emptyoutside、讓引擎算一次記成 0、再改回來。IsoRoom 的名字在建立當下從 RoomDef 抄一份
-- （IsoMetaGrid.java:383-386，之後 getName 回抄的那份）：格子還沒載入時這裡是第一次取房間，改名後才取會一直叫 emptyoutside
-- （室外、Client 不認），所以先取再改名。回成不成功
local function keepEmpty(vzm, def)
    local ok = pcall(function()
        local room = def:getIsoRoom()
        def:setName("emptyoutside")
        vzm:addIndoorZombiesToChunk(nil, room)
    end)
    def:setName(Basement.ROOM)
    return ok
end

-- 專用伺服器沒有本機玩家：applyChanges 補格子房間的那段只走本機玩家的 chunkMap（BuildingRoomsEditor.java:369-411,413-436），
-- 伺服器的 chunk 不放進 chunkMap（CellLoader.java:423、IsoCell.java:4005、IsoChunkMap.java:407-410，走 ServerMap），
-- 已載入的格子照那段自己掛。setRoomID：不設 getRoom 回 null；接著 setRoom：Lua 的數字是 double，房間 ID 超過 2^53 時低位會丟，
-- setRoomID 可能拿到別的房間（IsoGridSquare.java:9414-9420），用房間物件蓋掉；RecalcProperties：setRoomID 拿掉了室外旗標。
-- 房間燈、重畫不做（伺服器不算光照、不畫，BuildingRoomsEditor.java:385-397）；尋路不看房間，新挖的格子能不能走由鋪地板、
-- 放牆時引擎自己通知。之後 chunk 重新讀進時，沒有 .lotheader 的地圖格引擎不掛房間，由 Basement.onChunk 照同樣的三步掛回。
-- 這一棟的開關格（sw＝{ { x, y }, ... }）已載入又掛著房間就摘掉（矩形裡留著的開關格：角、換地圖格，上面照樣掛，在這裡摘；
-- 有 .lotheader 的地圖格 chunk 重新讀進時照 metaGrid 掛回的也在下一次登錄摘，沒有的 onChunk 不掛開關格）：setRoomID(-1)
-- 之後 getRoom 回 null（IsoGridSquare.java:9220-9222），開關切換時不送房間燈（IsoLightSwitch.java:519-535）；舊建物被換掉後
-- 沒重掛的格子還指著 def 已清成 null 的舊房間（BREBuilding.java:230-242、IsoRoom.java:672-674），切開關會丟 NPE
-- （IsoLightSwitch.java:520），所以不能省
local function hang(cell, def, rects, sw)
    local room, id = def:getIsoRoom(), def:getID()
    if not room then return end
    for _, r in ipairs(rects) do
        for x = r[1], r[1] + r[3] - 1 do
            for y = r[2], r[2] + r[4] - 1 do
                local sq = cell:getGridSquare(x, y, Z)
                if sq then
                    sq:setRoomID(id)
                    sq:setRoom(room)
                    sq:RecalcProperties()
                end
            end
        end
    end
    for _, t in ipairs(sw) do
        local sq = cell:getGridSquare(t[1], t[2], Z)
        if sq and sq:getRoom() then sq:setRoomID(-1) end
    end
end

-- 一批建物一次 applyChanges（成本是整張地圖的檢查與重算，BuildingRoomsEditor.java:216-267,269-325，和這批幾棟關係很小）。
-- plans＝{ rooms, ... }，每棟一組房間、每間一組矩形（rooms[1][1] 是 metaID 的角；一棟叫多次 createRoom，BREBuilding.java:50-58）；
-- sws[i]＝第 i 棟的開關格（伺服器 hang 摘掉）。
-- 回 ok：ok[i]＝第 i 棟登錄好了（套用後角那一格是新的本 MOD 名稱房間、每一間的第一格都查得到本 MOD 名稱的房間；引擎沒建出來、
-- 角上是別的房間、原地重登錄時舊的那間還在都不算。查的是 metaGrid，矩形裡的格子都查得到，不看格子有沒有掛房間）。
-- 客戶端與單機有一棟登錄好了就呼叫 Basement.onApplied(rooms, at)（rooms＝這次登錄好的每一間裡第一個已載入、掛著它的格子的
-- IsoRoom，整間都沒載入的不傳；at[i]＝rooms[i] 那一格 { x, y }；新登錄的房間燈是暗的，BRERoom.java:9-15，由它照開關補）。不對 RoomDef 取 getIsoRoom：
-- 那會替沒載入的房間建 IsoRoom，擴建時舊的被 clear 卻留在 IsoCell.roomList（IsoRoom.java:672-693）
-- 第二個回傳值：applyChanges 丟了例外時是連續丟了幾次（沒丟是 nil），這一批全部不算登錄好、呼叫端排重試（register、registerNear）。
-- 引擎競態：chunk 讀進的執行緒（客戶端與單機 World Streamer，WorldStreamer.java:420-431,322-341 → IsoChunk.java:3591 setRoomID →
-- IsoGridSquare.java:9418 → IsoMetaGrid.getRoomByID :399 isoRooms.put；伺服器 LoadChunk，ServerChunkLoader.java:37,228）不上鎖改
-- IsoMetaCell.isoRooms（一般 HashMap，IsoMetaCell.java:40），套用最後重算房間 ID 時把它抄成陣列再逐一讀 def
-- （BuildingRoomsEditor.java:256,360-365），同時擴表會抄到尾端的 null → NPE（f1128final-jpls 傳送進地下室當下）。那時建物已經
-- 加進 metaGrid（:252-254），之後的更新格子房間、光照（:257-265）沒跑；下一次成功的登錄同一個角照 metaID 換掉它、全部補上
Basement.APPLY_RETRY = 3 -- 伺服器與單機連續丟這麼多次就不再自己排重試（之後的挖掘、開服照常登錄）
local applyFails = 0
local function apply(plans, sws)
    local ok, applied, at = {}, {}, {}
    if not (BuildingRoomsEditor and BuildingRoomsEditor.getInstance) then
        print(LOG .. "BuildingRoomsEditor is missing; the game update may have changed it")
        return ok
    end
    BuildingRoomsEditor.Reset()
    local editor = BuildingRoomsEditor.getInstance()
    editor:setCurrentBuilding(nil)
    -- 只用 createBuilding／createRoom／addRectangle：init() 會把 32×32 內的建物都拿出來編輯，非 userDefined 的記成移除
    -- （BuildingRoomsEditor.java:81-93,220-229）。不呼叫 canAddRoomRectangle：它對相鄰的別棟回 false（:107-161），另起的棟
    -- 一定貼著別棟；改看 isValid
    local done = {}
    for i, rooms in ipairs(plans) do
        local building = editor:createBuilding()
        for _, rects in ipairs(rooms) do
            local room = building:createRoom(Z)
            room:setName(Basement.ROOM)
            for _, r in ipairs(rects) do room:addRectangle(r[1], r[2], r[3], r[4]) end
        end
        if building:isValid() then
            done[#done + 1] = i
        else
            editor:removeBuilding(building)
            print(LOG .. "invalid building skipped at " .. rooms[1][1][1] .. "," .. rooms[1][1][2])
        end
    end
    if #done == 0 then return ok end
    -- 先處理見到的房間的佇列：它逐一讀 room.def（IsoCell.java:4167-4171），替換建物時舊房間的 def 被設成 null
    -- （BREBuilding.java:232-245 → IsoRoom.java:672-674），還留在佇列裡就丟 NPE
    local cell = getCell()
    local spotted, err = pcall(function() cell:ProcessSpottedRooms() end)
    if not spotted then print(LOG .. "ProcessSpottedRooms failed: " .. tostring(err)) end
    -- 套用前角上的房間：套用後還是同一個＝引擎沒換（RoomDef、BuildingDef 都沒有覆寫 equals，Kahlua 的 == 比的是同一個物件）
    local grid, server, old = getWorld():getMetaGrid(), isServer(), {}
    for _, i in ipairs(done) do
        local c = plans[i][1][1]
        old[i] = grid:getRoomAt(c[1], c[2], Z) or false
    end
    local fine, why = pcall(function() editor:applyChanges(false) end)
    if not fine then
        applyFails = applyFails + 1
        print(LOG .. "applyChanges failed (" .. applyFails .. " in a row), will retry: " .. tostring(why))
        return ok, applyFails
    end
    applyFails = 0
    local vzm = not isClient() and VirtualZombieManager and VirtualZombieManager.instance or nil
    for _, i in ipairs(done) do
        local c = plans[i][1][1]
        local def = grid:getRoomAt(c[1], c[2], Z)
        local b = def and def ~= old[i] and def:getName() == Basement.ROOM and def:getBuilding()
        local defs = {}
        for j, rects in ipairs(plans[i]) do -- 每一間的第一格都在這棟新建物裡（別棟留下的舊房間不算）
            local d = b and grid:getRoomAt(rects[1][1], rects[1][2], Z)
            if not (d and d:getBuilding() == b) then b = nil end
            defs[j] = d
        end
        if b then
            ok[i] = true
            b:setUserDefined(false) -- 漏了多人客戶端會退回主選單（實機紀錄）
            b:setAllExplored(true)
            for j, rects in ipairs(plans[i]) do
                local d = defs[j]
                if vzm and not keepEmpty(vzm, d) then print(LOG .. "keepEmpty failed at " .. rects[1][1] .. "," .. rects[1][2]) end
                if server then
                    hang(cell, d, rects, sws[i])
                else -- 逐矩形掃到第一個已載入、掛著這一間的格子（不只看第一格：跨塊時可能只載入另一端）
                    local room, rx, ry
                    for _, r in ipairs(rects) do
                        for x = r[1], r[1] + r[3] - 1 do
                            for y = r[2], r[2] + r[4] - 1 do
                                local sq = cell:getGridSquare(x, y, Z)
                                local got = sq and sq:getRoom()
                                if got and got:getRoomDef() == d then
                                    room, rx, ry = got, x, y
                                    break
                                end
                            end
                            if room then break end
                        end
                        if room then break end
                    end
                    if room then
                        applied[#applied + 1] = room
                        at[#applied] = { rx, ry }
                    end
                end
            end
        else
            print(LOG .. "no RoomDef after register at " .. c[1] .. "," .. c[2])
        end
    end
    if not server and Basement.onApplied and #applied > 0 then
        local fine, e = pcall(Basement.onApplied, applied, at)
        if not fine then print(LOG .. "onApplied failed: " .. tostring(e)) end
    end
    return ok
end

-- 引擎找「同一棟」只在新建物外框左上角所在的地圖格裡照 metaID 找（BREBuilding.getLotHeader：BuildingDef.x／256、y／256，
-- BuildingRoomsEditor.java:233-248）：併進一棟的格子讓外框左上角換到西邊或北邊那一格時，舊的那棟找不到、留在引擎裡和新的疊在一起
local LOT = 256
local function lotOf(v) return math.floor(v / LOT) end

-- 這一端的玩家：伺服器是連線玩家，單機與客戶端是本機（分割畫面）玩家
local function players()
    local ps = {}
    if isServer() then
        local list = getOnlinePlayers()
        for i = 0, list:size() - 1 do ps[#ps + 1] = list:get(i) end
    else
        for n = 0, getNumActivePlayers() - 1 do
            local p = getSpecificPlayer(n)
            if p then ps[#ps + 1] = p end
        end
    end
    return ps
end

-- 包圍盒離 ps 任一位 N 格內的塊：{ [編號]＝true }。玩家座標先取進陣列：內圈是（塊 × 玩家），不在那裡叫 Java
local function nearIds(ps, N)
    local xs, ys, n = {}, {}, 0
    for _, p in ipairs(ps) do
        n = n + 1
        xs[n], ys[n] = p:getX(), p:getY()
    end
    local near = {}
    for id, b in pairs(blocks) do
        local box = b.box
        local x1, y1, x2, y2 = box[1] - N, box[2] - N, box[3] + N, box[4] + N
        for i = 1, n do
            local x, y = xs[i], ys[i]
            if x >= x1 and x <= x2 and y >= y1 and y <= y2 then
                near[id] = true
                break
            end
        end
    end
    return near
end

-- 格子照房號分組：{ { { x, y }, ... }, ... }（每間一組，房間順序不定；不同塊的同一個房號是不同間）
function Basement.byRoom(tiles)
    local at, out = {}, {}
    for _, t in ipairs(tiles) do
        local k = key(t[1], t[2])
        local id = cells[k]
        local r = id .. ":" .. blocks[id].room[k]
        local list = at[r]
        if not list then
            list = {}
            at[r], out[#out + 1] = list, list
        end
        list[#list + 1] = t
    end
    return out
end

-- 客戶端與單機的一棟（ts＝它的格子，含角 (cx, cy)）：照房號分組、各自切矩形，含角的那間排第一（引擎依序走每間的矩形取角，
-- BuildingDef.java:319-348）。回 { rects, ... }；沒有一間含角（角不在 ts 裡）回 nil，呼叫端整棟重建（register）
local function roomsOf(ts, cx, cy)
    local out = { false }
    for _, list in ipairs(Basement.byRoom(ts)) do
        local rects = Basement.rects(list, cx, cy)
        if rects[1][1] == cx and rects[1][2] == cy then out[1] = rects else out[#out + 1] = rects end
    end
    return out[1] and out or nil
end

-- 格上有牆上開關（IsoLightSwitch、圖過 Rules.switchProps）
local function wallSwitchOn(sq)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local spr = instanceof(o, "IsoLightSwitch") and o:getSprite()
        if spr and MinidoracatBuilder.Rules.switchProps(spr:getProperties()) then return true end
    end
    return false
end

-- 專用伺服器的一棟 r（ts＝它的格子）：一間，矩形＝格子扣掉開關格。兩個例外照舊留在矩形裡：角那格是開關格（換角引擎就找不到
-- 舊的那一棟）、扣掉開關格會讓外框左上角換到別的地圖格（同理）。已載入、格上已經沒有牆上開關的開關格不再算。
-- 回 { rects }、這一棟的開關格（hang 摘房間）。shortcut: 換地圖格時開關格全部留著，只在外框剛好在地圖格邊上時發生
local function serverRoom(ts, r, cell)
    local keep, sw, x0, y0 = {}, {}, BIG, BIG
    for _, t in ipairs(ts) do
        local k = key(t[1], t[2])
        if swTiles[k] then
            local sq = cell:getGridSquare(t[1], t[2], Z)
            if sq and not wallSwitchOn(sq) then
                swTiles[k] = nil
                Basement.clearLit(t[1], t[2])
            end
        end
        if swTiles[k] then
            sw[#sw + 1] = t
        else
            keep[#keep + 1] = t
            x0, y0 = math.min(x0, t[1]), math.min(y0, t[2])
        end
    end
    local moved = lotOf(x0) ~= r.lx or lotOf(y0) ~= r.ly
    for _, t in ipairs(sw) do
        if moved or (t[1] == r.cx and t[2] == r.cy) then keep[#keep + 1] = t end
    end
    return { Basement.rects(keep, r.cx, r.cy) }, sw
end

-- ts 照 (y, x) 由小到大逐一 fn(t)。不排序（Kahlua 的 table.sort 會溢位）：照 Basement.rects 逐列掃 x 的範圍。
-- shortcut: 格子散得很開時多走空格；呼叫端一次只給一塊的格子
local function inOrder(ts, fn)
    local at, rows, y0, y1 = {}, {}, BIG, -BIG
    for _, t in ipairs(ts) do
        local x, y = t[1], t[2]
        at[key(x, y)] = t
        local r = rows[y]
        if r then
            r[1], r[2] = math.min(r[1], x), math.max(r[2], x)
        else
            rows[y] = { x, x }
        end
        y0, y1 = math.min(y0, y), math.max(y1, y)
    end
    for y = y0, y1 do
        local r = rows[y]
        for x = r and r[1] or 1, r and r[2] or 0 do
            local t = at[key(x, y)]
            if t then fn(t) end
        end
    end
end

-- (x, y) 併進棟 r 不會換掉它的 metaID 或地圖格：不在角的西北方（x ≤ cx 而且 y < cy，calculateMetaID 會換角）、不在它地圖格的
-- 西邊或北邊
local function canJoin(r, x, y)
    return not (x <= r.cx and y < r.cy) and lotOf(x) >= r.lx and lotOf(y) >= r.ly
end

-- 棟 r 還能重建、收格子：角那格還在集合裡（角被拿掉的棟維持原狀）
local function alive(r) return cells[key(r.cx, r.cy)] ~= nil end

-- 集合裡還沒登錄的格子 list 與標成要重建的棟（redo）一次登錄。新格子照北、西、東、南看四鄰已登錄的棟，第一個收得下的
-- （canJoin）就併進去，再從併進的格子往四鄰擴（四鄰含這一批剛併的格子，同樣照北、西、東、南找第一個收的棟）；擴不到的
-- 照 (y, x) 取第一格自己起一棟（角＝它自己）再往外擴，直到每格都處理過。
-- 有變的棟整棟重登錄（角不變：同地圖格、同 metaID，引擎換掉舊的，BuildingRoomsEditor.java:233-248）。每一棟登錄好了才記下
-- 它的格子（apply 的 ok）。
-- 專用伺服器一棟一間、扣掉開關格（serverRoom）；開關格不當新一棟的角，只會被擴進去，哪裡都併不進去的開關格不登錄。
-- 客戶端與單機照房號分間（roomsOf）。
-- 客戶端只登錄身邊的塊：包圍盒離任一位本機玩家 NEAR 格內。chunkMap 最寬 19 個 chunk＝152 格、半寬 76 格
-- （IsoChunkMap.java:60,112-120），其餘留給下一次檢查（Client.askEveryMinute）之前走過去的距離；登錄晚於 chunk 載入時
-- applyChanges 會替本機已載入的格子補上房間（BuildingRoomsEditor.java:369-411,413-436）。遠的塊留著不登錄：登錄只替
-- 已載入的格子建房間燈、收開關（updateSquares，BuildingRoomsEditor.java:369-411），之後讀進時引擎只替讀進時已有開關的
-- 房間補燈（IsoLightSwitch.chunkLoaded，IsoLightSwitch.java:845-866），先登錄再讀進、之後才裝的開關打開不亮。
-- 伺服器（與單機）全部登錄。登錄之後才讀進的 chunk（三端都有：客戶端 76–128 格、專用伺服器開服時還沒有 chunk）只在
-- 有 .lotheader 的地圖格由引擎照 metaGrid 掛房間（IsoChunk.java:3588-3591），沒有的由 Basement.onChunk 掛回。
-- 選用的第二個參數 only＝{ [編號]＝true }：只登錄這幾塊的格子與棟（Basement.registerNear 已經挑過）。
-- 要掛回的棟（unhung）只在它角上那一塊這一次本來就要登錄時（有新格子，或 only 挑了它）順便重建；任何一次重建成功都不再
-- 要掛回（登錄時引擎替已載入的格子掛房間）
Basement.NEAR = 128
local function register(list, ...)
    local only = ...
    local server, client, near = isServer(), isClient(), nil
    local function close(id) -- 客戶端：塊 id 在身邊（用到才算，沒有要登錄的就不走玩家）
        if only then return only[id] == true end
        if not client then return true end
        near = near or nearIds(players(), Basement.NEAR)
        return near[id] == true
    end
    local by, order, seen = {}, {}, {}
    for _, t in ipairs(list) do
        local k = key(t[1], t[2])
        local id = cells[k]
        if id and not bof[k] and not seen[k] and close(id) then
            seen[k] = true
            if not by[id] then
                by[id] = {}
                order[#order + 1] = id
            end
            local ts = by[id]
            ts[#ts + 1] = t
        end
    end
    -- pend[鍵]＝這一批併進的棟；grown[棟]＝它這一批新加的格子；touched＝這一批要登錄的棟（照先後）
    local pend, grown, touched = {}, {}, {}
    local function take(r, t)
        pend[key(t[1], t[2])] = r
        local g = grown[r]
        if not g then
            g = {}
            grown[r], touched[#touched + 1] = g, r
        end
        g[#g + 1] = t
    end
    local function join(t, batch)
        for _, d in ipairs(DIRS) do
            local nk = key(t[1] + d[1], t[2] + d[2])
            local r = bof[nk] or (batch and pend[nk])
            if r and alive(r) and canJoin(r, t[1], t[2]) then
                take(r, t)
                return true
            end
        end
        return false
    end
    for _, id in ipairs(order) do
        local rest, todo = {}, {}
        local function spread(queue)
            local i = 1
            while queue[i] do
                local q = queue[i]
                i = i + 1
                for _, d in ipairs(DIRS) do
                    local nk = key(q[1] + d[1], q[2] + d[2])
                    local u = todo[nk]
                    if u and join(u, true) then
                        todo[nk] = nil
                        queue[#queue + 1] = u
                    end
                end
            end
        end
        local joined = {}
        for _, t in ipairs(by[id]) do
            if join(t, false) then
                joined[#joined + 1] = t
            else
                rest[#rest + 1] = t
                todo[key(t[1], t[2])] = t
            end
        end
        spread(joined)
        inOrder(rest, function(t)
            local k = key(t[1], t[2])
            if todo[k] and not (server and swTiles[k]) then
                todo[k] = nil
                take({ cx = t[1], cy = t[2], lx = lotOf(t[1]), ly = lotOf(t[2]), tiles = {} }, t)
                spread({ t })
            end
        end)
    end
    for r in pairs(redo) do
        if not grown[r] and alive(r) and close(cells[key(r.cx, r.cy)]) then
            grown[r], touched[#touched + 1] = {}, r
        end
    end
    for r in pairs(unhung) do -- 不看 close：單機的巡查、延後批次沒有 only，close 一律算身邊
        local id = cells[key(r.cx, r.cy)]
        if not grown[r] and id and (by[id] or (only and only[id])) then
            grown[r], touched[#touched + 1] = {}, r
        end
    end
    if #touched == 0 then return true end
    -- 客戶端與單機一棟沒有一間含角（roomsOf 回 nil）就整棟拆成沒登錄的格子，同一個呼叫裡另起新棟再登錄一次（retry）
    local plans, sws, cell, keep, retry = {}, {}, server and getCell(), {}, nil
    for _, r in ipairs(touched) do
        local ts = {}
        for _, t in pairs(r.tiles) do ts[#ts + 1] = t end
        for _, t in ipairs(grown[r]) do ts[#ts + 1] = t end
        local plan, sw
        if server then plan, sw = serverRoom(ts, r, cell) else plan, sw = roomsOf(ts, r.cx, r.cy), {} end
        if plan then
            keep[#keep + 1], plans[#plans + 1], sws[#sws + 1] = r, plan, sw
        else
            redo[r], unhung[r], retry = nil, nil, retry or {}
            for k in pairs(r.tiles) do
                if bof[k] == r then bof[k] = nil end
            end
            for _, t in ipairs(ts) do retry[#retry + 1] = t end
        end
    end
    touched = keep
    local ok, threw, all = {}, nil, true
    if #plans > 0 then ok, threw = apply(plans, sws) end
    for i, r in ipairs(touched) do
        if ok[i] then
            redo[r], unhung[r] = nil, nil
            for _, t in ipairs(grown[r]) do
                local k = key(t[1], t[2])
                r.tiles[k], bof[k] = t, r
            end
        else
            all = false
        end
    end
    -- 伺服器與單機：引擎丟例外沒登錄好的新格子排回延後批次（沒有新格子的重建棟留在 redo，延後批次的登錄照樣帶上）；
    -- 客戶端由 registerNear 留著 todo、下一次（每分鐘）再登錄
    if threw and not client and threw <= Basement.APPLY_RETRY then
        local back = {}
        for i, r in ipairs(touched) do
            if not ok[i] then
                for _, t in ipairs(grown[r]) do back[#back + 1] = t end
            end
        end
        Basement.retryLater(back)
    end
    if retry then
        local fine, t = register(retry, only)
        if not fine then all = false end
        threw = threw or t
    end
    return all, threw
end

-- 集合裡還沒登錄的格子與要重建的棟全部登錄（伺服器與單機開服載入帳本當下；客戶端用 registerNear），一次
-- applyChanges。沒有要登錄的就不叫引擎。回成不成功
function Basement.registerAll()
    local list = {}
    for k, id in pairs(cells) do
        if not bof[k] then list[#list + 1] = blocks[id].tiles[k] end
    end
    return register(list)
end

-- 新增的格子（Basement.add 回的）當下登錄進引擎；挖掘中的新格子走 growLater，它到時候也是呼叫這裡。選用的第二個參數同
-- register 的 only（只登錄這幾塊，別的塊排著的重建照舊等）
function Basement.grow(tiles, ...)
    return register(tiles, ...)
end

-- 兩份房號（[鍵]＝房號）在 tiles 上分出的房間是否相同（號碼可以不同，一對一對得上就是同一種分法）
local function samePart(a, c, tiles)
    local f, g = {}, {}
    for k in pairs(tiles) do
        local x, y = a[k], c[k]
        if f[x] == nil and g[y] == nil then
            f[x], g[y] = y, x
        elseif f[x] ~= y or g[y] ~= x then
            return false
        end
    end
    return true
end

-- 換掉塊 id 的房號。回分法有沒有變。客戶端與單機分法變了，這一塊裡登錄過的每一棟下一次登錄照新的分法重建；專用伺服器一棟
-- 一間，不重建（哪一格屬於哪一間只看 Basement.roomOf）
local function renumber(id, room, n)
    local b = blocks[id]
    if samePart(b.room, room, b.tiles) then return false end
    b.room, b.rooms = room, n
    if not isServer() then
        b.todo, calm.r = true, {} -- 客戶端分法變了：延後中的棟一起當下重建
        for k in pairs(b.tiles) do
            local r = bof[k]
            if r and alive(r) then redo[r] = true end
        end
    end
    return true
end

-- 塊 id 照帳本記的房號分房（Basement.saved）：房號一樣又連在一起的格子算一間，沒記的格子當 0 號（只有一間的塊不記，整塊都是
-- 0 號＝一間）。回 { [鍵]＝房號 }、房間數
local function fromSaved(id)
    local tiles, get = blocks[id].tiles, Basement.saved and Basement.saved.get
    local label, room, n = {}, {}, 0
    for k, t in pairs(tiles) do label[k] = get and get(t[1], t[2]) or 0 end
    for k0, t0 in pairs(tiles) do
        if not room[k0] then
            n = n + 1
            room[k0] = n
            local stack = { t0 }
            while #stack > 0 do
                local t = stack[#stack]
                stack[#stack] = nil
                for _, d in ipairs(DIRS) do
                    local nk = key(t[1] + d[1], t[2] + d[2])
                    if tiles[nk] and not room[nk] and label[nk] == label[k0] then
                        room[nk] = n
                        stack[#stack + 1] = tiles[nk]
                    end
                end
            end
        end
    end
    return room, n
end

-- 塊 id 現在的分房記進帳本（Basement.saved）：和帳本記的是同一種分法就不寫，不同才把號碼不一樣的格子換掉（只有一間的塊
-- 和沒記一樣，不寫）。寫不進去（帳本滿了）只記 log、帳本照舊：下一次開服那幾格照舊的號碼分，巡查照牆分好再推一次
local function save(id)
    local S, b = Basement.saved, blocks[id]
    if not (S and b) then return end
    local old = {}
    for k, t in pairs(b.tiles) do old[k] = S.get(t[1], t[2]) or 0 end
    if samePart(old, b.room, b.tiles) then return end
    local failed = 0
    for k, t in pairs(b.tiles) do
        if old[k] ~= b.room[k] and not S.put(t[1], t[2], b.room[k]) then failed = failed + 1 end
    end
    if failed > 0 then print(LOG .. "rooms not saved for " .. failed .. " tiles") end
end

-- 照牆把塊 id 分成房間：兩格之間的邊照 Place.flagsOf（IsoRegions.calculateSquareFlags 同一份條件）算隔開，往北、往西看自己的
-- 位元，往南、往東看鄰格的。門框、窗算隔開（門開著也算），和地面上的房子一樣。回 { [鍵]＝房號 }、房間數；有一格的格子不在
-- （那裡沒載入）回 nil
function Basement.split(id)
    local tiles, cell, fl = blocks[id].tiles, getCell(), {}
    local function flags(x, y)
        local k = key(x, y)
        local f = fl[k]
        if f == nil then
            local sq = cell:getGridSquare(x, y, Z)
            f = sq and Place.flagsOf(sq) or false
            fl[k] = f
        end
        return f
    end
    local room, n = {}, 0
    for k0, t0 in pairs(tiles) do
        if not room[k0] then
            n = n + 1
            room[k0] = n
            local stack = { t0 }
            while #stack > 0 do
                local t = stack[#stack]
                stack[#stack] = nil
                local x, y = t[1], t[2]
                local f = flags(x, y)
                if not f then return nil end
                for i, d in ipairs(DIRS) do -- DIRS：北、西、東、南
                    local nk = key(x + d[1], y + d[2])
                    if tiles[nk] and not room[nk] then
                        local open
                        if i == 1 then
                            open = f % 2 == 0
                        elseif i == 2 then
                            open = math.floor(f / 2) % 2 == 0
                        else
                            local g = flags(x + d[1], y + d[2])
                            if not g then return nil end
                            open = (i == 3 and math.floor(g / 2) or g) % 2 == 0
                        end
                        if open then
                            room[nk] = n
                            stack[#stack + 1] = tiles[nk]
                        end
                    end
                end
            end
        end
    end
    return room, n
end

-- 伺服器與單機：塊 ids（{ [編號]＝true，或已經算好的 { 房號, 房間數 }（Basement.resplit），或 false＝這次試過分不了、
-- 不再算）重算分房，list（新挖的格子）
-- 與要重建的棟一次登錄；專用伺服器上這一批有新格子或分法變了的塊推給附近的玩家（BasementLedger.sendBlock，內容是集合與
-- 分房，登錄失敗也推），分房記進帳本（save）。專用伺服器只隔間、沒挖新格時不叫引擎（一棟一間，renumber 不重建）。選用的
-- 第三個參數 only（flushBlock）：只登錄這幾塊，別的塊排著的重建留給延後批次。回登錄成不成功
local function refresh(ids, list, ...)
    local only = ...
    local push = {}
    for id, v in pairs(ids) do
        local room, n
        if v == true then room, n = Basement.split(id) elseif v then room, n = v[1], v[2] end
        if room and renumber(id, room, n) then push[id] = true end
    end
    for _, t in ipairs(list) do push[cells[key(t[1], t[2])]] = true end
    local done = Basement.grow(list, only)
    for id in pairs(push) do save(id) end
    local L = isServer() and MinidoracatBuilder.BasementLedger
    for id in pairs(L and push or {}) do
        local all = {}
        for _, t in pairs(blocks[id].tiles) do all[#all + 1] = t end
        L.sendBlock(Basement.byRoom(all))
    end
    return done
end

-- 開服載入帳本當下（BasementLedger.start，登錄之前）：每塊試一次分房。沒載入的塊（專用伺服器這時沒有 chunk）照帳本記的房號
-- 分（fromSaved）：快照一開始就是上一次照牆分的那樣，巡查載入後算出同一種分法就不推 block，客戶端不會整棟再登錄一次
function Basement.splitAll()
    for id in pairs(blocks) do
        local room, n = Basement.split(id)
        if not room then room, n = fromSaved(id) end
        renumber(id, room, n)
        save(id)
    end
end

-- 伺服器與單機（BasementLedger.commit）挖好的新格子延後一起登錄：每次登錄整塊重建一次房間，一次拖曳每挖好一格
-- 就登錄一次會越挖越慢（實機拖 32 格每次最多 177 ms）。集合、帳本、土牆照舊當下就做（呼叫端），這裡只排登錄：最後一批
-- 加進來之後 GROW_QUIET 毫秒內沒有新的（挖一格 5 秒，Entry.duration），或第一批已經排了 GROW_MAX 毫秒（長的拖曳中途也
-- 登錄），才把排著、還在集合裡又還沒登錄的格子一次登錄，同一批也重算新格與 Basement.dirty 標過的塊的分房
-- （牆蓋到一半還沒圍起來時分法沒變，不重登錄）；按那一塊裡的開關或燈時那一塊先登錄（Basement.growNow）。出錯只記 log，
-- 沒登錄的格子下一次開服補上；引擎套用丟例外（apply）的排回這裡再登錄（Basement.retryLater）。客戶端不排：等伺服器那一批的
-- block（Basement.await、Basement.registerNear）；回填快照另有
-- 延後窗口（Basement.reset）
Basement.GROW_QUIET, Basement.GROW_MAX = 10000, 60000
local due, stale, dueFirst, dueLast, dueHooked = {}, {}, 0, 0, false
local function flushGrow()
    local t = getTimestampMs()
    if t - dueLast < Basement.GROW_QUIET and t - dueFirst < Basement.GROW_MAX then return end
    Events.OnTick.Remove(flushGrow)
    dueHooked = false
    local list, ids = {}, {}
    for k, v in pairs(due) do
        if cells[k] and not bof[k] then list[#list + 1] = v end
    end
    for k in pairs(stale) do
        if cells[k] then ids[cells[k]] = true end
    end
    due, stale = {}, {}
    local ok, done = pcall(refresh, ids, list)
    if not (ok and done) then print(LOG .. "grow failed: " .. tostring(done)) end
end
local function later()
    dueLast = getTimestampMs()
    if not dueHooked then
        dueHooked, dueFirst = true, dueLast
        Events.OnTick.Add(flushGrow)
    end
end
function Basement.growLater(tiles)
    if #tiles == 0 then return end
    for _, t in ipairs(tiles) do
        local k = key(t[1], t[2])
        due[k], stale[k] = t, true
    end
    later()
end
-- 引擎套用丟例外時（register）沒登錄好的新格子排回延後批次；tiles 空的也排：延後批次的登錄帶上要重建的棟（redo）。不重算分房
function Basement.retryLater(tiles)
    for _, t in ipairs(tiles) do due[key(t[1], t[2])] = t end
    later()
end

-- 伺服器與單機（BasementLedger.fill 回填）：tiles（{ { x, y }, ... }）從集合拿掉（drop：摘房間、塊重算、少了格子的棟排重建、
-- 少了角的棟剩下的格子另起新棟），剩下的鄰格那幾塊照牆重算分房、連同要重建的棟與另起的新棟排進延後批次一起登錄（同挖掘）。
-- 回真的拿掉了幾格
function Basement.remove(tiles)
    if isClient() then return 0 end
    local gone, seen = {}, {}
    for _, t in ipairs(tiles) do
        local k = key(t[1], t[2])
        if cells[k] and not seen[k] then gone[#gone + 1], seen[k] = k, true end
    end
    if #gone == 0 then return 0 end
    local reborn = drop(gone)
    for _, t in ipairs(tiles) do
        for _, d in ipairs(DIRS) do
            local nk = key(t[1] + d[1], t[2] + d[2])
            if cells[nk] then stale[nk] = true end
        end
    end
    for _, t in ipairs(reborn) do due[key(t[1], t[2])] = t end
    later()
    return #gone
end

-- 客戶端收到 dug：新格子（Basement.add 回的）記成等 block（伺服器延後批次登錄完推來）；塊開始等的時間已經有就不動
function Basement.await(tiles)
    local now = getTimestampMs()
    for _, t in ipairs(tiles) do
        local k = key(t[1], t[2])
        local b = blocks[cells[k]]
        b.fresh = b.fresh or {}
        b.fresh[k], b.wait = true, b.wait or now
    end
end

-- 客戶端：身邊（NEAR 格內）有還沒登錄的格子或要重建的棟（todo）、而且沒在等 block 或等超過 WAIT_MS（伺服器一批最晚
-- GROW_MAX 毫秒，再留 30 秒）的塊，加上 ids（{ [編號]＝true }，不管等不等；可以是 nil）與要掛回、有玩家走近的棟
-- （hangPick）一次登錄：同一次更新只叫一次引擎。只走塊、不走格子；沒有要登錄的塊不走玩家、不叫引擎。等超過的塊登錄後
-- 不再等（之後的 dug 從頭等）。在最近一份快照範圍外的塊（stale）不收新格子：玩家走回去時每分鐘的檢查會先要那一區的
-- 快照，先登錄手上舊的、快照帶來離開期間的變動再登錄一次，同一刻就叫兩次引擎；快照到了它就在範圍內，連同變動一次登錄。
-- 只因掛回被挑的塊不清 todo（stale 的新格子這次沒收）。回填延後中的棟（Basement.reset）角上那一塊不登錄，ids 點名（伺服器推的
-- block：按開關、分法變了、新格子）或要掛回的照登錄。引擎套用丟例外（apply）時這一次登錄的塊記進 again，下一次（每分鐘的
-- 檢查）當成 ids 點名，不因為還在等 block 再等 WAIT_MS。回成不成功
local hangPick -- 定義在 Basement.onChunk 之後
Basement.WAIT_MS = Basement.GROW_MAX + 30000
local again = {}
function Basement.registerNear(ids)
    local carried = again
    again = {}
    for id in pairs(carried) do
        ids = ids or {}
        ids[id] = true
    end
    local now, list, todo, near, any, hold = getTimestampMs(), {}, {}, nil, false, nil
    if calm.hooked and not calmOver(now) then
        hold = {}
        for r in pairs(calm.r) do
            local id = redo[r] and cells[key(r.cx, r.cy)]
            if id then hold[id] = true end
        end
    end
    local pick = hangPick()
    any = pick ~= nil
    pick = pick or {}
    for id, b in pairs(blocks) do
        if b.todo and not b.stale and ((ids and ids[id])
            or not (hold and hold[id]) and (not b.wait or now - b.wait > Basement.WAIT_MS)) then
            near = near or nearIds(players(), Basement.NEAR)
            if near[id] then
                pick[id], todo[id], any = true, true, true
                for k, t in pairs(b.tiles) do
                    if not bof[k] then list[#list + 1] = t end
                end
            end
        end
    end
    if not any then return true end
    local ok, threw = register(list, pick)
    if threw then
        for id in pairs(todo) do again[id] = true end
    end
    for id in pairs(todo) do
        local b = blocks[id]
        if ok then b.todo = nil end
        if b.wait and now - b.wait > Basement.WAIT_MS then b.wait = nil end
    end
    return ok
end

-- 沒有 .lotheader 的地圖格，chunk 讀進來時引擎不照 metaGrid 掛房間（IsoChunk.java:3588-3591，只有有 lotheader 的才掛），
-- RoomDef 還在 metaGrid（IsoMetaGrid.java:355-358）。Events.LoadChunk（三端都發，IsoChunk.java:3968；Basement.add 第一次
-- 加格子才掛）時看這一塊 z＝-1 這一場登錄過、卻沒掛房間的格子（有 lotheader 的引擎已掛好，不會進來）：
--   專用伺服器當下照 metaGrid 逐格掛（同 hang；開關格跳過），不叫引擎、不送東西給客戶端。
--   客戶端與單機不能逐格掛（Lua 加不回房間燈；房間 ID 是 long、Lua 只有 double），那一棟記上這塊 chunk 的中心（unhung），
--   叫 Basement.onUnhung（Client 排到這一次更新的 OnTick），有本機玩家走進那一點 REHANG 格內才整棟重登錄
--   掛著房間的格子（伺服器是開關格）上的牆上開關照那一間的房間燈 L（帳本，Basement.setLit）：引擎讀檔先照 metaGrid 掛房間
--   再讀物件，房間開關的狀態被蓋成房間的 lightsActive（IsoChunk.java:3588-3591；IsoLightSwitch.java:356-358），而這一場的
--   RoomDef 是本 MOD 新建的（暗），存檔時開著的開關讀進來就變關。專用伺服器把沒接燈的設成 L；單機沒接燈的設成 L，接了燈的
--   與 L 沒記過的照開關自己記的 builderOn（Circuits 按開關、裝開關時寫），整塊補完再交給 Basement.onSwitches（Client 切
--   房間燈）；多人客戶端不改值（照伺服器），L 記過的照樣交給 onSwitches
Basement.REHANG = 64 -- 量到讀進的 chunk 中心（不量整塊包圍盒）：比 chunkMap 半寬 76 少一個 chunk 以上，在那塊反覆卸載、
-- 載入的距離來回走不重登錄；寬的塊玩家站在近端、遠端在載入邊緣時也一樣
function Basement.onChunk(chunk)
    if chunk:getMinLevel() > Z then return end
    local x0, y0
    for i = 0, 63 do -- chunk.wx／wy 是 instance 欄位，Lua 讀不到：用一格反推
        local sq = chunk:getGridSquare(i % 8, math.floor(i / 8), Z)
        if sq then
            x0, y0 = sq:getX() - i % 8, sq:getY() - math.floor(i / 8)
            break
        end
    end
    if not x0 then return end
    local server, grid, found = isServer(), nil, false
    local single, sws, lits = not server and not isClient(), nil, nil
    for i = 0, 63 do
        local lx, ly = i % 8, math.floor(i / 8)
        local k = key(x0 + lx, y0 + ly)
        local r = bof[k]
        local swTile = server and swTiles[k]
        if r or swTile then
            local sq = chunk:getGridSquare(lx, ly, Z)
            local bare = sq and not sq:getRoom() and not swTile
            if bare then
                if server then
                    grid = grid or getWorld():getMetaGrid()
                    local def = grid:getRoomAt(x0 + lx, y0 + ly, Z)
                    local room = def and def:getName() == Basement.ROOM and def:getIsoRoom()
                    if room then
                        sq:setRoomID(def:getID())
                        sq:setRoom(room) -- ID 是 double，用房間物件蓋掉（同 hang）
                        sq:RecalcProperties()
                    end
                elseif alive(r) then
                    local ps = unhung[r]
                    if not ps then
                        ps = {}
                        unhung[r] = ps
                    end
                    local c = key(x0 + 4, y0 + 4)
                    if not ps[c] then ps[c] = { x0 + 4, y0 + 4 } end
                    found = true
                end
            end
            -- 單機沒掛房間的格子（等重掛）也照校正：引擎讀檔沒蓋它的值（沒有房間），磁碟上是卸載那時的舊值，onApplied 只切房間燈、
            -- 不改開關的值。多人客戶端沒掛房間的不交給 onSwitches（切不到房間燈）
            if sq and (swTile or (not server and (single or not bare))) then
                -- 牆上開關照那一間的房間燈 L（帳本）：伺服器把沒接燈的設成 L（chunk 沒載入時沒跟到的；之後才送給客戶端，
                -- ServerMap.java:944-966）；單機沒接燈的設成 L，接了燈的與 L 沒記過的照記號 builderOn；多人客戶端不改值。
                -- 單機與客戶端有改的、L 記過的交給 onSwitches 切房間燈。伺服器的開關格上已經沒有牆上開關就不再算開關格
                local objs, L, any = sq:getObjects(), nil, false
                for j = 0, objs:size() - 1 do
                    local o = objs:get(j)
                    local spr = instanceof(o, "IsoLightSwitch") and o:getSprite()
                    if spr and MinidoracatBuilder.Rules.switchProps(spr:getProperties()) then
                        if not any then -- 每格只查一次；伺服器與單機每塊只掃一次（Basement.lits）
                            any = true
                            local id = cells[k]
                            if not (server or single) then
                                L = roomLit[k]
                            elseif id then
                                lits = lits or {}
                                lits[id] = lits[id] or Basement.lits(id)
                                L = lits[id][blocks[id].room[k]]
                            end
                        end
                        local wired = Basement.wired
                        if server then
                            if L ~= nil and wired and not wired(o) and L ~= o:isActivated() then o:setActivated(L) end
                        else
                            local want = L
                            if single and (L == nil or (wired and wired(o))) then
                                want = nil
                                -- 沒掛房間的格子引擎沒蓋它的值：L 沒記過的與接了燈的照磁碟上的值（同改版前，只排重掛）
                                if not bare and o:hasModData() then want = o:getModData().builderOn end
                            end
                            -- 壞值（別的 MOD 寫的）略過，setActivated 會丟錯
                            local set = single and type(want) == "boolean" and want ~= o:isActivated()
                            if set then o:setActivated(want) end
                            if set or L ~= nil then
                                sws = sws or {}
                                sws[#sws + 1] = o
                            end
                        end
                    end
                end
                if swTile and not any then
                    Basement.setSwitchTile(x0 + lx, y0 + ly, false)
                    Basement.clearLit(x0 + lx, y0 + ly)
                end
            end
        end
    end
    if sws and Basement.onSwitches then
        local fine, e = pcall(Basement.onSwitches, sws)
        if not fine then print(LOG .. "onSwitches failed: " .. tostring(e)) end
    end
    if found and Basement.onUnhung then Basement.onUnhung() end
end

-- 要掛回的棟（unhung）裡有本機玩家在其中一點 REHANG 格內的（切比雪夫距離，同 nearIds），回 { [塊編號]＝true } 或 nil；
-- 角那一格已拿掉的不再掛回。只走 unhung，不走全部塊
function hangPick()
    local ps, pick, dead = nil, nil, nil
    for r, pts in pairs(unhung) do
        local id = cells[key(r.cx, r.cy)]
        if not id then
            dead = dead or {}
            dead[#dead + 1] = r
        elseif not (pick and pick[id]) then
            ps = ps or players()
            local N, hit = Basement.REHANG, false
            for _, p in ipairs(ps) do
                local px, py = p:getX(), p:getY()
                for _, t in pairs(pts) do
                    if math.abs(px - t[1]) <= N and math.abs(py - t[2]) <= N then
                        hit = true
                        break
                    end
                end
                if hit then break end
            end
            if hit then
                pick = pick or {}
                pick[id] = true
            end
        end
    end
    if dead then
        for _, r in ipairs(dead) do unhung[r] = nil end
    end
    return pick
end

-- 單機：要掛回、有玩家走近的棟一次重登錄（register 的 only，沒有新格子；多人客戶端併進 registerNear）。在快照範圍外的塊
-- （stale）照樣重登錄：只重建這一場登錄過的棟、不加格子；要是等涵蓋它的快照（每分鐘檢查才要），多人傳送回來最多 1 分鐘
-- 格子都沒房間。快照沒帶來變動就不再登錄，帶來變動才由 registerNear 再登錄一次。回成不成功
-- shortcut: 寬的塊另一頭還沒載入時掛回，之後走到另一頭讀進的 chunk 64 格內會再登錄一次；量到連續頓挫時改成等整塊都載入
function Basement.rehang()
    local pick = hangPick()
    return not pick or register({}, pick)
end

-- 客戶端與單機：一間的第一個開關裝在登錄過的 (x, y)（Client 判斷第一個），把那一棟連同開關那格記進 unhung，下一次掛回
-- （玩家在那格 REHANG 格內，裝的人就在旁邊）整棟重登錄一次；回記了沒。原因：登錄時引擎只替已載入的格子建房間燈（updateSquares 在房間燈清單空時
-- createLights，BuildingRoomsEditor.java:381-395），chunk 沒載入時登錄（重連時站在 NEAR 內遠處）、或身邊登錄後走出載入範圍
-- （LightingJNI.checkLights 把出界的房間燈從世界拿掉，房間自己的清單還留著，LightingJNI.java:375-384），之後讀進時只有房間
-- 已經有開關才把燈加回（IsoLightSwitch.chunkLoaded，IsoLightSwitch.java:839-866），之後才裝的開關打開不亮。重登錄每次都換新
-- 的房間：同一棟（同 metaID）的舊建物整棟拿掉（BuildingRoomsEditor.java:241-244 → BREBuilding.java:230-242），舊 IsoRoom
-- clear（房間燈、開關清單清空，IsoRoom.java:672-693）並從 metaCell.isoRooms 拿掉；格子再取房間時 getRoomByID 建新的 IsoRoom
-- （IsoMetaGrid.java:372-399，房間燈清單是空的），updateSquares 就替它建燈、收開關，onApplied（Client 的 watchNow＋每間第一個
-- 開著的牆上開關）照開著的開關補切。只算第一個：同一間再裝的時候燈已經在了。這改了「裝開關當下不登錄」：只限客戶端與單機、
-- 每間一次（約 130–180 ms）。
-- 專用伺服器不做（updateSquares 在伺服器不把房間燈加進世界，BuildingRoomsEditor.java:385；開關格本來就不放進伺服器的房間，
-- Basement.setSwitchTile）
function Basement.relight(x, y)
    if isServer() then return false end
    local r = bof[key(x, y)]
    if not (r and alive(r)) then return false end
    local ps = unhung[r] or {}
    unhung[r] = ps
    ps[key(x, y)] = { x, y }
    return true
end

-- 專用伺服器：(x, y) 裝上（on）或拆掉了牆上開關。裝上：記成開關格，格子掛著房間就當下摘掉（setRoomID(-1)，開關建構子才不會
-- 把它收進房間，IsoLightSwitch.java:90-99；切換時不送房間燈，:519-535）。有增減時登錄過的那一棟排進延後批次重登錄（拆掉的
-- 那格回到房間）；拆掉時還沒登錄的那格照新格子排。客戶端與單機不做事
function Basement.setSwitchTile(x, y, on)
    if not isServer() then return end
    local k = key(x, y)
    if not cells[k] then return end
    if on then
        local cell = getCell()
        local sq = cell and cell:getGridSquare(x, y, Z)
        if sq and sq:getRoom() then sq:setRoomID(-1) end
    end
    if (swTiles[k] == true) == (on == true) then return end
    swTiles[k] = on and true or nil
    local r = bof[k]
    if r then
        redo[r] = true
    elseif on then
        return
    else
        due[k] = blocks[cells[k]].tiles[k]
    end
    later()
end

-- 房間燈 L（roomLit）。帳本開服載入（BasementLedger.initSystem）：list＝{ { x, y, L }, ... }；伺服器上這些格是開關格
-- （不走 setSwitchTile：這時還沒登錄、沒有格子）
function Basement.loadLit(list)
    local server = isServer()
    for _, t in ipairs(list) do
        local k = key(t[1], t[2])
        if cells[k] then
            roomLit[k] = t[3]
            if server then swTiles[k] = true end
        end
    end
end

-- 塊 id 每間的 L：{ [房號]＝true／false }，沒記過的間沒有。同一間有一格開就算開
function Basement.lits(id)
    local b, out = blocks[id], {}
    if not b then return out end
    for k in pairs(b.tiles) do
        local l = roomLit[k]
        if l ~= nil then
            local r = b.room[k]
            out[r] = out[r] or l
        end
    end
    return out
end

-- (x, y) 所在那一間的 L；沒記過、不在集合裡回 nil
function Basement.litAt(x, y)
    local k = key(x, y)
    local id = cells[k]
    if not id then return nil end
    if isClient() then return roomLit[k] end
    return Basement.lits(id)[blocks[id].room[k]]
end

-- 伺服器：那一間的 L 變了，整塊推給附近的玩家（同 refresh）。推不出去只記 log（帳本已經記了，下一份快照帶到）
local function pushLit(id)
    local L = isServer() and MinidoracatBuilder.BasementLedger
    if not L then return end
    local all = {}
    for _, t in pairs(blocks[id].tiles) do all[#all + 1] = t end
    local fine, e = pcall(L.sendBlock, Basement.byRoom(all))
    if not fine then print(LOG .. "light push failed: " .. tostring(e)) end
end

-- 伺服器與單機：(x, y) 那一間的房間燈切成 on。mark＝這一格是牆上開關那格，也記下來（伺服器上同時記成開關格）；同一間記過的
-- 每一格都寫 on，記憶體與帳本都寫（帳本寫不進只記 log，這一場照記憶體）。記憶體已經是 on 的格不再寫帳本。
-- 選用的第五個參數 batch（Circuits 的 apply：一次按切到同一間幾個開關，每個都叫）：同一次裡那一間已經整間寫成 on 的，
-- 只補這一格（新記的開關格），不再掃整塊；L 變了也先不推，記進 batch.push，切完由 Basement.flushLit 每塊推一次（線路跨同一塊
-- 幾間時不連推幾則整塊 block）。回 L 有沒有變；伺服器上變了就推 block
function Basement.setLit(x, y, on, mark, ...)
    local batch = ...
    local k = key(x, y)
    local id = cells[k]
    if isClient() or not id or type(on) ~= "boolean" then return false end
    if mark and isServer() and not swTiles[k] then Basement.setSwitchTile(x, y, true) end
    local b, saved = blocks[id], Basement.saved
    local r = b.room[k]
    local fresh = mark and roomLit[k] == nil
    local function write(t)
        local fine, done = true, true
        if saved then fine, done = pcall(saved.lit, t[1], t[2], on) end
        if not (fine and done) then print(LOG .. "light not recorded at " .. t[1] .. "," .. t[2] .. " " .. tostring(done)) end
    end
    local rk = batch and id .. ":" .. tostring(r)
    if rk and batch[rk] == on then
        if fresh then
            roomLit[k] = on
            write(b.tiles[k])
        end
        return false
    end
    local was = Basement.litAt(x, y)
    if fresh then roomLit[k] = on end
    local any = false
    for kk, t in pairs(b.tiles) do
        local l = roomLit[kk]
        if l ~= nil and b.room[kk] == r then
            any = true
            if l ~= on or (fresh and kk == k) then
                roomLit[kk] = on
                write(t)
            end
        end
    end
    if rk then batch[rk] = on end
    local changed = any and was ~= on
    if changed and batch then
        batch.push = batch.push or {}
        batch.push[id] = true
    elseif changed then
        pushLit(id)
    end
    return changed
end

-- 伺服器：Basement.setLit 帶 batch 時記下的塊各推一次 block（Circuits 的 apply 切完叫）
function Basement.flushLit(batch)
    for id in pairs(batch.push or {}) do
        if blocks[id] then pushLit(id) end
    end
    batch.push = nil
end

-- (x, y) 不再是記 L 的格子（最後一個牆上開關拆掉、開關格上已經沒有開關）：記憶體與帳本都清掉，房號留著
function Basement.clearLit(x, y)
    local k = key(x, y)
    local id = cells[k]
    if roomLit[k] == nil or isClient() then return end
    local was = Basement.litAt(x, y)
    roomLit[k] = nil
    local saved = Basement.saved
    if saved then
        local fine, done = pcall(saved.lit, x, y, nil)
        if not (fine and done) then print(LOG .. "light not cleared at " .. x .. "," .. y .. " " .. tostring(done)) end
    end
    if id and Basement.litAt(x, y) ~= was then pushLit(id) end
end

-- 伺服器與單機：(x, y, z) 那格或它北、西兩條邊上的東西變了（Place.repush、Place.onAboutToBeRemoved），它所在的塊排進
-- 延後批次重算分房
function Basement.dirty(x, y, z)
    if isClient() or z ~= Z then return end
    local hit = false
    for _, k in ipairs({ key(x, y), key(x, y - 1), key(x - 1, y) }) do
        if cells[k] then stale[k], hit = true, true end
    end
    if hit then later() end
end

-- 塊 id 在延後批次裡排著的新格子與要重算分房的格子當下做（同一個呼叫裡），只登錄這一塊（別的塊排著的照舊等）。
-- part＝Basement.resplit 算好的 { 房號, 房間數 }，或 false＝它試過分不了（兩種都不再算一次；nil＝要算）；force＝沒有
-- 排著的也做（分法變了）。回 nil＝沒有要做的，否則回登錄成不成功
local function flushBlock(id, part, force)
    local list, dk, sk = {}, {}, {}
    for k, v in pairs(due) do
        if cells[k] == id then
            dk[#dk + 1] = k
            if not bof[k] then list[#list + 1] = v end
        end
    end
    for k in pairs(stale) do
        if cells[k] == id then sk[#sk + 1] = k end
    end
    if #dk + #sk == 0 and not force then return nil end
    for _, k in ipairs(dk) do due[k] = nil end
    for _, k in ipairs(sk) do stale[k] = nil end
    local ok, done = pcall(refresh, { [id] = part == nil or part }, list, { [id] = true })
    if not (ok and done) then print(LOG .. "grow failed: " .. tostring(done)) end
    return ok and done == true
end

-- 伺服器與單機：(x, y, z) 所在那一塊排著的當下做（flushBlock）。按地下室裡的開關或燈時用（Circuits.press）：有市電時開關要
-- 自己或四周 3×3 有一格在房間裡才算有電（IsoLightSwitch.java:415-466 canSwitchLight、isBuildingSquare），還沒登錄的那一塊
-- 沒有房間，按了不會動。這一塊沒有排著的不做事、回 false
function Basement.growNow(x, y, z)
    if isClient() or z ~= Z then return false end
    local id = cells[key(x, y)]
    return id ~= nil and flushBlock(id, nil, false) == true
end

-- 伺服器與單機：自動接線、按沒接燈的牆上開關前（Circuits.autoWire、lampPlaced、press）照現在的牆確認 (x, y, z) 所在那一塊的
-- 分房。原版與別的 MOD 蓋的牆沒有事件、本工具蓋的牆要停手 GROW_QUIET 才分、巡查每 10 遊戲分鐘一次：照舊的分法接線會接到
-- 牆另一邊、寫進線路帳本，之後分好了也不會拔。分法變了當下換（那一塊排著的一起做）；沒變不做事，排著的照舊等延後批次
-- （每裝一個牆上開關就提前登錄的話，專用伺服器每裝一個就重登錄那一棟一次，實機 56–73 ms）。花一次 split。
-- 選用的第四個參數 flush＝true（Circuits.press）：分法沒變、分不了時也把那一塊排著的當下做（同 growNow，不另外再算一次）。
-- 回 false＝那一塊有格子沒載入、分不了，呼叫端不照舊的分法接線；不是本 MOD 地下室的格子回 true
function Basement.resplit(x, y, z, ...)
    local flush = ...
    if isClient() or z ~= Z then return true end
    local id = cells[key(x, y)]
    if not id then return true end
    local room, n = Basement.split(id)
    local changed = room ~= nil and not samePart(blocks[id].room, room, blocks[id].tiles)
    if changed or flush then flushBlock(id, room and { room, n } or false, changed) end
    return room ~= nil
end

-- 伺服器與單機，每 10 遊戲分鐘（BasementLedger 掛 EveryTenMinutes，GameTime.java:617-631；一天 90 分鐘的預設下每 37.5 秒）：
-- 每位玩家 PATROL 格內的塊重算分房。原版木工、別的 MOD 蓋牆在伺服器沒有事件（OnObjectAdded 只在
-- AddItemToMapPacket.processClient 觸發，AddItemToMapPacket.java:59,94），要等到下一次巡查才分。沒有地下室時不做事
Basement.PATROL = 16
function Basement.patrol()
    if isClient() then return end
    local any = false
    for _ in pairs(blocks) do any = true break end
    if not any then return end
    local ok, done = pcall(refresh, nearIds(players(), Basement.PATROL), {})
    if not (ok and done) then print(LOG .. "patrol failed: " .. tostring(done)) end
end

-- 客戶端：伺服器分好的一塊房間（{ { { x, y }, ... }, ... }，每間一組格子；不在集合裡的格子不收）與修訂號 v。格子照本機的塊
-- 分開套用（同步範圍會把一塊裁成幾個本機塊）：本機塊沒記過修訂號、或 v 比它記的大，才換房號、記下 v（較舊與重複的略過）。
-- 分法有變時那一塊登錄過的每一棟標成要重建。訊息裡的格子不再等 block：那一塊等的格子都到了就不再等，還有沒到的從現在起
-- 再等。多人客戶端另照 rooms.lit（{ [i]＝true／false }，沒有＝沒記過；伺服器送的 l）記房間燈 L（同樣照 v 略過較舊的）。
-- 回換過房號的本機塊 { [編號]＝true }（呼叫端交給 registerNear）與 L 變了的那幾間（rooms[i] 那份格子清單的陣列）
function Basement.setRooms(rooms, v)
    local at, out, now = {}, {}, getTimestampMs()
    local lit, flip, changed = isClient() and (rooms.lit or {}), {}, {}
    for i, list in ipairs(rooms) do
        for _, t in ipairs(list) do
            local k = key(t[1], t[2])
            local id = cells[k]
            if id then
                at[id] = at[id] or {}
                at[id][k] = i
            end
        end
    end
    for id, got in pairs(at) do
        local b = blocks[id]
        if not (b.v and b.v >= v) then
            local room = {}
            for k, r in pairs(b.room) do room[k] = r end
            for k, i in pairs(got) do
                room[k] = b.rooms + i
                if lit and roomLit[k] ~= lit[i] then roomLit[k], flip[i] = lit[i], true end
            end
            renumber(id, room, b.rooms + #rooms)
            b.v, out[id] = v, true
        elseif lit and b.v == v then
            -- 同一版（換大區時新快照多涵蓋了這一塊的格子）：分房照舊，L 是同一份真值，新到的格子照樣補上
            for k, i in pairs(got) do
                if roomLit[k] ~= lit[i] then roomLit[k], flip[i] = lit[i], true end
            end
        end
        if b.fresh then
            for k in pairs(got) do b.fresh[k] = nil end
            local left = false
            for _ in pairs(b.fresh) do left = true break end
            if left then b.wait = now else b.fresh, b.wait = nil, nil end
        end
    end
    for i in pairs(flip) do changed[#changed + 1] = rooms[i] end
    return out, changed
end

-- 這格所在的塊、房號（同一塊而且同一個房號才是同一間）、塊的格數；不在集合裡回 nil
function Basement.roomOf(x, y, z)
    local k = z == Z and key(x, y)
    local id = k and cells[k]
    if not id then return nil end
    local b = blocks[id]
    return id, b.room[k], b.n
end

-- 本機每位玩家的畫面高度範圍重算。預防：引擎只在 chunk 載入與玩家換層時重算高度範圍（IsoChunkMap.java:957,233,945），
-- 挖開新的一層之後自己叫一次，樓梯與開關才畫得出來
function Basement.recalcZ()
    local cell = getCell()
    if not cell then return end
    for n = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(n)
        local cm = p and cell:getChunkMap(p:getPlayerNum())
        if cm then cm:calculateZExtentsForChunkMap() end
    end
end

-- ---------------------------------------------------------------- 判斷（兩端同一份）
local UNDER = { top = true, mid = true, bottom = true, dig = true }
local STAIR = { top = true, mid = true, bottom = true }

local function at(c) return { x = c.x, y = c.y, z = c.z } end

-- 外來房間（地圖的地下室、Basement Building 的、別的 MOD 的）在 (x, y) 周圍 3×3 內。getRoomAt 在 chunk 沒載入時也查得到（Basements.java:103-128）
local function foreignRoomNear(grid, x, y)
    for dx = -1, 1 do
        for dy = -1, 1 do
            local def = grid:getRoomAt(x + dx, y + dy, Z)
            if def and not has(x + dx, y + dy, Z) and def:getName() ~= Basement.ROOM then return true end
        end
    end
    return false
end

-- 拖曳預覽的併查集（planned.dig = { parent, size }）：節點是排在前面、可以挖的格子（格鍵，z=-1 的鍵都是負數）和已挖的塊（塊編號，
-- 正整數，第一次碰到時加進去、大小＝塊的格數）；size[根]＝那一群連起來有幾格。Basement.plan 每接受一格併一次，digSize 只看
-- 四鄰的根，一次拖曳的成本和格數成正比
local function root(uf, a)
    local p = uf.parent
    while p[a] ~= a do
        p[a] = p[p[a]]
        a = p[a]
    end
    return a
end

-- (x, y) 那一群的根與格數：已挖的照它的塊（併查集裡有就取根），排在前面的照併查集；都不是回 nil
local function group(uf, x, y)
    local k = key(x, y)
    local id = cells[k]
    local node = id or (uf and uf.parent[k] and k)
    if not node then return nil end
    if uf and uf.parent[node] then
        local r = root(uf, node)
        return r, uf.size[r]
    end
    return id, blocks[id].n
end

-- (x, y) 那一座（已挖的塊或 planned 裡排在前面的格子連成的）有幾格；都不是回 nil。游標標籤寫挖完後的格數
function Basement.sizeAt(planned, x, y)
    local _, n = group(planned and planned.dig, x, y)
    return n
end

-- 預覽接受了一格挖掘（Cursor.preview）：記成排在前面（planned[鍵]），z=-1 的格子併進併查集，和四鄰的已挖塊、排在前面的格子連起來
function Basement.plan(planned, x, y, z)
    planned[Place.key(x, y, z)] = true
    local k = key(x, y)
    if z ~= Z or cells[k] then return end
    local uf = planned.dig
    if not uf then
        uf = { parent = {}, size = {} }
        planned.dig = uf
    end
    if uf.parent[k] then return end
    uf.parent[k], uf.size[k] = k, 1
    for _, d in ipairs(DIRS) do
        local x2, y2 = x + d[1], y + d[2]
        local id = cells[key(x2, y2)]
        if id and not uf.parent[id] then uf.parent[id], uf.size[id] = id, blocks[id].n end
        local o = id or (uf.parent[key(x2, y2)] and key(x2, y2))
        if o then
            local a, b = root(uf, k), root(uf, o)
            if a ~= b then
                if uf.size[a] < uf.size[b] then a, b = b, a end
                uf.parent[b], uf.size[a] = a, uf.size[a] + uf.size[b]
            end
        end
    end
end

-- 「挖這一格」c 挖下去之後那一塊有幾格：c 加上四鄰各群（已挖的塊、預覽時排在前面連得上的格子）不重複的格數。
-- near＝c 的四鄰有已挖的或排在前面的。c 本身在集合裡（帳本有、地板沒有，重挖）時它的塊已經算了它，也算 near
local function digSize(c, planned)
    local uf = planned and planned.dig
    local size, near, seen = 1, false, {}
    if has(c.x, c.y, Z) then
        local r, n = group(uf, c.x, c.y)
        seen[r], size, near = true, n, true
    end
    for _, d in ipairs(DIRS) do
        local r, n = group(uf, c.x + d[1], c.y + d[2])
        if r then
            near = true
            if not seen[r] then seen[r], size = true, size + n end
        end
    end
    return size, near
end

-- 這格已經挖開：在集合裡，而且格子在、有地板。帳本有、地板沒有的（當機時帳本存了、chunk 沒存）照沒挖過，准它重挖
local function dug(x, y)
    if not has(x, y, Z) then return false end
    local sq = getCell():getGridSquare(x, y, Z)
    return sq ~= nil and sq:getFloor() ~= nil
end

-- 挖開 c 會打開它和已挖鄰格之間那條邊：hsq 的 k 邊，osq＝邊的北或西側那格。邊上有東西回那一格：土牆上的附加圖
-- （本工具的牆面疊圖掛在土牆上，土牆拆了跟著消失、不退料），或掛在這條邊上的物件（畫、開關這類帶 attached 旗標的，
-- 牆拆了會懸空；那條邊上有玩家自己的實牆時不拆、不懸空，不算）。不替玩家搬，請他先拿下來
local BACK = { N = F.attachedS, W = F.attachedE }
local function hungAt(hsq, osq, k)
    local objects = hsq and hsq:getObjects()
    local wall, hung = false, nil
    for i = 0, (objects and objects:size() or 0) - 1 do
        local o = objects:get(i)
        local kind = dirtOf(o)
        if kind then
            local list = covers(kind, k) and o:getAttachedAnimSprite()
            for j = 0, (list and list:size() or 0) - 1 do
                local spr = list:get(j):getParentSprite()
                local f = spr and faceOf(spr)
                if not f or f == k then return hsq end
            end
        else
            local p = o:getProperties()
            if p then
                wall = wall or p:has(SOLID[k]) or p:has(F.WallNW)
                if p:has(k == "N" and F.attachedN or F.attachedW) then hung = hsq end
            end
        end
    end
    if wall then return nil end
    if hung then return hung end
    objects = osq and osq:getObjects()
    for i = 0, (objects and objects:size() or 0) - 1 do
        local p = objects:get(i):getProperties()
        if p and p:has(BACK[k]) then return osq end
    end
    return nil
end

-- 入口出口那條邊（sq 的 k 邊）擋路：牆、窗框、柵欄這類佔住那條邊的。門框與門走得過，不算
local EXIT = { N = { F.WallN, F.WallNW, F.WallNTrans, F.WindowN, F.HoppableN, F.TallHoppableN, F.collideN },
    W = { F.WallW, F.WallNW, F.WallWTrans, F.WindowW, F.HoppableW, F.TallHoppableW, F.collideW } }
local DOORWAY = { N = F.DoorWallN, W = F.DoorWallW }
local function exitBlocked(sq, k)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local p = o:getProperties()
        local door = instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor())
        if p and not door and not p:has(DOORWAY[k]) then
            for _, f in ipairs(EXIT[k]) do
                if p:has(f) then return true end
            end
        end
    end
    return false
end

local function pos(sq) return { x = sq:getX(), y = sq:getY(), z = sq:getZ() } end

-- 挖開 c 會不會打通不該通的地方：周圍有外來房間、已挖的鄰格沒有權限（不然在安全屋外緊貼邊界挖一格，兩格之間的土牆
-- 消失就打通進去了）、打開的那條邊上有掛件。回 code, extra 或 nil。直接挖（pre）和收編帳本缺的格子（BasementLedger）
-- 同一套；also＝這一批已經算挖開、還沒進集合的格鍵（Place.key）。選用的第五個參數 checked＝true：外來房間呼叫端查過了
-- （Basement.pre），不再查
function Basement.opens(player, c, preview, also, ...)
    local checked = ...
    if not checked and foreignRoomNear(getWorld():getMetaGrid(), c.x, c.y) then return "DIG_ROOM", at(c) end
    local Check, cell = MinidoracatBuilder.Check, getCell()
    for _, d in ipairs(DIRS) do
        local nx, ny = c.x + d[1], c.y + d[2]
        if has(nx, ny, c.z) or (also and also[Place.key(nx, ny, c.z)]) then
            local nsq = cell:getGridSquare(nx, ny, c.z)
            local code = Check.safehouse(player, { x = nx, y = ny, z = c.z, sq = nsq }, preview, "dismantle")
            if code then return code, { x = nx, y = ny, z = c.z } end
            -- 這條邊在 c 的北、西（鄰格在北、西）時土牆在 c 那格，否則在鄰格
            local csq, south = cell:getGridSquare(c.x, c.y, c.z), d[1] + d[2] > 0
            local hung = hungAt(south and nsq or csq, south and csq or nsq, d[1] ~= 0 and "W" or "N")
            if hung then return "DIG_HUNG", pos(hung) end
        end
    end
    -- 挖開 c 會拆掉東南那格的牆角柱（c 是那個外凸轉角缺的那格）：柱上的疊圖同樣會跟著消失
    local psq = Basement.isCorner(c.x + 1, c.y + 1) and cell:getGridSquare(c.x + 1, c.y + 1, c.z)
    local objects = psq and psq:getObjects()
    for i = 0, (objects and objects:size() or 0) - 1 do
        local o = objects:get(i)
        local list = Basement.isPost(o) and o:getAttachedAnimSprite()
        if list and list:size() > 0 then return "DIG_HUNG", pos(psq) end
    end
    return nil
end

-- Check.item 補格子之前跑（只讀座標與已經存在的格子）：回 code, extra, skip（skip＝加開入口，Check.item 把角色 dig 的
-- 6 格拿掉）。順序就是回報的優先序
function Basement.pre(player, entry, cells, anchor, planned, preview)
    if Basement.bd() then return "DIG_BD" end
    local entrance = false
    for _, c in ipairs(cells) do
        if not inRange(c.x, c.y) then return "BLOCKED", at(c) end
        if STAIR[c.role] then entrance = true end
    end
    -- entry：放的是入口（不是挖一格），拒絕訊息照它說該放哪一層
    if anchor[3] ~= (entrance and 0 or Z) then
        return "DIG_LEVEL", { x = anchor[1], y = anchor[2], z = anchor[3], entry = entrance }
    end
    -- 入口：樓梯三格已經在集合裡幾格（3 而且同一塊＝加開）
    local stairs, inSet, blk, same, top, bottom = 0, 0, nil, true, nil, nil
    for _, c in ipairs(cells) do
        if STAIR[c.role] then
            stairs = stairs + 1
            if c.role == "top" then top = c elseif c.role == "bottom" then bottom = c end
            local id = Basement.blockOf(c.x, c.y, c.z)
            if id then
                inSet = inSet + 1
                if blk and blk ~= id then same = false end
                blk = blk or id
            end
        end
    end
    local skip = entrance and inSet == stairs and same
    -- 加開入口：樓梯底端前面那格也要已經挖開（同一塊），不然下了樓梯面對土牆
    if skip and top and bottom then
        local east = bottom.x ~= top.x -- 樓梯只往南或往東下
        local fx, fy = bottom.x + (east and 1 or 0), bottom.y + (east and 0 or 1)
        -- 那格真的挖開了（格子在、有地板），樓梯底到它那條邊（它的北邊或西邊）走得過
        local fsq = dug(fx, fy) and getCell():getGridSquare(fx, fy, Z)
        if Basement.blockOf(fx, fy, Z) ~= blk or not fsq or exitBlocked(fsq, east and "W" or "N") then
            return "DIG_ENTRY", { x = fx, y = fy, z = Z }
        end
        -- 那格還要通到地下室的別處：照拆入口的走法（Dismantle.reach，不跨實牆、不走樓梯側面；樓梯 3 格當走不進去）
        -- 從那格走得到別的格子，不然下了樓梯出不去，拆最後一座時 Dismantle.entryLeft 也不算它
        local shut = {}
        for _, c in ipairs(cells) do
            if STAIR[c.role] then shut[Place.key(c.x, c.y, Z)] = true end
        end
        local _, reached = MinidoracatBuilder.Dismantle.reach({ fx, fy }, shut)
        if #reached <= 2 then return "DIG_SHUT", { x = fx, y = fy, z = Z } end
    end
    local grid = getWorld():getMetaGrid()
    for _, c in ipairs(cells) do
        if UNDER[c.role] and not (skip and c.role == "dig") and foreignRoomNear(grid, c.x, c.y) then
            return "DIG_ROOM", at(c)
        end
    end
    local dig = {} -- 這次要挖的格子
    if not entrance then
        local c = cells[1]
        if dug(c.x, c.y) then return "DIG_DONE", at(c) end
        local size, near = digSize(c, planned)
        if not near then return "DIG_EDGE", at(c) end
        if size > Basement.MAX then return "DIG_FULL", { max = Basement.MAX, x = c.x, y = c.y, z = c.z } end
        dig[1] = c
    elseif not skip then
        if inSet > 0 then return "DIG_ENTRY", { x = anchor[1], y = anchor[2], z = anchor[3] } end
        -- 新開：9 格都不在集合、四鄰也都不在（要連通請用「挖這一格」，那條路會查權限）
        for _, c in ipairs(cells) do
            if UNDER[c.role] then
                if has(c.x, c.y, c.z) then return "DIG_ROOM", at(c) end
                for _, d in ipairs(DIRS) do
                    if has(c.x + d[1], c.y + d[2], c.z) then return "DIG_ROOM", at(c) end
                end
                dig[#dig + 1] = c
            end
        end
    end
    for _, c in ipairs(dig) do
        local code, extra = Basement.opens(player, c, preview, nil, true) -- 外來房間上面查過了
        if code then return code, extra end
    end
    local cell = getCell()
    local plat
    for _, c in ipairs(cells) do
        if c.role == "platform" then plat = c end
        if c.role == "platform" or c.role == "hole" then
            local sq = cell:getGridSquare(c.x, c.y, c.z)
            if sq then
                local ok, code = Basement.checkCell(sq, c.role, c.spr)
                if not ok then return code, at(c), skip end
            end
        end
    end
    -- 入口的出口（同 Place.lua stairsOk 一般樓梯的兩條）：平台不是樓梯、也不是別組同向樓梯的平台（placeStairs 記的
    -- ConnectedToStairs）；樓梯頂正上方那個洞朝平台的那條邊走得過，不然上了樓梯面對牆。平台在頂片西邊＝往西爬
    if top and plat then
        local west = plat.x ~= top.x
        local psq, hsq = cell:getGridSquare(plat.x, plat.y, plat.z), cell:getGridSquare(top.x, top.y, 0)
        if psq and (psq:HasStairs() or (psq:hasModData() and psq:getModData()["ConnectedToStairs" .. tostring(not west)])) then
            return "BLOCKED", at(plat), skip
        end
        if hsq and exitBlocked(hsq, west and "W" or "N") then return "BLOCKED", pos(hsq), skip end
    end
    return nil, nil, skip
end

-- 樓梯片的種類 → { 沿 x, 沿 y, 離頂片幾格 }（入口樓梯往南下是 N 型、往東下是 W 型，頂、中、底片沿下樓方向排，Entry.cells）
local STEP = { [T.stairsTN] = { 0, 1, 0 }, [T.stairsMN] = { 0, 1, 1 }, [T.stairsBN] = { 0, 1, 2 },
    [T.stairsTW] = { 1, 0, 0 }, [T.stairsMW] = { 1, 0, 1 }, [T.stairsBW] = { 1, 0, 2 } }

-- 地板拆完剩下的泥土片：原版拆解 z ≤ 0 的地板只把圖換成泥土、退了料，人造物件還留在格上（ISMoveableSpriteProps.lua:3730-3750）。
-- 照原本蓋的是什麼認，只看引擎欄位的名稱（記號玩家改得到，不拿來判斷）：原版的是配方名（ISBuildIsoEntity.lua:900），本 MOD 的是
-- 圖名（Place.thumpable）。原本就是泥土地板的（付泥土袋鋪的，DirtFloor）和認不出來的不算
local function bared(o)
    local name = o:isFloor() and o:getName()
    if not name or name == Place.DIRT then return false end
    local info = SpriteConfigManager.GetObjectInfo(name)
    if info then return info:getFaceForSprite(Place.DIRT) == nil end
    local Entry = MinidoracatBuilder.Entry
    return Entry.real(Entry.sprite(name))
end

-- 回填的格子（sq）上可以留著跟著填掉的：本 MOD 挖的泥土地、土牆、牆角柱、入口樓梯的片，都沒掛東西（附加圖、覆蓋帳本的記號）。
-- 泥土地板（含上面 bared 的）例外：別的 MOD 會在載入格子時替它長草（TileOverlays），那種附加圖跟著填掉，不看圖名；只擋玩家
-- 付料貼的（Place.attach 的記號，伺服器再對帳本，記號掉了也不誤刪）
local function fillOk(o, sq)
    local hung = o:hasModData() and o:getModData().builderOverlays
    if type(hung) == "table" then
        for _ in pairs(hung) do return false end
    end
    local list = o:getAttachedAnimSprite()
    local n = list and list:size() or 0
    local spr = o:getSprite()
    local name = spr and spr:getName()
    local p = o:getProperties()
    if name == Place.DIRT and p ~= nil and p:has(F.solidfloor) then
        local Overlays = MinidoracatBuilder.Overlays -- 只有伺服器與單機有
        for i = 0, Overlays and n - 1 or -1 do
            local a = list:get(i):getParentSprite()
            if a and Overlays.get(sq, a:getName()) then return false end
        end
        return not instanceof(o, "IsoThumpable") or bared(o)
    end
    if n > 0 then return false end
    if dirtOf(o) or Basement.isPost(o) then return true end
    -- 樓梯片照圖認之外還要是引擎的樓梯物件、有本 MOD 的記號：同圖的原版木樓梯拆除不收（Dismantle.plan 的 foreign），會拆到一半留下來
    if MinidoracatBuilder.Entry.digStair(name) then
        return instanceof(o, "IsoThumpable") and o:isStairsObject() and o:hasModData() and o:getModData().builderEntry ~= nil
    end
    return false
end

-- 回填那格的東、南、東南鄰格上，填了之後會被拆掉的土牆、牆角柱掛著東西：蓋住 k 邊（"W"／"N"；false＝只看牆角柱）的土牆
-- 掛在那一面（或認不出哪一面）的附加圖，或牆角柱上的附加圖。回 true＝有
local function fillHung(sq, k)
    local objects = sq and sq:getObjects()
    for i = 0, (objects and objects:size() or 0) - 1 do
        local o = objects:get(i)
        local kind = dirtOf(o)
        local list = (Basement.isPost(o) or (kind and k and covers(kind, k))) and o:getAttachedAnimSprite()
        for j = 0, (list and list:size() or 0) - 1 do
            local spr = list:get(j):getParentSprite()
            local f = spr and faceOf(spr)
            if not kind or not f or f == k then return true end
        end
    end
    return false
end

-- 回填（Entry.DIG_FILL）：Check.item 補格子之前跑。cells＝{ 這一格 }；這格有入口樓梯的片時，整組另外兩格（角色 fill，圖同這一格）
-- 補進 cells 與 sprites（只填一片會留下半截樓梯）。只准填本 MOD 挖的格子（集合裡的）、那一塊整塊載入（要算填了會不會切斷）、
-- 要填的是入口樓梯時和拆這座同一套（Dismantle.trapCheck：它通到的範圍裡沒有別座走得出去的入口、又有活著的玩家，回 LAST_STAIR；
-- 平台被擋、走不出去的那座也算，whole 也查）、填完還走得到樓梯的格子照樣走得到（兩組起點各查一次：塊裡走得出去的入口
-- Dismantle.isEntry，與塊裡三片齊全的樓梯 Dismantle.isStair；照入口的走法 Dismantle.reach 走：不跨實牆、不走樓梯側面；一區最後一座樓梯只有它走得到
-- 的範圍只剩這座樓梯時才填得掉，不然 FILL_CUT）、格上沒有人與東西、只剩本 MOD 挖出來的（fillOk）、會跟著拆掉的土牆與柱上沒掛東西
-- （這格自己的土牆都會拆掉，fillOk 已經擋）、有拆除權限（安全屋只查要填的格子本身，和 Basement.opens 查已挖鄰格不同：回填後
-- fixAround 改到的東、南、東南鄰格的土牆與柱其實是被填格自己的邊與角（牆記在格子的北、西邊），只封不開，不必查鄰格權限）。
-- 回 code, extra 或 nil。順序就是回報的優先序：
-- 安全屋排在切斷之前（別人安全屋底下整片都不能動，先說切斷會讓人改填遠的格子、再被安全屋擋）；關人（LAST_STAIR）排在
-- 切斷之前，和拆同一座的拒絕碼一樣、說得出要等人上來。
-- planned＝游標預覽同一次拖曳前面可填的格子（Cursor.preview 照格鍵記）：算成已經填掉。cells[1] 點在洞上的已經由
-- Basement.fillHole 改成正下方那片（Check.item 量距離之前）。whole＝右鍵「回填整座」的客戶端預覽（Check.item 的 opts.whole，
-- Menu.fillAll 每次點一張空表、整批錨點共用；伺服器不帶）：整座照 Basement.fillOrder 由遠到近填，每一步都不會切斷剩下的，
-- 所以不判 FILL_CUT；整塊載入的掃描記在 whole[塊]，每塊只掃一次。memo＝Check.item 的 opts.memo（只有客戶端預覽，一次
-- Cursor.preview 一張表）：沒帶 whole 時整塊載入的掃描、塊裡的樓梯頂片與走得出去的入口、每格走得過去的鄰格（Dismantle.reach 的 pass）
-- 記在 memo.fill，同一次預覽只算一次；照 memo 既有的假設（這一次預覽期間世界不變），過時了也只影響預覽，伺服器 complete
-- 不帶、照樣現算。其他照逐格查
function Basement.fillPre(player, list, sprites, preview, ...)
    local planned, whole, memo = ...
    local c, cell = list[1], getCell()
    local Entry = MinidoracatBuilder.Entry
    local none = {}
    local gone = planned or none -- 格鍵 key(x, y) 就是 Place.key(x, y, -1)，和 planned 同一種鍵
    if c.z ~= Z or not has(c.x, c.y, Z) or gone[key(c.x, c.y)] then return "FILL_NONE", at(c) end
    local b = blocks[cells[key(c.x, c.y)]]
    local fm = memo and memo.fill
    if memo and not fm then
        fm = { loaded = {}, starts = {}, pass = {} }
        memo.fill = fm
    end
    local seenLoad = whole or (fm and fm.loaded)
    local loaded = seenLoad and seenLoad[b]
    if loaded == nil then
        loaded = true
        for _, t in pairs(b.tiles) do
            if not cell:getGridSquare(t[1], t[2], Z) then
                loaded = false
                break
            end
        end
        if seenLoad then seenLoad[b] = loaded end
    end
    if not loaded then return "PART_UNLOADED", at(c) end
    local piece = Entry.digStairOn(cell:getGridSquare(c.x, c.y, Z))
    local s = piece and STEP[piece:getSprite():getType()]
    local x0, y0 -- 入口樓梯的頂片
    if s then
        x0, y0 = c.x - s[1] * s[3], c.y - s[2] * s[3]
        for i = 0, 2 do
            local x, y = x0 + s[1] * i, y0 + s[2] * i
            if (x ~= c.x or y ~= c.y) and b.tiles[key(x, y)] then
                list[#list + 1], sprites[#sprites + 1] = { x = x, y = y, z = Z, spr = c.spr, role = "fill" }, c.spr
            elseif (x ~= c.x or y ~= c.y) and Entry.digStairOn(cell:getGridSquare(x, y, Z)) then
                -- 同一組的片不在集合裡（帳本和世界對不上）：照樣填會連它一起拆掉、帳本卻沒動，不填
                return "FILL_NONE", at({ x = x, y = y, z = Z })
            end
        end
    end
    local Check = MinidoracatBuilder.Check
    for _, f in ipairs(list) do
        local code = Check.safehouse(player, { x = f.x, y = f.y, z = Z, sq = cell:getGridSquare(f.x, f.y, Z) }, preview, "dismantle")
        if code then return code, at(f) end
    end
    -- 入口樓梯：和拆這座同一套判斷（Dismantle.trapCheck）：填掉後它通到的範圍裡沒有別座走得出去的入口、又有活著的玩家，
    -- 不填（whole 也查：整座照順序填，最後填的就是入口）
    if x0 then
        local others, under = MinidoracatBuilder.Dismantle.trapCheck(x0, y0, gone, fm and fm.pass)
        if others == 0 and under then return "LAST_STAIR", at(c) end
    end
    -- 切斷判斷查兩組起點，任一組「填前走得到、填後走不到」的格子就不填（FILL_CUT）：(a) 塊裡走得出去的入口（Dismantle.isEntry）；
    -- (b) 塊裡三片齊全的樓梯（Dismantle.isStair；不論走不走得出去：平台被擋、洞被蓋的那座，擋住的東西移開就又能用，不能先把人和
    -- 它切開；缺片的殘梯不算，不然通道另一側只剩一片頂片也當成還有樓梯，或為一座不存在的樓梯擋普通格）。只看 (b)
    -- 的話，同一區一座能用、一座不能用時，切掉通往能用那座的路會被放行，所以 (a) 照查。兩組一樣（常態）只算一次
    if not whole then
        local D = MinidoracatBuilder.Dismantle
        local st = fm and fm.starts[b]
        if not st then
            st = { entries = {}, tops = {} }
            for k, t in pairs(b.tiles) do
                if D.isStair(cell, t[1], t[2]) ~= nil then
                    st.tops[#st.tops + 1] = k
                    if D.isEntry(cell, t[1], t[2]) then st.entries[#st.entries + 1] = k end
                end
            end
            if fm then fm.starts[b] = st end
        end
        local fill = {}
        for _, f in ipairs(list) do fill[key(f.x, f.y)] = true end
        local function reach(from, skip)
            local starts, shut = {}, {}
            for k in pairs(gone) do shut[k] = true end
            for k in pairs(skip) do shut[k] = true end
            for _, k in ipairs(from) do
                if not shut[k] then
                    local t = b.tiles[k]
                    starts[#starts + 1], starts[#starts + 2] = t[1], t[2]
                end
            end
            return (D.reach(starts, shut, fm and fm.pass))
        end
        local function cut(from)
            local after = reach(from, fill)
            for k in pairs(reach(from, none)) do
                if not fill[k] and not after[k] then return true end
            end
            return false
        end
        if cut(st.entries) or (#st.tops > #st.entries and cut(st.tops)) then return "FILL_CUT", at(c) end
    end
    for _, f in ipairs(list) do
        local sq = cell:getGridSquare(f.x, f.y, Z)
        if sq:isVehicleIntersecting() or Check.occupied(sq, preview and player or nil) then return "OCCUPIED", at(f) end
        if Entry.digStairOn(sq) then -- 樓梯正上方的洞要補泥土地：沒載入不填、洞口有人或車不填（agy 第二意見 3-1、3-2）
            local up = cell:getGridSquare(f.x, f.y, 0)
            if not up then return "PART_UNLOADED", at(f) end
            if up:isVehicleIntersecting() or Check.occupied(up, preview and player or nil) then return "OCCUPIED", at(f) end
        end
        if sq:getWorldObjects():size() > 0 or not sq:getStaticMovingObjects():isEmpty() then return "FILL_CLEAR", at(f) end
        local objects = sq:getObjects()
        for i = 0, objects:size() - 1 do
            if not fillOk(objects:get(i), sq) then return "FILL_CLEAR", at(f) end
        end
        if fillHung(cell:getGridSquare(f.x + 1, f.y, Z), "W") or fillHung(cell:getGridSquare(f.x, f.y + 1, Z), "N")
            or fillHung(cell:getGridSquare(f.x + 1, f.y + 1, Z), false) then
            return "FILL_CLEAR", at(f)
        end
    end
    return nil
end

-- 回填 (x, y) 這一格實際會填掉的格子（入口樓梯同一組還在集合裡的一起填，同 fillPre）：{ { x, y }, ... }，它自己在最前面
function Basement.fillTiles(x, y)
    local out, id = { { x, y } }, cells[key(x, y)]
    local piece = id and MinidoracatBuilder.Entry.digStairOn(getCell():getGridSquare(x, y, Z))
    local s = piece and STEP[piece:getSprite():getType()]
    for i = 0, s and 2 or -1 do
        local tx, ty = x + s[1] * (i - s[3]), y + s[2] * (i - s[3])
        if i ~= s[3] and blocks[id].tiles[key(tx, ty)] then out[#out + 1] = { tx, ty } end
    end
    return out
end

-- 回填的順序（游標拖一片、右鍵回填整座、收回剛挖的共用）：離樓梯遠的先填（先填近的會切斷遠的，fillPre 回 FILL_CUT）；同一組樓梯
-- 只留一個錨點（fillPre 整組一起填），有頂片就留頂片（填入口的站位照頂片旁的平台找，Client 的 fillStand；留中、底片時入口兩旁
-- 貼著別的東西就找不到）。缺片的殘梯在 fillPre 照同組還留在集合裡的格子整組填，所以這三格也併成同一個單位排。
-- 步數照 fillPre 同一套走法（Dismantle.reach，不跨實牆）算，fillPre 的兩組起點各算一份：
-- da 從塊裡走得出去的入口（Dismantle.isEntry）出發，db 從塊裡三片齊全的樓梯（Dismantle.isStair，缺片的殘梯不算）的頂片出發。
-- reach 的每條邊兩個方向一樣，所以塊會分成互不連通的幾區，每一區只有三種：(1) 連樓梯都走不到（db 沒有）：最先填；(2) 有樓梯、
-- 沒有走得出去的入口（da 沒有、db 有）：照 db
-- 由遠到近；(3) 有走得出去的入口：照 da 由遠到近（原本的規則），走得出去的入口樓梯最後。
-- 每一步都不會切斷（fillPre 帶 whole 時靠這一點略過切斷判斷）：照步數由遠到近填時，剩下的每一格都有一條步數逐格減一、走到起點的
-- 路，路上只有步數更小、還沒填的格子，所以填掉這格後剩下的格子照樣走得到起點。(3) 區的起點是走得出去的入口，它們也是頂片，所以
-- (a)、(b) 兩組起點都還走得到；(2) 區沒有 (a) 的起點，(b) 照 db 同理；各區互不連通，填一區不影響另一區。完整樓梯三片是一條死路
-- （頂片、中片只通同一組的片，底片只多通前面那格），殘梯缺片時中段可能連著更遠的格子；取群組內最小步數（最靠近起點那片）排，
-- 讓比它遠的格子先填完再整組填掉，走得出去的入口照舊排最後（-1）。已知極端：組內各格彼此走不通（中片位置已單獨回填、兩端
-- 各靠一條走道）時，取最小步數會讓通往另一端的唯一走道先填，整座預覽照過、伺服器逐格填到那格回 FILL_CUT 停下（已填的本來就要填，
-- 再拖一次那組就能填完；open-issues「樓梯缺片時 fillOrder」）。不在集合裡的照原順序放最後（預覽標
-- FILL_NONE）。錨點 { x, y, z, ... } 的 z 是 0（點在洞上）照正下方那格算。回新陣列，錨點本身不複製。照步數分桶排，同一桶照原順序
-- （不用 table.sort：Kahlua 的是遞迴快排，大陣列會溢位）
function Basement.fillOrder(list)
    local cell, Entry, D = getCell(), MinidoracatBuilder.Entry, MinidoracatBuilder.Dismantle
    local stepsA, stepsB, groups, out = {}, {}, {}, {}
    local zones = { [2] = { top = -1 }, [3] = { top = -2 } } -- (2)、(3) 區各一份 { [步數] = 錨點陣列, top = 最大步數 }
    local CUT = {} -- (1) 區：放最前面
    local function stepsOf(b)
        if stepsA[b] then return stepsA[b], stepsB[b] end
        local sa, sb = {}, {}
        for _, t in pairs(b.tiles) do
            if D.isStair(cell, t[1], t[2]) ~= nil then
                sb[#sb + 1], sb[#sb + 2] = t[1], t[2]
                if D.isEntry(cell, t[1], t[2]) then sa[#sa + 1], sa[#sa + 2] = t[1], t[2] end
            end
        end
        local da = D.reach(sa, nil) -- 鍵 Place.key(x, y, -1) 就是這裡的 key(x, y)
        local db = #sb > #sa and D.reach(sb, nil) or da
        stepsA[b], stepsB[b] = da, db
        return da, db
    end
    -- 鍵 ks 的格子（一組樓梯取最靠近起點那片：殘梯缺片時比它遠的側格才能先填）在哪一區、步數：da 有就是 (3) 區，不然 db 有是 (2) 區，都沒有 CUT
    local function place(b, ks)
        local da, db = stepsOf(b)
        for zi, d in ipairs({ [1] = da, [2] = db }) do
            local r
            for _, k in ipairs(ks) do
                local v = d[k]
                if v and (not r or v < r) then r = v end
            end
            if r then return zones[zi == 1 and 3 or 2], r end
        end
        return nil, nil
    end
    -- 放進 zone 的第 r 桶（zone 是 nil：CUT），回放進去的那個陣列
    local function put(zone, r, a)
        local list1 = CUT
        if zone then
            zone[r] = zone[r] or {}
            list1 = zone[r]
            if r > zone.top then zone.top = r end
        end
        list1[#list1 + 1] = a
        return list1
    end
    -- 第一遍先認出每組樓梯（含缺片位置，照 fillPre 認在集合裡的同組格），第二遍才照輸入順序入桶
    local owner = {}
    for _, a in ipairs(list) do
        local k = key(a[1], a[2])
        local id = (a[3] == Z or a[3] == 0) and cells[k]
        if id then
            local piece = Entry.digStairOn(cell:getGridSquare(a[1], a[2], Z))
            local s = piece and STEP[piece:getSprite():getType()]
            if s then
                local gx, gy = a[1] - s[1] * s[3], a[2] - s[2] * s[3]
                local g = key(gx, gy)
                local grp = groups[g]
                if not grp then
                    local b, ks = blocks[id], {}
                    for i = 0, 2 do
                        local tk = key(gx + s[1] * i, gy + s[2] * i)
                        if b.tiles[tk] then
                            ks[#ks + 1] = tk
                            if not owner[tk] then owner[tk] = g end
                        end
                    end
                    grp = { a = a, top = s[3] == 0, gx = gx, gy = gy, b = b, ks = ks }
                    groups[g] = grp
                elseif s[3] == 0 and not grp.top then -- 先遇到中、底片：換成頂片（代表一定是有樓梯片的那格）
                    grp.a, grp.top = a, true
                end
            end
        end
    end
    for _, a in ipairs(list) do
        local k = key(a[1], a[2])
        local id = (a[3] == Z or a[3] == 0) and cells[k]
        if not id then
            put(zones[3], -2, a)
        else
            local g = owner[k]
            if g then
                local grp = groups[g]
                if not grp.done then
                    grp.done = true
                    local zone, r = zones[3], -1
                    if not D.isEntry(cell, grp.gx, grp.gy) then
                        zone, r = place(grp.b, grp.ks)
                    end
                    put(zone, r, grp.a)
                end
            else
                local zone, r = place(blocks[id], { k })
                put(zone, r, a)
            end
        end
    end
    for _, a in ipairs(CUT) do out[#out + 1] = a end
    for zi = 2, 3 do
        local zone = zones[zi]
        for r = zone.top, zi == 2 and 0 or -2, -1 do
            for _, a in ipairs(zone[r] or {}) do out[#out + 1] = a end
        end
    end
    return out
end

-- 回填點在入口的洞上（z=0，游標只能往上換層，站在平台上填入口就是點洞）：改成正下方那片樓梯（c.z＝-1）。Check.item 量距離、
-- 樓層差之前改（不然站二樓也構得到），Entry.duration 同一條。c＝{ x, y, z }
function Basement.fillHole(c)
    if c.z == 0 and MinidoracatBuilder.Entry.digStairOn(getCell():getGridSquare(c.x, c.y, Z)) then c.z = Z end
end

-- (x, y, z) 那一座的格子 { [鍵]＝{ x, y } }：z＝-1 是集合裡的格子，z＝0 是入口的洞（正下方有樓梯片）。都不是回 nil（右鍵回填整座）
function Basement.tilesAt(x, y, z)
    if z == 0 and not MinidoracatBuilder.Entry.digStairOn(getCell():getGridSquare(x, y, Z)) then return nil end
    local id = (z == Z or z == 0) and cells[key(x, y)]
    return id and blocks[id].tiles or nil
end

-- 洞那格上可以跟著拆或留著的：地板（不是水面）、草與可移除的植物、格邊的牆與牆上的掛件。開洞會拆的那幾種（openHole）
-- 另外不收：多格的一組（引擎整組拆，連沒驗過的格子，IsoGridSquare.java:5929-5960、IsoObjectUtils.isObjectMultiSquare）、
-- 掛著本工具地面覆蓋的地板（拆了覆蓋和它的退料跟著不見，同水面 waterOk）；地毯是能搬的家具，也不收
local function holeOk(o)
    local p = o:getProperties()
    if not p then return false end
    local tex = o:getTextureName()
    if Place.isRug(tex, p) then return false end
    if p:has(F.solidfloor) then
        if p:has(F.water) or p:has(F.taintedWater) then return false end
    elseif not (p:has(F.canBeRemoved) or (p:has(F.vegitation) and o:getType() ~= T.tree)
        or (tex and tex:find("blends_grassoverlays", 1, true))) then
        return p:has(F.WallN) or p:has(F.WallW) or p:has(F.WallNW) or p:has(F.WallSE) or p:has(F.attachedN)
            or p:has(F.attachedW)
    end
    -- 引擎整組拆的條件（同 IsoObjectUtils.isObjectMultiSquare，那個類別沒開放給 Lua）：雙開門、車庫門、SpriteConfig 多格、sprite grid
    if IsoDoor.getDoubleDoorIndex(o) ~= -1 or IsoDoor.getGarageDoorIndex(o) ~= -1 then return false end
    local cfg = o:getSpriteConfig()
    if cfg and cfg:isValidMultiSquare() then return false end
    local spr = o:getSprite()
    if spr and spr:getSpriteGrid() then return false end
    local hung = o:hasModData() and o:getModData().builderOverlays
    if type(hung) == "table" then
        for _ in pairs(hung) do return false end
    end
    return true
end

-- 鋪泥土的 addFloor 會拆的那幾類（照引擎原樣：名稱 floors_rugs 開頭的不拆），伺服器上整組拆：未鋪地的格子上有就不挖
local function floorEats(o)
    local p = o:getProperties()
    if not p then return false end
    local tex = o:getTextureName() or ""
    if tex:find("floors_rugs", 1, true) == 1 then return false end
    return p:has(F.solidfloor) or p:has(F.noStart) or p:has(F.taintedWater)
        or (p:has(F.vegitation) and o:getType() ~= T.tree) or tex:find("blends_grassoverlays", 1, true) == 1
end

-- Place.check 的 dig 分支：回 true，或 false 與原因碼
function Basement.checkCell(sq, role, spr)
    if role == "fill" then return true end -- 回填照 fillPre
    if (role == "dig" or STAIR[role]) and sq and not sq:getFloor() then
        local objects = sq:getObjects()
        for i = 0, objects:size() - 1 do
            if floorEats(objects:get(i)) then return false, "BLOCKED" end
        end
    end
    if role == "dig" then return true end -- 已經有地板也過（帳本缺的格子挖了就重新記）
    if role == "platform" then
        if not sq:getFloor() or sq:isSolid() or sq:isSolidTrans() then return false, "BLOCKED" end
        return true
    end
    if role == "hole" then
        if sq:isVehicleIntersecting() or not sq:getMovingObjects():isEmpty() then return false, "OCCUPIED" end
        if sq:HasStairs() or sq:getWorldObjects():size() > 0 or not sq:getStaticMovingObjects():isEmpty() then
            return false, "DIG_CLEAR"
        end
        local objects = sq:getObjects()
        for i = 0, objects:size() - 1 do
            if not holeOk(objects:get(i)) then return false, "DIG_CLEAR" end
        end
        return true
    end
    if STAIR[role] then
        if sq:HasStairs() or sq:isSolid() or sq:isSolidTrans() then return false, "BLOCKED" end
        if not sq:getMovingObjects():isEmpty() then return false, "OCCUPIED" end
        return true
    end
    return false, "BLOCKED"
end

return Basement
