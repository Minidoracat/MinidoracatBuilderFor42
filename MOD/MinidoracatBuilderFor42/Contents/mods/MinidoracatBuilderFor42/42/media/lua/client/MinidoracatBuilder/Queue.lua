-- 客戶端的建造排程（使用者 2026-11-16 選 queue=append：排隊中再拖一排，接在後面蓋）。伺服器每人只留一個請求，
-- Client.build 每送一筆就清角色的動作佇列，所以一次只跑一筆：前一筆蓋完、角色的動作佇列空了才送下一筆。
-- 超過沙盒「一次最多幾格」（MaxCellsPerDrag）的切成幾筆依序送，算同一組；伺服器每筆照舊驗上限（Server.intent）。
-- 走不過去、旁邊沒地方站的那一格跳過，其餘接著蓋（issue #46，Client 的 skipCell）。
-- 一筆停下（玩家走開、按 Esc、動作被打斷）或被拒：這位玩家排著的全部取消，照圖蓋（owner＝"plan"）的結果交給它的
-- onDone。游標關掉後照樣排、照樣通知。能不能蓋、扣什麼料照舊由伺服器重算；這裡只排程、畫排隊虛影、發通知。
require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Client"
require "MinidoracatBuilder/Messages"
require "MinidoracatBuilder/Dismantle"

MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local Queue = B.Queue or {}
B.Queue = Queue
local Entry, Client, Messages, Dismantle = B.Entry, B.Client, B.Messages, B.Dismantle

local LOG = "[MinidoracatBuilderFor42] "
local ACCEPT_MS = 10000 -- 送出後這麼久沒有 accepted：MP 伺服器限流時不回覆（Server.intent 的 rateOk）
local IDLE_MS = 1500    -- 收下後動作佇列空了這麼久還沒蓋完，算停下（MP 的 placed 比客戶端動作結束晚到）
local QR, QG, QB = 0.45, 0.75, 1 -- 排著與正在蓋的格子外框（藍）；游標預覽用原版的可蓋綠／不可蓋紅，排隊的要分得出來

-- playerNum → { player, list＝{ 筆, ... }（第一筆有 n＝已送出、正在跑；沒有 n＝前一筆剛做完、等動作佇列空了才送）,
-- last＝上一組手拖的蓋好的片, undo＝正在跑的復原, lastDig＝上一組手拖的是挖掘（不含回填）, dug＝那一組挖開的地下一層格子
-- { { x, y }, ... }（照挖好的順序，Queue.undoDig 收回） }。
-- 筆＝{ group, slot, anchors, parts, at0＝{ 這一筆第 k 格是組裡第幾格 }, count, ran（輪完幾格＝蓋好＋跳過）, got＝{ [第 k 格]＝輪完了 },
-- n, req（送出時的 Client.pending）, accepted, held（送出時就按著方向鍵）, at, idleAt }；組＝{ id, owner, onDone, name, entry, overlap,
-- anchors, parts, count（幾格）, placed（蓋好幾格）, skipped（跳過幾格）,
-- codes＝{ [原因碼] = 幾格 }, skips＝{ [組裡第幾格] = skipped 的欄位，加 at＝跳過時已經蓋好幾格 }, built, done, again（跳過的樓上地板補過一次了）, retried＝{ [組裡第幾格] = 伺服器說太遠、過不去後重走過了 },
-- walked（照圖蓋連著幾片真的走過去卻過不去）, back（剩下的交回去重挑）, past（Client.build 的 past） }
local slots = {}
local lastId = 0
local sending -- 正在 Client.build 裡的那一筆：單機的 intent 在 Client.build 回傳前就答覆，那時 n 還沒記到筆上

local function perBatch()
    return math.max(1, math.floor(tonumber(Entry.settings().MaxCellsPerDrag) or 32))
end

-- title 省略＝「無法動工」（Messages.toast）
local function tell(player, code, ...)
    local extra, title = ...
    if code == "PERM_DENIED" then return end -- Safehouse 拒絕時自己推了通知，不再疊一則
    Messages.toast(player, Messages.refusal(code, extra), title)
end

-- 整組結束（蓋完、停下、被拒、被取消）：交給 onDone 一次。why＝nil（蓋完）或 { refused, extra }。
-- sum.skips＝跳過的格子：{ [第幾格] = { code, x, y, z（跳過時人站的格子） } }
local function finish(g, ...)
    local why = ...
    if g.done then return end
    g.done = true
    if not g.onDone then return end
    why = why or {}
    local sum = { owner = g.owner, count = g.count, placed = g.placed, refused = why.refused, extra = why.extra,
        stopped = not g.back and g.placed + g.skipped < g.count, skips = g.skips }
    local ok, err = pcall(g.onDone, sum)
    if not ok then print(LOG .. "queue onDone failed: " .. tostring(err)) end
end

-- 停下或被拒：這位玩家排著的全部取消。g＝出事的那一組（帶 why），其他組只算停下
local function stopAll(s, g, why)
    local list = s.list
    s.list = {}
    if g then finish(g, why) end
    for _, j in ipairs(list) do finish(j.group, {}) end
end

