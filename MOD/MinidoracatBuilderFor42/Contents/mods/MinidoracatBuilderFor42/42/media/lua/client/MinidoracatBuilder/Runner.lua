-- 照圖蓋：照地上的藍圖一批一批送現有的建造請求（Queue.push，owner＝"plan"），伺服器照樣每片檢查、扣料、記帳，不新增指令。
-- 順序固定六段（SEGMENT），同一段先低層、再看順序。一批＝同一個項目、同一層的幾格（最多沙盒「一次最多幾格」）：
-- 地板那一段（SEGMENT 1）照蛇形一排一排（st.snake），牆到屋頂（2～5）從離玩家最近的那片起、下一片找離前一片最近的，
-- 都是遇到別的項目就收批，不會為了同一種走過去又走回來；最後一段（家具、掛件）整層同項目離玩家近的先收。
-- 每次挑批都重看各片狀態（PlanCheck.state），所以前面蓋好之後才撐得住的片（上層地板、屋頂）下一批就挑得到。
-- 能不能蓋只問 Check.item（帶 preview），缺料、被擋、走不到的跳過，一輪結束後 summary 一次列出；再按一次照圖蓋從剩下的接著蓋。
-- 材料箱：玩家點名的容器（存 PlanStore 的 boxes）。背包缺料時走到箱子旁邊，用原版搬運動作拿缺的，拿到不超重為止。地板到屋頂
-- 手上夠的先蓋，去箱子時連同一段別的項目的料一起拿（批次變短，一批跑一趟會多跑好幾倍）。
-- 一切只在客戶端，不寫 modData；沒有在蓋時 OnTick 第一行就離開。
require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Check"
require "MinidoracatBuilder/Materials"
require "MinidoracatBuilder/Messages"
require "MinidoracatBuilder/Names"
require "MinidoracatBuilder/Queue"
require "MinidoracatBuilder/PlanStore"
require "MinidoracatBuilder/Plan"

MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local Runner = B.Runner or {}
B.Runner = Runner
local Entry, Check, Materials, Messages, Names, Queue = B.Entry, B.Check, B.Materials, B.Messages, B.Names, B.Queue

local LOG = "[MinidoracatBuilderFor42] "
local WAIT_MS = 3000   -- 挑批時還有片沒算出狀態（PlanCheck 分幀算）最多等多久
local RETRY_MS = 250   -- 等狀態時多久再挑一次
local SETTLE_MS = 300  -- 拿料的動作佇列空了這麼久才看拿到沒有
local SETTLE_END_MS = 2000 -- 一批蓋完後 PlanCheck 分幀重查四鄰與上一層：這段時間內挑不到不算蓋完，等重查完再挑
local QUEUED_MS = 500 -- 一批蓋完後，等最後那片四周重查完再挑，最多等多久：不等會跳過剛撐得住的下一格，之後再走回來
-- PlanCheck.busy() 時挑不到片最多等多久（這一輪第一次因它延後起算，挑到片就歸零）：身邊的片會定時重排，萬一一直排不空，
-- 超過就照沒在重排的路徑結束，不讓照圖蓋停在挑片看不出原因
Runner.BUSY_MAX_MS = 10000
-- 伺服器的限流（Client.RATE_WINDOW_MS、RATE_MAX，同 server/Server.lua）：照圖蓋送之前看這台客戶端最近一個窗送過幾個
-- 建造、拆除請求（Client.recentSends：手動蓋、拖一排、拆除、照圖蓋都算），到上限減 RATE_SPARE 就先不送，
-- 留幾個給玩家同時手動送的。多人連線時伺服器限流是不回覆（只能等 Queue 逾時），所以要先擋在這裡
local RATE_SPARE = 2
-- 還是被限流（別的請求也算在同一個額度裡）：不暫停、不通知，等 RATE_RETRY_MS 重挑（同一片還是順序最前的那片）；
-- 連續被限流到 RATE_GIVE_UP_MS 才照「伺服器拒絕整批」暫停
Runner.RATE_RETRY_MS = 1500
Runner.RATE_GIVE_UP_MS = 15000
local RECIPE = "recipe:"
local NAILS, NAILS_BOX, PER_BOX = "Base.Nails", "Base.NailsBox", 100 -- 同 Materials：釘子盒一盒算 100 根

-- 六段順序：地板與地面覆蓋 → 牆、柱、門框、窗框、柵欄 → 樓梯、坡道 → 門、窗、窗簾 → 屋頂 → 家具、容器、燈、掛牆物與其他。
-- 鍵＝Rules 的種類（Entry.KINDS）；車庫門、雙開門歸 door，配方項目照 Recipes 的 kind。harness 檢查每個種類都有段。
Runner.SEGMENT = {
    floor = 1, floorOverlay = 1, water = 1,
    wall = 2, fence = 2, post = 2, doorFrame = 2, windowFrame = 2,
    stairs = 3, ramp = 3, dig = 3,
    door = 4, window = 4, curtain = 4, windowObject = 4,
    roof = 5,
    furniture = 6, container = 6, solid = 6, well = 6, light = 6, wallObject = 6, wallOverlay = 6, attached = 6,
    overlay = 6, plant = 6, tree = 6,
}
local LAST_SEGMENT = 6

-- 這些拒絕碼是請求本身（或這位玩家）不行，不是那一片的事：照「伺服器拒絕整批」暫停
local WHOLE = { OFF = true, NOT_ALLOWED = true, STALE = true, RATE_LIMITED = true, NO_INTENT = true, BAD_REQUEST = true,
    STATE = true, INTERNAL = true }

-- st.state："idle"｜"pick"｜"build"｜"fetch"｜"check"（一批停下，下一幀看是誰停的）｜"paused"｜"done"
-- st.later＝材料箱有料但背不動而先放著的片：這一輪有片蓋好（背包輕了）才重新挑
-- st.due＝這一趟去材料箱拿的料要蓋的片（地板到屋頂）：回來先蓋它們，料才不會被別的片用掉、又得再跑一趟。
-- st.kept＝那些片要用的種類、st.free＝成本表 → 完全用不到那些種類（用不到的片照順序插在中間蓋，free 函式）
-- st.stuck＝走不過去時人站的格子與在那裡連著幾次 { x, y, z, n }、st.cut＝隔著牆、窗走不過去的片、st.again＝正要再試、或再試過一次的片（stuckAt；"fetch"＝為它拿了料）
local st = { state = "idle", skip = {}, placed = {}, bad = {}, stepped = {}, later = {}, due = {}, kept = {}, free = {}, cut = {},
    again = {} }
local listeners = {}
local summary, summaryAt

local function notify()
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn)
        if not ok then print(LOG .. "runner listener failed: " .. tostring(err)) end
    end
end

local function active()
    local s = st.state
    return s == "pick" or s == "build" or s == "fetch" or s == "check"
end

local function planCheck() return B.PlanCheck end

-- 這片的 項目 ID, x, y, z, d, 疊放, w（車庫門寬度）
local function resolve(p)
    local PC = planCheck()
    if not (PC and PC.resolve) then return nil end
    local id, x, y, z, d, o, w = PC.resolve(p)
    return id, x, y, z, d, o, w or p.w
end

