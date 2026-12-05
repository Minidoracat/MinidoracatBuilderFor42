-- 目錄分批整理（client）：進遊戲後才開始，不卡載入也不卡畫面（設計稿）。
-- OnGameStart 只複製清單、掛事件（它是同步的，跑多久第一幀就晚多久）；之後每 tick 用時間預算分批：
--   第一段：namedMap 每個 sprite → 過濾 → Rules.classify → Index.add
--   第二段：讀 tiledef 來源表，再建搜尋鍵（有名稱的項目＋tileset），建 tileset 鍵時順便把它的桶照編號排
-- 做完自己摘掉 tick 事件。每 tick 整段 pcall：出錯就停止並記 log，不會每 tick 重丟。
require "MinidoracatBuilder/Rules"
require "MinidoracatBuilder/Sources"
require "MinidoracatBuilder/Index"

MinidoracatBuilder = MinidoracatBuilder or {}
local Catalog = MinidoracatBuilder.Catalog or {}
MinidoracatBuilder.Catalog = Catalog
local Rules, Sources, Index = MinidoracatBuilder.Rules, MinidoracatBuilder.Sources, MinidoracatBuilder.Index

local LOG = "[MinidoracatBuilderFor42] "
-- 校準旋鈕：每 tick 最多 BUDGET_MS 毫秒、每 CHECK_EVERY 格看一次時鐘、每 tick 最多 CAP 格（牆鐘往回調也有上限）。
-- 時鐘只到 1 ms，超過預算時最多再多跑一批：64 格一批（每格約 10 µs）實測有 4／341 個 tick 超過 3 ms，改 32 格。
local BUDGET_MS, CHECK_EVERY, CAP = 2, 32, 4096
local NO_TILE_ID = 20000000 -- 非 tiledef sprite（UI 貼圖等）的預設 id（IsoSprite.java:129-130）

Catalog.state = "idle" -- idle／running／ready／failed
local job, tickFn

local function now()
    return getTimestampMs()
end

-- 引擎認定是同一件的各面：能搬（或多格）又有 GroupName 的同名組合法時，每一面都寫了其他面原點的偏移，自己那面不寫
-- （IsoWorld.java:1076-1113,1295-1338）。所以照自己的 Facing 查其他三面；沒寫的是共用名稱的不同物件，或只有一面。
local OTHER = { N = { "Eoffset", "Soffset", "Woffset" }, E = { "Noffset", "Soffset", "Woffset" },
    S = { "Noffset", "Eoffset", "Woffset" }, W = { "Noffset", "Eoffset", "Soffset" } }
local function faced(p)
    local f = p:get("Facing")
    local o = f and OTHER[f]
    return o ~= nil and (p:get(o[1]) or p:get(o[2]) or p:get(o[3])) ~= nil
end

