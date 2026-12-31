-- 客戶端：送建造、拆除請求並排動作。游標與視窗呼叫 Client.build，右鍵選單（Menu.lua）與一區拆除（Area.lua）呼叫
-- Client.dismantle／Client.dismantleMany；這裡只做請求、排隊、收結果。客戶端的判斷只給畫面用；能不能蓋、扣什麼料、
-- 能不能拆、退什麼料都由伺服器重算（Server.intent／Server.complete、Server.dismantleIntent／Server.dismantle）。
require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Messages"
require "MinidoracatBuilder/Materials"
require "TimedActions/MinidoracatBuilderPlaceAction"
require "TimedActions/MinidoracatBuilderDismantleAction"
require "TimedActions/MinidoracatBuilderStandAction"
require "MinidoracatBuilder/Place"
require "MinidoracatBuilder/Check"
require "MinidoracatBuilder/Basement"

MinidoracatBuilder = MinidoracatBuilder or {}
local Client = MinidoracatBuilder.Client or {}
MinidoracatBuilder.Client = Client
local Entry, Messages, Materials = MinidoracatBuilder.Entry, MinidoracatBuilder.Messages, MinidoracatBuilder.Materials
local Check, Place = MinidoracatBuilder.Check, MinidoracatBuilder.Place

local LOG = "[MinidoracatBuilderFor42] "
local MODULE = "MinidoracatBuilder"
local KEEP = 32 -- Client.results 只留最近幾筆

Client.pending = nil -- 最近送出的請求：{ n, e, entry, kind, player, cells = { { x, y, z, d }, ... } }
-- 最近送出、還沒輪完的拆除：{ n, list（送給伺服器的那幾件，照順序）, items（全部，含原版拆解的）, player, done,
-- skipped = { [碼] = 件數 }, refund = { [fullType] = 件數 }, total, left（還沒輪到的件數）, onDone }。輪完就清成 nil
Client.pendingUnbuild = nil
Client.results = {}  -- 伺服器回覆（refused／placed／dismantle*），新的在後；介面與 E2E 讀
-- Client.onResult(cmd, args)：排程設定（Queue.lua）；每則建造回覆（accepted／refused／placed／skipped）收進 results 之後呼叫
local lastNonce = getTimestampMs() % 1000000

-- 伺服器限流（server/Server.lua 的 RATE_WINDOW_MS、RATE_MAX：每人每 5 秒最多 20 個建造、拆除請求，多人連線時超過的
-- 不收也不回覆）。那份在 server 目錄、客戶端讀不到：兩邊要一起改（harness 讀 Server.lua 釘住兩邊一致）。
-- 建造（Client.build）、拆除（Client.dismantleMany）送出時各記一筆；照圖蓋送之前看最近一個窗的總數（手動送的也算）
Client.RATE_WINDOW_MS, Client.RATE_MAX = 5000, 20
local sends = {} -- 最近送出請求的時間（舊的在前）；分割畫面幾位玩家合算（寧可少送）

-- 最近一個限流窗（含兩端，同 Server 的 rateOk）送過幾個請求。順便原地丟掉窗外的與時鐘往回調後「在未來」的紀錄
function Client.recentSends(...)
    local t = (...) or getTimestampMs()
    local n = 0
    for i = 1, #sends do
        local s = sends[i]
        sends[i] = nil
        if s <= t and t - s <= Client.RATE_WINDOW_MS then
            n = n + 1
            sends[n] = s
        end
    end
    return n
end

