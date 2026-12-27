-- 放置：補格子、每格能不能放、依種類建立物件並同步。
-- 兩端共用：伺服器（單機在本機）放置；客戶端只用 Place.check 給游標預覽（Check.item 的 preview 不補格子，只查已有的格子）。
-- 通則：建好物件、設完屬性，才 AddSpecialObject（引擎自己更新室內判定與碰撞），再 transmit 一次。
-- 客戶端收到 AddItemToMap 不會去重，送兩次就變兩個（IsoObject.java:4419-4460）。
require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Cost"

local Entry, Rules, Cost = MinidoracatBuilder.Entry, MinidoracatBuilder.Rules, MinidoracatBuilder.Cost
local Place = MinidoracatBuilder.Place or {}
MinidoracatBuilder.Place = Place

local F, T = IsoFlagType, IsoObjectType
local NS, EW = GridSquareEdgeFacingDirection.NORTH_SOUTH, GridSquareEdgeFacingDirection.EAST_WEST

-- 格子不存在時補建（原版 ISBuildIsoEntity.lua:526-538）；chunk 沒載入時建不出來（IsoCell.java:4336-4361）
function Place.square(x, y, z)
    local cell = getCell()
    local sq = cell:getGridSquare(x, y, z)
    if not sq and getWorld():isValidSquare(x, y, z) then sq = cell:createNewGridSquare(x, y, z, true) end
    if sq then sq:EnsureSurroundNotNull() end
    return sq
end

-- 同一張圖不重複放（buildRecipeCode.lua:351-359）。有限水放的本 MOD 水井圖（Place.wellName）和原版那張算同一張
local function hasSprite(sq, name)
    local alt = Rules.wellFinite(name)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local spr = objects:get(i):getSprite()
        local s = spr and spr:getName()
        if s and (s == name or s == alt) then return true end
    end
    return false
end

-- 農作物上不蓋地板（同處，農作物有 Lua 行為）
local function hasCrop(sq)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local spr = objects:get(i):getSprite()
        local s = spr and spr:getName()
        if s and s:sub(1, 18) == "vegetation_farming" then return true end
    end
    return false
end

-- 格子有這個屬性（旗標或字串鍵）。skip＝要被原地替換掉的那件（Check.item 的 info.replace）：格子的屬性是各物件屬性的
-- 聯集（IsoGridSquare.RecalcProperties，IsoGridSquare.java:7250-7264），所以有 skip 時逐件看、跳過它。
-- dirt＝也不算的物件清單（地下室 MOD 的外邊土牆，見 basement）
local function has(sq, k, skip, ...)
    local dirt = ...
    if not sq:has(k) then return false end
    if not skip and not dirt then return true end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local out = o == skip
        for j = 1, dirt and #dirt or 0 do out = out or o == dirt[j] end
        if not out then
            local p = o:getProperties()
            if p and p:has(k) then return true end
        end
    end
    return false
end

-- obj 的附加圖（地圖的地面、牆面疊圖，本 MOD 掛的地面覆蓋與牆面疊圖）裡最後一張叫 name 的位置（0 起算），沒有回 nil
local function attachedAt(obj, name)
    local list = obj and obj:getAttachedAnimSprite()
    for i = (list and list:size() or 0) - 1, 0, -1 do
        local spr = list:get(i):getParentSprite()
        if spr and spr:getName() == name then return i end
    end
    return nil
end
Place.attachedAt = attachedAt

-- 一個物件存檔與同步只帶前 255 張附加圖（IsoObject.java:1376、4630-4635；張數只用 1 byte），再多就會消失
local MAX_ATTACHED = 255
local function attachedCount(obj)
    local list = obj and obj:getAttachedAnimSprite()
    return list and list:size() or 0
end

-- 牆面疊圖的宿主只認佔住那條邊的東西（和下面 edgeTaken 同一組鍵）：getWall 只看 cutN／cutW，會找到只帶 cutN 的裝飾片
-- （wallOverlay 種類）或那條邊沒牆時獨立放的牆面疊圖本身。那條邊之後還能蓋牆，新牆插在地板後、它前面，宿主就換人，掛在它
-- 身上的圖再也找不到。這類照同一條件往後找，找不到就照舊建獨立物件
local EDGE_KEYS = {
    N = { F.WallN, F.WallNTrans, F.WallNW, F.collideN, F.DoorWallN, "DoorWallNTrans", F.WindowN, F.HoppableN, F.TallHoppableN },
    W = { F.WallW, F.WallWTrans, F.WallNW, F.collideW, F.DoorWallW, "DoorWallWTrans", F.WindowW, F.HoppableW, F.TallHoppableW },
}
local function holdsEdge(p, edge)
    if p:has(F.WallOverlay) then return false end
    if edge == "SE" then return p:has(F.WallSE) end
    for _, k in ipairs(EDGE_KEYS[edge]) do
        if p:has(k) then return true end
    end
    return false
end
local function realWall(sq, o, edge)
    if not o then return nil end
    local p = o:getProperties()
    if p and holdsEdge(p, edge) then return o end
    local objects, cut = sq:getObjects(), edge == "N" and F.cutN or F.cutW
    for i = 0, objects:size() - 1 do
        local x = objects:get(i)
        local q = x:getProperties()
        if q and holdsEdge(q, edge) and (edge == "SE" or (q:has(cut) and not q:has(F.WallSE))) then return x end
    end
    return nil
end

-- 牆面疊圖（Rules.onWall）掛在哪一件上，照地圖讀檔（CellLoader.java:201-251）：SE 是牆角柱（getWallSE）；N／W 是那條邊的
-- 牆（getWall：帶 cutN／cutW、不是牆角柱的第一件，門框、窗框也算，IsoGridSquare.java:4590-4599；再過 realWall）。getWall
-- 本身是 nil 時才查那條邊的窗（要帶同方向的 WindowN／W），再沒有是同方向的車庫門（:4623-4636），和地圖一樣；getWall 找到
-- 的被 realWall 拒掉時不往窗、車庫門找。都沒有回 nil：照舊建獨立物件（地圖同一條退路）
function Place.wallAt(sq, edge)
    if edge == "SE" then return realWall(sq, sq:getWallSE(), edge) end
    local north = edge == "N"
    local w = sq:getWall(north)
    if w then return realWall(sq, w, edge) end
    local o = sq:getWindow(north and NS or EW)
    local p = o and o:getProperties()
    if o and not (p and p:has(north and F.WindowN or F.WindowW)) then o = nil end
    return o or sq:getGarageDoor(north)
end
-- 這條邊有沒有牆擋著（支撐、樓梯出口用）：getWall 只認 sprite 的 cutN／cutW 欄位（IsoGridSquare.java:4590-4599），tiledef
-- 只寫 windowN/W 的牆型窗（整面玻璃）沒有（IsoWindow.java:83-104 只設屬性旗標），單獨佔邊時改看那條邊的窗
function Place.wallOn(sq, north)
    return sq:getWall(north) or sq:getWindow(north and NS or EW)
end
Place.EDGES = { "N", "W", "SE" }

-- 樓上那條邊真的有牆、框、窗或柵欄（照座標查，格子不必存在；裝飾片不算，見 holdsEdge）。edge＝"SE" 是牆角柱
-- （這一段的函式掛在 Place 上：這個檔案的 local 已到 190 個的預算）
function Place.edgeOn(x, y, z, edge)
    local sq = getCell():getGridSquare(x, y, z)
    if not sq then return false end
    if Place.wallAt(sq, edge) then return true end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local p = objects:get(i):getProperties()
        if p and holdsEdge(p, edge) then return true end -- 柵欄多半沒有 cut，wallAt 找不到
    end
    return false
end

-- 兩面牆在這格的西北角交會：房子的東南角外側，西鄰格有北牆、北鄰格有西牆（原版補牆角柱的同一個位置，ISBuildUtil.lua:57-102）
function Place.cornerAt(x, y, z)
    local cell = getCell()
    local w, n = cell:getGridSquare(x - 1, y, z), cell:getGridSquare(x, y - 1, z)
    return w ~= nil and n ~= nil and Place.wallAt(w, "N") ~= nil and Place.wallAt(n, "W") ~= nil
end

-- 固定的貼牆裝飾（Rules.trim）在樓上沒有地板的格子上，要貼的那一邊真的有牆、窗或柵欄就放得下（使用者 2026-12-24，卡 #606；
-- 二樓以上的外牆外側，地圖上的房子都是這樣）。回那條邊："N"、"W" 是這格的；"S"、"E" 是南鄰格的北邊、東鄰格的西邊；"SE" 是
-- 房子的東南角（這格的西北角，牆角柱的位置）；"NW" 是房子的西北角（東南鄰格的北、西邊）。其他（一樓、有地板、那一邊什麼都
-- 沒有）回 nil：照舊要地板。照座標查、不要這格存在。
-- 旗標照圖塊的 attached 屬性，兩個都帶的兩邊都要有。牆角的：WallOverlay＋attachedE 與 attachedSE 是貼在牆角柱上的一條直線
-- （attachedE 的也有直接貼在牆頭的）；沒有 WallOverlay 的 attachedNW 圍在房子東南角外面，attachedSE 圍在西北角外面
Place.TRIM = { { F.attachedN, 0, 0, "N", "N" }, { F.attachedW, 0, 0, "W", "W" }, { F.attachedS, 0, 1, "N", "S" },
    { F.attachedE, 1, 0, "W", "E" } }
Place.LINE = { "SE", "N", "W" } -- 牆角的線條先認牆角柱（trimSide 與 lineHost 同一個順序）
function Place.trimSide(kind, spr, x, y, z)
    if z <= 0 or not Rules.trim(kind, spr) then return nil end
    local sq = getCell():getGridSquare(x, y, z)
    if sq and sq:getFloor() then return nil end
    local p = spr:getProperties()
    local line, edgeOn = p:has(F.WallOverlay), Place.edgeOn
    if p:has(F.attachedSE) then
        if line then return edgeOn(x, y, z, "SE") and "SE" or nil end
        return edgeOn(x + 1, y + 1, z, "N") and edgeOn(x + 1, y + 1, z, "W") and "NW" or nil
    end
    if p:has(F.attachedNW) then
        if Place.cornerAt(x, y, z) then return "SE" end
        return edgeOn(x, y, z, "N") and edgeOn(x, y, z, "W") and "W" or nil
    end
    if line and p:has(F.attachedE) then
        -- 掛得到牆的回它掛的（要掛的）那一件的邊：掛在牆頭時只有那面牆的兩側碰得到，不是牆角的四格。
        -- 已經獨立放著的（靠沒有 cut 的欄杆、先鋪地板放的）不會掛，之後加的牆不算它的，照下面找
        local host, side = nil, nil
        if sq and not hasSprite(sq, spr:getName()) then host, side = Place.lineHost(sq, spr, kind) end
        if host then return side end
        for _, e in ipairs(Place.LINE) do
            if edgeOn(x, y, z, e) then return e end
        end
        return nil
    end
    local side
    for _, t in ipairs(Place.TRIM) do
        if p:has(t[1]) then
            if not edgeOn(x + t[2], y + t[3], z, t[4]) then return nil end
            side = side or t[5]
        end
    end
    return side
end

-- 在一條格邊上動手的：佔格邊的種類（Entry.EDGE）、貼在北／西邊上的（Rules.wallSide）與樓上外牆外側的裝飾（Place.trimSide）。
-- 回那條邊（同 trimSide），其他回 nil。這些從那條邊的任一側都能動手：客戶端站在那條邊的任一側（Client 的 walkNear），
-- 伺服器見 Place.nearSide
function Place.edgeSide(kind, spr, x, y, z)
    if kind == "post" then return "SE" end
    if Entry.EDGE[kind] then return Entry.north(kind, spr) and "N" or "W" end
    return Rules.wallSide(kind, spr) or Place.trimSide(kind, spr, x, y, z)
end

-- 伺服器怎麼查走不走得到（Check.near 的 edge；距離、樓層差、安全屋照查）：佔格邊的與牆面疊圖不查，回 true；樓上外牆外側的
-- 裝飾只免掉要貼的那一面牆，回那條邊；其他回 nil，要走得到那一格
function Place.nearSide(kind, spr, x, y, z)
    if Entry.EDGE[kind] or Rules.wallSide(kind, spr) then return true end
    return Place.trimSide(kind, spr, x, y, z)
end

-- 牆角的線條（WallOverlay＋attachedE，例 walls_detailing_01_12）：地圖讀檔掛到那格帶 cut 的那一件（CellLoader.java:236-243），
-- 獨立放會和柱子的深度打架。只在樓上沒有地板的格子照做，先找牆角柱；已經掛著的之後鋪了地板也認得。一般樓層照舊建獨立物件：
-- 不動既有的外觀與存檔（所以不寫進 Rules.onWall，Place.migrate 也不會改掛）
function Place.lineHost(sq, spr, kind)
    local p = spr:getProperties()
    if sq:getZ() <= 0 or not p:has(F.WallOverlay) or not p:has(F.attachedE) or not Rules.trim(kind, spr) then return nil, nil end
    local host, edge
    for _, e in ipairs(Place.LINE) do
        local o = Place.wallAt(sq, e)
        if o and attachedAt(o, spr:getName()) then return o, e end
        if o and not host and not sq:getFloor() then host, edge = o, e end
    end
    return host, edge
end

-- spr（種類 kind；省略時照 Rules.classify）掛上去的那一件與邊：地面覆蓋（Rules.onFloor）掛在那格的地板、邊是 nil；
-- 牆面疊圖（Rules.onWall）掛在 Place.wallAt，牆角的線條見 Place.lineHost。不掛的種類、或那一件不在時回 nil（牆面疊圖仍回邊）
function Place.host(sq, spr, kind)
    kind = kind or Rules.classify(spr)
    if Rules.onFloor(kind, spr) then return sq:getFloor(), nil end
    local edge = Rules.onWall(kind, spr)
    if edge then return Place.wallAt(sq, edge), edge end
    return Place.lineHost(sq, spr, kind)
end

-- 這條格邊已經有東西：牆、牆角、門框、窗框、柵欄、門、窗，以及其他擋這條邊的物件
-- （原版 isObjectSpriteBlockingWallPlacement 看 collideN/W，ISBuildIsoEntity.lua:159-175）。skip、dirt 見 has
local function edgeTaken(sq, north, skip, dirt)
    -- 鍵只寫一份（EDGE_KEYS）：這裡和牆面疊圖的宿主判斷要一致
    for _, k in ipairs(EDGE_KEYS[north and "N" or "W"]) do
        if has(sq, k, skip, dirt) then return true end
    end
    local side = north and NS or EW
    return sq:getDoor(side) ~= nil or sq:getWindow(side) ~= nil
end

-- Basement Building（Mod ID aparosa_BasementDig）：地下室外邊（它記的地下室範圍和沒有房間的格子之間）的土牆是最底層，別的牆
-- 可以蓋在上面；蓋好它拆掉那條邊的土牆，上層牆拆了它下一個 tick 補回。它只包原版新式建造，本工具自己建物件不經過那裡，所以照
-- 它的同一份判斷：外邊土牆不算擋，外邊不准蓋開口、框、和土牆同一張圖的牆（它的使用者裁定），被擋的回 BLOCKED（不另立原因碼）。
-- 範圍紀錄兩端都有（伺服器存 Global ModData，客戶端進場後要一份、改了伺服器推），預覽同一份判斷。
-- 本 MOD 挖的地下室（Basement）也走這裡：土牆的查與拆用同名的 isOuterEdge、isDirtOnOuterEdge、clearDirt，能不能蓋用它自己的 refuses。
-- 只在 z < 0、它載入、用到的函式都在時才查；出錯也當沒裝它：土牆照舊擋（BLOCKED），不丟錯。不覆寫它的函式。
-- 判斷丟過錯的那份（broken）之後一律照沒裝它：pcall 接住的錯照樣進引擎的錯誤計數（pitfalls.md Kahlua 段），拖一排時不要
-- 每格再丟一次。同一個 Lua state 內不再試，重進存檔或重開服才重試（它重載時沿用同一張表）
local BD_FNS = { "isOuterEdge", "isDirtOnOuterEdge", "isOpeningOnOuterEdge", "isFrameOnDirt", "isDirtLookOnOuterEdge", "clearDirt" }
local broken
local function dirtLayer(sq)
    if sq:getZ() >= 0 then return nil end
    -- 本 MOD 挖的地下室（Basement）
    local B = MinidoracatBuilder.Basement
    if B and B ~= broken and B.near(sq) then return B end
    local D = aparosa_BD_DirtLayer
    if type(D) ~= "table" or D == broken then return nil end
    for i = 1, #BD_FNS do
        if type(D[BD_FNS[i]]) ~= "function" then return nil end
    end
    return D
end

-- 它挖地下室時放在外邊的牆（木牆、原木牆）：圖名 → 格邊（"W"／"N"／"NW"），從它的 SPRITE.variant／tier 的 wall 收，
-- 不收牆角柱 SE、跳過土牆那張表（tier.dirt 就是 SPRITE.dirt）。第二個回傳：西北角的圖名 → { 換掉的邊 → 補回另一邊的單邊圖 }，
-- 取同一張表（同一系列、同一級，它升級也整張表換）。它沒載入或表的形狀不對回空表（只認土牆）。
-- 照 SPRITE 那張表快取：它重載換了表就重收。讀的時候丟錯由 basement() 的 pcall 接住、設 broken
local bdKey, bdNames, bdRest = nil, {}, {}
local function bdWalls()
    local S = type(aparosa_BD_Build) == "table" and aparosa_BD_Build.SPRITE or nil
    if S == bdKey then return bdNames, bdRest end
    local names, rest = {}, {}
    local dirt = type(S) == "table" and type(S.dirt) == "table" and S.dirt.wall or nil
    for _, group in ipairs(type(S) == "table" and { S.variant, S.tier } or {}) do
        for _, look in pairs(type(group) == "table" and group or {}) do
            local wall = type(look) == "table" and look.wall or nil
            if type(wall) == "table" and wall ~= dirt then
                for _, k in ipairs({ "W", "N", "NW" }) do
                    if type(wall[k]) == "string" then names[wall[k]] = k end
                end
                if type(wall.NW) == "string" then
                    rest[wall.NW] = { N = type(wall.W) == "string" and wall.W or nil, W = type(wall.N) == "string" and wall.N or nil }
                end
            end
        end
    end
    bdKey, bdNames, bdRest = S, names, rest
    return names, rest
end