-- 每次 Java 呼叫在遊戲裡約 0.45–0.58 µs（catalog-sp bench），單價主要看呼叫次數。
local function scanSprite(spr, named)
    -- 約四成的 tiledef 格沒有圖：先濾掉，省一次 getID。挖一格借的 invisible_01_1 沒有圖，照收（job.keep，比物件不多呼叫 Java）。
    -- 名稱 "" 的空 sprite id 是 −1（IsoSpriteManager.java:16-24）；原版第一格 id 是 0，所以不能寫 id > 0
    if spr:hasNoTextures() and not job.keep[spr] then return end
    local id = spr:getID()
    if id < 0 or id == NO_TILE_ID then return end
    local name, p = spr:getName(), spr:getProperties()
    if name == job.seal then return end -- 封頂只由補封頂放（Entry.SEAL）
    -- 容器放了東西時的疊圖（ContainerOverlays V1 的反查表，詳情大圖用）：疊圖本身分不出種類，要在分類之前查
    local under = job.co:getUnderlyingSpriteNames(name)
    if under then Index.addFull(under, name) end
    local kind = Rules.kindOf(name, p, spr:getType(), spr)
    if not kind then return end
    local key, raw
    if kind == "stairs" then
        if not Rules.stairsSet(named, name) then return end -- 只收湊得成三格的 B 片
    elseif kind == "ramp" then
        if not MinidoracatBuilder.Entry.rampSet(spr) then return end -- 只收湊得成整組的頭片（Entry.resolve 同一條）
    else
        local grid = spr:getSpriteGrid()
        if grid and grid:getAnchorSprite() ~= spr then return end -- 多格只收原點
        if Rules.BAD_GRID[name] then return end -- 格位拼不起來的不列（Entry.resolve 同一條）
        -- 車庫門、雙開門只收湊得成整組的頭片、第 1 片（Entry.resolve 同一條）
        if kind == "door" and Rules.grouped(p) and not MinidoracatBuilder.Entry.doorSet(spr) then return end
        local custom = p:get("CustomName")
        if custom then
            local group = p:get("GroupName")
            raw = group and (group .. " " .. custom) or custom -- 引擎的群組鍵也是這樣接（IsoWorld.java:1080）
            -- 同一件的各面（同種類）共用群組鍵、併成一項；共用名稱的不同物件用自己的名稱當鍵，各列一項（只為了搜尋鍵）
            key = faced(p) and (kind .. "|" .. raw) or name
        end
    end
    local tileset, num = name:match("^(.*)_(%d+)$") -- 比 find＋sub 快（bench：1.4 對 2.0 µs）
    if not tileset then return end
    Index.add(kind, name, tileset, tonumber(num), Sources.fileOf(id), key and (tileset .. "|" .. key), raw)
end

local function runSprites(budget)
    local list, named, i = job.list, job.named, job.i
    local stop = math.min(job.n, i + CAP)
    local t0 = now()
    while i < stop do
        local spr = list:get(i)
        i = i + 1
        scanSprite(spr, named)
        if budget and i % CHECK_EVERY == 0 then
            local t = now()
            if t - t0 >= budget or t < t0 then break end
        end
    end
    job.i = i
    return i >= job.n
end

local function modNameOf(file)
    if not file or not Sources.isModFile(file) then return "" end
    local id = Sources.byFile[file]
    if not id then return "" end
    local name = job.modNames[id]
    if not name then
        local info = getModInfoByID(id)
        name = info and info:getName() or id
        job.modNames[id] = name
    end
    return name
end

local function runKeys(budget)
    local groups, sets = Index.groupList, Index.setName
    local total = groups.n + sets.n
    local j = job.j
    local stop = math.min(total, j + CAP)
    local t0 = now()
    while j < stop do
        j = j + 1
        if j <= groups.n then
            Index.addNameKey(groups[j])
        else
            local k = j - groups.n
            Index.addSetKey(k, modNameOf(Index.setFile[sets[k]]))
            Index.sortSet(sets[k]) -- 名稱鍵都建好了（它照群組記的位置取名稱），才能換順序
        end
        -- 排序那一段每格的成本差很多（桶大小不一）：每格都看時鐘
        if budget and (j > groups.n or j % CHECK_EVERY == 0) then
            local t = now()
            if t - t0 >= budget or t < t0 then break end
        end
    end
    job.j = j
    return j >= total
end

-- 回 true＝這段做完了
local function work(budget)
    if job.stage == 1 then
        if runSprites(budget) then job.stage = 2 end
        return false
    end
    if not Sources.byFile then
        -- 讀約十幾個 mod.info：單獨占一個 tick
        local t = now()
        Sources.byFile = Sources.build()
        job.sourceMs = now() - t
        return false
    end
    return runKeys(budget)
end