-- 記一筆送出的請求（只留窗內的，不無限長）
function Client.sent()
    local t = getTimestampMs()
    Client.recentSends(t)
    sends[#sends + 1] = t
end

-- 每種邊（Place.edgeSide）是哪一格的北邊或西邊：{ dx, dy, 是不是北邊 }
local SIDE = { N = { 0, 0, true }, W = { 0, 0, false }, S = { 0, 1, true }, E = { 1, 0, false }, SE = { 0, 0, false },
    NW = { 1, 1, true } }
local standBeside, fillStand
-- 走到 (x, y, z) 旁邊。在格邊上動手的（side＝Place.edgeSide 不是 nil）照原版牆的寫法（ISBuildingObject:walkTo）站在
-- 那條邊的任一側；在上一層的先走到正下方同一條邊旁邊（樓上那格沒有地板時 walkAdjWall 找不到站位），走不到才照上一層找。
-- 樓上的牆角（"SE"）外面沒有地板，站得住的只有斜對角的屋裡那格，原版不看斜角：改找四周站得住的（standBeside）。
-- 其他不站在 own（同一件的其他格）上，在上一層的（屋頂）走到正下方那格旁邊。回 false＝旁邊沒有站得到的空格
-- （luautils.walkAdj／walkAdjWall 沒排走路）；格子沒載入回 nil，照樣送，伺服器回 NOT_LOADED。
-- reach＝牆後那格和這格之間還隔著牆（一格寬的走道）時不換過去，站那邊構不到這格；從樓下往上蓋時不看（樓下的牆不擋，Check.near）
local function walkNear(player, side, x, y, z, ...)
    local own, reach = ...
    local cell = getCell()
    if side ~= nil then
        local s = SIDE[side]
        local below = z > math.floor(player:getZ()) and cell:getGridSquare(x + s[1], y + s[2], z - 1)
        if below and luautils.walkAdjWall(player, below, s[3], true) then return true end
        local sq = cell:getGridSquare(x + s[1], y + s[2], z)
        if sq and luautils.walkAdjWall(player, sq, s[3], true) then return true end
        if side == "SE" and standBeside(player, x, y, z, false) then return true end
        if not sq then return nil end
        return false
    end
    if z > math.floor(player:getZ()) then z, reach = z - 1, nil end
    local sq = cell:getGridSquare(x, y, z)
    if not sq then return nil end
    -- 玩家在那格北／西牆的另一側時，原版改找牆後那一格的旁邊（luautils.getCorrectSquareForWall，luautils.lua:202-210）。
    -- 牆後那格不存在（二樓以上的屋外、地下室沒挖的土）時它回 nil，walkAdj 拿去就丟錯（luautils.lua:137-138），所以先看；
    -- 牆後是土或屋外、和那格之間又隔著牆也找不到。都照那一格本身再找一次
    local wall = luautils.getCorrectSquareForWall(player, sq)
    if wall and (not reach or wall:canReachTo(sq)) and luautils.walkAdj(player, sq, true, own) then return true end
    local adj = AdjacentFreeTileFinder.Find(sq, player, own)
    if not adj then return false end
    ISTimedActionQueue.add(ISWalkToTimedAction:new(player, adj))
    return true
end

-- 別人、殭屍、動物站著的鄰格加進排除清單 skip：原版找站位只看牆、canStand，不看格上有沒有人（AdjacentFreeTileFinder.lua:43-76、
-- IsoGridSquare.java:11836-11842），站不上去，走路中斷、整串佇列清空（unbuild-mp 實機：A 拆完 (2,6) 再拆 (4,6)，最近的
-- 鄰格是 B 站的 (3,6)，拆到一半停下；floorskip-mp 實機：跳過 B 站的那格後，下一格也挑到它）。自己站的那格有別人也照算
-- 能站（已經站在那裡；不然原地拆也被擋）。掃 5×5：原版 walkAdj 先把中心換成牆後那格（getCorrectSquareForWall 往東或往南
-- 一格，luautils.lua:137、202-210）再找鄰格，候選可能離目標兩格；多排除的格子不是候選、不影響找站位
local function skipOccupied(player, x, y, z, skip)
    if z > math.floor(player:getZ()) then z = z - 1 end
    local cell, here = getCell(), player:getCurrentSquare()
    for dy = -2, 2 do
        for dx = -2, 2 do
            local s = cell:getGridSquare(x + dx, y + dy, z)
            local m = s ~= here and s and s:getMovingObjects()
            for k = 0, (m and m:size() or 0) - 1 do
                if m:get(k) ~= player then
                    skip[#skip + 1] = s
                    break
                end
            end
        end
    end
    return skip
end

-- 多格物件不站在自己的其他格上：實心的格子有人站著，伺服器會回 BLOCKED（Place.check 的佔用檢查）。
-- 樓梯照原版走到底片旁邊（ISBuildIsoEntity.lua:16-24）。挖這一格照格邊種類：站在已挖的那一側（四個正交鄰格裡
-- 已挖的，standBeside；隔著土牆動手），沒挖的鄰格沒有地板站不了；不在地下一層（地面點下去）不找站位、回 true：
-- 交給伺服器回 DIG_LEVEL 說該在哪一層挖，找站位會先失敗、誤報 DIG_STAND（第 1 格 queue、第 2 格起 Client.stand 都走這裡）
-- b.skip＝先不站有人的鄰格（skipOccupied），都有人才照原版挑。
-- 同一筆前面幾格放了會擋路的東西（solid）的格子也不站：剛放好的還沒出現時（單機的 complete 晚一步、多人等同步）看起來是空的，
-- 走過去才發現站不上去。地板、地上的標線這類放好照樣站得住，不算
local function solid(kind, d) -- d＝Entry.cells 的一片；樓梯、坡道頂上的平台照站
    local p = d[4]:getProperties()
    return d[5] ~= "platform"
        and (kind == "tree" or kind == "stairs" or p:has(IsoFlagType.solid) or p:has(IsoFlagType.solidtrans))
end
local function walkTo(b, i)
    local player, kind, c = b.player, b.kind, b.cells[i]
    local spr = Entry.face(b.entry, c[4])
    local side = Place.edgeSide(kind, spr, c[1], c[2], c[3])
    if side ~= nil then return walkNear(player, side, c[1], c[2], c[3]) end
    if kind == "dig" and spr:getName() == Entry.DIG_CELL then
        if c[3] ~= -1 then return true end
        return standBeside(player, c[1], c[2], c[3], true, false, b.tried and b.tried[i])
    end
    local cell = getCell()
    local own, x, y = {}, c[1], c[2]
    for _, d in ipairs(Entry.cells(spr)) do
        local o = cell:getGridSquare(c[1] + d[1], c[2] + d[2], c[3] + d[3])
        if o then own[#own + 1] = o end
        if d[5] == "bottom" then x, y = c[1] + d[1], c[2] + d[2] end
    end
    for j = 1, (kind == "floor" or kind == "roof") and 0 or i - 1 do
        local a = b.cells[j]
        for _, d in ipairs(b.gone[j] and {} or Entry.cells(Entry.face(b.entry, a[4]))) do
            local ax, ay = a[1] + d[1], a[2] + d[2]
            -- 只收附近的：找站位時每個候選格都逐筆比對這份清單（範圍同 skipOccupied）
            local o = math.abs(ax - x) <= 2 and math.abs(ay - y) <= 2 and solid(kind, d)
                and cell:getGridSquare(ax, ay, a[3] + d[3])
            if o then own[#own + 1] = o end
        end
    end
    if b.skip then
        local skip = {}
        for i, o in ipairs(own) do skip[i] = o end
        if walkNear(player, nil, x, y, c[3], skipOccupied(player, x, y, c[3], skip), true) then return true end
    end
    return walkNear(player, nil, x, y, c[3], own, true)
end

-- 蓋 e（項目 ID），每格 cells[i] = { x, y, z, d } 一項：原點與朝向（0＝項目本身那一面、1..4＝N、E、S、W、5＝配對面，
-- Entry.face；牆拉長方形圍一圈時四邊的朝向不同）。回 nonce；不能送（項目或某格的朝向不存在、單機時請求當場被拒）回 nil
-- 與原因碼。會清掉玩家目前排著的動作（每人只留一個請求，設計稿）。動作等伺服器回 accepted 才排（單機當場就回）。
-- overlap＝true：同格放置；2：放到檯面上（建造視窗的兩顆鈕），隨請求送去，伺服器照沙盒重算。
-- needTop＝true（配 overlap＝2，照圖蓋的檯面片）：送 t，伺服器沒墊上就回 NO_SURFACE，不落回地上（Check.item 的 opts.needTop）。
-- skip＝true（手拖的，Queue）：地板送 s，輪到的那格站著人、殭屍或動物就跳過、後面照蓋（伺服器回 skipped）；其他種類不送。
-- 車庫門只送一個錨點，第 5 欄是寬度（格數，Cursor.garageAnchor），送成 args.w；其他項目不送 w（伺服器收到會回 BAD_REQUEST）。
-- past＝同一組前面幾筆的結果（Queue 的組），挖地、回填、水面找站位時用，不送出：{ done＝做好的錨點, last＝上一筆最後做的那個（等它同步，
-- 等過就拿掉）, all＝整組的錨點，照施工順序, shut＝沒地方站而跳過的水面, tiles＝只有回填：{ [錨點] = 實際填掉的格子 } }
function Client.build(player, e, cells, ...)
    local overlap, needTop, skip, past = ...
    local entry, code = Entry.resolve(e)
    if not entry then return nil, code end
    local flat = {}
    for _, c in ipairs(cells) do
        if not Entry.face(entry, c[4]) then return nil, "BAD_FACE" end
        for k = 1, 4 do flat[#flat + 1] = c[k] end
    end
    lastNonce = lastNonce % 2000000000 + 1
    local n = lastNonce
    local set = entry.kind == "door" and Entry.doorSet(entry.spr)
    local w = set and set.garage and cells[1] and cells[1][5] or nil
    local args = { n = n, e = e, c = flat, v = Entry.digest(), o = (overlap == true or overlap == 2) and overlap or nil,
        t = overlap == 2 and needTop == true or nil, w = w, s = skip == true and entry.kind == "floor" or nil }
    Client.pending = { n = n, e = e, entry = entry, kind = entry.kind, cells = cells, player = player, skip = args.s,
        past = past }
    Client.pendingUnbuild = nil -- 每人只留一個請求：還沒輪完的拆除，收到回覆也不再排
    ISTimedActionQueue.clear(player)
    Client.sent() -- 伺服器限流照請求數算（單機被限流的也算）
    if isClient() then
        sendClientCommand(player, MODULE, "intent", args)
    elseif not MinidoracatBuilder.Server.intent(player, args) then -- 單機：同一個 Lua 狀態，被拒當場就知道
        local r = Client.results[#Client.results]
        return nil, (r and r.n == n and r.code) or "RATE_LIMITED"
    end
    return n
end

-- 拖一片水面時這一格要站哪：不挑 shut 裡的（{ [Place.key] = true }，含它自己）。
-- 排除清單只放緊鄰這一格的（原版 AdjacentFreeTileFinder 對每個候選格逐筆比對清單，全放會隨格數平方長）。
-- 回站位的格子；false＝旁邊沒有站得到的空格；格子沒載入回 nil，照樣送
local function standToDig(player, c, shut)
    local cell = getCell()
    local sq = cell:getGridSquare(c[1], c[2], c[3])
    if not sq then return nil end
    local skip = {}
    for y = c[2] - 1, c[2] + 1 do
        for x = c[1] - 1, c[1] + 1 do
            if shut[Place.key(x, y, c[3])] then skip[#skip + 1] = cell:getGridSquare(x, y, c[3]) end
        end
    end
    return AdjacentFreeTileFinder.Find(sq, player, skip) or false
end

local guardWalks, skipCell
-- 水面一次挖好幾格（游標已經把格子排成離玩家遠的在前，Cursor.farFirst）：先把每格的站位都排出來。前面的輪到時已經是水，
-- 只能站後面的格子或範圍外，所以從最後一格往回排。沒有站位的那格跳過（issue #48），別格也不站它：站進去再把四周挖掉就出不來。
-- 同一組後面幾筆的（past.all）也一起往回排，只看有沒有站位：後面才會跳過的格子，這一筆也不能站
-- 每格都真的排一次走路：luautils.walkAdj 照排隊當下的位置判斷，覺得已經在旁邊就不排，輪到時玩家卻可能正站在這一格上
-- （挖前一格時站的），伺服器會回有人擋著
local function queueDig(b, busy)
    local shut, stands, list, later = {}, {}, {}, false
    for i, c in ipairs(b.cells) do list[i] = c end
    for _, c in ipairs(b.past and b.past.all or {}) do
        if later then list[#list + 1] = c end
        later = later or c == b.cells[#b.cells]
    end
    -- 前面幾筆放好的（多人可能還沒同步成水）、跳過的也不站
    for _, l in ipairs({ list, b.past and b.past.done or {}, b.past and b.past.shut or {} }) do
        for _, c in ipairs(l) do shut[Place.key(c[1], c[2], c[3])] = true end
    end
    for i = #list, 1, -1 do
        local c = list[i]
        stands[i] = standToDig(b.player, c, shut)
        if stands[i] ~= false then shut[Place.key(c[1], c[2], c[3])] = nil end
    end
    -- 排進空佇列的第一趟走路當場就出發，等不到 guardWalks：確定隔開的先看（Client.sealed）。前面還有玩家自己排的動作（busy）
    -- 就不先看：它做完可能路就通了（例如正在拆牆）
    local off = busy
    for i = 1, #b.cells do
        local w = stands[i] and ISWalkToTimedAction:new(b.player, stands[i])
        if stands[i] == false or w and not off and Client.sealed(b.player, w) then
            skipCell(b, i, w and "UNREACHABLE" or "NO_ROOM")
        else
            if w then ISTimedActionQueue.add(w) end
            off = true
            ISTimedActionQueue.add(MinidoracatBuilderPlaceAction:new(b.player, b.n, i))
        end
    end
end

-- 走不過去或旁邊沒地方站的那一格跳過、後面照做（issue #46、#48，skipCell）。開地下室入口不跳：一次只有一座，照舊停下
-- （b.noRoom，佇列空了以後 Queue.tick 照它提示）
local function skips(b) return b.kind ~= "dig" or b.e == Entry.DIG_CELL or b.e == Entry.DIG_FILL end
Client.skips = skips

-- 這個角色最近真的走失敗過，或剛判定過隔開（Client.sealed 才要先看走不走得到）
local STRAY_MS = 60000
local strayed = {}
function Client.stray(player) strayed[player:getPlayerNum()] = getTimestampMs() end
local function astray(player)
    local at = strayed[player:getPlayerNum()]
    local t = at and getTimestampMs() - at
    return t ~= nil and t >= 0 and t < STRAY_MS -- 時鐘往回調就當沒有（家族 pitfalls）
end

-- 伺服器收下請求後才走路、排動作：請求與動作走不同通道，先到的動作會被當成沒有請求
-- 排隊當下沒排進走路的（找不到站位或沒有格子；第 2 格起任何種類「現在就在旁邊」，
-- luautils.lua:136-142，走完前面幾格就不在旁邊了），先排站位動作，輪到時才找（Client.stand）。回填一律輪到時才找：
-- 排隊當下挑的鄰格可能正是前面要填掉的格子（填成實心土就站不上去），還要先看會不會切斷別處。會跳過有人站著的格子的那種（b.skip，手拖換地板）也是：
-- 排隊當下空著的鄰格，輪到時可能站了人，走不上去整串就停。
-- 最近走失敗過的（astray）連第 1 格都輪到時才找：直接排進空佇列的走路當場就出發，來不及先看走不走得到。挖這一格的下一筆也是：
-- 上一筆最後挖好的那格可能還沒同步到（Client.standReady）。
-- 建造作弊照原版不走過去、原地蓋（ISBuildingObject.lua:212；伺服器也不限距離，Check.near）
local DEFER = { floor = true, roof = true, dig = true }
local function queue(b)
    b.queued, b.gone = true, {} -- gone＝這裡自己跳過的（skipCell）
    local walk = not Materials.cheat(b.player)
    local actions = walk and ISTimedActionQueue.getTimedActionQueue(b.player).queue
    local first = actions and #actions + 1 -- 等伺服器收下時玩家可能排了別的動作（多人），那些不是這一筆的
    if walk and b.kind == "water" and #(b.past and b.past.all or b.cells) > 1 then
        queueDig(b, first > 1)
        return guardWalks(b, first, #actions, false)
    end
    for i, c in ipairs(b.cells) do
        local before = actions and #actions
        local onTurn = walk and (b.e == Entry.DIG_FILL or i > 1 and b.skip or skips(b) and astray(b.player)
            or i == 1 and b.kind == "dig" and b.past and b.past.last)
        local r = walk and not onTurn and walkTo(b, i)
        local late = onTurn or walk and (i > 1 and r == true and #actions == before or r ~= true and skips(b))
        if late then
            ISTimedActionQueue.add(MinidoracatBuilderStandAction:new(b.player, b.n, i))
        elseif walk and r == false then
            print(LOG .. "no free square next to " .. c[1] .. "," .. c[2] .. "," .. c[3] .. "; stopped queuing at " .. i)
            b.noRoom = i
            return
        end
        -- 佇列空著時排進去的第一個動作當場就開始：第 1 格的站位動作可能已經跳過這一格
        if not b.gone[i] then ISTimedActionQueue.add(MinidoracatBuilderPlaceAction:new(b.player, b.n, i)) end
    end
    if walk and skips(b) then guardWalks(b, first, #actions, true) end
end

-- 有實心件擋著的格子：人站在裡面時尋路走不出去（起點就是擋住的，Square.java:55 isReallySolid），走路一開始就失敗。
-- 鄰窗或鄰矮欄的 solidtrans 引擎照樣給走，canStand 是同一條（IsoGridSquare.java:11158-11164）
local function blocked(sq)
    return sq ~= nil and (sq:has(IsoFlagType.solid) or sq:has(IsoFlagType.solidtrans)) and not sq:canStand()
end

-- 第 i 格前面最近的、會有回覆的那一格（這裡自己跳過的 b.gone 不會有），沒有回 0
local function prior(b, i)
    local j = i - 1
    while b.gone[j] do j = j - 1 end
    return j
end

-- 站位動作（MinidoracatBuilderStandAction）開始前：地板、屋頂要等前一格回了 placed 或 skipped（b.last，prior）；前一格建造動作的 perform
-- 當場就開始下一個動作，complete（真正蓋）在後（IsoGameCharacter 的動作迴圈）。地板還要等前一格的地板出現在客戶端
-- （站位靠它；多人要等同步）；挖這一格還要等前一格進了客戶端的地下室集合（standBeside 只站已挖的格子；多人靠 dug）。
-- 其他種類不靠前一格、請求換掉了都不等。拆除那一筆：動作佇列裡排在前面那一件（b.after；斜面格上的地板留到最後排、
-- 不算）是地板就等它的結果；拆好的一樓以下再等舊地板從客戶端的格子上拿掉（原版拆解是同一件換成泥土的圖）、補的泥土
-- 同步到（它才又是站得住的格子，floorStand 才不會誤判 NO_ROOM；dismantled 可能比移除的同步先到）。原版路線的地板
-- 排兩次站位動作，第一次等就好：前一件做完才知道大鎚有沒有砸壞、要不要換備用的（單機的 complete 在下一件開始之後才跑）
function Client.standReady(n, i)
    local u = Client.pendingUnbuild
    if u and u.n == n then
        local j = u.after[i]
        local prev = j and u.list[j]
        if u.armed[i] or u.hold[i] or not (prev and (u.floor[j] or u.hold[j])) then return true end
        if not u.res[j] then return false end
        if u.hold[j] then return u.result[prev] ~= true or not blocked(u.hold[j]) end -- 腳下那件拆掉、格子空出來才走得出去
        if u.result[prev] ~= true or prev.z > 0 then return true end
        local psq = getCell():getGridSquare(prev.x, prev.y, prev.z)
        return psq ~= nil and psq:has(IsoFlagType.solidfloor) and not (prev.obj and psq:getObjects():contains(prev.obj)
            and prev.obj:getSprite():getName() == prev.name)
    end
    local b = Client.pending
    if not (b and b.n == n) or not DEFER[b.kind] then return true end
    local j = prior(b, i)
    local p = b.cells[j]
    if j < 1 then -- 挖地、回填：這一筆前面沒有，看同一組上一筆最後做好的（多人的 dug、basements 可能比 placed 晚到）
        p = b.kind == "dig" and b.past and b.past.last
        if not p then return true end
    elseif b.seen == j then -- 前一個站位動作等過它了（等到了或等滿了），那格之後跳過
        return true
    elseif (b.last or 0) < j then
        return false
    elseif b.kind ~= "floor" and b.kind ~= "dig" then
        return true
    end
    -- 回填：前一格填掉了（離開客戶端的地下室集合）才找站位，fillStand 不挑它
    if b.e == Entry.DIG_FILL then return p ~= nil and not MinidoracatBuilder.Basement.has(p[1], p[2], -1) end
    local sq = p and getCell():getGridSquare(p[1], p[2], p[3])
    if not (sq ~= nil and sq:has(IsoFlagType.solidfloor)) then return false end
    return b.e ~= Entry.DIG_CELL or MinidoracatBuilder.Basement.has(p[1], p[2], p[3])
end

-- 樓上往外還沒蓋的那一格沒有格子（walkNear 回 nil；2026-11-24 實機）：站到它四周已有、能站的格子（通常是剛蓋好的前一格），
-- 挑離玩家最近的；已經站在它旁邊就不走。回 true（不必走或排了走路）或 false（四周沒有能站的格子）。
-- dug＝挖這一格：只看四個正交、已挖（Basement.has）的鄰格；伺服器 Check.item 照同一條驗站的位置，不符回 DIG_STAND。
-- away＝不站有別人、殭屍、動物的格子（isFree(true)，IsoGridSquare.java:3350-3352）；tried＝這一格走不到的站位（skipBuild）
standBeside = function(player, x, y, z, dug, ...)
    local away, tried = ...
    if z > math.floor(player:getZ()) then z = z - 1 end
    local cell, here, best, far = getCell(), player:getCurrentSquare(), nil, math.huge
    local BM = MinidoracatBuilder.Basement
    for dy = -1, 1 do
        for dx = -1, 1 do
            local ok = (dx ~= 0 or dy ~= 0) and (not dug or (dx == 0 or dy == 0) and BM.has(x + dx, y + dy, z))
            local sq = ok and cell:getGridSquare(x + dx, y + dy, z)
            if sq and sq == here then return true end
            if sq and not (tried and tried[sq]) and sq:isFree(away == true) then
                local d = math.abs(x + dx + 0.5 - player:getX()) + math.abs(y + dy + 0.5 - player:getY())
                if d < far then best, far = sq, d end
            end
        end
    end
    if not best then return false end
    ISTimedActionQueue.add(ISWalkToTimedAction:new(player, best))
    return true
end

-- 回填：伺服器連玩家自己都算佔用（Basement.fillPre），站到不會一起填掉的格子：地下一層四個正交、已挖、站得住、走得到
-- 要填那格（canReachTo，中間沒有牆或關著的門：伺服器 Check.near 同一層照拆除查走得到）的鄰格，填的是入口樓梯時不站同一組
-- （其他兩片）的樓梯；填樓梯時也可以站在洞旁邊的地面（洞沒有地板，isFree 不收）。車壓著的格子不站（伺服器照車算佔用，
-- Basement.fillPre）。挑最近的（隔一層的多算幾步）；已經站在其中一格就不走。回 true（不必走或排了走路）或 false（沒有能站的
-- 格子）。gone＝{ [Place.key(x, y, -1)]＝true } 前面填掉的格子（Client.stand）：多人同步慢、站位動作等滿還沒收到它們填掉時也不站。
-- tried＝這一格走不到的站位（skipBuild），沒有是 nil。不是樓梯的，站位都和那格直接相通：一個走不到就都走不到，不再試
local DIRS4 = { { 0, -1 }, { -1, 0 }, { 1, 0 }, { 0, 1 } }
fillStand = function(player, x, y, gone, tried)
    local cell, BM = getCell(), MinidoracatBuilder.Basement
    local tsq = cell:getGridSquare(x, y, -1)
    local stair = Entry.digStairOn(tsq) ~= nil
    local here, best, far = player:getCurrentSquare(), nil, math.huge
    local function try(sq)
        if not (sq and sq:isFree(false) and not sq:isVehicleIntersecting()) then return false end
        if sq == here then return true end
        if tried and tried[sq] then return false end
        local d = math.abs(sq:getX() + 0.5 - player:getX()) + math.abs(sq:getY() + 0.5 - player:getY())
            + math.abs(sq:getZ() - player:getZ()) * 4
        if d < far then best, far = sq, d end
        return false
    end
    for _, d in ipairs(DIRS4) do
        local sq = (stair or not tried) and BM.has(x + d[1], y + d[2], -1) and not gone[Place.key(x + d[1], y + d[2], -1)]
            and cell:getGridSquare(x + d[1], y + d[2], -1)
        if sq and not (stair and Entry.digStairOn(sq)) and not (tsq and not sq:canReachTo(tsq)) and try(sq) then return true end
    end
    for dy = -1, stair and 1 or -2 do
        for dx = -1, 1 do
            if (dx ~= 0 or dy ~= 0) and try(cell:getGridSquare(x + dx, y + dy, 0)) then return true end
        end
    end
    if not best then return false end
    ISTimedActionQueue.add(ISWalkToTimedAction:new(player, best))
    return true
end

-- 不走開就能蓋第 i 格：照伺服器 Check.item 的量法（整件最近的一片，車庫門照寬度 c[5]；佔格邊的不看走不走得到）。
-- 站在會擋路的那片上伺服器不收；站在要換的地板上照送，伺服器自己說有人。挖地、回填、放水只從找好的站位做：伺服器要站在
-- 已挖的鄰格（DIG_STAND）、不能站在要填的那格上；水面從別處挖，會把自己圍住
local function inPlace(b, i)
    local c, kind, here = b.cells[i], b.kind, b.player:getCurrentSquare()
    if kind == "dig" or kind == "water" then return false end
    local spr = Entry.face(b.entry, c[4])
    local set = c[5] and kind == "door" and Entry.doorSet(spr)
    local edge = Place.nearSide(kind, spr, c[1], c[2], c[3])
    local cells = {}
    for k, d in ipairs(set and set.garage and Entry.groupCells(set, c[5]) or Entry.cells(spr)) do
        local x, y, z = c[1] + d[1], c[2] + d[2], c[3] + d[3]
        cells[k] = { x = x, y = y, z = z, role = d[5] }
        if here and not edge and solid(kind, d) and here:getX() == x and here:getY() == y and here:getZ() == z then return false end
    end
    return Check.near(b.player, cells, edge, true) == nil
end

-- 輪到第 i 格才找站位、排走路（站位動作開著 beginAddingActions，走路插在它後面）。找不到站位但伺服器的距離檢查原地就過
-- （屋頂站位算在下一層，前面蓋好的屋頂片不會變出站位），原地蓋。都不行就跳過這一格。回填前先看現在填會不會切斷別處：前面有
-- 跳過的（門鎖著走不過去，伺服器卻當門走得過），通往它的路就不能填，伺服器會回 FILL_CUT、整筆停下，所以先跳過。
-- n 是還沒輪完的拆除那一筆時，改照拆除的規則（unbuildStand）
local unbuildStand
local function added(b) -- 站位動作（佇列第一個）插在它後面幾個
    local a = ISTimedActionQueue.getTimedActionQueue(b.player).queue[1]
    return a and a._numAddedActions or 0
end
function Client.stand(n, i)
    local u = Client.pendingUnbuild
    if u and u.n == n then
        local r = unbuildStand(u, i)
        guardWalks(u, 2, 1 + added(u), false)
        return r
    end
    local b = Client.pending
    if not (b and b.n == n) then return false end
    local c, tried, past = b.cells[i], b.tried and b.tried[i], b.past or { done = {} }
    past.last, b.seen = nil, prior(b, i) -- 等到了或等滿了：後面連著跳過的不再各等一次（standReady）
    local r
    if b.e == Entry.DIG_FILL then
        local gone = {}
        local function filled(a) -- 入口樓梯一個錨點填掉一整組
            for _, t in ipairs(past.tiles and past.tiles[a] or { a }) do gone[Place.key(t[1], t[2], -1)] = true end
        end
        for _, a in ipairs(past.done) do filled(a) end
        for j = 1, i - 1 do
            if not b.gone[j] then filled(b.cells[j]) end
        end
        if Check.item(b.player, b.e, c[4], c, { preview = true, walk = true, planned = gone }) == "FILL_CUT" then
            skipCell(b, i, "FILL_CUT")
            return true
        end
        r = fillStand(b.player, c[1], c[2], gone, tried)
    else
        r = walkTo(b, i)
    end
    if r == nil then
        r = b.skip and standBeside(b.player, c[1], c[2], c[3], false, true) or standBeside(b.player, c[1], c[2], c[3], false)
    end
    if r then
        -- 不等前一格的種類（牆、家具）在單機是前一格還沒放下就先挑站位，可能挑到放下後過不去的那一側：也算 early
        guardWalks(b, 2, 2 + added(b), (b.last or 0) < prior(b, i))
        return true
    end
    if not inPlace(b, i) then skipCell(b, i, tried and "UNREACHABLE" or "NO_ROOM") end
    return true
end

local function remember(cmd, args)
    args.cmd = cmd
    local list = Client.results
    list[#list + 1] = args
    if #list > KEEP then table.remove(list, 1) end
end

local ACCEPT_MS = 10000 -- 送出後這麼久沒有 dismantleAccepted：MP 伺服器限流時不回覆（Server.dismantleIntent 的 rateOk）
local IDLE_MS = 1500    -- 收下後動作佇列空了這麼久還沒輪完，算停下（MP 的回覆比客戶端動作結束晚到；同 Cursor）

local function wireRoute(r)
    if r == "scrap" or r == "s" then return "s" end
    if r == "h" then return "h" end
    return nil
end

-- 拿工具上手，比對現在手上的（輪到那一件才做）。離線測試沒有原版選單時不拿
local function equipFor(player, item, primary)
    local W = ISWorldObjectContextMenu
    if not (W and W.equip) then return end
    local hand
    if primary then hand = player:getPrimaryHandItem() else hand = player:getSecondaryHandItem() end
    W.equip(player, hand, item, primary)
end

-- 原版 walkToAndEquip(…, "scrap") 走路時一律不留排好的動作（keepActions 只在坐著時才是 true，
-- ISMoveableSpriteProps.lua:3070-3124；luautils.lua:119-122、229-232 不留就先清佇列）：一區拆除的第二件起會把前面排好的
-- 動作清掉。照它的分支自己走（keepActions＝true），工具照它的寫法拿上手（equipFor）。地板只拿工具，站位在拿好之後才找
-- （unbuildStand）。缺工具先查，不然會白走過去才跳過。回原因碼（與選用 extra）或 nil。
local function walkScrap(props, b, i, sq)
    local player = b.player
    local o, walked = props.object, nil
    local cheat = (ISMoveableDefinitions and ISMoveableDefinitions.cheat)
        or (player.isMovablesCheat and player:isMovablesCheat())
    local tool, tool2
    if props.scrapThumpable then
        tool, tool2 = Materials.tool(player, "SAW"), Materials.tool(player, "SCREWDRIVER")
        if not cheat and not (tool and tool2) then
            return "NO_TOOL", { tools = Materials.missingTools(player, { "SAW", "SCREWDRIVER" }) }
        end
    else
        tool, tool2 = props:hasScrapTool(player, false), props:hasScrapTool(player, true)
        if not cheat and not (tool and tool2) then
            return "NO_TOOL", { tools = MinidoracatBuilder.Dismantle.missingScrapTools(player, props,
                { haveTool = tool ~= false, haveTool2 = tool2 ~= false }) }
        end
    end
    if b.floor[i] or b.stuck then
        walked = true
    elseif props.type == "Window" or props.type == "WindowObject" then
        local dir = props.facing
        if props.type == "Window" then dir = (dir == "N" or dir == "S") and "S" or "E" end
        local frame = props:getWallForFacing(sq, dir, "WindowFrame")
        walked = frame and luautils.walkAdjWindowOrDoor(player, sq, frame, true)
    elseif o and (instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o.isDoor and o:isDoor())
        or (o.getType and o:getType() == IsoObjectType.wall)) then
        walked = luautils.walkAdjWindowOrDoor(player, sq, o, true)
    elseif props.scrapThumpable or not props.walkAdj then
        walked = luautils.walkAdj(player, sq, true)
    else
        -- 同 walkNear：那格（多格的每一格）北／西牆後那一格不存在時，原版 walkAdj 與 walkAdjSquares 拿去就丟錯
        -- （luautils.lua:137-138、386-390；ISMoveableSpriteProps.lua:2974-2978,3048-3066），照那一格本身找站位
        local left, top = props:getSpriteGridTopLeft(sq:getX(), sq:getY())
        local fine = luautils.getCorrectSquareForWall(player, sq) ~= nil
        for _, s in ipairs(props:getMultiTileSquares(left, top, sq:getZ()) or {}) do
            fine = fine and luautils.getCorrectSquareForWall(player, s) ~= nil
        end
        if fine then
            walked = props:walkAdj(player, sq, true)
        else
            local adj = AdjacentFreeTileFinder.Find(sq, player)
            if adj then ISTimedActionQueue.add(ISWalkToTimedAction:new(player, adj)) end
            walked = adj ~= nil
        end
    end
    if not walked and not cheat then return "NO_ROOM" end
    if props.scrapThumpable then
        if tool then equipFor(player, tool:getType(), true) end
        if tool2 then equipFor(player, tool2:getType(), false) end
        return nil
    end
    if not (tool and tool2) then return nil end -- 搬運作弊缺工具照拆
    if tool ~= true then equipFor(player, tool, true) end
    if tool2 ~= true then
        if not instanceof(tool2, "Clothing") then
            equipFor(player, tool2, false)
        elseif not player:isEquippedClothing(tool2) then -- 焊接面罩
            ISInventoryPaneContextMenu.wearItem(tool2, player:getPlayerNum())
        end
    end
    return nil
end

-- obj 還在格子上時回那一格，不然 nil。引擎拿掉物件不清 square（removeFromSquare 只從清單拿掉，IsoObject.java:4580-4585；
-- 只有 reset() 清，:2199），getSquare() 照樣有值：要看格上的物件清單還有沒有它
local function onSquare(obj)
    local sq = obj and obj:getSquare()
    return sq and sq:getObjects():contains(obj) and sq or nil
end

-- 拆除項目（Client.dismantleMany 的一件）還是選的時候那一件：物件看格上清單（onSquare）；掛圖（host＝選的時候的宿主）照
-- 格子與圖名重查（Dismantle.overlay），宿主換了＝拆了重掛，不是同一張（伺服器照座標與圖名拆，會拆到別人的；同 Queue 的 locate）。
-- 面板、選單、確認框開著時世界會變：送出前（Area.item、confirmLast）都走這裡
function Client.still(it)
    if it.obj then return onSquare(it.obj) ~= nil end
    if not it.host then return true end
    local sq = getCell():getGridSquare(it.x, it.y, it.z)
    local ov = sq and MinidoracatBuilder.Dismantle.overlay(sq, it.name)
    return ov ~= nil and ov.host == it.host
end

-- 選的時候還在、輪到時不在格上的那一件：那格卸載過（很長的一排、分好幾批）看不出拆掉沒，回 NOT_LOADED 讓復原紀錄留著、再按
-- 一次重認（Queue.locate）；格子沒換過才是 GONE。拆掉的物件 getSquare() 照樣是原來那格（onSquare），卸載的會清掉
-- （IsoChunk.java:3392-3416、IsoObject.java:2219），重新載入的格子是另一份
local function lost(it)
    local sq = getCell():getGridSquare(it.x, it.y, it.z)
    return sq and it.obj:getSquare() == sq and "GONE" or "NOT_LOADED"
end

-- 原版拆解／拆卸第 i 件的走位與拿工具（之後排 MinidoracatBuilderDismantleAction，由伺服器查過後才做）。不能排回原因碼與 extra
local function prepScrap(b, i)
    local player, it = b.player, b.list[i]
    local sq = onSquare(it.obj)
    if not sq then return lost(it) end
    local props = ISMoveableSpriteProps and ISMoveableSpriteProps.fromObject(it.obj)
    if not props or (props.isMultiSprite and not props:getSpriteGridInfo(sq, true)) then return "GONE" end
    local r = props:canScrapObject(player)
    if not r.canScrap then
        if r.containerFull then return "NOT_EMPTY" end
        if r.haveTool == false or r.haveTool2 == false then
            return "NO_TOOL", { tools = MinidoracatBuilder.Dismantle.missingScrapTools(player, props, r) }
        end
        return "SCRAP"
    end
    if props.scrapThumpable and not it.obj:isObjectNoContainerOrEmpty() then return "NOT_EMPTY" end
    local why, extra = walkScrap(props, b, i, sq)
    if why then return why, extra end
    if instanceof(it.obj, "IsoLightSwitch") and it.obj:hasLightBulb() then
        ISTimedActionQueue.add(ISLightActions:new("RemoveLightBulb", player, it.obj))
    end
    return nil
end

-- 大鎚路線第 i 件的走位與裝備（照 ISDestroyCursor:walkTo 三個分支，ISDestroyCursor.lua:23-43；地板同 walkScrap）；不能排
-- 回原因碼與 extra。作弊照原版 ISDestroyStuffAction:complete 認的 isBuildCheat（不走、不拿大鎚）。
-- 角落牆第二面（Area.scan 展開，圖名是西面那張）和第一面記同一件，第一面砸掉後它已不在格上：照座標走，砸哪一件伺服器綁
local function prepSmash(b, i)
    local player, it = b.player, b.list[i]
    local spr = it.obj:getSprite()
    local sq = onSquare(it.obj) or (spr and spr:getName() ~= it.name and getCell():getGridSquare(it.x, it.y, it.z))
    if not sq then return lost(it) end
    if not player:isBuildCheat() then
        local sledge = MinidoracatBuilder.Dismantle.findSledge(player)
        if not sledge then return "NO_TOOL", { tools = { "SLEDGEHAMMER" } } end
        local o, walked = it.obj, nil
        local p = o:getProperties()
        local ot = o.getType and o:getType() or nil
        if b.floor[i] or b.stuck then
            walked = true
        elseif instanceof(o, "IsoWindow") or instanceof(o, "IsoDoor") or instanceof(o, "IsoBarricade")
            or ot == IsoObjectType.doorFrW or ot == IsoObjectType.doorFrN
            or (p and (p:has(IsoFlagType.cutW) or p:has(IsoFlagType.cutN))) then
            walked = luautils.walkAdjWindowOrDoor(player, sq, o, true)
        elseif luautils.getCorrectSquareForWall(player, sq) then
            walked = luautils.walkAdj(player, sq, true)
        else
            local adj = AdjacentFreeTileFinder.Find(sq, player)
            if adj then ISTimedActionQueue.add(ISWalkToTimedAction:new(player, adj)) end
            walked = adj ~= nil
        end
        if not walked then return "NO_ROOM" end
        equipFor(player, sledge, true)
    end
    return nil
end

-- 拆好或跳過一件：累計件數、退料、跳過的原因
local function settle(b, code, args)
    b.left = b.left - 1
    if code then
        b.skipped[code] = (b.skipped[code] or 0) + 1
        if b.repair then
            b.reasons = b.reasons or {}
            b.reasons[code] = args
        else
            b.lastSkip = args
        end
        return
    end
    b.done = b.done + 1
    if args and args.paid then
        b.paid = b.paid or {}
        for ft, n in pairs(args.paid) do b.paid[ft] = (b.paid[ft] or 0) + n end
    end
    for ft, c in pairs(args and args.refund or {}) do b.refund[ft] = (b.refund[ft] or 0) + c end
end

-- 送給伺服器的第 i 件有了結果（伺服器回覆，或排隊時就知道旁邊沒空位）；每件只算一次
local function resolve(b, i, code, args)
    if not b.list[i] or b.res[i] then return end
    b.res[i] = true
    b.got = b.got + 1
    b.result[b.list[i]] = code or true
    settle(b, code, args)
end

-- 第 i 件動手做完（拆除動作的 perform）：拆掉牆、門、家具可能開出路來，記著走不到的（markDead）作廢，後面的重新走走看。
-- 屋頂在頭上、地板拆了只會更難走，修理沒拆東西，都不算。不等伺服器的 dismantled 才作廢：它和「動作做完」走不同通道
-- （PacketTypes.java:518、NetTimedActionPacket.java:18-23），晚到時下一件已經照舊的記錄跳過了
function Client.performed(n, i)
    local b = Client.pendingUnbuild
    if b and b.n == n and not (b.repair or b.floor[i] or b.list[i].kind == "roof") then b.dead = nil end
end

-- 沒給 onDone 時的通知：單件拆不了照舊說原因；其他照 Messages.unbuildSummary（拆了幾件、退了什麼、留著幾件與原因、停下）
local function tell(b, s)
    -- 一件都還沒拆就被拒：原因收到 dismantleRefused 時已經說了；拆到一半才被拒（例：中途 INTERNAL）照停下跳總結
    if s.refused and (s.done or 0) == 0 then return end
    local a = b.lastSkip
    if s.total == 1 and a and not s.stopped then
        if a.code ~= "PERM_DENIED" then -- Safehouse 拒絕時自己推了通知（同 Cursor 的 tell）
            Messages.toast(b.player, Messages.unbuildRefusal(a.code, a), getText("IGUI_MBLD_NotRemoved"))
        end
        return
    end
    local name
    if s.total == 1 then
        require "MinidoracatBuilder/Names"
        name = MinidoracatBuilder.Names.of(b.items[1].name, b.items[1].kind)
    end
    local text, title = Messages.unbuildSummary(s, name)
    Messages.toast(b.player, text, title)
end

-- 輪完（或被拒、停下）：還沒輪到的算停下。onDone(summary) 或自己通知。
local function finish(b, ...)
    local refused = ...
    if Client.pendingUnbuild ~= b then return end
    Client.pendingUnbuild = nil
    local s = { done = b.done, total = b.total, skipped = b.skipped, refund = b.refund, stopped = b.left > 0,
        refused = refused, res = b.result, reasons = b.reasons, paid = b.paid }
    if b.onDone then b.onDone(s) else tell(b, s) end
end

-- 拆第 i 件地板要站哪（輪到它才算，Client.stand）。伺服器把自己也算進「有人站著」（Dismantle.check 的地板分支；二樓以上
-- 拆了會掉下去，原版路線連查都不查），排隊當下的位置到時已經不準：排隊時替後面幾件排的走路，目的地可能是前面剛拆掉的二樓地板
-- （走路當場停、整串佇列清空），1.6 格內 luautils.walkAdj 又不排走路。站位不挑 unbuildSkip 的格子：退料掉在腳下
-- （Server 的 drop），站在同一批還沒拆的二樓地板上，輪到它時就是 FLOOR_IN_USE。都找不到時，沒站在這些格子上、原地就在
-- 伺服器的距離內照原地拆；再不行才讓出還沒拆的地板（一格寬的空中走道只能這樣站）。兩件都由本工具拆才要這樣避：原版的零件
-- 掉在那件自己的格子上，拆的時候也不看格上有沒有東西，照最近的站（避開的話，一格寬的走道會走到另一頭，中間拆掉就回不來）。
-- 回 true（不必走或排了走路）或 false
local function unbuildSkip(b, i, it, wide)
    local cell = getCell()
    local skip = { cell:getGridSquare(it.x, it.y, it.z) }
    for _, o in ipairs(it.own or {}) do skip[#skip + 1] = o end
    wide = wide and not wireRoute(it.route)
    for j, o in ipairs(b.list) do
        -- 二樓以上的地板：拆好的客戶端可能還沒同步到拿掉；排在前面、還沒回結果的（多人延遲超過站位動作的 WAIT_MS）伺服器
        -- 可能已經拆了：兩輪都不站。「排在前面」照動作佇列：留到最後排的（b.late，斜面格上的地板）清單上在前面也不算。
        -- 一樓以下拆好會補泥土，照常可站
        if j ~= i and b.floor[j] and ((wide and not wireRoute(o.route) and not b.res[j])
            or (o.z > 0 and (b.result[o] == true or (j < i and not b.late[j] and not b.res[j])))) then
            skip[#skip + 1] = cell:getGridSquare(o.x, o.y, o.z)
        end
    end
    return skipOccupied(b.player, it.x, it.y, it.z, skip)
end

-- 大鎚兩軸各要在 1.6 格內（ISDestroyStuffAction:hasSledgehammerInRange），建造作弊不看
local function sledgeFar(p, it)
    return wireRoute(it.route) == "h" and not p:isBuildCheat()
        and (math.abs(it.x + 0.5 - p:getX()) > 1.6 or math.abs(it.y + 0.5 - p:getY()) > 1.6)
end

-- 困在實心件裡（b.stuck）走不出去：站著不動做不做得到第 i 件。自己腳下的地板不拆（樓上會掉下去）
local function fromHere(b, i)
    local p, it = b.player, b.list[i]
    local here, cells = p:getCurrentSquare(), { { x = it.x, y = it.y, z = it.z } }
    for _, s in ipairs(it.own or {}) do cells[#cells + 1] = { x = s:getX(), y = s:getY(), z = s:getZ() } end
    for _, c in ipairs(b.floor[i] and cells or {}) do
        if c.x == here:getX() and c.y == here:getY() and c.z == here:getZ() then return false end
    end
    -- 本工具拆的照伺服器同一份（Dismantle.check）：樓上外牆的裝飾只免掉要貼的那面牆；原版路線照舊
    local edge, spr = it.side ~= nil, not wireRoute(it.route) and Entry.sprite(it.name)
    if spr then edge = Place.nearSide(it.kind, spr, it.x, it.y, it.z) end
    return not sledgeFar(p, it) and Check.near(p, cells, edge, true) == nil
end

local function placeIn(queue, act)
    for k, a in ipairs(queue) do if a == act then return k end end
    return 0
end

-- s 和旁邊的 n（往 d 那一邊）中間是實牆。門、窗、窗框、矮欄杆都不算：原版走路會自己開、自己爬（PathFindBehavior2.java:1078-1171），
-- 開不開得了要人走到門前才知道（從屋裡開得了上鎖的外門，IsoDoor.java:1281-1303）。canPath 是引擎自己的標記（VGAStar.java:215-222）。
-- climb＝這個角色走路時會自己翻牆（PathFindRequest.java:78）：兩邊都沒有屋頂的牆擋不住他（SquareUpdateTask.java:408-445）
local function climber(p) return SandboxVars.EasyClimbing == true or p:getClimbingFailChanceFloat() >= 1 end
local function walled(s, n, d, climb)
    local o, F = (d[1] > 0 or d[2] > 0) and n or s, IsoFlagType
    if climb and s:has(F.exterior) and n:has(F.exterior) then return false end
    if d[1] ~= 0 then
        if not o:has(F.collideW) or o:has(F.canPathW) or o:has(F.DoorWallW) or o:has(F.windowW) then return false end
    elseif not o:has(F.collideN) or o:has(F.canPathN) or o:has(F.DoorWallN) or o:has(F.windowN) then
        return false
    end
    return s:getDoorTo(n) == nil
end

-- 從 from 一格一格往外走（同一層）：碰得到 to 回 nil；碰不到回 seen, 走完了沒。旁邊有樓梯或坡道（引擎會從別層繞，
-- PolygonalMap2.java:1155-1250）、滿 FLOOD 格，都不算走完
local FLOOD = 1000
local function climbs(sq) return sq ~= nil and (sq:HasStairs() or sq:hasSlopedSurface()) end
local function flood(from, to, climb)
    local cell, z, seen, open, k = getCell(), from:getZ(), { [from] = true }, { from }, 1
    local all = not (climbs(from) or climbs(cell:getGridSquare(from:getX(), from:getY(), z - 1)))
    while open[k] do
        if k > FLOOD then return seen, false end
        local s = open[k]
        for _, d in ipairs(DIRS4) do
            local x, y = s:getX() + d[1], s:getY() + d[2]
            local n = cell:getGridSquare(x, y, z)
            all = all and not (climbs(n) or climbs(cell:getGridSquare(x, y, z - 1)))
            if n and not seen[n] and (n == to or n:canStand()) and not walled(s, n, d, climb) then
                if n == to then return nil end
                seen[n] = true
                open[#open + 1] = n
            end
        end
        k = k + 1
    end
    return seen, all
end

-- t 和 p 站的那格確定隔開（從 t 或從那格往外走，其中一邊走完了都碰不到另一邊）：回和 t 走得通的格子；走得到或不能確定回 nil
local function apart(t, p)
    local here, climb = p:getCurrentSquare(), climber(p)
    if not here or t == here or t:getZ() ~= here:getZ() or not t:canStand() then return nil end
    local seen, all = flood(t, here, climb)
    if seen and not all then
        local _, shut = flood(here, t, climb)
        all = shut
    end
    return all and seen or nil
end

-- 走不到 t，後面要站那裡的不再白走（一趟約 5 秒，issue #45）：記進 b.dead。確定和玩家隔開時，和 t 走得通的格子一起記；
-- 不能確定時只記 t，寧可多白走、不漏拆。only＝這趟只有 t 一個目的地；好幾格選一格時引擎只試了其中一格，不能確定隔開就都不記
local function markDead(b, t, only)
    b.dead = b.dead or {}
    if only then b.dead[t] = true end
    for s in pairs(apart(t, b.player) or {}) do b.dead[s] = true end
end

-- 走路動作要去的格子：ISWalkToTimedAction 一格；ISPathFindAction（原版拆解多格家具，luautils.walkAdjSquares）好幾格選一格，
-- goal[2]＝x, y, z, …
local function goals(w)
    if not w.goal then return { w.location } end
    local out, g, cell = {}, w.goal[2], getCell()
    for k = 1, #g, 3 do out[#out + 1] = cell:getGridSquare(math.floor(g[k]), math.floor(g[k + 1]), g[k + 2]) end
    return out
end

-- 建造也不再白走（issue #46）：這個角色最近真的走失敗過（astray），之後每趟出發前才照現在的地形算一次是不是確定隔開，隔開就不走。
-- 不像拆除記著走不到的格子：蓋到一半地形會變（樓上的地板接過去就走得到），記著會漏蓋。平常不算，一趟要掃幾百格。
-- 分成好幾筆送的、照圖蓋的下一批、配方拖的一排（Recipes）都用同一份
function Client.sealed(player, w)
    if not astray(player) then return false end
    local to, shut = goals(w), {} -- shut＝已經知道隔開的：好幾個目的地通常在同一間，掃一次就夠
    for _, s in ipairs(to) do
        local seen = shut[s] and {} or apart(s, player)
        if not seen then return false end
        if #to > 1 then for q in pairs(seen) do shut[q] = true end end
    end
    if #to == 0 then return false end -- 目的地都還沒載入：不能確定
    Client.stray(player)
    return true
end

-- 建造的第 i 格跳過：拿掉它的建造動作，照伺服器的 skipped 交給 Queue，多帶原因碼與當時站的格子（照圖蓋的 Runner 要用）。
-- 材料是每格蓋好時才由伺服器扣，跳過的沒有扣。walked＝真的走過去才知道過不去（不是出發前就看得出隔開）
skipCell = function(b, i, code, ...)
    local walked = ...
    local q, p, c = ISTimedActionQueue.getTimedActionQueue(b.player).queue, b.player, b.cells[i]
    for k = #q, 1, -1 do
        if q[k].Type == "MinidoracatBuilderPlaceAction" and q[k].n == b.n and q[k].i == i then table.remove(q, k):forceCancel() end
    end
    b.gone[i] = true
    if code == "NO_ROOM" and b.kind == "water" and b.past then b.past.shut[#b.past.shut + 1] = c end
    print(LOG .. "build skipped at " .. c[1] .. "," .. c[2] .. "," .. c[3] .. ": " .. code)
    Client.onServerCommand("skipped", { n = b.n, i = i, code = code, walked = walked,
        x = math.floor(p:getX()), y = math.floor(p:getY()), z = math.floor(p:getZ()) })
end

-- 建造的走路 w 走不到：原地構得到就照蓋；前面的還沒蓋好就挑的站位（w.early）可能被剛蓋的擋住、或蓋好才走得到，
-- 現在再找一次（真的走過的那格不再走，w.act.tried）；一格只補找一次（前一格的回覆可能不會來），不行就跳過這一格。
-- 挖地、回填要走去的站位可能在牆的不同側（要挖的那格是實心土，旁邊兩間各有一個）：記下這個（b.tried）換下一個，都試過才跳過
local function skipBuild(b, w)
    local act = w.act
    if not (act and b.cells[act.i]) or b.gone[act.i] or inPlace(b, act.i) then return end
    if b.kind == "dig" then
        b.tried = b.tried or {}
        b.tried[act.i] = b.tried[act.i] or {}
        b.tried[act.i][w.location] = true
    elseif act.again or not w.early then
        return skipCell(b, act.i, "UNREACHABLE", act.walked)
    else
        act.again = true
        if act.walked then act.tried = w.location end
    end
    ISTimedActionQueue.addAfter(w, MinidoracatBuilderStandAction:new(b.player, b.n, act.i))
end

-- 走路 w 走不到（或目的地都在 b.dead 裡）：後面那一件（w.act）原地構得到就照做（走到最近的地方才失敗，常常已經夠近），不然跳過，
-- 連同替它排的動作（拿工具等）一起拿掉。走路本身算做完，後面的照走
local function skipWalk(b, w)
    w:forceComplete()
    if b.cells then return skipBuild(b, w) end
    local act = w.act
    if not act or b.res[act.i] or fromHere(b, act.i) then return end
    local q = ISTimedActionQueue.getTimedActionQueue(b.player).queue
    for k = placeIn(q, act), placeIn(q, w) + 1, -1 do table.remove(q, k):forceCancel() end
    local it = b.list[act.i]
    print(LOG .. "dismantle not reachable at " .. it.x .. "," .. it.y .. "," .. it.z .. "; skipped")
    resolve(b, act.i, "UNREACHABLE", { code = "UNREACHABLE" })
    if b.got >= #b.list then finish(b) end
end

-- 原版走路走不到就 forceStop、整串佇列清空（WalkToTimedAction.lua:20-23、ISPathFindAction.lua:23-34、ISBaseTimedAction.lua:63-66）：
-- 一件蓋在走不到的地方，後面全部跟著停（issue #45，地圖房屋一區拆除 0／30）。只換這一批排的走路實例，不碰原版類別：
-- ISWalkToTimedAction 換 start 與 forceStop，玩家按移動、按取消時 result 還不是 Failed，照原版整串停；ISPathFindAction 換
-- start，失敗走它自己的 onFail（按移動、按取消不會叫）。建造的走路（issue #46）用同一套
local function requestOf(n)
    local u, b = Client.pendingUnbuild, Client.pending
    if u and u.n == n then return u end
    return b and b.n == n and b or nil
end

local function walkStart(w)
    local b = requestOf(w.n)
    local go = true
    if b and b.cells then
        go = not (w.act and w.act.tried and w.act.tried == w.location or Client.sealed(b.player, w))
    elseif b and b.dead then
        go = false
        for _, s in ipairs(goals(w)) do go = go or not b.dead[s] end
    end
    if not go then return skipWalk(b, w) end
    local class = w.goal and ISPathFindAction or ISWalkToTimedAction
    class.start(w)
end

local function walkFail(w)
    local b = requestOf(w.n)
    if not b then return end
    if b.cells then
        Client.stray(b.player)
        if w.act then w.act.walked = true end
        return skipWalk(b, w)
    end
    local to = goals(w)
    for _, s in ipairs(to) do
        if not (b.dead and b.dead[s]) then markDead(b, s, #to == 1) end
    end
    skipWalk(b, w)
end

local function walkStop(w)
    if w.result ~= BehaviorResult.Failed or not requestOf(w.n) then return ISBaseTimedAction.forceStop(w) end
    walkFail(w)
end

-- 佇列第 from 到 to 個裡的走路：配上走完要做的那一件。站位動作插進來的從 2 開始（queueFill 一次排好幾件；沒配到的是那一件
-- 已經跳過，例：缺工具）。early＝挑站位時前面的還沒蓋好（排隊當下就挑的都是）；第 1 格的站位動作排進空佇列當場就跑，它排的
-- 走路已經配過，不改
guardWalks = function(b, from, to, early)
    local q = ISTimedActionQueue.getTimedActionQueue(b.player).queue
    local walks = {}
    for k = from, math.min(to, #q) do
        local a = q[k]
        if a.Type == "ISWalkToTimedAction" or a.Type == "ISPathFindAction" then
            if a.n ~= b.n then a.early = early end
            a.n, a.start = b.n, walkStart
            if a.goal then
                a:setOnFail(walkFail, a)
                a:setRunActionsAfterFailing(true)
            else
                a.forceStop = walkStop
            end
            walks[#walks + 1] = a
        elseif a.n == b.n and a.i then
            for _, w in ipairs(walks) do w.act = a end
            walks = {}
        end
    end
end

local function floorStand(b, i)
    local p, it = b.player, b.list[i]
    local function stay(skip) -- 沒站在這些格子上、原地就構得到
        local here = p:getCurrentSquare()
        for _, s in ipairs(skip) do if s == here then return false end end
        return Check.near(p, { { x = it.x, y = it.y, z = it.z } }, false, true) == nil
    end
    -- 大鎚的站位以那一格為中心找，照原版 ISDestroyCursor:walkTo：walkNear 在那格有西牆時會改找牆後那格的旁邊，可能離兩格
    if wireRoute(it.route) == "h" then
        local skip = unbuildSkip(b, i, it, false)
        if not sledgeFar(p, it) and stay(skip) then return true end
        if b.stuck then return false end
        local sq = getCell():getGridSquare(it.x, it.y, it.z > math.floor(p:getZ()) and it.z - 1 or it.z)
        local adj = sq and AdjacentFreeTileFinder.Find(sq, p, skip)
        if adj then ISTimedActionQueue.add(ISWalkToTimedAction:new(p, adj)) end
        return adj ~= nil
    end
    for pass = 1, 2 do
        local skip = unbuildSkip(b, i, it, pass == 1)
        -- walkNear 回 nil＝格子沒載入：照送，伺服器回 NOT_LOADED
        if not b.stuck and walkNear(p, it.side, it.x, it.y, it.z, skip) ~= false then return true end
        if stay(skip) then return true end
    end
    return false
end

-- 斜面格上的地板（舊版照地板一片一片蓋的坡道片）要站哪：原版找站位不分斜面（AdjacentFreeTileFinder），挑到隔壁的坡道格時
-- 角色得繞到坡底爬上去，路斷了走路當場停、整串佇列清空（玩家 2026-11-21 回報舊片拆不了；E2E ramp-legacy-mp）。
-- 先找緊鄰、不是斜面的空格：排除清單放 own 與緊鄰的斜面格。回站位的格子；nil＝緊鄰的都是斜面
local function flatStand(player, sq, own)
    local skip, cell = {}, getCell()
    for i, o in ipairs(own) do skip[i] = o end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    for dy = -1, 1 do
        for dx = -1, 1 do
            local n = cell:getGridSquare(x + dx, y + dy, z)
            if n and n:hasSlopedSurface() then skip[#skip + 1] = n end
        end
    end
    return AdjacentFreeTileFinder.Find(sq, player, skip)
end

-- 一次填平好幾格水面、拆斜面格上的地板（slope[it]）：近的先排。排隊當下裡面那幾格四周都是水（或斜面）、沒有地方站；
-- 前面排過的格子輪到時已經填成（拆成）平地，找不到站位的就走到緊鄰（上下左右）、前面排過的那一格。都沒有：水面跳過
-- （NO_ROOM），斜面格照原版站隔壁的坡道格（可能要繞到坡底）。逐筆插入，不用 table.sort（家族規則）
local function queueFill(b, ponds, slope)
    local px, py = b.player:getX(), b.player:getY()
    local order, key = {}, {}
    for _, it in ipairs(ponds) do
        local dx, dy = it.x + 0.5 - px, it.y + 0.5 - py
        local k, i = dx * dx + dy * dy, #order
        while i > 0 and key[i] > k do
            order[i + 1], key[i + 1] = order[i], key[i]
            i = i - 1
        end
        order[i + 1], key[i + 1] = it, k
    end
    local cell, filled = getCell(), {}
    for _, it in ipairs(order) do
        local sq = not b.stuck and slope[it] and cell:getGridSquare(it.x, it.y, it.z)
        local stand
        if b.stuck then
            stand = fromHere(b, b.index[it])
        elseif sq then
            local flat = flatStand(b.player, sq, it.own or {})
            if flat then ISTimedActionQueue.add(ISWalkToTimedAction:new(b.player, flat)) end
            stand = flat ~= nil
        else
            stand = walkNear(b.player, it.side, it.x, it.y, it.z, it.own or {})
        end
        if stand == false and not b.stuck then
            for _, f in ipairs(filled) do
                local sq = math.abs(f.x - it.x) + math.abs(f.y - it.y) == 1 and cell:getGridSquare(f.x, f.y, f.z)
                if sq then
                    ISTimedActionQueue.add(ISWalkToTimedAction:new(b.player, sq))
                    stand = true
                    break
                end
            end
        end
        if stand == false and sq then
            stand = walkNear(b.player, it.side, it.x, it.y, it.z, it.own or {})
        end
        if stand == false then
            resolve(b, b.index[it], "NO_ROOM", { code = "NO_ROOM" })
            print(LOG .. "dismantle not queued at " .. it.x .. "," .. it.y .. "," .. it.z .. ": NO_ROOM")
        else
            ISTimedActionQueue.add(MinidoracatBuilderDismantleAction:new(b.player, b.n, b.index[it]))
            filled[#filled + 1] = it
        end
    end
end

-- 入口樓梯（z=-1 的 Entry.digStair）：人在地面時站在洞口旁的地面拆（上下差一層，Check.near 構得到）：照一般找站位只看同一層
-- （AdjacentFreeTileFinder），會走下樓梯、站進地下室，拆最後一座時伺服器把自己算成塊裡有人回 LAST_STAIR。洞口沒地板、
-- 原版找站位本來就不挑。人在地下（含樓梯上 z 是小數的）照蓋樓梯站底片前面（同 walkTo），不站三片上：伺服器看樓梯上
-- 有人回 OCCUPIED（Dismantle.check）。回 true＝已排走路或已在旁邊；nil＝不是這種、或找不到站位（照一般走）
local function entryNear(p, it)
    if not (it.kind == "stairs" and it.z == -1 and Entry.digStair(it.name)) then return nil end
    if p:getZ() >= 0 then return walkNear(p, nil, it.x, it.y, 0) or nil end
    if not onSquare(it.obj) then return nil end
    local own, bottom = {}, nil
    for _, o in ipairs(MinidoracatBuilder.Dismantle.plan(it.obj, "stairs").remove) do
        local t, s = o:getSprite():getType(), o:getSquare()
        own[#own + 1] = s
        if t == IsoObjectType.stairsBN or t == IsoObjectType.stairsBW then bottom = s end
    end
    if not bottom then return nil end
    return walkNear(p, nil, bottom:getX(), bottom:getY(), -1, own) or nil
end

-- 輪到第 i 件（站位動作，Client.stand）：找站位、拿工具，再排拆除動作。都不在排隊當下算：前面幾件會把人帶走、拆掉走路的
-- 目的地、換掉手上的工具，自己站的那格也可能是走不回去的實心件，走路一停整串佇列就清空。不能拆的這一件跳過、後面照走。
-- 原版路線的地板分兩次：先拿工具，再排一次站位動作找站位（b.armed）。換手時走得動（ISEquipWeaponAction 的 stopOnWalk＝false），
-- 伺服器的原版路線又不查有沒有人站在上面，先找好站位再換手，人可能走到要拆的二樓地板上掉下去。回 true（站位動作照常結束）
unbuildStand = function(b, i)
    local p, it = b.player, b.list[i]
    if not it then return false end
    -- 人還困在實心件裡（腳下那件沒拆成、或不在這一批）：走路一定失敗、整串清空，只做原地構得到的
    b.stuck = blocked(p:getCurrentSquare())
    if b.late[i] then -- 水面、斜面格上的地板：前面都輪完了，一起排
        queueFill(b, b.fill[1], b.fill[2])
        if b.got >= #b.list then finish(b) end
        return true
    end
    local rt, code, extra = wireRoute(it.route), nil, nil
    if b.stuck and not b.hold[i] and not fromHere(b, i) then
        code = "NO_ROOM"
    elseif rt == "s" and not b.armed[i] then
        code, extra = prepScrap(b, i)
    elseif rt == "h" and not b.armed[i] then
        code, extra = prepSmash(b, i)
    elseif b.floor[i] then
        code = not floorStand(b, i) and "NO_ROOM" or nil
    elseif not b.stuck and (entryNear(p, it) or walkNear(p, it.side, it.x, it.y, it.z, it.own or {})) == false then
        code = "NO_ROOM"
    end
    if code then
        print(LOG .. "dismantle not queued at " .. it.x .. "," .. it.y .. "," .. it.z .. ": " .. code)
        extra = extra or {}
        extra.code = code
        resolve(b, i, code, extra)
        if b.got >= #b.list then finish(b) end
    elseif rt and b.floor[i] and not b.armed[i] and not (rt == "h" and p:isBuildCheat()) then -- 作弊用大鎚不走過去（prepSmash）
        b.armed[i] = true
        ISTimedActionQueue.add(MinidoracatBuilderStandAction:new(p, b.n, i))
    else
        ISTimedActionQueue.add(MinidoracatBuilderDismantleAction:new(p, b.n, i))
    end
    return true
end

-- 伺服器收下才照 items 的順序排動作（同 Client.build）：每一件只排站位動作，輪到時才走過去、拿工具（unbuildStand），拆除動作
-- 由它排。建造作弊時本工具拆的不走過去（同 queue；原版 ISDestroyCursor.lua:24），直接排拆除動作；原版拆解的照原版走（它看搬運
-- 作弊，不看建造作弊）。水面超過一格、斜面格上的地板（舊版照地板蓋的坡道片，一片也算）留到最後（b.late），共用一個站位動作，
-- 前面都輪完才一起排（queueFill）。b.after[i]＝動作佇列裡排在第 i 件前面的那一件（standReady）；b.floor[i]＝第 i 件是地板，
-- 二樓以上拆了那格就站不了（原版路線的 kind 照目錄分類，沒列進目錄的是 nil，另看物件的屬性）。b.hold[i]＝人站在第 i 件擋住的
-- 那一格上（那格）：從那裡走不出去（blocked），這幾件先排、原地拆。修理不會讓格子空出來，不記
local function queueUnbuild(b)
    b.queued = true
    local walk = not Materials.cheat(b.player)
    local late, slope, cell = {}, {}, getCell()
    if walk then
        for _, it in ipairs(b.items) do
            local sq = not wireRoute(it.route) and it.kind == "floor" and cell:getGridSquare(it.x, it.y, it.z)
            if sq and sq:hasSlopedSurface() then slope[it] = true end
            if slope[it] or (it.kind == "water" and not wireRoute(it.route)) then late[#late + 1] = it end
        end
    end
    local batch = #late > 1 or (#late == 1 and slope[late[1]] == true)
    local here = b.player:getCurrentSquare()
    if b.repair or not blocked(here) then here = nil end
    -- 整批記完才開始排：佇列空著時排進去的第一個動作當場就開始（ISTimedActionQueue:addToQueue），unbuildSkip 要看後面的
    for idx, it in ipairs(b.list) do
        local rt = wireRoute(it.route)
        b.floor[idx] = it.kind == "floor"
            or (rt ~= nil and onSquare(it.obj) ~= nil and it.obj:getProperties():has(IsoFlagType.solidfloor))
        b.late[idx] = batch and (slope[it] or (it.kind == "water" and not rt)) or nil
        if here and not b.floor[idx] then
            local on = cell:getGridSquare(it.x, it.y, it.z) == here
            for _, s in ipairs(it.own or {}) do on = on or s == here end
            if rt and not on and onSquare(it.obj) then -- 原版路線的多格家具 own 是空的，照整組看
                for _, o in ipairs((MinidoracatBuilder.Dismantle.vanillaGroup(it.obj, rt))) do on = on or o:getSquare() == here end
            end
            b.hold[idx] = on and here or nil
        end
    end
    local prev
    for pass = 1, here and 2 or 1 do
        for idx, it in ipairs(b.list) do
            if not b.late[idx] and (not here or (pass == 1) == (b.hold[idx] ~= nil)) then
                b.after[idx] = prev
                prev = idx
                local act = (walk or wireRoute(it.route)) and MinidoracatBuilderStandAction or MinidoracatBuilderDismantleAction
                ISTimedActionQueue.add(act:new(b.player, b.n, idx))
            end
        end
    end
    if batch then
        local first = b.index[late[1]]
        b.fill, b.after[first] = { late, slope }, prev
        ISTimedActionQueue.add(MinidoracatBuilderStandAction:new(b.player, b.n, first))
    end
    if b.got >= #b.list then finish(b) end
end

-- 這一批拆完，有沒有哪一座入口樓梯那一帶（Dismantle.entryLeft 走得到的範圍）沒有別座走得出去的入口（同一批一起拆的
-- 不算）、裡面又沒人（有人時伺服器回 LAST_STAIR，預覽同一份，不必再問）。物件已經不在格子上的（別人剛拆掉，onSquare）
-- 略過，伺服器回 GONE
local function lastEntry(items)
    local D = MinidoracatBuilder.Dismantle
    local tops, empty = {}, {}
    for _, it in ipairs(items) do
        if not wireRoute(it.route) and it.kind == "stairs" and onSquare(it.obj) and Entry.digStair(it.name) then
            local others, under, keys, top = D.entryLeft(D.plan(it.obj, "stairs"))
            if others then
                tops[top] = true
                if not under then empty[#empty + 1] = keys end
            end
        end
    end
    for _, keys in ipairs(empty) do
        local left = false
        for _, k in ipairs(keys) do left = left or not tops[k] end
        if not left then return true end
    end
    return false
end

-- 「先問再做」的框都不擋畫面，開著時玩家可以去做別的事：按下去的那一刻要重查前提（知識庫 blueprint.md「答覆時重新確認現況」）。
-- 開框時記 Client.mark(player)，回呼裡 Client.stale(player, mark) 是 true 就不做。算有新工作的：送過新的建造或拆除請求
-- （lastNonce 變了；建造、拆除共用）、圖塊建造佇列變多、動作佇列裡有開框時沒有的動作（原版的動作也算）
function Client.mark(player)
    local acts, Q = {}, MinidoracatBuilder.Queue
    for _, a in ipairs(ISTimedActionQueue.getTimedActionQueue(player).queue) do acts[a] = true end
    return { nonce = lastNonce, busy = Q and Q.busy(player) or 0, acts = acts }
end

function Client.stale(player, mark)
    local Q = MinidoracatBuilder.Queue
    if lastNonce ~= mark.nonce or (Q and Q.busy(player) or 0) > mark.busy then return true end
    for _, a in ipairs(ISTimedActionQueue.getTimedActionQueue(player).queue) do
        if not mark.acts[a] then return true end
    end
    return false
end

-- 拆最後一座入口前的確認框（拆了就下不去；同「全部拔掉」的 danger 樣式、不擋操作、開在游標旁）。按確認才送；取消照整批
-- 被拒回 onDone（refused＝CANCELLED：一區拆除不跳總結、復原結束這一輪）。沒有框架回 nil，照送（有人在下面伺服器照擋）。
-- 按確認時重查：開框後有新工作（Client.stale）照取消，不送、不取代新的；已經不是選的時候那一件的（Client.still：別人拆了，
-- 可能換成同一張圖的另一件，伺服器照座標與圖名會拆到它）拿掉，都不在了照取消
local function confirmLast(player, items, onDone)
    local UI = MinidoracatUI and MinidoracatUI.v1
    if not (UI and UI.Dialog and UI.CAPABILITIES and UI.CAPABILITIES.dialog) then return nil end
    local pn = player:getPlayerNum()
    local mark = Client.mark(player)
    return UI.Dialog.show({ title = getText("IGUI_MBLD_LastStair_Title"), text = getText("IGUI_MBLD_LastStair_Text"),
        confirmText = getText("IGUI_MBLD_LastStair_Ok"), cancelText = getText("UI_Cancel"), danger = true, opaque = true,
        theme = UI.Theme.create({ variant = "dark" }), modal = false,
        anchor = not JoypadState.players[pn + 1] and "mouse" or nil,
        onResult = function(ok)
            local live = {}
            if ok and not Client.stale(player, mark) then
                for _, it in ipairs(items) do
                    if Client.still(it) then live[#live + 1] = it end
                end
            end
            if #live > 0 then
                Client.dismantleMany(player, live, onDone, true)
            elseif onDone then
                onDone({ done = 0, total = #items, skipped = {}, refund = {}, stopped = false, refused = "CANCELLED", res = {} })
            end
        end })
end

-- 拆除和修理共用排隊及逐件回覆。指令分開，舊伺服器不會把修理當成拆除。
local function sendMany(player, items, onDone, repair)
    lastNonce = lastNonce % 2000000000 + 1
    local n = lastNonce
    local list, index, t, r, hasR = {}, {}, {}, {}, false
    for i, it in ipairs(items) do
        list[i] = it
        index[it] = i
        local k = #t
        t[k + 1], t[k + 2], t[k + 3], t[k + 4] = it.x, it.y, it.z, it.name
        local rt = wireRoute(it.route)
        if rt then
            r[i] = rt
            hasR = true
        end
    end
    local b = { n = n, list = list, index = index, items = items, player = player, done = 0, skipped = {}, refund = {},
        total = #items, left = #items, got = 0, res = {}, result = {}, after = {}, late = {}, floor = {}, armed = {}, hold = {},
        onDone = onDone, repair = repair, at = getTimestampMs() }
    -- 拆除照「停下」處理：圖塊建造排著的全部取消（選單、一區拆除放開前已寫出會取消幾格，Cursor.cancels）
    local Q = MinidoracatBuilder.Queue
    if Q then Q.cancel(player) end
    Client.pendingUnbuild = b
    Client.pending = nil -- 同上：還沒收下的建造請求作廢
    ISTimedActionQueue.clear(player)
    if #list == 0 then
        finish(b)
        return n
    end
    local args = hasR and { n = n, t = t, r = r } or { n = n, t = t }
    Client.sent() -- 同建造：伺服器限流照請求數算
    if isClient() then
        sendClientCommand(player, MODULE, repair and "repair" or "dismantle", args)
    else
        MinidoracatBuilder.Server.dismantleIntent(player, args, repair)
    end
    return n
end

-- 拆一串（一區拆除，或右鍵拆一件）：items[i] = { x, y, z, name（sprite 名稱）, kind, side（Place.edgeSide：在格邊上
-- 動手的是哪一條邊，其他 nil）, own（同一件各片所在的格子，走路時不站上去）, route = "builder"（本工具拆）
-- | "scrap" | "s"（原版拆解／拆卸，obj＝物件） | "h"（原版大鎚）, obj }，照拆的順序。
-- 全部照順序送一筆拆除請求，伺服器收下後照 items 的順序排動作。
-- 全部輪完、被拒或停下時呼叫 onDone({ done, total, skipped = { [碼] = 件數 }, refund = { [fullType] = 件數 }, stopped,
-- refused＝整筆被拒的碼或 nil, res = { [items 的那一項] = true（拆好）或跳過的碼；沒輪到的沒有 } })；沒給 onDone 時自己跳通知。
-- 會清掉玩家目前排著的動作、取代還沒輪完的建造或拆除。回 nonce；有最後一座入口樓梯時先跳確認框（confirmLast）、回 nil。
-- confirmed＝確認框按了確認（不再問）
function Client.dismantleMany(player, items, ...)
    local onDone, confirmed = ...
    if not confirmed and lastEntry(items) and confirmLast(player, items, onDone) then return nil end
    return sendMany(player, items, onDone, false)
end

-- 只送已確認的修理目標；回報另帶實扣材料和每種跳過原因的明細。
function Client.repairMany(player, items, onDone)
    return sendMany(player, items, onDone, true)
end

-- 拆 obj（本 MOD 蓋的那件，Dismantle.kindOf 是 kind；own＝同一件各片所在的格子）
function Client.dismantle(player, obj, kind, ...)
    local own = ...
    local spr, sq = obj:getSprite(), obj:getSquare()
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    return Client.dismantleMany(player, { { x = x, y = y, z = z, name = spr:getName(), kind = kind,
        side = Place.edgeSide(kind, spr, x, y, z), own = own, route = "builder", obj = obj } })
end

-- dismantleAccepted：{ n }；dismantleRefused：{ n, i（0＝請求本身）, code, x, y, z }；
-- dismantleSkipped：{ n, i, code, x, y, z, tools }；dismantled：{ n, i, x, y, z, e, refund = { [fullType] = 件數 } }
local UNBUILD = { dismantleAccepted = true, dismantleRefused = true, dismantleSkipped = true, dismantled = true }
local function onUnbuild(cmd, args)
    local b = Client.pendingUnbuild
    remember(cmd, args)
    if cmd == "dismantleRefused" or cmd == "dismantleSkipped" then
        print(LOG .. cmd .. " n=" .. tostring(args.n) .. " i=" .. tostring(args.i) .. " code=" .. tostring(args.code))
    end
    if not (b and b.n == args.n) then return end -- 被取代的那筆：不再排、不再通知
    if cmd == "dismantleAccepted" then
        if not b.queued then queueUnbuild(b) end
        return
    end
    if cmd == "dismantleRefused" then
        ISTimedActionQueue.clear(b.player) -- MP 的 Reject 已清過（再清無害），單機要在這裡清
        if args.code ~= "PERM_DENIED" then -- Safehouse 拒絕時自己推了通知（同 Cursor 的 tell）
            if b.repair then
                local text = args.code == "INTERNAL" and getText("IGUI_MBLD_Repair_Failed") or Messages.refusal(args.code, args)
                Messages.toast(b.player, text, getText("IGUI_MBLD_Repair_Title"))
            else
                Messages.toast(b.player, Messages.unbuildRefusal(args.code, args), getText("IGUI_MBLD_NotRemoved"))
            end
        end
        return finish(b, args.code)
    end
    resolve(b, args.i, cmd == "dismantleSkipped" and args.code or nil, args)
    if b.queued and b.got >= #b.list then finish(b) end
end

-- 每 tick：收下後動作佇列空了一陣子還沒輪完＝停下了（玩家走開、按 ESC、原版拆解失敗清了佇列，分不出來，
-- ISBaseTimedAction.lua:63-64），照實說拆了幾件；原版拆解的那幾件也在這時候算。一直沒收下（限流不回覆）也算停下。
function Client.tickUnbuild()
    local b = Client.pendingUnbuild
    if not b then return end
    local now = getTimestampMs()
    if not b.queued then
        if now - b.at > ACCEPT_MS then finish(b) end
        return
    end
    if ISTimedActionQueue.isPlayerDoingAction(b.player) then
        b.idleAt = nil
        return
    end
    b.idleAt = b.idleAt or now
    if now - b.idleAt >= IDLE_MS then finish(b) end
end
Events.OnTick.Add(Client.tickUnbuild)

-- ---------------------------------------------------------------- 地下室同步（伺服器 BasementLedger）
-- dug＝{ t = { x1, y1, x2, y2, ... } }：剛挖好的格子。basements＝大區 (ax, ay) 周圍 3×3 範圍內全部連通塊的快照，
-- 分 n 段送：每段 { ax, ay, i, n, v, b = { 塊, ... }, l = { 塊的房間燈, ... } }，一塊是房間清單 { { x, y, w, h, x, y, w, h, ... }, ... }（每間一組矩形；
-- 一塊不拆開；一段最多 SEG_RECTS 個長方形；沒有地下室時送一段、b 是空表）。block＝{ v, r = 房間清單, l = 房間燈 }：伺服器那一批之後一塊
-- 的整份現況。房間燈＝每間一個 0（沒記過）、1（關）、2（開），和房間清單平行；沒帶（舊版伺服器）當全部沒記過。
-- v＝伺服器的修訂號（每推一次 block 加 1，快照帶當下的值）：指令不保序（PacketTypes.java:508），較舊的照它略過。
-- 座標都在地下一層。收到的數字逐個驗（整數、範圍；一塊最多 Basement.MAX 格），有一個不合整則丟掉
local COORD_MAX = 99999 -- Place.key 每軸只留 5 位數
local SEG_RECTS, SEG_MAX, V_MAX = 500, 1000, 2147483647
local function int(v, lo, hi)
    return type(v) == "number" and v == math.floor(v) and v >= lo and v <= hi
end
local function dugTiles(t)
    local BM = MinidoracatBuilder.Basement
    if type(t) ~= "table" or #t == 0 or #t % 2 ~= 0 or #t > 2 * BM.MAX then return nil end
    local out = {}
    for i = 1, #t, 2 do
        if not (int(t[i], 0, COORD_MAX) and int(t[i + 1], 0, COORD_MAX)) then return nil end
        out[#out + 1] = { t[i], t[i + 1] }
    end
    return out
end
Client.dugTiles = dugTiles -- Queue 收 placed 的 dug 照同一套驗
-- 一間的矩形 { x, y, w, h, ... }（左上角在 x0..x1、y0..y1 內）攤成格子加進 out；回這間幾格，或 nil（壞資料）
local function rectTiles(r, x0, y0, x1, y1, out)
    local BM = MinidoracatBuilder.Basement
    if type(r) ~= "table" or #r == 0 or #r % 4 ~= 0 then return nil end
    local n = 0
    for i = 1, #r, 4 do
        local x, y, w, h = r[i], r[i + 1], r[i + 2], r[i + 3]
        if not (int(x, x0, x1) and int(y, y0, y1) and int(w, 1, BM.MAX) and int(h, 1, BM.MAX)) then return nil end
        n = n + w * h
        if n > BM.MAX then return nil end
        for dy = 0, h - 1 do
            for dx = 0, w - 1 do out[#out + 1] = { x + dx, y + dy } end
        end
    end
    return n
end
-- 一塊的房間清單攤成 { { { x, y }, ... }, ... }（每間一組格子）；累計 rects 個長方形超過 SEG_RECTS、一塊超過 Basement.MAX 格
-- 或資料不合回 nil。回房間、累計的長方形數
local function blockRooms(blk, x0, y0, x1, y1, rects)
    if type(blk) ~= "table" or #blk == 0 then return nil end
    local rooms, n = {}, 0
    for i, r in ipairs(blk) do
        rects = rects + (type(r) == "table" and #r / 4 or 0)
        if rects > SEG_RECTS then return nil end
        local room = {}
        local got = rectTiles(r, x0, y0, x1, y1, room)
        n = got and n + got
        if not n or n > MinidoracatBuilder.Basement.MAX then return nil end
        rooms[i] = room
    end
    return rooms, rects
end
-- t 是只有 1..n 這些整數鍵的表（Kahlua 的 # 不算稀疏的尾項與字串鍵，網路表照樣帶得過來）
local function dense(t, n)
    if type(t) ~= "table" or #t ~= n then return false end
    for k in pairs(t) do
        if not int(k, 1, n) then return false end
    end
    return true
end
-- 一塊的房間燈 l（和 rooms 平行；nil＝沒帶）掛成 rooms.lit（{ [i]＝true／false }，沒記過的不放）；回 rooms，壞資料回 nil
local function withLit(l, rooms)
    local lit = {}
    if l ~= nil then
        if not dense(l, #rooms) then return nil end
        for i = 1, #rooms do
            if not int(l[i], 0, 2) then return nil end
            if l[i] > 0 then lit[i] = l[i] == 2 end
        end
    end
    rooms.lit = lit
    return rooms
end
-- 一段快照的塊加進 out（每塊一份房間清單）；回 out，或 nil（壞資料）
local function areaTiles(args, out)
    local BM = MinidoracatBuilder.Basement
    local A, ax, ay, list, ls = BM.AREA, args.ax, args.ay, args.b, args.l
    if not (int(ax, 0, COORD_MAX / A) and int(ay, 0, COORD_MAX / A) and type(list) == "table" and dense(list, #list))
        or (ls ~= nil and not dense(ls, #list)) then return nil end -- b 是連續陣列；l 和 b 一塊對一塊（b 空時 l 也要空）
    local x0, y0, x1, y1 = (ax - 1) * A, (ay - 1) * A, (ax + 2) * A - 1, (ay + 2) * A - 1
    local rects = 0
    for j, blk in ipairs(list) do
        local rooms
        rooms, rects = blockRooms(blk, x0, y0, x1, y1, rects)
        rooms = rooms and withLit(ls and (ls[j] or false), rooms) -- 帶了 l 就每塊都要有
        if not rooms then return nil end
        out[#out + 1] = rooms
    end
    return out
end

-- synced＝已經收齊快照的大區與修訂號（之後 dug、block 只收這個 3×3 範圍內的）；part＝收到一半的快照（ax, ay, n, v,
-- got＝收到幾段, seg＝{ [段號]＝塊 }）
-- missed＝範圍外丟掉的 block 最大修訂號：指令不保序，快照送出後才推的 block 可能比快照先到、被丟掉；快照收齊時比它舊就再要一份
local synced, part, missed = nil, nil, nil
function Client.basementSynced() return synced and synced.ax, synced and synced.ay end

-- 登錄身邊的地下室（Basement.registerNear，多人）與掛回走近了的地下室（Basement.registerNear 併掛回（多人）／
-- Basement.rehang（單機））排到這一次更新的 OnTick
-- 一起做：每次更新先處理完收到的封包（GameWindow.logic → GameClient.update，GameClient.java:386-393），再跑遊戲時間
-- （EveryOneMinute）與 OnTick（IngameState.java:1558,1653），所以同一批收到的幾則 block、快照與每分鐘檢查併成一次
-- applyChanges。ids（換過房號的塊，不管等不等 block）併起來；有排著的才掛 OnTick，做完就拿掉
local soon = nil
local function registerSoon()
    Events.OnTick.Remove(registerSoon)
    local ids = soon
    soon = nil
    local BM = MinidoracatBuilder.Basement
    -- 多人：registerNear 把要掛回、走近了的棟併進同一次登錄（同一幀只叫一次引擎）。單機不走 registerNear：它會把延後批次
    -- 裡還沒登錄的新格提前登錄，只掛回
    if isClient() then BM.registerNear(ids) else BM.rehang() end
end
local function registerLater(ids)
    if not soon then
        soon = {}
        Events.OnTick.Add(registerSoon)
    end
    for id in pairs(ids or {}) do soon[id] = true end
end

-- 快照收到前的 dug 不登錄：先登錄會以新格當主建物的角，快照到了其餘的格子變成一格一棟（快照本來就含它）
local function inSynced(t)
    if not synced then return false end
    local A = MinidoracatBuilder.Basement.AREA
    return t[1] >= (synced.ax - 1) * A and t[1] < (synced.ax + 2) * A and t[2] >= (synced.ay - 1) * A
        and t[2] < (synced.ay + 2) * A
end

-- 一段快照：(ax, ay, n, v) 一樣的是同一份，照段號收、不要求順序；任一段帶 f 就算回填之後推的（同一版的普通快照與它分段交錯時
-- 照 f 收）。和已套用的同一區、修訂號比較小的丟掉；收到一半時來了另一份：
-- 修訂號比較小的那一段丟掉，否則丟掉收到一半的、改收新的。重複的段丟掉；壞資料連收到一半的一起丟（EveryOneMinute 會再要）。
-- 收齊了才換掉那一區（Basement.reset 留著還在等 block 的格子）、照本機的塊套用分房、排登錄身邊的塊（registerLater），並記成
-- 已收到。回 true＝收齊了
local applyLit -- 定義在 litRoom 之後（和 Basement.relight 無關：那個是排重登錄）
local function onSegment(args)
    local i, n, v = args.i, args.n, args.v
    if not (int(n, 1, SEG_MAX) and int(i, 1, n) and int(v, 0, V_MAX)) then
        part = nil
        return print(LOG .. "basements: bad data, dropped")
    end
    if synced and synced.ax == args.ax and synced.ay == args.ay and v < synced.v then return false end
    if not (part and part.ax == args.ax and part.ay == args.ay and part.n == n and part.v == v) then
        if part and v < part.v then return false end
        part = { ax = args.ax, ay = args.ay, n = n, v = v, got = 0, seg = {}, f = args.f == true }
    end
    if args.f == true then part.f = true end
    if part.seg[i] then return false end
    local blocks = areaTiles(args, {})
    if not blocks then part = nil return print(LOG .. "basements: bad data, dropped") end
    part.seg[i], part.got = blocks, part.got + 1
    if part.got < n then return false end
    local BM, done = MinidoracatBuilder.Basement, part
    part = nil
    local tiles = {}
    for s = 1, done.n do
        for _, rooms in ipairs(done.seg[s]) do
            for _, room in ipairs(rooms) do
                for _, t in ipairs(room) do tiles[#tiles + 1] = t end
            end
        end
    end
    -- f：回填之後推的，還在等 block 的格子不在快照裡也拿掉。lost＝有格子被拿掉的塊記過的最大修訂號：比快照新＝較新的 block 先套用了，
    -- drop 重建後丟掉它的修訂號，較舊的分房與 L 會蓋回去，同樣再要一份（下一份是伺服器當下的版本，不會一直要）
    local _, lost = BM.reset(tiles, done.ax, done.ay, done.f)
    for s = 1, done.n do
        for _, rooms in ipairs(done.seg[s]) do
            local _, changed = BM.setRooms(rooms, done.v)
            applyLit(changed)
        end
    end
    registerLater(nil)
    local stale = math.max(missed or 0, lost or 0) > done.v
    synced = { ax = done.ax, ay = done.ay, v = done.v, stale = stale or nil }
    -- 還不夠新的快照不能取消再要一份：lost 也記進 missed，下一份同樣較舊的快照（block 之前送出、晚到的）照樣再要
    if stale then missed = math.max(missed or 0, lost or 0) else missed = nil end
    return true
end

-- block：已同步範圍內的格子（範圍外的略過）還沒有的先加進集合，照本機的塊套用伺服器分好的房間（Basement.setRooms 照 v 略過
-- 較舊的），換過房號的塊排登錄（身邊的，registerLater）、房間燈 L 變了的那幾間照 L 切（applyLit）；壞資料丟掉。回 true＝有範圍內的格子
local function onBlock(args)
    local BM = MinidoracatBuilder.Basement
    local rooms = int(args.v, 0, V_MAX) and blockRooms(args.r, 0, 0, COORD_MAX, COORD_MAX, 0)
    rooms = rooms and withLit(args.l, rooms)
    if not rooms then return print(LOG .. "block: bad data, dropped") end
    local tiles, cut = {}, false
    for i, room in ipairs(rooms) do
        local keep = {}
        for _, t in ipairs(room) do
            if inSynced(t) then keep[#keep + 1], tiles[#tiles + 1] = t, t else cut = true end
        end
        rooms[i] = keep
    end
    -- 有格子在範圍外（還沒收齊快照、剛換大區、跨邊界的房）：記下修訂號，快照收齊時比它舊就再要一份
    if cut and (not synced or args.v > synced.v) then missed = math.max(missed or 0, args.v) end
    if #tiles == 0 then return false end
    -- 比已收到的快照舊（回填之後推的快照先到）：裡面可能有已經填掉的格子，丟掉
    if synced and args.v <= synced.v then return false end
    BM.add(tiles)
    local ids, changed = BM.setRooms(rooms, args.v)
    registerLater(ids)
    applyLit(changed)
    return true
end

-- 單機：集合與登錄伺服器那一半已經做了（同一個 Lua），只重算畫面高度範圍
function Client.onBasement(cmd, args)
    local BM = MinidoracatBuilder.Basement
    if not isClient() then return BM.recalcZ() end
    if cmd == "dug" then
        local tiles = dugTiles(args.t)
        if not tiles or (args.v ~= nil and not int(args.v, 0, V_MAX)) then return print(LOG .. "dug: bad data, dropped") end
        -- 比已收齊的快照舊（v＝伺服器挖的當下的修訂號；回填會加 1）：晚到的舊 dug，那幾格可能已經填掉，丟掉。同版的照收
        -- （快照之後挖的，挖不加修訂號）；沒帶 v（舊伺服器）照收
        if args.v and synced and args.v < synced.v then return end
        local keep = {}
        for _, t in ipairs(tiles) do
            if inSynced(t) then keep[#keep + 1] = t end
        end
        if #keep == 0 then return end
        BM.await(BM.add(keep)) -- 登錄等伺服器那一批推來的 block（Basement.await）；高度範圍當下重算
    elseif cmd == "block" then
        if not onBlock(args) then return end
    elseif not onSegment(args) then
        return
    end
    BM.recalcZ()
end

-- 多人：進場當下要一次玩家所在大區的地下室（OnGameStart 比 sendPlayerConnect 早觸發，IngameState.java:766-770，但伺服器沒丟：
-- rooms-mp 實機進場後 0.6–1.8 秒就有地下室、伺服器沒有 receiveClientCommand: player is null）；之後每分鐘看所在大區
-- 不是已收到快照的那一區、或那份快照收齊前丟過較新的 block（synced.stale，Client.onBasement）就再要
-- （伺服器每人 5 秒限一次、限速時不回：被丟掉的、進場那次沒送出去的，下一分鐘再要）。
-- 多人與單機每分鐘都排登錄走近了的、等 block 等太久的（多人）與要掛回的（Basement.registerNear 併掛回（多人）／
-- Basement.rehang（單機））地下室（registerLater）
local function askBasements()
    local p = getSpecificPlayer(0) -- shortcut: 分割畫面只看第一位玩家，有人回報再改
    if not p then return end
    local A = MinidoracatBuilder.Basement.AREA
    local ax, ay = math.floor(p:getX() / A), math.floor(p:getY() / A)
    if synced and ax == synced.ax and ay == synced.ay and not synced.stale then return end
    sendClientCommand(p, MODULE, "basements", {})
end
function Client.askEveryMinute()
    if isClient() then askBasements() end
    if MinidoracatBuilder.Basement.any() then registerLater(nil) end -- 沒有地下室的存檔不每分鐘掛 OnTick
end
Events.OnGameStart.Add(Client.askEveryMinute)
Events.EveryOneMinute.Add(Client.askEveryMinute)

-- 進場救援：在回填過的格子（z<0、腳下沒有地板也沒有樓梯）讀檔進場時引擎不會把人放回地面（探針 P4：單機、多人都留在
-- z=-1）。客戶端自己移到正上方或 RESCUE_REACH 格內最近的 z=0 可站格（isFree：有地板、沒有實心的東西；車壓著的不站），z=0
-- 找不到再找同一層的；多人伺服器照客戶端的位置走（P4(b)）。進場與分割畫面加入玩家（OnCreatePlayer，AddCoopPlayer.java:162）
-- 當下先看一次；格子還沒載入才掛 OnTick 每 tick 再看，最多 RESCUE_TICKS 個 tick，看完就摘掉
local RESCUE_REACH, RESCUE_TICKS = 5, 300
local function rescueSpot(cell, x, y, z)
    for _, lz in ipairs({ 0, z }) do
        for r = 0, RESCUE_REACH do
            for dx = -r, r do
                for dy = -r, r do
                    local sq = math.max(math.abs(dx), math.abs(dy)) == r and cell:getGridSquare(x + dx, y + dy, lz)
                    if sq and sq:isFree(false) and not sq:isVehicleIntersecting() then return sq end
                end
            end
        end
    end
    return nil
end
-- 回 true＝這位玩家看完了（不在地下、站得住、救出來了或附近沒有地方站），false＝格子還沒載入
local function rescue(p)
    local z = math.floor(p:getZ())
    if z >= 0 or p:isDead() then return true end
    local cell, x, y = getCell(), math.floor(p:getX()), math.floor(p:getY())
    -- z=0 那格在＝這個 chunk 已載入；腳下那格是 nil 當沒有地板：引擎不存 z≠0 的空格子（IsoGridSquare.java:2819-2820
    -- shouldSave），重讀時也不補建（IsoChunk.java:2398-2415），整片填光時離線在裡面的人重進就是這樣
    if not cell:getGridSquare(x, y, 0) then return false end
    local sq = cell:getGridSquare(x, y, z)
    if sq and (sq:has(IsoFlagType.solidfloor) or sq:HasStairs()) then return true end
    local to = rescueSpot(cell, x, y, z)
    local at = x .. "," .. y .. "," .. z
    if not to then
        print(LOG .. "RESCUE none at=" .. at)
        return true
    end
    local tx, ty, tz = to:getX() + 0.5, to:getY() + 0.5, to:getZ()
    p:setX(tx)
    p:setY(ty)
    p:setZ(tz)
    p:setLastX(tx)
    p:setLastY(ty)
    p:setLastZ(tz)
    print(LOG .. "RESCUE at=" .. at .. " to=" .. to:getX() .. "," .. to:getY() .. "," .. tz)
    return true
end
-- 還要再看的玩家（格子還沒載入）：每 tick 看一次，看完的拿掉，最多 RESCUE_TICKS 個 tick
local rescueWho, rescueLeft = {}, 0
local function rescueTick()
    rescueLeft = rescueLeft - 1
    local left = {}
    for _, p in ipairs(rescueWho) do
        if not rescue(p) then left[#left + 1] = p end
    end
    rescueWho = left
    if #left == 0 or rescueLeft <= 0 then
        rescueWho = {}
        Events.OnTick.Remove(rescueTick)
    end
end
-- 不帶參數＝進場時全部本機玩家；帶一位＝分割畫面剛加入的那位（OnCreatePlayer 的玩家；不動已經在玩的人）
function Client.rescue(...)
    local one, list = ..., {}
    if one then
        list[1] = one
    else
        for i = 0, getNumActivePlayers() - 1 do list[#list + 1] = getSpecificPlayer(i) end
    end
    for _, p in ipairs(list) do
        local wait = p and not rescue(p)
        for _, q in ipairs(rescueWho) do if q == p then wait = false end end
        if wait then rescueWho[#rescueWho + 1] = p end
    end
    if #rescueWho == 0 then return end
    rescueLeft = RESCUE_TICKS
    Events.OnTick.Remove(rescueTick)
    Events.OnTick.Add(rescueTick)
end
Events.OnGameStart.Add(function() Client.rescue() end)
Events.OnCreatePlayer.Add(function(_, p) Client.rescue(p) end)

-- 室內缺口查詢（Indoor）：多人送伺服器，單機直接呼叫 Server.gaps（回覆同樣經 Server.send 回到 onServerCommand）
function Client.askGaps(player, n, x, y, z)
    local args = { n = n, x = x, y = y, z = z }
    if isClient() then
        sendClientCommand(player, MODULE, "gaps", args)
    elseif MinidoracatBuilder.Server and MinidoracatBuilder.Server.gaps then
        MinidoracatBuilder.Server.gaps(player, args)
    end
end

-- accepted：{ n }；refused：{ n, i（0＝請求本身被拒）, code, x, y, z, need = { fullType = 數量 }, tools = { ItemTag 欄位名 } }；
-- placed：{ n, i, replaced（原地替換了舊的那件時 true）, partial（挖地下室有一步沒做完時 true）, dug（挖掘：這次真的新挖的
-- 地下一層格子 { x1, y1, x2, y2, ... }，收回剛挖的照它填；Queue.onResult 照 Client.dugTiles 驗）、t（實際放下的圖和
-- 請求的不同時才帶：有限水的井、泵，Place.wellName；Queue 拆掉剛蓋的照它找）}；
-- skipped：{ n, i }（請求帶 s 的地板，那格站著人、殭屍或動物：沒蓋、沒扣料，後面照蓋）
-- 目前這筆請求被拒時清掉後面的動作：MP 的 Reject 已清過（再清無害），單機的 complete() 回傳值沒人看，要在這裡清。
function Client.onServerCommand(cmd, args)
    if UNBUILD[cmd] then return onUnbuild(cmd, args) end
    if cmd == "ledgers" then -- 管理面板的伺服器紀錄（Server.ledgers）
        if MinidoracatBuilder.Admin then MinidoracatBuilder.Admin.onLedgers(args) end
        return
    end
    if cmd == "gaps" then
        if MinidoracatBuilder.Indoor and MinidoracatBuilder.Indoor.onGaps then
            MinidoracatBuilder.Indoor.onGaps(args)
        end
        return
    end
    if cmd == "orphanFixed" then -- 伺服器換掉了附近的空圖門、窗簾（Place.lua「通知附近玩家」）；n＝幾處
        local n = tonumber(args.n)
        if n and n >= 1 then
            Messages.toast(getSpecificPlayer(0), getText("IGUI_MBLD_OrphanFixed", tostring(math.min(math.floor(n), 999))),
                getText("IGUI_MBLD_Title"))
        end
        return
    end
    if cmd == "dug" or cmd == "basements" or cmd == "block" then return Client.onBasement(cmd, args) end
    if cmd ~= "accepted" and cmd ~= "refused" and cmd ~= "placed" and cmd ~= "skipped" then return end
    local b = Client.pending
    remember(cmd, args)
    if cmd == "refused" then
        print(LOG .. "refused n=" .. tostring(args.n) .. " i=" .. tostring(args.i) .. " code=" .. tostring(args.code))
        if b and b.n == args.n then ISTimedActionQueue.clear(b.player) end
    end
    if (cmd == "placed" or cmd == "skipped") and not args.code and b and b.n == args.n then b.last = math.max(b.last or 0, args.i or 0) end
    if cmd == "placed" and args.partial then
        Messages.toast(b and b.n == args.n and b.player or getSpecificPlayer(0), getText("IGUI_MBLD_Basement_Partial"),
            getText("IGUI_MBLD_Title"))
    end
    if Client.onResult then Client.onResult(cmd, args) end
    -- 最後才排：第 1 格的站位動作可能當場就跳過（skipCell），那筆結果要在 accepted 之後
    if cmd == "accepted" and b and b.n == args.n and not b.queued then queue(b) end
end

Events.OnServerCommand.Add(function(module, command, args)
    if module == MODULE then Client.onServerCommand(command, args or {}) end
end)

-- 伺服器剛放的物件，客戶端收到時引擎先 load 才設格子（IsoObject.java:4421,4437），IsoLightSwitch.load 要有格子的兩段都被跳過
-- （IsoLightSwitch.java:351-380）。本 MOD 蓋的照 load 補上：
--   不能改裝的燈：照 sprite 設顏色。processClient 用預設的白色建光源（AddItemToMapPacket.java:62-64），重新載入區塊才是 sprite
--     的顏色（E2E builder-rooms-1029d）；LightingJNI 下次更新看到顏色變了就送（LightingJNI.java:334-343）。能改裝的燈顏色在封包裡。
--   自建房間裡的開關：switchLight(activated)（:351-352）。沒補的話房間燈停在房間原本的狀態：開關顯示開著、房間卻暗，第一次按
--     看起來沒反應（builder-rooms-1029g）。switchLight 會把房間裡其他燈與開關的 activated 一起改掉（:517-523），同一幀照原值
--     還原（同伺服器 Circuits 的 apply）。地圖房屋的房間燈由伺服器同步，客戶端自己切會和伺服器不一致；沒有房間時切了也看不到
--     （開關的光源不畫，:790-794）。招牌不算開關（Rules.switchProps），不補。
-- 房間燈沒有 setter（RoomDef.java:28）：借 handle（切房間燈的牆上開關；燈的 switchLight 不改房間燈）switchLight(on)，
-- 再把房間清單裡每個開關與燈、handle 自己的值同一幀還原（handle 不在清單裡也一樣）。回那個房間
local function litRoom(room, on, handle)
    local list, was, mine = room:getLightSwitches(), {}, handle:isActivated()
    for i = 0, list:size() - 1 do was[i] = list:get(i):isActivated() end
    handle:switchLight(on)
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        if o:isActivated() ~= was[i] then o:setActivated(was[i]) end
    end
    if handle:isActivated() ~= mine then handle:setActivated(mine) end
    return room
end
-- 房間清單裡第一個牆上開關（Rules.switchProps；重登錄後清單裡也有燈，BuildingRoomsEditor.java:397-401）；沒有回 nil
local function roomHandle(room)
    local list = room:getLightSwitches()
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        local spr = o:getSprite()
        if spr and MinidoracatBuilder.Rules.switchProps(spr:getProperties()) then return o end
    end
end
-- 伺服器送來的房間燈 L 變了的那幾間（Basement.setRooms 回的格子清單）：每間的格子掃過一遍，每個已載入、掛著本 MOD 地下室
-- 房間的 IsoRoom 各照 L 切一次房間燈（同一間可能分在兩棟、各有自己的 RoomDef；另一位玩家切了燈、這裡同一間的開關沒載入；
-- chunk 先到、快照後到）。沒記過 L（清掉）的不動；IsoRoom 裡還沒有牆上開關的等開關那格讀進來（Basement.onChunk→onSwitches）再照 L 切。
-- 舊 IsoRoom 的 def 已清掉時會丟 NPE（同 onApplied）：只記 log
applyLit = function(changed)
    local BM, cell = MinidoracatBuilder.Basement, getCell()
    for _, list in ipairs(changed or {}) do
        local seen = {}
        for _, t in ipairs(list) do
            local sq = cell:getGridSquare(t[1], t[2], -1)
            local room = sq and sq:getRoom()
            if room and not seen[room] and not sq:isUserDefinedRoom() and room:getName() == BM.ROOM then
                seen[room] = true
                local L, h = BM.litAt(t[1], t[2]), roomHandle(room)
                if L ~= nil and h then
                    local fine, e = pcall(litRoom, room, L, h)
                    if not fine then print(LOG .. "applyLit failed: " .. tostring(e)) end
                end
            end
        end
    end
end
-- 自建房間的開關照自己的狀態切房間燈，房間裡其他燈與開關的 activated 同一幀還原。回那個房間（不在自建房間回 nil）。
-- 本 MOD 的地下室（房間名 Basement.ROOM，不是自建房間）照那一間的房間燈 L（Basement.litAt：伺服器送來的／單機帳本）切，
-- 開關的值不動；沒記過 L 的只補開著的：同一間沒接燈的開關由伺服器一起切，關著的那個照自己切會把同一間其他開著的開關的燈熄掉
local function lightRoom(obj)
    local sq = obj:getSquare()
    local room = sq and sq:getRoom()
    if not room then return nil end
    local under = not sq:isUserDefinedRoom() and room:getName() == MinidoracatBuilder.Basement.ROOM
    if not (under or sq:isUserDefinedRoom()) then return nil end
    if under then
        local L = MinidoracatBuilder.Basement.litAt(sq:getX(), sq:getY())
        if L ~= nil then return litRoom(room, L, obj) end
        if not obj:isActivated() then return room end
    end
    local list, others, was = room:getLightSwitches(), {}, {}
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        if o ~= obj then
            others[#others + 1] = o
            was[#others] = o:isActivated()
        end
    end
    obj:switchLight(obj:isActivated())
    for i, o in ipairs(others) do
        if o:isActivated() ~= was[i] then o:setActivated(was[i]) end
    end
    return room
end

-- 自建房間重建後房間燈會熄（2026-11-14 群聊回報：拆一面牆重新裝修，整棟其他房間的燈都滅了，開關卻還顯示開著）。
-- 蓋牆、拆牆讓區域重算時，引擎把那棟的房間全部丟掉重建（WorldRegionToMetaGrid.java:386-431 移除並 clear 舊的 IsoRoom，
-- IsoMetaGrid.java:382-399 建新的），房間燈照物件池裡 RoomDef 的舊值建（:271、:610-612），不看開關；單機讀檔時開關先載入、
-- 房間後建，load 裡補切的那段又只在多人客戶端跑（IsoLightSwitch.java:352-353）。重建沒有 Lua 事件，RoomDef 的 lightsActive
-- 也讀不到，所以記下每個本工具開關與讀進時交給 onSwitches 的牆上開關上次所在的 IsoRoom，每秒比一次：換了一個（或從沒有變成有）就
-- 補切一次（lightRoom：本 MOD 地下室 L 記過的照 L，其餘照開關的狀態）。
-- 只在換房間物件時切：switchLight 會讓整張光照重算（:556 recalcLightTime），不能每秒都切。
local WATCH_MS = 1000
local watched, watchAt, watching = {}, 0, false
local function watchNow()
    for i = #watched, 1, -1 do
        local w = watched[i]
        local obj = w.obj
        local sq = obj:getSquare()
        if not sq or obj:getObjectIndex() < 0 then -- 拆掉、拿走或那一塊卸載了
            table.remove(watched, i)
        else
            -- 也比 RoomDef：房間物件沒換、定義換了一份時一樣算重建
            local room = sq:getRoom()
            local def = room and room:getRoomDef() or nil
            if room ~= w.room or def ~= w.def then
                w.room, w.def = room, def
                if room then lightRoom(obj) end
            end
        end
    end
end
-- 地下室登錄好（Basement 換掉房間）的同一個呼叫裡就補切，不等下一秒（rooms＝登錄好、有格子載入的每一間 IsoRoom，at[i]＝
-- 那一間載入的一格 { x, y }）：先照登記的本工具開關，再每間照房間燈 L 切；沒記過 L 的找第一個開著的牆上開關（別的 MOD 的也算；
-- 招牌、燈不算）切一次房間燈。新登錄的房間是暗的，沒登記的開關不補就一直暗
local function relightRoom(room, t)
    local L = t and MinidoracatBuilder.Basement.litAt(t[1], t[2])
    local h = L ~= nil and roomHandle(room)
    if h then return litRoom(room, L, h) end
    local list = room:getLightSwitches()
    for j = 0, list:size() - 1 do
        local o = list:get(j)
        local spr = o:isActivated() and o:getSprite()
        if spr and MinidoracatBuilder.Rules.switchProps(spr:getProperties()) then return lightRoom(o) end
    end
end
MinidoracatBuilder.Basement.onApplied = function(rooms, at)
    -- 舊 IsoRoom 的 def 已清掉時 lightRoom 會丟 NPE（IsoLightSwitch.java:520）：只記 log，不擋下面每間的補切（每間各自擋）
    local fine, e = pcall(watchNow)
    if not fine then print(LOG .. "watchNow failed: " .. tostring(e)) end
    for i, room in ipairs(rooms) do
        fine, e = pcall(relightRoom, room, at and at[i])
        if not fine then print(LOG .. "relight failed: " .. tostring(e)) end
    end
end
-- 沒有 .lotheader 的地圖格重新讀進、登錄過的格子沒掛房間（Basement.onChunk）：排到這一次更新的 OnTick 看要不要掛回
MinidoracatBuilder.Basement.onUnhung = function() registerLater(nil) end

local function watchTick()
    local t = getTimestampMs()
    if t >= watchAt and t - watchAt < WATCH_MS then return end
    watchAt = t
    watchNow()
    if #watched == 0 then
        watching = false
        Events.OnTick.Remove(watchTick)
    end
end

-- 記下要每秒比對的開關：本工具的開關（不含燈、招牌）進到客戶端的世界，多人新放的（OnObjectAdded）、單機新放的（Place.build）
-- 與讀格子時載入的（Place.migrate）；以及讀進時交給 Basement.onSwitches 的牆上開關（別的 MOD 的也算）
local function watch(obj, room)
    local def = room and room:getRoomDef() or nil
    for i = 1, #watched do
        if watched[i].obj == obj then
            watched[i].room, watched[i].def = room, def
            return
        end
    end
    watched[#watched + 1] = { obj = obj, room = room, def = def }
    if not watching then
        watching = true
        Events.OnTick.Add(watchTick)
    end
end
-- 讀進格子時 Basement.onChunk 交來的開關（單機照記號或 L 補回值的；單機與多人客戶端 L 記過的）：lightRoom 切房間燈（地下室 L
-- 記過的照 L，其餘照開關），記下現在的房間（之後每秒比對時不再多切）
MinidoracatBuilder.Basement.onSwitches = function(list)
    for _, o in ipairs(list) do watch(o, lightRoom(o)) end
end

-- 剛裝的開關是本 MOD 地下室裡那一間的第一個：房間的開關清單裡沒有它以外的本工具牆上開關（有＝讀進時引擎已經替房間加過燈，
-- IsoLightSwitch.chunkLoaded）。別的 MOD 的牆上開關不算：chunk 讀進後才放的，建構子把自己收進清單、卻不建燈
-- （IsoLightSwitch.java:90-100），最壞多登錄一次。本工具的招牌（帶 builderEntry、不是 Rules.switchProps）也不算：chunk 讀進後才放的
-- 同樣不建燈；跟 chunk 一起讀進的會在清單裡、chunkLoaded 已替房間建了燈，不算它最壞也只多登錄一次。
-- 多人客戶端剛收到的開關可能還不在清單裡（上面 lightRoom 前的說明：load 收進房間那段被跳過），清單空也算。那一棟排重登錄
-- 一次，房間燈才建得出來（Basement.relight 說明原因）
local function firstSwitch(obj)
    local sq = obj:getSquare()
    local room = sq and sq:getRoom()
    if not room or sq:isUserDefinedRoom() or room:getName() ~= MinidoracatBuilder.Basement.ROOM then return end
    local list = room:getLightSwitches()
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        local spr = o ~= obj and o:hasModData() and o:getModData().builderEntry and o:getSprite()
        if spr and MinidoracatBuilder.Rules.switchProps(spr:getProperties()) then return end
    end
    if MinidoracatBuilder.Basement.relight(sq:getX(), sq:getY()) then registerLater(nil) end
end

local function onAdded(obj)
    if not instanceof(obj, "IsoLightSwitch") or not obj:hasModData() or not obj:getModData().builderEntry then return end
    local spr = obj:getSprite()
    local p = spr and spr:getProperties()
    if not p then return end
    if p:has("lightR") then
        if obj:getCanBeModified() then return end
        local r, g, b = tonumber(p:get("lightR")), tonumber(p:get("lightG")), tonumber(p:get("lightB"))
        if not (r and g and b) then return end
        obj:setPrimaryR(r / 255)
        obj:setPrimaryG(g / 255)
        obj:setPrimaryB(b / 255)
        return
    end
    if not MinidoracatBuilder.Rules.switchProps(p) then return end
    watch(obj, lightRoom(obj))
    firstSwitch(obj)
end

Events.OnObjectAdded.Add(onAdded)

-- 讀格子時載入的開關只登記、不馬上切（房間記成沒有）：這時房間多半還沒建；建好後、或本來就有時，watchTick 補切一次。
-- 單機讀進自建房間的：引擎已照重建的暗房間把開關蓋成關（IsoChunk.java:3588-3604 先掛房間再讀物件；IsoLightSwitch.java:356-359），
-- 照按的時候記的 builderOn 補回，watchTick 再照它切房間燈（issue #28）。多人客戶端照伺服器的值（:352-354），地下室歸 Basement.onChunk
-- 選用的第二個參數 built＝true：單機剛裝的（Place.build；單機沒有 OnObjectAdded），另外看是不是地下室那一間的第一個
MinidoracatBuilder.Place.onLoaded = function(obj, ...)
    local built = ...
    if not instanceof(obj, "IsoLightSwitch") then return end
    local spr = obj:getSprite()
    local p = spr and spr:getProperties()
    if not (p and MinidoracatBuilder.Rules.switchProps(p)) then return end
    if not (built or isClient() or isServer()) then
        local want, sq = obj:getModData().builderOn, obj:getSquare()
        -- 壞值（別的 MOD 寫的）略過，setActivated 會丟錯
        if type(want) == "boolean" and want ~= obj:isActivated() and sq and sq:isUserDefinedRoom() then obj:setActivated(want) end
    end
    watch(obj, nil)
    if built then firstSwitch(obj) end
end

return Client
