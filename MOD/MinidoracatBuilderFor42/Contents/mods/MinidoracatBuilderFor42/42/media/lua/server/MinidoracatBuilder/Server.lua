-- 伺服器（單機在本機跑同一套）：開服建「tiledef 檔號 → MOD」表；建造的權威流程（設計稿「伺服器權威」）。
-- 身分只認 OnClientCommand 的連線玩家：客戶端先送 intent（項目、朝向、各項的原點座標），動作只帶 nonce 與第幾項。
-- complete() 不信任動作帶來的參數，只照這位玩家自己的 intent 做，sprite、種類、佔地、成本一律由伺服器重算。
if isClient() then return end
require "MinidoracatBuilder/Sources"
require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Cost"
require "MinidoracatBuilder/Place"
require "MinidoracatBuilder/Materials"
require "MinidoracatBuilder/Check"
require "MinidoracatBuilder/Repair"
require "MinidoracatBuilder/Dismantle"
require "MinidoracatBuilder/Ledger"
require "MinidoracatBuilder/Floors"
require "MinidoracatBuilder/Overlays"
require "MinidoracatBuilder/Circuits"
require "MinidoracatBuilder/BasementLedger"
require "MinidoracatBuilder/Gaps"

local Sources, Entry, Cost = MinidoracatBuilder.Sources, MinidoracatBuilder.Entry, MinidoracatBuilder.Cost
local Place, Materials, Check = MinidoracatBuilder.Place, MinidoracatBuilder.Materials, MinidoracatBuilder.Check
local Dismantle, Ledger, Rules = MinidoracatBuilder.Dismantle, MinidoracatBuilder.Ledger, MinidoracatBuilder.Rules
local Overlays, Gaps = MinidoracatBuilder.Overlays, MinidoracatBuilder.Gaps
local Server = MinidoracatBuilder.Server or {}
MinidoracatBuilder.Server = Server

local LOG = "[MinidoracatBuilderFor42] "
local MODULE = "MinidoracatBuilder"
local INTENT_TTL_MS = 180000          -- 收下後要先走過去（INTENT_REACH 100 格，繞路也夠；建造作弊不走）；每做完一項再延長
local RATE_WINDOW_MS, RATE_MAX = 5000, 20 -- 照 VehicleManager 的 intent 限流；改了要和 client/Client.lua 的 Client.RATE_WINDOW_MS、Client.RATE_MAX 一起改（harness 釘住兩邊一致）
local WAKE_MS = 3000                  -- 剛喚醒區域系統的那一帶，第一項至少等這麼久
local WAKE_SPAN = 24                  -- 喚醒一次涵蓋周圍 7×7 chunk，約 ±24 格
local OVERLAP = { overlap = true }    -- 同格放置的請求交給 Check.item 的 opts（只讀；沒有 preview，照伺服器的路走）
local ONTOP = { overlap = 2 }         -- 放到檯面上，同上
local ONTOP_NEED = { overlap = 2, needTop = true } -- 照圖蓋的檯面片（請求帶 t）：沒墊上就不落回地上
-- Kahlua 沒有弱表：表裡的 player 物件靠新請求取代，過期的在下一次有人送請求時清掉（sweep）。
Server.intents = {}
local rate, woken, quietUntil, ledgerUntil, basementUntil, gapsUntil, gapWoken = {}, {}, {}, {}, {}, {}, {}

local function now() return getTimestampMs() end
local function keyOf(player)
    if isServer() then return player:getOnlineID() end
    return "sp" .. player:getPlayerNum()
end

-- 帳號名稱可以有空白、控制字元與方括號，印進稽核行前換掉（pitfalls：寫入 username 前清理）
local function who(player)
    return (tostring(player:getUsername()):gsub("[%c%s%[%]]", "_"))
end

-- 伺服器 → 一位玩家。單機沒有通道（sendServerCommand 在單機不送），直接交給客戶端程式。
function Server.send(player, cmd, args)
    if isServer() then
        sendServerCommand(player, MODULE, cmd, args)
    elseif MinidoracatBuilder.Client then
        MinidoracatBuilder.Client.onServerCommand(cmd, args)
    end
end

-- log 的 at＝擋住的那一格（extra 帶 x, y, z 的原因碼）；沒有時是這個請求第 i 項的錨點；都沒有（i＝0 的整批拒絕）不寫
function Server.refuse(player, n, i, code, ...)
    local extra = ...
    local at = extra and tonumber(extra.x) and extra
    if not at then
        local it = Server.intents[keyOf(player)]
        local a = it and it.n == n and it.c[i]
        if a then at = { x = a[1], y = a[2], z = a[3] } end
    end
    print(LOG .. "REFUSE user=" .. who(player) .. " n=" .. tostring(n) .. " i=" .. tostring(i) .. " code=" .. code
        .. (at and " at=" .. tostring(at.x) .. "," .. tostring(at.y) .. "," .. tostring(at.z) or ""))
    local args = { n = n, i = i, code = code }
    for k, v in pairs(extra or {}) do args[k] = v end
    Server.send(player, "refused", args)
    return false
end

local setting = Check.setting

-- 單機的本機玩家就是主機，算管理員；伺服器看角色能力（UseBuildCheat：能開建造作弊的就是建造的管理員）
local isAdmin = MinidoracatBuilder.Policy.isAdmin

-- 誰能用（沙盒 Enabled、WhoCanUse）；e＝項目名稱（選填），回填另看 WhoCanFill（1 和拆除一樣、2 只有管理員、3 關閉）。
-- 回原因碼或 nil
local function notAllowed(player, ...)
    local e = ...
    if setting("Enabled", true) == false then return "OFF" end
    if setting("WhoCanUse", 1) == 2 and not isAdmin(player) then return "NOT_ALLOWED" end
    if player:isDead() or player:getVehicle() then return "STATE" end
    if e == Entry.DIG_FILL then
        local who = setting("WhoCanFill", 1)
        if who == 3 or who == 2 and not isAdmin(player) then return "FILL_DENIED" end
    end
    return nil
end

local function int(v, lo, hi)
    v = tonumber(v)
    if v and v == math.floor(v) and v >= lo and v <= hi then return v end
    return nil
end

-- 推一格給區域系統重算（previousFlags 清成 0，旗標不是 0 的格才收，IsoRegions.java:309-317）。wake 與 gaps 共用
local function poke(sq)
    IsoRegions.setPreviousFlags(nil)
    IsoRegions.squareChanged(sq)
end

-- 區域系統第一次看到一個 chunk 時會讀周圍 7×7 chunk 的快照，同一批晚到的牆會漏存（pitfalls「伺服器端蓋自建建築，
-- 要先讓區域系統發現那一帶」）。收到請求就對錨點那一帶有地板的一格重推一次，回那一帶的喚醒時間；沒推成（格子沒載入、
-- 沒地板）不記，下次再試。ponytail：表每 24×24 格一筆、不清；只記伺服器已載入的格子（一般玩家另受 Check.inReach 限在
-- 身邊，開建造作弊的只有管理員），量跟著蓋過的範圍走。
local function wake(x, y)
    local k = math.floor(x / WAKE_SPAN) .. "," .. math.floor(y / WAKE_SPAN)
    local t = woken[k]
    if t then return t end
    local sq = getCell():getGridSquare(x, y, 0)
    if not (sq and sq:getFloor()) then return 0 end
    poke(sq)
    t = now()
    woken[k] = t
    return t
end

local function rateOk(k)
    local r, t = rate[k], now()
    if not r or t - r.t0 > RATE_WINDOW_MS then
        rate[k] = { t0 = t, n = 1 }
        return true
    end
    r.n = r.n + 1
    return r.n <= RATE_MAX
end