local function kindOf(id)
    if type(id) ~= "string" then return nil end
    if id:sub(1, #RECIPE) == RECIPE then
        local R = B.Recipes
        local r = R and R.get and R.get(id)
        return r and r.kind or "furniture"
    end
    local e = Entry.resolve(id)
    return e and e.kind or nil
end

-- 項目 → 種類、段、價錢（查過的記著；換藍圖時清掉）
local kindCache, segCache, priceCache = {}, {}, {}
local function cachedKind(id)
    local k = kindCache[id]
    if k == nil then
        k = kindOf(id) or false
        kindCache[id] = k
    end
    return k
end
local function segmentOf(id)
    local s = segCache[id]
    if s == nil then
        local k = cachedKind(id)
        s = k and Runner.SEGMENT[k] or LAST_SEGMENT
        segCache[id] = s
    end
    return s
end

-- 地板實際會換掉的格（照朝向的 Entry.cells：多格地板伺服器逐格換；配方只有錨點那格），照項目、朝向記著（換藍圖時清掉）
local footCache, ANCHOR_ONLY, NONE = {}, { { 0, 0, 0 } }, {}
local function footOf(id, d)
    local byD = footCache[id]
    if not byD then
        byD = {}
        footCache[id] = byD
    end
    local k = d or 0
    local f = byD[k]
    if not f then
        local entry = id:sub(1, #RECIPE) ~= RECIPE and Entry.resolve(id)
        local spr = entry and Entry.face(entry, d)
        f = spr and Entry.cells(spr) or ANCHOR_ONLY
        byD[k] = f
    end
    return f
end
Runner.footOf = footOf -- Indoor 補封頂略過藍圖已排地板的格子，照同一份佔地
local function cellKey(x, y, z)
    return (z + 64) * 1e10 + y * 1e5 + x
end

local function itemName(id)
    if not id then return nil end
    if id:sub(1, #RECIPE) == RECIPE then
        local R = B.Recipes
        local r = R and R.get and R.get(id)
        return r and r.name or id
    end
    return Names.of(id, kindOf(id))
end

-- ---------------------------------------------------------------- 原因

-- 給玩家看的一句。detail＝伺服器拒絕整批時的拒絕碼與附帶欄位
local function reasonText(code, detail, extra)
    if code == "REFUSED" then return getText("IGUI_MBLD_Run_REFUSED", Messages.refusal(detail, extra)) end
    if code == "LEFT" then return getText("IGUI_MBLD_Run_LEFT", tostring(summary and summary.left or 0)) end
    if code == "DONE" and detail == "KEEP" then return getText("IGUI_MBLD_Run_DONE_KEEP") end
    return getText("IGUI_MBLD_Run_" .. code)
end

-- 跳過的片的原因：拒絕碼照 Messages；本檔與 PlanCheck 自己的碼（DARK、COVER、DOOR_WIDE 用 PlanCheck 那幾句）另有一句
function Runner.codeText(code, ...)
    local extra = ...
    -- 說的是一片：WALK（這裡記的走不過去）那句講整批停下，NO_ROOM 預設寫「第 1 格」
    if code == "WALK" then code = "UNREACHABLE" end
    extra = extra or { n = 1 }
    if Messages.CODES[code] then return Messages.refusal(code, extra) end
    if code == "ROOF_STRIPPED" then return getText("IGUI_MBLD_Why_ROOF_STRIPPED") end -- 與藍圖庫匯入摘要同一句（Why_＋PlanCheck 細節碼）
    code = tostring(code)
    return getTextOrNull("IGUI_MBLD_RunSkip_" .. code) or getTextOrNull("IGUI_MBLD_Refuse_" .. code)
        or getText("IGUI_MBLD_Refuse_Other", code)
end

-- ---------------------------------------------------------------- 總結

-- 片沒蓋的原因碼（沒有就 nil）與跳過時記的那筆
local function leftCode(p, state, detail)
    if state == "done" or st.placed[p] then return nil, nil end
    local sk = st.skip[p]
    if sk and sk.code then return sk.code, sk end
    if state == "short" then return detail or "NO_MATERIAL", nil end
    if state == "ok" or state == nil then return nil, nil end
    if state == "blocked" and detail then return detail, nil end
    if state == "closed" and detail == "ROOF_STRIPPED" then return detail, nil end -- PlanCheck.item：說出是別的 MOD 拿掉屬性
    return string.upper(state), nil -- MISSING、OFF、CLOSED、FAR
end

-- 整張藍圖：{ n＝片數, done＝蓋好的（PlanCheck 算出蓋好的，或這一輪送出後伺服器回蓋好、PlanCheck 還沒重查的）, left＝沒蓋的,
-- short＝{ n, need＝{ [fullType]＝還差幾個 }, tools＝{ 缺的工具標籤 } }（材料箱裡有的不算缺：那些片記成 blocked.IN_BOX）,
-- blocked＝{ [碼]＝片數 }, skill＝{ n, perks＝{ [技能]＝要幾級 } }, boxes＝{ [第幾個材料箱]＝跳過的原因 } }
-- 有給參數＝面板剛算好的 PlanCheck.materials（含材料箱），不再算一次
local function buildSummary(...)
    local m = ...
    local PM, PC = B.PlanMode, planCheck()
    local plan = PM and PM.plan and PM.plan()
    local out = { n = 0, done = 0, left = 0, short = { n = 0, need = {}, tools = {} }, blocked = {}, skill = { n = 0, perks = {} },
        boxes = {} }
    for i, why in pairs(st.badIndex or {}) do out.boxes[i] = why end
    if not (plan and PC and PC.state) then return out end
    local P, waits = B.Plan, nil
    -- 缺多少照整張的合計（PlanCheck.materials，和面板同一套）
    m = m or PC.materials and st.player and PC.materials(st.player, Runner.stock(st.player).list)
    local inBox = m and m.inBox or {}
    local function codeOf(p, state, detail)
        local code, sk = leftCode(p, state, detail)
        if code == "NO_MATERIAL" and inBox[p] then return "IN_BOX", nil end
        return code, sk
    end
    local function tally(code, sk)
        if code == "NO_MATERIAL" or code == "NO_TOOL" then
            out.short.n = out.short.n + 1
        elseif code == "SKILL" then
            out.skill.n = out.skill.n + 1
            local e = sk and sk.extra
            if e and e.perk then out.skill.perks[e.perk] = math.max(out.skill.perks[e.perk] or 0, tonumber(e.level) or 0) end
        elseif code then
            out.blocked[code] = (out.blocked[code] or 0) + 1
        end
    end
    P.each(plan, function(p)
        local state, detail = PC.state(p)
        out.n = out.n + 1
        if state == "done" or st.placed[p] then
            out.done = out.done + 1
            return
        end
        out.left = out.left + 1
        local code, sk = codeOf(p, state, detail)
        -- 在等同格地板的地面覆蓋（狀態 ok）：照那片地板沒蓋的原因說；地板的料在材料箱裡是地板的事，這片是等它先蓋好
        local f = not code and st.held and st.held[p]
        if f then
            local fs, fd = PC.state(f)
            code, sk = codeOf(f, fs, fd)
            if code == "IN_BOX" then code = "WAIT" end
        end
        -- 樓上還沒有格子時是 WAIT（PlanCheck：等同格的地板；地面覆蓋、家具、掛件這些要同格地板的種類都是，Place.emptyOk）：
        -- 同格的地板看完整張才知道，先記著
        if code == "WAIT" then
            local id = resolve(p)
            local k = id and cachedKind(id)
            if k and k ~= "roof" and k ~= "floor" and k ~= "dig" and not Entry.EDGE[k] then
                waits = waits or {}
                waits[#waits + 1] = p
                return
            end
        end
        tally(code, sk)
    end)
    if waits then
        local floors = {}
        P.each(plan, function(p)
            if st.placed[p] or PC.state(p) == "done" then return end
            local id, x, y, z, d = resolve(p)
            if id and x and cachedKind(id) == "floor" then
                for _, c in ipairs(footOf(id, d)) do floors[cellKey(x + c[1], y + c[2], z + c[3])] = p end
            end
        end)
        for _, p in ipairs(waits) do
            local code, sk = "WAIT", nil
            local _, x, y, z = resolve(p)
            local f = x and floors[cellKey(x, y, z)]
            if f then
                local fs, fd = PC.state(f)
                local fc, fsk = codeOf(f, fs, fd)
                if fc and fc ~= "IN_BOX" then code, sk = fc, fsk end
            end
            tally(code, sk)
        end
    end
    if m then
        for ft, n in pairs(m.need or {}) do
            local have = ((m.have or {})[ft] or 0) + ((m.box or {})[ft] or 0)
            if n > have then out.short.need[ft] = n - have end
        end
        for _, t in ipairs(m.tools or {}) do
            if not t.has then out.short.tools[#out.short.tools + 1] = t.tag end
        end
    end
    return out
end

-- 停下後藍圖還在地上就隔 STOCK_MS 重算：補了料、改了材料箱，面板的狀態行才不會還寫停下那時的。藍圖收起、換掉時沿用那一份。
-- 選用參數同 buildSummary
function Runner.summary(...)
    local m = ...
    local t, PM = getTimestampMs(), B.PlanMode
    local here = st.plan and PM and PM.plan and PM.plan() == st.plan
    local every = active() and 1000 or here and Runner.STOCK_MS
    if summary and (not every or (summaryAt and t >= summaryAt and t - summaryAt < every)) then return summary end
    -- 停下後照現況說：這一輪跳過的原因（那時缺工具、缺料）與剛蓋好的記號都過期了，Runner.start 也會清
    if not active() then st.skip, st.placed = {}, {} end
    summary, summaryAt = buildSummary(m), t
    return summary
end

local function summaryLines(s)
    local lines = {}
    if s.short.n > 0 then
        local what = Messages.missing(s.short.need, s.short.tools)
        lines[#lines + 1] = getText("IGUI_MBLD_Run_Short", tostring(s.short.n), what)
    end
    if s.skill.n > 0 then lines[#lines + 1] = getText("IGUI_MBLD_Run_Skill", tostring(s.skill.n)) end
    -- 件數多的在前（逐筆插入，不用 table.sort）
    local rows, blocked = {}, {}
    for code, n in pairs(s.blocked) do
        if code == "WALK" then code = "UNREACHABLE" end -- 同一句，合起來算
        blocked[code] = (blocked[code] or 0) + n
    end
    for code, n in pairs(blocked) do
        local i = #rows + 1
        while i > 1 and (rows[i - 1].n < n or (rows[i - 1].n == n and rows[i - 1].code > code)) do
            rows[i] = rows[i - 1]
            i = i - 1
        end
        rows[i] = { code = code, n = n }
    end
    for _, r in ipairs(rows) do
        lines[#lines + 1] = getText("IGUI_MBLD_Run_Count", tostring(r.n), Runner.codeText(r.code))
    end
    for i, why in pairs(s.boxes) do
        lines[#lines + 1] = getText("IGUI_MBLD_Run_Box", tostring(i), getText("IGUI_MBLD_RunBox_" .. why))
    end
    return lines
end

-- ---------------------------------------------------------------- 狀態切換

local function cancelOurs()
    local p = st.player
    if not p then return end
    st.batch = nil -- 先清掉：Queue.cancel 會同步叫 onDone，那時不再當成這一批停下
    -- 拿料的動作還在佇列才清：玩家自己動手時本 MOD 的建造、拆除、配方已經清掉它們、換成玩家的動作（Client.build 等）
    local f = st.fetch
    st.fetch = nil
    for _, a in ipairs(f and f.actions or {}) do
        if ISTimedActionQueue.hasAction(a) then
            ISTimedActionQueue.clear(p)
            break
        end
    end
    Queue.cancel(p, "plan")
    local R = B.Recipes
    if R and R.stopCells then
        local ok, err = pcall(R.stopCells, p)
        if not ok then print(LOG .. "runner stopCells failed: " .. tostring(err)) end
    end
end

local function halt(state, code, ...)
    local detail, extra, quiet = ...
    if not active() and st.state ~= "paused" then return end
    cancelOurs()
    st.state, st.reason, st.detail, st.extra = state, code, detail, extra
    -- 全部蓋好時藍圖已經收起（PM.clear 在 halt 之前）：沿用收起前算的那一份，通知的片數才是這張的。LEFT 也是剛算好的那份
    local plan = B.PlanMode and B.PlanMode.plan and B.PlanMode.plan()
    if (plan and code ~= "LEFT") or not summary then summary = buildSummary() end
    summaryAt = getTimestampMs()
    if not quiet and st.player then
        local lines = {}
        -- 有片因為背不動先放著（st.later）才收尾：通知第一句直接說，不埋在材料箱那行（使用者 2026-12-03 裁定；導覽試跑
        -- tour-build 背不動時只看得到材料頁一行小字）
        if code == "LEFT" then
            for _ in pairs(st.later) do -- Kahlua 沒有 next
                lines[1] = getText("IGUI_MBLD_Run_Heavy")
                break
            end
        end
        lines[#lines + 1] = reasonText(code, detail, extra)
        if code == "LEFT" then
            for _, l in ipairs(summaryLines(summary)) do lines[#lines + 1] = l end
        end
        -- 片數照這一份總結（伺服器回蓋好、PlanCheck 還沒重查的也算；PlanCheck.counts 在藍圖收起或改過還沒同步時是 0）。
        -- 藍圖不在了、也沒有收起前的那一份（PLAN_GONE）：只寫「照圖蓋」，不寫 0／0
        local title = summary.n > 0 and getText("IGUI_MBLD_Run_Progress", tostring(summary.done), tostring(summary.n))
            or getText("IGUI_MBLD_Run_Title")
        -- 通知只照寬度斷行，不認換行或 <LINE>（UI 框架 Toast 的 wrapText）：幾段用空白接
        Messages.toast(st.player, table.concat(lines, " "), title, 12)
    end
    notify()
end

-- 暫停（蓋好的保留）。reason 省略＝玩家按了暫停。參數用 ... 接：Kahlua 少傳的參數不保證是 nil（家族 pitfalls）
function Runner.pause(...)
    if not active() then return end
    local reason, detail, extra = ...
    halt("paused", reason or "PAUSE", detail, extra, reason == nil)
end

function Runner.stop(...)
    local reason = ...
    if not active() and st.state ~= "paused" then return end
    halt("done", reason or "STOP", nil, nil, reason == nil)
end

-- 玩家用本 MOD 的入口自己動手（配方單放、拖一排、牆面油漆）：入口在排玩家的動作之前叫，照圖蓋暫停 MANUAL。
-- 照圖蓋自己送的配方走 Recipes.runCells，不經過這些入口；分割畫面的另一位玩家動手不算
function Runner.manual(player)
    if active() and player == st.player then halt("paused", "MANUAL") end
end

-- "idle"｜"pick"｜"build"｜"fetch"｜"paused"｜"done"（內部的 check、讓位走開的那幾步對外算 build）
function Runner.state() return (st.state == "check" or (st.state == "fetch" and st.asideFor ~= nil)) and "build" or st.state end

-- 暫停或結束的原因：碼, 給玩家看的一句；沒有回 nil
function Runner.reason()
    if not st.reason or active() then return nil end
    return st.reason, reasonText(st.reason, st.detail, st.extra)
end

function Runner.progress()
    local c = B.PlanCheck and B.PlanCheck.counts and B.PlanCheck.counts()
    return { done = c and c.done or 0, total = c and c.n or 0, name = st.batch and itemName(st.batch.id) or nil }
end

function Runner.changed(fn)
    listeners[#listeners + 1] = fn
end

-- ---------------------------------------------------------------- 材料箱

-- 一格上第 index 個容器（照物件順序、再照物件裡的容器順序數，從 0 起）。
-- shortcut：同一格的容器增減後編號會移到別的容器；同一格疊兩個以上容器時才會碰到，要更穩時改記容器種類比對
local function containerAt(sq, index)
    local objs = sq:getObjects()
    local k = 0
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        for ci = 0, o:getContainerCount() - 1 do
            if k == index then return o:getContainerByIndex(ci), o end
            k = k + 1
        end
    end
    return nil
end

local function indexOf(container)
    local obj = container and container:getParent()
    local sq = obj and obj:getSquare()
    if not sq then return nil end
    local objs = sq:getObjects()
    local k = 0
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        for ci = 0, o:getContainerCount() - 1 do
            if o:getContainerByIndex(ci) == container then return sq:getX(), sq:getY(), sq:getZ(), k end
            k = k + 1
        end
    end
    return nil
end

-- PlanStore 的整份狀態（讀檔錯誤當沒有）
local function loadStore()
    local ok, state = pcall(B.PlanStore.load)
    if ok and type(state) == "table" then return state end
    return {}
end

local function boxKey(b) return b.x .. "," .. b.y .. "," .. b.z .. "," .. b.index end

-- 點名的材料箱：{ { x, y, z, index }… }（每次從 PlanStore 讀，PlanMode 改寫同一個檔也不會錯過）
function Runner.boxes()
    return loadStore().boxes or {}
end

-- 這個容器是第幾個點名的材料箱，沒有回 nil
function Runner.boxOf(container)
    local x, y, z, k = indexOf(container)
    if not x then return nil end
    for i, b in ipairs(Runner.boxes()) do
        if b.x == x and b.y == y and b.z == z and b.index == k then return i end
    end
    return nil
end

-- 點名一個容器；回它是第幾個，或 nil, 原因碼（不是世界上的容器、寫檔失敗）
function Runner.addBox(container)
    local x, y, z, k = indexOf(container)
    if not x then return nil, "NOT_BOX" end
    local state = loadStore()
    state.boxes = state.boxes or {}
    for i, b in ipairs(state.boxes) do
        if b.x == x and b.y == y and b.z == z and b.index == k then return i end
    end
    local b = { x = x, y = y, z = z, index = k }
    state.boxes[#state.boxes + 1] = b
    local ok, why = B.PlanStore.save(state)
    if not ok then return nil, why end
    st.bad[boxKey(b)], summaryAt = nil, nil -- 重新點名＝再試一次；總結跟著重算
    notify()
    return #state.boxes
end

function Runner.removeBox(i)
    local state = loadStore()
    local boxes = state.boxes or {}
    if type(i) ~= "number" or not boxes[i] then return false end
    table.remove(boxes, i)
    state.boxes = boxes
    local ok = B.PlanStore.save(state)
    summaryAt = nil
    notify()
    return ok == true
end

-- 照原版的拿取規則（ISInventoryPage.lua:1685 別人的安全屋不列、:1744 上鎖的 IsoThumpable 不能開）；
-- 其他（容器不收、拿不走、負重）在原版搬運動作的 isValid 再擋（ISInventoryTransferAction.lua:11-126）
local function openBox(player, b)
    local sq = getCell():getGridSquare(b.x, b.y, b.z)
    if not sq then return nil, "FAR" end
    local container, obj = containerAt(sq, b.index)
    if not container then return nil, "GONE" end
    if isClient() and SafeHouse and SafeHouse.isSafehouseAllowLoot and not SafeHouse.isSafehouseAllowLoot(sq, player) then
        return nil, "SAFEHOUSE"
    end
    if instanceof(obj, "IsoThumpable") and obj:isLockedToCharacter(player) then return nil, "LOCKED" end
    return container
end

Runner.STOCK_MS = 5000
local RECOUNT = 20 -- 一次最多重數幾個到期的箱子（最多 100 箱：每秒問一次，5 秒輪完，不擠在同一幀）
local counted = {} -- boxKey → 上次數的那份
local turn = 0 -- 上次重數到第幾個箱子：下次從後面那個接著，隔很久才問一次時後面的箱子也輪得到

-- 點名的材料箱現在有什麼：{ boxes＝Runner.boxes(), why＝{ [第幾個]＝拿不到的原因碼 }, list＝打得開的 { c＝容器, n＝Materials.count,
-- size, at }…（一個都沒點名時是 nil） }。容器與件數沒變就沿用上次數的（面板每秒問一次），同件數換了東西 STOCK_MS 後才重數
-- （箱子多時再慢幾秒）。走不過去、上次沒拿到的照樣算（箱子裡真的有），原因照樣列；換了一張藍圖就不列上一輪的
function Runner.stock(player)
    local out, keep, now, due = { boxes = Runner.boxes(), why = {} }, {}, getTimestampMs(), 0
    local PM = B.PlanMode
    local same = PM and PM.plan and PM.plan() == st.plan
    local total, from = #out.boxes, turn
    for k = 1, total do
        local i = (from + k - 1) % total + 1
        local b = out.boxes[i]
        out.list = out.list or {}
        local key = boxKey(b)
        local c, why = openBox(player, b)
        if c then
            local e, size = counted[key], c:getItems():size()
            local old = e and due < RECOUNT and math.abs(now - e.at) >= Runner.STOCK_MS
            if old then due, turn = due + 1, i end
            if not e or e.c ~= c or e.size ~= size or old then
                e = { c = c, n = Materials.count(c), size = size, at = now }
            end
            keep[key], out.list[#out.list + 1] = e, e
            local bad = same and st.bad[key]
            if bad == "NO_ROOM" or bad == "FAILED" then why = bad end
        end
        out.why[i] = why
    end
    counted = keep
    return out
end

-- 這一批要的種類各最多幾件（sets＝{ { [鍵]＝數量 }… }，一片一組；鍵＝Materials.keyOf，要全新的帶 Materials.FULL；
-- 照次數收的鍵帶 Materials.USE、數量是次數）；要釘子時另算幾盒釘子盒
local function wanted(sets)
    local want = {}
    for _, set in ipairs(sets) do
        for ft, n in pairs(set) do want[ft] = (want[ft] or 0) + n end
    end
    if want[NAILS] then want[NAILS_BOX] = (want[NAILS_BOX] or 0) + math.ceil(want[NAILS] / PER_BOX) end
    return want
end

-- 一個箱子裡這一批要的東西：{ it, ft＝要的鍵, type＝fullType, c＝這個箱子 }…，每種最多記要的件數，無關的東西不進表。
-- 能不能當材料照伺服器扣料的同一套（Materials.whole、要全新的 Materials.pristine）：要全新的那份（鍵帶 Materials.FULL）先收
-- 全新的，滿了才算一般的那份。照次數收的（use＝Materials.USE 的鍵）用過的也收（同伺服器的 findUses），每一件都記、不限件數；
-- 滿的（big）另記它也能當的整件鍵（whole、full），由 choose 挑：先分給一邊的話，那組缺別種料時另一組也拿不到
local function scan(c, want)
    local found, n, FULL, USE = {}, {}, Materials.FULL, Materials.USE
    local items = c.container:getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local ft = it:getFullType()
        if want[USE .. ft] and it:getCurrentUses() > 0 then
            local big = Materials.whole(it)
            found[#found + 1] = { it = it, use = USE .. ft, big = big, whole = want[ft] and big and ft or nil,
                full = want[FULL .. ft] and Materials.pristine(it) and FULL .. ft or nil, type = ft, c = c }
        else
            local key
            if want[FULL .. ft] and (n[FULL .. ft] or 0) < want[FULL .. ft] and Materials.pristine(it) then
                key = FULL .. ft
            elseif want[ft] and (n[ft] or 0) < want[ft] and Materials.whole(it) then
                key = ft
            end
            if key then
                n[key] = (n[key] or 0) + 1
                found[#found + 1] = { it = it, ft = key, type = ft, c = c }
            end
        end
    end
    return found
end

-- 照次數收的（q＝{ e… }，e.u＝剩幾次、e.w＝重量）裡沒被挑走、在 box 裡（沒給＝哪個箱子都行）的，湊得到 n 次、總重最輕的那幾件：
-- 0/1 背包，best[j]＝湊到 j 次（n 以上都算 n）最輕的挑法，節點 { w, u, p, e, from } 串回去就是挑的那幾件。同重先挑剛好用完的
-- （剩的會一直占負重），再來先找到的（近的箱子）。save＝還沒蓋的片（不只這一批）一共要幾件整的：滿的多出這個數的照輕重挑，
-- 剩這幾件時先少拆（p＝比輕重用的分數，一件加 KEEP），拆了那幾片就蓋不成。湊不到回 nil
local KEEP = 1000000
local function lightest(q, taken, n, box, save)
    if #q * n > 20000 then
        -- shortcut: 次數和件數都很多時（例：一片 1,000 次、箱子裡 50 件）照箱子近到遠拿，不挑最輕的，免得卡住畫面；
        -- 有人因此背不動時再改成先拿滿的
        local got = { w = 0, u = 0, p = 0 }
        for _, e in ipairs(q) do
            if got.u >= n then break end
            if not taken[e] and (not box or e.c == box) then got = { w = got.w + e.w, u = got.u + e.u, p = 0, e = e, from = got } end
        end
        return got.u >= n and got or nil
    end
    local free = -save -- 可以拆的滿的還有幾件；這一趟已經挑給整件的，要留的也跟著少一件
    for _, e in ipairs(q) do
        if e.big and taken[e] ~= "use" then free = free + 1 end
    end
    local best = { [0] = { w = 0, u = 0, p = 0 } }
    for _, e in ipairs(q) do
        if not taken[e] and (not box or e.c == box) then
            local p = e.w
            if e.big then
                if free <= 0 then p = p + KEEP end
                free = free - 1
            end
            for j = n - 1, 0, -1 do
                local s = best[j]
                if s then
                    local k = math.min(n, j + e.u)
                    local t = best[k]
                    if not t or s.p + p < t.p or (s.p + p == t.p and t.u > n and s.u + e.u == n) then
                        best[k] = { w = s.w + e.w, u = s.u + e.u, p = s.p + p, e = e, from = s }
                    end
                end
            end
        end
    end
    return best[n]
end

-- 挑到的東西在哪些箱子裡，這一趟去最近的那個
local function nearestBox(picks)
    local c = picks[1].c
    for _, g in ipairs(picks) do
        if g.c.o.d < c.o.d then c = g.c end
    end
    return c
end

-- 從能開的點名箱子（cands，近的在前）挑這一批缺的，一片一組、照蓋的順序。
-- 一組要的東西在這些箱子裡湊得齊、整組背得動才挑：照箱子裡的順序拿到滿的話只會拿到排前面那一種（負重剩 6 拿兩片
-- 木板就滿），一片都配不齊。重量照真的那幾件算（另一個箱子只有釘子盒時算整盒）。
-- 箱子只掃一遍記在 c.found：前面的箱子走不到、重新挑時不重掃。
-- must＝前幾組是現在要蓋的；後面的是順便拿的：要蓋的全湊齊了才拿，而且只拿這一趟去的那個箱子裡的（先去別的箱子的話，
-- 要蓋的還是缺料，負重又被占掉，反而多跑），有一組湊不齊就到此為止（evaluate 算後面那幾組缺多少時，當前面的都蓋了）。
-- save＝{ [fullType]＝還沒蓋的片一共要幾件整的 }（見 lightest）。
-- 回 挑到的 { it, ft, c }…、要蓋的有沒有背不動的組、挑到的是第幾組
local function choose(player, cands, sets, want, must, save)
    local stock, at, have, USE = {}, {}, {}, Materials.USE -- at＝各種類挑到第幾個，have＝收了幾件
    local function put(key, e)
        if not stock[key] then stock[key], at[key] = {}, 1 end
        stock[key][#stock[key] + 1] = e
    end
    for _, c in ipairs(cands) do
        c.found = c.found or scan(c, want)
        for _, e in ipairs(c.found) do
            if e.use then
                -- 照次數收的每一件都收，次數、重量這次挑之前現讀（c.found 會留到下次挑）
                e.u, e.w = e.it:getCurrentUses(), e.it:getUnequippedWeight()
                put(e.use, e)
                if e.whole then put(e.whole, e) end
                if e.full then put(e.full, e) end
            elseif (have[e.ft] or 0) < want[e.ft] then
                put(e.ft, e)
                have[e.ft] = (have[e.ft] or 0) + 1
            end
        end
    end
    local room = player:getMaxWeight() - player:getInventory():getCapacityWeight()
    -- spare＝已挑的釘子盒還能抵幾根釘子，bag＝已挑的照次數收的還剩幾次（鍵同 set），taken＝已挑的那幾件（"whole" 當整件、
    -- "use" 照次數）；都等那一組挑定了才記（taken 先記，那一組不要了再放回）
    local out, heavy, spare, bag, taken, fit = {}, false, 0, {}, {}, {}
    local box
    -- 一組要的那幾件（any＝滿的也照輕重挑）。回 挑到的、總重、各種類挑到第幾個、釘子盒剩幾根、湊齊了沒、照次數收的剩幾次
    local function gather(set, any)
        local got, w, to, left, full, rest = {}, 0, {}, spare, true, {}
        for ft, n in pairs(set) do
            if ft:sub(1, #USE) ~= USE and ft ~= NAILS then
                local q, k = stock[ft], at[ft]
                while n > 0 and q and q[k] do
                    if not taken[q[k]] then
                        got[#got + 1], taken[q[k]] = q[k], "whole"
                        w, n = w + q[k].it:getUnequippedWeight(), n - 1
                    end
                    k = k + 1
                end
                to[ft] = k
                if n > 0 then full = false end
            end
        end
        for ft, n in pairs(set) do
            if ft:sub(1, #USE) == USE then
                -- 照次數收的（等整件的挑完）：先用前面幾組挑的剩的，再挑湊得齊、總重最輕的那幾件（lightest）
                local r = bag[ft] or 0
                local t = math.min(n, r)
                n, r = n - t, r - t
                local pick = n > 0 and lightest(stock[ft] or {}, taken, n, box, not any and save[ft:sub(#USE + 1)] or 0)
                if pick and not (box and pick.p >= KEEP) then -- 順便拿的不拆要留的滿件：別的箱子可能有拆過的
                    w, r = w + pick.w, r + pick.u - n
                    while pick.e do got[#got + 1], taken[pick.e], pick = pick.e, "use", pick.from end
                elseif n > 0 then
                    full = false
                end
                rest[ft] = r
            end
        end
        -- 釘子放最後：先用已挑的釘子盒剩的，再挑散的，再挑整盒（這一組自己也要整盒時不挑同一盒）
        local n = set[NAILS] or 0
        if n > 0 then
            local t = math.min(n, left)
            n, left = n - t, left - t
            local q, k = stock[NAILS], at[NAILS]
            while n > 0 and q and q[k] do
                got[#got + 1], w, k, n = q[k], w + q[k].it:getUnequippedWeight(), k + 1, n - 1
            end
            to[NAILS] = k
            q, k = stock[NAILS_BOX], to[NAILS_BOX] or at[NAILS_BOX]
            while n > 0 and q and q[k] do
                t = math.min(n, PER_BOX)
                got[#got + 1], w, k, n, left = q[k], w + q[k].it:getUnequippedWeight(), k + 1, n - t, left + PER_BOX - t
            end
            to[NAILS_BOX] = k
            if n > 0 then full = false end
        end
        for _, g in ipairs(got) do
            if box and g.c ~= box then full = false end
        end
        return got, w, to, left, full, rest
    end
    for i, set in ipairs(sets) do
        if i > must then
            if #fit < i - 1 then break end
            box = box or nearestBox(out)
        end
        local got, w, to, left, full, rest = gather(set, false)
        if full and w > room and not box then -- 整組（連釘子盒）背不動：放回去，改挑最輕的再看一次
            for _, g in ipairs(got) do taken[g] = nil end
            got, w, to, left, full, rest = gather(set, true)
        end
        if full and w > room then
            heavy = heavy or i <= must
        elseif full then
            fit[#fit + 1] = i
            for _, g in ipairs(got) do out[#out + 1] = g end
            for ft, k in pairs(to) do at[ft] = k end
            for ft, r in pairs(rest) do bag[ft] = r end
            room, spare = room - w, left
        end
        if fit[#fit] ~= i then
            for _, g in ipairs(got) do taken[g] = nil end
        end
    end
    return out, heavy, fit
end

-- 箱子這一趟不能用：why 列進總結。hard＝這一輪都不再試（不見、鎖住、走不到）；沒有要的、背不動只是這一批的事
local function boxFailed(o, why, hard)
    if hard then st.bad[boxKey(o.b)] = why end
    st.badIndex = st.badIndex or {}
    st.badIndex[o.i] = why
end

-- 這一批缺的去點名的箱子拿：能開的箱子一起看，這一趟去拿得到東西的裡面最近的那個，走過去並排搬運動作。
-- 回 true＝開始拿了, 沒開始時是不是因為背不動, 這一趟湊齊的是第幾組（choose 的 fit）
local function startFetch(player, sets, must)
    local boxes = Runner.boxes()
    local px, py = player:getX(), player:getY()
    local order = {}
    for i, b in ipairs(boxes) do
        if not st.bad[boxKey(b)] then
            local d = (b.x + 0.5 - px) ^ 2 + (b.y + 0.5 - py) ^ 2
            local k = #order + 1
            while k > 1 and order[k - 1].d > d do
                order[k] = order[k - 1]
                k = k - 1
            end
            order[k] = { b = b, i = i, d = d }
        end
    end
    local cands = {}
    for _, o in ipairs(order) do
        local container, why = openBox(player, o.b)
        if container then
            cands[#cands + 1] = { container = container, o = o }
        else
            boxFailed(o, why, true)
        end
    end
    local inv, want, save = player:getInventory(), wanted(sets), {}
    for key in pairs(want) do
        if key:sub(1, #Materials.USE) == Materials.USE then
            save = planCheck().materials(player).need -- 有照次數收的才算：整張圖掃一次
            break
        end
    end
    while cands[1] do
        local picks, heavy, fit = choose(player, cands, sets, want, must, save)
        if not picks[1] then
            -- 各箱子的原因是這一批的概括：有要的東西但背不動＝HEAVY，其餘＝EMPTY
            for _, c in ipairs(cands) do boxFailed(c.o, heavy and c.found[1] and "HEAVY" or "EMPTY", false) end
            return false, heavy
        end
        local c = nearestBox(picks)
        if luautils.walkToContainer(c.container, player:getPlayerNum()) then
            local before, actions = {}, {}
            for _, g in ipairs(picks) do
                if g.c == c then
                    before[g.type] = inv:getCountTypeRecurse(g.type)
                    actions[#actions + 1] = ISInventoryTransferAction:new(player, g.it, c.container, inv)
                    ISTimedActionQueue.add(actions[#actions])
                end
            end
            st.fetch = { box = c.o.b, i = c.o.i, before = before, actions = actions }
            if st.badIndex then st.badIndex[c.o.i] = nil end
            return true, false, fit
        end
        boxFailed(c.o, "NO_ROOM", true)
        for k, x in ipairs(cands) do
            if x == c then
                table.remove(cands, k)
                break
            end
        end
    end
    return false, false
end

-- 拿料的動作做完：一件都沒拿到（上鎖、安全屋、被別人拿走…原版動作的 isValid 擋下）就跳過這個箱子
local function fetchDone(player)
    local f = st.fetch
    st.fetch = nil
    if not f then return end
    local inv, got = player:getInventory(), false
    for ft, n in pairs(f.before) do
        if inv:getCountTypeRecurse(ft) > n then got = true end
    end
    if not got then
        st.bad[boxKey(f.box)] = "FAILED"
        st.badIndex = st.badIndex or {}
        st.badIndex[f.i] = "FAILED"
    end
end

-- ---------------------------------------------------------------- 挑批

local function skip(p, code, ...)
    local extra = ...
    st.skip[p] = { code = code, extra = extra }
end

-- 有變動的片：PlanCheck 重查那一格與上下一層、四鄰（上層地板與屋頂靠它們撐，PlanCheck.touch）
local function touch(x, y, z)
    local PC = planCheck()
    if PC and PC.touch then PC.touch(x, y, z) end
end

-- 這一輪開始後藍圖改過（片的增刪、搬、轉、換項目都會加 rev；原點換了＝整張搬了）：送出的批次結果不能再對到片上
local function planChanged()
    local PM = B.PlanMode
    local ox, oy, oz
    if PM and PM.origin then ox, oy, oz = PM.origin() end
    return st.plan.rev ~= st.rev or ox ~= st.ox or oy ~= st.oy or oz ~= st.oz
end

local function perBatch()
    return math.max(1, math.floor(tonumber(Entry.settings().MaxCellsPerDrag) or 32))
end

-- 這台客戶端最近一個限流窗送過的請求已經到上限減 RATE_SPARE：這時不送
local function rateFull(t)
    local C = B.Client
    return C.recentSends(t) >= C.RATE_MAX - RATE_SPARE
end

-- 走不過去多半是隔著一扇窗：玩家蓋的窗框裡窗關著，引擎尋路照樣當它走得過去（SquareUpdateTask.isWindowUnblocked 先看到窗框），
-- 角色走到窗前原地踏步約 8 秒才停（1225 實機探針：路徑 9,9 → 10,9 穿過關著的窗；多人那輪在窗外連著試了 23 片，都跳過）。
-- 引擎改不了，所以：
-- - 在同一個地方走不過去 STUCK_MIN 次，SIDE 格內隔著牆、窗的家具與掛件先不挑，去蓋別處；人離開超過 STUCK_LEAVE 格或換樓層就照舊
-- - 隔著牆、窗走不過去的片（st.cut），人之後走到同一側、就在旁邊時再試一次。地板不試：同一格的標線、髒污可能已經先蓋上去，
--   換地板會把它們拆掉
local SIDE, STUCK_MIN, STUCK_LEAVE = 6, 2, 3
local STEPS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function cellOf(player)
    return math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
end

local function apart(x1, y1, x2, y2) return math.max(math.abs(x1 - x2), math.abs(y1 - y2)) end

-- 蓋這一片時人站在哪一層：樓上的站在正下方蓋（Client.walkNear），建造配方的站同一層
local function standZ(id, z, pz) return z > pz and id:sub(1, #RECIPE) ~= RECIPE and z - 1 or z end

-- 人旁邊 SIDE 格內、直直走就到的格子（最多繞一格）：牆、關著的門窗擋著的不算；要繞遠路的也不算，那種引擎會挑穿過窗的近路。
-- 只走四個正方向：斜的 canReachTo 會漏掉窗框牆（Recipes.lua 找木窗站位那段）
local function sideOf(px, py, pz)
    local cell = getCell()
    local seen, queue, head = { [cellKey(px, py, pz)] = 0 }, { cell:getGridSquare(px, py, pz) }, 1
    while queue[head] do
        local sq = queue[head]
        head = head + 1
        local x, y = sq:getX(), sq:getY()
        local n = seen[cellKey(x, y, pz)] + 1
        for _, d in ipairs(STEPS) do
            local nx, ny = x + d[1], y + d[2]
            local k = cellKey(nx, ny, pz)
            if not seen[k] and apart(nx, ny, px, py) <= SIDE and n <= math.abs(nx - px) + math.abs(ny - py) + 2 then
                local nsq = cell:getGridSquare(nx, ny, pz)
                if nsq and sq:canReachTo(nsq) then
                    seen[k] = n
                    queue[#queue + 1] = nsq
                end
            end
        end
    end
    return seen
end

-- 記下走不過去的那一片：c＝要蓋的那片；px, py, pz＝那時人站的格子
local function stuckAt(c, px, py, pz)
    skip(c.p, "WALK")
    if c.seg > 1 and not st.again[c.p] and (apart(c.x, c.y, px, py) > SIDE
        or not sideOf(px, py, pz)[cellKey(c.x, c.y, standZ(c.id, c.z, pz))]) then
        c.sk = st.skip[c.p]
        st.cut[#st.cut + 1] = c
    end
    local s = st.stuck
    if not s or s.z ~= pz or apart(s.x, s.y, px, py) > STUCK_LEAVE then
        s = { x = px, y = py, z = pz, n = 0 }
        st.stuck = s
    end
    s.n = s.n + 1
end

-- 開始挑之前：st.cut 裡現在在同一側的可以挑（st.again），還沒輪到它人又走開了就收回，不從走不到的那一側去試。
-- 回 (人站的格子 x, y, 同一側的格子, 樓層)：旁邊隔著牆、窗的先不挑；nil＝照舊
local function lookAround(player)
    if not st.stuck and not st.cut[1] then return nil end
    local px, py, pz = cellOf(player)
    local s, side = st.stuck, nil
    if s and (s.z ~= pz or apart(s.x, s.y, px, py) > STUCK_LEAVE) then st.stuck, s = nil, nil end
    for i = #st.cut, 1, -1 do
        local c = st.cut[i]
        if st.placed[c.p] or (st.again[c.p] and st.skip[c.p]) then -- 蓋好了，或再試過還是不行
            st.cut[i] = st.cut[#st.cut]
            st.cut[#st.cut] = nil
        else
            -- 已經為它去拿了料的照試：箱子多半在 6 格外，收回就白拿了
            local on = st.again[c.p] == "fetch"
            if not on and apart(c.x, c.y, px, py) <= SIDE then
                side = side or sideOf(px, py, pz)
                on = side[cellKey(c.x, c.y, standZ(c.id, c.z, pz))] ~= nil
            end
            if not on then st.again[c.p], st.skip[c.p] = nil, c.sk elseif not st.again[c.p] then st.again[c.p], st.skip[c.p] = true, nil end
        end
    end
    if s and s.n >= STUCK_MIN then return px, py, side or sideOf(px, py, pz), pz end
end

-- 這一片先不挑嗎（lookAround 有回同一側的格子時才問）：記在 sc.aside，沒有別的可挑時照挑
local function setAside(sc, id, x, y, z)
    if segmentOf(id) ~= LAST_SEGMENT or apart(x, y, sc.cx, sc.cy) > SIDE or sc.side[cellKey(x, y, standZ(id, z, sc.cz))] then
        return false
    end
    sc.aside = true
    return true
end

-- 挑片一幀最多看幾片：大藍圖分幾幀看完（4,096 片 8 幀），一幀的成本不隨藍圖大小長。實機 4,096 片一次看完，一幀
-- 17 ms（能蓋的約 100 片）到 32 ms（約 4,000 片都能蓋）（E2EPerf11 重量 fc52b53 的 bigRun）
Runner.PICK_CHUNK = 512

local LATER = 1e9 -- 排序用的位移：比任何 key（蛇形序號、距離平方）都大

-- 片的 o → 請求的疊放：1＝同格放置、2＝放到檯面上
local function overlapOf(o)
    return o == 2 and 2 or (o == 1 or o == true)
end

-- 世界座標這一格在這一輪蛇形順序（st.snake）的序號：第 r 排（從起點角那一排數）偶數排順著走、奇數排倒著走
local function snakeKey(x, y)
    local s = st.snake
    local r = s.fy and (s.y1 - y) or (y - s.y0)
    local k = s.fx and (s.x1 - x) or (x - s.x0)
    if r % 2 == 1 then k = s.w - 1 - k end
    return r * s.w + k
end

-- 比順序：段、層、key 都小的在前
local function before(s1, z1, k1, s2, z2, k2)
    if s1 ~= s2 then return s1 < s2 end
    if z1 ~= z2 then return z1 < z2 end
    return k1 < k2
end

-- 把 c 照 r 由小到大插進 list（keys＝各片的 r），最多留 max 片。逐筆插入，不用 table.sort（家族規則）
local function insert(list, keys, c, r, max)
    local k = math.min(#list + 1, max)
    while k > 1 and keys[k - 1] > r do
        list[k], keys[k] = list[k - 1], keys[k - 1]
        k = k - 1
    end
    list[k], keys[k] = c, r
end

-- 同一批能收在一起的：同項目、同疊放值（伺服器一個請求只收一種）
local function alike(a, b)
    return a.id == b.id and a.o == b.o and a.needTop == b.needTop
end

-- 牆到屋頂找下一片先看的格子 { dx, dy, 距離平方 }，由近到遠、最遠 3 格：多半這 29 格就找得到，不必看整張
local NEAR = {}
for d = 0, 9 do
    for dx = -3, 3 do
        for dy = -3, 3 do
            if dx * dx + dy * dy == d then NEAR[#NEAR + 1] = { dx, dy, d } end
        end
    end
end

-- 從 best 起一片接一片：下一片是離前一片最近的，那片是別的項目就停（同距離先收同項目）。at＝格 → 那一格的片（c.next 串著）。
-- cand 有給時，3 格內沒有就看整份（一根一根隔很遠的柱子）；沒給就收批，下一批從玩家（這時就在最後那片旁邊）再找最近的
local function chain(at, best, max, cand)
    local list, last, pool = { best }, best, nil
    best.used = true
    while #list < max do
        local near, dist
        for _, h in ipairs(NEAR) do
            if near and (h[3] > dist or alike(near, best)) then break end
            local c = at[cellKey(last.x + h[1], last.y + h[2], last.z)]
            while c do
                if not c.used and c.seg == best.seg and c.due == best.due and (not near or alike(c, best)) then
                    near, dist = c, h[3]
                end
                c = c.next
            end
        end
        if not near and cand then
            if not pool then
                pool = {}
                for _, c in ipairs(cand) do
                    if c.seg == best.seg and c.z == best.z and c.due == best.due then pool[#pool + 1] = c end
                end
            end
            for _, c in ipairs(pool) do
                local d = (c.x - last.x) ^ 2 + (c.y - last.y) ^ 2
                if not c.used and (not near or d < dist or (d == dist and not alike(near, best) and alike(c, best))) then
                    near, dist = c, d
                end
            end
        end
        if not near or not alike(near, best) then break end
        near.used = true
        last = near
        list[#list + 1] = near
    end
    return list
end

-- 去材料箱時同價的算同一種：料一樣，誰先蓋都不會多跑。價錢算不出來的自己一種
local function priceOf(c)
    local key = c.w and c.id .. "|" .. c.w or c.id
    local v = priceCache[key]
    if v == nil then
        local PC = planCheck()
        v = PC and PC.price and PC.price(c.p) or key
        priceCache[key] = v
    end
    return v
end

-- c 用不到去箱子拿回來要給 st.due 的料：先蓋它不會讓那些片缺料
local function free(c)
    local v = priceOf(c)
    if type(v) ~= "table" then return false end
    if st.free[v] == nil then
        local yes = true
        for ft in pairs(v.items) do yes = yes and not st.kept[ft] end
        for ft in pairs(v.uses or NONE) do yes = yes and not st.kept[ft] end
        st.free[v] = yes
    end
    return st.free[v]
end

-- 整張找下一批：可蓋（或缺料而有材料箱）的片裡段最前、層最低、順序最前（key：地板那一段是蛇形序號，其他段是離玩家的
-- 距離；st.due 的片和手上夠蓋又用不到那些料的片排在同段同層的最前面）的那片，再照段收同項目、同層、同疊放值的幾片：
-- 地板照蛇形收到別的項目那片為止，牆到屋頂照 chain，最後一段收整層順序最前的幾片。中間那片被擋、缺料（沒有材料箱）、
-- 太遠時不在 cand 裡，不會讓批次提早斷。地板那一段另外收到第一片還在等這一批的（樓上的片、料已經夠的覆蓋；含那一格）：
-- 這一批蓋好它就能蓋，下一批先挑它，不必整排蓋完再走回來。地面的地板不靠旁邊撐，在等的是被作物這類東西擋住，不算。
-- 建造作弊時每一段都照最後一段的收法：作弊不走路，批次短只會撞限流。
-- 片照 Runner.start 記下的這一輪的片（st.pieces）一幀看 PICK_CHUNK 片，看到一半記在 st.scan、回 "again"，下一幀接著看。
-- settled（PlanCheck 掃描中才給）：只挑它說挑得的片（比它近的片都重算過了）。還不能挑的地板（第 1 段）排在挑到的片之前時
-- 先等（最多 WAIT_MS，掃描看完就不等）：剛擺好就按時先挑掃描剛看過的玩家身邊那幾片，第一批會蓋在藍圖中間；蓋到一半材料
-- 變了的重排裡，下一片多半是剛算過的身邊那片，不等
-- 地面覆蓋（地毯也算）那格還有之後還會蓋的地板（PlanCheck 的 live 加上在等旁邊的片；關掉、缺項目的不算）會換掉時先不挑：
-- 換地板（Place.clearFloor）連掛在舊地板上的覆蓋一起拆，只有地毯掛回（Server.complete 的 rugsOf），先蓋的話料和帳本都白費。
-- 那些格子在看片時記進 sc.floors，看完整張才篩覆蓋；等著的覆蓋記在 st.held（總結照它等的地板說原因）
-- 回 batch，"again"（還沒看完），"wait"（還有片沒算出狀態），或 nil（沒有能蓋的，或能蓋的都還不能挑）。
-- batch.ahead（地板到屋頂才有）：去材料箱時要一起看的片，同一幀才能叫
local function pickBatch(player, plan, settled)
    local PC = planCheck()
    local sc = st.scan
    if not sc then
        sc = { i = 1, cand = {}, floors = {}, held = {}, at = {}, early = {}, waits = {}, boxes = #Runner.boxes() > 0,
            px = player:getX(), py = player:getY() }
        st.scan = sc
        sc.cx, sc.cy, sc.side, sc.cz = lookAround(player)
    end
    local pieces, cand, floors, at, boxes, px, py = st.pieces, sc.cand, sc.floors, sc.at, sc.boxes, sc.px, sc.py
    local best, bk1, bk2, bk3, pendingSeg, hs, hz, hk = sc.best, sc.bk1, sc.bk2, sc.bk3, sc.pendingSeg, sc.hs, sc.hz, sc.hk
    local recheck, side = PC.RECHECK or NONE, sc.side
    local last = math.min(#pieces, sc.i + Runner.PICK_CHUNK - 1)
    for k = sc.i, last do
        local p = pieces[k]
        -- 蓋好的片在 PlanCheck 重查之前狀態還是 ok：記著不再送（疊放的項目再送一次會蓋第二個）。蓋好的、不會再蓋的不看
        local state, code
        if not (st.skip[p] or st.placed[p]) then state, code = PC.state(p) else state = "done" end
        if state == nil or state == "ok" or state == "short" or state == "far"
            or (state == "blocked" and (code == "WAIT" or recheck[code])) then
            local id, x, y, z, d, o, pw = resolve(p)
            if id and x and cachedKind(id) == "floor" then
                for _, f in ipairs(footOf(id, d)) do floors[cellKey(x + f[1], y + f[2], z + f[3])] = p end
            end
            if code == "WAIT" and id and z and z > 0 and not st.later[p] and segmentOf(id) == 1 then
                local w = sc.waits[z]
                if not w then w = {}; sc.waits[z] = w end
                w[#w + 1] = { p = p, id = id, w = pw, raw = snakeKey(x, y) }
            end
            if id and not st.later[p] and (state == nil or state == "ok" or (state == "short" and boxes))
                and not (side and setAside(sc, id, x, y, z)) then
                local seg, due = segmentOf(id), st.due[p] == true
                local raw = seg == 1 and snakeKey(x, y) or (x + 0.5 - px) ^ 2 + (y + 0.5 - py) ^ 2
                local key = due and raw - LATER or raw
                -- 掃描看完、佇列還沒算完時 settled 回 true，還沒算的片 state 是 nil：也算還不能挑（fbF-w-new 第一批 #167）。
                -- 說好的片（st.due）不等重算：人在箱子旁，遠處的片最後才算到；送出前 evaluate 會逐片查
                local early = settled and (state == nil or not (due or settled(x, y, z)))
                if early then sc.early[seg * 100 + z] = true end
                if early and seg == 1 and (not hs or before(seg, z, key, hs, hz, hk)) then hs, hz, hk = seg, z, key end
                if state == nil then
                    if not pendingSeg or seg < pendingSeg then pendingSeg = seg end
                elseif not early then
                    local needTop = o == 2 and PC.needsTop ~= nil and PC.needsTop(plan, p) == true or false
                    local c = { p = p, id = id, x = x, y = y, z = z, d = d, o = o, w = pw, seg = seg, key = key, raw = raw, due = due,
                        needTop = needTop, overlay = cachedKind(id) == "floorOverlay", ok = state == "ok" }
                    cand[#cand + 1] = c
                    if due then sc.due = true end
                    if seg > 1 and seg < LAST_SEGMENT then
                        local cell = cellKey(x, y, z)
                        c.next, at[cell] = at[cell], c
                    end
                    if not c.overlay and (not best or before(seg, z, key, bk1, bk2, bk3)) then
                        best, bk1, bk2, bk3 = c, seg, z, key
                    end
                end
            end
        end
    end
    if last < #pieces then
        sc.i, sc.best, sc.bk1, sc.bk2, sc.bk3, sc.pendingSeg = last + 1, best, bk1, bk2, bk3, pendingSeg
        sc.hs, sc.hz, sc.hk = hs, hz, hk
        return "again"
    end
    st.scan = nil
    for _, c in ipairs(cand) do
        local moved = c.overlay
        if moved then
            c.overlay = floors[cellKey(c.x, c.y, c.z)] or false
            sc.held[c.p] = c.overlay or nil
        end
        if sc.due and not c.due and c.ok and free(c) then c.due, c.key, moved = true, c.key - LATER, true end
        if moved and not c.overlay and (not best or before(c.seg, c.z, c.key, bk1, bk2, bk3)) then
            best, bk1, bk2, bk3 = c, c.seg, c.z, c.key
        end
    end
    st.held = sc.held
    local hold = hs and (not best or before(hs, hz, hk, bk1, bk2, bk3))
    if hold or (pendingSeg and (not best or pendingSeg < bk1)) then
        local t = getTimestampMs()
        st.waitFrom = st.waitFrom or t
        if t < st.waitFrom then st.waitFrom = t end
        if t - st.waitFrom < WAIT_MS then return "wait" end
    end
    st.waitFrom = nil
    if not best then
        if not sc.aside then return nil end
        st.stuck = nil -- 沒有別處可蓋了：先不挑的照挑
        return "again"
    end
    -- 分幀看的途中狀態可能變了（別人剛蓋好同一片：可疊的東西 Check.item 照樣放行，會多蓋一個）：挑到的那片不再是
    -- 能蓋的就整張重看；收好的那一批（最多一批的片數）送出前每片也再問一次
    local function live(p)
        local s = PC.state(p)
        return s == "ok" or (s == "short" and boxes)
    end
    if not live(best.p) then return "again" end
    local garage, one = false, false
    if best.id:sub(1, #RECIPE) ~= RECIPE then
        local e = Entry.resolve(best.id)
        local set = e and e.kind == "door" and Entry.doorSet(e.spr)
        garage = set and set.garage or false
        one = garage or (e and e.kind == "ramp") or false
        if garage and not best.w then
            skip(best.p, "GARAGE_WIDTH")
            return "again"
        end
    end
    -- 車庫門一扇、坡道一組一次（伺服器只收一個錨點，多個回 BAD_REQUEST）
    local max = one and 1 or perBatch()
    local whole, list = bk1 == LAST_SEGMENT or Materials.cheat(player), {}
    if whole or bk1 == 1 then
        -- stop＝同一層別的項目最前面的那片，wait＝從第一片起最前面那片還在等的（用沒加優先權的序號比）。st.due 的批次只停在用不到
        -- 那些料的：別的就算能蓋了也排在 st.due 後面，停了只會切成一片一批
        local stop, wait, keys, id, o, needTop = math.huge, math.huge, {}, best.id, best.o, best.needTop
        local function awaited(c)
            if c.raw >= best.raw and c.raw < wait and (not best.due or free(c)) then wait = c.raw end
        end
        for _, c in ipairs(not whole and sc.waits[bk2] or NONE) do awaited(c) end
        for _, c in ipairs(cand) do
            if c.z == bk2 and c.overlay then
                if c.ok then awaited(c) end
            elseif c.z == bk2 then
                if c.id == id and c.o == o and c.needTop == needTop and c.due == best.due then
                    if not list[max] or c.key < keys[max] then insert(list, keys, c, c.key, max) end
                elseif c.seg == bk1 and c.key < stop then
                    stop = c.key
                end
            end
        end
        -- 第一片一定留著：同一格先後兩張地面覆蓋的 key 相同，全截掉會收成空的一批
        while not whole and #list > 1 and (keys[#list] >= stop or list[#list].raw > wait) do list[#list] = nil end
    else
        -- 這一段這一層還有沒算完的：可能就在附近，不跳過它們去遠處
        list = chain(at, best, max, not sc.early[bk1 * 100 + bk2] and cand or nil)
    end
    local function fresh(l)
        local out = {}
        for _, c in ipairs(l) do
            if live(c.p) then out[#out + 1] = c end
        end
        return out
    end
    local b = { id = best.id, z = best.z, overlap = overlapOf(best.o), needTop = best.needTop or nil, garage = garage, list = fresh(list) }
    -- 去材料箱時一起看的片（最多 perBatch 片）：和這一批同價的（c.mine）照順序全排在前面，一趟載得到的不會比「只拿這個
    -- 項目」少；還有位子才輪到同段同層的別種（配方片不去箱子拿料）
    if not whole then
        b.ahead = function()
            local l, keys, n, price = {}, {}, perBatch(), priceOf(best)
            for _, c in ipairs(cand) do
                if c.seg == bk1 and c.z == bk2 and not c.overlay and c.id:sub(1, #RECIPE) ~= RECIPE then
                    -- 同價的別種手上就夠：替換折抵過，不必為它跑
                    c.mine = c.id == best.id or (not c.ok and priceOf(c) == price)
                    local r = c.mine and c.key or c.key + 2 * LATER
                    if not l[n] or r < keys[n] then insert(l, keys, c, r, n) end
                end
            end
            return fresh(l)
        end
    end
    return b
end

-- list 逐片問 Check.item（同游標預覽：可蓋的照順序扣掉材料，屋頂、地板能靠前面可蓋的撐）。
-- 回 可蓋的 { c, info }…、缺料的片各缺什麼（一片一組；工具與箱子不拿的耗材（Cost.boxable）缺的片不列）、蓋不了的片、第幾組是
-- 哪一片。照次數收的缺幾次照 use: 鍵放進那一組，choose 一件一件挑，前面那件剩的次數給後面的組
local function evaluate(player, list)
    local S = Materials.summary(player, true) -- 不算旁邊的箱子：蓋的位置不一定搆得到，缺的照材料箱去拿
    local work = {}
    for k, v in pairs(S) do work[k] = v end
    work.items = setmetatable({}, { __index = S.items })
    work.uses = setmetatable({}, { __index = S.uses })
    local ok, sets, short, own, planned, USE = {}, {}, {}, {}, {}, Materials.USE
    for _, c in ipairs(list) do
        local a = { c.x, c.y, c.z, c.d, c.w }
        local fine, code, extra, info = pcall(Check.item, player, c.id, c.d, a,
            { preview = true, walk = true, summary = work, planned = planned, overlap = overlapOf(c.o) or nil,
                needTop = c.needTop or nil })
        if not fine then
            print(LOG .. "runner check failed e=" .. tostring(c.id) .. ": " .. tostring(code))
            code, extra, info = "INTERNAL", nil, nil
        end
        local cost = info and (info.replace and { items = info.pay or {}, uses = info.total and info.total.uses,
            strict = info.total and info.total.strict } or info.total)
        if code == nil then
            if cost then Materials.take(work, cost) end
            ok[#ok + 1] = { c = c, a = a, info = info }
            if info and info.entry and (info.entry.kind == "roof" or info.entry.kind == "floor") and info.cells then
                for _, cell in ipairs(info.cells) do planned[B.Place.key(cell.x, cell.y, cell.z)] = true end
            end
        elseif code == "NO_MATERIAL" and cost and extra and extra.need and not (extra.tools and extra.tools[1]) then
            -- Check.item 照同一份 work 算好的差額（原地替換已扣掉舊的退料）
            local set, any, stuck = {}, false, false
            for ft, n in pairs(extra.need) do
                if ft:sub(1, #USE) ~= USE then
                    set[Materials.keyOf(cost, ft)], any = n, true
                elseif B.Cost.boxable(ft:sub(#USE + 1)) then
                    set[ft], any = n, true
                else
                    stuck = true
                end
            end
            if any and not stuck then -- 缺箱子拿不到的（焊條）就蓋不成：不去拿它的料，手上的留給後面的片
                sets[#sets + 1], own[#own + 1] = set, c
                Materials.take(work, cost)
            end
            short[#short + 1] = { c = c, code = code, extra = extra }
        else
            short[#short + 1] = { c = c, code = code, extra = extra, hard = true }
        end
    end
    return ok, sets[1] and sets or nil, short, own
end

-- 玩家腳下那一格上還沒蓋、只被玩家自己擋住的片：PlanCheck 判成 OCCUPIED 的，或這一輪挑批時才發現而跳過的。
-- 那一格還有別人、殭屍或動物就不算。配方片看 Recipes.parts 的每一格（含只擋不畫的格），其他看圖的 Entry.cells。
-- 回 那片, 它佔的格子（IsoGridSquare）；沒有回 nil
local function standingOn(player, plan)
    local here, PC = player:getCurrentSquare(), planCheck()
    if not here or here:getMovingObjects():size() ~= 1 then return nil end
    local hx, hy, hz = here:getX(), here:getY(), here:getZ()
    local found, own
    B.Plan.each(plan, function(p)
        if found or st.stepped[p] or st.placed[p] then return end
        local sk = st.skip[p]
        if sk then
            if sk.code ~= "OCCUPIED" then return end
        else
            local state, detail = PC.state(p)
            if state ~= "blocked" or detail ~= "OCCUPIED" then return end
        end
        local id, x, y, z, d = resolve(p)
        local offs
        if id and id:sub(1, #RECIPE) == RECIPE then
            local R = B.Recipes
            offs = R and R.parts and R.parts(id, d)
        else
            local entry = id and Entry.resolve(id)
            local spr = entry and Entry.face(entry, d)
            offs = spr and Entry.cells(spr)
        end
        if not offs then return end
        local list, hit = {}, false
        for _, o in ipairs(offs) do
            local cx, cy, cz = x + o[1], y + o[2], z + o[3]
            if cx == hx and cy == hy and cz == hz then hit = true end
            local sq = getCell():getGridSquare(cx, cy, cz)
            if sq then list[#list + 1] = sq end
        end
        if hit then found, own = p, list end
    end)
    return found, own
end

-- 照圖蓋自己把人帶到要放東西的那一格上（例如蓋屋頂時站在房裡，接著要在腳下放家具）：走到旁邊再蓋，不回報
-- 「這格有人」。一片只讓一次。回 true＝排了走路（走完由 Runner.tick 請 PlanCheck 重查那一片）
local function stepAside(player, plan)
    local p, own = standingOn(player, plan)
    if not p then return false end
    st.stepped[p] = true
    local to = AdjacentFreeTileFinder.Find(player:getCurrentSquare(), player, own)
    if not to then return false end
    st.skip[p], st.asideFor = nil, p
    ISTimedActionQueue.add(ISWalkToTimedAction:new(player, to))
    return true
end

-- 一批的虛影（同游標放開時 tryBuild 組的 parts）：各格 { x, y, z, sprite, yoff }
local function partsOf(id, list)
    local entry = Entry.resolve(id)
    local parts, scale = {}, Core.getTileScale()
    for i, r in ipairs(list) do
        local a = r.a
        local spr = entry and Entry.face(entry, a[4])
        local set = spr and a[5] and Entry.doorSet(spr)
        local offs = set and Entry.groupCells(set, a[5]) or (spr and Entry.cells(spr)) or {}
        local ps = {}
        for j, o in ipairs(offs) do
            local cell = r.info and r.info.cells and r.info.cells[j]
            local x, y = a[1] + o[1], a[2] + o[2]
            ps[j] = { x, y, a[3] + o[3], Entry.alternate(o[4], x, y), (cell and cell.yoff or 0) * scale }
        end
        parts[i] = ps
    end
    return parts
end

-- 一批結束（Queue 的 onDone，或配方的 runCells 的 onDone）。sum＝{ count, placed, refused, extra, stopped, noRoom, skips }；
-- skips＝走不過去、旁邊沒地方站而跳過的（issue #46），後面的照樣蓋了：蓋好的不一定是最前面那幾片
local function batchDone(b, sum)
    if st.batch ~= b then return end -- 暫停或停止時已經清掉
    st.batch, st.lastDone = nil, getTimestampMs()
    if planChanged() then
        -- 送出後藍圖改了：這些座標上的片可能換了，結果不套到片上；那幾格請 PlanCheck 重查，整張照新的藍圖重新挑
        for _, c in ipairs(b.sent) do touch(c.x, c.y, c.z) end
        return halt("paused", "EDIT")
    end
    local placed, skips = sum.placed or 0, sum.skips or NONE
    if placed > 0 then st.later = {} end
    local left, nextUp = placed, #b.sent + 1 -- nextUp＝還沒輪到的第一片
    for i, c in ipairs(b.sent) do
        local k = skips[i]
        if k and k.code == "UNREACHABLE" then
            stuckAt(c, k.x, k.y, k.z)
        elseif k then
            skip(c.p, k.code)
        elseif left == 0 then
            nextUp = i
            break
        else
            left = left - 1
            if st.stuck and st.stuck.n < STUCK_MIN then st.stuck = nil end -- 接著的片走得到：不是整間房走不到
            st.placed[c.p] = true
            touch(c.x, c.y, c.z)
            if b.ahead then st.around = c end -- 家具那一段與建造作弊照舊，不等
        end
    end
    if sum.refused == "RATE_LIMITED" then
        -- 伺服器限流（玩家同時手動送的也算在額度裡）：等一下重挑，連續被限流到 RATE_GIVE_UP_MS 才暫停
        local t = getTimestampMs()
        if not st.rateFrom or t < st.rateFrom then st.rateFrom = t end
        if t - st.rateFrom < Runner.RATE_GIVE_UP_MS then
            st.rateUntil, st.state = t + Runner.RATE_RETRY_MS, "pick"
            return
        end
        return halt("paused", "REFUSED", sum.refused, sum.extra)
    end
    st.rateFrom = nil
    if sum.refused then
        local i = sum.extra and tonumber(sum.extra.i) or 0
        if WHOLE[sum.refused] or i <= 0 or not b.sent[i] then
            return halt("paused", "REFUSED", sum.refused, sum.extra)
        end
        skip(b.sent[i].p, sum.refused, sum.extra) -- 那一片不行（被擋、缺料、技能…），其他照挑
        touch(b.sent[i].x, b.sent[i].y, b.sent[i].z)
        st.state = "pick"
        return
    end
    if sum.noRoom and b.sent[sum.noRoom] then
        skip(b.sent[sum.noRoom].p, "NO_ROOM")
        st.state = "pick"
        return
    end
    if sum.why == "short" then -- 配方：材料、工具、技能不夠或太暗
        for i = nextUp, #b.sent do skip(b.sent[i].p, "RECIPE_SHORT") end
        st.state = "pick"
        return
    end
    if sum.why == "missing" and b.sent[nextUp] then
        skip(b.sent[nextUp].p, "BLOCKED")
        st.state = "pick"
        return
    end
    if sum.stopped then
        -- 停下了：可能是玩家自己動手（手拖、拆除、配方拖一排會取消照圖蓋的，onDone 同步叫），也可能走不過去。
        -- 下一幀再看（那時玩家的請求已經排上）
        st.state, st.checkFor = "check", b.sent[nextUp]
        return
    end
    st.state = "pick"
end

local function sendRecipe(player, b)
    local R = B.Recipes
    local cells = {}
    b.sent = b.list
    for i, c in ipairs(b.list) do cells[i] = { c.x, c.y, c.z, c.d } end
    st.batch, st.state = b, "build"
    local fine, ok, code = pcall(R.runCells, player, b.id, cells, function(sum) batchDone(b, sum or {}) end)
    if not fine then
        print(LOG .. "runner runCells failed: " .. tostring(ok))
        ok, code = nil, "INTERNAL"
    end
    if ok then return end
    if st.batch == b then st.batch, st.state = nil, "pick" end
    local why = code == "COVER" and "COVER" or code == "SHORT" and "RECIPE_SHORT" or code == "UNKNOWN" and "MISSING"
        or tostring(code)
    for _, c in ipairs(b.list) do skip(c.p, why) end
end

-- 順便拿的（must 之後的組）和前面的要同一種東西、但一邊要全新的或只要幾次、另一邊要一般的（釘子盒會拆成釘子，算同一種）：
-- 從那一組起不拿，不然 scan 會把要蓋的那份分給它（Materials.FULL、USE 的鍵）
local function trimSets(sets, must)
    local form = {}
    for i, set in ipairs(sets) do
        for ft in pairs(set) do
            local base = ft:match("^%a+:(.*)$") or ft
            if base == NAILS_BOX then base = NAILS end
            if i > must and form[base] and form[base] ~= ft then
                for k = #sets, i, -1 do sets[k] = nil end
                return
            end
            form[base] = ft
        end
    end
end

-- 可以再試的片（lookAround）正要去拿它的料：之後照試，走遠了也不收回
local function promise(p)
    if st.again[p] then st.again[p] = "fetch" end
end

local function sendTiles(player, b)
    local ok, sets, short = evaluate(player, b.list)
    local heavy, keep = false, b.fetched
    if b.ahead and ok[1] then
        keep = true -- 手上夠的先蓋，缺料的留到手上一片都蓋不了再一起去拿
    elseif sets and not b.fetched then
        local started, have, own, fit, _
        if b.ahead then have, sets, _, own = evaluate(player, b.ahead()) end
        local must = sets and #sets or 0
        while own and must > 0 and not own[must].mine do must = must - 1 end
        if must > 0 then
            trimSets(sets, must)
            started, heavy, fit = startFetch(player, sets, must)
        end
        if started then
            if own then
                st.due, st.kept, st.free = {}, {}, {}
                local function reserve(c)
                    st.due[c.p] = true
                    promise(c.p)
                    local v = priceOf(c)
                    if type(v) ~= "table" then return end
                    for ft in pairs(v.items) do st.kept[ft == NAILS_BOX and NAILS or ft] = true end
                    for ft in pairs(v.uses or NONE) do st.kept[ft] = true end
                    st.kept[NAILS_BOX] = st.kept[NAILS]
                end
                for _, i in ipairs(fit) do reserve(own[i]) end
                for _, r in ipairs(have) do reserve(r.c) end -- 手上已經夠的也算：共用的材料照這份清單分好了
            else
                for _, c in ipairs(b.list) do promise(c.p) end
            end
            st.state = "fetch"
            return
        end
    end
    -- 剛拿過料的這一批：缺料的片先留著（下一次挑批再去拿；拿不到東西時那幾片會跳過，所以不會一直來回）。
    -- 背不動的不算跳過，先放著（st.later）
    for _, s in ipairs(short) do
        local c = s.c
        if s.hard and st.due[c.p] and (planCheck().RECHECK or NONE)[s.code] then
            -- 說好的片沒等重算就挑：剛好有人或車擋著的，重算後再照一般的挑，不整輪跳過
            st.due[c.p], st.around, st.lastDone = nil, c, getTimestampMs()
            touch(c.x, c.y, c.z)
        elseif s.hard or not (keep or heavy) then
            skip(c.p, s.code, s.extra)
        elseif heavy then
            st.later[c.p] = true
        end
    end
    if #ok == 0 then return end
    local anchors, sent = {}, {}
    for i, r in ipairs(ok) do anchors[i], sent[i] = r.a, r.c end
    b.sent = sent
    st.batch, st.state = b, "build"
    local gid, code = Queue.push(player, b.id, anchors, partsOf(b.id, ok), b.overlap, {
        owner = "plan", needTop = b.needTop, onDone = function(sum) batchDone(b, sum) end })
    if gid then return end
    -- 當場送不出去（單機的請求當場被拒時 onDone 已經處理過）
    if st.batch == b then
        st.batch = nil
        if WHOLE[code] or code == nil then return halt("paused", "REFUSED", code or "INTERNAL") end
        for _, c in ipairs(sent) do skip(c.p, code) end
        st.state = "pick"
    end
end

local function pick(player, plan)
    local t = getTimestampMs()
    -- 等狀態時隔一下再挑；時鐘往回調時不等（家族 pitfalls）
    if st.nextPick and t < st.nextPick and st.nextPick - t <= RETRY_MS then return end
    st.nextPick = nil
    -- 伺服器限流：剛被限流的等 RATE_RETRY_MS；自己最近一個窗送滿了也先不挑（挑批要掃整張藍圖，不每幀白挑）。
    -- 時鐘往回調時不等
    if st.rateUntil and t < st.rateUntil and st.rateUntil - t <= Runner.RATE_RETRY_MS then return end
    st.rateUntil = nil
    if rateFull(t) then return end
    local PC = planCheck()
    local c = st.around
    if c and PC.queued and PC.queued(c.x, c.y, c.z) and st.lastDone and t >= st.lastDone and t - st.lastDone < QUEUED_MS then return end
    st.around = nil
    -- PlanCheck 重排掃描中：只挑比它近的片都重算過的片（等滿 BUSY_MAX_MS 就照舊什麼都挑）
    local gate = PC.settled and not (st.busyFrom and t >= st.busyFrom and t - st.busyFrom >= Runner.BUSY_MAX_MS)
    local b = pickBatch(player, plan, gate and PC.settled or nil)
    if b == "wait" then
        st.nextPick = t + RETRY_MS
        return
    end
    if b == "again" then return end -- 還沒看完（下一幀接著看），或車庫門少了寬度跳過那片（下一幀重挑）
    if b then st.busyFrom = nil end
    -- 一批蓋完後的寬限內、或 PlanCheck 還在重排或待算（重排中的片 state 還是舊的）：挑不到不算蓋完，稍後再挑
    local busy = not b and PC.busy and PC.busy()
    if busy then
        st.busyFrom = st.busyFrom or t
        if t < st.busyFrom then st.busyFrom = t end -- 時鐘往回調
        busy = t - st.busyFrom < Runner.BUSY_MAX_MS
    end
    if not b and ((st.lastDone and t >= st.lastDone and t - st.lastDone < SETTLE_END_MS) or busy) then
        st.nextPick = t + RETRY_MS
        return
    end
    if not b and stepAside(player, plan) then
        st.state = "fetch" -- 等走完再挑（同拿料的等法；沒有在拿料，fetchDone 不做事）
        return
    end
    if not b then
        local s = buildSummary()
        summary, summaryAt = s, t
        if s.left == 0 then
            -- 全部蓋好，藍圖自己收起（藍圖檔留著）；存檔失敗時 PlanMode 不收，留在地上要玩家自己收
            local PM = B.PlanMode
            local fine, cleared = true, true
            if PM and PM.clear then fine, cleared = pcall(PM.clear) end
            if not fine then print(LOG .. "runner clear failed: " .. tostring(cleared)) end
            halt("done", "DONE", (not fine or cleared == false) and "KEEP" or nil)
        else
            halt("done", "LEFT")
        end
        return
    end
    b.fetched = st.fetchedFor == b.id .. "@" .. b.z
    st.fetchedFor = nil
    if b.id:sub(1, #RECIPE) == RECIPE then return sendRecipe(player, b) end
    sendTiles(player, b)
    if st.state == "fetch" and not b.ahead then st.fetchedFor = b.id .. "@" .. b.z end
end

-- 玩家自己動手的請求排著：本 MOD 的建造（手拖、單放）、拆除、配方拖一排。照圖蓋自己的批次只在 build 狀態排著，
-- 所以沒在跑、pick、fetch 時 Queue 裡有東西就是玩家的（不經過這三者的入口改叫 Runner.manual）
local function handBusy(p)
    local C, R = B.Client, B.Recipes
    local unbuild = C and C.pendingUnbuild
    if Queue.busy(p) > 0 or (unbuild and unbuild.player == p) then return true end
    return (R and R.row and R.row(p:getPlayerNum())) ~= nil
end

-- ---------------------------------------------------------------- 開始

-- 照圖蓋；回 true，或 nil, 原因碼：OFF（沙盒關掉）、NO_PLAN（地上沒有定位好的藍圖）、NOTHING（沒有能蓋的）、
-- BUSY（正在蓋，或玩家自己動手的還沒跑完）
function Runner.start(player)
    if Entry.settings().AllowAutoBuild == false then return nil, "OFF" end
    if active() then return nil, "BUSY" end
    local PM, PC = B.PlanMode, planCheck()
    local plan = PM and PM.plan and PM.plan()
    if not plan or not (PM.origin and PM.origin()) or not (PC and PC.state and PC.resolve) then return nil, "NO_PLAN" end
    if not player or player:isDead() then return nil, "NO_PLAN" end
    if handBusy(player) then return nil, "BUSY" end
    if st.plan ~= plan then kindCache, segCache, footCache = {}, {}, {} end
    priceCache = {} -- 成本會跟著沙盒改，每次開始重算
    st.player, st.plan, st.rev = player, plan, plan.rev
    st.ox, st.oy, st.oz = PM.origin()
    st.skip, st.placed, st.bad, st.badIndex, st.fetch, st.batch, st.checkFor = {}, {}, {}, nil, nil, nil, nil
    st.later, st.due, st.kept, st.free, st.scan, st.held = {}, {}, {}, {}, nil, {}
    st.stuck, st.cut, st.again = nil, {}, {}
    st.reason, st.detail, st.extra, st.nextPick, st.waitFrom, st.fetchedFor, st.moved = nil, nil, nil, nil, nil, nil, 0
    st.busyFrom, st.rateFrom, st.rateUntil = nil, nil, nil
    st.padDown, st.padFree = nil, nil
    st.lastDone, st.around, st.idleAt, st.stepped, st.asideFor = nil, nil, nil, {}, nil
    -- 剛拿到料、PlanCheck 每秒一次的比對還沒看到：先比一次。變了就在重排（busy），開始後等身邊的片重算完再挑，
    -- 不先挑走舊狀態裡能蓋的遠片
    if PC.refresh then PC.refresh(player) end
    -- 還在重排或待算：開始後挑不到會等它算完，不必逐片看有沒有能蓋的。
    -- 這一輪的片記在 st.pieces（藍圖改了就暫停，整輪不變），挑片照它分幀看
    local boxes, any, pieces, n = #Runner.boxes() > 0, (PC.busy and PC.busy()) or false, {}, 0
    B.Plan.each(plan, function(p)
        n = n + 1
        pieces[n] = p
        if any then return end
        local s = PC.state(p)
        if s == nil or s == "ok" or (s == "short" and boxes) then any = true end
    end)
    st.pieces = pieces
    -- 地板那一段的蛇形順序：從藍圖範圍離玩家最近的角開始，一排一排來回；一輪只定一次（玩家站在中間開工不會兩側交替）
    local x0, y0, _, x1, y1 = B.Plan.bounds(plan)
    if x0 then
        local px, py = player:getX(), player:getY()
        x0, x1, y0, y1 = x0 + st.ox, x1 + st.ox, y0 + st.oy, y1 + st.oy
        st.snake = { x0 = x0, x1 = x1, y0 = y0, y1 = y1, w = x1 - x0 + 1,
            fx = math.abs(px - x1) < math.abs(px - x0), fy = math.abs(py - y1) < math.abs(py - y0) }
    end
    if not any and standingOn(player, plan) then any = true end -- 只剩腳下那一片：走開就能蓋
    if not any then
        summary, summaryAt = buildSummary(), getTimestampMs()
        return nil, "NOTHING"
    end
    st.state = "pick"
    summary = nil
    notify()
    return true
end

-- ---------------------------------------------------------------- 每幀

-- 手把的取消動作（B）沒有按鍵事件可掛，每幀看；只認「上一幀沒按著、焦點在角色身上」之後按下的那一次。
-- 用 B 關面板時，面板一關焦點回到角色、B 還按著（原版每幀照焦點開關角色的按鍵，JoyPadSetup.lua:634），
-- 只看「現在按著」會把關面板當成取消
local function padCancel(p)
    if p:getJoypadBind() == -1 then return false end
    local data = getJoypadData and getJoypadData(p:getPlayerNum())
    local free = not (data and data.focus)
    local down = p:pressedCancelAction()
    local hit = down and st.padDown == false and st.padFree == true
    st.padDown, st.padFree = down, free
    return hit
end

-- 暫停與停止的條件（計畫第 2 節的表）。回 true＝已經停了
local function watch(p)
    if p:isDead() then return Runner.stop("DEAD") or true end
    if p:getVehicle() then return Runner.stop("VEHICLE") or true end
    if p:isAsleep() then return Runner.stop("SLEEP") or true end
    if Entry.settings().AllowAutoBuild == false then return Runner.stop("OFF") or true end
    local PM = B.PlanMode
    if not (PM and PM.plan and PM.plan() == st.plan and PM.origin and PM.origin()) then
        return Runner.stop("PLAN_GONE") or true
    end
    -- 規劃中或藍圖改過：照圖蓋暫停（PlanMode 進規劃前也會叫 pause("EDIT")；這裡是防線）
    if (PM.state and PM.state() == "edit") or planChanged() then return Runner.pause("EDIT") or true end
    -- 有殭屍以這位玩家為目標（IsoZombie.java:3044 每幀累計、IsoPlayer.java:5711 存成上一幀的數，Stats.java:135）
    local stats = p:getStats()
    if stats and stats:getNumChasingZombies() > 0 then return Runner.pause("ZOMBIE") or true end
    if p:isAttackStarted() or p:isAiming() then return Runner.pause("ATTACK") or true end
    -- 手把按下取消動作（B）：原版直接清佇列（ISButtonPrompt.stopAction）；鍵盤的在 Runner.onKey
    if padCancel(p) then return Runner.pause("PAUSE") or true end
    -- 玩家自己走：照圖蓋的走路都是佇列裡的動作；佇列空著還在走＝方向鍵或搖桿（玩家一動，原版就清掉佇列：
    -- IsoPlayer.java:2645-2667 的 StopAllActionQueueWalking）。動作剛結束的那一幀可能還帶著移動，連兩幀才算
    if p:isJustMoved() and not ISTimedActionQueue.isPlayerDoingAction(p) then
        st.moved = (st.moved or 0) + 1
        if st.moved >= 2 then return Runner.pause("MOVED") or true end
    else
        st.moved = 0
    end
    return false
end

-- 停下的那一批是誰停的：玩家的請求排上了＝玩家動手；佇列空著還在動＝玩家自己走開
-- （原版一動就清佇列，Queue 的這一批跟著停，比 watch 連兩幀的判斷早一幀）；都不是＝走不過去，跳過那一片
local function judgeStop(p)
    if handBusy(p) then return halt("paused", "MANUAL") end
    if p:isJustMoved() and not ISTimedActionQueue.isPlayerDoingAction(p) then return halt("paused", "MOVED") end
    if st.checkFor then
        local px, py, pz = cellOf(p)
        stuckAt(st.checkFor, px, py, pz)
    end
    st.checkFor, st.state = nil, "pick"
end

function Runner.tick()
    if not active() then return end
    local p = st.player
    if not p then return end
    if watch(p) then return end
    local s = st.state
    if s == "check" then return judgeStop(p) end
    if (s == "fetch" or s == "pick") and handBusy(p) then return halt("paused", "MANUAL") end
    if s == "fetch" then
        local t = getTimestampMs()
        if ISTimedActionQueue.isPlayerDoingAction(p) then
            st.idleAt = nil
            return
        end
        st.idleAt = st.idleAt or t
        if t < st.idleAt then st.idleAt = t end
        if t - st.idleAt < SETTLE_MS then return end
        st.idleAt = nil
        if st.asideFor then -- 讓位走完：那一片請 PlanCheck 重查，等它查完再挑（同一批蓋完後的等法）
            local _, x, y, z = resolve(st.asideFor)
            if x then touch(x, y, z) end
            st.asideFor, st.lastDone = nil, t
        end
        fetchDone(p)
        st.state = "pick"
        return
    end
    if s == "pick" then pick(p, st.plan) end
end

-- 遊戲暫停時引擎不送 OnTick（GameWindow.java:354-367 只送 OnTickEvenPaused），所以暫停在這裡看：
-- 正在蓋、或暫停中按了照圖蓋，都停成 GAME_PAUSED
function Runner.tickPaused()
    if active() and isGamePaused() then Runner.pause("GAME_PAUSED") end
end

-- Esc 或「取消動作」鍵＝暫停（多人遊戲不會停下時間）。掛在按下那一刻：角色正在做動作時，原版在按下時清掉佇列、
-- 吃掉這次按鍵（MainScreen.lua 的 StartPressCancelActionKey → GameKeyboard.eatKeyPress），放開的 OnKeyPressed 不會來；
-- 只掛放開的話，照圖蓋會把被取消的那一片當成走不過去、接著蓋別片
function Runner.onKey(key)
    if not active() then return end
    if Keyboard and key == Keyboard.KEY_ESCAPE then
        Runner.pause("ESC")
    elseif KeybindId and KeybindId.CANCEL_ACTION and getCore():isKey(KeybindId.CANCEL_ACTION, key) then
        Runner.pause("PAUSE") -- 改綁過的鍵：通知不寫「按了 Esc」
    end
end

-- 除錯重新載入 Lua 時不重複掛（同 PlanMode）；掛的是轉呼叫，重新載入後跑新的函式
if not Runner.loaded then
    Runner.loaded = true
    Events.OnTick.Add(function() MinidoracatBuilder.Runner.tick() end)
    Events.OnKeyStartPressed.Add(function(key) MinidoracatBuilder.Runner.onKey(key) end)
    Events.OnTickEvenPaused.Add(function() MinidoracatBuilder.Runner.tickPaused() end)
end

return Runner
