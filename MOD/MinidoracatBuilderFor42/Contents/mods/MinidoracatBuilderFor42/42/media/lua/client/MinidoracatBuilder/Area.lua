-- 一區拆除（設計稿，使用者 2026-11-01 選「本工具拆的＋原版拆解的」）：右鍵「自由建造 > 拆除一區...」→
-- 拖長方形（Cursor.startArea，只用滑鼠）→ 放開跳確認面板（照頁籤分種類勾選）→ 一張清單送出（Client.dismantleMany）→
-- 輪完或停下跳總結通知。範圍是玩家那一層，另收正上方那層的屋頂與封頂（從屋裡框地板拆得到頭上那片，同 Menu.targets）。
-- 這裡的判斷只給畫面用：能不能拆、退什麼料由伺服器照清單一件一件重查（Server.dismantle）；原版拆解照原版動作自己查。
require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Dismantle"
require "MinidoracatBuilder/Materials"
require "MinidoracatBuilder/Names"
require "MinidoracatBuilder/Messages"
require "MinidoracatBuilder/Client"

local B = MinidoracatBuilder
local Area = B.Area or {}
B.Area = Area
local Entry, Dismantle, Check = B.Entry, B.Dismantle, B.Check
local Names, Messages, Client = B.Names, B.Messages, B.Client

local LOG = "[MinidoracatBuilderFor42] "
local PAD, GAP = 8, 6
-- 一區拆除的預覽不再照時間過期：同一個範圍、世界戳記（Area.stamp）沒變就回同一份（游標拖曳中停住才問、按住不動每秒問一次）

-- 拆的順序（設計稿）：先拆掛在上面的，再拆家具、窗、牆，最後拆屋頂、地板（水面跟地板一起填平）；同一順位由上層往下。
-- 二樓地板上有東西時不給拆（FLOOR_IN_USE），照這個順序拆到它時上面已經空了：預覽把同一批排在前面、本工具會拆的那幾件
-- 當作已經拆掉（Area.collect 的 gone），地板記下靠哪幾件（t.needs），那幾件沒勾或沒送就照舊擋（live）。原版拆解（scrap／s）的
-- 不算：原版把零件掉在那件的格子上（ISMoveableSpriteProps:spawnScrapItems），地板照舊 FLOOR_IN_USE。表外的種類算 2
local ORDER = {
    floorOverlay = 1, wallOverlay = 1, wallObject = 1, windowObject = 1, attached = 1, overlay = 1,
    furniture = 2, container = 2, solid = 2, light = 2, window = 2, curtain = 2,
    wall = 3, fence = 3, post = 3, doorFrame = 3, windowFrame = 3,
    stairs = 4, ramp = 4, roof = 5, floor = 6, water = 6,
}
Area.ORDER = ORDER

-- 本件怎麼拆：回 route, kind, ours。
--   第一區（ours = true）：builder＝本工具拆；scrap＝本 MOD 蓋的、走原版拆解；pickup＝能搬（本 MOD 蓋的）。
--   第二區（ours = false，有傳 player 時才掃）：s＝原版拆解／拆卸；h＝大鎚（含自由建造蓋的單扇門、窗、窗簾）；pickup＝能搬。
--   不傳 player（Menu.targets、Queue.undoLast）只認本 MOD 蓋的物件，回傳與舊版相同。oursOnly＝true：有 player 也只收第一區
--   （游標預覽照面板預設不勾第二區、上一層只收屋頂，不必做原版分類）
function Area.route(obj, ...)
    local memo, player, cur, oursOnly = ...
    local kind = Dismantle.kindOf(obj, memo)
    if kind then return "builder", kind, true end
    local oursMod = Dismantle.ours(obj) or ((instanceof(obj, "IsoDoor") or instanceof(obj, "IsoCurtain"))
        and obj:hasModData() and obj:getModData().builderEntry)
    if oursMod then
        local spr = obj:getSprite()
        if not spr then return nil end
        local k, refund = Dismantle.classOf(spr, memo)
        if not k then return nil end
        if not player then return refund, k end
        if refund == "scrap" or refund == "pickup" then return refund, k, true end
        if oursOnly then return nil end
    elseif not player or oursOnly then
        return nil
    end
    local v = Dismantle.vanilla(obj, memo)
    if not v then return nil end
    if v == "h" and ISDestroyCursor then
        local c = cur or setmetatable({ dismantle = false, player = player:getPlayerNum() }, { __index = ISDestroyCursor })
        if not c:canDestroy(obj) then return nil end
    end
    local spr = obj:getSprite()
    local k = spr and Dismantle.classOf(spr, memo) or nil
    return v, k, false
end

local function markGroup(seen, list)
    for _, p in ipairs(list or {}) do seen[p] = true end
end