-- 清掉過期的請求（先收集再刪，不在 pairs 途中改表）。list＝Server.intents 或 Server.unbuilds
local function sweep(t, list)
    local old = {}
    for k, it in pairs(list) do
        if it.exp < t then old[#old + 1] = k end
    end
    for _, k in ipairs(old) do list[k] = nil end
end

-- 沒有對應請求的動作只記 log（每人每 5 秒最多一行，動作封包可以一直送）
local function quietLog(player, msg)
    local k, t = keyOf(player), now()
    if (quietUntil[k] or 0) <= t then
        quietUntil[k] = t + RATE_WINDOW_MS
        print(LOG .. msg .. " user=" .. who(player))
    end
end

-- 客戶端請求：{ n = nonce, e = 項目 ID, c = { x1, y1, z1, d1, x2, ... }（各項原點與朝向，攤平）, v = Entry.digest() }
-- 朝向 d：0＝項目本身那一面、1..4＝N、E、S、W、5＝配對面（Entry.face）；每格各帶一個（牆拉長方形圍一圈時四邊不同）。
-- o = true 或 2（選填）：同格放置或放到檯面上（Check.item 的 opts.overlap）；能不能放、每格幾件在 complete 時照沙盒重算，這裡只記下。
-- t = true（選填，配 o = 2）：照圖蓋的檯面片，一定要墊在檯面上（Check.item 的 opts.needTop）。
-- s = true（選填，只有地板認）：手拖的一片，換地板輪到的那格站著人、殭屍或動物（OCCUPIED）就跳過、後面照蓋（回 skipped；
-- 車擋住是 VEHICLE，照舊拒絕）；
-- 沒帶的（舊版客戶端、照圖蓋）照舊拒絕、整筆停下。
-- w（車庫門才有、也一定要有）：拖一排的寬度（格數），只能一個錨點（整扇門一個動作，要嘛全蓋要嘛不蓋）；範圍在 Check.item 驗。
-- 收下回 true；被拒回 false（原因已推給玩家）；洗包回 nil。
function Server.intent(player, args)
    if type(args) ~= "table" then return end
    local n = int(args.n, 1, 2147483647)
    if not n then return end -- 沒有 nonce 就無從回覆
    local k = keyOf(player)
    if not rateOk(k) then return end -- 洗包不回、不記 log
    sweep(now(), Server.intents)
    local why = notAllowed(player, args.e)
    if why then return Server.refuse(player, n, 0, why) end
    if args.v ~= Entry.digest() then return Server.refuse(player, n, 0, "STALE") end
    local c = args.c
    if type(c) ~= "table" then return Server.refuse(player, n, 0, "BAD_REQUEST") end
    local maxItems = setting("MaxCellsPerDrag", 32)
    local anchors = {}
    for i = 1, maxItems * 4 + 1, 4 do
        if c[i] == nil then break end
        local x, y, z = int(c[i], 0, 1000000), int(c[i + 1], 0, 1000000), int(c[i + 2], -32, 31)
        local d = int(c[i + 3], 0, 5)
        if not (x and y and z and d) or #anchors >= maxItems or not getWorld():isValidSquare(x, y, z) then
            return Server.refuse(player, n, 0, "BAD_REQUEST")
        end
        if not Check.inReach(player, x, y, z) then
            return Server.refuse(player, n, 0, "TOO_FAR", { x = x, y = y, z = z })
        end
        anchors[#anchors + 1] = { x, y, z, d }
    end
    if #anchors == 0 then return Server.refuse(player, n, 0, "BAD_REQUEST") end
    local entry, code = Entry.resolve(args.e)
    if not entry then return Server.refuse(player, n, 0, code) end
    -- 只給管理員蓋的（Policy.tier）：收請求時就擋，complete 時 Check.item 照樣重查
    if MinidoracatBuilder.Policy.locked(entry, player) then return Server.refuse(player, n, 0, "ADMIN_ONLY") end
    local garage = entry.kind == "door" and Entry.doorSet(entry.spr)
    garage = garage and garage.garage
    if garage then
        local w = int(args.w, 2, math.max(2, maxItems)) -- 沙盒 MaxCellsPerDrag 最小可設 1，車庫門至少 2 格
        if not w or #anchors ~= 1 then return Server.refuse(player, n, 0, "BAD_REQUEST") end
        anchors[1][5] = w
    elseif args.w ~= nil or ((entry.kind == "ramp" or entry.kind == "dig" and entry.name ~= Entry.DIG_CELL
        and entry.name ~= Entry.DIG_FILL) and #anchors ~= 1) then
        -- 坡道一組 20 多格、地下室入口一組 13 格：一個請求只放一組（挖一格、回填一次可以拖一排）
        return Server.refuse(player, n, 0, "BAD_REQUEST")
    end
    for _, a in ipairs(anchors) do
        if not Entry.face(entry, a[4]) then return Server.refuse(player, n, 0, "BAD_FACE", { x = a[1], y = a[2], z = a[3] }) end
    end
    Server.intents[k] = { player = player, n = n, e = entry.name, c = anchors, done = {}, left = #anchors,
        exp = now() + INTENT_TTL_MS, wake = wake(anchors[1][1], anchors[1][2]),
        o = (args.o == true or args.o == 2) and args.o or nil, t = args.o == 2 and args.t == true or nil,
        s = args.s == true and entry.kind == "floor" or nil }
    -- 收下才回 accepted，客戶端收到才排動作：請求與動作走不同通道，動作不能比請求先到
    Server.send(player, "accepted", { n = n })
    return true
end

-- 這位玩家（連線對應的角色）、這個 nonce、還沒做過的第 i 項；不符回 nil。過期的順手刪掉。
local function intentFor(player, n, i)
    local k = keyOf(player)
    local it = Server.intents[k]
    if not it then return nil end
    if it.exp < now() then
        Server.intents[k] = nil
        return nil
    end
    if it.n ~= n or it.player ~= player or not it.c[i] or it.done[i] then return nil end
    return it
end

-- 動作的施工時間（伺服器在 serverStart 前問一次；單機在建立動作時就問）。找不到請求回 1，讓它馬上進 complete() 被拒。
-- 剛喚醒區域系統的那一帶，第一項連即時動作也要等滿 WAKE_MS；後面的項目排在第一項之後，不用再等。
function Server.duration(player, n, i)
    local it = intentFor(player, n, i)
    if not it then return 1 end
    local ticks = 1
    if not player:isTimedActionInstant() then
        local entry = Entry.resolve(it.e)
        ticks = Entry.duration(entry and entry.kind, player, it.e, it.c[i])
    end
    local waitMs = i == 1 and it.wake + WAKE_MS - now() or 0
    if waitMs > 0 then ticks = math.max(ticks, math.ceil(waitMs / 20)) end -- 伺服器每 tick 20 ms（NetTimedAction.java:77）
    return ticks
end

local function costLine(items)
    local parts = {}
    for ft, n in pairs(items) do parts[#parts + 1] = ft .. "x" .. n end
    return table.concat(parts, ",")
end

-- 照付的材料給經驗（Cost.xp，退料率照蓋的人現在的技能等級）。addXp 和原版建造一樣（ISBuildUtil.lua:107,232）套經驗倍率
-- （沒有加成的技能 ×0.25 等，IsoGameCharacter.java:17785-17849）；伺服器上加在連線玩家自己身上，並更新防作弊的經驗基準，
-- 一次拖曳很多項也不會被當成經驗漲太快（LuaManager.java:11845-11857、GameServer.java:1884-1891、AntiCheatXPUpdate.java）。
local function giveXp(player, costs)
    local parts = {}
    for perk, xp in pairs(Cost.xp(costs, player)) do
        addXp(player, Perks.FromString(perk), xp)
        parts[#parts + 1] = perk .. "+" .. xp
    end
    return table.concat(parts, ",")
end

-- ---------------------------------------------------------------- 移除與退料（拆除、原地替換共用）
local DIRT = Place.DIRT -- 原版拆掉 z ≤ 0 的地板換成泥土（ISDismantleAction.lua:82-88）

-- 每項退 1..v 件（原版 ISDismantleAction、ISThumpableSpriteProps 同一算法，ISDismantleAction.lua:69-72）
local function rollInto(into, mats)
    for ft, v in pairs(mats) do
        local c = math.floor(tonumber(v) or 0)
        if c >= 1 then into[ft] = (into[ft] or 0) + ZombRand(c) + 1 end
    end
end

-- 退的料掉在玩家腳下（屋頂這類在上一層的，拆了也拿得到）；玩家沒有格子時掉在 sq
local function drop(player, sq, refund)
    local here = player:getCurrentSquare() or sq
    for ft, c in pairs(refund) do
        for _ = 1, c do here:AddWorldInventoryItem(ft, ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0) end
    end
end

-- 移除並補地：樓梯清掉平台格的 ConnectedToStairs（Place.build 記的，同向的樓梯才能再蓋），平台照 plan.landing（清單）拆；
-- 地下室入口樓梯（Entry.digStair、z=-1）先把每片正上方 z=0 的洞補成泥土地（BasementLedger.closeHole）：那格沒有格子、
-- 一格補不了、或第一片樓梯就拆不掉，拆回已補的（照補推區域資料）、丟錯（INTERNAL）；拆掉一片以後才失敗的不拆回（洞
-- 補著，剩下的片才不會讓人掉下去）。z ≤ 0 的地板拆了換泥土（原版 ISDismantleAction.lua:82-88）；本工具挖的水面填平、換回挖之前的地面（Place.fill）；
-- 掛上去的地面覆蓋、牆面疊圖拿掉那張、清覆蓋帳本。移除時引擎丟的
-- 例外 Kahlua 只記 log、不往上丟（MethodCaller.java:34-43），pcall 看不到：每片拆完確認已經不在格子上，還在就當失敗（不退料）。
local function removeAll(kind, plan)
    if kind == "water" then
        for _, o in ipairs(plan.remove) do Place.fill(o) end
        return
    end
    local t = plan.overlay
    if t then
        -- 先改帳本再拿圖：帳本記不回剩下的那幾張（滿了）就不拆；圖拿不掉就把那一張記回去
        local at = t.sq:getX() .. "," .. t.sq:getY() .. "," .. t.sq:getZ()
        local items = Overlays.get(t.sq, t.name, t.edge)
        if not Overlays.forget(t.sq, t.name, t.edge, true) then error("overlay ledger full at " .. at) end
        if not Place.detach(t.host, t.name) then
            if items then Overlays.put(t.sq, t.name, items, t.edge) end
            error("overlay not removed at " .. at)
        end
    end
    -- 拆回已補的洞：移除時引擎的例外 pcall 看不到（同下面拆樓梯片），拆完照格子確認；還在的格子回一段字接在錯誤後面，
    -- log 查得到哪幾格的洞被補著、樓梯卻沒拆
    local added = {}
    local function unfill()
        local left = ""
        for _, a in ipairs(added) do
            a.sq:transmitRemoveItemFromSquare(a.obj, false)
            if a.sq:getObjects():contains(a.obj) then
                left = left .. " " .. a.sq:getX() .. "," .. a.sq:getY() .. "," .. a.sq:getZ()
            end
            Place.repush(a.sq, nil)
        end
        return left ~= "" and " (hole fill not undone at" .. left .. ")" or ""
    end
    if kind == "stairs" then
        for _, o in ipairs(plan.remove) do
            local s = o:getSquare()
            if s:getZ() == -1 and Entry.digStair(o:getSprite():getName()) then
                local above = getCell():getGridSquare(s:getX(), s:getY(), 0)
                if not above then
                    local left = unfill()
                    error("hole square not loaded at " .. s:getX() .. "," .. s:getY() .. ",0" .. left)
                end
                local ok, res = MinidoracatBuilder.BasementLedger.closeHole(above)
                if not ok then
                    error(tostring(res) .. unfill())
                end
                if res then added[#added + 1] = { sq = above, obj = res } end
            end
        end
    end
    local top, west, squares = nil, false, {}
    for i, o in ipairs(plan.remove) do
        local t, s = o:getSprite():getType(), o:getSquare()
        squares[i] = s
        if t == IsoObjectType.stairsTW or t == IsoObjectType.stairsTN then top, west = s, Rules.westStairs(t) end
        s:transmitRemoveItemFromSquare(o, false) -- 只拆這一片：多格的一組已經逐片列進 plan
        if s:getObjects():contains(o) then
            local left = i == 1 and unfill() or ""
            error("not removed at " .. s:getX() .. "," .. s:getY() .. "," .. s:getZ() .. left)
        end
        Place.repush(s, kind, o) -- 區域資料補推（Place.repush）
    end
    if top then
        local lsq = getCell():getGridSquare(top:getX() - (west and 1 or 0), top:getY() - (west and 0 or 1), top:getZ() + 1)
        if lsq then lsq:getModData()["ConnectedToStairs" .. tostring(not west)] = nil end
    end
    for _, l in ipairs(plan.landing or {}) do
        local s = l:getSquare()
        s:transmitRemoveItemFromSquare(l, false)
        Place.repush(s, kind)
    end
    if kind == "floor" then
        for _, s in ipairs(squares) do
            if s:getZ() <= 0 and not s:getFloor() then
                Place.clearFloor(s)
                s:addFloor(DIRT)
            end
        end
    end
end

-- 原地替換：新的蓋好後移除舊的那件。地板的舊片 Place.clearFloor 蓋新的時已經拆了：已不在格子上的片略過。
local function removeOld(rep)
    local left = {}
    for _, o in ipairs(rep.plan.remove) do
        local s = o:getSquare()
        if s and s:getObjects():contains(o) then left[#left + 1] = o end
    end
    removeAll(rep.kind, { remove = left })
end

-- 替換失敗、新的已收回時：舊的不在格子上了（地板蓋新的時被 Place.clearFloor 拆掉）就照原圖、原退料表蓋回去。
-- had＝移除前複製的退料表（移除時 Place.onAboutToBeRemoved 會清掉物件上那一份）。回 true＝舊的在格子上（本來就在或蓋回了）；
-- 蓋回也出錯時收回蓋到一半的、回 false，呼叫端把 had 整份退給玩家（材料不會跟著舊的一起不見）
local function restoreOld(rep, sq, spr, had)
    if sq:getObjects():contains(rep.obj) then return true end
    local back = {}
    local c = { sq = sq, spr = spr, cost = { items = had, fee = {} }, restore = rep }
    local ok, err = pcall(Place.build, rep.kind, { c }, back)
    if ok then return true end
    print(LOG .. "replace restore failed e=" .. spr:getName() .. ": " .. tostring(err))
    Place.undo(back)
    return false
end

-- 整份退料（不擲 1..v）：替換失敗、東西蓋不回去或掛不回去時，材料不跟著不見
local function whole(t)
    local out = {}
    for ft, v in pairs(t or {}) do
        local c = math.floor(tonumber(v) or 0)
        if c >= 1 then out[ft] = c end
    end
    return out
end

-- 換一樓地板、原地換牆時，舊的那件上本工具掛的圖（換之前 Overlays.at 記下的，saved＝{ { e＝邊（地板是 nil）, list＝{ [圖名]
-- = 退料表 } }, ... }）：舊地板移除時帳本跟著清（Overlays.drop）；舊牆移除時新牆已插在它前面、不是宿主，帳本留著由這裡覆寫。
-- 換好、或失敗後蓋回舊的之後，照記下的圖與退料表掛回現在那一件（Place.host）；掛不回去（那一件沒了、出錯）就整份退、
-- 帳本清掉
local function rehang(player, sq, saved)
    for _, s in ipairs(saved or {}) do
        for name, items in pairs(s.list or {}) do
            local t = Dismantle.hung(sq, name)
            if t then
                -- 圖還掛著（舊的沒移掉）：引擎先發移除事件才移除，帳本可能已被 drop 清掉，照記下的補回
                if not Overlays.get(sq, name, t.edge) then Overlays.put(sq, name, items, t.edge) end
            else
                local spr = Entry.sprite(name)
                local rec = {}
                local ok = spr ~= nil and pcall(Place.attach, sq, spr, items, rec, s.e)
                if not ok then
                    Place.undo(rec) -- 掛到一半的拿掉，免得圖還在又退料
                    Overlays.forget(sq, name, s.e) -- 照理 Overlays.drop 已清；沒清到也不留一筆退料給掛不上的圖
                    drop(player, sq, whole(items))
                    print(LOG .. "REPLACE OVERLAY LOST user=" .. who(player) .. " e=" .. name .. " refund=" .. costLine(whole(items)))
                end
            end
        end
    end
end

-- sq 記下的地面覆蓋裡、現在還掛著的地毯（Place.isRug：名稱 floors_rugs 或 MoveType=FloorRug）。鏟地、火燒拿掉圖但帳本還在的
-- 殘帳不帶：不然換一塊地板就把燒掉的地毯免費掛回來
local function rugsOf(sq, saved)
    local out = {}
    for name, items in pairs(saved) do
        local spr = Entry.sprite(name)
        if spr and Place.isRug(name, spr:getProperties()) and Dismantle.hung(sq, name) then out[name] = items end
    end
    return out
end

-- 換牆前記下的那條邊帳本（list）裡，圖已經不在舊牆（host）上的是殘帳（原版清除塗鴉、污垢只拿掉附加圖，不發移除事件）：
-- 當場清掉，不跟著換到新牆。圖塊已經不在的（拿掉了圖塊 MOD）照換地板的做法留著：掛不回去時整份退
local function hungOn(sq, list, host, edge)
    for name in pairs(list or {}) do
        if Entry.sprite(name) and not Place.attachedAt(host, name) then
            list[name] = nil
            Overlays.forget(sq, name, edge)
        end
    end
    return list
end

-- 替換的經驗只照補的料給（舊的料拿回來再用，不算新付的）：新的那格成本複製一份，items 換成 pay；電器費不超過補的件數
local function paidCost(c, pay)
    local fee = {}
    for ft, f in pairs(c.fee or {}) do fee[ft] = math.min(f, pay[ft] or 0) end
    return { items = pay, tools = c.tools, perkOf = c.perkOf, chanceOf = c.chanceOf, fee = fee, back = c.back,
        uniform = c.uniform }
end

-- 這一項做完了：記成做過，全部做完就清掉請求
local function finish(player, it, i)
    it.done[i] = true
    it.left = it.left - 1
    it.exp = now() + INTENT_TTL_MS
    if it.left <= 0 then Server.intents[keyOf(player)] = nil end
end

local fillDone -- 回填（Entry.DIG_FILL）的收尾；定義在 keepLanding 之後

-- MinidoracatBuilderPlaceAction:complete()。回 true＝放好或跳過；false＝MP 客戶端收到 Reject 並清掉後面的動作，原因另外推
-- （單機不看回傳值，由 Client 收到 refused 時清佇列）。
-- 順序：身分 → 目錄重算 → 距離（座標）→ 補格子 → 安全屋 → 可放置 → 技能（硬核）→ 材料規劃 → 放置 → 扣料 → 收尾
-- （技能是本 MOD 加的）。
-- 原地替換（Check.item 的 info.replace，設計稿）：只補新的比舊的多的料（Check.net 的 pay），多的照拆除每項退
-- 1..v（back）；工具要新舊兩件的聯集。先蓋新的、再移除舊的；任一步失敗就收回新的、舊的不在了就蓋回，不扣料、不退料
-- （蓋回也失敗時舊的退料表整份退）。舊的一樓地板查不到帳本時照一般蓋。新的耐久照舊的剩下的比例。
-- 建造作弊照一般建造：不扣、不退，新的退料表記空。經驗只照 pay 給。
function Server.complete(player, n, i)
    local it = intentFor(player, n, i)
    if not it then
        -- MP 不回覆；單機是本機玩家自己的佇列（例：請求放太久過期），回 refused 讓客戶端清掉後面的動作
        if not isServer() then return Server.refuse(player, n, i, "NO_INTENT") end
        quietLog(player, "REFUSE n=" .. tostring(n) .. " code=NO_INTENT")
        return false
    end
    local why = notAllowed(player, it.e)
    if why then return Server.refuse(player, n, i, why) end
    -- 目錄重算、距離、補格子、安全屋、可放置（和客戶端預覽同一份）
    local a = it.c[i]
    local code, extra, info = Check.item(player, it.e, a[4], a,
        it.o == 2 and (it.t and ONTOP_NEED or ONTOP) or it.o and OVERLAP or nil)
    -- 手拖的一片地板：這格的舊地板不拆、不扣料，記成做過；回 true，引擎才不會清掉後面的動作
    if code == "OCCUPIED" and it.s then
        print(LOG .. "SKIP user=" .. who(player) .. " n=" .. n .. " i=" .. i .. " code=" .. code .. " at=" .. a[1] .. ","
            .. a[2] .. "," .. a[3])
        finish(player, it, i)
        Server.send(player, "skipped", { n = n, i = i })
        return true
    end
    if code then return Server.refuse(player, n, i, code, extra) end
    local entry, spr, cells, costs, total = info.entry, info.spr, info.cells, info.costs, info.total
    local rep = info.replace
    local pay, back, tools, had = total.items, nil, total.tools, nil
    if rep and not rep.had and entry.kind == "floor" then
        -- 舊地板查不到退料表（一樓地板帳本對不上）：照改版前蓋新地板（Place.clearFloor 拆掉舊片、不退料），不卡在拆也拆不掉、
        -- 換也換不了
        rep = nil
    end
    if rep then
        -- 舊的那件查不到退料表（Place.refundOf 回 nil）：不換，同拆除的 NOT_OURS
        if not rep.had then return Server.refuse(player, n, i, "NOT_OURS", { x = a[1], y = a[2], z = a[3] }) end
        pay, back = Check.net(total.items, rep.had)
        tools = Cost.sum({ total, { items = {}, tools = Dismantle.tools(rep.kind, rep.plan) } }).tools
        had = {}
        for ft, v in pairs(rep.had) do had[ft] = tonumber(v) or 0 end
    end
    local plan
    if not Materials.cheat(player) then -- 多人只認 isBuildCheat（要 UseBuildCheat 能力）；單機另認原版 ISBuildMenu.cheat
        local missing, mtools
        -- 耗材（硬核「原版材料」）不在舊的退料表裡，替換時照樣整份付
        plan, missing, mtools = Materials.plan(player, { items = pay, tools = tools, uses = total.uses, strict = total.strict })
        if not plan then
            return Server.refuse(player, n, i, missing and "NO_MATERIAL" or "NO_TOOL", { need = missing, tools = mtools })
        end
    else
        -- 沒付料：退料表、燈的帳本都記空的（原版作弊蓋的也沒有退料表，ISBuildUtil.lua:125-129），拆了不退
        for _, c in ipairs(cells) do c.cost = { items = {}, fee = {} } end
    end
    if it.e == Entry.DIG_FILL then return fillDone(player, n, i, it, a, cells, plan) end
    local oldSq, oldSpr = rep and cells[1].sq, rep and rep.obj:getSprite()
    if rep and instanceof(rep.obj, "IsoThumpable") and rep.obj:getMaxHealth() > 0 then
        rep.hp, rep.maxHp = rep.obj:getHealth(), rep.obj:getMaxHealth()
        cells[1].wear = math.min(1, rep.hp / rep.maxHp)
    end
    -- 換一樓地板：每格舊地板上本工具掛的地面覆蓋先記下來（換好或蓋回舊的之後掛回去，rehang）。舊地板不是本工具的（不算替換）
    -- 時只記地毯：地毯照原版鋪在地板上面，換地板不跟著消失；標線、污漬這類照舊跟著舊地板消失（多格的每格各記）。
    -- 原地換牆這類：舊的那件是哪條邊的牆（Place.wallAt），那條邊本工具掛的牆面疊圖照樣記下來、掛回新的
    local saved = {}
    if Overlays then
        for j, c in ipairs(cells) do
            local s = entry.kind == "floor" and Overlays.at(c.sq, nil) or nil
            if s and not rep then s = rugsOf(c.sq, s) end
            saved[j] = { { list = s } }
        end
        for _, e in ipairs(rep and Place.EDGES or {}) do
            if Place.wallAt(oldSq, e) == rep.obj then
                saved[1][#saved[1] + 1] = { e = e, list = hungOn(oldSq, Overlays.at(oldSq, e), rep.obj, e) }
            end
        end
        -- 地下的牆邊（Place.clearDirt 會拆掉那條邊的土牆、西北角那件換成另一邊的單邊牆）：拆之前兩條邊上本工具的牆面疊圖
        -- 照樣記下來，蓋好後掛到那條邊現在的牆上，掛不回去就退料
        for j, c in ipairs(Entry.EDGE[entry.kind] and not rep and cells or {}) do
            for _, e in ipairs(c.sq:getZ() < 0 and { "N", "W" } or {}) do
                local host = Place.wallAt(c.sq, e)
                if host then saved[j][#saved[j] + 1] = { e = e, list = hungOn(c.sq, Overlays.at(c.sq, e), host, e) } end
            end
        end
    end
    local placed = {}
    local ok, err = pcall(Place.build, entry.kind, cells, placed, player)
    if ok and rep then ok, err = pcall(removeOld, rep) end
    -- 地下室 MOD 外邊的土牆（Place.check 放行了才蓋得到這裡）：拆不掉就和蓋到一半出錯一樣撤回、不扣料
    if ok then ok, err = pcall(Place.clearDirt, entry.kind, cells) end
    -- 扣料前重驗 plan 找到的材料還在原處（放的過程會拆掉被替換的那件、清掉土牆）：不在就整項撤回、回缺料
    local gone = ok and plan ~= nil and not Materials.held(plan)
    if gone then ok, err = false, "materials moved" end
    -- 挖地下室：新挖的格數（磨鏟子用）要在記進集合之前數；帳本記不進去照蓋到一半出錯撤回（commit 自己拿掉寫了一半的）。
    -- 新挖的座標另收成 got＝{ x1, y1, x2, y2, ... }（z 都是 -1）隨 placed 回傳：客戶端「收回剛挖的」只照這份填，
    -- 不照游標送出那一刻的預覽（送出到完成之間入口範圍被挖通時，新開入口會變成加開入口，一格都沒挖）
    local dug, got, holes, partial = 0, {}, nil, nil
    if ok and entry.kind == "dig" then
        local Basement = MinidoracatBuilder.Basement
        for _, c in ipairs(cells) do
            if c.role ~= "hole" and c.role ~= "platform" and not Basement.has(c.x, c.y, c.z) then
                dug = dug + 1
                got[#got + 1] = c.x
                got[#got + 1] = c.y
            end
        end
        ok, holes, partial = pcall(MinidoracatBuilder.BasementLedger.commit, player, cells, a)
        if not ok then err = holes end
    end
    if not ok then
        Place.undo(placed)
        if rep and not restoreOld(rep, oldSq, oldSpr, had) then
            -- 舊的蓋不回去：舊的退料表整份退（不擲 1..v），不扣新的料
            local all = whole(had)
            drop(player, oldSq, all)
            print(LOG .. "REPLACE RESTORE FAIL user=" .. who(player) .. " old=" .. oldSpr:getName() .. " at=" .. a[1] .. ","
                .. a[2] .. "," .. a[3] .. " refund=" .. costLine(all))
        end
        for j, c in ipairs(cells) do rehang(player, c.sq, saved[j]) end -- 替換只有單格，舊的就在 cells[1]
        print(LOG .. (rep and "replace" or "build") .. " failed e=" .. it.e .. ": " .. tostring(err))
        if gone then
            local _, miss, mt = Materials.plan(player, { items = pay, tools = tools, uses = total.uses, strict = total.strict })
            return Server.refuse(player, n, i, "NO_MATERIAL", { need = miss or {}, tools = mt })
        end
        return Server.refuse(player, n, i, "INTERNAL")
    end
    for j, c in ipairs(cells) do rehang(player, c.sq, saved[j]) end
    local refund = {}
    if rep and plan then rollInto(refund, back) end
    -- 開洞拆掉的本工具地板：照拆除退 1..v（作弊挖的也退，同拆除）
    for _, h in ipairs(entry.kind == "dig" and holes or {}) do rollInto(refund, h) end
    local xp = ""
    if plan then
        Materials.consume(player, plan)
        if plan.nearby then
            print(LOG .. "BOX TAKE user=" .. who(player) .. " id=" .. tostring(player:getOnlineID()) .. " e=" .. spr:getName()
                .. " from=" .. Materials.boxLine(plan))
        end
        xp = giveXp(player, rep and { paidCost(costs[1], pay) } or costs)
        if entry.kind == "dig" then Materials.wear(player, "DIG_GRAVE", math.max(1, dug)) end
        -- Quests & Achievements（選用，不寫 require）：付料的新建算 1 個建造；沒扣到任何東西（倍率 0）、原地替換不算，
        -- 建造作弊沒有 plan 進不來（服主 2026-11-15）。出錯不影響這一項已經蓋好。built 回 true，或 false＋錯誤碼
        -- （印一行），或單獨的 false（超過每分鐘上限、玩家還沒有 Quest 帳號：預期內，不印）
        local quest = MinidoracatQuest and MinidoracatQuest.v1
        if quest and type(quest.built) == "function" and not rep
            and #plan.take + #plan.ground + #plan.boxes + #plan.uses > 0 then
            local qok, counted, code = pcall(quest.built, player)
            if not qok then
                print(LOG .. "quest built failed: " .. tostring(counted))
            elseif counted == false and code ~= nil then
                print(LOG .. "quest built refused: " .. tostring(code))
            end
        end
    end
    drop(player, cells[1].sq, refund)
    Place.settle(cells)
    if entry.kind == "light" then -- 開關自動接線、燈接進房間裡的線路（第六階段）；出錯不影響這一項已經蓋好
        local cok, cerr = pcall(MinidoracatBuilder.Circuits.placed, player, placed)
        if not cok then
            print(LOG .. "circuit auto-wire failed: " .. tostring(cerr))
            MinidoracatBuilder.Circuits.send(player, { auto = "switch", code = "INTERNAL", who = player:getOnlineID() })
        end
    end
    local over = false -- 照同格放置或放到檯面上放的（Place.check 的第三個回傳值）：log 記下來（over=1／2），事後查得到
    for _, c in ipairs(cells) do over = over or c.over == true end
    -- 有限水放的是本 MOD 的水井圖（Place.wellName，同一 tick 重算的就是剛放的那張）：log 記 put=，placed 回報 t＝那張圖
    -- （Queue 收回剛蓋的照它找）
    local put = Place.wellName(entry.kind, spr:getName())
    if put == spr:getName() then put = nil end
    local head = LOG .. (rep and "REPLACE" or "BUILD") .. " user=" .. who(player) .. " id=" .. tostring(player:getOnlineID())
        .. " e=" .. spr:getName() .. (put and " put=" .. put or "") .. (rep and " old=" .. oldSpr:getName() or "")
        .. " kind=" .. entry.kind
        .. " at=" .. a[1] .. "," .. a[2] .. "," .. a[3] .. (a[5] and " w=" .. a[5] or "")
        .. (over and (" over=" .. (it.o == 2 and 2 or 1)) or "")
    local used = plan and costLine(total.uses) or ""
    used = used ~= "" and " uses=" .. used or ""
    if rep then
        print(head .. " pay=" .. (plan and costLine(pay) or "free") .. used .. " back=" .. costLine(refund) .. " xp=" .. xp)
    else
        -- 挖入口拆掉的洞上地板退料（drop 掉在玩家腳下）也記一筆，事後查得到
        local back = costLine(refund)
        back = back ~= "" and " back=" .. back or ""
        print(head .. " cost=" .. (plan and costLine(total.items) or "free") .. used .. back .. " xp=" .. xp)
    end
    finish(player, it, i)
    -- partial：地下室這次有一步沒做完（BasementLedger.commit 已記 log），客戶端提示蓋的人；dug：這次新挖的地下格子（見上）
    Server.send(player, "placed", { n = n, i = i, replaced = rep and true or nil, partial = partial or nil,
        dug = got[1] and got or nil, t = put })
    return true
end

-- ---------------------------------------------------------------- 拆除（第五階段；一區拆除起一次一張清單）
-- 身分照建造：客戶端先送 dismantle 請求，列出要拆的每一件（照拆的順序），動作只帶 nonce 與第幾件，完成時照這位玩家
-- 自己的請求做。每人只留一筆；每件只輪一次，拆不了的跳過（回 true，引擎不清後面的動作），這個人整個不能拆時才停。
Server.unbuilds = {}

-- 這個人整個不能拆（OFF、NOT_ALLOWED、STATE、NO_INTENT）或請求本身被拒（i＝0）
local function dismantleRefused(player, n, i, repair, code, ...)
    local extra = ...
    print(LOG .. (repair and "REPAIR" or "UNBUILD") .. " REFUSE user=" .. who(player) .. " n=" .. tostring(n)
        .. " i=" .. tostring(i) .. " code=" .. code)
    local args = { n = n, i = i, code = code }
    for k, v in pairs(extra or {}) do args[k] = v end
    Server.send(player, "dismantleRefused", args)
    return false
end

-- 客戶端請求：{ n = nonce, t = { x1, y1, z1, "名稱1", x2, ... }（照拆的順序，攤平；名稱＝那件的 sprite 名稱）,
-- r = { [i] = "s" | "h" }（選填平行陣列：原版拆解／大鎚，省略為本工具拆）}，最多 MaxCellsPerDrag 件（和建造同一個上限）。
-- 收下回 true；被拒回 false（原因已推給玩家）；洗包回 nil。
-- 能不能拆在動作完成時才查（玩家要先走過去，建造作弊不走），這裡只驗格式與大概的距離（和建造請求同一個範圍，Check.inReach）。
function Server.dismantleIntent(player, args, ...)
    local repair = ... -- 只由指令名稱決定。舊版伺服器會忽略 repair，不會當作拆除。
    if type(args) ~= "table" then return end
    local n = int(args.n, 1, 2147483647)
    if not n then return end
    local k = keyOf(player)
    if not rateOk(k) then return end
    sweep(now(), Server.unbuilds)
    local why = notAllowed(player)
    if why then return dismantleRefused(player, n, 0, repair, why) end
    local t, r = args.t, args.r
    if type(t) ~= "table" or (r ~= nil and (repair or type(r) ~= "table")) then
        return dismantleRefused(player, n, 0, repair, "BAD_REQUEST")
    end
    local maxItems = setting("MaxCellsPerDrag", 32)
    local list = {}
    for i = 1, maxItems * 4 + 1, 4 do
        if t[i] == nil then break end
        local x, y, z, e = int(t[i], 0, 1000000), int(t[i + 1], 0, 1000000), int(t[i + 2], -32, 31), t[i + 3]
        if not (x and y and z) or type(e) ~= "string" or #e > 128 or e:find("%c") or #list >= maxItems then
            return dismantleRefused(player, n, 0, repair, "BAD_REQUEST")
        end
        if not Check.inReach(player, x, y, z) then
            return dismantleRefused(player, n, 0, repair, "TOO_FAR", { x = x, y = y, z = z })
        end
        list[#list + 1] = { x, y, z, e, nil }
    end
    if #list == 0 then return dismantleRefused(player, n, 0, repair, "BAD_REQUEST") end
    if r ~= nil then
        for rk, rv in pairs(r) do
            local ri = type(rk) == "number" and int(rk, 1, #list) or nil
            if not ri or (rv ~= "s" and rv ~= "h") then
                return dismantleRefused(player, n, 0, repair, "BAD_REQUEST")
            end
            list[ri][5] = rv
        end
    end
    -- 原版路線收下時就綁定格上那一件（第 6 欄；同格同名的各綁不同件）：輪到時只拆這件，被搬走或換成同款的另一件就不拆。
    -- 格子載入了卻找不到的記成要回的碼（"GONE"／"CHANGED"），輪到時不照圖名另找（免得拆到之後放回的同款）。
    -- 只有格子沒載入的留空，輪到時照座標與圖名找
    local bound = {}
    for _, a in ipairs(list) do
        local sq = (repair or a[5]) and getCell():getGridSquare(a[1], a[2], a[3])
        if repair then
            local objects = sq and sq:getObjects()
            for j = 0, (objects and objects:size() or 0) - 1 do
                local obj = objects:get(j)
                local kind = not bound[obj] and obj:getName() == a[4] and MinidoracatBuilder.Repair.kindOf(obj)
                if kind then
                    a[6], a[7], bound[obj] = obj, kind, true
                    break
                end
            end
        elseif sq then
            local obj, sameName = Dismantle.findVanilla(sq, a[4], a[5], bound)
            if obj then
                bound[obj] = true
                a[6] = obj
            else
                a[6] = sameName and "CHANGED" or "GONE"
            end
        end
    end
    -- 角落牆第二面（Area.scan 展開；收下時還沒有那張圖）：配給前面同格、兩面都能砸、CornerWestWall 是這張圖的角落牆，
    -- 每座只配一項（角落牆記在第 7 欄）。第二面先照舊記碼，砸完北面才綁到原版換上的那件（Server.dismantle）
    local paired = {}
    for i, a in ipairs(list) do
        if a[5] == "h" and type(a[6]) == "string" then
            for j = i - 1, 1, -1 do
                local b = list[j]
                local o = b[6]
                local p = not paired[j] and type(o) ~= "string" and o and b[5] == "h" and b[1] == a[1] and b[2] == a[2]
                    and b[3] == a[3] and o:getSprite() and o:getSprite():getProperties()
                if p and p:has("CornerNorthWall") and p:get("CornerWestWall") == a[4] then
                    local n, w = Dismantle.cornerSides(o)
                    if n and w then
                        paired[j] = true
                        b[7] = i
                        break
                    end
                end
            end
        end
    end
    local ttl = INTENT_TTL_MS * maxItems
    Server.unbuilds[k] = { player = player, n = n, list = list, done = {}, left = #list, ttl = ttl, exp = now() + ttl, repair = repair }
    Server.send(player, "dismantleAccepted", { n = n })
    return true
end

-- 這位玩家、這個 nonce、還沒輪過的第 i 件；不符回 nil。過期的順手刪掉。
local function unbuildFor(player, n, i)
    local k = keyOf(player)
    local it = Server.unbuilds[k]
    if not it then return nil end
    if it.exp < now() then
        Server.unbuilds[k] = nil
        return nil
    end
    if it.n ~= n or it.player ~= player or not it.list[i] or it.done[i] then return nil end
    return it
end

-- 拆除動作的施工時間：本工具照同一種類（Entry.duration）；原版拆解新建原版動作讀 getDuration()；大鎚只看角色。
-- 找不到請求或那一件回 1（大鎚沒綁的件照角色算：沒載入的格）
function Server.dismantleDuration(player, n, i)
    local it = unbuildFor(player, n, i)
    if not it or player:isTimedActionInstant() then return 1 end
    local a = it.list[i]
    local sq = getCell():getGridSquare(a[1], a[2], a[3])
    -- 修理或原版拆除綁的那件已經不在：輪到時回碼，不必空等一段。
    if (it.repair or a[5]) and (type(a[6]) == "string" or (a[6] and not (sq and sq:getObjects():contains(a[6])))) then return 1 end
    if it.repair then
        local kind = a[7] -- 施工中損傷可能改變，完成時重驗。
        return kind and Entry.duration(kind, player) or 1
    end
    if a[5] == "h" then
        -- 原版大鎚的時間只看角色（ISDestroyStuffAction:getDuration）
        local ok, ticks = pcall(ISDestroyStuffAction.getDuration, { character = player })
        return (ok and type(ticks) == "number" and ticks >= 1) and ticks or 1
    end
    if a[5] then
        local obj = a[6] or (sq and Dismantle.findVanilla(sq, a[4], a[5]))
        if not obj then return 1 end
        local ok, ticks = pcall(function() return ISMoveablesAction:new(player, sq, "scrap", nil, obj, nil, nil, nil):getDuration() end)
        return (ok and type(ticks) == "number" and ticks >= 1) and ticks or 1
    end
    local obj, kind
    if sq then obj, kind = Dismantle.find(sq, a[4]) end -- 兩個回傳值都要：不寫成 sq and f()
    if not obj then
        local t = sq and Dismantle.hung(sq, a[4])
        kind = t and t.kind or nil
    end
    if not kind then return 1 end
    return Entry.duration(kind, player, a[4])
end

-- 樓梯、坡道平台留著的情況：不是本 MOD 補的（帳本沒記：蓋的時候那格原本就有地板）、上面還有別的東西（同一格別的物件，或掛在
-- 它上面的地面覆蓋：拆平台時覆蓋跟著消失、不退料，Overlays.drop）、或沒有 BUILD 權限。
-- 平台不退料，留著只是一塊地板；安全屋照預覽查（只決定留不留，不推通知、不寫稽核）。
local function keepLanding(player, l)
    local s, hung = l:getSquare(), l:getAttachedAnimSprite()
    return not (s and Ledger.get(l)) or s:getObjects():size() > 1 or (hung ~= nil and hung:size() > 0)
        or Check.safehouse(player, { x = s:getX(), y = s:getY(), z = s:getZ(), sq = s }, true, "dismantle") ~= nil
end

-- 拆一件：拆那格上 sprite 名稱相同、本工具拆得到的那件（Dismantle.find；坡道片照圖與位置找，不看記號）；格上沒有那件物件時，
-- 找那格掛著的那張地面覆蓋或牆面疊圖（Dismantle.hung，不看記號）。物件由伺服器自己找（不傳物件：物件索引兩端的順序可能不同），
-- 能不能拆照 Dismantle.check 重查。
-- 退料表先讀完再移除（移除前 Place.onAboutToBeRemoved 清掉退料表、帳本清掉燈與家電）：同一件被兩個動作拆時，後到的
-- 找不到物件（GONE），不會再退。燈、家電與平台只認帳本；掛上去的圖只認覆蓋帳本（Overlays）；其他照 Place.refundOf
-- （一樓以下的地板在地板帳本，坡道在頭片那格那一筆）。查不到退料表的不拆（NOT_OURS，平台留著）；坡道殘組
-- （plan.partial）照樣要查得到那一筆，但不退料。移除出錯時不退料（只會少，不會多）。不給經驗。
-- 拆好回 nil, nil, refund, kind, 片數；拆不了回 code, extra。
local function unbuildOne(player, x, y, z, name)
    local at = { x = x, y = y, z = z }
    local sq = getCell():getGridSquare(x, y, z)
    if not sq then return "NOT_LOADED", at end
    local obj, kind = Dismantle.find(sq, name)
    local plan
    if obj then
        plan = Dismantle.plan(obj, kind)
    else
        local t = Dismantle.hung(sq, name)
        if not t then return "GONE", at end
        kind, plan = t.kind, Dismantle.overlayPlan(t)
    end
    local code, extra = Dismantle.check(player, kind, plan)
    if code then return code, extra end
    local refund = {}
    if plan.overlay then
        local mats = Overlays.get(sq, name, plan.overlay.edge)
        if not mats then return "NOT_OURS", at end
        rollInto(refund, mats)
    end
    for _, o in ipairs(plan.refund) do
        local mats = Place.refundOf(o)
        if not mats then return "NOT_OURS", at end
        if not plan.partial then rollInto(refund, mats) end
    end
    if plan.landing then
        local list = {}
        for _, l in ipairs(plan.landing) do
            if not keepLanding(player, l) then list[#list + 1] = l end
        end
        plan.landing = list[1] and list or nil
    end
    local ok, err = pcall(removeAll, kind, plan)
    if not ok then
        print(LOG .. "dismantle failed e=" .. name .. ": " .. tostring(err))
        return "INTERNAL", at
    end
    drop(player, sq, refund)
    return nil, nil, refund, kind, #plan.remove
end

-- 原版動作由伺服器查過後才做：不歸本工具拆的物件逐件把關（載入、路線相符、距離與可及性、安全屋權限、原版條件與工具），
-- 通過後建原版動作呼叫 complete()。由 Server.dismantle 包 pcall 呼叫。
local function vanillaNearCells(obj, x, y, z)
    local out = {}
    if obj.getSpriteGridObjectsIncludingSelf then
        local grid = obj:getSpriteGridObjectsIncludingSelf(ArrayList.new())
        for i = 0, (grid and grid:size() or 0) - 1 do
            local o = grid:get(i)
            local osq = (o == obj or obj:isConnectedSpriteGridObject(o)) and o:getSquare() or nil
            if osq then out[#out + 1] = { x = osq:getX(), y = osq:getY(), z = osq:getZ() } end
        end
    end
    if not out[1] then out[1] = { x = x, y = y, z = z } end
    return out
end

-- bound：收下時綁定的那一件（dismantleIntent 的第 6 欄）；有就只認它，不在格上、圖或路線變了回 GONE／CHANGED。
-- 收下時就找不到的是碼字串，照回；nil（沒載入）照座標與圖名找
local function vanillaOne(player, x, y, z, name, route, bound)
    local at = { x = x, y = y, z = z }
    if type(bound) == "string" then return bound, at end
    local sq = getCell():getGridSquare(x, y, z)
    if not sq then return "NOT_LOADED", at end
    local obj, sameName
    if bound then
        local spr = sq:getObjects():contains(bound) and bound:getSprite()
        if not (spr and spr:getName() == name) then return "GONE", at end
        if Dismantle.vanilla(bound) ~= route then return "CHANGED", at end
        obj = bound
    else
        obj, sameName = Dismantle.findVanilla(sq, name, route)
        if not obj then return sameName and "CHANGED" or "GONE", at end
    end
    -- 安全屋照原版動作會一起移除的每一件查（Dismantle.vanillaGroup），每件所在格與格邊另一側；
    -- 整組查不全時不動手：原版動作在查到整組之前就會先退料或倒出容器
    local group, failed = Dismantle.vanillaGroup(obj, route)
    if failed then
        print(LOG .. "dismantle vanilla group query failed e=" .. name .. ": " .. failed)
        return "INTERNAL", at
    end
    local isEdge = false
    for _, o in ipairs(group) do
        local cells, edge = Dismantle.edgeSquares(o)
        isEdge = isEdge or (o == obj and edge)
        for _, c in ipairs(cells) do
            local sh = Check.safehouse(player, c, false, "dismantle", route == "s" and "MOVE" or "BUILD")
            if sh then return sh, { x = c.x, y = c.y, z = c.z } end
        end
    end
    local nearCode, nearExtra = Check.near(player, vanillaNearCells(obj, x, y, z), isEdge, false)
    if nearCode then return nearCode, nearExtra end
    if route == "s" then
        local props = ISMoveableSpriteProps and ISMoveableSpriteProps.fromObject(obj)
        if not props then return "SCRAP", at end
        local res = props:canScrapObject(player)
        if not res.canScrap then
            if res.containerFull then return "NOT_EMPTY", at end
            if res.haveTool == false or res.haveTool2 == false then
                return "NO_TOOL", { x = x, y = y, z = z, tools = Dismantle.missingScrapTools(player, props, res) }
            end
            return "SCRAP", at
        end
        if props.scrapThumpable then
            if not obj:isObjectNoContainerOrEmpty() then return "NOT_EMPTY", at end
            local movCheat = (ISMoveableDefinitions and ISMoveableDefinitions.cheat)
                or (player.isMovablesCheat and player:isMovablesCheat())
            if not movCheat then
                local miss = Materials.missingTools(player, { "SAW", "SCREWDRIVER" })
                if miss then return "NO_TOOL", { x = x, y = y, z = z, tools = miss } end
            end
        end
        local act = ISMoveablesAction:new(player, sq, "scrap", nil, obj, nil, nil, nil)
        if act:complete() == false then return "PERM_DENIED", at end
        -- 原版拆解不回報有沒有真的拆（ISMoveablesAction:complete 一律回 true）：物件還在、圖也沒換（一樓地板換成泥土）就是沒拆
        if sq:getObjects():contains(obj) and obj:getSprite() and obj:getSprite():getName() == name then return "SCRAP", at end
        return nil, nil, {}, route, 1
    end
    if isServer() and getServerOptions and not getServerOptions():getBoolean("AllowDestructionBySledgehammer") then
        return "SMASH_OFF", at
    end
    if getServerOptions and getServerOptions():getBoolean("SledgehammerOnlyInSafehouse") then
        local role = player.getRole and player:getRole()
        local priv = role and role:hasCapability(Capability.UseBuildCheat)
        if not priv then
            for _, o in ipairs(group) do
                local safe = SafeHouse.isSafeHouse(o:getSquare(), nil, false)
                if not (safe and safe:playerAllowed(player)) then return "SMASH_SAFEHOUSE", at end
            end
        end
    end
    -- 作弊照原版 ISDestroyStuffAction:complete 認的 isBuildCheat（單機的 ISBuildMenu.cheat 原版不認）
    if not player:isBuildCheat() and not Dismantle.isSledge(player:getPrimaryHandItem()) then
        return "NO_TOOL", { x = x, y = y, z = z, tools = { "SLEDGEHAMMER" } }
    end
    -- 角落牆先砸北面（cornerCounter 1）；地下室北面鄰虛空時改砸西面（0），同原版 ISDestroyCursor 選邊（canDestroyWall_North）。
    -- 兩面都鄰虛空的 Dismantle.smashable 已經擋掉
    local corner = nil
    if obj:getSprite():getProperties():has("CornerNorthWall") then
        corner = Dismantle.cornerSides(obj) and 1 or 0
    end
    local act = ISDestroyStuffAction:new(player, obj, corner)
    if act:complete() == false then return "TOO_FAR", at end
    if sq:getObjects():contains(obj) then return "AGAIN", at end
    return nil, nil, {}, route, 1
end

-- 回填入口：照拆除拆這一組樓梯（Dismantle.plan 收同方向的三片與平台，平台照 keepLanding 留；removeAll 先把每片正上方的洞補成
-- 泥土地）。能不能填 Basement.fillPre 查過，不查 Dismantle.check。退料表先讀（同 unbuildOne），每項退 1..v；查不到（建造作弊挖的）
-- 照拆、不退。出錯往上丟（BasementLedger.fill 還沒動帳本）：同一組有不是本 MOD 的片（plan.foreign），或要拆的片不在這次要填的
-- 格子（cells）上，動手前就丟，世界不動（不然拆到一半，或拆掉帳本沒刪的片）
local function fillStairs(player, obj, cells)
    local plan, refund = Dismantle.plan(obj, "stairs"), {}
    if plan.foreign then error("foreign stairs piece in the set") end
    local inside = {}
    for _, c in ipairs(cells) do inside[c.x .. "," .. c.y .. "," .. c.z] = true end
    for _, o in ipairs(plan.remove) do
        local sq = o:getSquare()
        local k = sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()
        if not inside[k] then error("stairs piece outside the fill at " .. k) end
    end
    local mats = Place.refundOf(plan.refund[1])
    if mats then rollInto(refund, mats) end
    if plan.landing then
        local list = {}
        for _, l in ipairs(plan.landing) do
            if not keepLanding(player, l) then list[#list + 1] = l end
        end
        plan.landing = list[1] and list or nil
    end
    removeAll("stairs", plan)
    return refund
end

-- Server.complete 的回填：不蓋東西，BasementLedger.fill 拆入口樓梯、刪帳本、拿掉格子。帳本動之前出錯回 INTERNAL、不磨鏟子；
-- 填好照格數磨鏟子（挖的時候沒收材料，填也只花時間與鏟子耐久；建造作弊不磨），入口樓梯退料掉在腳下。不給經驗
fillDone = function(player, n, i, it, a, cells, plan)
    local ok, refund = pcall(MinidoracatBuilder.BasementLedger.fill, player, cells,
        function(obj, list) return fillStairs(player, obj, list) end)
    if not ok then
        print(LOG .. "fill failed: " .. tostring(refund))
        return Server.refuse(player, n, i, "INTERNAL")
    end
    refund = refund or {}
    if plan then Materials.wear(player, "DIG_GRAVE", #cells) end
    drop(player, cells[1].sq, refund)
    local back = costLine(refund)
    print(LOG .. "FILL user=" .. who(player) .. " id=" .. tostring(player:getOnlineID()) .. " at=" .. a[1] .. "," .. a[2]
        .. "," .. a[3] .. " n=" .. #cells .. (back ~= "" and " back=" .. back or ""))
    finish(player, it, i)
    Server.send(player, "placed", { n = n, i = i })
    return true
end

-- 格上圖名是 name 的物件：{ [obj] = true }
local function namedOn(x, y, z, name)
    local sq, set = getCell():getGridSquare(x, y, z), {}
    local objs = sq and sq:getObjects()
    for j = 0, (objs and objs:size() or 0) - 1 do
        local o = objs:get(j)
        local s = o:getSprite()
        if s and s:getName() == name then set[o] = true end
    end
    return set
end

local function applyRepair(obj, max, player, plan)
    obj:setHealth(max)
    if obj:getHealth() ~= max then error("repair health not applied") end
    if plan then Materials.consume(player, plan) end
end

-- 同一筆請求只做一種事。修理綁住收件時的實體；途中有人換成同款也不能扣料去修另一件。
local function repairOne(player, a)
    local sq = getCell():getGridSquare(a[1], a[2], a[3])
    if not sq then return "NOT_LOADED" end
    local obj = a[6]
    if not obj or not sq:getObjects():contains(obj) or obj:getSquare() ~= sq or obj:getName() ~= a[4] then return "CHANGED" end
    local code, extra, cost = MinidoracatBuilder.Repair.check(player, obj, false)
    if code then return code, extra end
    local plan, paid
    if not Materials.cheat(player) then
        local missing, tools
        plan, missing, tools = Materials.plan(player, cost)
        if not plan then return missing and "NO_MATERIAL" or "NO_TOOL", { need = missing, tools = tools } end
        if not Materials.held(plan) then return "CHANGED" end
        paid = cost.items
        for key, n in pairs(cost.uses) do paid[Materials.USE .. key] = n end
    end
    -- setHealth 先改值才同步；寫入、同步或扣料失敗時不能留下補滿的耐久。
    local before, max = obj:getHealth(), obj:getMaxHealth()
    local ok, err = pcall(applyRepair, obj, max, player, plan)
    if not ok and obj:getHealth() ~= before then
        local restored, why = pcall(obj.setHealth, obj, before)
        if not restored or obj:getHealth() ~= before then
            print(LOG .. "repair rollback failed e=" .. a[4] .. ": " .. tostring(why))
        end
    end
    if plan and plan.nearby then
        -- 引擎可能在移除部分材料後報錯，失敗時記預取清單，不當成全數實扣。
        print(LOG .. "BOX TAKE user=" .. who(player) .. " id=" .. tostring(player:getOnlineID()) .. " e=" .. a[4]
            .. (ok and " from=" or " failed planned=") .. Materials.boxLine(plan))
    end
    if not ok then error(err) end
    return nil, paid, before, max
end

-- MinidoracatBuilderDismantleAction:complete()：照這位玩家的拆除請求拆第 i 件。拆好送 dismantled（帶退了什麼）；
-- 這一件拆不了送 dismantleSkipped、回 true（佇列照走，下一件照拆）；這個人整個不能拆時清掉請求、送 dismantleRefused、回 false。
function Server.dismantle(player, n, i)
    local it = unbuildFor(player, n, i)
    if not it then
        if not isServer() then return dismantleRefused(player, n, i, nil, "NO_INTENT") end
        quietLog(player, "UNBUILD REFUSE n=" .. tostring(n) .. " code=NO_INTENT")
        return false
    end
    local k = keyOf(player)
    local why = notAllowed(player)
    if why then
        Server.unbuilds[k] = nil
        return dismantleRefused(player, n, i, it.repair, why)
    end
    it.done[i] = true -- 每件只輪一次（拆好、跳過都算）
    it.left = it.left - 1
    it.exp = now() + it.ttl
    if it.left <= 0 then Server.unbuilds[k] = nil end
    local a = it.list[i]
    local x, y, z, name, route, bound = a[1], a[2], a[3], a[4], a[5], a[6]
    local code, extra, refund, kind, parts, before, max
    local verb = it.repair and "REPAIR" or "UNBUILD"
    if it.repair then
        local ok
        ok, code, extra, before, max = pcall(repairOne, player, a)
        if not ok then
            print(LOG .. "repair failed e=" .. name .. ": " .. tostring(code))
            code, extra = "INTERNAL", nil
        end
    elseif route then
        -- 配好第二面的角落牆（dismantleIntent 的第 7 欄）：原版砸北面後換上一件西面（ISDestroyStuffAction:complete；
        -- 同格附著物先移除、新物件的位置由引擎決定，不照 index 認）。砸好時格上新出現、而且只出現一件那張圖，才綁給第二面
        local nx = a[7] and it.list[a[7]]
        local before = nx and namedOn(x, y, z, nx[4])
        local ok
        ok, code, extra, refund, kind, parts = pcall(vanillaOne, player, x, y, z, name, route, bound)
        if not ok then
            print(LOG .. "dismantle vanilla failed e=" .. name .. ": " .. tostring(code))
            code, extra = "INTERNAL", { x = x, y = y, z = z }
        elseif not code and before then
            local after = namedOn(x, y, z, nx[4])
            local fresh, count = nil, 0
            for o in pairs(after) do
                if not before[o] then fresh, count = o, count + 1 end
            end
            if count == 1 then nx[6] = fresh end
        end
    else
        code, extra, refund, kind, parts = unbuildOne(player, x, y, z, name)
    end
    if code == "INTERNAL" then
        -- 移除出錯（引擎例外被吞掉，多片的可能只拆了一部分）：整批停，不再往下拆，留給玩家與管理員看
        Server.unbuilds[k] = nil
        print(LOG .. verb .. " FAIL user=" .. who(player) .. " n=" .. n .. " i=" .. i .. " e=" .. name .. " at=" .. x .. ","
            .. y .. "," .. z)
        return dismantleRefused(player, n, i, it.repair, code, extra)
    end
    if code then
        print(LOG .. verb .. " SKIP user=" .. who(player) .. " n=" .. n .. " i=" .. i .. " e=" .. name .. " code=" .. code)
        local args = { n = n, i = i, code = code, x = x, y = y, z = z }
        for key, v in pairs(extra or {}) do args[key] = v end
        Server.send(player, "dismantleSkipped", args)
        return true
    end
    if it.repair then
        print(LOG .. "REPAIR user=" .. who(player) .. " id=" .. tostring(player:getOnlineID()) .. " e=" .. name
            .. " at=" .. x .. "," .. y .. "," .. z .. " hp=" .. before .. "->" .. max .. " cost=" .. (extra and costLine(extra) or "free"))
    elseif route then
        print(LOG .. "UNBUILD VANILLA r=" .. route .. " user=" .. who(player) .. " id=" .. tostring(player:getOnlineID())
            .. " e=" .. name .. " at=" .. x .. "," .. y .. "," .. z)
    else
        print(LOG .. "UNBUILD user=" .. who(player) .. " id=" .. tostring(player:getOnlineID()) .. " e=" .. name
            .. " kind=" .. kind .. " at=" .. x .. "," .. y .. "," .. z .. " parts=" .. parts .. " refund=" .. costLine(refund))
    end
    Server.send(player, "dismantled", { n = n, i = i, x = x, y = y, z = z, e = name, refund = refund, paid = it.repair and extra or nil })
    return true
end

-- ---------------------------------------------------------------- 管理面板的「伺服器紀錄」
-- 四本帳本各幾筆、幾片、多大（Store.report）。只回筆數與大小（沒有位置、玩家或內容）；合作模式的主機在伺服器端認不出來
-- （原版靠連線的 isCoopHost 放行，PacketTypes.java:296，伺服器 Lua 讀不到；-coop 開服時主機帳號不是管理員，
-- GameServer.java:563-564、ServerWorldDatabase.java:726），所以不查權限、只限速。面板本身只有 Admin.canManage 的人開得了。
local LEDGERS_MS = 1000 -- 每人一秒最多回一次
function Server.ledgers(player)
    local k, t = keyOf(player), now()
    local u = ledgerUntil[k]
    if u and t < u and t >= u - LEDGERS_MS then return end -- 時鐘往回調不算在限速內
    ledgerUntil[k] = t + LEDGERS_MS
    local Store, ok, list = MinidoracatBuilder.Store, false, nil
    if Store and Store.report then ok, list = pcall(Store.report) end
    if not ok or type(list) ~= "table" then
        if Store then print(LOG .. "ledger report failed: " .. tostring(list)) end
        list = {}
    end
    Server.send(player, "ledgers", { list = list })
end

-- 地下室範圍（客戶端進場、走到別的大區時要）：不收任何參數，只回連線玩家自己所在大區周圍的（BasementLedger.send）。
-- 和 ledgers 一樣只限速、不查建造權限：沒權限的人也要看得到地下室的房間與土牆
local BASEMENTS_MS = 5000
function Server.basements(player)
    local k, t = keyOf(player), now()
    local u = basementUntil[k]
    if u and t < u and t >= u - BASEMENTS_MS then return end -- 時鐘往回調不算在限速內
    basementUntil[k] = t + BASEMENTS_MS
    local ok, err = pcall(MinidoracatBuilder.BasementLedger.send, player)
    if not ok then print(LOG .. "basements send failed: " .. tostring(err)) end
end

-- 室內缺口查詢（issue #13）：只限速、不查建造權限；驗證失敗、太遠、限速內一律安靜忽略
function Server.gaps(player, args)
    if type(args) ~= "table" then return end
    local n = int(args.n, 1, 2147483647)
    local x = int(args.x, 0, 1000000)
    local y = int(args.y, 0, 1000000)
    local z = int(args.z, 0, 31)
    if not (n and x and y and z) then return end
    local px, py = math.floor(player:getX()), math.floor(player:getY())
    if math.abs(x - px) > Gaps.REACH or math.abs(y - py) > Gaps.REACH then return end
    local k, t = keyOf(player), now()
    local u = gapsUntil[k]
    if u and t < u and t >= u - Gaps.SRV_MS then return end -- 時鐘往回調不算在限速內
    gapsUntil[k] = t + Gaps.SRV_MS
    local ok, res = pcall(Gaps.answer, n, x, y, z)
    if not ok then
        print(LOG .. "gaps answer failed: " .. tostring(res))
        return
    end
    -- 那一帶有區域系統還沒算過的 chunk（cold＝裡面一格有地板的格）：那個 chunk 第一次遇到就推它，WAKE_MS 內回 wait，客戶端稍後
    -- 自動再查；推過還是沒資料就照實回 wide。照真的缺資料的 chunk 記，不用 wake 的 24×24 快取（那一帶別的格推過不代表這個
    -- chunk 有了）。ponytail：表每個 chunk 一筆、不清，量跟著玩家查過的範圍走
    if res.cold then
        local sq = res.cold
        res.cold = nil
        local ck = math.floor(sq:getX() / 8) .. "," .. math.floor(sq:getY() / 8)
        local w = gapWoken[ck]
        if not w then
            poke(sq)
            w = t
            gapWoken[ck] = w
        end
        if t >= w and t - w < WAKE_MS then res.v = "wait" end
    end
    Server.send(player, "gaps", res)
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= MODULE or not player then return end
    -- 讀檔換掉空圖門時沒人在附近的，走近後送指令補一則通知。另一個限速桶（不吃各指令自己的額度）：洗包時不每包掃清單
    if rateOk("notice:" .. keyOf(player)) then
        local ok, err = pcall(Place.orphanNotice, player)
        if not ok then print(LOG .. "ORPHAN notice failed: " .. tostring(err)) end
    end
    if command == "intent" then
        Server.intent(player, args)
    elseif command == "dismantle" or command == "repair" then
        Server.dismantleIntent(player, args, command == "repair")
    elseif command == "circuit" or command == "wire" then
        MinidoracatBuilder.Circuits.command(player, command, args)
    elseif command == "ledgers" then
        Server.ledgers(player)
    elseif command == "basements" then
        Server.basements(player)
    elseif command == "gaps" then
        Server.gaps(player, args)
    end
end)

Events.OnServerStarted.Add(function()
    local t0 = getTimestampMs()
    local ok, byFile = pcall(Sources.build)
    if not ok then
        print(LOG .. "tiledef sources failed: " .. tostring(byFile))
        return
    end
    Sources.byFile = byFile
    local n = 0
    for _ in pairs(byFile) do n = n + 1 end
    print(LOG .. "tiledef sources: " .. n .. " files in " .. (getTimestampMs() - t0) .. " ms: "
        .. Sources.describe(byFile))
end)

-- Circuits.lua 用的（同一份身分、權限與參數檢查）
Server.keyOf, Server.who, Server.notAllowed, Server.int = keyOf, who, notAllowed, int

return Server