-- 地下室四項（Rules.DIG）的 ID 是借來的原版圖，原名、tileset 搜不到用途：入口排前面、挖一格與回填排最後（同在 invisible_01；
-- namedMap 的順序不固定），再各加一條搜尋鍵「名稱|種類名|挖一格的名稱|basement dig」（搜地下室、挖、basement、dig 都中）
local function digKeys()
    local ks, sets = Index.kindSets.dig, Index.bucket.dig
    if not ks then return end
    local cellSet = MinidoracatBuilder.Entry.DIG_CELL:match("^(.*)_%d+$")
    for i = 1, ks.n - 1 do
        if ks[i] == cellSet then
            for j = i, ks.n - 1 do ks[j] = ks[j + 1] end
            ks[ks.n] = cellSet
            break
        end
    end
    local Names = MinidoracatBuilder.Names
    local tail = "|" .. Names.kind("dig") .. "|" .. getText("IGUI_MBLD_Dig_Cell") .. "|basement dig"
    for i = 1, ks.n do
        local arr = sets[ks[i]]
        for j = 1, arr.n do Index.addKey(string.lower(Names.of(arr[j], "dig") .. tail), arr[j], "dig", ks[i]) end
    end
end

local function finish(state)
    if tickFn then
        Events.OnTickEvenPaused.Remove(tickFn)
        tickFn = nil
    end
    local j = job
    job = nil
    if state == "ready" then -- 丟錯只少挖掘的搜尋字，目錄照樣能用：不停在整理中
        local ok, err = pcall(digKeys)
        if not ok then print(LOG .. "catalog dig keys failed: " .. tostring(err)) end
    end
    Index.finish()
    Catalog.state = state
    -- 毫秒時鐘的累計只當 log 參考；成本以 GameProfiler 為準
    Catalog.stats = { sprites = j.n, items = Index.items, named = Index.nameKey.n, tilesets = Index.setName.n,
        ticks = j.ticks, busyMs = j.busy, maxMs = j.maxMs, wallMs = now() - j.t0, sourceMs = j.sourceMs }
    local s = Catalog.stats
    print(LOG .. "catalog " .. state .. ": " .. s.items .. " items from " .. s.sprites .. " sprites, "
        .. s.named .. " named, " .. s.tilesets .. " tilesets; busy " .. s.busyMs .. " ms over " .. s.ticks
        .. " ticks (max " .. s.maxMs .. " ms/tick), wall " .. s.wallMs .. " ms")
end

-- 每 tick 呼叫一次；budget＝nil 時每次做到 CAP 為止（離線測試）。回 true＝已結束。
function Catalog.step(budget)
    if not job then return true end
    local t0 = now()
    local ok, result = pcall(work, budget)
    local spent = now() - t0
    job.ticks = job.ticks + 1
    job.busy = job.busy + spent
    if spent > job.maxMs then job.maxMs = spent end
    if not ok then
        print(LOG .. "catalog stopped by error: " .. tostring(result))
        finish("failed")
        return true
    end
    if result then
        finish("ready")
        return true
    end
    return false
end

-- 整理進度（第一段）：已看過的 sprite 數、總數；不在整理中回 nil
function Catalog.progress()
    if job then return job.i, job.n end
    return nil
end

function Catalog.start()
    if job or Catalog.state == "ready" then return end
    Rules.ensure()
    local named = IsoSpriteManager.instance:getNamedMap()
    -- HashMap.values() 的類別沒公開，丟進公開的 ArrayList 建構子；也避免之後 getSprite 新增項目時迭代器失效
    local list = ArrayList.new(named:values())
    Index.reset()
    Sources.byFile = nil
    local keep = {}
    for name in pairs(Rules.DIG) do
        local s = named:get(name)
        if s then keep[s] = true end
    end
    job = { stage = 1, list = list, named = named, i = 0, n = list:size(), j = 0, modNames = {},
        t0 = now(), ticks = 0, busy = 0, maxMs = 0, keep = keep, seal = MinidoracatBuilder.Entry.SEAL,
        co = getContainerOverlays() }
    Catalog.state = "running"
    -- 經模組表呼叫 step：E2E 量測可以換成包一層自訂事件的版本。動態掛的第一次執行排在 RoofShow 換上之後：先換回
    -- （掃描讀 sprite 的 grid，樓上的屋頂「真的屋頂」換著假 grid）
    tickFn = function()
        local R = MinidoracatBuilder.RoofShow if R then R.restore() end
        Catalog.step(BUDGET_MS)
    end
    Events.OnTickEvenPaused.Add(tickFn)
end

Events.OnGameStart.Add(Catalog.start)

return Catalog