-- sq 上可拆的每一件 → out：{ obj 或 overlay, kind, route, ours, name＝sprite 名稱, plan（builder 才有） }。
-- 同一件只收一次（seen）：本工具拆的照 plan.remove；其他照原版動作會一起移除的（Dismantle.vanillaGroup：多格整組、
-- 樓梯三片與頂端平台，大鎚另加雙開門、車庫門、墳墓；原版拆解的雙開門另一對門片照樣列）。大鎚路線的角落牆展開成兩項。
-- roof＝true：正上方那層，只收本工具拆的屋頂與封頂（Entry.SEAL；z >= 1）。memo 見 Dismantle.classOf；oursOnly 見 Area.route
function Area.scan(sq, seen, out, roof, ...)
    local memo, player, cur, oursOnly = ...
    if not sq then return end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if not seen[o] then
            local route, kind, ours = Area.route(o, memo, player, cur, oursOnly or roof)
            if ours == nil then ours = (route == "builder" or route == "scrap") end
            if route and (not roof or (route == "builder"
                and (kind == "roof" or o:getSprite():getName() == Entry.SEAL))) then
                local spr = o:getSprite()
                local name = spr:getName()
                local t = { obj = o, kind = kind, route = route, ours = ours, name = name }
                if route == "builder" then
                    t.plan = Dismantle.plan(o, kind)
                    markGroup(seen, t.plan.remove)
                else
                    markGroup(seen, Dismantle.vanillaGroup(o, route))
                end
                seen[o] = true
                out[#out + 1] = t
                if route == "h" then
                    -- 角落牆展開成北、西兩面兩項；地下室有一面鄰虛空時只砸另一面（Server 選邊），不展開
                    local props = spr:getProperties()
                    local west = props and props:has("CornerNorthWall") and props:get("CornerWestWall")
                    if type(west) == "string" and west ~= "" then
                        local n, w = Dismantle.cornerSides(o)
                        if n and w then
                            out[#out + 1] = { obj = o, kind = kind, route = "h", ours = false, name = west, corner2 = true }
                        end
                    end
                end
            end
        end
    end
    if roof then return end
    for _, ov in ipairs(Dismantle.overlays(sq)) do
        out[#out + 1] = { overlay = ov, kind = ov.kind, route = "builder", ours = true,
            plan = Dismantle.overlayPlan(ov), name = ov.name }
    end
end

-- 原版拆解／拆卸現在能不能拆（多格整組、安全屋 MOVE、canScrapObject、Thumpable 空容器與鋸子螺絲起子）。
-- 整組查不全（Dismantle.vanillaGroup 的第二個回傳值）回 INTERNAL：伺服器也會拒絕。回 nil 或碼, extra
local function scrapCode(player, o)
    local props = ISMoveableSpriteProps and ISMoveableSpriteProps.fromObject(o)
    if not props then return "SCRAP" end
    if props.isMultiSprite and not props:getSpriteGridInfo(o:getSquare(), true) then return "SCRAP" end
    local group, failed = Dismantle.vanillaGroup(o, "s")
    if failed then return "INTERNAL" end
    for _, g in ipairs(group) do
        for _, c in ipairs(Dismantle.edgeSquares(g)) do
            local sh = Check.safehouse(player, c, true, "dismantle", "MOVE")
            if sh then return sh, { x = c.x, y = c.y, z = c.z } end
        end
    end
    local res = props:canScrapObject(player)
    if not res.canScrap then
        if res.containerFull then return "NOT_EMPTY" end
        if res.haveTool == false or res.haveTool2 == false then
            return "NO_TOOL", { tools = Dismantle.missingScrapTools(player, props, res) }
        end
        return "SCRAP"
    end
    if props.scrapThumpable then
        if not o:isObjectNoContainerOrEmpty() then return "NOT_EMPTY" end
        local movCheat = (ISMoveableDefinitions and ISMoveableDefinitions.cheat)
            or (player.isMovablesCheat and player:isMovablesCheat())
        if not movCheat then
            local miss = B.Materials.missingTools(player, { "SAW", "SCREWDRIVER" })
            if miss then return "NO_TOOL", { tools = miss } end
        end
    end
    return nil
end

-- 大鎚路線現在能不能砸（AllowDestructionBySledgehammer、SledgehammerOnlyInSafehouse、安全屋 BUILD、主手／背包大鎚）。
-- 安全屋照原版動作會一起砸掉的每一件查（Dismantle.vanillaGroup，同 Server 的 vanillaOne；查不全回 INTERNAL）。回 nil 或碼, extra
local function smashCode(player, o)
    if isClient() and getServerOptions and not getServerOptions():getBoolean("AllowDestructionBySledgehammer") then
        return "SMASH_OFF"
    end
    local group, failed = Dismantle.vanillaGroup(o, "h")
    if failed then return "INTERNAL" end
    local isAdmin = B.Policy and B.Policy.isAdmin
    if isClient() and getServerOptions and getServerOptions():getBoolean("SledgehammerOnlyInSafehouse")
        and not (isAdmin and isAdmin(player)) then
        for _, g in ipairs(group) do
            local safe = SafeHouse.isSafeHouse(g:getSquare(), nil, false)
            if not (safe and safe:playerAllowed(player)) then return "SMASH_SAFEHOUSE" end
        end
    end
    for _, g in ipairs(group) do
        for _, c in ipairs(Dismantle.edgeSquares(g)) do
            local sh = Check.safehouse(player, c, true, "dismantle", "BUILD")
            if sh then return sh, { x = c.x, y = c.y, z = c.z } end
        end
    end
    -- 作弊照原版 ISDestroyStuffAction:complete 認的 isBuildCheat（單機的 ISBuildMenu.cheat 原版不認）
    if not player:isBuildCheat() then
        if not Dismantle.findSledge(player) then return "NO_TOOL", { tools = { "SLEDGEHAMMER" } } end
    end
    return nil
end

-- 種類 → 建造視窗的頁籤（W.TAB_KINDS，不含「全部」）。視窗沒載入（離線測試）時一律「全部」
local tabOfKind
local function tabOf(kind)
    local W = B.Window
    if not (W and W.TAB_KINDS) then return "all" end
    if not tabOfKind then
        tabOfKind = {}
        for i = 2, #W.TABS do
            for _, k in ipairs(W.TAB_KINDS[W.TABS[i]]) do tabOfKind[k] = W.TABS[i] end
        end
    end
    return (kind and tabOfKind[kind]) or "all"
end

-- 這件會送出去拆（本工具拆、第一區原版拆解，或第二區原版拆解／大鎚，預覽沒擋）
local function sendable(t)
    return not t.code and (t.route == "builder" or t.route == "scrap" or t.route == "s" or t.route == "h")
end
Area.sendable = sendable

local function isOurs(t)
    return t.ours ~= false and (t.route == "builder" or t.route == "scrap")
end

-- 排序順位：窗、門、窗簾排在牆前面（窗牆先砸窗）；表外物件依引擎屬性推斷順位
local function orderOf(t)
    local o = t.obj
    if o and (instanceof(o, "IsoWindow") or instanceof(o, "IsoDoor") or instanceof(o, "IsoCurtain")) then return 2 end
    if t.kind and ORDER[t.kind] then return ORDER[t.kind] end
    if o then
        if o.isStairsObject and o:isStairsObject() then return 4 end
        local p = o.getProperties and o:getProperties() or nil
        if p then
            if p:has(IsoFlagType.solidfloor) then return 6 end
            if p:has(IsoFlagType.cutN) or p:has(IsoFlagType.cutW) or p:has(IsoFlagType.WallNW)
                or p:has(IsoFlagType.WallN) or p:has(IsoFlagType.WallW)
                or p:has("WallN") or p:has("WallW") or p:has("WallNW") then
                return 3
            end
        end
    end
    return 2
end

-- 範圍內（玩家那一層，含正上方那層的屋頂）可拆的每一件，照 ORDER 與 z 由上往下排（同一順位照掃到的順序；
-- 照順位、層分桶再接起來，不用 table.sort，家族規則）。每件另有 x, y, z（那件所在的格子）、tab、code／extra。
-- 排在前面、本工具會拆（route builder）的那幾件拆掉的物件記進 gone，後面的 Dismantle.check 不把它們算成二樓地板上的東西
-- （伺服器照清單順序一件一件重查，前面那件真的拆了，輪到地板時格上就空了；沒拆掉照舊 FLOOR_IN_USE、地板不動）。原版拆解的
-- 不記：零件會掉在那格上。二樓以上的地板因此才放行的，t.needs＝它靠的那幾件（live 照勾選再判）。
-- limit：照順序查到這麼多件能送的就停，後面的不查（反正一次只送前 limit 件；游標預覽大範圍不必每件都查）。
-- oursOnly：只收第一區（Area.route；游標預覽用）。
-- 一次 collect 內照圖名記住種類與拆除方式、照圖名組合記住缺的工具（Dismantle.classOf、Dismantle.check 的 toolMemo）：
-- 結果和每件重算一樣，下一次 collect 重新開始（背包、沙盒變了照新的算）
function Area.collect(x1, y1, x2, y2, z, player, ...)
    local limit, oursOnly = ...
    if x1 > x2 then x1, x2 = x2, x1 end
    if y1 > y2 then y1, y2 = y2, y1 end
    local cell, seen, found, memo, tools = getCell(), {}, {}, {}, {}
    local cur = (ISDestroyCursor and player)
        and setmetatable({ dismantle = false, player = player:getPlayerNum() }, { __index = ISDestroyCursor }) or nil
    for x = x1, x2 do
        for y = y1, y2 do
            Area.scan(cell:getGridSquare(x, y, z), seen, found, false, memo, player, cur, oursOnly)
            Area.scan(cell:getGridSquare(x, y, z + 1), seen, found, true, memo, player, cur)
        end
    end
    local buckets = {} -- [順位 * 2 + (上一層 0／這一層 1)] = 件
    for _, t in ipairs(found) do
        local sq = t.overlay and t.overlay.sq or t.obj:getSquare()
        t.x, t.y, t.z = sq:getX(), sq:getY(), sq:getZ()
        t.tab = isOurs(t) and tabOf(t.kind) or t.route
        local b = orderOf(t) * 2 + (t.z > z and 0 or 1)
        local bucket = buckets[b]
        if not bucket then
            bucket = {}
            buckets[b] = bucket
        end
        bucket[#bucket + 1] = t
    end
    local list, ok, gone, goneBy = {}, 0, {}, {}
    for b = 2, 13 do
        for _, t in ipairs(buckets[b] or {}) do
            if not limit or ok < limit then
                if t.route == "builder" then
                    t.code, t.extra = Dismantle.check(player, t.kind, t.plan, true, tools, gone)
                elseif t.route == "scrap" or t.route == "s" then
                    t.code, t.extra = scrapCode(player, t.obj)
                elseif t.route == "h" then
                    t.code, t.extra = smashCode(player, t.obj)
                end
                if sendable(t) then
                    ok = ok + 1
                    if t.kind == "floor" and t.route == "builder" then
                        local seenNeed = {}
                        for _, p in ipairs(t.plan.remove) do
                            local sq = p:getSquare()
                            local objects = sq and sq:getZ() > 0 and sq:getObjects()
                            for i = 0, (objects and objects:size() or 0) - 1 do
                                local by = goneBy[objects:get(i)]
                                if by and not seenNeed[by] then
                                    seenNeed[by] = true
                                    t.needs = t.needs or {}
                                    t.needs[#t.needs + 1] = by
                                end
                            end
                        end
                    end
                    if t.route == "builder" then
                        for _, o in ipairs(t.plan.remove) do
                            gone[o] = true
                            goneBy[o] = t
                        end
                    end
                end
            end
            list[#list + 1] = t
        end
    end
    return list
end

-- 照勾選（on）這件會不會送：第一區看頁籤與 t.needs；第二區看 on["s"]／on["h"]。memo＝{ [件] = true/false }
local function live(t, on, memo)
    local v = memo[t]
    if v ~= nil then return v end
    if not sendable(t) then
        v = false
    elseif isOurs(t) then
        v = on[t.tab] == true
        for _, n in ipairs(v and t.needs or {}) do v = v and live(n, on, memo) end
    else
        v = on[t.route] == true
    end
    memo[t] = v
    return v
end

local function addToolUnique(list, seen, tools)
    for _, tag in ipairs(tools or {}) do
        if not seen[tag] then
            seen[tag] = true
            list[#list + 1] = tag
        end
    end
end

-- 確認面板的數字。on＝{ [頁籤] = 勾著, s = 勾著原版拆解, h = 勾著大鎚 }。
-- 回 { tabs, all, n, skip（第一區＋已勾選的第二區跳過碼）, scrap（第一區勾選、會送、走原版拆解的件數，不含第二區）,
-- pickup, ours（第一區可拆件數）, other = { s = ..., h = ... } }。件數與 scrap 由勾選後的同一份清單算。
function Area.summary(list, on)
    local s = {
        tabs = {}, all = {}, n = 0, skip = {}, scrap = 0, pickup = 0, ours = 0,
        other = {
            s = { ok = 0, total = 0, noTool = 0, tools = {}, seenTools = {}, skip = {} },
            h = { ok = 0, total = 0, noTool = 0, tools = {}, seenTools = {}, off = 0, home = 0, skip = {} },
        },
    }
    local memo = {}
    for _, t in ipairs(list) do
        if isOurs(t) then
            if t.code then
                s.skip[t.code] = (s.skip[t.code] or 0) + 1
            elseif sendable(t) then
                s.all[t.tab] = (s.all[t.tab] or 0) + 1
                s.ours = s.ours + 1
                if live(t, on, memo) then
                    s.tabs[t.tab] = (s.tabs[t.tab] or 0) + 1
                    s.n = s.n + 1
                    if t.route == "scrap" then s.scrap = s.scrap + 1 end
                elseif on[t.tab] then
                    s.skip.FLOOR_IN_USE = (s.skip.FLOOR_IN_USE or 0) + 1
                end
            elseif t.route == "pickup" then
                s.pickup = s.pickup + 1
            end
        elseif t.route == "s" or t.route == "h" then
            local o = s.other[t.route]
            o.total = o.total + 1
            if t.code then
                o.skip[t.code] = (o.skip[t.code] or 0) + 1
                if t.code == "NO_TOOL" then
                    o.noTool = o.noTool + 1
                    addToolUnique(o.tools, o.seenTools, t.extra and t.extra.tools)
                elseif t.code == "SMASH_OFF" then
                    o.off = o.off + 1
                elseif t.code == "SMASH_SAFEHOUSE" then
                    o.home = o.home + 1
                end
                if on[t.route] then s.skip[t.code] = (s.skip[t.code] or 0) + 1 end
            else
                o.ok = o.ok + 1
                if live(t, on, memo) then s.n = s.n + 1 end
            end
        elseif t.route == "pickup" then
            s.pickup = s.pickup + 1
        end
    end
    return s
end

local function maxItems()
    return math.max(1, math.floor(tonumber(Entry.settings().MaxCellsPerDrag) or 32))
end

-- 送給 Client.dismantleMany 的一件。t＝Area.scan／Menu.targets 的一項。已經不是選的時候那一件（面板、選單開著時被別人拆掉；
-- 掛圖換了宿主＝拆了重掛）回 nil（Area.pick 照樣跳過），照 Client.still。掛圖記 host（選的時候的宿主）給確認框再查一次
function Area.item(t)
    local sq = t.overlay and t.overlay.sq or t.obj:getSquare()
    if not sq then return nil end
    local own = {}
    for i, o in ipairs(t.plan and t.plan.remove or {}) do own[i] = o:getSquare() end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local it = { x = x, y = y, z = z, name = t.name, kind = t.kind,
        side = MinidoracatBuilder.Place.edgeSide(t.kind, t.overlay and t.overlay.spr or t.obj:getSprite(), x, y, z), own = own, route = t.route,
        obj = t.obj, host = t.overlay and t.overlay.host }
    return Client.still(it) and it or nil
end

-- ---------------------------------------------------------------- 游標預覽

-- 一件佔的格子：本工具拆的照 plan.remove 每一片，地面覆蓋那一格，其他那件所在的格子
local function eachCell(t, fn)
    if t.plan and #t.plan.remove > 0 then
        for _, o in ipairs(t.plan.remove) do
            local sq = o:getSquare()
            if sq then fn(sq:getX(), sq:getY(), sq:getZ()) end
        end
    else
        fn(t.x, t.y, t.z)
    end
end

local cache = { key = nil, stamp = nil, out = nil }

-- 世界戳記：範圍（玩家那層與上一層）每格的物件數、每件容器裡的件數、每件掛的附加圖張數（地板的地面覆蓋、牆上的疊圖），
-- 地板防護會看的格子有沒有人站著，加上玩家背包件數與建造作弊。
-- 拆完、別人蓋了或拆了、容器放進拿出、工具進出背包都會變，預覽照它決定要不要重算。整區 3,200 格約幾毫秒，比重算便宜。
-- 有沒有人站著只看 Dismantle.check 會查佔用的格子：玩家那一層（上一層 Area.scan 只收屋頂與 z >= 1 的封頂，不看人）、z <= 0、
-- 正下方那一層有格子（地板分支），或範圍就在地下一層（入口樓梯三片）。用和預覽同一個 me（沒開建造作弊＝玩家本人不算，
-- 作弊＝全算），所以「只有自己」和「只有別人」分得出來；別處（含站在地下室時頭頂的地面）有人走動不重算。
-- ponytail：同一格的東西原地換成別款（件數不變）認不出來，要等範圍變了才重算；放開時一律重新 collect、伺服器也一件一件重查
function Area.stamp(x1, y1, x2, y2, z, player)
    local cell, s = getCell(), 0
    local cheat = player ~= nil and B.Materials.cheat(player)
    local me, occupied = not cheat and player or nil, B.Check.occupied
    for x = x1, x2 do
        for y = y1, y2 do
            for dz = 0, 1 do
                local sq = cell:getGridSquare(x, y, z + dz)
                local n = -1
                if sq then
                    local objects = sq:getObjects()
                    n = objects:size()
                    for i = 0, n - 1 do
                        local o = objects:get(i)
                        local c = o:getContainer()
                        if c then n = n + 64 * (c:getItems():size() + 1) end
                        local list = o:getAttachedAnimSprite()
                        if list then n = n + 4096 * list:size() end
                    end
                    local guarded = dz == 0 and z <= 0 and (z == -1 or cell:getGridSquare(x, y, z - 1) ~= nil)
                    n = n * 2 + ((guarded and occupied(sq, me)) and 1 or 0)
                end
                s = (s * 31 + n) % 2147483629
            end
        end
    end
    local inv = player and player:getInventory()
    return s .. ":" .. (inv and inv:getItems():size() or -1) .. ":" .. tostring(cheat)
end

-- Cursor.startArea 的 preview：要拆的格子（bad＝false，游標畫紅）與不拆的東西的格子（bad＝true）；只是超過一次上限
-- （MaxCellsPerDrag）的另帶 over＝true（游標畫淡灰框、不畫警告三角：它們能拆，只是這次不送）。標籤三行。
-- 同一個範圍、Area.stamp 沒變就回上一份（同一個表，游標看到同一份就不重排）
function Area.preview(player, x1, y1, x2, y2, z)
    local key = x1 .. "," .. y1 .. "," .. x2 .. "," .. y2 .. "," .. z
    local stamp = Area.stamp(math.min(x1, x2), math.min(y1, y2), math.max(x1, x2), math.max(y1, y2), z, player)
    if cache.key == key and cache.stamp == stamp then return cache.out end
    local max = maxItems()
    local list = Area.collect(x1, y1, x2, y2, z, player, max, true) -- 面板預設不勾第二區：預覽只畫第一區
    local cells, at, go, PlaceKey = {}, {}, 0, B.Place.key
    for _, t in ipairs(list) do
        local send = sendable(t) and go < max
        local over = not send and sendable(t)
        if send then go = go + 1 end
        eachCell(t, function(x, y, cz)
            local k = PlaceKey(x, y, cz)
            local c = at[k]
            if not c then
                c = { x = x, y = y, z = cz, bad = not send, over = over }
                at[k] = c
                cells[#cells + 1] = c
            elseif send then
                c.bad, c.over = false, false
            elseif c.bad and not over then
                c.over = false -- 同一格還有真的拆不了的：照舊標三角
            end
        end)
    end
    local sep = getText("IGUI_MBLD_HintSep")
    local out = { cells = cells, lines = {
        getText("IGUI_MBLD_Area_Label", tostring(math.abs(x2 - x1) + 1), tostring(math.abs(y2 - y1) + 1)),
        getText("IGUI_MBLD_Area_Count", tostring(go), tostring(#list - go)),
        getText("IGUI_MBLD_Area_HintRelease") .. sep .. getText("IGUI_MBLD_HintCancel"),
    } }
    cache.key, cache.stamp, cache.out = key, stamp, out
    return out
end

-- 拖曳中範圍還沒停住時游標只畫外框（Cursor.areaValid 的 outline）：標籤只寫大小與按鍵，件數停住才算
function Area.outline(x1, y1, x2, y2, ...)
    local title = ...
    local sep = getText("IGUI_MBLD_HintSep")
    local w, h = tostring(math.abs(x2 - x1) + 1), tostring(math.abs(y2 - y1) + 1)
    return { cells = {}, lines = {
        title and (title .. getText("IGUI_MBLD_Sep") .. getText("IGUI_MBLD_Size", w, h)) or getText("IGUI_MBLD_Area_Label", w, h),
        getText("IGUI_MBLD_Area_HintRelease") .. sep .. getText("IGUI_MBLD_HintCancel"),
    } }
end

-- 右鍵「自由建造 > 拆除一區...」：開長方形游標（Cursor.startArea），放開跳確認面板
function Area.start(playerNum)
    local Cursor = B.Cursor
    local player = getSpecificPlayer(playerNum)
    if not (Cursor and Cursor.startArea and player) then return end
    cache.key = nil
    Cursor.startArea(playerNum, {
        preview = function(x1, y1, x2, y2, z) return Area.preview(player, x1, y1, x2, y2, z) end,
        outline = function(x1, y1, x2, y2) return Area.outline(x1, y1, x2, y2) end,
        release = function(x1, y1, x2, y2, z)
            cache.key = nil
            Area.confirm(playerNum, Area.collect(x1, y1, x2, y2, z, player),
                math.abs(x2 - x1) + 1, math.abs(y2 - y1) + 1)
        end,
        cancel = function() cache.key = nil end,
    })
end

-- ---------------------------------------------------------------- 送出與總結

-- 照清單順序取會送的（live：勾著、能送、靠的前面那幾件也會送），最多 MaxCellsPerDrag 件（needs 排在前面，先取到）
function Area.pick(list, on, max)
    local items, memo = {}, {}
    for _, t in ipairs(list) do
        if #items >= max then break end
        if live(t, on, memo) then items[#items + 1] = Area.item(t) end
    end
    return items
end

-- 送出並在輪完或停下時跳總結。kept＝面板上就擋下的（照碼數件數），併進通知的「留著 K 件：原因 數」
function Area.send(player, items, ...)
    local kept = ...
    local one = #items == 1 and Names.of(items[1].name, items[1].kind) or nil
    Client.dismantleMany(player, items, function(summary)
        -- 一件都還沒拆就整批被拒：Client 已經跳了拒絕原因；拆到一半才被拒照停下跳總結（拆了幾件、退了什麼）
        if summary.refused and (summary.done or 0) == 0 then return end
        -- 只拆一件、被安全屋擋（PERM_DENIED）：Safehouse 自己推了通知（同 Client 的 tell）
        if summary.total == 1 and not summary.stopped and summary.done == 0 and (summary.skipped or {}).PERM_DENIED then return end
        local s = summary
        if (summary.total or 0) > 1 or summary.stopped then
            local skipped = {}
            for code, n in pairs(kept or {}) do skipped[code] = n end
            for code, n in pairs(summary.skipped or {}) do skipped[code] = (skipped[code] or 0) + n end
            s = { done = summary.done, total = summary.total, refund = summary.refund, stopped = summary.stopped,
                skipped = skipped }
        end
        local text, title = Messages.unbuildSummary(s, one)
        if summary.stopped then text = text .. " " .. getText("IGUI_MBLD_Area_Again") end
        -- 站在同一層（露台）拆屋頂：旁邊的屋頂沒鋪天花板就沒地方站，走到正下面那一層都拆得到（issue #45 實測 30 片差 25 片）
        for _, it in ipairs(items) do
            if it.kind == "roof" and it.z > 0 and it.z == math.floor(player:getZ()) and (summary.res or {})[it] == "NO_ROOM" then
                text = text .. " " .. getText("IGUI_MBLD_Area_Below")
                break
            end
        end
        Messages.toast(player, text, title, 12)
    end)
end

-- ---------------------------------------------------------------- 確認面板（框架 Window＋勾選框，同管理面板寫法）

local Panel = {}
Panel.__index = Panel

function Panel:refresh()
    local s = Area.summary(self.list, self.on)
    local send = math.min(s.n, self.max)
    self.over = s.n > self.max
    self.goBtn:setTitle(getText("IGUI_MBLD_Area_Go", tostring(send)))
    self.goBtn:setEnabled(send > 0)
end

function Panel:go()
    local items = Area.pick(self.list, self.on, self.max)
    if #items == 0 then return end
    self.win:close()
    Area.send(getSpecificPlayer(self.playerNum), items, Area.summary(self.list, self.on).skip)
end

local function discard(p)
    if Area.panel == p then Area.panel = nil end
    if p and p.win then
        pcall(function()
            p.win:setVisible(false)
            p.win:removeFromUIManager()
        end)
    end
end

local function addOtherBox(self, ctx, route, key, o)
    if o.total <= 0 then return end
    local box = ctx.UI.Checkbox.new({ x = PAD, y = ctx.y, width = ctx.innerW, theme = ctx.theme, font = ctx.font,
        checked = false, label = getText(key, tostring(o.ok)), target = self,
        onChange = function(p, checked)
            p.on[route] = checked == true
            p:refresh()
        end })
    if o.ok == 0 then box:setEnabled(false) end
    ctx.boxes[#ctx.boxes + 1] = box
    ctx.y = ctx.y + box.height
    if route == "s" then self.scrapBox = box else self.smashBox = box end
    if route == "h" then
        if o.off > 0 then ctx.para(getText("IGUI_MBLD_Area_SmashOff"), ctx.c.warning) end
        if o.home > 0 then ctx.para(getText("IGUI_MBLD_Area_SmashHome"), ctx.c.warning) end
    end
    if o.noTool > 0 then
        ctx.para(getText("IGUI_MBLD_Area_NeedTool", Messages.tools(o.tools)), ctx.c.warning)
    elseif o.ok == 0 and (route == "s" or (o.off == 0 and o.home == 0)) then
        local n = 0
        for _, v in pairs(o.skip) do n = n + v end
        if n > 0 then ctx.para(getText("IGUI_MBLD_Area_Skipped", tostring(n), Messages.skipped(o.skip)), ctx.c.warning) end
    end
end

local function buildPanelBody(self, UI, theme, font, tm, fh, innerW, sum, cw, ch, list)
    local c = theme.colors
    local rows, boxes = {}, {}
    local ctx = { UI = UI, theme = theme, font = font, innerW = innerW, c = c, rows = rows, boxes = boxes, y = 0 }
    function ctx.para(text, color, ...)
        local flag = ...
        local lines = UI.Text.wrap(text, innerW, font) -- 框架快取，只讀
        for i = 1, #lines do
            rows[#rows + 1] = { s = lines[i], y = ctx.y, c = color, over = flag }
            ctx.y = ctx.y + fh
        end
    end
    local mine = 0 -- 清單也有原版的東西（第二區）：開頭只寫本 MOD 蓋的件數
    for _, t in ipairs(list) do
        if t.ours == true then mine = mine + 1 end
    end
    ctx.para(getText("IGUI_MBLD_Area_Intro", tostring(cw), tostring(ch), tostring(mine)), c.textMuted)
    ctx.y = ctx.y + GAP
    local W = B.Window
    local listed, nSkip = 0, 0
    for _, n in pairs(sum.skip) do nSkip = nSkip + n end
    if sum.ours > 0 or nSkip > 0 then
        ctx.para(getText("IGUI_MBLD_Area_OursHead"), c.text)
        for i = 2, #W.TABS do
            local tab = W.TABS[i]
            local n = sum.all[tab]
            if n then
                local box = UI.Checkbox.new({ x = PAD, y = ctx.y, width = innerW, theme = theme, font = font, checked = true,
                    label = getText("IGUI_MBLD_Count", getText("IGUI_MBLD_Tab_" .. tab), tostring(n)), target = self,
                    onChange = function(p, checked)
                        p.on[tab] = checked == true
                        p:refresh()
                    end })
                boxes[#boxes + 1] = box
                ctx.y = ctx.y + box.height
                listed = listed + n
            end
        end
        if nSkip > 0 then ctx.para(getText("IGUI_MBLD_Area_Skipped", tostring(nSkip), Messages.skipped(sum.skip)), c.warning) end
        if sum.scrap > 0 then ctx.para(getText("IGUI_MBLD_Area_Scrap", tostring(sum.scrap)), c.textMuted) end
        if listed > 0 then ctx.para(getText("IGUI_MBLD_Unbuild_RefundTip"), c.textMuted) end
        ctx.y = ctx.y + GAP
    end
    if sum.other.s.total > 0 or sum.other.h.total > 0 then
        ctx.para(getText("IGUI_MBLD_Area_OtherHead"), c.text)
        ctx.para(getText("IGUI_MBLD_Area_OtherNote"), c.textMuted)
        addOtherBox(self, ctx, "s", "IGUI_MBLD_Area_UseScrap", sum.other.s)
        addOtherBox(self, ctx, "h", "IGUI_MBLD_Area_UseSmash", sum.other.h)
        ctx.y = ctx.y + GAP
    end
    if sum.pickup > 0 then ctx.para(getText("IGUI_MBLD_Area_Pickup", tostring(sum.pickup)), c.textMuted) end
    local maxSend = listed + sum.other.s.ok + sum.other.h.ok
    if maxSend > self.max then ctx.para(getText("IGUI_MBLD_Area_Over", tostring(self.max)), c.warning, true) end
    return rows, boxes, ctx.y, maxSend
end

function Panel.new(UI, playerNum, list, cw, ch)
    local theme = UI.Theme.create({ variant = "dark" })
    local font = UIFont.Small
    local tm = getTextManager()
    local fh = tm:getFontHeight(font)
    local s = fh / 16 -- 字級比例（同 Window.lua 的 W.create）
    local self = setmetatable({ UI = UI, playerNum = playerNum, list = list, on = { s = false, h = false },
        max = maxItems(), over = false }, Panel)
    local W = B.Window
    for _, tab in ipairs(W.TABS) do self.on[tab] = true end
    local sum = Area.summary(list, self.on)
    self.skip = sum.skip
    -- 用該玩家的畫面範圍（分割畫面；同 Admin.lua）
    local sx, sy = getPlayerScreenLeft(playerNum), getPlayerScreenTop(playerNum)
    local sw, sh = getPlayerScreenWidth(playerNum), getPlayerScreenHeight(playerNum)
    local w = math.min(sw - 40, math.floor(380 * s))
    -- 說明與勾選框放在捲動區（右邊留捲軸槽；同 Capture.lua），小畫面大字級時取消與拆除鈕照樣在底
    local scroll = UI.ScrollPanel.new({ x = 0, y = 0, width = w, height = fh, theme = theme })
    local innerW = scroll:contentWidth() - PAD
    local rows, boxes, y, maxSend = buildPanelBody(self, UI, theme, font, tm, fh, innerW, sum, cw, ch, list)
    -- 按鈕寬照最長的標題（全部勾選、取到上限時）定死：setTitle 不重算明示的寬度
    local btnH = fh + 10
    local goTitle = getText("IGUI_MBLD_Area_Go", tostring(math.min(maxSend, self.max)))
    local goW = tm:MeasureStringX(font, goTitle) + 20
    -- 先建視窗才知道標題列高：內文從 contentTop 起，高度建好再設
    local win = UI.Window.new({ x = 0, y = 0, width = w, height = 100, title = getText("IGUI_MBLD_Area_Title"),
        theme = theme, opaque = true, onClose = function() discard(self) end })
    win.onEscape = function()
        win:close()
        return true
    end
    self.win = win
    Area.panel = self -- 建到一半出錯時 Area.confirm 收得到
    local top = win:contentTop() + GAP
    local h = math.min(sh - 40, top + y + GAP + btnH + PAD)
    win:setHeight(h)
    win:setX(sx + math.floor((sw - w) / 2))
    win:setY(sy + math.floor((sh - h) / 2))
    scroll:setY(top)
    scroll:setHeight(h - top - GAP - btnH - PAD)
    win:addChild(scroll)
    local body = ISPanel:new(0, 0, scroll:contentWidth(), y) -- 先加：畫在勾選框底下；不蓋到捲軸槽（滑鼠先問子元件）
    body:initialise()
    body.background = false
    body.render = function(el)
        for i = 1, #rows do
            local r = rows[i]
            if not r.over or self.over then
                el:drawText(r.s, PAD, r.y, r.c.r, r.c.g, r.c.b, r.c.a or 1, font)
            end
        end
    end
    scroll:addChild(body)
    for _, box in ipairs(boxes) do scroll:addChild(box) end
    local by = h - PAD - btnH
    self.goBtn = UI.Button.new({ x = w - PAD - goW, y = by, width = goW, height = btnH, title = goTitle, style = "danger",
        theme = theme, font = font, target = self, onClick = function(p) p:go() end })
    local cancel = UI.Button.new({ x = 0, y = by, height = btnH, title = getText("UI_Cancel"), theme = theme, font = font,
        onClick = function() win:close() end })
    cancel:setX(self.goBtn:getX() - GAP - cancel.width)
    win:addChild(cancel)
    win:addChild(self.goBtn)
    self:refresh()
    win:addToUIManager()
    return self
end

-- 放開長方形後：範圍裡沒有本 MOD 蓋的東西就只說一聲；有就開確認面板（同時只開一個，新的取代舊的）。
-- cw、ch＝長方形的格數。框架缺或太舊時只跳通知（UI AGENTS 契約 3：不 error）
function Area.confirm(playerNum, list, cw, ch)
    local player = getSpecificPlayer(playerNum)
    if #list == 0 then
        Messages.toast(player, getText("IGUI_MBLD_Area_Empty"), getText("IGUI_MBLD_Title"))
        return false
    end
    local W = B.Window
    local UI = W and W.ui({ "window", "controls", "textWrap", "scrollPanel" })
    if UI == nil then
        Messages.toast(player, getText("IGUI_MBLD_NeedFramework"), getText("IGUI_MBLD_Title"))
        return false
    end
    if Area.panel then Area.panel.win:close() end
    local ok, p = pcall(Panel.new, UI, playerNum, list, cw, ch)
    if not ok then
        print(LOG .. "area dismantle panel build failed: " .. tostring(p))
        Messages.toast(player, Messages.unbuildRefusal("INTERNAL"), getText("IGUI_MBLD_Title"))
        discard(Area.panel)
        return false
    end
    Area.panel = p
    p.win:setVisible(true) -- 框架 Window：Focus.onFocus＋takeJoypad（Widgets/Window.lua:336-348）
    p.win:bringToTop()
    return true
end

return Area