-- 這條邊（k＝"N"／"W"）是它的外邊時，這格上不算擋的物件：它的外邊土牆，和它放的牆（bdWalls）。它放的牆是一般 IsoObject；
-- 同一張圖的 IsoThumpable 是玩家用本工具或原版蓋的，不算（它升級時也這樣分）。換掉它的牆不退料（使用者 2026-11-25 裁定）。
-- 西北角那件一件管兩邊：both（另一邊這次也換）時兩邊都算；只換一邊時
-- 要補得回另一邊（bdWalls 的單邊圖在 namedMap）才算，補不回照舊擋（整件拆了另一邊變回土牆，升級的料沒了）。
-- 不是外邊或沒有回 nil
local function outerDirt(D, sq, k, both)
    if not D.isOuterEdge(sq:getX(), sq:getY(), sq:getZ(), k) then return nil end
    local list, objects, walls, rest = {}, sq:getObjects(), bdWalls()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local spr = o:getSprite()
        local edge = spr and walls[spr:getName()]
        if edge == "NW" and not both then
            local name = rest[spr:getName()] and rest[spr:getName()][k]
            if not (name and IsoSpriteManager.instance:getNamedMap():containsKey(name)) then edge = nil end
        end
        if D.isDirtOnOuterEdge(o) or ((edge == k or edge == "NW") and not instanceof(o, "IsoThumpable")) then
            list[#list + 1] = o
        end
    end
    return list[1] and list or nil
end

-- n0、w0＝Entry.edges 的原始格邊，n、w＝bdEdges 篩過的。本 MOD 的層照 refuses；Basement Building 的層照它的三支
local function basementCheck(D, sq, spr, n0, w0, n, w)
    if D == MinidoracatBuilder.Basement then
        if D.refuses(sq, spr, n0, w0) then return true end
    else
        local name = spr:getName()
        if D.isOpeningOnOuterEdge(sq, name) or D.isFrameOnDirt(sq, name) or D.isDirtLookOnOuterEdge(sq, name) then return true end
    end
    return false, n and outerDirt(D, sq, "N", w), w and outerDirt(D, sq, "W", n)
end

-- 它只認實牆的格邊（WallN／WallW／WallNW；門框、窗框它另擋），透明門框、透明牆角
-- 這類只有字串鍵的它不認：蓋上去它拆了土牆也不補回，所以這幾種的土牆照舊擋
local function bdEdges(spr, n, w)
    local p = spr:getProperties()
    local nw = p:has(F.WallNW)
    return n and (nw or p:has(F.WallN)), w and (nw or p:has(F.WallW))
end

-- 回 refused（照它的規則外邊不准蓋）, 北邊、西邊不算擋的土牆；沒裝它、不在地下或出錯回 nil（照沒裝它）。
-- n、w 是 Entry.edges 的格邊；照它認得的再篩（bdEdges），地上不多查
local function basement(sq, spr, n, w)
    local D = dirtLayer(sq)
    if not D then return nil end
    local bn, bw = bdEdges(spr, n, w)
    local ok, refused, dn, dw = pcall(basementCheck, D, sq, spr, n, w, bn, bw)
    if not ok then
        broken = D
        print("[MinidoracatBuilderFor42] Basement Building check failed, treated as not installed: " .. tostring(refused))
        return nil
    end
    return refused, dn, dw
end

local function doorFrameAt(sq, north)
    if north then return sq:has(F.DoorWallN) or sq:has("DoorWallNTrans") end
    return sq:has(F.DoorWallW) or sq:has("DoorWallWTrans")
end

-- 那條邊（cutN／cutW）上不是窗的物件裡（skip 那件不算），有沒有 WindowShape 等於 shape 的；第二個回傳＝有沒有任何一件寫了形狀。
-- 窗跳過：IsoWindow 建構子替窗的圖補 cutN／W（IsoWindow.java:84-102）。牆角柱（WallSE）跳過：載入器替它補 cutW
-- （IsoWorld.java:978-982），室內牆有 296 張柱子帶形狀 3／4，不跳過的話全高窗掛得上只有柱子的西邊
local function shapedFrame(sq, north, shape, ...)
    local skip = ...
    local objects, cut, any = sq:getObjects(), north and F.cutN or F.cutW, false
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local p = o ~= skip and not instanceof(o, "IsoWindow") and o:getProperties()
        local s = p and p:has(cut) and not p:has(F.WallSE) and p:get("WindowShape")
        if s then
            if s == shape then return true, true end
            any = true
        end
    end
    return false, any
end

-- 沒有窗框旗標時：同形狀的牆飾或雙開門框牆也算框（原版地圖 walls_exterior_house_06_14 配 fixtures_windows_white_14）。
-- 那條邊沒有門、沒有擋路的牆（collideN／W）
local function tallFrame(sq, north, shape)
    return shape ~= nil and sq:getDoor(north and NS or EW) == nil
        and not sq:has(north and F.collideN or F.collideW) and (shapedFrame(sq, north, shape))
end

-- 那條邊有沒有窗框（帶 WindowN／W 的物件）。窗自己的圖也帶（引擎替 windowN／W 補，IsoWorld.java:919-926），跳過窗
local function windowFrameOn(sq, north)
    local objects, flag = sq:getObjects(), north and F.WindowN or F.WindowW
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if not instanceof(o, "IsoWindow") and o:getProperties() and o:getProperties():has(flag) then return true end
    end
    return false
end
local function framesOn(o, sq, north, s)
    local win = sq:getWindow(north and NS or EW)
    -- 開著、破了的窗圖照關著那張補屬性（IsoWindow.java:113-126），形狀讀得到。同一條邊另有同形狀的框（兩片牆飾疊著）時拆這片不懸空
    return win and win:getProperties():get("WindowShape") == s and not windowFrameOn(sq, north)
        and not shapedFrame(sq, north, s, o) or false
end
-- o 是不是那條邊上全高窗最後一個框（tallFrame 認的那種：帶 cut 旗標與 WindowShape、不是牆角柱、同一條邊的窗形狀相同、
-- 那條邊沒有窗框）。拆了窗會懸空，Dismantle.blocked 照 ATTACHED 擋
function Place.framesWindow(o, sq)
    local p = not instanceof(o, "IsoWindow") and o:getProperties()
    local s = p and not p:has(F.WallSE) and p:get("WindowShape")
    if not s then return false end
    return (p:has(F.cutN) and framesOn(o, sq, true, s)) or (p:has(F.cutW) and framesOn(o, sq, false, s)) or false
end

-- o 是不是那條邊上滑門唯一的框（Place.check 門分支：沒有門框時滑門認形狀 Rules.SLIDING_FRAME 的 cut 牆飾）。不看門的
-- 種類：開著的門圖讀不到 DoorSound，一般門也只會在有門框時出現在這條邊
local function framesDoorOn(o, sq, north)
    return sq:getDoor(north and NS or EW) ~= nil and not doorFrameAt(sq, north)
        and not shapedFrame(sq, north, Rules.SLIDING_FRAME, o)
end
function Place.framesDoor(o, sq)
    local p = not instanceof(o, "IsoWindow") and o:getProperties()
    if not p or p:has(F.WallSE) or p:get("WindowShape") ~= Rules.SLIDING_FRAME then return false end
    return (p:has(F.cutN) and framesDoorOn(o, sq, true)) or (p:has(F.cutW) and framesDoorOn(o, sq, false)) or false
end

-- 牆不能把既有的多格家具切開（ISBuildIsoEntity.lua:397-408）：北邊的牆擋 grid y > 0 的片，西邊擋 x > 0
local function splitsGrid(sq, n, w, skip)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local spr = o ~= skip and o:getSprite()
        local grid = spr and spr:getSpriteGrid()
        if grid and ((n and grid:getSpriteGridPosY(spr) > 0) or (w and grid:getSpriteGridPosX(spr) > 0)) then
            return true
        end
    end
    return false
end

-- IsoDoor 會把同一張表 +2 號當開門的圖（IsoDoor.java:677-689；開著的那張 Rules 不列）；那一號不存在時引擎會建一個空 sprite
local function doorPairExists(spr)
    local tileset, num = spr:getName():match("^(.*)_(%d+)$")
    return tileset ~= nil and Entry.sprite(tileset .. "_" .. (tonumber(num) + 2)) ~= nil
end

local function floorUnder(sq)
    return sq:getZ() == 0 or sq:getFloor() ~= nil
end

local function vegetation(sq)
    return sq:has(F.canBeCut) or sq:has("tree")
end

-- 樓梯一片（照原版 BuildRecipeCode.stairs.OnIsValid，buildRecipeCode.lua:169-218）。role＝top／mid／bottom／platform
-- （Entry.cells）。west＝往西爬的那種，原版叫 north（ISBuildIsoEntity.lua:18-20）。
-- 不在最高層、不是別組同向樓梯的頂端平台、正上方沒有地板（頭會撞到）；頂片上一層朝平台那邊沒有牆；平台不實心。
-- 比原版嚴：三片都要踩在地板上（z=0 的地面也算），不放在水上（原版底片不能，中、頂片會補地板），不補懸空的柱子。
-- 跟其他擋路的東西一樣不放在高草、樹、實心或擋放置的東西上，格上沒有人，也不擋到別的樓梯。
local function stairsOk(spr, sq, role)
    if role == "platform" then return not (sq:isSolid() or sq:isSolidTrans()) end
    local west = Rules.westStairs(spr:getType())
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    if sq:isVehicleIntersecting() then return false, "VEHICLE" end
    if z >= getMaximumWorldLevel() or sq:HasStairs() then return false end
    if sq:hasModData() and sq:getModData()["ConnectedToStairs" .. tostring(not west)] then return false end
    local above = getCell():getGridSquare(x, y, z + 1)
    if above and above:getFloor() then return false end
    if role == "top" and above and Place.wallOn(above, not west) then return false end
    if not floorUnder(sq) or vegetation(sq) or sq:has(F.water) or sq:has(F.taintedWater) then return false end
    if sq:isSolid() or sq:isSolidTrans() or (sq:has("BlocksPlacement") and not sq:has(F.canBeRemoved)) then return false end
    if not sq:getMovingObjects():isEmpty() then return false, "OCCUPIED" end
    return not buildUtil.stairIsBlockingPlacement(sq, true)
end

-- 格上有斜面（坡道片，本 MOD 蓋的或任何帶 SlopedSurfaceDirection 的物件）時還放得下的：佔格邊的（Entry.EDGE）與掛在牆、
-- 窗上的（不站在地板上）。其他站在地板上的東西引擎照高度 0 放，坡面卻是 0.05～1（探針：容器、牆、地板都放得下、
-- 高度都是 0）；地板還會把坡道片當成舊地板拆掉（Place.clearFloor）
local ON_SLOPE = { curtain = true, wallObject = true, windowObject = true, wallOverlay = true }
local function slopeOk(kind, spr)
    return Entry.EDGE[kind] or ON_SLOPE[kind] or Rules.onWall(kind, spr) ~= nil
end

-- 坡道格上原本就有的東西：和 slopeOk 對稱，站在地面上的（家具、容器、燈這類）會埋進斜面，擋。留得下的是地板、地面上的
-- （地毯、標線、疊圖）、掛在牆或天花板上的（attached）與 slopeOk 收的；草（canBeRemoved）放的時候清掉（clearGrass）。
-- 認不出種類的照 rampOk 的實心與擋放置那幾條
local UNDER_SLOPE = { floor = true, floorOverlay = true, overlay = true, attached = true }
local function rampClear(sq)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local s = objects:get(i):getSprite()
        local p = s and s:getProperties()
        if p and not (p:has(F.solidfloor) or p:has(F.canBeRemoved)) then
            local kind = Rules.classify(s)
            if kind and not (UNDER_SLOPE[kind] or slopeOk(kind, s)) then return false end
        end
    end
    return true
end

-- 一條格邊上有沒有牆、窗、門：北、西邊由這格自己持有（IsoGridSquare.java:3533-3565），旗標同 isSomethingTo 的三項
-- （isWall＝collideN／W 而且不是窗、isWindow＝windowN／W、isDoor＝doorN／W，IsoGridSquare.java:655-661,788-842），
-- 不需要另一側的格子
local function edgeBlocked(sq, north)
    if not sq then return false end
    if north then return sq:has(F.collideN) or sq:has(F.windowN) or sq:has(F.doorN) end
    return sq:has(F.collideW) or sq:has(F.windowW) or sq:has(F.doorW)
end

-- 格上有沒有往 (dx, dy) 上坡的坡頂片（同 Dismantle.lua 的 rampInto 的找法）
local function topAt(sq, dx, dy)
    local objects = sq and sq:hasSlopedSurface() and sq:getObjects()
    for i = 0, (objects and objects:size() or 0) - 1 do
        local s = objects:get(i):getSprite()
        local tx, ty
        if s then tx, ty = Entry.rampTop(s) end -- Kahlua 的 a and f() 只留一個回傳值
        if tx == dx and ty == dy then return true end
    end
    return false
end
-- sq 的北（西）邊是不是某組坡道的坡頂出口（rampOk 查的那條邊的反向）：往北、西上坡的坡頂片在這格或正下方；往南、東的
-- 在北（西）鄰格或它正下方
local function rampExit(sq, north)
    local cell, x, y, z = getCell(), sq:getX(), sq:getY(), sq:getZ()
    local ux, uy = north and 0 or -1, north and -1 or 0
    for dz = 0, 1 do
        if topAt(cell:getGridSquare(x, y, z - dz), ux, uy)
            or topAt(cell:getGridSquare(x + ux, y + uy, z - dz), -ux, -uy) then return true end
    end
    return false
end
-- 要放的圖會不會擋那條邊：牆、窗（collideN／W、windowN／W）。門不算：門開著走得過，先放坡道再裝門可以（使用者裁定）；
-- 放坡道時的 edgeBlocked 照 isSomethingTo 連門一起擋，門隨時可能被關上
local function blocksEdge(p, north)
    if north then return p:has(F.collideN) or p:has(F.windowN) end
    return p:has(F.collideW) or p:has(F.windowW)
end

-- 坡道一片（Entry.cells；role＝platform 是坡頂上一層的平台，同樓梯的平台只要不實心）。比照樓梯：不在最高層、踩在地板上
-- （z=0 的地面也算），不放在高草、樹、水、實心或擋放置的東西上，格上沒有人、沒有車，不擋到樓梯，格上原本的東西留得下
-- （rampClear）。最上面那片（Entry.rampTop）比照樓梯頂：往平台那條邊、這一層與上一層都沒有牆、窗、門，不然走到坡頂
-- 過不去。那條邊照持有它的格子查（edgeBlocked）：往北、西上坡是坡頂格與它正上方那格，往南、東是前方格與平台格；
-- 預覽時另一側的格子可能還沒載入，照樣查得到。格上已經有斜面的由 Place.check 開頭擋（slopeOk）。正上方有地板不擋：
-- 探針走得過去
local function rampOk(spr, sq, role)
    if role == "platform" then return not (sq:isSolid() or sq:isSolidTrans()) end
    if sq:isVehicleIntersecting() then return false, "VEHICLE" end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    if z >= getMaximumWorldLevel() or sq:HasStairs() then return false end
    if not floorUnder(sq) or vegetation(sq) or sq:has(F.water) or sq:has(F.taintedWater) then return false end
    if sq:isSolid() or sq:isSolidTrans() or (sq:has("BlocksPlacement") and not sq:has(F.canBeRemoved)) then return false end
    if not rampClear(sq) then return false end
    local dx, dy = Entry.rampTop(spr)
    if dx then
        local cell, ox, oy = getCell(), x, y
        if dx + dy > 0 then ox, oy = x + dx, y + dy end -- 往南、東：那條邊是前方格的北、西邊
        local own, ownUp = sq, cell:getGridSquare(ox, oy, z + 1)
        if ox ~= x or oy ~= y then own = cell:getGridSquare(ox, oy, z) end
        if edgeBlocked(own, dy ~= 0) or edgeBlocked(ownUp, dy ~= 0) then return false end
    end
    if not sq:getMovingObjects():isEmpty() then return false, "OCCUPIED" end
    return not buildUtil.stairIsBlockingPlacement(sq, true)
end

-- 預覽提醒（不擋、伺服器不算）：回 "WINDOW_SHAPE"／"RAMP_EXIT"／nil。只給 Cursor.preview 呼叫。
-- 窗框沒寫形狀、窗是一般形狀時不提醒（44 個 tileset、730 張窗框牆沒寫形狀，標準窗配木窗框會每次誤報）
function Place.caution(kind, spr, sq)
    if not Entry.EDGE[kind] then return nil end
    local p = spr:getProperties()
    local n, w = Entry.edges(kind, spr)
    local shape = kind == "window" and not Rules.framedWindow(spr) and p:get("WindowShape")
    if shape then
        local same, any = shapedFrame(sq, n == true, shape)
        if not same and (any or Rules.TALL_WINDOW[shape]) then return "WINDOW_SHAPE" end
    end
    -- 門不提醒（使用者裁定）。柵欄門、車庫門的圖同時帶 collide，blocksEdge 分不出來，照種類排除
    if kind ~= "door"
        and ((n and blocksEdge(p, true) and rampExit(sq, true)) or (w and blocksEdge(p, false) and rampExit(sq, false))) then
        return "RAMP_EXIT"
    end
    return nil
end

-- 屋頂（原版沒有放屋頂的路徑）：正下方不是樓梯（同原版地板的 HasStairsBelow；一樓也查地下室的樓梯）。
-- 一樓（z＝0）不查支撐：原版地圖的屋簷、貼牆的邊緣裝飾、帳篷與碉堡頂都放在一樓（離線讀 Muldraugh 的 lotpack，z＝0 的
-- 屋頂類 74,231 片；使用者 2026-11-09 選全部屋頂類都放行）。地下室不放。二樓起要有東西撐著：正下方那格有牆或屋頂片，
-- 四鄰往下一層有屋頂片（單斜往上一層接：那片正下方只有天花板，靠斜下方的鄰片撐），或這格、四鄰同一層有地板或屋頂
-- （四鄰有地板＝connectedWithFloor，不含斜坡）。正下方只有地板不算：z＝1 的正下方是一樓地面，一定帶 solidfloor，算了
-- 就整片二樓都能浮空蓋（0d1d2f2 這樣做過，實機 plan-sp wrBefore／roBefore 抓到）；更高層的樓板、助手補的天花板也一樣
-- 不算（同 0a4b161），助手往上一層接的片靠斜下方的屋頂片與同一層先蓋好的片，照圖蓋的順序靠 WAIT。照座標查、不要這格存在：
-- 客戶端預覽時上一層的格子常常還沒建（Check.item 照樣呼叫）。
-- planned（只有客戶端預覽一排時給）：同一排前面判定可蓋的屋頂格（鍵＝Place.key），當成撐得住的鄰格。伺服器一項
-- 一個動作照順序蓋，輪到後面那格時前一格已經在世界上，不必傳。
-- 屋頂片＝屋頂型別或帶 RoofGroup、而且不是樓板：平屋頂地板片（roofs_01_22 這類，帶 RoofGroup 的 solidfloor 片，分類是地板）
-- 是樓板，算了的話鋪在一樓就能讓正上方、旁邊上一層浮空蓋；同一層的支撐照 supports 的 solidfloor 算
local function roofPiece(sq)
    if not sq then return false end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local s = objects:get(i):getSprite()
        local p = s and s:getProperties()
        if p and not p:has(F.solidfloor) and (Rules.typeCode(s:getType()) == "roof" or p:has("RoofGroup")) then return true end
    end
    return false
end
local function supports(sq)
    return sq ~= nil and (sq:has(F.solidfloor) or roofPiece(sq))
end

-- 樓上的牆角柱（WallSE）沒有地板時，兩面牆在那個角交會就放得下（Place.cornerAt；使用者 2026-12-24，卡 #606）。正下方有柱子不算：
-- 認了的話一根柱子可以一路往上疊；欄杆柱（沒有 WallSE）、只接一面牆的照舊要地板。
-- 樓上的牆沒有地板時另外兩種撐法（只認牆，kind＝wall）。山牆片和一般牆的屬性一樣（WallN／WallW＋wall），
-- 伺服器分不出，所以照兩端都查得到的事實放行，兩種都沒有的照舊要地板（不浮空）：
-- 一、正下方那格同一條邊有牆（Place.wallOn：牆、門框、窗框，單獨佔邊的牆型窗也算）：屋頂下的山牆疊在一樓的牆上，那一格在
-- 屋頂層沒有地板（地圖房子同樣）。
-- 二、這條邊兩側的格子同一層有屋頂片：牆是那片屋頂的端牆。單斜往上一層接的山牆片正下方那層是空的（建築編輯器在那裡放整面
-- 的別款牆），靠旁邊的屋頂片撐。照座標查（那一格不必存在）
local function wallHeld(x, y, z, kind, spr, n, w)
    if z <= 0 then return false end
    if kind == "post" then
        local p = spr:getProperties() -- 帶 solidfloor 的能讓旁邊接著鋪地板，同 Rules.trim 不放
        return p:has(F.WallSE) and not p:has(F.solidfloor) and Place.cornerAt(x, y, z)
    end
    if kind ~= "wall" or not (n or w) then return false end
    local cell = getCell()
    local below = cell:getGridSquare(x, y, z - 1)
    if below and (not n or Place.wallOn(below, true) ~= nil) and (not w or Place.wallOn(below, false) ~= nil) then return true end
    return roofPiece(cell:getGridSquare(x, y, z)) or (n and roofPiece(cell:getGridSquare(x, y - 1, z)))
        or (w and roofPiece(cell:getGridSquare(x - 1, y, z))) or false
end
-- 那一格還沒有（客戶端預覽上一層，Check.item）時格邊的東西（Entry.EDGE）照座標查支撐與框，條件同伺服器補出空格子後
-- Place.check 的那一段；不查的話預覽說能蓋、伺服器回 BLOCKED，照圖蓋那一輪就跳過那片。一般的門要門框、一般的窗要窗框，
-- 空格子一定沒有；其餘要地板：格子不在＝自己沒有地板，剩引擎 hasFloor(north) 看的鄰格地板（IsoGridSquare.java:3496-3509：
-- 北邊的看北鄰，否則看西鄰）與 wallHeld（牆、牆角柱）。一樓以下不查。只查這兩樣：樓梯出入口、門的配對圖等照舊交給伺服器
function Place.edgeHeldAt(kind, spr, x, y, z)
    if z <= 0 then return true end
    if Place.needsFrame(kind, spr) then return false end
    local n, w = Entry.edges(kind, spr)
    local side = getCell():getGridSquare(n and x or x - 1, n and y - 1 or y, z)
    return (side ~= nil and side:has(F.solidfloor)) or wallHeld(x, y, z, kind, spr, n, w)
end
-- 要裝進現成的框裡的：一般的門（門框）、一般的窗（窗框）
function Place.needsFrame(kind, spr)
    local p = spr:getProperties()
    return kind == "door" and not Rules.grouped(p) and not Rules.gate(p) or kind == "window" and not Rules.framedWindow(spr)
end
-- 那一格還沒有（客戶端預覽）時，伺服器補出的空格子上 Place.check 還可能放行的種類；其餘都要這格的地板（floorUnder、
-- 原版搬家具的 hasTileFloor、疊放的 overlapOk、牆面疊圖沒有可掛的那件就往下照獨立物件判斷），z ~= 0 一律放不下
-- （樓上外牆外側的裝飾例外，Check.item 另問 Place.trimSide）。
-- 屋頂、地板、格邊另外照座標查；挖掘的格子本來就沒有格子；樓梯、坡道只有平台片不要地板。窗簾不算：伺服器補的格子
-- roomId −1、haveRoof false（IsoGridSquare.java:1096-1110），createNewGridSquare 重算屬性時設成 exterior（:7306-7307），curtainOk 第一關就擋
function Place.emptyOk(kind, spr, role)
    return kind == "roof" or kind == "floor" or kind == "dig" or Entry.EDGE[kind] ~= nil or role == "platform"
end
function Place.key(x, y, z) return (z * 100000 + x) * 100000 + y end
function Place.roofAt(x, y, z, ...)
    local planned = ...
    if z < 0 then return false end
    local cell = getCell()
    local below = cell:getGridSquare(x, y, z - 1)
    if below and below:HasStairs() then return false end -- 一樓也查：地下室的樓梯口上面不蓋
    if z == 0 then return true end
    if below and (Place.wallOn(below, true) or Place.wallOn(below, false) or below:getWallSE()) then return true end
    if roofPiece(below) or roofPiece(cell:getGridSquare(x - 1, y, z - 1)) or roofPiece(cell:getGridSquare(x + 1, y, z - 1))
        or roofPiece(cell:getGridSquare(x, y - 1, z - 1)) or roofPiece(cell:getGridSquare(x, y + 1, z - 1)) then
        return true
    end
    if planned and (planned[Place.key(x - 1, y, z)] or planned[Place.key(x + 1, y, z)]
        or planned[Place.key(x, y - 1, z)] or planned[Place.key(x, y + 1, z)]) then
        return true
    end
    return supports(cell:getGridSquare(x, y, z)) or supports(cell:getGridSquare(x - 1, y, z))
        or supports(cell:getGridSquare(x + 1, y, z)) or supports(cell:getGridSquare(x, y - 1, z))
        or supports(cell:getGridSquare(x, y + 1, z))
end

-- 地板：照原版 BuildRecipeCode.floor.OnIsValid（buildRecipeCode.lua:344-370）：正下方不是樓梯（HasStairsBelow），而且
-- connectedWithFloor（IsoGridSquare.java:3452-3490：一樓一律可以；旁邊同一層有地板，或斜坡頂接到這格）。二樓以上另外：
-- 正下方那格有牆也撐得住，同屋頂（使用者 2026-11-09 選：站在下面往上鋪，不必先蓋樓梯）；四鄰往下一層有屋頂片也撐得住：
-- 45 度屋頂屋脊上一層的平頂片（帶 solidfloor，分類是地板）四周只有斜片在下一層，同層一片地板都還沒有。照座標查、不要這格存在
-- （預覽時上一層的格子常常還沒建）；planned 同屋頂（同一排前面判定可蓋的地板格）
local SIDES = { { -1, 0, "E" }, { 1, 0, "W" }, { 0, -1, "S" }, { 0, 1, "N" } } -- 鄰格與斜坡朝向（同 connectedWithFloor）
function Place.floorAt(x, y, z, ...)
    local planned = ...
    local cell = getCell()
    local below = cell:getGridSquare(x, y, z - 1)
    if below and below:HasStairs() then return false end
    if z == 0 then return true end
    if z > 0 and below and (Place.wallOn(below, true) or Place.wallOn(below, false) or below:getWallSE()) then return true end
    for _, d in ipairs(SIDES) do
        local nx, ny = x + d[1], y + d[2]
        local n = cell:getGridSquare(nx, ny, z)
        if (n and n:has(F.solidfloor)) or (planned and planned[Place.key(nx, ny, z)]) then return true end
        local b = cell:getGridSquare(nx, ny, z - 1)
        if b and (b:getSlopedSurfaceHeight(IsoDirections[d[3]]) == 1 or roofPiece(b)) then return true end
    end
    return false
end

-- 窗簾（原版搬動放窗上物件，ISMoveableSpriteProps.lua:1896-1937；找窗框 getWallForFacing :2651-2691）：
-- 面向 S、E 的掛在這格的窗框上，面向 N、W 的掛在南邊、東邊那格的窗框上。這格不能是室外：exterior＝沒有房間而且
-- 沒有屋頂（IsoGridSquare.java:7306-7317），所以自建屋要先有屋頂或上一層地板。同一面不能已經有窗上物件，也不能有
-- 擋同一面的床單窗簾。關著的那張（編號 −4）要在：不在時建構子會建空 sprite，存檔記它的 id（IsoCurtain.java:91-96）。
-- 原版還要求玩家不站在室外；這裡不查，伺服器另查走得到。
local CLASH = { S = T.curtainN, N = T.curtainS, E = T.curtainW, W = T.curtainE }
local function curtainOk(spr, sq)
    local facing = spr:getProperties():get("Facing")
    local clash = facing and CLASH[facing]
    if not clash or sq:has(F.exterior) then return false end
    local ns = facing == "N" or facing == "S"
    local frame = sq
    if facing == "N" then
        frame = getCell():getGridSquare(sq:getX(), sq:getY() + 1, sq:getZ())
    elseif facing == "W" then
        frame = getCell():getGridSquare(sq:getX() + 1, sq:getY(), sq:getZ())
    end
    if not (frame and frame:has(ns and F.WindowN or F.WindowW)) then return false end
    local tileset, num = spr:getName():match("^(.*)_(%d+)$")
    local closed = tileset and Entry.sprite(tileset .. "_" .. (tonumber(num) - 4))
    if not Entry.real(closed) then return false end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local op = o:getProperties()
        if op and op:get("MoveType") == "WindowObject" and op:get("Facing") == facing then return false end
        if instanceof(o, "IsoCurtain") and o:getType() == clash then return false end
    end
    return true
end

-- 原版疊箱子的高度上限（ISMoveableSpriteProps.lua:1772-1776）：可疊的桌類放在桌類上，總高加上自己的 Surface 不超過 96。
-- 建造視窗的詳情照它算能疊幾層
Place.STACK_MAX = 96
local STACK_MAX = Place.STACK_MAX
local TOP_MAX = 64 -- 原版桌上物件的檯面高度上限（ISMoveableSpriteProps.lua:1755）

-- 引擎一格只記 8 種檯面高度（IsoGridSquare.SURFACE_OFFSETS，42.22.2 IsoGridSquare.java:214）：加物件時
-- fixPlacedItemRenderOffsets（:9791-9803）收每件 Surface＋renderYOffset＋ItemHeight 的不同正值，第 9 個丟例外。
-- Kahlua 只記 log 不往上丟（MethodCaller.java:29-43）：物件照加、料照扣，引擎後段（碰撞、尋路、區域、重畫）被跳過。
-- Surface 很矮的可疊箱子（Daisy County 的 Military Box，Surface 7）照 96 的上限能疊 13 層，第 9 層起就會這樣
Place.SURFACE_MAX = 8

-- 在 sq 加一件 spr（墊高 yoff）後，格上不同的檯面高度會不會超過 SURFACE_MAX。既有物件用引擎同一個函式算，新的那件用
-- 引擎同一份屬性解析（PropertyContainer.getSurface／getItemHeight 只收 0～127 的整數）
function Place.surfaceFull(sq, spr, yoff)
    local objects = sq:getObjects()
    local n = objects:size()
    if n < Place.SURFACE_MAX then return false end -- 連新的一件最多 8 件，不會有第 9 個值
    local p = spr:getProperties()
    local seen, count = {}, 0
    local v = math.floor(p:getSurface() + (yoff or 0) + p:getItemHeight() + 0.5)
    if v > 0 then seen[v], count = true, 1 end
    for i = 0, n - 1 do
        v = math.floor(objects:get(i):getSurfaceOffsetNoTable() + 0.5)
        if v > 0 and not seen[v] then seen[v], count = true, count + 1 end
    end
    return count > Place.SURFACE_MAX
end

-- 同格放置／放到檯面上（使用者 2026-11-12 選 overlap、每格 3 件；2026-12-03 新增放到檯面上）：
-- 玩家在建造視窗打開「同格放置」或「放到檯面上」時，格上已經有實心或擋放置的東西也放。
-- 圖塊包有很多預先畫好高度、要和別張疊在同一格的圖（櫃台上的爐面、畫成三層的箱子、架子上的衣服），屬性分不出哪些
-- 是一組，所以交給玩家決定；只給這三種（其他種類本來就各有同格規則）。兩端共用，伺服器照沙盒重算。
Place.OVERLAP = { furniture = true, container = true, solid = true }

-- 沙盒「同一格最多幾件」（MaxPerSquare）；1＝兩種模式都關
function Place.maxPerSquare()
    return math.max(1, math.floor(tonumber(Entry.settings().MaxPerSquare) or 3))
end

-- 這一格會擋路的東西與容器有幾件：實心、擋放置或有容器的物件（地板不算；牆、門窗、掛件沒有這些屬性）。
-- 疊放的上限（沙盒 MaxPerSquare）照它數：同一格的容器數量與殭屍要打的件數跟著上限走，預設 3 和原版疊三個箱子一樣
function Place.occupants(sq)
    local n, objects = 0, sq:getObjects()
    for i = 0, objects:size() - 1 do
        local s = objects:get(i):getSprite()
        local p = s and s:getProperties()
        if p and not p:has(F.solidfloor) and (p:has(F.solid) or p:has(F.solidtrans) or p:has("BlocksPlacement")
            or p:has(F.container)) then
            n = n + 1
        end
    end
    return n
end

-- 同格放置與放到檯面上共用的格子條件（不放寬的）：有地板、沒有高草與樹、不是樓梯、不是水／污水、不擋樓梯
local function baseGridOk(sq)
    return sq:getFloor() ~= nil and not vegetation(sq) and not sq:HasStairs()
        and not sq:has(F.water) and not sq:has(F.taintedWater)
        and not buildUtil.stairIsBlockingPlacement(sq, true, nil) -- 第三個參數明寫 nil＝兩個方向都查（Kahlua 少傳不保證 nil）
end

-- 同格放置與放到檯面上共用的項目條件：種類在 Place.OVERLAP、沙盒上限 > 1、不是桌上物件、不是掛牆／掛窗／地毯／植被
local function overlapItemOk(kind, spr)
    local max, p = Place.maxPerSquare(), spr:getProperties()
    if not Place.OVERLAP[kind] or max <= 1 or p:has("IsTableTop") then return nil end
    local mt = p:get("MoveType")
    if mt and mt ~= "Object" then return nil end
    return max, p
end

-- 同格放置模式下，放不下的這一格能不能照同格放置放：回 true，或 false 與原因碼（OCCUPIED、SAME_TILE、SQUARE_FULL；
-- 沒有碼＝這一項或這一格不給放）。不放寬的：格上有人、殭屍或動物，會擋到樓梯（Place.check 只替實心的新物件查這兩項，
-- 這裡不管新物件實不實心都查）；沒有地板、高草與樹、樓梯、水；桌上物件（IsTableTop）與掛牆、掛窗的（MoveType）
-- 照原版各自那一支；兩張桌面同格：引擎讀檔時把後一張墊到前一張上面（IsoGridSquare.FixStackableObjects），預先畫好
-- 高度的圖會再高一截，所以照原版疊箱子的規則，不走同格放置。同一張圖也不疊（可疊的箱子在 Place.check 開頭不擋同一張，
-- 這裡補上：兩件畫在同一個位置，看起來只有一件）
local function overlapOk(kind, spr, sq)
    local max, p = overlapItemOk(kind, spr)
    if not max then return false end
    if not sq:getMovingObjects():isEmpty() then return false, "OCCUPIED" end
    if not baseGridOk(sq) then return false end
    if p:has("IsTable") and sq:has("IsTable") then return false end -- 落回原版疊箱子的原因碼（STACK_FULL、NOT_SURFACE）
    if hasSprite(sq, spr:getName()) then return false, "SAME_TILE" end
    if Place.occupants(sq) >= max then return false, "SQUARE_FULL" end
    return true
end

-- 支撐面（照原版 ISMoveableSpriteProps:getTopTable，ISMoveableSpriteProps.lua:1536-1553）：
-- 格上最上面一件帶 IsTable 且有數值 Surface 的物件；櫃台也是，沒有 Surface 的高櫃不算
local function topTable(sq)
    if not sq then return nil end
    local objects = sq:getObjects()
    for i = objects:size() - 1, 0, -1 do
        local o = objects:get(i)
        local s = o:getSprite()
        local p = s and s:getProperties()
        local surf = p and p:has("IsTable") and tonumber(p:get("Surface"))
        if surf and surf > 0 then return o, surf end
    end
    return nil
end
Place.topTable = topTable

-- 圖本身已經畫高了多少：有 IsSurfaceOffset 的（櫃台上的水槽、爐面）畫在自己的 Surface 高度（原版 ISMoveableSpriteProps.lua:1752-1763）
local function drawnHeight(p)
    return p and p:has("IsSurfaceOffset") and (tonumber(p:get("Surface")) or 0) or 0
end

-- 一個檯面一件：格上已有桌上物件（IsTableTop），或有別件（不含地上物品）連同自己畫高的部分到得了檯面高
local function surfaceTaken(sq, top, h)
    if sq:has("IsTableTop") then return true end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if o ~= top and not instanceof(o, "IsoWorldInventoryObject") then
            local s = o:getSprite()
            local op = s and s:getProperties()
            if (op and op:has("IsTableTop")) or o:getRenderYOffset() + drawnHeight(op) >= h then return true end
        end
    end
    return false
end

-- 模式 2（放到檯面上）適不適用這一項：屬於 Place.OVERLAP、沙盒上限 > 1、非桌上物件、MoveType 為 Object 或 nil、
-- 單格（無 SpriteGrid）、不是可疊的桌類（IsStackable＋IsTable＋數值 Surface；那類照原規則疊到 96）。
-- 成立回 true, max, p；否則回 false
function Place.topApplies(kind, spr)
    if not spr then return false end
    local max, p = overlapItemOk(kind, spr)
    if not max or spr:getSpriteGrid() then return false end
    -- 可疊的箱子（原版 ISMoveableSpriteProps.lua:1772）照原規則疊到 96
    if p:has("IsStackable") and p:has("IsTable") and tonumber(p:get("Surface")) then return false end
    return true, max, p
end

-- 放到檯面上（模式 2）：成功回 true, 墊高值；不適用或要落回原規則回 false, 原因碼（nil＝照原規則不改碼；
-- "NO_SURFACE"＝沒有檯面，先照原規則放地上，原規則也放不下且沒有別的碼時才回它）
local function topOk(kind, spr, sq)
    local ok, max, p = Place.topApplies(kind, spr)
    if not ok then return false end
    local top, surf = topTable(sq)
    if not top then
        return false, baseGridOk(sq) and "NO_SURFACE" or nil
    end
    if not sq:getMovingObjects():isEmpty() then return false, "OCCUPIED" end
    if not baseGridOk(sq) then return false end
    if hasSprite(sq, spr:getName()) then return false, "SAME_TILE" end
    local h = top:getRenderYOffset() + surf
    if h > TOP_MAX then return false, "STACK_FULL" end
    if surfaceTaken(sq, top, h) then return false, "SURFACE_TAKEN" end
    if Place.occupants(sq) >= max then return false, "SQUARE_FULL" end
    -- 高度照原版桌上物件（ISMoveableSpriteProps.lua:1752-1763）：自己有 IsSurfaceOffset 時減自己的 Surface
    return true, h - drawnHeight(p)
end

-- 格上最上面那張檯面的高度（renderYOffset＋Surface），沒有回 nil；drawnHeight 同上。藍圖虛影畫放到檯面上的片用
function Place.surfaceHeight(sq)
    local top, surf = topTable(sq)
    return top and top:getRenderYOffset() + surf or nil
end
Place.drawnHeight = drawnHeight

-- o 是不是墊在同格另一件檯面上（放到檯面上、原版桌上物件）：o 畫出來的底（renderYOffset＋drawnHeight）剛好是另一件
-- IsTable＋數值 Surface 物件的頂，同 topOk 算墊高的式子。看底不看 yoff：IsSurfaceOffset 的墊上去 yoff 可以是 0；
-- 墊上去的那件自己也是檯面時，格上最上面的檯面就是它，所以不能拿 topTable 當支撐。PlanCheck.built、Capture.square 用
function Place.onTable(sq, o)
    local base
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local t = objects:get(i)
        if t ~= o and not instanceof(t, "IsoWorldInventoryObject") then
            local ts = t:getSprite()
            local p = ts and ts:getProperties()
            local surf = p and p:has("IsTable") and tonumber(p:get("Surface"))
            if surf and surf > 0 then
                if not base then
                    local s = o:getSprite()
                    base = o:getRenderYOffset() + drawnHeight(s and s:getProperties())
                    if base <= 0 then return false end
                end
                if math.abs(t:getRenderYOffset() + surf - base) < 1 then return true end
            end
        end
    end
    return false
end

-- ---------------------------------------------------------------- 水面（使用者 2026-11-13 選 pond=do、cost=shovel）
-- 水面是原版的水面地板（一般 IsoObject，不是 IsoThumpable）：擋人、擋殭屍，能取（髒）水、釣魚，殭屍不打。
Place.NATURAL = "blends_natural_01" -- 天然地面（草地、泥土、沙）的圖名開頭
Place.DIRT = "blends_natural_01_64" -- 原版拆掉 z ≤ 0 的地板換成泥土（ISDismantleAction.lua:82-88）

-- 挖水面時這一件可以跟著消失：草、草地疊圖、不是樹的植被（原版 addFloor 自己拆的那幾種，IsoGridSquare.java:4730-4747；
-- 只帶 canBeRemoved 的草 addFloor 不拆，Place.dig 先拆）。本工具蓋的植物不算：不替玩家清，退料會跟著不見。
-- allowVeg＝true（水面）照改版前：只帶 canBeRemoved 或 vegitation 的都清。種樹傳 false：不清帶 canBeCut 的灌木與植被。
local function soft(o, allowVeg)
    local p = o:getProperties()
    if not p or o:getType() == T.tree then return false end
    if o:hasModData() and o:getModData().builderEntry then return false end
    if (p:has(F.canBeRemoved) and (allowVeg or not p:has(F.canBeCut))) or (allowVeg and p:has(F.vegitation)) then return true end
    local spr = o:getSprite()
    local name = spr and spr:getName()
    return name ~= nil and name:sub(1, 20) == "blends_grassoverlays"
end

-- 能不能在 sq 挖水面：只在一樓（z＝0）；已經是水 SAME_TILE；地板要是天然地面、不是本工具蓋的地板（IsoThumpable：帳本的退料
-- 會跟著不見），不然 NOT_NATURAL；格上有人、殭屍、動物 OCCUPIED；地上有物品、屍體，或有草與植被以外的東西（含樹）不挖（BLOCKED）：
-- 不替玩家清東西，地上的物品不會被水吞掉。地板上掛著本工具的地面覆蓋（記號 builderOverlays，Place.attach）也不挖：地板
-- 一拆覆蓋和它的退料就跟著不見。車子壓著由 Place.check 開頭擋（VEHICLE）
local function waterOk(sq)
    if sq:getZ() ~= 0 then return false end
    if sq:has(F.water) then return false, "SAME_TILE" end
    local floor = sq:getFloor()
    local fs = floor and floor:getSprite()
    local fname = fs and fs:getName()
    if not fname or fname:sub(1, #Place.NATURAL) ~= Place.NATURAL or instanceof(floor, "IsoThumpable") then
        return false, "NOT_NATURAL"
    end
    local hung = floor:hasModData() and floor:getModData().builderOverlays
    if type(hung) == "table" then
        for _ in pairs(hung) do return false end
    end
    if not sq:getMovingObjects():isEmpty() then return false, "OCCUPIED" end
    if not (sq:getWorldObjects():isEmpty() and sq:getStaticMovingObjects():isEmpty()) then return false end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if o ~= floor and not soft(o, true) then return false end
    end
    return true
end

-- 能不能在 sq 種樹：只在一樓戶外（TREE_OUTDOOR）；天然草地或泥土、不是本工具鋪的地板、不是黏土（NOT_NATURAL）；
-- 沒有人、殭屍或動物（OCCUPIED）；不擋樓梯出入口；格上除地板外只有野生的草與草地疊圖（不放行灌木、樹、家具或本工具植物）。
-- 坡道與車輛在 Place.check 開頭已擋
local function treeOk(sq)
    if sq:getZ() ~= 0 or not sq:isOutside() then return false, "TREE_OUTDOOR" end
    local floor = sq:getFloor()
    local fs = floor and floor:getSprite()
    local fname = fs and fs:getName()
    local fp = fs and fs:getProperties()
    local foot = fp and fp:get("FootstepMaterial")
    if not fname or fname:sub(1, #Place.NATURAL) ~= Place.NATURAL or instanceof(floor, "IsoThumpable")
        or (foot ~= "Grass" and foot ~= "Dirt") or fp:get("FloorMaterial") == "Clay" then
        return false, "NOT_NATURAL"
    end
    if not sq:getMovingObjects():isEmpty() then return false, "OCCUPIED" end
    if hasCrop(sq) then return false end -- 農作物有 Lua 行為（原版農耕系統記著它），不壓在上面種
    if buildUtil.stairIsBlockingPlacement(sq, true, nil) then return false end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if o ~= floor and not soft(o, false) then return false end
    end
    return true
end

-- 單機：伺服器與畫面在同一個 Lua，引擎不會對 addFloor 觸發 OnObjectAdded（只有客戶端收到 AddItemToMap 才觸發，
-- AddItemToMapPacket.java:94），照客戶端那一份重畫水面幾何（client/MinidoracatBuilder/Pond.lua）
local function redraw(obj)
    if isClient() or isServer() then return end
    local Pond = MinidoracatBuilder.Pond
    if Pond and obj then Pond.onObjectAdded(obj) end
end

-- 本工具挖的水面：記號 builderEntry 就是現在的圖，圖帶 water 旗標（Dismantle.ours 認它；伺服器另外查地板帳本，
-- Place.refundOf）。先看 modData：地圖物件多半沒有，一區拆除整區掃時一次引擎呼叫就返回
function Place.dug(obj)
    if not obj:hasModData() then return false end
    local e = obj:getModData().builderEntry
    if not e then return false end
    local spr = obj:getSprite()
    return spr ~= nil and spr:getName() == e and spr:getProperties():has(F.water)
end

-- 帶本 MOD 記號的坡道一片：一般物件（不是 IsoThumpable，Place.build），記號 builderEntry＝那一組的頭片名，圖帶斜面屬性。
-- 記號被改過、圖和記號對不上的不算（只看物件與圖，不碰世界）。記號只決定客戶端右鍵選單與一區拆除列不列
-- （Dismantle.kindOf）；伺服器不看記號：找片照圖與位置（Dismantle.find、Place.rampOrigin），「是不是本 MOD 蓋的」、
-- 退多少只看頭片那格那一筆帳本（Place.refundOf）
function Place.ramp(obj)
    if instanceof(obj, "IsoThumpable") or not obj:hasModData() then return false end
    local e = obj:getModData().builderEntry
    local spr = e and obj:getSprite()
    return spr ~= nil and spr:getProperties():has("SlopedSurfaceDirection") and Entry.rampHead(spr:getName()) == e
end

-- 坡道任一片（一般物件，圖在湊得成整組的一組裡）→ 那一組頭片那格的 x, y, z 與 Entry.rampSet；只看圖與位置，不看記號。
-- IsoThumpable（舊版當地板蓋的）、湊不成整組的片、不在格子上的回 nil
function Place.rampOrigin(obj)
    if instanceof(obj, "IsoThumpable") then return nil end
    local spr = obj:getSprite()
    local name = spr and spr:getName()
    local head = name and Entry.rampHead(name) -- 先只看圖（照名稱快取）：每件被移除的物件都會來，絕大多數到這裡就結束
    local set = head and Entry.rampSet(Entry.sprite(head))
    local sq = set and obj:getSquare()
    if not sq then return nil end
    for i = 1, set.n do
        if set.parts[i]:getName() == name then
            return sq:getX() - (i - 1) * set.dx, sq:getY() - (i - 1) * set.dy, sq:getZ(), set
        end
    end
    return nil
end

-- 格上有沒有叫 name 的物件
local function named(sq, name)
    local objects = sq and sq:getObjects()
    for i = 0, (objects and objects:size() or 0) - 1 do
        local s = objects:get(i):getSprite()
        if s and s:getName() == name then return true end
    end
    return false
end

-- sq 上叫 name 的那件是不是某一組坡道或樓梯補的平台（Place.build 的 platform 那格；框選用：那一組收進藍圖時平台跟著
-- 整組一起蓋，Capture）。只看圖與位置、不看記號：
--   坡道：某一組最上面那片（Entry.rampTop）在這格往下坡方向一格、下一層，name 是那一組會補的平台圖（set.deck）
--   樓梯：下一層、頂片往上爬那一側有一座湊得成整組的樓梯（頂片、中片、底片的圖照 Entry.cells），name 是它會補的平台圖
-- 是的話回 那一組的錨點 x, y, z（坡道頭片、樓梯頂片：藍圖記那一組的位置），框選讀到後記成那一組的那一片的 x, y 與圖名
-- （坡道頭片、樓梯底片，同一層）；否則 nil
local RAMP_STEPS = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
function Place.deckOwner(name, sq)
    local ramp = Entry.isRampDeck(name)
    if not (ramp or name == Entry.STAIR_FLOOR) then return nil end
    local cell, x, y, z = getCell(), sq:getX(), sq:getY(), sq:getZ() - 1
    for _, d in ipairs(RAMP_STEPS) do
        local below = cell:getGridSquare(x - d[1], y - d[2], z)
        local objects = below and below:hasSlopedSurface() and below:getObjects()
        for i = 0, (objects and objects:size() or 0) - 1 do
            local o = objects:get(i)
            local s = o:getSprite()
            local dx, dy
            if s then dx, dy = Entry.rampTop(s) end -- Kahlua 的 a and f() 只留一個回傳值
            if dx == d[1] and dy == d[2] then
                local hx, hy, hz, set = Place.rampOrigin(o)
                -- 頭片要真的在（被砸、被燒掉的殘組不算：框選收不到坡道，平台要照一般地板收）
                if hx and set.deck == name and named(cell:getGridSquare(hx, hy, hz), set.parts[1]:getName()) then
                    return hx, hy, hz, hx, hy, set.parts[1]:getName()
                end
            end
        end
    end
    if ramp then return nil end
    -- 樓梯：W 型的頂片在平台東邊一格、底片再往東兩格；N 型往南（Entry.cells 的 platform 在頂片前一格）
    for _, d in ipairs({ { 1, 0 }, { 0, 1 } }) do
        local bx, by = x + 3 * d[1], y + 3 * d[2]
        local objects = cell:getGridSquare(bx, by, z)
        objects = objects and objects:getObjects()
        for i = 0, (objects and objects:size() or 0) - 1 do
            local s = objects:get(i):getSprite()
            local t = s and s:getType()
            if t == T.stairsBW or t == T.stairsBN then
                local c = Entry.cells(s)
                local top, mid, plat = c[1], c[2], c[4]
                if plat and plat[5] == "platform" and plat[1] == -d[1] and plat[2] == -d[2] and plat[4]:getName() == name
                    and named(cell:getGridSquare(x + d[1], y + d[2], z), top[4]:getName())
                    and named(cell:getGridSquare(x + 2 * d[1], y + 2 * d[2], z), mid[4]:getName()) then
                    return x + d[1], y + d[2], z, bx, by, s:getName()
                end
            end
        end
    end
    return nil
end

-- 填平換回哪張：挖之前記的地板（builderWater；照挖的條件只收天然地面、圖還在）；沒記到或不對的換泥土
function Place.waterBase(obj)
    local b = obj:hasModData() and obj:getModData().builderWater
    if type(b) == "string" and b:sub(1, #Place.NATURAL) == Place.NATURAL and Entry.sprite(b) then return b end
    return Place.DIRT
end

-- 照原版 addFloor 在「沒有地板」的格子放一片（挖與填平都先拆掉舊的）：它清這一格的水面幾何、送給客戶端
-- （IsoGridSquare.java:4726-4795）。引擎丟的例外 Kahlua 只記 log、回 nil，新地板這時可能已經加進格子但還沒重算、
-- 還沒送出（加入物件在前）：這種半套的一律拿掉，回 nil，由呼叫端退回確定的狀態，不當成放好了
local function layFloor(sq, name)
    local obj = sq:addFloor(name)
    if obj and sq:getObjects():contains(obj) then return obj end
    local left = sq:getFloor()
    if left then sq:transmitRemoveItemFromSquare(left, false) end
    return nil
end

-- 挖（伺服器）：記下原本的地板圖名，拆掉格上的草、植被與原地板（只拆這一格，Place.clearFloor；waterOk 已確定格上只有
-- 這些），再放水面。物件已經送出，記號另外 transmitModData（存檔跟著物件）。伺服器在地板帳本記一筆空的退料：這片是不是
-- 本工具挖的以帳本為準（Place.refundOf）。水面放不上去：補回原本的地面（補不上就把拆掉的那片原地板放回去）再報錯。
-- 放上去就記進 placed（{ water = 物件 }，同 Place.attach 的紀錄），後面出錯時 Place.undo 換回地面。不登記水面 zone
-- （那一帶會沒有「釣魚」）
function Place.dig(sq, spr, placed)
    local floor = sq:getFloor()
    local fs = floor and floor:getSprite()
    local base = fs and fs:getName()
    Place.repush(sq, nil) -- 區域資料補推：下面先拆地板再放水面，引擎各送一次更新，中間那次（沒有地板）也可能只記進一份
    Place.clearFloor(sq)
    local obj = layFloor(sq, spr:getName())
    if not obj then
        if not layFloor(sq, base or Place.DIRT) and floor then sq:transmitAddObjectToSquare(floor, -1) end
        error("water not placed at " .. sq:getX() .. "," .. sq:getY())
    end
    if placed then placed[#placed + 1] = { water = obj } end
    -- 這一格不再長東西（同 placeFloor）：侵蝕照挖之前的天然地面分了類，時間到會在水面上長出草木
    sq:disableErosion()
    if isServer() then sendServerCommand("erosion", "disableForSquare", { x = sq:getX(), y = sq:getY(), z = sq:getZ() }) end
    local md = obj:getModData()
    md.builderEntry, md.builderWater = spr:getName(), base
    obj:transmitModData()
    local Floors = MinidoracatBuilder.Floors
    if Floors then Floors.put(obj, {}) end
    redraw(obj)
    return obj
end

-- 填平（伺服器）：移除水面、換回原本的地面。移除時引擎丟的例外 Kahlua 只記 log：確認已經不在格子上才補地；原本的地面
-- 補不上去就補泥土；兩張都補不上（addFloor 本身壞了）就把水面照原樣放回去、帳本重記，再報錯，不留一格沒有地板
function Place.fill(obj)
    local sq = obj:getSquare()
    local base = Place.waterBase(obj)
    Place.repush(sq, nil) -- 區域資料補推：同 Place.dig，先拆水面再補地
    sq:transmitRemoveItemFromSquare(obj, false)
    if sq:getObjects():contains(obj) then error("water not removed at " .. sq:getX() .. "," .. sq:getY()) end
    local floor = layFloor(sq, base) or layFloor(sq, Place.DIRT)
    if not floor then
        sq:transmitAddObjectToSquare(obj, -1)
        local Floors = MinidoracatBuilder.Floors
        if Floors then Floors.put(obj, {}) end
        error("no floor after filling water at " .. sq:getX() .. "," .. sq:getY())
    end
    redraw(floor)
end

-- 能不能在 sq 放 spr（種類 kind）。成功回 true 與桌面高度（放在桌上、疊上去的物件要墊高，原版搬家具算的）；
-- 失敗回 false 與原因碼（游標分原因說；nil＝其他，Check.item 回 BLOCKED）：
--   SAME_TILE：同一格已經有同一張圖（不是可疊的）。VEHICLE：車子壓著。OCCUPIED：會擋路的東西那格有人、殭屍或動物。
--   STACK_FULL：可疊的箱子疊到原版的高度上限（Check.item 另外用它擋「這一格已經有 8 種檯面高度」，Place.surfaceFull）。
--   NOT_SURFACE：可疊的箱子放在可疊、卻不是桌面的箱子上。
--   NOT_NATURAL：樹叢、樹籬、墓碑這類（MoveType 是 Vegitation）放在不是天然地面的地板上；水面挖在不是天然地面的格子（waterOk）。
--   SQUARE_FULL：同格放置或放到檯面上時這一格已經到沙盒的上限。SURFACE_TAKEN：檯面上已經有東西。
--   NO_SURFACE：放到檯面上模式、沒有檯面且地上也放不下。
-- player 只給原版搬家具的判斷讀玩家所在格（窗上物件）；擺放技能與工具不查（placeTool 已清掉）。
-- role：多格項目裡這一格的角色（Entry.cells 第 5 欄；樓梯、坡道有）。planned：見 Place.roofAt。
-- replacing：要被原地替換掉的那件（Check.item 的 info.replace.obj）：它佔的格邊、它的實心與擋放置都不算擋；
-- 同一張圖照樣擋（同一張不算替換）。原版搬家具的判斷（IsMoveAble）不能叫它跳過，照舊看整格。
-- overlap：true＝同格放置（overlapOk），照原本的規則放得下就照原本的，放不下才照同格放置；2＝放到檯面上（topOk），
-- 屬於 Place.OVERLAP 時先找檯面墊高，沒檯面再照原規則放地上；成功且照模式放置時第三個回傳值是 true；和 replacing 不會同時有。
function Place.check(kind, spr, sq, ...)
    local player, role, planned, replacing, overlap = ...
    if sq:hasSlopedSurface() and not slopeOk(kind, spr) then return false end
    if kind == "dig" then return MinidoracatBuilder.Basement.checkCell(sq, role, spr) end
    if kind == "stairs" then return stairsOk(spr, sq, role) end
    if kind == "ramp" then return rampOk(spr, sq, role) end
    if sq:isVehicleIntersecting() then return false, "VEHICLE" end
    if kind == "water" then return waterOk(sq) end
    if kind == "tree" then return treeOk(sq) end
    if overlap ~= true and overlap ~= 2 then overlap = false end -- Kahlua 少傳的參數不保證是 nil（家族 pitfalls）：只認 true 或 2
    local p = spr:getProperties()
    -- 可疊的（IsStackable：軍用箱、紙箱這類）同一張也能疊，高度交給下面原版搬家具的判斷
    if not p:has("IsStackable") and hasSprite(sq, spr:getName()) then return false, "SAME_TILE" end
    if kind == "floor" and hasCrop(sq) then return false end
    local host = Place.host(sq, spr, kind)
    if host or Rules.onFloor(kind, spr) then
        -- 掛上去（Place.attach）：那一件上還沒有同一張（地圖原有的也算）、附加圖還沒滿。地面覆蓋要有地板；地面覆蓋與牆角的
        -- 線條（Place.lineHost）不蓋在高草、樹上；牆面疊圖那條邊沒有牆時不走這裡，往下照獨立物件判斷
        if host and attachedAt(host, spr:getName()) then return false, "SAME_TILE" end
        return host ~= nil and attachedCount(host) < MAX_ATTACHED and (Rules.onWall(kind, spr) ~= nil or not vegetation(sq))
    end
    if kind == "floor" then return Place.floorAt(sq:getX(), sq:getY(), sq:getZ(), planned) end
    if kind == "roof" then return Place.roofAt(sq:getX(), sq:getY(), sq:getZ(), planned) end
    if kind == "curtain" then return curtainOk(spr, sq) end
    if Entry.EDGE[kind] then
        local n, w = Entry.edges(kind, spr)
        -- 樓梯格只擋自己行進方向那條邊（門、窗放進現成的框也一樣），側邊與柱子照一般格子：原版只擋同方向
        -- （ISBuildUtil.lua:446-451，不帶 doAdjacent 只看這一格）。入口、出口那條邊由下面帶隔壁格的那次查
        if (n and buildUtil.stairIsBlockingPlacement(sq, false, true))
            or (w and buildUtil.stairIsBlockingPlacement(sq, false, false)) then
            return false
        end
        local refused, dirtN, dirtW = basement(sq, spr, n, w)
        if refused then return false end
        if kind == "door" and not Rules.grouped(p) then
            -- 門要放進同方向、還沒有門的門框（原版 isValidPerSquare：有門框、沒有門），開門的圖也要在。滑門沒有門框時
            -- 也認牆頂橫條（Rules.slidingDoor；tallFrame 另查那條邊沒有擋路的牆）。橫條放的時候不查樓梯出入口、多格家具，
            -- 這裡查；西邊同格有牆角柱時引擎不記西牆（IsoRegions.java:336），裝了也不算室內，不認。
            -- 柵欄門（Rules.gate）沒有門框時照下面一般格邊判斷：那條邊空著就能蓋（原版配方的 dontNeedFrame，
            -- ISBuildIsoEntity.lua:302-310）。車庫門、雙開門（開門的圖由 Entry.doorSet 驗）照下面一般格邊判斷：車庫門本身
            -- 帶牆屬性，雙開門原版配方也不要門框（entity_wood_doubledoor.txt 的 dontNeedFrame）
            if not doorPairExists(spr) then return false end
            local slide = Rules.slidingDoor(p) and Rules.SLIDING_FRAME or nil -- nil：tallFrame 不認
            local function framed(north)
                return doorFrameAt(sq, north)
                    or (tallFrame(sq, north, slide) and not buildUtil.stairIsBlockingPlacement(sq, true, north)
                        and not splitsGrid(sq, north, not north, nil) and (north or not sq:has(F.WallSE)))
            end
            if (n and sq:getDoor(NS) == nil and sq:getWindow(NS) == nil and framed(true))
                or (w and sq:getDoor(EW) == nil and sq:getWindow(EW) == nil and framed(false)) then
                return true
            end
            if not Rules.gate(p) then return false end
        end
        -- 一般的窗要放進同方向、還沒有窗的窗框；沒有窗框時同形狀的牆飾或雙開門框牆也行（tallFrame，全高窗原版沒有窗框牆）。
        -- 牆型窗（Rules.framedWindow：窗本身就是一整面牆，地圖也不另放窗框）照下面一般格邊判斷：那條邊已經有窗框（地圖的或
        -- 本工具蓋的）、牆、窗時 edgeTaken 擋下，不疊兩層框（BLOCKED）。雙開門框牆上有窗時門放不進（上面門分支）
        if kind == "window" and not Rules.framedWindow(spr) then
            local shape = p:get("WindowShape")
            return (n and sq:getWindow(NS) == nil and (sq:has(F.WindowN) or tallFrame(sq, true, shape)))
                or (w and sq:getWindow(EW) == nil and (sq:has(F.WindowW) or tallFrame(sq, false, shape)))
        end
        -- 不擋樓梯：底片前面、頂片上一層出口那條邊不能蓋（原版木牆、門框都查，ISWoodenWall.lua:129、
        -- ISWoodenDoorFrame.lua:46、ISBuildUtil.lua:438-480）
        if (n and buildUtil.stairIsBlockingPlacement(sq, true, true))
            or (w and buildUtil.stairIsBlockingPlacement(sq, true, false)) then
            return false
        end
        -- 樓上的牆要踩在地板上（ISWoodenWall:isValid），或疊在正下方同一條邊的牆上、靠著同一層的屋頂片；牆角柱看兩面牆（wallHeld）
        if not floorUnder(sq) and not sq:hasFloor(n) and not wallHeld(sq:getX(), sq:getY(), sq:getZ(), kind, spr, n, w) then
            return false
        end
        if not n and not w then return not has(sq, F.WallSE, replacing) end -- 柱子
        return not ((n and edgeTaken(sq, true, replacing, dirtN)) or (w and edgeTaken(sq, false, replacing, dirtW))
            or splitsGrid(sq, n, w, replacing))
    end
    -- 會擋路的東西：格上有人、殭屍或動物，或會擋到樓梯時不放（原版 isFree(true)、stairIsBlockingPlacement）
    if p:has(F.solid) or p:has(F.solidtrans) then
        if not sq:getMovingObjects():isEmpty() then return false, "OCCUPIED" end
        if buildUtil.stairIsBlockingPlacement(sq, true, nil) then return false end
    end
    local noSurface = false
    if overlap == 2 and Place.OVERLAP[kind] then
        local fits, val = topOk(kind, spr, sq)
        if fits then return true, val, true end
        if val == "NO_SURFACE" then
            noSurface = true
        elseif val ~= nil then
            return false, val
        end
    end
    if p:has("IsMoveAble") then
        -- 原版搬家具放下的判斷（地板、桌面、掛牆要有牆、窗上物件要有窗框、地毯不疊、箱子疊多高…），伺服器能跑。
        -- 成功時回的不一定是 true（掛牆時回那面牆），照真假看。
        local props = ISMoveableSpriteProps.new(spr)
        -- 不要求原版的擺放技能與工具（設計稿：工具照 Cost）：placeTool 是 nil 時 hasRequiredSkill／hasTool 都放行（:1956-1961）
        props.placeTool = nil
        if not props:canPlaceMoveableInternal(player, sq, nil) then
            -- 原版只讓這類放在圖名以 blends_natural 開頭的地面（ISMoveableSpriteProps.lua:1892-1896）：說地面不對，不叫玩家清空
            if props.type == "Vegitation" then
                local floor = sq:getFloor()
                local fs = floor and floor:getSprite()
                local fname = fs and fs:getName()
                if fname and string.sub(fname, 1, 14) ~= "blends_natural" then return false, "NOT_NATURAL" end
            end
            -- 同格放置模式：格上有東西而放不下的，照同格放置放（畫好高度的圖不墊高）。樓梯頂照原版不放（:1779）
            if overlap == true and not props:isSquareAtTopOfStairs(sq) then
                local fits, why = overlapOk(kind, spr, sq)
                if fits then return true, 0, true end
                if why then return false, why end
            end
            -- 疊到頂：照原版疊箱子那一支的條件重算一次，只差高度
            if props.isStackable and props.isTable and props.surface and sq:has("IsTable") and not sq:has("IsTableTop")
                and not sq:has("IsHigh") and props:getTotalTableHeight(sq) + props.surface > STACK_MAX then
                return false, "STACK_FULL"
            end
            -- 下面那件可疊卻不是桌面（例：UMCTP 畫好高度的半箱 industry_ddd_02_32）：說下面那件撐不住東西，不叫玩家清空。
            -- 只在原版疊放那一支本來走得到時才這樣說：自己可疊、是桌面、有 Surface，有地板、不在樓梯頂
            -- （ISMoveableSpriteProps.lua:1743-1745,1772,1779）；自己不是桌面的（半箱本身）放在哪都疊不上，照舊沒有原因碼。
            -- 原地替換（replacing）時也不說：擋住的可能是要換掉的那件
            if props.isStackable and props.isTable and props.surface and not replacing and sq:getFloor()
                and not props:isSquareAtTopOfStairs(sq) and sq:has("IsStackable") and not sq:has("IsTable") then
                return false, "NOT_SURFACE"
            end
            return false, (noSurface and not props:isSquareAtTopOfStairs(sq)) and "NO_SURFACE" or nil
        end
        return true, (props.isTableTop or props.isTable) and props.yOffsetCursor or 0
    end
    if vegetation(sq) or not (floorUnder(sq) or Place.trimSide(kind, spr, sq:getX(), sq:getY(), sq:getZ())) then return false end
    -- 實心或擋放置的東西（含不能搬的實心容器）不疊在已經實心、已經擋放置的格子上
    if kind == "solid" or kind == "container" or p:has(F.solid) or p:has(F.solidtrans) then
        local solid = replacing and (has(sq, F.solid, replacing) or has(sq, F.solidtrans, replacing))
            or (not replacing and (sq:isSolid() or sq:isSolidTrans()))
        if not solid and not (has(sq, "BlocksPlacement", replacing) and not sq:has(F.canBeRemoved)) then return true end
        if overlap ~= true then return false, noSurface and "NO_SURFACE" or nil end
        local fits, why = overlapOk(kind, spr, sq)
        return fits, fits and 0 or why, fits
    end
    return true
end

-- ---------------------------------------------------------------- 建立
local function finish(sq, obj, ...)
    local index = ...
    sq:AddSpecialObject(obj, index or -1) -- 會呼叫 addToWorld，照 sprite 的 container 屬性建容器（IsoObject.java:4491-4493）
    obj:setExplored(true) -- 所以排在這之後：蓋出來的容器不生戰利品（ISBuildIsoEntity.lua:745-746）
    Place.fitContainers(obj) -- 容器也是 addToWorld 建的；容量跟著下一行送給玩家
    obj:transmitCompleteItemToClients()
end

-- 拆了退什麼＝付的扣掉 fee（電器費、能撿起的地磚的材質料，拆了不退，Cost.of）
local function refundable(cost)
    local out, fee = {}, cost.fee or {}
    for ft, n in pairs(cost.items) do
        local v = n - (fee[ft] or 0)
        if v > 0 then out[ft] = v end
    end
    return out
end

-- 一樓以下（含地下室）的地板：buildMaterials 留空，也不給原版搬動工具拆（isDismantable＝false）；本工具會拆的退料記在
-- 伺服器的地板帳本（Floors）。
local function groundFloor(obj, sq)
    if sq:getZ() > 0 then return false end
    if obj:isFloor() then return true end
    local spr = obj:getSprite()
    return spr ~= nil and spr:getProperties():has(F.solidfloor)
end
Place.groundFloor = groundFloor

-- 這一格除了 obj 之外還有 IsoThumpable 的地板（照建的時候設的 isFloor）
local function otherFloor(sq, obj)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if o ~= obj and instanceof(o, "IsoThumpable") and o:isFloor() then return true end
    end
    return false
end

-- 車庫門、雙開門的第一片（車庫門頭片、雙開門第 1 片），照引擎找同一組的方式（IsoDoor.getGarageDoorFirst、getDoubleDoorObject，
-- IsoDoor.java:2785-2843,3146-3161）；不是 IsoDoor、不成組、找不到第一片回 nil。第一片開關時不搬格（車庫門只換圖、雙開門
-- 只搬第 2、3 片，IsoDoor.java:2650-2754,3191-3217），所以整組的記號與帳本都放在它身上
function Place.doorAnchor(obj)
    if not instanceof(obj, "IsoDoor") then return nil end
    if IsoDoor.getGarageDoorIndex(obj) ~= -1 then
        local a = IsoDoor.getGarageDoorFirst(obj) -- 找不到頭片時回自己（:3146-3161）
        return a ~= nil and IsoDoor.getGarageDoorIndex(a) == 1 and a or nil
    end
    local i = IsoDoor.getDoubleDoorIndex(obj)
    if i == -1 then return nil end
    return i == 1 and obj or IsoDoor.getDoubleDoorObject(obj, 1)
end

-- 本 MOD 蓋的車庫門、雙開門的一片：第一片帶記號（builderEntry）。雙開門開關時第 2、3 片換成新物件、記號不跟過去
-- （IsoDoor.java:2738-2742），所以只看第一片。只給介面列、找物件用；退不退料只看伺服器帳本（Place.refundOf）
function Place.ourDoor(obj)
    local a = Place.doorAnchor(obj)
    return a ~= nil and a:hasModData() and a:getModData().builderEntry ~= nil
end

-- 世界上的車庫門、雙開門任一片（開著、關著，誰蓋的都行）→ 整組：{ e = 項目 ID（第一片關著的圖名，Entry.doorItem），
-- x, y, z = 第一片那格（錨點）, w = 片數（車庫門照實際連著的片數；雙開門 4）, garage, north, objects = 各片 }。
-- 第一片找不到、片數不完整（雙開門少片、車庫門少於 2 片）或圖湊不成整組回 nil。照圖擷取、介面列用
function Place.doorGroup(obj)
    local a = Place.doorAnchor(obj)
    local spr = a and a:getSprite()
    local e = spr and Entry.doorItem(spr:getName())
    if not e then return nil end
    local garage = IsoDoor.getGarageDoorIndex(a) ~= -1
    local list = garage and buildUtil.getGarageDoorObjects(a) or buildUtil.getDoubleDoorObjects(a)
    if #list < (garage and 2 or 4) then return nil end
    local sq = a:getSquare()
    return { e = e, x = sq:getX(), y = sq:getY(), z = sq:getZ(), w = #list, garage = garage, north = a:isNorth(), objects = list }
end

-- 拆了退什麼（Server.dismantle 與伺服器的原地替換讀，只在伺服器）：燈、家電（Place.keyed）照伺服器帳本；一樓以下的地板照
-- 地板帳本，現在的圖和蓋的時候一樣、這一格只有它一片地板才退；其他照 buildMaterials。單機讀檔時帳本建好之前讀進來、
-- 還沒搬的舊地板照 buildMaterials（Place.migrate）。本工具挖的水面也照地板帳本認（Place.dig 記的那筆，圖要一樣），
-- 不收料所以退空表。車庫門、雙開門照伺服器帳本那一組的一筆（Place.build；obj 是哪一片都行），坡道照頭片那格那一筆
-- （Place.rampOrigin 照圖與位置推頭片格，不看記號；某片被別的方式移走後那一筆是空表，見 Place.onAboutToBeRemoved）。
-- 都沒有回 nil。buildMaterials 只有 IsoThumpable 有（IsoThumpable.java:179,187；原版地板是一般 IsoObject，沒有這兩個方法）
function Place.refundOf(obj)
    local door = Place.doorAnchor(obj)
    if door then
        local Ledger = MinidoracatBuilder.Ledger
        return Ledger and Ledger.getDoor(door) or nil
    end
    local x, y, z, set = Place.rampOrigin(obj)
    if x then
        local Ledger = MinidoracatBuilder.Ledger
        return Ledger and Ledger.getRamp(x, y, z, set.parts[1]:getName()) or nil
    end
    if Place.keyed(obj) then
        local Ledger, Dismantle = MinidoracatBuilder.Ledger, MinidoracatBuilder.Dismantle
        local mats = Ledger and Ledger.get(obj)
        if mats and Dismantle then mats = Dismantle.lightRefund(obj, mats) end
        return mats
    end
    if Place.dug(obj) then
        local Floors = MinidoracatBuilder.Floors
        local e = Floors and Floors.get(obj)
        return e and e.s == obj:getSprite():getName() and e.i or nil
    end
    local sq = obj:getSquare()
    local thump = instanceof(obj, "IsoThumpable")
    if not (sq and sq:getZ() <= 0 and obj:isFloor()) then return thump and obj:getBuildMaterials() or nil end
    local Floors = MinidoracatBuilder.Floors
    local e = Floors and Floors.get(obj)
    if e then
        local spr = obj:getSprite()
        return spr and e.s == spr:getName() and not otherFloor(sq, obj) and e.i or nil
    end
    if isServer() or not thump or not obj:hasBuildMaterials() then return nil end -- 專用伺服器讀格子前就建好帳本，都搬過了
    return obj:getBuildMaterials()
end

local function wipe(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    for i = 1, #keys do t[keys[i]] = nil end
end

-- 退料寫在伺服器建立的 Java 欄位 buildMaterials（原版拆解讀它），一樓以下的地板改記在地板帳本（groundFloor）；
-- 退多少不看 modData
-- 門框照原版不給打（entity 門框腳本都是 isThumpable = false）：thumpable 的 IsoThumpable 會被 getSpecialWall 當成牆，
-- 門開著也走不過去（IsoGridSquare.java:3789-3803）
-- 樓梯照 Wood_Stairs 剛好 6 級、沒有建造加成時的血量：health 150＋最高相關技能等級 6 × skillBaseHealth 50
-- （stairs/entity_carpentry_stairs.txt；ISBuildIsoEntity.lua:666-677，等級越高原版越耐打）
-- 水井與手壓水泵照牆：圖沒有搬運重量與材質，走下面實心物件的通則會是 50 血、每下扣 1
-- （原版地圖的井不是 IsoThumpable）
local HEALTH = { wall = 450, windowFrame = 450, fence = 300, stairs = 450, post = 450, well = 450 }
-- 會擋路（solid／solidtrans）的非格邊物件照原版搬家具放下，都打得壞，而且整格擋住（不然會被 getSpecialWall 當成格邊的牆）：
--   一般的：原版做成 IsoThumpable，一隻殭屍就能打（thumpDmg 1，IsoThumpable.java:1044-1056），血量＝搬運重量（沒寫當 50）
--   × 材質倍率（ISMoveableSpriteProps.lua:148,322-325,2379-2388；ISMoveableDefinitions.lua:688-690）。
--   地毯、掛牆物、放在桌上的：原版做成一般物件再設 movedThumpable（ISMoveableSpriteProps.lua:2330,2501-2504），血量 100、
--   每下扣「圍著打的殭屍數 ÷ 8」、最多 1，不足 1 的累積（IsoObject.java:207,5736-5748）；IsoThumpable 的 thumpDmg 預設就是 8
--   （IsoThumpable.java:106,1042-1056 同一算法）。這裡做成 IsoThumpable，和原版那種一般物件差在：受沙盒「殭屍破壞
--   建築」控制（IsoThumpable.java:1009）、玩家揮武器打得到（CombatManager.java:278-284）。
-- 回傳血量與 thumpDmg（nil＝不改預設）
local function solidHealth(p)
    local mt = p:get("MoveType")
    if mt == "FloorRug" or mt == "WallObject" or p:has("IsTableTop") then return 100, nil end
    local mat = p:get("Material")
    local m = mat and ISMoveableDefinitions:getInstance().getHealthDefinition(mat) or 1
    return (tonumber(p:get("PickUpWeight")) or 50) * m, 1
end
-- 照種類與圖塊算耐久與 thumpDmg（hp 是 nil＝照原版不打：門框、地板、不擋路的東西；dmg 是 nil＝不改預設），
-- 第三個值 true＝照建造者技能算的。牆類（牆、窗框、柱子、柵欄）有建造者時照原版同材質 entity、隨建造者當下技能（使用者
-- 核准卡 #224 ①；只用於新蓋的，階表見 Cost.tiersOf）：取「需求等級 ≤ 等級」最高一階的 health＋等級×skillBaseHealth
-- （ISBuildIsoEntity.lua:666-677，42.23 RC4 :673-684；bonusHealth 只乘沙盒倍率、不用）。等級低於最低一階的需求照需求算
-- （原版作弊建造的意圖，:656-664，石牆才不會 0）。沒有建造者（換回舊件、詳情沒傳玩家）、玻璃照 HEALTH
local function isSolid(kind, p) return not Entry.EDGE[kind] and (p:has(F.solid) or p:has(F.solidtrans)) end
local function durability(kind, spr, player)
    local p = spr:getProperties()
    if kind ~= "well" and isSolid(kind, p) then return solidHealth(p) end
    local row, perk
    if player then row, perk = Cost.tiersOf(kind, spr) end
    if not row then return HEALTH[kind], nil end
    local lv = math.max(player:getPerkLevel(Perks.FromString(perk)), row[1][1])
    local hp
    for i = 1, #row do
        if lv >= row[i][1] then hp = row[i][2] + lv * row[i][3] end
    end
    return hp, nil, true
end
-- 沙盒「殭屍打不壞」（ZombieProof，使用者 2026-11-01 選「不打，也不找路穿過」）：IsoThumpable 不給打，原生尋路把它當一般的牆
-- （getThumpableFor 看 isThumpable，IsoThumpable.java:1108-1141；nativeCode/SquareUpdateTask.java:334-381），玩家武器也打不到
-- （:1148-1157,1564），大錘不看它（ISDestroyCursor.lua:293-361）。爬行殭屍對低柵欄不看 isThumpable（:1111-1117），所以 thumpDmg
-- 也調到最大：每下只扣「圍著打的殭屍數 ÷ thumpDmg」（:1029-1041）。PROOF_DMG 減 0..3 同時是「照選項改過」的記號（引擎欄位、
-- 隨存檔，不靠 modData），減的數記改之前的樣子：1＝原本可打，2＝原本 thumpDmg 是 1（不然是預設 8）。關掉時照它還原，
-- 不重新分類（Rules 改版、圖塊換成損壞圖時分類會變）
local PROOF_DMG = 2147483647
local function proofDmg(thump, dmg) return PROOF_DMG - (thump and 1 or 0) - (dmg == 1 and 2 or 0) end
-- 沙盒「殭屍敲不破門」（ZombieProofDoors，使用者 2026-11-01 要求和上面分開）：門沒有不給打的旗標（IsoDoor.java:1042-1056），
-- 只能把耐久調高；maxHealth 沒有 setter（:2401,2639），關掉時夾回 maxHealth（建構子照圖塊設的，:807-821）
local DOOR_HP = 1000000000
local function proof(key) return Entry.settings()[key] == true end
-- 蓋好後的耐久, 目前沙盒下殭屍打不打得壞, 是不是隨 player 的技能（詳情用；數字和 thumpable、Place.build 同一份，
-- player 是建造者，nil＝固定值）。nil＝殭屍本來就不打
function Place.durabilityOf(kind, spr, ...)
    local player = ...
    local p = spr:getProperties()
    if kind == "door" then return spr:getName():find("fences", 1, true) and 100 or 500, proof("ZombieProofDoors") end -- IsoDoor.java:103,704-715
    if kind == "window" then return 50, false end -- IsoWindow.java:65,139-141：一律單層玻璃
    if kind == "light" or (kind == "container" and Place.applianceOf(spr)) then -- 一般物件，擋路的才打得壞（IsoObject.java:207）
        if not (p:has(F.solid) or p:has(F.solidtrans)) then return nil end
        return 100, proof("ZombieProof")
    end
    if kind == "ramp" or kind == "water" or kind == "curtain" or kind == "tree" then return nil end -- 樹是原版 IsoTree，不是本工具的耐久
    local hp, _, skilled = durability(kind, spr, player)
    if not hp then return nil end
    return hp, proof("ZombieProof"), skilled
end
-- 有限水（沙盒 FiniteWellWater，issue #34，使用者 2026-12-22 選定）：水井、手壓水泵改放本 MOD 同外觀、沒有 waterAmount 的圖
-- （Rules.wellFinite），掛起初空的水箱：400 公升、接雨係數 0.4（原版方形集雨箱，entity_raincollector.txt），只收水與髒水。
-- 雨水是髒水（FluidContainerUpdateSystem.java:73-77；fillsWithCleanWater 只能從實體腳本設）。伺服器每蓋一件重讀沙盒，只管之後蓋的
Place.WELL_CAP, Place.WELL_RAIN = 400, 0.4
function Place.wellName(kind, name)
    if kind ~= "well" or Entry.settings().FiniteWellWater ~= true then return name end
    return Rules.wellFinite(name) or name
end
-- 照原版加水箱（ClientCommands.lua:388-399）：放進世界之前掛，AddSpecialObject 登錄實體、送給玩家的物件帶著它，跟著存檔
-- （IsoObject.java:1357,1581 的實體旗標）
local function wellTank(obj)
    local f = ComponentType.FluidContainer:CreateComponent()
    f:setCapacity(Place.WELL_CAP)
    f:setContainerName("Well") -- 右鍵標題照原版井（entity_well.txt：「空井」「水（井）」）
    f:setRainCatcher(Place.WELL_RAIN)
    f:setWhitelist(FluidFilter.new():add(FluidType.Water):add(FluidType.TaintedWater))
    GameEntityFactory.AddComponent(obj, true, f)
end
local function thumpable(c, kind, north, player)
    local sq, spr = c.sq, c.spr
    local p = spr:getProperties()
    local name = Place.wellName(kind, spr:getName())
    -- 有限水的圖沒載入（檔號被別的 MOD 用掉）不退回原版無限水：Entry.resolve 已擋（WELL_TILES），這裡是最後一道
    if name ~= spr:getName() and not Rules.wellReady() then error("finite well tiles not loaded: " .. name) end
    local obj = IsoThumpable.new(getCell(), sq, name, north, {})
    local solid = isSolid(kind, p)
    -- 柱子照原版補的轉角柱（ISBuildUtil.lua:89-93）：轉角、不可穿過（IsoThumpable 預設 false，IsoThumpable.java:112）。
    --   不設轉角的話 north＝false 的柱子會被當成這一格的西牆，殭屍走過西邊那條線時把它當目標打（IsoGridSquare.java:3801
    --   getSpecialWall、:4027 testCollideSpecialObjects、IsoZombie.java:3665）。可穿過的話原生尋路找格邊能不能打時，
    --   遇到它就回「不能打」，連同一格的牆也遮掉（nativeCode/SquareUpdateTask.java:356-381 遇到第一個 IsoThumpable 就回）。
    --   斜走會被擋，和原版一樣（IsoThumpable.java:911-930）。擋格邊的圖 Rules 不列（BLOCKS_EDGE），柱子都不擋格邊
    local corner = kind == "post"
    -- 其餘屬性照原版 entity 建造推（ISBuildIsoEntity:setInfo，ISBuildIsoEntity.lua:620-637）
    obj:setCanPassThrough(not corner and not (p:has(F.solid) or p:has(F.solidtrans) or p:has(F.WallN)
        or p:has(F.WallNTrans) or p:has(F.WallW) or p:has(F.WallWTrans) or p:has(F.WallNW)))
    -- 只有實心（solid／solidtrans）的才擋整格，同原版搬家具放下（ISMoveableSpriteProps.lua:2379-2386）：擋整格的 IsoThumpable
    -- 會建實心車輛碰撞（IsoChunk.calcPhysics），只帶 BlocksPlacement 的裝飾人走得過、車卻撞上（issue #10）。樓梯照原版
    -- entity 建造（ISBuildIsoEntity.lua:624）照 BlocksPlacement：車撞樓梯另有形狀，不靠這個旗標
    obj:setBlockAllTheSquare(solid or (kind == "stairs" and p:has("BlocksPlacement")))
    obj:setIsHoppable(kind == "fence")
    obj:setIsDoorFrame(kind == "doorFrame")
    obj:setCorner(corner)
    obj:setCanBarricade(kind == "windowFrame")
    obj:setIsFloor(kind == "floor")
    local hp, dmg = durability(kind, spr, player)
    if proof("ZombieProof") then
        obj:setThumpDmg(proofDmg(hp ~= nil, dmg))
        obj:setIsThumpable(false)
    else
        if dmg then obj:setThumpDmg(dmg) end
        obj:setIsThumpable(hp ~= nil) -- 門框、地板、不擋路的東西照原版不打
    end
    obj:setIsDismantable(not groundFloor(obj, sq))
    -- 替換回滾是原件，不能套新上限或把已損耐久補滿。
    hp = c.restore and c.restore.maxHp or hp or 200
    obj:setMaxHealth(hp)
    -- 原地替換照舊件剩下的耐久比例（c.wear，Server.complete 給）：換一款不能順便修好被打壞的
    obj:setHealth(c.restore and c.restore.hp or (c.wear and math.max(1, math.floor(hp * c.wear)) or hp))
    if c.yoff and c.yoff ~= 0 then obj:setRenderYOffset(c.yoff) end -- 放在桌上（ISMoveableSpriteProps.lua:2468-2479）
    if not groundFloor(obj, sq) then
        local mats = obj:getBuildMaterials()
        for ft, v in pairs(refundable(c.cost)) do mats[ft] = tostring(v) end
    end
    obj:getModData().builderEntry = name
    -- 名稱一定要有：爬窗框時引擎拿 IsoThumpable 的名稱比 "Barbed Fence"（ClimbThroughWindowState.java:582），null 就
    -- NullPointerException、每幀一次、角色卡在窗框前（E2E builder-batch-1101rg2）。原版建造一律 setName（ISBuildUtil.lua:371）；
    -- 這裡用圖名（不是顯示名稱：物件名稱會存檔並同步）
    obj:setName(name)
    if Rules.wellBase(name) then wellTank(obj) end
    -- 水槽這類接水管的：照原版搬家具，放好要重新接水管才有水（ISMoveableSpriteProps.lua:2491-2494；IsoObject.java:2653-2657）
    if p:has(F.waterPiped) then obj:getModData().canBeWaterPiped = true end
    return obj
end

-- 地毯：原版建地板照名稱認（buildRecipeCode.lua:248,387），搬動照 MoveType 認（ISMoveableSpriteProps.lua:1884）。圖塊包的
-- 地毯沒有那個名稱、有的還帶 solidfloor（Rules.kindOf），兩種都認。Server.complete 換地板時掛回的地毯也照這份
function Place.isRug(name, p)
    return (name or ""):find("floors_rugs", 1, true) ~= nil or (p ~= nil and p:get("MoveType") == "FloorRug")
end
local function isRug(o, p) return Place.isRug(o:getTextureName(), p) end

-- Place.clearFloor 會拆掉的那件嗎：IsoThumpable 的地板照建的時候設的 isFloor 拆，不看現在的圖（地板帳本一格只記一筆，
-- Floors）；地毯留著；其他拆地板、可拆的覆蓋、水面、植被（樹除外）與草
function Place.clears(o)
    if instanceof(o, "IsoThumpable") and o:isFloor() then return true end
    local p = o:getProperties()
    if isRug(o, p) then return false end
    if p and (p:has(F.canBeRemoved) or p:has(F.solidfloor) or p:has(F.noStart) or p:has(F.taintedWater)
        or (p:has(F.vegitation) and o:getType() ~= T.tree)) then return true end
    return (o:getTextureName() or ""):find("blends_grassoverlays", 1, true) ~= nil
end

-- 照原版樓梯清掉的那件嗎（clearGrass）：草、可移除的植物；地毯留著（buildRecipeCode.lua:225-342）
function Place.grass(o)
    local p = o:getProperties()
    return p ~= nil and (p:has(F.canBeRemoved) or (p:has(F.vegitation) and o:getType() ~= T.tree)) and not isRug(o, p)
end

-- 施工會連著拆掉（clears＝Place.clears 或 Place.grass）、裡面還有東西的那件（原版的地板藏匿處、帶 canBeRemoved 的容器）：
-- 拆了東西就跟著沒了，Check.item 照它拒絕
function Place.losesItems(sq, clears)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if o:getContainerCount() > 0 and clears(o) then
            for k = 0, o:getContainerCount() - 1 do
                if not o:getContainerByIndex(k):isEmpty() then return true end
            end
        end
    end
    return false
end

-- 蓋這一格（kind、Check.item 格子的 role）會拆掉格上哪些舊東西：回判斷式（Place.clears＝地板那一套，Place.clearFloor；
-- 挖地入口的洞是 openHole，拆同一類。Place.grass＝樓梯、坡道片那一套，clearGrass），不拆回 nil。
-- 地板、池塘每格都拆；挖地入口的洞會拆；樓梯、坡道、挖地入口的落腳平台只在沒有實心地板時（placeStairs、placeRamp 補平台前）；
-- 樓梯片（挖地入口的三片也是）、坡道片清草
local STAIR_PART = { top = true, mid = true, bottom = true }
function Place.clearsAt(kind, role, sq)
    if kind == "floor" or kind == "water" then return Place.clears end
    if kind == "dig" and role == "hole" then return Place.clears end
    if role == "platform" and (kind == "stairs" or kind == "ramp" or kind == "dig") then
        if sq:has(F.solidfloor) then return nil end
        return Place.clears
    end
    if kind == "ramp" or ((kind == "stairs" or kind == "dig") and STAIR_PART[role]) then return Place.grass end
    return nil
end

-- 地板：照原版 floor.OnCreate（buildRecipeCode.lua:372-437），差別是先拆舊的再放新的（同一格先刪後加，索引才對得上），
-- 地毯留著、新地板插在地毯前面；沒有地毯時插回舊地板原本的位置（原版加在最後：同一格已有家具時
-- 地板排到家具後面，之後蓋的牆照「插在最後一個地板後面」也跟著排到家具後面，見 edgeIndex）。舊物件只拆這一格的那片：
-- 多格的一組照原版整組拆會動到沒驗證過的格子（IsoGridSquare.java:5933-5956）。拆哪些照 Place.clears。
-- 回新地板該插的位置，或 nil（加在最後）
function Place.clearFloor(sq)
    local objects, rug, at = sq:getObjects(), nil, nil
    for i = objects:size() - 1, 0, -1 do
        local o = objects:get(i)
        local p = o:getProperties()
        if Place.clears(o) then
            sq:transmitRemoveItemFromSquare(o, false)
            -- 由後往前拆：拆到地板記它的位置；之後拆掉它前面的東西，位置跟著往前一格
            if (instanceof(o, "IsoThumpable") and o:isFloor()) or (p and p:has(F.solidfloor)) then
                at = i
            elseif at then
                at = at - 1
            end
        elseif isRug(o, p) then
            rug = o
        end
    end
    return rug and objects:indexOf(rug) or at
end

local function placeFloor(sq, obj)
    local index = Place.clearFloor(sq)
    finish(sq, obj, index)
    sq:EnsureSurroundNotNull()
    sq:RecalcProperties()
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    DesignationZoneAnimal.addNewRoof(x, y, z)
    sq:getCell():checkHaveRoof(x, y)
    for zz = z - 1, 0, -1 do -- 下面幾層補格子並重算
        local below = getCell():getGridSquare(x, y, zz)
        if not below then
            below = IsoGridSquare.getNew(getCell(), nil, x, y, zz)
            getCell():ConnectNewSquare(below, false)
        end
        below:EnsureSurroundNotNull()
        below:RecalcAllWithNeighbours(true)
    end
    sq:clearWater()
    sq:disableErosion()
    if isServer() then sendServerCommand("erosion", "disableForSquare", { x = x, y = y, z = z }) end
    redraw(obj) -- 單機蓋在水面旁或水面上：周圍的水面幾何照新地板重畫（多人由客戶端的 Pond 處理）
end

-- 牆、柵欄、門框、窗框插在最後一個 solidfloor 物件後面；門插在同方向的門框、或同方向帶 cut 的物件（滑門的牆頂橫條；
-- 牆角柱不算）後面，都沒有照牆。引擎只在牆的位置比傳入的大時才把門往後移（IsoGridSquare.java:5907-5908），橫條緊接在
-- 地板後面時不移，所以自己找。照 42.22 原版建好後重插
-- （buildRecipeCode.lua:625-674 的 fenceOrWall／door／doorFrame／windowFrame OnCreate；42.22 更新說明「Fixed certain walls
-- visually overlapping objects when built behind them」），格上物件的順序和原版蓋的一樣。實機同一格先放櫃子再蓋北牆，
-- 牆排在櫃子前後畫面沒有差別（E2E pz42222-sp 的 wallOrder，42.22.2），所以這只是和原版一致，不是看得到的修正。
-- 柱子照原版補的轉角柱加在最後（ISBuildUtil.lua:96，原版沒有重插）。AddSpecialObject 接著照
-- placeWallAndDoorCheck 讓門排在牆後、牆排在門前（IsoGridSquare.java:5799-5811,5884-5918），42.21 與 42.22 相同。
-- 客戶端照伺服器那份的位置插（AddItemToMap 帶 getObjectIndex，IsoObject.loadFromRemoteBuffer）
local REINSERT = { wall = true, fence = true, doorFrame = true, windowFrame = true }
local function edgeIndex(sq, kind, north)
    local objects = sq:getObjects()
    if kind == "door" then
        local frame, cut = north and T.doorFrN or T.doorFrW, north and F.cutN or F.cutW
        for i = objects:size() - 1, 0, -1 do
            local o = objects:get(i)
            local p = o:getProperties()
            if o:getType() == frame or (p and p:has(cut) and not p:has(F.WallSE)) then return i + 1 end
        end
    end
    for i = objects:size() - 1, 0, -1 do
        local p = objects:get(i):getProperties()
        if p and p:has(F.solidfloor) then return i + 1 end
    end
    return -1
end

local function placeWindow(sq, obj, north, ...)
    local window = ...
    local index = -1
    local objects = sq:getObjects()
    local cut, shape = north and F.cutN or F.cutW, window and obj:getProperties():get("WindowShape")
    -- 窗、面向 S／E 的窗簾插在窗框（和窗）後面（ISMoveableSpriteProps.lua:2141-2170,2196-2210）；全高窗同樣插在同形狀的
    -- 牆飾或門框牆（tallFrame）後面。牆型窗沒有窗框，和牆一樣插在最後一個地板後面（地圖照讀檔順序，CellLoader.java:128-137）
    for i = 0, objects:size() - 1 do
        local p = objects:get(i):getProperties()
        if p and (p:has(north and F.WindowN or F.WindowW) or (shape and p:has(cut) and p:get("WindowShape") == shape)) then
            index = i + 1
        end
    end
    if index < 0 and window then index = edgeIndex(sq, "wall", north) end
    finish(sq, obj, index)
end

-- 照原版樓梯清掉這格的草、可移除的植物（Place.grass；Check.item 照同一句先查裡面有沒有東西）
local function clearGrass(sq)
    local objects = sq:getObjects()
    for i = objects:size() - 1, 0, -1 do
        local o = objects:get(i)
        if Place.grass(o) then sq:transmitRemoveItemFromSquare(o, false) end
    end
end

-- 樓梯：照原版 BuildRecipeCode.stairs.OnCreate（buildRecipeCode.lua:225-342）。三片都是 IsoThumpable，buildMaterials 都寫
-- 整組的（Cost.forCells 收在頂片那一格；原版拆哪一片都照那片退）；照原版清掉這格的草（地毯留著）。頂端上一層補平台
-- 地板（addFloor 自己會同步，IsoGridSquare.java:4726-4776），記 ConnectedToStairs（同向的樓梯不能再蓋在平台上），
-- 平台與頂片正上方那格重算。補地板前先照一般地板只拆這一格的舊東西：addFloor 自己拆用預設的 safelyRemove，
-- 伺服器上多格的一組會整組拆（IsoGridSquare.java:4731-4750,5930-5957），動到沒驗證過的格子。
local function placeStairs(cells, placed)
    local set, west, top, landing = cells[1].cost, false, nil, nil
    for _, c in ipairs(cells) do
        if c.role == "platform" then
            landing = c
        else
            west = Rules.westStairs(c.spr:getType())
            clearGrass(c.sq)
            local obj = thumpable({ sq = c.sq, spr = c.spr, cost = set }, "stairs", west, nil)
            obj:setIsStairs(true)
            placed[#placed + 1] = obj
            finish(c.sq, obj)
            if c.role == "top" then top = c end
        end
    end
    local sq = landing.sq
    if not sq:has(F.solidfloor) then
        Place.clearFloor(sq)
        local floor = layFloor(sq, Entry.STAIR_FLOOR)
        if not floor then error("stair landing not placed at " .. sq:getX() .. "," .. sq:getY()) end
        placed[#placed + 1] = floor
        -- 拆樓梯時只拆本 MOD 補的平台（Server.dismantle）：一般 IsoObject、和原版補的同一張圖，只能記在伺服器帳本
        if MinidoracatBuilder.Ledger then MinidoracatBuilder.Ledger.put(floor, {}) end
    end
    -- 記號先記進 placed（{ flag＝格子, key, old＝原本的值 }）：之後出錯 Place.undo 照原本的值寫回，不留一個擋住
    -- 之後同向樓梯的假記號
    local md, flagKey = sq:getModData(), "ConnectedToStairs" .. tostring(not west)
    placed[#placed + 1] = { flag = sq, key = flagKey, old = md[flagKey] }
    md[flagKey] = true
    sq:RecalcAllWithNeighbours(true)
    local above = Place.square(top.x, top.y, top.z + 1)
    if above then above:RecalcAllWithNeighbours(true) end
end

-- 坡道：每片一個一般物件（引擎照格上物件的圖塊屬性算斜面，IsoThumpable 也是物件，但原版與探針都用一般物件），
-- AddTileObject 放（不進特殊物件清單，IsoGridSquare.java:5846-5880），
-- 記號＝頭片名（Place.ramp，只給右鍵選單看）放之前寫好，跟著整件物件送給玩家。照樓梯清掉這格的草。坡頂上一層沒有地板
-- 時補平台（layFloor：引擎半途出錯的那片拿掉、整組失敗），記帳本（拆坡道時一起拆，Dismantle.plan）。整組的退料記成
-- 伺服器帳本一筆，鍵是頭片那格加上頭片圖名（Ledger.rampKey、Place.refundOf）：這一筆是「這組是本 MOD 蓋的」唯一的憑據，記不進去就整組失敗
-- （丟錯，Server.complete 照 Place.undo 收回、不扣料），不留一組本工具拆不掉的坡道
local function placeRamp(cells, placed)
    local head, items = cells[1], {}
    for _, c in ipairs(cells) do
        for ft, n in pairs(refundable(c.cost)) do items[ft] = (items[ft] or 0) + n end
        local sq = c.sq
        if c.role == "platform" then
            if not sq:has(F.solidfloor) then
                Place.clearFloor(sq)
                local floor = layFloor(sq, c.spr:getName())
                if not floor then error("ramp deck not placed at " .. sq:getX() .. "," .. sq:getY()) end
                placed[#placed + 1] = floor
                if MinidoracatBuilder.Ledger then MinidoracatBuilder.Ledger.put(floor, {}) end
            end
        else
            clearGrass(sq)
            local obj = IsoObject.new(getCell(), sq, c.spr)
            obj:getModData().builderEntry = head.spr:getName()
            placed[#placed + 1] = obj
            sq:AddTileObject(obj)
            obj:transmitCompleteItemToClients()
        end
        sq:RecalcAllWithNeighbours(true)
    end
    local Ledger = MinidoracatBuilder.Ledger
    if not (Ledger and Ledger.putRamp(head.x, head.y, head.z, head.spr:getName(), items)) then
        error("ramp ledger not recorded at " .. head.x .. "," .. head.y .. "," .. head.z)
    end
end

-- 燈：照原版搬動放燈（ISMoveableSpriteProps.lua:2325-2329）一律建 IsoLightSwitch，多格的每片一個。有 lightR 的自己發光、
-- 有電才亮（客戶端每片自己判斷）；沒有 lightR 的是開關，原版只控制地圖房間的燈（IsoLightSwitch.java:74-100），線路上的燈由
-- 伺服器 Circuits 切（放好後 Server.complete 呼叫 Circuits.placed 自動接線）。
-- 能不能換燈泡由建構子照 IsMoveAble 設。擋路的照原版設 movedThumpable，殭屍打得壞（:2501-2504）；沙盒「殭屍打不壞」打開時不設。
-- IsoLightSwitch 沒有 buildMaterials：拆了退什麼記在伺服器帳本（server/MinidoracatBuilder/Ledger.lua）。
local function newLight(c)
    local sq, spr = c.sq, c.spr
    local p = spr:getProperties()
    -- 本 MOD 地下室的牆上開關由 Circuits 切：伺服器上先把那格記成開關格、摘掉房間（Basement.setSwitchTile，只在伺服器做事），
    -- 建構子就不把它收進房間的開關清單（IsoLightSwitch.java:89-100）
    local Basement = MinidoracatBuilder.Basement
    local under = Basement and Rules.switchProps(p) and Basement.has(sq:getX(), sq:getY(), sq:getZ())
    if under and Basement.setSwitchTile then Basement.setSwitchTile(sq:getX(), sq:getY(), true) end
    local obj = IsoLightSwitch.new(getCell(), sq, spr, sq:getRoomID())
    obj:addLightSourceFromSprite()
    -- 燈蓋好就開（同原版搬燈，ISMoveableSpriteProps.lua:2329）。格子有房間時，開關（沒有 lightR）沿用建構子照房間設的狀態
    -- （IsoLightSwitch.java:90-96）：強制開的話房間燈關著時開關顯示開、房間暗，第一次按看起來沒反應。有房間的是地圖房屋，
    -- 單機的自建房屋也是（客戶端與伺服器同一份世界）；MP 伺服器上自建房屋沒有房間（IsoRegions.java:212-214），照樣開。
    -- 伺服器上地下室的牆上開關先關，放好後 Circuits.placed 照那一間的房間燈 L 設（L 沒記過照同一間已有的開關）
    if under and isServer() then
        obj:setActivated(false)
    elseif p:has("lightR") or not sq:getRoom() then
        obj:setActivated(true)
    end
    if c.yoff and c.yoff ~= 0 then obj:setRenderYOffset(c.yoff) end
    if (p:has(F.solid) or p:has(F.solidtrans)) and not proof("ZombieProof") then obj:setMovedThumpable(true) end
    obj:getModData().builderEntry = spr:getName()
    obj:setName(spr:getName()) -- Place.built 認這個（IsoLightSwitch 的 getObjectName 是固定字，不受影響）
    -- 牆上開關裝好的狀態記進 builderOn（Circuits.remember 同一個鍵；單機讀檔時地下室照它補回 L 沒記過或接了線路的，
    -- 自建房間照它補回被引擎蓋掉的值，issue #28）。在這裡記，不靠之後帳本寫得進去
    if Rules.switchProps(p) then obj:getModData().builderOn = obj:isActivated() end
    return obj
end

-- 家電（壁爐、爐子、烤肉架、洗衣機、烘衣機）：照地圖讀檔，依容器型別建原版類別（CellLoader.java:68-70,139-168,318-328；
-- 那裡 camping_01_04..06 的 campfire 例外，目錄沒有這三張）。建成 IsoThumpable 的話原版認不得：生火選單只開給
-- isFireInteractionObject（IsoFireplace、IsoBarbecue，IsoObject.java:6779-6781），爐子、洗衣機的功能也在各自的類別裡。
-- 擋路的（solid／solidtrans）照原版搬家具放爐子、烤肉架、洗衣機、烘衣機設 movedThumpable（ISMoveableSpriteProps.lua:2246-2263,
-- 2311-2313），殭屍打得壞，同 0.6.1 蓋成 IsoThumpable 時；沙盒「殭屍打不壞」打開時不設，讀檔時 Place.harden
-- 照當下的值改（同燈）。目錄的壁爐靠牆、不擋整格（collideN／W），原版搬家具也不設，照舊不打。沒有 buildMaterials：拆了退什麼記在伺服器帳本（同燈）。
-- 0.6.1 以前蓋成 IsoThumpable 的照舊，拆掉重蓋才是新的（使用者 2026-11-09 裁定）。
local APPLIANCE = {
    fireplace = "IsoFireplace", woodstove = "IsoFireplace", brazier = "IsoFireplace", campfire = "IsoFireplace",
    barbecue = "IsoBarbecue", barbecuepropane = "IsoBarbecue",
    stove = "IsoStove", toaster = "IsoStove", coffeemaker = "IsoStove", microwave = "IsoStove",
    clothingdryer = "IsoClothingDryer", clothingwasher = "IsoClothingWasher",
}
-- 這張圖照地圖會建成哪個家電類別（類別名稱），不是家電回 nil
function Place.applianceOf(spr)
    return APPLIANCE[spr:getProperties():get("container") or ""]
end

-- 沒有 buildMaterials 的本 MOD 物件（燈與開關、家電）：退料記在伺服器帳本，物件帶帳本編號（Ledger）。照 APPLIANCE 組，
-- 加家電類別時兩邊不會漏一邊
local KEYED = { "IsoLightSwitch" }
do
    local seen = {}
    for _, cls in pairs(APPLIANCE) do
        if not seen[cls] then
            seen[cls] = true
            KEYED[#KEYED + 1] = cls
        end
    end
end
function Place.keyed(obj)
    for i = 1, #KEYED do
        if instanceof(obj, KEYED[i]) then return true end
    end
    return false
end

-- 不是 IsoThumpable、有容器的本 MOD 物件（家電、原版放成一般物件的不擋路容器）：原版撿起只帶 movableData
-- （ISMoveableSpriteProps.lua:1403-1404），放下照抄回去（:2423-2424），原版別處不讀它。記號放這裡，撿放幾次都認得出來補容量；
-- 不放頂層（拆除照頂層記號認本 MOD 的）。表用合併，不蓋掉別的 MOD 的鍵。燈沒有容器，撿放後沒東西要補，不記。
-- 回傳 true＝剛發了序號：物件已經送給客戶端的話，伺服器要 transmitModData。客戶端替容器改名時送回它那份完整的 modData，
-- 伺服器整份換掉（ReceiveContainerModDataPacket.java:47-50）；客戶端那份沒有序號，伺服器的就被洗掉，下次撿放不記名字
local function markMovable(obj, id)
    if instanceof(obj, "IsoThumpable") or obj:getContainerCount() == 0 then return end
    local md = obj:getModData()
    local m = type(md.movableData) == "table" and md.movableData or {}
    if m.builderEntry == id and (m.builderUid or isClient()) then return end
    m.builderEntry = id
    -- 序號：撿走時照它記下容器的名字（carried）。客戶端不發，等伺服器的
    local fresh = not isClient() and not m.builderUid
    if fresh then m.builderUid = string.format("%d-%d", ZombRand(1000000000), ZombRand(1000000000)) end
    md.movableData = m
    return fresh
end
-- 原版放下時，物品帶 movableData 就不抄它的其他鍵；容器的自訂名稱（<種類>_customContainerName，ItemContainer.java:3832-3840）
-- 只在物件已有容器時補抄，而容器晚一步才建（ISMoveableSpriteProps.lua:2423-2447,2486）：帶記號的容器撿放會掉名字。
-- 撿走時照序號記下名字（序號跟著 movableData 到新物件），放下時寫回（onAdded）。只在伺服器、單機做，客戶端等 transmitModData。
-- shortcut: 名字只記在記憶體，東西還在玩家身上時伺服器重啟就掉名字；有人回報再改存 ModData
local carried = {}
local function stashNames(obj)
    local m = obj:hasModData() and obj:getModData().movableData
    local uid = type(m) == "table" and m.builderUid
    if not uid then return end
    local names
    for i = 0, obj:getContainerCount() - 1 do
        local c = obj:getContainerByIndex(i)
        local name = c and c:getCustomName()
        if name then
            names = names or {}
            names[c:getType() .. "_customContainerName"] = name
        end
    end
    carried[uid] = names
end
-- 原版撿起再放下的本 MOD 物件的記號（頂層記號沒了的）：巢狀那份（不擋路的 IsoThumpable 第一次撿放，:2427-2436）或 movableData
local function movedEntry(md)
    local n, m = md.modData, md.movableData
    return type(n) == "table" and n.builderEntry or type(m) == "table" and m.builderEntry or nil
end

-- 容器照地圖讀檔那樣在建好後補（CellLoader.java:341-342）：壁爐只在圖寫了 ContainerCapacity 時自己建（IsoFireplace.java:61-67），
-- 壁爐的 addToWorld 不呼叫上一層（IsoFireplace.java:431-437）；洗衣機、烘衣機 42.23 起會呼叫（IsoClothingWasher.java:52-55）。已有容器時不重建
local function newAppliance(c, cls)
    local obj = _G[cls].new(getCell(), c.sq, c.spr)
    obj:createContainersFromSpriteProperties()
    if c.yoff and c.yoff ~= 0 then obj:setRenderYOffset(c.yoff) end -- 放在桌上的微波爐、咖啡機
    local p = c.spr:getProperties()
    if (p:has(F.solid) or p:has(F.solidtrans)) and not proof("ZombieProof") then obj:setMovedThumpable(true) end
    obj:getModData().builderEntry = c.spr:getName()
    obj:setName(c.spr:getName()) -- Place.built 認這個（家電類別的 getObjectName 都是固定字）
    markMovable(obj, c.spr:getName()) -- 原版撿起家電只帶 movableData（家電一律放成原版類別，:2246-2313）
    return obj
end

-- ---------------------------------------------------------------- 掛上去的地面覆蓋與牆面疊圖（Rules.onFloor、Rules.onWall）
-- 圖掛在那一件（Place.host：地板，或那條邊的牆）的附加圖上（地圖讀檔同一種，CellLoader.java:201-264），不建物件。
-- transmitUpdatedSpriteToClients 把整串附加圖送給客戶端（IsoObject.java:4603-4634；客戶端照 sprite id 重掛、重畫那格，
-- GameClient.java:1044-1084），跟著那一件存檔。那一件 modData 的 builderOverlays（{ [圖名] = true }）只決定右鍵選單列不列；
-- 拆了退什麼只看伺服器的覆蓋帳本（server/MinidoracatBuilder/Overlays.lua）。那一件被移除（換地板、拆牆、打壞）時圖跟著
-- 它走（地圖的也是），它是那格的地板或 Place.wallAt 那一件時帳本跟著清（Overlays.drop；原地換牆由 Server.complete 掛回新牆）。
-- 不觸發移除事件的原版動作不清：鏟地、清除塗鴉與污垢只拿掉附加圖；火燒對一般物件只拿掉附加圖、IsoThumpable 直接換成新物件。
local LOG = "[MinidoracatBuilderFor42] "
local function at(sq) return sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ() end

local function mark(host, name, on)
    local md = host:getModData()
    local own = type(md.builderOverlays) == "table" and md.builderOverlays or {}
    own[name] = on or nil
    local any = false
    for _ in pairs(own) do
        any = true
        break
    end
    md.builderOverlays = any and own or nil
end

-- 把 spr 掛到 sq 上它該掛的那一件（Place.host），寫記號、同步、記帳本（items＝拆了退什麼）。拆回用的紀錄（Place.undo；
-- attached 欄位分辨紀錄與物件）在掛上之前就記進 placed（給了的話），後面幾步出錯時照樣拆得回；也當回傳值。
-- was＝換牆前掛的那條邊，給了就掛回那條邊：牆角的線條掛上之後鋪了地板，Place.lineHost 就不替它找；多了別面牆或牆角柱時會挑到別件。
-- 沒有那一件、附加圖滿了丟錯（Place.check 已擋）。
function Place.attach(sq, spr, items, ...)
    local placed, was = ...
    local host, edge = was and Place.wallAt(sq, was), was
    if not was then host, edge = Place.host(sq, spr, nil) end -- 後面的參數明寫：Kahlua 少傳的參數不保證是 nil
    if not host then error("nothing to hang on at " .. at(sq)) end
    if attachedCount(host) >= MAX_ATTACHED then error("overlays full at " .. at(sq)) end
    local name = spr:getName()
    local rec = { attached = true, host = host, name = name, edge = edge }
    if placed then placed[#placed + 1] = rec end
    host:addAttachedAnimSprite(spr)
    mark(host, name, true)
    host:transmitUpdatedSpriteToClients()
    host:transmitModData()
    local Overlays = MinidoracatBuilder.Overlays
    if Overlays then Overlays.put(sq, name, items, edge) end
    return rec
end

-- 拿掉 host 上最後一張叫 name 的附加圖與記號並同步，回有沒有拿掉。引擎丟的例外 Kahlua 只記 log、不往上丟
-- （MethodCaller.java:34-43），所以照張數確認真的少了一張。帳本由呼叫端清（拆除要先讀退料再拿掉）
function Place.detach(host, name)
    local i = attachedAt(host, name)
    if not i then return false end
    local n = attachedCount(host)
    host:RemoveAttachedAnim(i)
    if attachedCount(host) ~= n - 1 then return false end
    mark(host, name, false)
    host:transmitUpdatedSpriteToClients()
    host:transmitModData()
    return true
end

-- 舊版蓋的地面覆蓋（0.2.0 以前）與牆面疊圖（42.22.2-0.8.0 以前）是獨立的 IsoThumpable：改掛到 Place.host，退料照它的
-- buildMaterials 記進覆蓋帳本（只在伺服器、帳本建好之後；排隊見 Place.migrate）。當下逐項再確認：還在目前載入的那一格、
-- 記號和圖一樣、現在的圖仍會掛上去、物件是舊版蓋時的樣子（伺服器建的時候設的欄位：不是地板、殭屍不打、可穿過，
-- Place 的 thumpable）、那一件在（牆面疊圖那條邊沒有牆就留著）而且上面沒有同一張、附加圖還沒滿；不符合的照舊留著。
-- 先掛圖再移除舊物件：移除失敗就拿掉剛掛的那張。回有沒有改
function Place.relink(obj)
    local sq, spr = obj:getSquare(), obj:getSprite()
    if not (sq and spr and obj:hasModData() and obj:getModData().builderEntry == spr:getName()) then return false end
    if getCell():getGridSquare(sq:getX(), sq:getY(), sq:getZ()) ~= sq or not sq:getObjects():contains(obj) then
        return false
    end
    if obj:isFloor() or obj:isThumpable() or not obj:isCanPassThrough() then return false end
    local host, edge = Place.host(sq, spr, nil)
    local name = spr:getName()
    if not host or attachedAt(host, name) or attachedCount(host) >= MAX_ATTACHED then return false end
    local items, parts = {}, {}
    for ft, v in pairs(obj:getBuildMaterials()) do
        local n = math.floor(tonumber(v) or 0)
        if n >= 1 then
            items[ft] = n
            parts[#parts + 1] = ft .. "x" .. n
        end
    end
    Place.attach(sq, spr, items, nil)
    sq:transmitRemoveItemFromSquare(obj, false)
    if sq:getObjects():contains(obj) then
        Place.detach(host, name)
        local Overlays = MinidoracatBuilder.Overlays
        if Overlays then Overlays.forget(sq, name, edge) end
        error("not removed at " .. at(sq))
    end
    print(LOG .. "RELINK overlay e=" .. name .. " at=" .. at(sq) .. " refund=" .. table.concat(parts, ","))
    return true
end

-- 區域資料（引擎算室內、房間圍合用的 IsoRegions）補推。引擎有兩份緩衝輪流當前台，格子的更新在背景執行緒成批套用；
-- 排到那一批「套用」後面的格子只寫進一份（IsoRegionWorker.java:129-208 取空佇列就開批、:210-296 兩份各跑一輪），之後
-- 每換一次緩衝，那一格就在有牆、沒牆之間跳，圍好的房子時而不算室內。實機 58,080 片牆漏 5 片，對那格重推 5 次都補回。
-- 所以會改區域位元的種類（地板、格邊的牆與門窗、樓梯、坡道、水面）
-- 放好或拆掉後，下一個 tick 照那一格當時的樣子再推一次：兩份已經一致時引擎不改資料。這是降低機率、不是保證：補推
-- 自己也可能只寫進一份，兩次都遇上才會留下。存座標不存格子（格子物件會回收重用）。kind 給 nil＝不看種類
-- （Place.undo、挖水、填平）。o＝剛放好或剛拆掉的物件：牆面疊圖的圖帶 cut 時（牆頂橫條）在區域位元裡算一面牆（flagsOf），
-- 也推。多人的客戶端呼叫到也沒事（squareChanged 在客戶端直接返回）
do
    local REGIONAL = { floor = true, stairs = true, ramp = true }
    local pending, n = {}, 0
    -- 這格照現在的物件該有的區域位元：照 IsoRegions.calculateSquareFlags（IsoRegions.java:322-349；protected，Lua 叫不到）。
    -- 1＝北邊隔開、2＝西邊隔開（地下室分房也照這兩位，Basement.split）
    function Place.flagsOf(sq)
        local f = sq:has(F.solidfloor) and 16 or 0
        if sq:has(F.cutN) or sq:has(T.doorFrN) then
            f = f + ((sq:has(F.WindowN) or sq:has(F.windowN) or sq:has(F.DoorWallN)) and 5 or 1)
        end
        if not sq:has(F.WallSE) and (sq:has(F.cutW) or sq:has(T.doorFrW)) then
            f = f + ((sq:has(F.WindowW) or sq:has(F.windowW) or sq:has(F.DoorWallW)) and 10 or 2)
        end
        return sq:HasStairs() and f + 32 or f
    end
    local flagsOf = Place.flagsOf
    -- 引擎只在位元和「之前」不同時才送：一般拿 0 當「之前」；位元本身是 0 的（上層沒地板的格子拆掉牆，或
    -- 柱子讓引擎不算同格的西牆）改拿正下方地面那格（有地板，不是 0）。送完把「之前」設回 0
    local function push(cell, sq, x, y, z)
        local ref = z > 0 and flagsOf(sq) == 0 and cell:getGridSquare(x, y, 0) or nil
        IsoRegions.setPreviousFlags(ref)
        IsoRegions.squareChanged(sq)
        IsoRegions.setPreviousFlags(nil)
    end
    local function flush()
        Events.OnTick.Remove(flush)
        local list, m, cell = pending, n, getCell()
        pending, n = {}, 0
        for i = 1, m, 3 do
            local x, y, z = list[i], list[i + 1], list[i + 2]
            local sq = cell:getGridSquare(x, y, z)
            if sq then push(cell, sq, x, y, z) end
        end
    end
    function Place.repush(sq, kind, ...)
        local B = MinidoracatBuilder.Basement
        if B and sq:getZ() < 0 then B.dirty(sq:getX(), sq:getY(), sq:getZ()) end -- 地下室的格邊可能變了：重算分房
        if kind and not (Entry.EDGE[kind] or REGIONAL[kind]) then
            local o = ...
            local p = kind == "wallOverlay" and o and o:getProperties()
            if not (p and (p:has(F.cutN) or p:has(F.cutW))) then return end
        end
        if n == 0 then Events.OnTick.Add(flush) end
        pending[n + 1], pending[n + 2], pending[n + 3] = sq:getX(), sq:getY(), sq:getZ()
        n = n + 3
    end
    -- 讀檔時對一次（Place.migrate；伺服器與單機）：1.0.0 以前蓋的沒有補推，漏記的格子留在存檔的區域資料裡，引擎讀檔不重算。
    -- 排進來的格子，照現在的物件該有、引擎卻沒記的位元才推（lacks）：那個 tick 一次、下一個 tick 再一次（同放置）。只有多記、
    -- 沒有少記的不推：門片那條邊引擎記的本來就不跟著現在的物件走（原版開關門不更新區域資料，IsoDoor.java:1396-1404,3167-3189；
    -- Knox Pass 勾「算室內」的門故意記成牆、每 5 秒推回）。1.1.2 連多記的也推，正式服一扇算室內的門每次載入互推一輪。
    -- 真的推時引擎照現在的物件把整格重記（IsoRegions.java:309-349），同一格多記的位元會一起清掉。第二次由
    -- 這個回呼自己在下一次被叫到時推，不交給 Place.repush：OnTick 處理中新掛的回呼同一輪就會被叫到（Event.java:53-65）。
    -- 推一格引擎就存檔、把那個 chunk 送給每位玩家（一個 chunk 最多約 2 KB；IsoRegionWorker.java:241-262,317-333、
    -- JobChunkUpdate.java:153），所以一樣的不推，不一樣的一個 tick 最多新推 BATCH 格（一座舊基地可能漏上百格）。
    -- 一個 tick 最多看 SCAN 格。2026-11-23 單機量測（5,328 格的基地）：一格平常 4～5.5 µs，讀檔後第 3～9 個 tick 那段
    -- 約 20 µs（原因沒查到，不是 GC），512 格一個 tick 就是 9～11 ms，所以取 128。佇列用 head 記讀到哪裡、不搬：推滿
    -- 之後每個 tick 把剩下的抄進新表時，266 格漏記拖 67 個 tick、每個 tick 3.8～24.9 ms。
    -- 讀檔當下區域資料可能還在背景載入（IsoRegions.init 只排工作，IsoRegionWorker.java:450-520，前台那份要等主迴圈
    -- 換緩衝；實機單機第 1 個 tick 才有），樓梯平台那格也可能還沒讀進來：這種格子排回佇列尾端、之後再看（算在 SCAN
    -- 裡），每格各自等 WAIT 個 tick 還沒有（引擎沒算過那個 chunk、格子卸載了）就不對了。地下不記（IsoRegionWorker.java:381）
    local WAIT, BATCH, SCAN = 600, 4, 128
    local q, head, tail = {}, 1, 0 -- 待對的格子，每格四個數：x、y、z、等到第幾個 tick 為止
    local again, an = {}, 0        -- 上一個 tick 推過、這個 tick 再推一次的
    local queued = {}              -- 排著還沒對完的格子（slot）：同一格只排一次
    local now, ticking = 0, false
    local function slot(x, y, z) return (z * 2097152 + y) * 2097152 + x end -- x、y 小於 2^21（伺服器收的座標上限 1,000,000）
    local function lacks(have, want) -- Kahlua 沒有位元運算
        local b = 1
        while b <= want do
            if want % (b + b) >= b and have % (b + b) < b then return true end
            b = b + b
        end
        return false
    end
    local function recheck()
        local cell = getCell()
        local second, sn = again, an
        again, an, now = {}, 0, now + 1
        for i = 1, sn, 3 do
            local x, y, z = second[i], second[i + 1], second[i + 2]
            local sq = cell:getGridSquare(x, y, z)
            if sq then push(cell, sq, x, y, z) end
            queued[slot(x, y, z)] = nil
        end
        local stop, cx, cy, ready = math.min(tail, head + SCAN * 4 - 1)
        while head <= stop and an < BATCH * 3 do -- 這個 tick 推滿了就停，剩下的下一個 tick 接著對
            local x, y, z, due = q[head], q[head + 1], q[head + 2], q[head + 3]
            q[head], q[head + 1], q[head + 2], q[head + 3] = nil, nil, nil, nil -- 讀過的放掉：佇列不一定排得空
            head = head + 4
            local ax, ay = math.floor(x / 8), math.floor(y / 8)
            if ax ~= cx or ay ~= cy then cx, cy, ready = ax, ay, IsoRegions.getDataChunk(ax, ay) ~= nil end
            local sq = ready and cell:getGridSquare(x, y, z)
            if not sq then
                if now < due then
                    q[tail + 1], q[tail + 2], q[tail + 3], q[tail + 4] = x, y, z, due
                    tail = tail + 4
                else
                    queued[slot(x, y, z)] = nil
                end
            else
                local have, want = IsoRegions.getSquareFlags(x, y, z), flagsOf(sq)
                if lacks(math.max(have, 0), want) then -- -1＝那一層還沒有資料
                    print(LOG .. "REGION resync at=" .. x .. "," .. y .. "," .. z .. " have=" .. have .. " want=" .. want)
                    push(cell, sq, x, y, z)
                    again[an + 1], again[an + 2], again[an + 3] = x, y, z
                    an = an + 3
                else
                    queued[slot(x, y, z)] = nil
                end
            end
        end
        if head > tail then q, head, tail = {}, 1, 0 end
        if tail == 0 and an == 0 then
            ticking = false
            Events.OnTick.Remove(recheck)
        end
    end
    function Place.recheck(x, y, z)
        local key = slot(x, y, z)
        if z < 0 or z > 31 or queued[key] then return end
        queued[key] = true
        if not ticking then
            ticking = true
            Events.OnTick.Add(recheck)
        end
        q[tail + 1], q[tail + 2], q[tail + 3], q[tail + 4] = x, y, z, now + WAIT
        tail = tail + 4
    end
end

-- 這次放好的物件所在的格子補推區域資料。placed 裡的表：掛上去的疊圖不改區域位元，水面 Place.dig 自己排過了
local function repushPlaced(kind, placed, first)
    for i = first, #placed do
        local o = placed[i]
        local sq = not (type(o) == "table" and (o.attached == true or o.water or o.flag)) and o:getSquare()
        if sq then Place.repush(sq, kind, o) end
    end
end

-- 依序放好 cells 的每一格（{ sq, spr, cost, yoff, role }）。物件一建好就記進 placed（之後出錯時拆回用；還沒加進格子的
-- 拆回時會略過）。丟錯由呼叫端 pcall 接。player＝建造者（牆類耐久照他的技能；nil＝固定值，例：換回舊件）
function Place.build(kind, cells, placed, ...)
    local player = ...
    local first = #placed + 1
    if kind == "stairs" then
        placeStairs(cells, placed)
        return repushPlaced(kind, placed, first)
    end
    -- 挖地下室：地下的格子沒有地板就鋪泥土地，樓梯三片和落腳處照樓梯放（頂片在第一個，整組的退料在它那一格）；
    -- 洞與帳本由 BasementLedger.commit 接著做。照樓梯補推（z=0 的平台地板；地下的引擎不收，IsoRegionWorker.java:379）
    if kind == "dig" then
        local stairs = {}
        for _, c in ipairs(cells) do
            if c.role ~= "hole" and c.role ~= "platform" and not c.sq:getFloor() then
                local floor = layFloor(c.sq, Place.DIRT)
                if not floor then error("basement floor not placed at " .. c.x .. "," .. c.y .. "," .. c.z) end
                placed[#placed + 1] = floor
            end
            if c.role ~= "dig" and c.role ~= "hole" then stairs[#stairs + 1] = c end
        end
        if stairs[1] then placeStairs(stairs, placed) end
        return repushPlaced("stairs", placed, first)
    end
    if kind == "ramp" then
        placeRamp(cells, placed)
        return repushPlaced(kind, placed, first)
    end
    for _, c in ipairs(cells) do
        local sq, spr = c.sq, c.spr
        local north = Entry.north(kind, spr)
        local obj
        if kind == "water" then
            Place.dig(sq, spr, placed)
        elseif kind == "door" then
            obj = IsoDoor.new(getCell(), sq, spr:getName(), north)
            -- 讀檔時認得出來（Place.harden）。單扇門拆除不認（Dismantle.mine）；車庫門、雙開門照第一片的記號認整組（Place.ourDoor）
            obj:getModData().builderEntry = spr:getName()
            obj:setName(spr:getName()) -- Place.built 認這個（IsoDoor 的 getObjectName 固定回 "Door"）
            if proof("ZombieProofDoors") then obj:setHealth(DOOR_HP) end
            placed[#placed + 1] = obj
            finish(sq, obj, edgeIndex(sq, kind, north))
        elseif kind == "window" then
            obj = IsoWindow.new(getCell(), sq, spr, north)
            obj:setIsLocked(false)
            placed[#placed + 1] = obj
            placeWindow(sq, obj, north, true)
        elseif kind == "light" then
            obj = newLight(c)
            placed[#placed + 1] = obj
            finish(sq, obj)
            if MinidoracatBuilder.Ledger then MinidoracatBuilder.Ledger.put(obj, refundable(c.cost)) end
            -- 單機：伺服器這段和客戶端同一個程序，沒有 OnObjectAdded（那是多人客戶端收封包時發的），在這裡登記（true＝剛裝的）
            if Place.onLoaded then Place.onLoaded(obj, true) end
        elseif kind == "container" and Place.applianceOf(spr) then
            obj = newAppliance(c, Place.applianceOf(spr))
            placed[#placed + 1] = obj
            finish(sq, obj)
            if MinidoracatBuilder.Ledger then MinidoracatBuilder.Ledger.put(obj, refundable(c.cost)) end
        elseif kind == "curtain" then
            -- 照原版搬動放窗上物件（ISMoveableSpriteProps.lua:2195-2210）：north＝面向 N 或 S
            local facing = spr:getProperties():get("Facing")
            obj = IsoCurtain.new(getCell(), sq, spr:getName(), north)
            obj:getModData().builderEntry = spr:getName()
            placed[#placed + 1] = obj
            if facing == "S" or facing == "E" then placeWindow(sq, obj, north) else finish(sq, obj) end
        elseif Rules.onFloor(kind, spr) or Place.host(sq, spr, kind) then -- 牆面疊圖那條邊沒有牆時往下照舊建物件
            Place.attach(sq, spr, refundable(c.cost), placed)
        elseif kind == "tree" then -- 真的樹：不寫 builderEntry、不進帳本（本工具不拆、不退料）；葉圖本體用 base、AddTileObject 前掛葉
            local _, base = Rules.treeSize(spr:getName(), spr:getProperties())
            local baseSpr = base and Entry.sprite(base)
            obj = IsoTree.new(sq, baseSpr or spr)
            if baseSpr then obj:addAttachedAnimSprite(spr) end
            placed[#placed + 1] = obj
            sq:AddTileObject(obj)
            obj:transmitCompleteItemToClients()
            sq:disableErosion() -- 同 Place.dig：侵蝕排定的草木時間到會長在這棵樹上
            if isServer() then sendServerCommand("erosion", "disableForSquare", { x = sq:getX(), y = sq:getY(), z = sq:getZ() }) end
        else
            obj = thumpable(c, kind, north, player)
            -- 屋頂不擋整格；AddSpecialObject 不會重算下面幾層「有屋頂」（客戶端收到 AddItemToMap 才算，
            -- AddItemToMapPacket.java:69），伺服器自己算，存檔才對
            if kind == "roof" then obj:setBlockAllTheSquare(false) end
            placed[#placed + 1] = obj
            local Floors = MinidoracatBuilder.Floors
            local tileFloor = kind == "floor" and sq:getZ() <= 0 and Cost.isFloorTile(kind, spr)
            if tileFloor and Floors and Floors.instance then obj:getModData().builderTile = true end
            if kind == "floor" then
                placeFloor(sq, obj)
            else
                finish(sq, obj, REINSERT[kind] and edgeIndex(sq, kind, north) or nil)
            end
            if kind == "roof" then getCell():checkHaveRoof(sq:getX(), sq:getY()) end
            if Floors and kind == "floor" and sq:getZ() <= 0 and (Cost.refund(kind, spr) == "builder" or tileFloor) then
                Floors.put(obj, refundable(c.cost))
            end
        end
    end
    -- 車庫門、雙開門（單扇門只有一格）：IsoDoor 沒有 buildMaterials，整組的退料記成伺服器帳本一筆，鍵是第一片（Place.refundOf）
    local Ledger = MinidoracatBuilder.Ledger
    if kind == "door" and #cells > 1 and Ledger then
        local items = {}
        for _, c in ipairs(cells) do
            for ft, n in pairs(refundable(c.cost)) do items[ft] = (items[ft] or 0) + n end
        end
        Ledger.putDoor(placed[first], items)
    end
    repushPlaced(kind, placed, first)
end

-- 拆回這次已放的（放到一半出錯時）。多格的一組缺片時伺服器整組不拆（IsoObjectUtils.java:119-155），所以逐片拆。
-- 樓梯平台的記號（{ flag }，placeStairs）寫回原本的值。
-- 不在格子上的物件 transmitRemoveItemFromSquare 直接回 -1。掛上去的（Place.attach 的紀錄）拿掉那張、清帳本。
-- 挖好的水面（{ water }）換回原本的地面，不留一格沒有地板；出錯只記 log（呼叫端已經在收拾，不再往上丟）。
-- 蓋地板時原本的地面已經拆掉（placeFloor 的 Place.clearFloor）：z ≤ 0 拆回後補泥土（同拆地板，Server.lua 的 removeAll）
function Place.undo(placed)
    for i = #placed, 1, -1 do
        local obj = placed[i]
        if type(obj) == "table" and obj.attached == true then
            Place.detach(obj.host, obj.name)
            local Overlays, sq = MinidoracatBuilder.Overlays, obj.host:getSquare()
            if Overlays and sq then Overlays.forget(sq, obj.name, obj.edge) end
        elseif type(obj) == "table" and obj.flag then
            obj.flag:getModData()[obj.key] = obj.old
        elseif type(obj) == "table" and obj.water then
            if obj.water:getSquare() then
                local ok, err = pcall(Place.fill, obj.water)
                if not ok then print("[MinidoracatBuilderFor42] water undo failed: " .. tostring(err)) end
            end
        else
            local sq = obj:getSquare()
            if sq then
                sq:transmitRemoveItemFromSquare(obj, false)
                if sq:getZ() <= 0 and instanceof(obj, "IsoThumpable") and obj:isFloor() and not sq:getFloor() then
                    Place.clearFloor(sq)
                    layFloor(sq, Place.DIRT)
                end
                Place.repush(sq, nil)
            end
        end
    end
end

-- 原版 Actions.build 的收尾（ActionManager.lua:29-31），不經過它就要自己做
function Place.settle(cells)
    for _, c in ipairs(cells) do
        c.sq:RecalcAllWithNeighbours(true)
        buildUtil.setHaveConstruction(c.sq, true)
    end
end

-- 它的 clearDirt 只拆土牆；它放的牆（outerDirt 收到、不是土牆的）本工具自己拆，它在移除事件記下、下一個 tick 看到那條邊
-- 有本工具的牆就不補土牆。先拆土牆：clearDirt 丟錯撤回時它的牆還在。
-- 只換西北角那件的一邊（both 不成立）：先在另一邊補回同一張表的單邊牆，再拆西北角那件；另一邊有牆，它下一個 tick 不補土牆，
-- 補回的這件和它放的一樣（一般 IsoObject、它的牆表的圖），它的升級與本工具之後都認得。補不回的 Place.check 已經擋下
local function clearEdge(D, sq, k, both)
    if not D.isOuterEdge(sq:getX(), sq:getY(), sq:getZ(), k) then return end
    D.clearDirt(sq, k)
    local list = outerDirt(D, sq, k, both)
    local _, rest = bdWalls()
    for i = 1, list and #list or 0 do
        local o = list[i]
        if not D.isDirtOnOuterEdge(o) then
            local keep, obj = not both and rest[o:getSprite():getName()], nil
            if keep then
                obj = IsoObject.new(getCell(), sq, keep[k])
                sq:AddTileObject(obj)
                obj:transmitCompleteItemToClients()
            end
            -- 西北角那件拆不掉（回 -1）：剛補的單邊牆也拿掉，不然那條邊多一件
            local r = sq:transmitRemoveItemFromSquare(o)
            if obj and not (r and r >= 0) then sq:transmitRemoveItemFromSquare(obj) end
        end
    end
end

local function clearDirtAt(D, c, n, w)
    if n then clearEdge(D, c.sq, "N", w) end
    if w then clearEdge(D, c.sq, "W", n) end
end

-- 蓋好之後（Server.complete 在扣料前另包一層 pcall，丟錯和 Place.build 走同一段撤回）：和地下室 MOD 包住原版建造完成的那段做同一件事：
-- 這次蓋的格邊是外邊就拆掉那條邊的土牆和它放的牆（Place.check 只在外邊放行實牆）。之後本工具的牆被移除（拆除、蓋到一半出錯的
-- Place.undo、原地替換拆舊的）時，那一層在移除事件記下、下一個 tick 那條邊沒有牆才補回土牆，本工具不必管。
-- 出錯丟回 Server.complete：照蓋到一半出錯撤回（Place.undo、不扣料、INTERNAL），拆了一半的土牆由它照上一句補回。
-- 這裡出錯不設 broken：只有伺服器跑得到這裡，設了客戶端不知道，兩端判斷就不一樣；INTERNAL 會清掉
-- 客戶端排在後面的動作，不會每格再丟
function Place.clearDirt(kind, cells)
    if not Entry.EDGE[kind] then return end
    for _, c in ipairs(cells) do
        local D = dirtLayer(c.sq)
        if D then
            local n, w = bdEdges(c.spr, Entry.edges(kind, c.spr))
            clearDirtAt(D, c, n, w)
            -- 本 MOD 的層：這格邊上有了東西，西北角的牆角柱拿掉（Basement 的 fix 照這格現在的物件重看）
            if D == MinidoracatBuilder.Basement then D.fixEdges(c.sq:getX(), c.sq:getY(), c.sq:getZ()) end
        end
    end
end

-- 雙開門開關時，第 2、3 片從舊格移除、在斜對角那一格建一片耐久照預設的新物件（IsoDoor.java:141-148,2650-2745）。沙盒
-- 「殭屍敲不破門」開著的話，下一個 tick（新的片建好之後）在舊格周圍一圈找本 MOD 的門、補回耐久。移除當下那一片的開關
-- 狀態已經翻過、位置還在舊格，照它推第一片會找錯格（getDoubleDoorObject，:2785-2816），所以當下不認是誰的門，只記位置。
-- 兩端各自做（同 Place.migrate）；補完就摘掉 tick
do
    local pending = {}
    local function flush()
        Events.OnTick.Remove(flush)
        local list, cell = pending, getCell()
        pending = {}
        for _, p in ipairs(list) do
            for x = p[1] - 1, p[1] + 1 do
                for y = p[2] - 1, p[2] + 1 do
                    local sq = cell:getGridSquare(x, y, p[3])
                    local objects = sq and sq:getObjects()
                    for i = 0, (objects and objects:size() or 0) - 1 do
                        local o = objects:get(i)
                        if instanceof(o, "IsoDoor") and Place.ourDoor(o) and Place.built(o) then Place.harden(o) end
                    end
                end
            end
        end
    end
    function Place.reharden(obj)
        local sq = proof("ZombieProofDoors") and obj:getSquare()
        if not sq then return end
        if #pending == 0 then Events.OnTick.Add(flush) end
        pending[#pending + 1] = { sq:getX(), sq:getY(), sq:getZ() }
    end
end

-- 這一組坡道除了 obj 以外還有沒有片在格子上（照位置與圖名）；有格子沒載入時當成還有
local function rampRest(obj, x, y, z, set)
    local cell = getCell()
    for i = 1, set.n do
        local sq = cell:getGridSquare(x + (i - 1) * set.dx, y + (i - 1) * set.dy, z)
        if not sq then return true end
        local name, objects = set.parts[i]:getName(), sq:getObjects()
        for j = 0, objects:size() - 1 do
            local o = objects:get(j)
            local s = o ~= obj and o:getSprite()
            if s and s:getName() == name and not instanceof(o, "IsoThumpable") then return true end
        end
    end
    return false
end

-- 底下那件是檯面（IsTable＋數值 Surface）時，把站在它上面的非原版物件降下來：
-- 引擎移除桌面時只降「桌上物件」與「非櫃台的桌面」（IsoGridSquare.java:5715-5724、RemoveItemFromSquarePacket.java:141-148），
-- 放到檯面上的一般物件與櫃台不會降；在這裡補降同一段高度（等同 obj:getSurfaceOffset()，IsoObject.java:3453-3463）。
-- 兩端都會觸發 OnObjectAboutToBeRemoved，不另同步
local function dropAbove(obj)
    local sq = obj:getSquare()
    if not sq then return end
    local spr = obj:getSprite()
    local p = spr and spr:getProperties()
    local surf = p and p:has("IsTable") and tonumber(p:get("Surface"))
    if not surf or surf <= 0 then return end
    local top = obj:getRenderYOffset() + surf
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if o ~= obj and not instanceof(o, "IsoWorldInventoryObject") then
            local os = o:getSprite()
            local op = os and os:getProperties()
            if not (op and (op:has("IsTableTop") or (op:has("IsTable") and not op:has("Countertop")))) then
                -- 畫高的（IsSurfaceOffset）放上去時少墊了自己的高度，連同它算；降到 0 為止
                local y = o:getRenderYOffset()
                if y + drawnHeight(op) >= top then o:setRenderYOffset(math.max(0, y - surf)) end
            end
        end
    end
end

-- 移出世界前：
--   檯面（IsTable＋數值 Surface）：站在上面的非原版物件降下來（dropAbove）。
--   掛著圖的那一件（地板、牆）：圖跟著消失，覆蓋帳本清掉那一件的（只在伺服器，Overlays.drop）。
--   IsoThumpable：一樓以下的地板清掉這一格的地板帳本（不管是不是本 MOD 蓋的）；本 MOD 蓋的清掉退料表：
--     原版拆解、打壞都先讀退料表再移除（ISMoveableSpriteProps.lua:4323-4357、ISBuildingObject.lua:51-69），已經移除的
--     物件不該再退料。
--   車庫門任何一片、雙開門第 1、4 片（拆、砸、殭屍打壞、原版拆解）：整組那一筆帳本清掉，剩下的片不再退料（只在伺服器）。
--     雙開門第 2、3 片開關時會被移除再重建（IsoDoor.java:2650-2754），不算；重建的片耐久照預設，交給 Place.reharden。
--   坡道任一片（照圖與位置認，不看記號；只在伺服器）：這一組還有別的片在（或有格子沒載入）時整組那一筆改成空表（作廢：
--     剩下的片照樣拆得掉、不退料），最後一片移走時刪掉那一筆。地圖原有的坡道沒有那一筆，不動帳本。
function Place.onAboutToBeRemoved(obj)
    -- 地上的物品被撿走也會來（IsoGridSquare.java:5732-5738）：它不會是宿主，先擋掉，不替每件物品組帳本鍵
    if instanceof(obj, "IsoWorldInventoryObject") then return end
    dropAbove(obj)
    -- 地下室的格子裡有東西被移除（拆、砸、蓋到一半撤回）：分房重算（Basement.dirty 排程，牆、門框、窗都可能隔開房間）；
    -- 格邊上的東西（牆、門框、窗、牆角柱）：下一個 tick 外邊沒有牆就補回土牆、外凸轉角補回牆角柱（Basement.touch 排程）
    local wsq = not isClient() and obj:getSquare()
    local B = wsq and wsq:getZ() < 0 and MinidoracatBuilder.Basement
    if B and B.near(wsq) then
        local x, y, z = wsq:getX(), wsq:getY(), wsq:getZ()
        B.dirty(x, y, z)
        local spr = obj:getSprite()
        local p = spr and spr:getProperties()
        if p and (p:has(F.WallN) or p:has(F.WallW) or p:has(F.WallNW) or p:has(F.cutN) or p:has(F.cutW)
            or p:has(F.WallSE)) then B.touch(x, y, z) end
    end
    if not isClient() then stashNames(obj) end -- 撿走帶記號的容器：記下名字，放下時寫回
    local Overlays = MinidoracatBuilder.Overlays
    if Overlays and instanceof(obj, "IsoObject") then Overlays.drop(obj) end
    if instanceof(obj, "IsoDoor") then
        local Ledger, i = MinidoracatBuilder.Ledger, IsoDoor.getDoubleDoorIndex(obj)
        if i == 2 or i == 3 then return Place.reharden(obj) end
        local a = Ledger and Place.doorAnchor(obj)
        if a then Ledger.forgetDoor(a) end
        return
    end
    local x, y, z, set = Place.rampOrigin(obj)
    if x then
        local Ledger, name = MinidoracatBuilder.Ledger, set.parts[1]:getName()
        if not (Ledger and Ledger.getRamp(x, y, z, name)) then return end
        if rampRest(obj, x, y, z, set) then Ledger.voidRamp(x, y, z, name) else Ledger.forgetRamp(x, y, z, name) end
        return
    end
    if not instanceof(obj, "IsoThumpable") then
        -- 本工具挖的水面（一般地板物件）：地板帳本那一筆記的就是這張圖才清。照帳本認，不看物件上的記號
        local Floors = MinidoracatBuilder.Floors
        if Floors and obj:isFloor() then
            local e, spr = Floors.get(obj), obj:getSprite()
            if e and spr and e.s == spr:getName() then Floors.forget(obj) end
        end
        return
    end
    local Floors, sq = MinidoracatBuilder.Floors, obj:getSquare()
    if Floors and sq and sq:getZ() <= 0 and obj:isFloor() then Floors.forget(obj) end
    if obj:hasModData() and obj:getModData().builderEntry then wipe(obj:getBuildMaterials()) end
end
Events.OnObjectAboutToBeRemoved.Add(function(obj) MinidoracatBuilder.Place.onAboutToBeRemoved(obj) end)

-- 原版撿起再放下是建新物件：容量、殭屍打不壞回到原版值，照目前沙盒值補回（同讀檔的 migrate；兩個都冪等，本 MOD 自己蓋的、
-- 多人客戶端收到的再走一次不變）。記號：實心家具由原版寫回頂層（ISMoveableSpriteProps.lua:1335-1349）；不擋路的（牆櫃、
-- 桌上的）第一次只剩巢狀那份（:2427-2436），家電與之後再撿放的只剩 movableData（:1403-1404、:2423-2424；markMovable 補上），
-- 只補容量、不提升成頂層（提升會讓拆除把原版放下的物件認成本 MOD 的）。
-- 伺服器的事件在 transmitCompleteItemToClients 之後才發，封包帶舊容量；客戶端靠自己的這支補（AddItemToMapPacket.java:94）
function Place.onAdded(obj)
    if not (obj and obj:hasModData()) then return end
    local md = obj:getModData()
    local id = md.builderEntry or movedEntry(md)
    if not id then return end
    -- 伺服器（單機）這個事件只來自原版搬家具放下（ISMoveableSpriteProps.lua:2140,2541）：物件是新建的，名稱照物品帶的、
    -- 改過容器名稱的會變成那個名字（:1335-1351,2427-2434），補回記號的圖名，讀檔時 Place.built 才認得
    if not isClient() and obj:getName() ~= id then obj:setName(id) end
    if md.builderEntry then
        local was = instanceof(obj, "IsoThumpable") and obj:isThumpable()
        Place.harden(obj)
        local sq = obj:getSquare()
        -- 原版先 setIsThumpable(true) 再 AddSpecialObject，尋路當下就讀了位元（IsoGridSquare.java:5835-5837、
        -- PolygonalMap2.java:1687-1692）；setIsThumpable 只改欄位（IsoThumpable.java:1697-1699），要再推一次
        if was and sq and not obj:isThumpable() then sq:setSquareChanged() end
    end
    -- 撿放過的家電：原版照擋路與否再設 movedThumpable（ISMoveableSpriteProps.lua:2246-2313,2501-2504），在 AddSpecialObject
    -- 之前、尋路當下就讀到（SquareUpdateTask.java:345-348），改了要再推。只有家電（Place.keyed 照類別認）有 harden 的分支；
    -- 原版放成一般物件的擋路家具（69 張）這版不修（2026-11-21 裁定）
    if not md.builderEntry and Place.keyed(obj) then
        local was = obj:isMovedThumpable()
        Place.harden(obj)
        local sq = obj:getSquare()
        if sq and was ~= obj:isMovedThumpable() then sq:setSquareChanged() end
    end
    Place.fitContainers(obj)
    local send = markMovable(obj, id)
    local m = md.movableData
    local names = type(m) == "table" and m.builderUid and carried[m.builderUid]
    if names then -- 撿走時記下的容器名字（carried）
        carried[m.builderUid] = nil
        for k, v in pairs(names) do md[k] = v end
        send = true
    end
    if send and isServer() then obj:transmitModData() end -- 物件封包已經送出（上面），序號與名字另外送
end
Events.OnObjectAdded.Add(function(obj) MinidoracatBuilder.Place.onAdded(obj) end)

-- 讀檔時修舊版蓋的（每格載入一次，兩端都跑，重複跑結果一樣）：
--   一樓以下的地板：不給原版搬動工具拆（兩端）；只在伺服器、帳本建好時清掉 buildMaterials，本工具會拆的、圖和蓋的時候
--     一樣的先記進地板帳本（沒付料的記空表：照樣能拆、不退）。
--     ponytail: 帳本還沒建好就不搬、buildMaterials 留著（單機讀檔先 IsoWorld.init 讀格子、之後才建 GOS，
--     GameLoadingState.java:307,316；專用伺服器先建 GOS 再收連線，GameServer.java:827）。下次載入那格時再搬；要當場補再加排隊。
--   牆角柱（WallSE）：當時歸在牆，放成可穿過、不是轉角，原生尋路會連同一格的牆一起當成打不了（thumpable 的柱子說明）。
--     現在歸柱子或不列（BLOCKS_EDGE 這類）的照原版轉角柱改；現在歸柵欄這類的不動。
--   地面覆蓋（0.2.0 以前）與牆面疊圖（42.22.2-0.8.0 以前）是獨立物件（Rules.onFloor、Rules.onWall）：只在伺服器排隊，
--     帳本建好之後的下一個 tick 改掛（Place.relink；牆面疊圖那條邊沒有牆的照舊留著，之後那條邊有牆、再讀檔時才掛）。
--     讀檔回呼裡不移除物件：這時正在列這一格的物件，單機的帳本也還沒建（同上）。
--   本 MOD 蓋的（含門、燈）：「殭屍打不壞」「殭屍敲不破門」「容器容量倍率」照目前的沙盒值重設（Place.harden、
--     Place.fitContainers）。LoadGridsquare 早於註冊原生尋路（IsoChunk.java:3834,3864），尋路吃得到改過的值。兩端各自照
--     載入時的沙盒值算、不另外同步：多人中途改了選項，伺服器還載入著的那一帶照舊，送給客戶端的是記憶體裡的物件
--     （PlayerDownloadServer.java:230-234），客戶端重新載入時卻照新值算，兩端不一致到伺服器也重新載入那一帶為止（重開服，或附近
--     沒人、伺服器卸載那一格後再載入，ServerMap.java:563-586）。
--     改了選項後要重新載入才套用（使用者 2026-11-01 選）。
--   圖塊包拿掉後的空圖門、窗簾：只在伺服器排隊，下一個 OnTickEvenPaused 換成原版門、窗簾拆掉（下面「空圖門」一段）。
local relinkQueue, relinking = {}, false
local function relinkTick()
    local R = MinidoracatBuilder.RoofShow if R then R.restore() end -- 讀檔時掛的 OnTick 第一次排在 RoofShow 換上之後；relink 改物件
    local Overlays = MinidoracatBuilder.Overlays
    if not (Overlays and Overlays.instance) then return end
    local list = relinkQueue
    relinkQueue, relinking = {}, false
    Events.OnTick.Remove(relinkTick)
    for _, obj in ipairs(list) do
        local ok, err = pcall(Place.relink, obj)
        if not ok then print(LOG .. "overlay relink failed: " .. tostring(err)) end
    end
end

-- 這張圖現在會掛上去（地面覆蓋或牆面疊圖）。先看旗標：讀檔時每個本 MOD 的 IsoThumpable 都問，多數不必分類
local function hangs(spr)
    local p = spr:getProperties()
    if not (p:has(F.FloorOverlay) or p:has(F.WallOverlay)) then return false end
    local kind = Rules.classify(spr)
    return Rules.onFloor(kind, spr) or Rules.onWall(kind, spr) ~= nil
end

-- 改之前可不可打：isThumpable() 在同一條邊有木板時一律回 true（IsoThumpable.java:1693-1695；isBarricaded 只比方向，
-- :1615-1622），門框旁的門釘了木板也算，沒有讀原本欄位的方法。有木板時改照種類算（和建造時的 thumpable 同一份
-- durability），分類不到的當作不打：記成可打的話，關掉時門框這類會變成殭屍要打的牆（getSpecialWall，IsoGridSquare.java:3794,3801）
local function wasThumpable(obj)
    if not obj:isBarricaded() then return obj:isThumpable() end
    local spr = obj:getSprite()
    local kind = spr and Rules.classify(spr)
    return kind ~= nil and durability(kind, spr, nil) ~= nil
end

-- 這件 IsoThumpable 照「殭屍打不壞」改過（thumpDmg 記號，見 PROOF_DMG；只有本 MOD 會設，legacy 照它認本 MOD 的）：
-- 殭屍打不到，修理不用補。唯讀
function Place.protected(obj)
    return instanceof(obj, "IsoThumpable") and obj:getThumpDmg() >= PROOF_DMG - 3
end
-- 讀檔時照目前的沙盒值重設「殭屍打不壞」「殭屍敲不破門」（建造時已照當下的值設好）。只改和設定不一致的：兩個選項都關、
-- 沒改過的物件什麼都不動
function Place.harden(obj)
    if instanceof(obj, "IsoThumpable") then
        local on = proof("ZombieProof")
        if on == Place.protected(obj) then return end
        if on then
            obj:setThumpDmg(proofDmg(wasThumpable(obj), obj:getThumpDmg()))
            obj:setIsThumpable(false)
        else
            local k = PROOF_DMG - obj:getThumpDmg()
            obj:setIsThumpable(k % 2 == 1)
            obj:setThumpDmg(k >= 2 and 1 or 8) -- 8＝IsoThumpable 的預設（IsoThumpable.java:106）
        end
    elseif Place.keyed(obj) then -- 燈、家電（擋路的打得壞，見 newLight、newAppliance）
        local p = obj:getSprite() and obj:getSprite():getProperties()
        if not p then return end
        local want = (p:has(F.solid) or p:has(F.solidtrans)) and not proof("ZombieProof")
        if obj:isMovedThumpable() ~= want then obj:setMovedThumpable(want) end
    elseif instanceof(obj, "IsoDoor") then
        if proof("ZombieProofDoors") then
            if obj:getHealth() ~= DOOR_HP then obj:setHealth(DOOR_HP) end
        elseif obj:getHealth() > obj:getMaxHealth() then
            obj:setHealth(obj:getMaxHealth())
        end
    end
end

-- 沙盒「容器容量倍率」（ContainerCapacityMultiplier）：圖塊寫的容量 × 倍率（四捨五入），最多 100：世界容器的 getCapacity 夾在
-- 100（ItemContainer.java:170），伺服器搬東西照它檢查（TransactionManager.java:247-253,272-278），設更大也放不進去。原本的容量
-- 照引擎建容器的算法（IsoObject.java:5272-5291；沒寫時一般 50、冷凍庫 15，ItemContainer.java:93）；認不出來的不動，本來就 ≥100 的
-- 算出來也是 100，和 getCapacity 一樣，不動。容量隨存檔（ItemContainer.java:2487,2506）。建造時在送給玩家之前設，讀檔時兩端照目前的值重設。
-- 倍率 1 不接管：不寫容量，只把有 builderCap 記號（本 MOD 照倍率寫過）的改回圖塊原值、清記號。別的 MOD 升級過的容器整個跳過，
-- 否則每次讀格子都把它們的容量蓋回去（issue #9）。記號只由伺服器（單人那一端）寫：客戶端拿到的是伺服器送來的物件與 modData
local function upgraded(md, n)
    -- Customizable Containers（2719850086）：升級時寫 CCStorageTier（TieredStorageHandling.lua:1226-1228），只在開局、讀檔、
    -- OnObjectAdded 重套（:1952-1954），走遠再回來不重套
    if md.CCStorageTier ~= nil then return true end
    -- Upgradeable Storage（3636241120）：每個容器 i 記 _Bonus_<i>、_BaseCapacity_<i>（UpgradeableStorage_Config.lua:79,132）；
    -- 有 BaseCapacity 時它包過的 getCapacity 就照它算（UpgradeableStorage_Server.lua:184-206）
    for i = 0, n - 1 do
        if md["UpgradeableStorage_BaseCapacity_" .. i] ~= nil or (tonumber(md["UpgradeableStorage_Bonus_" .. i]) or 0) > 0 then
            return true
        end
    end
    return false
end

-- 這個容器的圖塊原值：照引擎建容器的算法（同上）；認不出來的回 nil
local function capBase(p, c, i)
    if c and i == 0 and p:has(F.container) then return tonumber(p:get("ContainerCapacity")) or 50 end
    if c and c:getType() == "freezer" then return tonumber(p:get("FreezerCapacity")) or 15 end
    return nil
end

-- 沙盒容量倍率，取到百分之一：二進位存不準的倍率直接乘，會在 .5 邊界少一格（50×1.15、15×4.1；滑桿一格 0.1 也會碰到）
local function capMult()
    return math.floor((tonumber(Entry.settings().ContainerCapacityMultiplier) or 1) * 100 + 0.5)
end

-- 圖塊原值套倍率（m＝百分之一，capMult 取的），整數四捨五入；最多 100（ItemContainer.getCapacity 的上限）
function Place.capOf(base, m)
    return math.min(100, math.floor((base * m + 50) / 100))
end

-- 這張圖蓋好後的容器（詳情用）：照引擎建容器的算法（IsoObject.createContainersFromSpriteProperties，capBase 同一份），
-- { { 容器種類, 容量 }, … }，沒有容器回 nil。raw＝不套倍率（建造配方蓋的是原版物件，fitContainers 不管）
local NO_BOX = { fruitbusha = true, fruitbushb = true, fruitbushc = true, fruitbushd = true, fruitbushe = true, corn = true }
function Place.capacitiesOf(spr, raw)
    local p = spr:getProperties()
    local ctype = p:get("container")
    if ctype and NO_BOX[ctype] then return nil end
    local m = raw and 100 or capMult()
    local out
    if p:has(F.container) then out = { { ctype, Place.capOf(tonumber(p:get("ContainerCapacity")) or 50, m) } } end
    if p:has("Freezer") then
        out = out or {}
        out[#out + 1] = { "freezer", Place.capOf(tonumber(p:get("FreezerCapacity")) or 15, m) }
    end
    return out
end

function Place.fitContainers(obj)
    local n = obj:getContainerCount()
    if n == 0 then return end
    local spr = obj:getSprite()
    local p = spr and spr:getProperties()
    if not p then return end
    local md = obj:hasModData() and obj:getModData()
    if md and upgraded(md, n) then return end
    local m = capMult()
    if m == 100 and not (md and md.builderCap) then return end -- 倍率 1 套下面同一條算式就是圖塊原值
    local mine = false
    for i = 0, n - 1 do
        local c = obj:getContainerByIndex(i)
        local base = capBase(p, c, i)
        if base then
            mine = true
            local want = Place.capOf(base, m)
            if c:getCapacity() ~= want then c:setCapacity(want) end
        end
    end
    -- 容量本來就等於算出來的值也記：舊存檔讀進來才補得到記號
    if mine and not isClient() then obj:getModData().builderCap = m ~= 100 or nil end
end

-- 舊版留下、還沒補名稱的本 MOD 物件：引擎欄位已照本 MOD 的選項改過（thumpDmg、門的 10 億耐久），或伺服器帳本有這一件（燈、
-- 家電、整組門）→ true。只有容量和圖塊原值不同（別的 MOD 沒升級過）→ "cap"：別的 MOD 也可能這樣改，只夠讓容量照倍率
local function legacy(obj)
    if Place.protected(obj) then return true end
    if instanceof(obj, "IsoDoor") and obj:getHealth() == DOOR_HP then return true end
    local L = MinidoracatBuilder.Ledger
    if L and (Place.keyed(obj) and L.get(obj) or Place.doorAnchor(obj) == obj and L.getDoor(obj)) then return true end
    local n = obj:getContainerCount()
    local p = n > 0 and obj:getSprite() and obj:getSprite():getProperties()
    if not p or upgraded(obj:getModData(), n) then return false end
    for i = 0, n - 1 do
        local c = obj:getContainerByIndex(i)
        local base = capBase(p, c, i)
        if base and c:getCapacity() ~= base then return "cap" end
    end
    return false
end

-- 引擎欄位 name 對得上記號嗎（Place.built 的第一句；客戶端讀檔清擋整格旗標前也照這一句核對，migrate）。整組門看第一片。
-- 回 對不對得上、認的那件、記號
local function nameMatches(obj, ...)
    local id = ...
    local a = Place.doorAnchor(obj)
    if a and a ~= obj then obj, id = a, nil end
    id = id or (obj:hasModData() and obj:getModData().builderEntry)
    if not id then return false, obj, nil end
    -- 名稱相符還要記號是登錄過的真圖（Entry.real：namedMap 的空名稱、佔位項不算）：原版建造的名稱是一般字串、遷移
    -- 認不得的舊物件名稱設成空字串，記號寫成同一個字串不算。圖塊包拿掉的（物件沒有圖名）記號查不到圖，照舊憑名稱認
    -- （空圖門換成原版門要照它認），但空字串記號不算（遷移補的空名稱會對上）
    return obj:getName() == id and (Entry.real(Entry.sprite(id)) or (obj:getTextureName() == nil and id ~= "")), obj, id
end
-- 這件是不是本 MOD 蓋的（整組門看第一片）。記號（modData）只用來挑候選：伺服器與單機再看物件名稱，本 MOD 蓋好、搬家具放下時
-- 都設成記號那張圖名（引擎欄位，跟著存檔）；名稱對不上的照 legacy 認，認了補上名稱。客戶端照記號（它算的只給自己看，
-- 伺服器送來的物件為準）。id＝記號（nil＝取物件的頂層記號）。第二個回傳值：沒認成，但容量可以照倍率（legacy 的 "cap"）
function Place.built(obj, ...)
    if isClient() then return true end
    local ok, o, id = nameMatches(obj, ...)
    if ok then return true end
    if not id then return false end
    local ev = legacy(o)
    if ev ~= true then return false, ev == "cap" end
    -- 圖是泥土、記號是別的圖：不照記號補名稱，回填只憑名稱認拆剩的泥土片（Basement.lua 的 bared），補了會把泥土地板認成拆剩的
    local spr = o:getSprite()
    if id == Place.DIRT or not (spr and spr:getName() == Place.DIRT) then o:setName(id) end
    return true
end

-- ---------------------------------------------------------------- 空圖門、窗簾（圖塊包拿掉之後）
-- 門、窗簾的圖來自後來拿掉的圖塊包：讀檔時圖是佔位圖（getTextureName 為 nil），另一張圖的欄位是 null（IsoDoor.java:759-760、
-- IsoCurtain.java:126-139），存檔不判空就丟例外（IsoDoor.java:781-782、IsoCurtain.java:148-152），那一塊存不了；多人時伺服器那一塊也
-- 序列化失敗、送不到玩家手上（PlayerDownloadServer.java:230-241）。closedSprite 沒有 setter，原地換圖救不了（實機 elev-pu-1126c）：
-- 拆掉、原位放一扇原版門，位置、方向、開關、鎖、鑰匙編號照舊，modData 照抄；不退料，整組門的帳本鍵是第一片的位置與方向，重建後
-- 不變。窗簾拆掉、掉 1 張床單（圖沒了分不出掛在哪一面）。
-- 只在伺服器與單機：讀檔回呼只排隊（回呼裡不移除，見上面），下一個 OnTickEvenPaused 做。不用 OnTick：伺服器沒人時暫停
-- （PauseEmpty 預設 true，第一位玩家下載地圖時還不在玩家表裡），不發 OnTick；OnTickEvenPaused 不看暫停，在同一幀的載入之後、
-- 送區塊之前（GameServer.java:1012,1060,1106、IngameState.java:1346,1515-1519）。
-- 整組門靠各片的記號（builderEntry＝蓋的時候那一片關著的圖名）與位置認，帳本當輔助（寬 2 的車庫門、多個候選、鄰格沒載入）。
-- 鄰格的區塊沒載入、帳本證實有一組跨過去才等（等待表；之後每次有格子載入重看一次，不常駐）；二樓以上的空氣格不算沒載入。
local DD_TS, GD_TS = "fixtures_doors_fences_01_", "walls_garage_01_"
local VAN = { -- 換上的原版圖（離線讀原版 tiledef）
    single = { [true] = { "fixtures_doors_01_1", "fixtures_doors_01_3" }, [false] = { "fixtures_doors_01_0", "fixtures_doors_01_2" } },
    -- 雙開門第 1–4 片 { 關, 開 }（開＝IsoDoor 的 DoubleDoorNorth／WestSpriteOffset，IsoDoor.java:139-140）。用 48–63 這組木柵門：
    -- 屬性和原版配方那組（96–111）一樣，但 96–99、104–107 在 entity_wood_doubledoor.txt 帶 EntityScript，Rules.kindOf 回 ENTITY，
    -- 換上去後本工具拆不掉也不列（實機 sp4）；48–63 沒有任何實體腳本引用
    double = { [true] = { { 50, 55 }, { 51, 54 }, { 58, 62 }, { 59, 63 } },
        [false] = { { 56, 60 }, { 57, 61 }, { 48, 53 }, { 49, 52 } } },
    garage = { [true] = 3, [false] = 0 }, -- 頭片關著的編號；中段 +1、尾片 +2，開著 +8
}
-- 雙開門各片和第 1 片的位置差 OFF[north][open][i]（IsoDoor.java:141-148），記號的編號差 DNUM[north][i]（同 Entry 的 DOUBLE_N／W）
local OFF = {
    [true] = { [false] = { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 3, 0 } }, [true] = { { 0, 0 }, { 0, 1 }, { 3, 1 }, { 3, 0 } } },
    [false] = { [false] = { { 0, 0 }, { 0, -1 }, { 0, -2 }, { 0, -3 } }, [true] = { { 0, 0 }, { 1, 0 }, { 1, -3 }, { 0, -3 } } },
}
local DNUM = { [true] = { 0, 1, 8, 9 }, [false] = { 0, 1, -8, -7 } }
-- 讀檔回呼每件沒記號的特殊物件都問一次：方法預先取出（同下面的 getSpecialObjects）
local objectMethods = __classmetatables and IsoObject and __classmetatables[IsoObject.class]
local textureName = objectMethods and objectMethods.__index.getTextureName or function(o) return o:getTextureName() end

local function markOf(obj)
    local md = obj:hasModData() and obj:getModData()
    return md and md.builderEntry or nil
end
-- 記號拆成圖集名與編號
local function entryOf(obj)
    local e = markOf(obj)
    if type(e) ~= "string" then return nil end
    local ts, n = e:match("^(.*)_(%d+)$")
    return ts, tonumber(n)
end

-- 那一格同方向的空圖 IsoDoor。區塊沒載入回 false；沒有（含格子物件不存在：二樓以上的空氣，IsoChunk.java:2398-2406）回 nil
local function orphanAt(x, y, z, north)
    local cell = getCell()
    if not cell:getChunkForGridSquare(x, y, z) then return false end
    local sq = cell:getGridSquare(x, y, z)
    local list = sq and sq:getSpecialObjects()
    for i = 0, (list and list:size() or 0) - 1 do
        local o = list:get(i)
        if instanceof(o, "IsoDoor") and o:isNorth() == north and textureName(o) == nil then return o end
    end
    return nil
end

-- X 是本工具雙開門的一片：第 1、4 片都在、都有記號、同圖集、編號差對、開關同 X → "double", { [1..4] = 片或 nil（缺片） }。
-- 第 2、3 片開關過就沒記號（IsoDoor.java:2738-2745），不要求；但開關要同整組（引擎四片一起翻，IsoDoor.java:2603-2621），記號拆得出來
-- 就要是這一組的編號，不然是同格同方向別的門（原本那片壞了、拆了），當缺片，它自己另外換。第 1 或 4 片的區塊沒載入、帳本有那一組 → "wait"
local function doubleDoor(X, x, y, z, north, open, Ledger)
    local ts, n = entryOf(X)
    local dx, dy, offs, wait = north and 1 or 0, north and 0 or -1, OFF[north][open], false
    for i = 1, 4 do
        local ax, ay = x - offs[i][1], y - offs[i][2]
        local a, p = orphanAt(ax, ay, z, north), orphanAt(ax + 3 * dx, ay + 3 * dy, z, north)
        if a == false or p == false then
            wait = wait or Ledger.doorAt(ax, ay, z, north) ~= nil
        elseif a and p then
            local ats, an = entryOf(a)
            local pts, pn = entryOf(p)
            if ats and ats == pts and pn - an == DNUM[north][4] and a:isOpen() == open and p:isOpen() == open
                and (not ts or (ts == ats and n - an == DNUM[north][i])) then
                local parts = {}
                for j = 1, 4 do
                    local o = orphanAt(ax + offs[j][1], ay + offs[j][2], z, north)
                    if o == false then return "wait" end
                    if o and (j == 2 or j == 3) then
                        local ots, on = entryOf(o)
                        if o:isOpen() ~= open or (ots and (ots ~= ats or on - an ~= DNUM[north][j])) then o = nil end
                    end
                    parts[j] = o
                end
                return "double", parts
            end
        end
    end
    return wait and "wait" or nil
end

-- X（記號拆得出圖集與編號，orphanGroup 先擋）是本工具車庫門的一片：依序試 X 是中段、頭片、尾片（頭片編號 H、中段 H+1、尾片 H+2），
-- 往 −d 走到頭片、再往 +d 走到尾片，每片都要空圖、同方向、有記號、同圖集。寬 2 的要頭片有帳本（不然並排兩扇編號差 2 的單扇門
-- 會被當成一座）。成立的不只一個時取頭片有帳本的那一個（兩款連號的車庫門緊貼並排）。走到沒載入的格子、帳本證實有一組跨過去 → "wait"
local function garageDoor(X, x, y, z, north, Ledger)
    local ts, n = entryOf(X)
    local dx, dy = north and 1 or 0, north and 0 or -1
    local function num(o)
        local ots, on = entryOf(o)
        return ots == ts and on or nil
    end
    local found, wait = {}, false
    for _, back in ipairs({ 1, 0, 2 }) do
        local H, head, hx, hy = n - back, back == 0 and X or nil, x, y
        for k = 1, back > 0 and 64 or 0 do
            local o = orphanAt(x - k * dx, y - k * dy, z, north)
            if o == false then -- 頭片還不知道：往前任一格有帳本就等
                for k2 = k, 64 do
                    if Ledger.doorAt(x - k2 * dx, y - k2 * dy, z, north) then wait = true break end
                end
                break
            end
            local m = o and num(o)
            if m == H then head, hx, hy = o, x - k * dx, y - k * dy break end
            if m ~= H + 1 then break end
        end
        local parts = head and { head }
        for k = 1, parts and 64 or 0 do
            local o = orphanAt(hx + k * dx, hy + k * dy, z, north)
            if o == false then
                wait = wait or Ledger.doorAt(hx, hy, z, north) ~= nil
                parts = nil
                break
            end
            local m = o and num(o)
            if m ~= H + 1 and m ~= H + 2 then parts = nil break end
            parts[#parts + 1] = o
            if m == H + 2 then break end
            if k == 64 then parts = nil end
        end
        local ledger = parts and Ledger.doorAt(hx, hy, z, north) ~= nil
        if parts and (#parts > 2 or ledger) then found[#found + 1] = { parts = parts, ledger = ledger } end
    end
    if #found == 1 then return "garage", found[1].parts end
    if #found > 1 then
        local hit = {}
        for _, c in ipairs(found) do if c.ledger then hit[#hit + 1] = c end end
        if #hit == 1 then return "garage", hit[1].parts end
        print(LOG .. "ORPHAN ambiguous " .. x .. "," .. y .. "," .. z)
    end
    return wait and "wait" or nil
end

-- 空圖門 X 是哪一種："double"／"garage", 各片；"single"（有記號）；"foreign"（認不得）；"wait"（等鄰格載入）
local function orphanGroup(X)
    local sq, Ledger = X:getSquare(), MinidoracatBuilder.Ledger
    local x, y, z, north = sq:getX(), sq:getY(), sq:getZ(), X:isNorth()
    local kind, parts = doubleDoor(X, x, y, z, north, X:isOpen(), Ledger)
    if kind == "double" then return kind, parts end
    local wait = kind == "wait"
    if entryOf(X) then -- 拆不出編號的記號（配方的 recipe:…、空字串、非字串）不會是車庫門的一片：照單扇換
        kind, parts = garageDoor(X, x, y, z, north, Ledger)
        if kind == "garage" then return kind, parts end
        wait = wait or kind == "wait"
    end
    if wait then return "wait" end
    return markOf(X) and "single" or "foreign"
end

-- 車庫門上本工具掛的牆面疊圖（Place.wallAt 那條邊沒有牆、窗時退到車庫門）：舊片的附加圖 hung（移除前讀的）掛到新片。舊片移除時
-- 覆蓋帳本不會清（空圖門的屬性表是 null，getGarageDoor 找不到它，Overlays.drop 對不上），新片接著當宿主就照舊有效；
-- 新片不是那條邊的宿主（換成單扇門）或那張圖也不在了的，帳本那幾筆的退料掉在地上、清掉，記號跟著拿掉。別的附加圖照掛。
-- 不是宿主時記號只是線索、不是帳本依據（Overlays.drop）：那條邊現在的宿主身上還掛著同名的圖，那筆帳是它的，不動
local function carryOverlays(new, sq, north, hung)
    local md, edge = new:getModData(), north and "N" or "W"
    local Overlays = MinidoracatBuilder.Overlays
    local host = Place.wallAt(sq, edge) == new
    local own = type(md.builderOverlays) == "table" and md.builderOverlays or {}
    local keep, any = {}, false
    for _, spr in ipairs(hung) do
        local name = spr:getName()
        if host or not own[name] then
            new:addAttachedAnimSprite(spr)
            if own[name] then keep[name], any = true, true end
        end
    end
    if md.builderOverlays ~= nil then md.builderOverlays = any and keep or nil end
    local ledger = host and Overlays and Overlays.at(sq, edge) or {}
    if not host and Overlays then -- 不是宿主：只清舊片記號寫著、現在的宿主也沒掛的（那條邊的帳本可能是別的宿主的）
        local wall = Place.wallAt(sq, edge)
        for name in pairs(own) do
            local live = type(name) == "string" and not (wall and attachedAt(wall, name))
            ledger[name] = live and Overlays.get(sq, name, edge) or nil
        end
    end
    for name, items in pairs(ledger) do
        if not keep[name] then
            for ft, c in pairs(items) do
                for _ = 1, c do sq:AddWorldInventoryItem(ft, 0.5, 0.5, 0) end
            end
            Overlays.forget(sq, name, edge)
            print(LOG .. "ORPHAN overlay " .. at(sq) .. " " .. edge .. " " .. name .. " -> gone, refund dropped")
        end
    end
    if #hung > 0 then new:transmitUpdatedSpriteToClients() end
    new:transmitModData() -- 記號可能改了（finish 已經送過整件）
end

-- 拆掉 old、原位放原版門 name（開著的圖 openName），回換了幾片（old 不在格子上、或移除沒成功回 0）。moves＝雙開門第 2、3 片：開著時
-- 在別的格子上，照引擎換片的寫法用開門圖建、加在最後（IsoDoor.java:2738-2742）；其餘用關門圖建，開著再換圖（closedSprite、
-- openSprite 是建構時的值，sprite 是開門圖，同引擎開門後的欄位；不靠圖上的 open 旗標）。新門先建好（建構不放上格子）再移除舊門，
-- 移除成不成功事後看格子清單（例外被吞掉時回傳值不可靠；同 Place.fill）
local function rebuildDoor(old, name, openName, ours, moves, label)
    local sq, north, open = old:getSquare(), old:isNorth(), old:isOpen()
    local keyId, byKey, locked, hp = old:getKeyId(), old:isLockedByKey(), old:isLocked(), old:getHealth()
    local md, sheet = old:hasModData() and old:getModData(), old:HasCurtains() ~= nil
    local was, moved = markOf(old), moves and open
    local list, hung = old:getAttachedAnimSprite(), {} -- 圖還在的才掛（圖塊包一起拿掉的那幾張不掛）
    for i = 0, (list and list:size() or 0) - 1 do
        local spr = list:get(i):getParentSprite()
        local s = spr and spr:getName()
        if s and Entry.sprite(s) then hung[#hung + 1] = spr end
    end
    if not sq:getObjects():contains(old) then return 0 end
    local new = IsoDoor.new(getCell(), sq, moved and openName or name, north)
    sq:transmitRemoveItemFromSquare(old, false)
    if sq:getObjects():contains(old) then
        print(LOG .. "ORPHAN door " .. at(sq) .. " not removed, skipped")
        return 0
    end
    if open then
        new:setOpen(true)
        if not moved then new:setSpriteFromName(openName) end
    end
    new:setKeyId(keyId) -- 不用 checkKeyId：空圖門的屬性表是 null，會丟例外（IsoDoor.java:2208）
    new:setLockedByKey(byKey, false) -- false：不另發同步封包（IsoDoor.java:1836-1847），新門整份資料跟著 finish 送
    new:setLocked(locked)
    local proven = ours and Place.built(old) -- 記號以外也對得上（Place.built）才照選項設耐久、補名稱
    if proven and proof("ZombieProofDoors") then
        new:setHealth(DOOR_HP)
    else
        new:setHealth(math.max(1, math.min(hp, new:getMaxHealth())))
    end
    if md then
        local to = new:getModData()
        for k, v in pairs(md) do to[k] = v end -- 別的 MOD 寫的也留
    end
    if ours then new:getModData().builderEntry = name end
    if proven then new:setName(name) end
    -- 門上的床單是門自己的欄位，沒有不用角色的掛法（IsoDoor.java:2261-2263,2343-2346）：掉在地上
    if sheet then sq:AddWorldInventoryItem("Base.Sheet", 0.5, 0.5, 0) end
    finish(sq, new, not moved and edgeIndex(sq, "door", north) or nil)
    if #hung > 0 or (md and md.builderOverlays ~= nil) then carryOverlays(new, sq, north, hung) end
    Place.repush(sq, "door", new)
    sq:RecalcAllWithNeighbours(true)
    print(LOG .. "ORPHAN door " .. at(sq) .. (north and " N " or " W ") .. label .. " open=" .. tostring(open) .. " locked="
        .. tostring(locked) .. " was=" .. tostring(was) .. " -> " .. (open and openName or name))
    return 1
end

local function dropCurtain(obj)
    local sq, was = obj:getSquare(), markOf(obj)
    if not sq:getObjects():contains(obj) then return 0 end
    sq:transmitRemoveItemFromSquare(obj, false)
    if sq:getObjects():contains(obj) then
        print(LOG .. "ORPHAN curtain " .. at(sq) .. " not removed, skipped")
        return 0
    end
    sq:AddWorldInventoryItem("Base.Sheet", 0.5, 0.5, 0) -- 同原版拿下窗簾拿回 1 張（Cost 也退 sheet）
    print(LOG .. "ORPHAN curtain " .. at(sq) .. " was=" .. tostring(was) .. " -> removed, 1 sheet dropped")
    return 1
end

-- 認不得的空圖門、窗簾（沒有記號、也認不出是本工具整組門的一片）：使用者決定 1 暫定選 C（門換原版單扇木門、不寫記號；窗簾同
-- 有記號的）。改選 A（不動、印 ORPHAN skip）或 B（移除、不重建）只改這個函式
local function foreign(obj)
    if instanceof(obj, "IsoCurtain") then return dropCurtain(obj) end
    local v = VAN.single[obj:isNorth()]
    return rebuildDoor(obj, v[1], v[2], false, false, "foreign")
end

local function fixOrphan(obj)
    if instanceof(obj, "IsoCurtain") then return markOf(obj) and dropCurtain(obj) or foreign(obj) end
    local kind, parts = orphanGroup(obj)
    if kind == "wait" then return kind end
    if kind == "foreign" then return foreign(obj) end
    local north, n = obj:isNorth(), 0
    if kind == "single" then
        local v = VAN.single[north]
        return rebuildDoor(obj, v[1], v[2], true, false, "single")
    end
    if kind == "double" then
        for j = 1, 4 do
            local v = VAN.double[north][j]
            if parts[j] then n = n + rebuildDoor(parts[j], DD_TS .. v[1], DD_TS .. v[2], true, j == 2 or j == 3, "double#" .. j) end
        end
        return n
    end
    local h = VAN.garage[north]
    for k, o in ipairs(parts) do
        local r = h + (k == 1 and 0 or k == #parts and 2 or 1)
        n = n + rebuildDoor(o, GD_TS .. r, GD_TS .. (r + 8), true, false, "garage#" .. k .. "/" .. #parts)
    end
    return n
end

-- 換上的圖動手前整張表查一遍（getNamedMap，不用 getSprite）：缺任何一張就整個不做，不會拆到一半。查到全在才記住；缺的話
-- 只印一次，之後有空圖門排進來再查（只在有空圖門時，32 次查表）
local vanOk, vanWarned = false, false
local function vanillaOk()
    if vanOk then return true end
    local names = { VAN.single[true][1], VAN.single[true][2], VAN.single[false][1], VAN.single[false][2] }
    for _, north in ipairs({ true, false }) do
        for j = 1, 4 do
            names[#names + 1] = DD_TS .. VAN.double[north][j][1]
            names[#names + 1] = DD_TS .. VAN.double[north][j][2]
        end
        for r = 0, 2 do
            names[#names + 1] = GD_TS .. (VAN.garage[north] + r)
            names[#names + 1] = GD_TS .. (VAN.garage[north] + r + 8)
        end
    end
    for _, name in ipairs(names) do
        if not Entry.sprite(name) then
            if not vanWarned then print(LOG .. "ORPHAN vanilla door sprite missing: " .. name .. "; blank doors left as they are") end
            vanWarned = true
            return false
        end
    end
    vanOk = true
    return true
end

-- 通知附近玩家（使用者決定 2＝B）：一處＝一次 fixOrphan（一組雙開門、一座車庫門、一片窗簾各算一處），同一輪合併一則。
-- 附近＝每軸水平距離 ≤ NOTICE_R，不限樓層：伺服器替玩家載入他 ±range/2*8 格碰到的整塊 64 格 ServerCell（ServerMap.java:260-268），
-- range 夾在 12..20（GameServer.java:2836）→ 因他載入的格子每軸最遠 80+63 格；單機的 chunk map 最多 19 塊（IsoChunkMap.java:114-119），更近。
-- 當下沒人在範圍內的記進 unseen（只在記憶體、不存檔），玩家送指令時補發（Place.orphanNotice）；不因發送而刪，
-- 同一帶的其他玩家進服也收得到
local NOTICE_R, NOTICE_MAX = 143, 256
local unseen, noticed = {}, {}
local function close(p, q)
    return math.abs(q[1] - math.floor(p:getX())) <= NOTICE_R and math.abs(q[2] - math.floor(p:getY())) <= NOTICE_R
end
local function nearCount(p, pts)
    local n = 0
    for _, q in ipairs(pts) do if close(p, q) then n = n + 1 end end
    return n
end
local function notice(p, n)
    local Server = MinidoracatBuilder.Server
    print(LOG .. "ORPHAN notice " .. Server.who(p) .. " n=" .. n)
    Server.send(p, "orphanFixed", { n = n })
end
local function noticeRound(pts)
    local list, people, hit, sent = getOnlinePlayers(), {}, {}, false
    if isServer() then
        for i = 0, (list and list:size() or 0) - 1 do people[#people + 1] = list:get(i) end
    else -- 單機的 getOnlinePlayers 是空的（LuaManager.java:4474-4480）；Server.send 不分玩家，只發一則
        for i = 0, getNumActivePlayers() - 1 do people[#people + 1] = getSpecificPlayer(i) end
    end
    for _, p in ipairs(people) do
        local n = 0
        for i, q in ipairs(pts) do
            if close(p, q) then n, hit[i] = n + 1, true end
        end
        if n > 0 and (isServer() or not sent) then notice(p, n) sent = true end
    end
    for i, q in ipairs(pts) do
        if not hit[i] then
            unseen[#unseen + 1] = q
            if #unseen > NOTICE_MAX then table.remove(unseen, 1) end
        end
    end
end
-- 伺服器分派每個指令最前面叫：沒有待補發的、或這位玩家這次開機已經收過就不做。發了才記：進服時還在遠處的，走近後下一個指令
-- 補發。成本：還沒收過的玩家每個指令掃一次 unseen（最多 NOTICE_MAX 筆）
function Place.orphanNotice(player)
    if #unseen == 0 or noticed[player:getUsername()] then return end
    local n = nearCount(player, unseen)
    if n == 0 then return end
    noticed[player:getUsername()] = true
    notice(player, n)
end

local orphans, waiting, fixing = {}, nil, false
local function fixTick()
    local Ledger = MinidoracatBuilder.Ledger
    if not (Ledger and Ledger.instance) then return end -- 帳本還沒建（單機讀檔先讀格子）：留到下一次
    Events.OnTickEvenPaused.Remove(fixTick)
    fixing = false
    local list, old, seen, n, t0, pts = orphans, waiting, {}, 0, getTimestampMs(), {}
    orphans, waiting = {}, nil
    local fresh = #list
    if old then for i = 1, #old do list[#list + 1] = old[i] end end
    if not vanillaOk() then return end
    for _, obj in ipairs(list) do
        local sq = obj:getSquare()
        -- 格子物件會回收重用：還是目前載入的那一格、這一片還在上面才動（同 Place.relink）；同一組的其他片被換掉後這裡就跳過
        if not seen[obj] and sq and getCell():getGridSquare(sq:getX(), sq:getY(), sq:getZ()) == sq
            and sq:getSpecialObjects():contains(obj) then
            seen[obj] = true
            local ok, r = pcall(fixOrphan, obj)
            if not ok then
                print(LOG .. "ORPHAN fix failed: " .. tostring(r))
            elseif r == "wait" then
                waiting = waiting or {}
                waiting[#waiting + 1] = obj
            else
                n = n + r
                if r > 0 then pts[#pts + 1] = { sq:getX(), sq:getY() } end
            end
        end
    end
    if n > 0 or fresh > 0 then
        print(LOG .. "ORPHAN fixed " .. n .. ", waiting " .. (waiting and #waiting or 0) .. ", " .. (getTimestampMs() - t0) .. " ms")
    end
    if #pts > 0 then
        local ok, err = pcall(noticeRound, pts)
        if not ok then print(LOG .. "ORPHAN notice failed: " .. tostring(err)) end
    end
end
local function kick()
    if not fixing then
        fixing = true
        Events.OnTickEvenPaused.Add(fixTick)
    end
end
-- 讀檔回呼命中空圖時叫（呼叫端先判空圖，平常不必問 isClient）
local function queueOrphan(obj)
    if isClient() or not (instanceof(obj, "IsoDoor") or instanceof(obj, "IsoCurtain")) then return end
    orphans[#orphans + 1] = obj
    kick()
end

function Place.migrate(obj)
    local md = obj:hasModData() and obj:getModData() -- 每個特殊物件都走這裡，Java 呼叫只做一次
    if not (md and md.builderEntry) then
        -- 原版撿起再放下的（onAdded）：在特殊物件裡（原版放下用 AddSpecialObject，存檔記旗標，IsoGridSquare.java:2856,3147,3233），
        -- 照目前的倍率補容量
        local moved = md and movedEntry(md)
        if moved then
            local ok, cap = Place.built(obj, moved)
            if ok and Place.keyed(obj) then Place.harden(obj) end -- 撿放過的家電（onAdded）；讀檔早於註冊尋路，不必重推
            if ok or cap then Place.fitContainers(obj) end
            -- 舊版撿放過的只有巢狀記號：補上，再撿放才認得。客戶端可能已經拿到沒有序號的這一格，所以送一次
            if markMovable(obj, moved) and isServer() then obj:transmitModData() end
        end
        -- 撿放的原版或別的 MOD 的牆上開關，在自建房間按過、記了 builderOn（Circuits.vanillaToggled 記整間）：單機讀進時一樣照它補回，
        -- 不然同房本工具的開關補回開、它留在被引擎蓋掉的關（issue #28）。多人不走（客戶端照伺服器的值）
        if md and type(md.builderOn) == "boolean" and Place.onLoaded and not (isClient() or isServer()) then
            local sq = obj:getSquare()
            if sq and sq:isUserDefinedRoom() then Place.onLoaded(obj) end
        end
        if textureName(obj) == nil then return queueOrphan(obj) end -- 圖塊包拿掉了（上面「空圖門」一段）
        -- 雙開門第 2、3 片開關過就換成沒記號、耐久照預設的新物件（IsoDoor.java:2738-2742）：照第一片認，讀檔時重套「殭屍敲不破門」
        -- （第一片那格還沒載入時這次漏掉，下次讀檔再補）；同一場裡開關的由 Place.reharden 補
        if instanceof(obj, "IsoDoor") and Place.ourDoor(obj) and Place.built(obj) then Place.harden(obj) end
        return
    end
    -- 有限水的井、泵在拿掉本 MOD 那段讀檔被換成空圖、存檔寫空圖號（api-sources.md「IsoObject 讀檔遇到查不到的圖號」），加回後
    -- 照記號換回本 MOD 的圖（作者 2026-12-22 選修）。記號只當候選：還要是 IsoThumpable、引擎名稱是同一張圖（新蓋時 setName 寫的，
    -- 同 nameMatches）。擋整格照新蓋的規則（isSolid）設回：加回那次圖塊不能用的，下面那段已照空圖清掉。鄰格的碰撞與尋路
    -- 在 LoadGridsquare 之前就照空圖算好（IsoChunk.java:2495,2793），本格屬性重算後連鄰格一起重算
    local entry = md.builderEntry
    if Rules.wellBase(entry) and textureName(obj) == nil and Rules.wellReady() and instanceof(obj, "IsoThumpable")
        and obj:getName() == entry then
        local spr = Entry.sprite(entry)
        local p = spr:getProperties()
        obj:setSprite(spr)
        obj:setBlockAllTheSquare(p:has(F.solid) or p:has(F.solidtrans))
        local sq = obj:getSquare()
        if sq then
            sq:RecalcProperties()
            sq:RecalcAllWithNeighbours(true)
        end
    end
    if Place.onLoaded then Place.onLoaded(obj) end -- 客戶端登記開關，房間重建後補切房間燈（Client.lua）
    local ok, cap = Place.built(obj, md.builderEntry)
    if ok then Place.harden(obj) end
    if ok or cap then Place.fitContainers(obj) end
    local sq = obj:getSquare()
    -- 這一格的區域位元對一次（上面的 recheck）。門也排：車庫門、柵欄門自己帶牆屬性，那格可能沒有本工具別的東西
    if sq and not isClient() then
        local x, y, z = sq:getX(), sq:getY(), sq:getZ()
        Place.recheck(x, y, z)
        -- 樓梯頂片：上一層的平台是一般地板物件，讀檔時列不到（Dismantle.lua 的 stairInto：W 型頂片在平台東邊、N 型在南邊）
        if sq:has(T.stairsTW) then
            Place.recheck(x - 1, y, z + 1)
        elseif sq:has(T.stairsTN) then
            Place.recheck(x, y - 1, z + 1)
        end
    end
    if not instanceof(obj, "IsoThumpable") then
        if textureName(obj) == nil then return queueOrphan(obj) end -- 本工具蓋的門、窗簾，圖塊包拿掉了
        -- 舊存檔的家電（newAppliance 以前沒記）
        if markMovable(obj, md.builderEntry) and isServer() then obj:transmitModData() end
        return
    end
    -- 名稱一定要有（見 thumpable 的 setName）。上面 Place.built 認不得的（0.3.0 以前蓋、之後沒照選項改過）補空字串：不當成認得的依據
    if obj:getName() == nil then obj:setName("") end
    if not sq then return end
    local spr = obj:getSprite()
    -- 1.7.0 以前只帶 BlocksPlacement 的也擋整格（thumpable 那段）：清掉，車才開得過。兩端都跑（客戶端自己算車的碰撞）；
    -- 先查旗標，沒擋整格的只多這一次呼叫。客戶端的 Place.built 一律認，這裡另照伺服器那一句（nameMatches）核對名稱：記號可能是
    -- 別的客戶端同步進來的，兩端認的要一樣，車的碰撞才一致。名稱跟著區塊資料送到客戶端（IsoObject 的存檔與送區塊同一套）。
    -- shortcut: 帶 solid 的格邊舊物件（原版加 CommunityTilePack 共 27 張圖）不回修，
    -- 要查種類，每件實心家具讀檔都得多分類一次；有人回報再補
    if ok and obj:isBlockAllTheSquare() and spr and not obj:isStairs()
        and (not isClient() or nameMatches(obj, md.builderEntry)) then
        local p = spr:getProperties()
        if not (p:has(F.solid) or p:has(F.solidtrans)) then
            obj:setBlockAllTheSquare(false)
            sq:RecalcProperties()
        end
    end
    if groundFloor(obj, sq) then
        if obj:isDismantable() then obj:setIsDismantable(false) end
        local Floors = MinidoracatBuilder.Floors
        if not (Floors and Floors.instance) then return end
        if obj:isFloor() and spr and spr:getName() == md.builderEntry and not Floors.get(obj)
            and Cost.refund("floor", spr) == "builder" then
            Floors.put(obj, obj:getBuildMaterials())
        end
        if obj:hasBuildMaterials() then wipe(obj:getBuildMaterials()) end
    elseif spr and not isClient() and spr:getName() == md.builderEntry and hangs(spr) then
        relinkQueue[#relinkQueue + 1] = obj
        if not relinking then
            relinking = true
            Events.OnTick.Add(relinkTick)
        end
    elseif spr and not obj:isCorner() and spr:getProperties():has(F.WallSE) then
        local kind = Rules.classify(spr)
        if kind == nil or kind == "post" then
            obj:setCorner(true)
            obj:setCanPassThrough(false)
        end
    end
end
-- 特殊物件（IsoThumpable 都是）讀檔時另外列一份（IsoGridSquare.java:3232-3235），一般格子沒有。伺服器與客戶端每載入一格都叫一次，
-- 這兩個 Java 方法預先從方法表取出、以格子／清單為第一個引數直接呼叫：同一個方法、同樣的引數，只省下每次 sq:method() 的
-- tableget／getmetatable 查表（KahluaThread.java:1113-1148,1195-1240；同 ServerPatch 的 MSP_VfeLoadSlim）。specialObjects 一定是
-- ArrayList（IsoGridSquare.java:323，final）；兩個類別兩端都有暴露（LuaManager.java:1705,2186），取不到時照一般寫法
local squareMethods = __classmetatables and IsoGridSquare and __classmetatables[IsoGridSquare.class]
local listMethods = __classmetatables and ArrayList and __classmetatables[ArrayList.class]
local getSpecialObjects = squareMethods and squareMethods.__index.getSpecialObjects
    or function(sq) return sq:getSpecialObjects() end
local listSize = listMethods and listMethods.__index.size or function(list) return list:size() end
Events.LoadGridsquare.Add(function(sq)
    local list = getSpecialObjects(sq)
    local n = listSize(list)
    if waiting then kick() end -- 空圖門在等鄰格載入：等的是「鄰格載入」，空格也算（kick 一幀最多掛一次 fixTick）
    if n == 0 then return end
    local migrate = MinidoracatBuilder.Place.migrate
    for i = 0, n - 1 do migrate(list:get(i)) end
end)

return Place