-- 送出一筆。當場不能送（項目不能蓋、某格沒有那一面、單機時請求當場被拒）照被拒停下；回 nonce，或 nil, 原因碼
local function send(s, j)
    local g = j.group
    j.at, j.ran, j.got = getTimestampMs(), 0, {}
    sending = j
    local ok, n, code = pcall(Client.build, s.player, g.name, j.anchors, g.overlap, g.needTop, g.owner == "drag", g.past)
    sending = nil
    if not ok then
        print(LOG .. "build failed e=" .. tostring(g.name) .. ": " .. tostring(n))
        n, code = nil, "INTERNAL"
    end
    if n then
        j.n, j.req = n, Client.pending
        j.held = g.owner == "drag" and Queue.interrupted(s.player) -- 送出當下就按著的（step）
        return n
    end
    if s.list[1] == j then -- 單機的 intent 當場被拒時 onResult 已經停過、通知過
        stopAll(s, g, { refused = code })
        if g.owner == "drag" then tell(s.player, code) end
    end
    return nil, code
end

-- order＝{ 組裡第幾格, ... }（要蓋的，照順序）：照 MaxCellsPerDrag 切成幾筆，從第 at 個位置起放進隊伍
local function split(s, g, order, at)
    local max = perBatch()
    for base = 0, #order - 1, max do
        local j = { group = g, slot = s, anchors = {}, parts = g.parts and {} or nil, at0 = {}, ran = 0, got = {} }
        for k = 1, math.min(max, #order - base) do
            local i = order[base + k]
            j.at0[k], j.anchors[k] = i, g.anchors[i]
            if g.parts then j.parts[k] = g.parts[i] end
        end
        j.count = #j.anchors
        table.insert(s.list, at, j)
        at = at + 1
    end
end

-- 第 i 個錨點算幾格：回填的入口樓梯一組只有一個錨點、整組一起填（Basement.fillTiles），格數照實際的算，和拖曳摘要、確認框一樣
local function tilesOf(g, i)
    local t = i and g.past.tiles and g.past.tiles[g.anchors[i]]
    return t and #t or 1
end

-- 排一筆建造。anchors＝{ { x, y, z, d }, ... }；parts[i]＝第 i 格各片的虛影 { x, y, z, sprite, yoff[, 明暗] }（Queue.drawParts），
-- 省略就不畫排隊虛影；overlap＝true 同格放置、2 放到檯面上（Client.build）。opts.owner＝"drag"（預設）或 "plan"，
-- opts.onDone(sum) 整組結束時叫一次；opts.needTop＝照圖蓋的檯面片，一定要墊在檯面上（Client.build 的 needTop）。
-- 手拖的進來時先取消照圖蓋的（玩家動手＝照圖蓋暫停）。沒有在跑的就立刻送，有就接在後面。
-- 回 組的 id 與（立刻送出時的）nonce；立刻送卻送不出去回 nil, 原因碼
function Queue.push(player, name, anchors, ...)
    local parts, overlap, opts = ...
    opts = opts or {}
    local owner = opts.owner or "drag"
    local pn = player:getPlayerNum()
    local s = slots[pn]
    if not s then
        s = { list = {} }
        slots[pn] = s
    end
    s.player = player
    s.cut = nil -- 之前記下的取消作廢：玩家又排了新的
    if owner == "drag" then Queue.cancel(player, "plan") end
    lastId = lastId + 1
    local g = { id = lastId, owner = owner, onDone = opts.onDone, name = name, overlap = overlap, count = #anchors,
        anchors = anchors, parts = parts, placed = 0, skipped = 0, codes = {}, skips = {}, retried = {}, built = {},
        needTop = opts.needTop == true or nil,
        past = { done = {}, shut = {}, all = anchors } } -- 每一筆的 Client 要知道前面做了哪些、後面還有哪些（Client.build 的 past）
    if name == Entry.DIG_FILL then
        g.past.tiles, g.count = {}, 0
        for _, a in ipairs(anchors) do
            local t = B.Basement.fillTiles(a[1], a[2])
            g.past.tiles[a], g.count = t, g.count + #t
        end
    end
    if #anchors == 0 then -- 沒有格子：排進去就永遠等不到 placed，onDone 不會被叫
        finish(g)
        return g.id
    end
    local idle = s.list[1] == nil
    local order = {}
    for i = 1, #anchors do order[i] = i end
    split(s, g, order, #s.list + 1)
    if not idle then return g.id end
    local n, code = send(s, s.list[1])
    if not n then return nil, code end
    return g.id, n
end

-- 取消這位玩家還沒蓋完的（owner 省略＝全部）。正在跑的那一筆屬於這個 owner 時清掉角色排著的動作；不通知
-- （放開前游標、選單已經寫出會取消幾格），照圖蓋的 onDone 收到 stopped
function Queue.cancel(player, ...)
    local owner = ...
    local s = slots[player:getPlayerNum()]
    if not s then return end
    local keep, gone = {}, {}
    for _, j in ipairs(s.list) do
        if owner == nil or j.group.owner == owner then
            gone[#gone + 1] = j.group
            if j.n then
                if Client.pending == j.req then Client.pending = nil end
                ISTimedActionQueue.clear(player)
            end
        else
            keep[#keep + 1] = j
        end
    end
    s.list = keep
    for _, g in ipairs(gone) do finish(g, {}) end
end

-- 跑著＋排著的筆數
function Queue.busy(player)
    local s = slots[player:getPlayerNum()]
    return s and #s.list or 0
end

-- 還沒蓋好的格數（含排著的）；owner＝"drag"｜"plan" 只算那一種，省略＝全部
function Queue.left(player, ...)
    local owner = ...
    local s = slots[player:getPlayerNum()]
    if not s then return 0 end
    local n, last = 0, nil
    for _, j in ipairs(s.list) do -- 同一組的幾筆排在一起，照整組的格數算（回填的入口樓梯一個錨點好幾格）
        local g = j.group
        if g ~= last and (owner == nil or g.owner == owner) then n = n + g.count - g.placed - g.skipped end
        last = g
    end
    return n
end

-- 上一組手拖的蓋好的片：{ { x, y, z, name＝sprite 名, e＝項目 ID, ... }, ... }，照蓋好的順序；沒有回 nil。
-- 只記在這次遊戲裡，重開遊戲後不記得
function Queue.last(player)
    local s = slots[player:getPlayerNum()]
    local l = s and s.last
    if not (l and l[1]) then return nil end
    return l
end

-- 上一組手拖的是挖掘：挖開的地拆不回去，不進 Queue.last，改用回填收回（Queue.undoDig）
function Queue.lastDig(player)
    local s = slots[player:getPlayerNum()]
    return s ~= nil and s.lastDig == true
end

-- 收回剛挖的：上一組手拖挖開、現在還在地下室集合裡的格子，排成一組手拖的回填（離入口遠的先，Basement.fillOrder），
-- 照一般回填送（伺服器照樣驗：格上有東西、會切斷別處、沒有權限就停下並說原因）。排進去了才忘掉這一組（再按不會重送）；
-- 排不進去（Queue.push 當場送不出去，它已說原因）這一組留著，再按還收得回。回錨點數（排不進去也照回，W.undoLast 才不
-- 另跳 Undo_None 蓋掉 push 說的原因）；沒有可收回的回 0
function Queue.undoDig(player)
    local s = slots[player:getPlayerNum()]
    local dug = s and s.lastDig and s.dug or {}
    local Basement, anchors = B.Basement, {}
    for _, c in ipairs(dug) do
        if Basement.has(c[1], c[2], -1) then anchors[#anchors + 1] = { c[1], c[2], -1, 0 } end
    end
    anchors = Basement.fillOrder(anchors)
    if not anchors[1] then
        if s then s.lastDig, s.dug = nil, nil end
        return 0
    end
    if Queue.push(player, Entry.DIG_FILL, anchors) and s then s.lastDig, s.dug = nil, nil end
    return #anchors
end

-- 那一格上這張圖的物件；沒有回 nil
local function objAt(sq, name)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local spr = o:getSprite()
        if spr and spr:getName() == name then return o end
    end
    return nil
end

-- 那一格上和 name（當初放下的那張圖）同一組門（車庫門、雙開門）、同一個位置的那一片：開過就換了圖，照圖名找不到。比的是
-- 那一片關著的圖（Entry.doorPart 開著、關著的圖都認）。不比項目 ID：轉到另一面蓋的是另一組圖；也不只比是不是同一組：
-- 後來蓋的同款門，中段或尾片落在這一格時不是當初那一片。沒有回 nil
local function doorAt(sq, name)
    local part = Entry.doorPart(name)
    if not part then return nil end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local spr = instanceof(o, "IsoDoor") and o:getSprite()
        if spr and Entry.doorPart(spr:getName()) == part then return o end
    end
    return nil
end

-- 復原前這一片的現況：回 obj（當初蓋的那件還在），或 nil, why, ov。why＝"HUNG"（掛在別的東西上的圖還在，ov＝
-- Dismantle.overlay 的結果）｜"GONE"（那件不在了、同一格有同圖的別件：別人拆了重蓋，不能拆）｜"VANISHED"（不在了，不提）｜
-- nil（格子沒載入：照記下的送，伺服器會說）。
-- 格子物件沒換過（沒重新載入）才比得出是不是同一件（IsoGridSquare、IsoObject 沒有覆寫 equals，比的是同一個 Java 物件）；
-- 重新載入過、或 placed 時物件還沒同步到（MP）就照圖名找，整組門再照同一組找。掛著的圖比宿主（同一格換了一件宿主＝拆了重蓋）
local function locate(p)
    local sq = getCell():getGridSquare(p.x, p.y, p.z)
    if not sq then return nil, nil end
    local same = p.sq == sq
    if p.obj and same then
        if sq:getObjects():contains(p.obj) then return p.obj end
        return nil, objAt(sq, p.name) and "GONE" or "VANISHED"
    end
    if not p.host then
        local o = objAt(sq, p.name) or doorAt(sq, p.name)
        if o then return o end
    end
    local ov = Dismantle.overlay(sq, p.name)
    if not ov then return nil, "VANISHED" end
    if p.host and same and ov.host ~= p.host then return nil, "GONE" end
    return nil, "HUNG", ov
end

local FOR_GOOD = { GONE = true, NOT_OURS = true } -- 逐件跳過的碼裡再按也一樣的
-- 整筆被拒的碼裡再按也一樣的（關閉、只限管理員、死了或在車上、請求有誤、引擎出錯）
local REFUSED_FOR_GOOD = { OFF = true, NOT_ALLOWED = true, STATE = true, BAD_REQUEST = true, INTERNAL = true }
local MANUAL = { pickup = true, none = true, sheet = true, chop = true }

-- 復原輪完（或停下、被拒）：跳一則總結。紀錄只留送了、沒拆掉、現在還站著（或格子沒載入看不出來）的，再按一次接著拆；
-- 拆好的、伺服器說已經不在或不是本 MOD 蓋的拿掉
local function undoEnd(run)
    local s = run.slot
    if s.undo ~= run then return end
    s.undo = nil
    local keep = {}
    for _, p in ipairs(run.kept) do
        local r = run.res[p]
        if r ~= true and not FOR_GOOD[r] then
            local obj, why = locate(p)
            if obj or why == nil or why == "HUNG" then keep[#keep + 1] = p end
        end
    end
    local again = false
    if s.last == run.kept then
        s.last = keep[1] and keep or nil
        again = keep[1] ~= nil and not REFUSED_FOR_GOOD[run.refused]
    end
    local total = #run.items
    for _, n in pairs(run.pre) do total = total + n end
    local skipped = {}
    for code, n in pairs(run.pre) do skipped[code] = n end
    for code, n in pairs(run.skipped) do skipped[code] = (skipped[code] or 0) + n end
    local text, title
    -- 一件都還沒拆就整筆被拒：Client 收到 dismantleRefused 時已經說了原因（同 Area.send）
    if total > 0 and not (run.refused and run.done == 0) then
        local one = total == 1 and run.items[1]
        local name = one and B.Names and B.Names.of(one.name, one.kind) or nil
        text, title = Messages.unbuildSummary({ done = run.done, total = total, skipped = skipped, refund = run.refund,
            stopped = run.stopped }, name)
        if again then text = text .. " " .. getText("IGUI_MBLD_Undo_Again") end
    end
    for route, n in pairs(run.manual) do
        local line = getText("IGUI_MBLD_Undo_Manual", tostring(n), getText("IGUI_MBLD_Refund_" .. route))
        text = text and (text .. " " .. line) or line
        title = title or getText("IGUI_MBLD_NotRemoved")
    end
    -- 總結加上要自己拆的說明，拉丁語系會超過預設的 8 行
    if text then Messages.toast(run.player, text, title, 12) end
end

-- 送一筆（每筆最多 MaxCellsPerDrag 件，同伺服器 Server.dismantleIntent 的上限）。輪完時只記 next，下一筆由 Queue.tick 送：
-- 一筆當場全被跳過時完成回呼是同步的，在回呼裡接著送會一路巢狀，件數多時超過 Kahlua 的呼叫堆疊上限（Coroutine.java:18）
local function undoNext(run)
    local chunk, from = {}, run.at
    for k = from, math.min(from + perBatch() - 1, #run.items) do chunk[#chunk + 1] = run.items[k] end
    run.at = from + #chunk
    Client.dismantleMany(run.player, chunk, function(sum)
        if run.slot.undo ~= run then return end
        run.done = run.done + (sum.done or 0)
        for code, n in pairs(sum.skipped or {}) do run.skipped[code] = (run.skipped[code] or 0) + n end
        for ft, n in pairs(sum.refund or {}) do run.refund[ft] = (run.refund[ft] or 0) + n end
        for it, r in pairs(sum.res or {}) do
            local p = run.src[it]
            if p then run.res[p] = r end
        end
        if sum.refused or sum.stopped then
            run.refused, run.stopped = sum.refused, true
            return undoEnd(run)
        end
        if run.at <= #run.items then run.next = true else undoEnd(run) end
    end)
end

-- 拆掉剛蓋的：Queue.last 那幾片後蓋的先拆，照原本的拆法分流（同一區拆除，Area.route）：本工具拆的（含掛在別的東西上的圖）、
-- 原版拆解的送去拆，一筆最多 MaxCellsPerDrag 件、上一筆輪完接著送（Client.dismantleMany，會取消還沒蓋完的）；能搬、
-- 只能砸、窗簾不送，通知裡說用原版哪個動作。當初那件已經不在的跳過（別人拆了重蓋的同圖不拆）。沒拆掉的留在紀錄裡，
-- 再按一次接著拆。回這次處理的件數（送去拆的＋要自己拆的＋跳過的），沒有可處理的回 0
function Queue.undoLast(player)
    local list = Queue.last(player)
    if not list then return 0 end
    local s = slots[player:getPlayerNum()]
    require "MinidoracatBuilder/Area"
    require "MinidoracatBuilder/Names"
    local Area = B.Area
    local run = { player = player, slot = s, items = {}, kept = {}, manual = {}, pre = {}, skipped = {}, refund = {},
        src = {}, res = {}, done = 0, at = 1 }
    local sent = {}
    for i = #list, 1, -1 do
        local p = list[i]
        local obj, why, ov = locate(p)
        local it
        if ov then
            it = Area.item({ overlay = ov, kind = ov.kind, route = "builder", plan = Dismantle.overlayPlan(ov), name = ov.name })
        elseif obj then
            local route, kind = Area.route(obj)
            -- 本工具蓋的窗沒有記號（Place.build），Area.route 不認：已認出是剛蓋的那件，照圖說要用原版哪個動作；
            -- 該本工具拆、原版拆解的照舊不認（伺服器也不會拆）
            local spr = not route and obj:getSprite()
            if spr then
                local _, refund = Dismantle.classOf(spr)
                if MANUAL[refund] then route = refund end
            end
            if route == "builder" or route == "scrap" then
                it = Area.item({ obj = obj, kind = kind, route = route, name = obj:getSprite():getName(),
                    plan = route == "builder" and Dismantle.plan(obj, kind) or nil })
            elseif route then
                run.manual[route] = (run.manual[route] or 0) + 1
            else
                why = "NOT_OURS"
            end
        elseif why == nil then
            it = { x = p.x, y = p.y, z = p.z, name = p.name, kind = p.kind, side = p.side, own = {}, route = "builder" }
        end
        if it then
            run.items[#run.items + 1] = it
            run.src[it] = p
            sent[#sent + 1] = p
        elseif why == "GONE" or why == "NOT_OURS" then
            run.pre[why] = (run.pre[why] or 0) + 1
        end
    end
    for i = #sent, 1, -1 do run.kept[#run.kept + 1] = sent[i] end -- 照蓋好的順序
    local handled = #run.items
    for _, n in pairs(run.manual) do handled = handled + n end
    for _, n in pairs(run.pre) do handled = handled + n end
    s.last = run.kept[1] and run.kept or nil
    if handled == 0 then return 0 end
    s.undo = run
    if run.items[1] then undoNext(run) else undoEnd(run) end
    return handled
end

-- 蓋好的那一格放下的是哪一片：原點那格（Entry.cells 第一個）、交替柵欄照座標（Entry.alternate，同伺服器）。
-- 順便記下那一格與那件物件，復原時認得是不是同一件（locate）。tile＝伺服器 placed 回報實際放的圖（有限水的水井，
-- Place.wellName），只收那一片對得上的
local function piece(g, a, tile)
    if g.entry == nil then g.entry = Entry.resolve(g.name) or false end
    local spr = g.entry and Entry.face(g.entry, a[4])
    local cells = spr and Entry.cells(spr)
    local c = cells and cells[1]
    if not c then return nil end
    local x, y, z = a[1] + c[1], a[2] + c[2], a[3] + c[3]
    local put = Entry.alternate(c[4], x, y)
    local name = put:getName()
    -- 掛葉的樹：世界上的 IsoTree 主圖是本體（葉圖掛在上面，Place.build），照本體找
    if g.entry.kind == "tree" then
        local _, base = B.Rules.treeSize(name, put:getProperties())
        name = base or name
    elseif type(tile) == "string" and B.Rules.wellBase(tile) == name then
        name = tile
    end
    local sq = getCell():getGridSquare(x, y, z)
    local obj = sq and objAt(sq, name)
    local ov = sq and not obj and Dismantle.overlay(sq, name)
    return { x = x, y = y, z = z, name = name, e = g.name, kind = g.entry.kind, side = B.Place.edgeSide(g.entry.kind, put, x, y, z),
        a = a, cells = cells, sq = sq, obj = obj, host = ov and ov.host or nil }
end

local function find(n)
    local j = sending
    if j and Client.pending and Client.pending.n == n then return j end
    for _, s in pairs(slots) do
        local h = s.list[1]
        if h and h.n == n then return h end
    end
    return nil
end

-- 組裡第 at 格跳過：記下原因
local function skipped(g, at, code, args)
    local n = tilesOf(g, at)
    g.skipped, g.codes[code] = g.skipped + n, (g.codes[code] or 0) + n
    if at then
        args.at = g.placed
        g.skips[at] = args
    end
end

-- 跳過的格子，後面做好了可能就走得到：整組輪完後，把「跳過之後又有別格做好」的再送一次。有補的回 true。
-- 樓上手拖地板（從遠的一端往回拖，遠的輪到時還走不過去，要等近的蓋好才有路）：倒著送（近的先），只補一次；一樓不補，
-- 地面本來就在，蓋好不會多一條路；回填同理，填掉只會少路。挖這一格：重新排過順序（走道從另一頭接過來時，要挖好一格才
-- 走得到下一格），補到一輪都沒有進展為止；別人已經挖好的不用再送（帳本有、地板沒有的還要挖，同 Basement.pre）
local function again(s, g)
    local entry = g.owner == "drag" and Entry.resolve(g.name)
    local dig = g.name == Entry.DIG_CELL
    if not entry or not dig and (entry.kind ~= "floor" or g.again) then return false end
    g.again = true
    local order, cell = {}, getCell()
    for i = #g.anchors, 1, -1 do
        local k, a = g.skips[i], g.anchors[i]
        local late = k and k.code and k.at < g.placed
        local sq = late and dig and B.Basement.has(a[1], a[2], -1) and cell:getGridSquare(a[1], a[2], -1)
        if late and (dig and not (sq and sq:getFloor()) or not dig and a[3] > 0) then
            order[#order + 1] = i
            local n = g.codes[k.code] - 1
            g.skipped, g.codes[k.code], g.skips[i] = g.skipped - 1, n > 0 and n or nil, nil
        end
    end
    if dig then
        local list, index = {}, {}
        for n = #order, 1, -1 do
            local a = g.anchors[order[n]]
            list[#list + 1], index[a] = a, order[n]
        end
        order = {}
        for n, a in ipairs(B.Cursor.nearFirst(list)) do order[n] = index[a] end
    end
    split(s, g, order, 1)
    return #order > 0
end

local function verbOf(g) return g.name == Entry.DIG_FILL and "Fill" or B.Rules.DIG[g.name] and "Dig" or "" end
-- 只拖一格就沒地方站的，照那一種自己的句子說要站哪
local STAND = { [Entry.DIG_CELL] = "DIG_STAND", [Entry.DIG_FILL] = "FILL_STAND" }

-- 一筆輪完、已經拿掉：換下一筆。手拖的整組輪完、有跳過的格子時說一次：只拖一格的照被拒的句子說，都是有人站著
-- （OCCUPIED，issue #35）的照它原來的句子，其他寫出每種原因幾格
local function batchOver(s, g)
    -- 下一筆等角色的動作佇列空了才送（Queue.tick）：MP 這時這一格的動作常還在佇列裡
    if s.list[1] and s.list[1].group == g then return end
    if again(s, g) then return end
    finish(g)
    if g.skipped == 0 or g.owner ~= "drag" then return end
    if #g.anchors == 1 then
        for code in pairs(g.codes) do tell(s.player, code == "NO_ROOM" and STAND[g.name] or code, { i = 1, n = 1 }) end
        return
    end
    Messages.toast(s.player, g.codes.OCCUPIED == g.skipped
        and getText("IGUI_MBLD_SkippedOccupied", tostring(g.placed), tostring(g.skipped))
        or Messages.skippedCells(g.placed, g.skipped, g.codes, verbOf(g)), getText("IGUI_MBLD_Title"))
end

local function over(s, j) -- 整筆輪完就換下一筆
    if j.ran < j.count then return end
    if s.list[1] == j then table.remove(s.list, 1) end
    batchOver(s, j.group)
end

-- 這一筆輪完第 i 格（蓋好或跳過）：收掉那一格的虛影
local function passed(s, j, i)
    j.ran = j.ran + 1
    if i then
        j.got[i] = true
        if j.parts then j.parts[i] = nil end
    end
    over(s, j)
end

-- 手拖的第 i 格輪到了，伺服器說太遠或過不去（剛好站在距離邊上，動手時轉個身就超過；翻牆的那趟走路還沒到就算走完）：
-- 重新找站位再試一次，還是不行才跳過那一格。它和後面還沒輪完的重排一筆，佇列空了再送（step）。單機下一格的站位動作比
-- 這一格的結果先跑，後面的可能已經跳過，所以看 got、不看順序；前面還沒回覆的（多人的 placed 晚到）已經動過手，留在這一筆
-- 等，不重送。照圖蓋的 Runner 自己會接著挑，不用。算跳過回 true。
-- DIG_STAND＝挖這一格時沒站在已挖的鄰格（同樣是走路沒走到），拖一片的通知寫成過不去。
-- FILL_CUT＝回填前面有跳過的，現在填會切斷它（Client.stand 先看過，入口那座要走上去才看得出來）：不必重試，直接跳過
local BEYOND = { TOO_FAR = true, UNREACHABLE = true, DIG_STAND = true }
local function beyond(s, j, args)
    local g, i, code = j.group, args.i or 0, args.code
    if g.owner ~= "drag" or not (BEYOND[code] or code == "FILL_CUT") or not j.accepted or not j.at0[i] or j.got[i]
        or not Client.skips(j.req) then return false end
    local at = j.at0[i]
    local retry = BEYOND[code] and not g.retried[at]
    g.retried[at] = true
    local rest = retry and { at } or {}
    for k = i + 1, j.count do
        if not j.got[k] then
            rest[#rest + 1] = j.at0[k]
            if j.parts then j.parts[k] = nil end
        end
    end
    split(s, g, rest, 2)
    j.count = j.count - #rest
    if retry then
        if j.parts then j.parts[i] = nil end
        over(s, j)
    else
        if code == "DIG_STAND" and #g.anchors > 1 then
            code = "UNREACHABLE"
            args.code = code
        end
        skipped(g, at, code, args)
        passed(s, j, i)
    end
    return true
end

-- Client.onServerCommand 收進 results 後呼叫（Client.onResult）
function Queue.onResult(cmd, args)
    local j = find(args.n)
    if not j then return end
    local s, g = j.slot, j.group
    if cmd ~= "accepted" then
        local C = B.Cursor
        local c = C and C.get(s.player:getPlayerNum())
        if c then c.kgen = nil end -- 剛蓋好或被拒：下一幀重算預覽，不等每秒那一次
    end
    if cmd == "accepted" then
        j.accepted = true
    elseif cmd == "placed" then
        g.placed, g.walked = g.placed + tilesOf(g, args.i and j.at0[args.i]), nil
        local R = B.RoofShow if R then R.touch() end -- 站著不動也重掃一次，新蓋的屋頂款式收進來
        local U = B.UpperRoofs if U then U.reshape() end -- 可能多一層：樓上的屋頂與屋簷補藏的收起模型記憶重來
        local E = B.EaveHide if E then E.touch() end -- 屋簷補藏也重長
        local a = args.i and j.anchors[args.i]
        g.past.done[#g.past.done + 1] = a
        if a and args.i > (j.top or 0) then j.top, g.past.last = args.i, a end -- 多人的 placed 可能不照順序到
        local dig = g.owner == "drag" and B.Rules.DIG[g.name] and g.name ~= Entry.DIG_FILL or nil
        local p = a and g.owner == "drag" and not B.Rules.DIG[g.name] and piece(g, a, args.t)
        if p then
            g.built[#g.built + 1] = p
            s.last = g.built
        end
        if g.owner == "drag" then
            s.lastDig = dig
            -- 挖開的地下一層格子照伺服器 placed 回報的（args.dug＝{ x1, y1, x2, y2, ... }，這次真的新挖的；加開入口時本來
            -- 就挖開的樓梯格、修剪掉的室格不在裡面），收回剛挖的照它填。照快照的 Client.dugTiles 驗，不合格整份不收
            if dig and not g.dug then g.dug = {} end
            s.dug = dig and g.dug or nil
            local got = dig and args.dug
            if type(got) == "table" and #got == 0 then got = nil end
            local tiles = got and B.Client.dugTiles(got)
            if got and not tiles then print(LOG .. "placed dug ignored: bad data") end
            for _, c in ipairs(tiles or {}) do g.dug[#g.dug + 1] = c end
        end
        if B.Rules.DIG[g.name] and g.owner == "drag" then s.last = nil end
        passed(s, j, args.i)
    elseif cmd == "skipped" then
        skipped(g, args.i and j.at0[args.i], args.code or "OCCUPIED", args)
        if args.walked then g.walked = (g.walked or 0) + 1 end
        passed(s, j, args.i)
    elseif cmd == "refused" and not beyond(s, j, args) then
        -- 其他原因被拒就停整串：MP 的 Reject 與 Client 都清掉了後面的動作
        stopAll(s, g, { refused = args.code, extra = args })
        if g.owner == "drag" then tell(s.player, args.code, args) end
    end
end
Client.onResult = Queue.onResult

-- 停下：這位玩家排著的全部取消，手拖的說一次（蓋好幾格）。noRoom＝開地下室入口找不到地方站（Client 的 b.noRoom）；
-- byUser＝確定是玩家自己取消的，一格都沒蓋也說「停了 0／N」，不說走不過去
local function halt(s, g, noRoom, ...)
    local byUser = ...
    stopAll(s, g, {})
    if g.owner ~= "drag" then return end
    local p, verb = s.player, verbOf(g)
    local interrupted = "IGUI_MBLD_Interrupted" .. verb
    local title = g.placed > 0 and getText(interrupted) or nil
    if noRoom then
        tell(p, "NO_ROOM", { i = noRoom, n = g.count }, title)
    elseif g.placed > 0 or byUser then
        Messages.toast(p, getText("IGUI_MBLD_Stopped" .. verb, tostring(g.placed), tostring(g.count)),
            title or getText(interrupted))
    else
        tell(p, "WALK")
    end
end

-- 玩家正按著取消動作鍵（Esc、手把 B）或方向鍵：IsoPlayer.pressedCancelAction 照按鍵綁定與手把讀「按著」
-- （CharacterInputComponent.java:505-511、GameKeyboard.java:122-129，原版吃掉按鍵只擋事件、不改按著的狀態）。
-- 游標開著時取消鍵是收游標、不停動作（MainScreen.lua:1683、1694），照原版不算
local function interrupted(p)
    if p:pressedMovement(false) then return true end
    return p:pressedCancelAction() and not getCell():getDrag(p:getPlayerNum())
end
Queue.interrupted = interrupted -- 配方拖的一排（Recipes）兩格之間也看

-- 一位玩家的第一筆：還沒送的等動作佇列空了送；送出的收下後佇列空了一陣子還沒蓋完＝停下了，取消全部、提示一次。
-- 佇列空了分不出是玩家自己走開、按 ESC，還是路徑走不通（動作停下一律 resetQueue，不留原因：ISBaseTimedAction.lua:63-64），
-- 所以只有開地下室入口找不到地方站（Client.lua 的 queue，記在 noRoom；其他種類跳過那一格）另外說；其他照實說蓋好幾格。
-- 材料是一格一格在 Server.complete 扣的（Place.build 成功後才 Materials.consume），停下時沒蓋的格子沒有扣。
-- 兩筆之間（上一筆最後一格的 placed 到了、動作還在跑）按取消或走開：原版清掉動作後佇列也是空的，要先看按鍵，不然下一筆照送。
-- 更早一點（最後一格的動作做完了、placed 還沒到）按一下就放開的，輪到下一筆時已經讀不到：動作佇列空著時看到就記在 s.cut。
-- 送出後等伺服器收下的那段（多人）也一樣：手拖的當場作廢（晚到的 accepted 對不上 Client.pending，不排動作）；送出時就按著的
-- 不算，放開再按才算。照圖蓋的 Runner 自己每幀看玩家有沒有走開
local function step(s, j)
    local p, g = s.player, j.group
    -- 照圖蓋連著兩片走過去卻過不去、又斷定不了隔開（隔著關著的窗）：剩下的交回去重挑，先蓋別處（Runner 的 STUCK_MIN）
    if g.owner == "plan" and (g.walked or 0) >= 2 then
        g.back = true
        return Queue.cancel(p, "plan")
    end
    if not j.n then
        if s.cut or interrupted(p) then
            s.cut = nil
            return halt(s, g, nil, true)
        end
        if not ISTimedActionQueue.isPlayerDoingAction(p) then send(s, j) end
        return
    end
    -- 被別的請求取代（別處直接呼叫 Client.build、分割畫面的另一位玩家）：不通知
    if Client.pending ~= j.req then return stopAll(s, g, {}) end
    local now = getTimestampMs()
    if now < j.at then j.at = now end -- 時鐘往回調（家族 pitfalls）
    if not j.accepted then
        local cut = g.owner == "drag" and interrupted(p)
        if cut and not j.held then
            Client.pending = nil
            return halt(s, g, nil, true)
        end
        j.held = cut
        if now - j.at > ACCEPT_MS then
            Client.pending = nil -- 作廢：伺服器只是慢的話，晚到的 accepted 會讓 Client 照樣排動作、施工扣料
            stopAll(s, g, {})
            if g.owner == "drag" then tell(p, "RATE_LIMITED") end
        end
        return
    end
    if ISTimedActionQueue.isPlayerDoingAction(p) then
        j.idleAt = nil
        return
    end
    if interrupted(p) then s.cut = true end
    j.idleAt = j.idleAt or now
    if now - j.idleAt < IDLE_MS then return end
    halt(s, g, j.req.noRoom)
end

-- 復原輪完一筆、還有下一筆：玩家又開始蓋或拆別的、按取消或走開就停（同建造的兩筆之間），否則送下一筆
local function undoStep(s, run)
    run.next = nil
    if s.list[1] or Client.pendingUnbuild or interrupted(s.player) then
        run.stopped = true
        return undoEnd(run)
    end
    undoNext(run)
end

function Queue.tick()
    for _, s in pairs(slots) do
        local j = s.list[1]
        if j then step(s, j) end
        local u = s.undo
        if u and u.next then undoStep(s, u) end
    end
end
Events.OnTick.Add(Queue.tick)

-- 排著與正在蓋、還沒蓋好的格子：{ 各片, ... }（每格一項），都沒有回 nil（E2E 讀，Cursor.queued）
function Queue.queued()
    local out, n = nil, 0
    for _, s in pairs(slots) do
        for _, j in ipairs(s.list) do
            for _, ps in pairs(j.parts or {}) do -- 蓋好的格子設成 nil 了，用 pairs
                out = out or {}
                n = n + 1
                out[n] = ps
            end
        end
    end
    return out
end

-- 已送出、還沒蓋好的格子（使用者 2026-10-29：還沒蓋完前要顯示預計要蓋的格子）：淡虛影＋藍框，蓋好一格收一格。
-- 游標關掉後角色照樣在蓋，所以不畫在游標的 render，改在世界畫完時畫（OnPostRender，IngameState.java:1197-1200）：
-- 游標虛影也是在同一處、世界的 cell 畫完後才畫（FBORenderCell.java:316 的 DoBuilding），所以一樣畫在世界最上層。
-- 不能用 OnPostFloorLayerDraw：它只在舊渲染器（IsoCell.java:856-860）觸發，B42 預設的 FBO 渲染器沒有
-- （builder-ui-1029a 截圖一格都沒畫出來）。
-- parts＝{ [i] = { { x, y, z, sprite, yoff[, 明暗] }, ... } }（各片的 sprite 是游標照那一格自己的面記的，圍一圈時北、西兩種邊
-- 各畫各的；明暗是染色的倍數，沒給就是 1）；配方項目拖的一排（Recipes.lua）也用這支
function Queue.drawParts(parts)
    local floor = ISBuildingObject.getFloorCursorSprite() -- 不用 self（ISBuildingObject.lua:697-703）
    for _, ps in pairs(parts) do
        for _, g in ipairs(ps) do
            local k = g[6] or 1
            -- shortcut: 掛葉落葉樹的排隊中虛影只畫葉圖（目錄、快選列與游標已疊畫樹幹），不在每幀多查一次 treeSize
            local dx, dy = Entry.ghostShift(g[4])
            g[4]:RenderGhostTileColor(g[1], g[2], g[3], dx, g[5] + dy, k, k, k, 0.35)
            floor:RenderGhostTileColor(g[1], g[2], g[3], QR, QG, QB, 0.8)
        end
    end
end

function Queue.draw()
    local R = B.RoofShow if R then R.restore(true) end -- 比 RoofShow 早註冊的 OnPostRender
    for _, s in pairs(slots) do
        for _, j in ipairs(s.list) do
            if j.parts then Queue.drawParts(j.parts) end
        end
    end
end
Events.OnPostRender.Add(Queue.draw)

return Queue
