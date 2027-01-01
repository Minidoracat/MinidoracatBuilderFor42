-- 建造視窗（第三階段）：目錄瀏覽、搜尋、篩選、詳情，按「建造」交給 Cursor。家族框架 MinidoracatUIFor42。
-- 單例：關掉只是隱藏（QU/Window.lua:304-328 同法），搜尋字、頁籤、分類、捲動、選取都留著（設計稿）。
-- 版面三段（門檻乘字高比例 u/16）：寬＝篩選列／分類 NavList＋方格＋詳情／狀態列；中＝方格＋詳情、
-- 分類改下拉；窄＝方格＋選取列。
-- 每幀路徑（方格 drawTile、詳情與狀態列的 render、Dock 回呼）只讀預先備好的字串、貼圖與畫圖指令，不配置。
-- 配置只發生在「有事才做」的時候：停手 120 ms 後的搜尋、換頁籤／分類、整理進度每 0.5 秒、材料摘要每秒最多一次，
-- 以及捲到新格子時補那幾格的字與貼圖（狀態列面板的 prerender，排在方格前面，同一幀方格就畫得到）。
-- 入口（檔尾）：家族 Dock（id builder、order 80）、按鍵設定一個鍵（預設不綁）、ModOptions「顯示工具列按鈕」。
-- 建造配方項目（Recipes.lua，使用者 2026-11-09 選）和圖塊列在同一個頁籤、分類、整套裡，接在圖塊後面（使用者 2026-11-12 改）；選了開原版的游標。
if isServer() then return end

require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Sources"
require "MinidoracatBuilder/Cost"
require "MinidoracatBuilder/Index"
require "MinidoracatBuilder/Catalog"
require "MinidoracatBuilder/Names"
require "MinidoracatBuilder/Favorites"
require "MinidoracatBuilder/Sets"
require "MinidoracatBuilder/Messages"
require "MinidoracatBuilder/Place"
require "MinidoracatBuilder/Recipes"
require "MinidoracatBuilder/Recent"
require "MinidoracatBuilder/Hotbar"
require "MinidoracatBuilder/Keys"
require "MinidoracatBuilder/RoofView"

local B = MinidoracatBuilder
local first = B.Window == nil
local W = B.Window or {}
B.Window = W
local Entry, Sources, Cost, Index = B.Entry, B.Sources, B.Cost, B.Index
local Names, Favorites, Sets, Messages, Recipes = B.Names, B.Favorites, B.Sets, B.Messages, B.Recipes
local Recent = B.Recent

local LOG = "[MinidoracatBuilderFor42] "
W.MIN_REV = 22
W.CAPS = { "window", "controls", "sliderRow", "dropdown", "focus", "tileGrid", "virtualList", "textWrap", "navList",
    "scrollPanel" }
W.DEBOUNCE_MS = 120     -- 同框架 ItemPicker（Widgets/ItemPicker.lua:73,584-588）
W.BIND = "MinidoracatBuilder_Toggle"
W.BIND_PICK = "MinidoracatBuilder_Pick"
W.BIND_OVERLAP = "MinidoracatBuilder_Overlap"
W.BIND_ONTOP = "MinidoracatBuilder_OnTop"
W.BIND_NEXT = "MinidoracatBuilder_Next"
W.BIND_UNDO = "MinidoracatBuilder_Undo"
W.BIND_SHOW_ROOFS = "MinidoracatBuilder_ShowRoofs"
local PAD, GAP = 8, 6
local CATALOG_MS = 500  -- 整理中每 0.5 秒才重設方格
local SUMMARY_MS = 1000 -- 材料摘要每秒最多重算一次
local BUDGET_MS = 2     -- 每幀補格子、缺料檢查的時間預算
local CACHE_MAX = 1024  -- 貼圖、截好的字：滿了整張清掉（ponytail：不做 LRU，看得到的最多約 300 格）
local DIM_MAX = 1024    -- 缺料快取：滿了整張清掉，要比一個畫面看得到的格子多很多（4K 大視窗約 300 格）
-- 一排幾格（使用者 2026-10-29：視窗裡的滑桿 2–10、預設 5，存在本機）。檔案一行一個數字。
W.PER_ROW_FILE = "MinidoracatBuilder/window.txt"
W.PER_ROW_MIN, W.PER_ROW_MAX, W.PER_ROW_DEFAULT = 2, 10, 5
W.OPACITY_MIN, W.OPACITY_MAX, W.OPACITY_STEP, W.OPACITY_DEFAULT = 30, 100, 5, 100

-- 頁籤與種類（設計稿的九個頁籤；只列 Entry.BUILDABLE）。柱子在「牆」頁籤（使用者 2026-10-31 選新增「柱子」）
W.TABS = { "all", "floor", "wall", "doorWindow", "roof", "stairs", "furniture", "light", "decor" }
W.TAB_KINDS = {
    floor = { "floor", "floorOverlay", "water" },
    wall = { "wall", "fence", "post", "wallOverlay" },
    doorWindow = { "door", "window", "doorFrame", "windowFrame", "windowObject", "curtain" },
    roof = { "roof" },
    stairs = { "stairs", "ramp", "dig" },
    furniture = { "furniture", "container", "solid", "well" },
    light = { "light" },
    decor = { "wallObject", "attached", "overlay", "plant", "tree" },
}
do
    local all = {}
    for i = 2, #W.TABS do
        for _, k in ipairs(W.TAB_KINDS[W.TABS[i]]) do all[#all + 1] = k end
    end
    W.TAB_KINDS.all = all
end

-- 視窗關掉再開仍保留的選擇；v（W.v）是畫面元件與快取。overlap＝「同格放置」（true）或「放到檯面上」（2），nil／false＝關（W.toggleOverlap）、
-- material＝材料篩選（W.setMaterial；nil 當 "all"：換版重載時留著的舊表沒有這一欄）
W.st = W.st or { query = "", tab = "all", cat = "all", source = "all", only = false, recent = { n = 0 },
    overlap = nil, material = "all" }
W.playerNum = W.playerNum or 0

local EMPTY = { n = 0 }

local function trim(s)
    return (s or ""):match("^%s*(.-)%s*$")
end

-- 一排幾格的設定檔：讀不到、不是 2–10 的整數就用預設 5。getFileReader／getFileWriter 的路徑見 Favorites.lua 檔頭
-- （42.23 起寫到 mod_storage），寫入時自動建資料夾（LuaManager.java:5910-5937,6687-6719）
local function readPerRow()
    local r = getFileReader(W.PER_ROW_FILE, false)
    if not r then return nil end
    local line = r:readLine()
    r:close()
    return tonumber(trim(line))
end

function W.loadPerRow()
    local ok, n = pcall(readPerRow)
    if ok and n and n == math.floor(n) and n >= W.PER_ROW_MIN and n <= W.PER_ROW_MAX then return n end
    return W.PER_ROW_DEFAULT
end

local function writePerRow(n)
    local w = getFileWriter(W.PER_ROW_FILE, true, false)
    w:write(tostring(n) .. "\n")
    w:close()
end

-- 滑桿的 onChange（拖動中每換一格就呼叫）：記下、存檔、立刻重排
function W.setPerRow(n)
    n = math.floor((tonumber(n) or W.PER_ROW_DEFAULT) + 0.5)
    if n == W.st.perRow then return end
    W.st.perRow = n
    if not pcall(writePerRow, n) then print(LOG .. "row size not saved to " .. W.PER_ROW_FILE) end
    if W.v then W.layout() end
end

-- 框架探測（UI AGENTS 契約 2；QU/Draw.lua:21-30）：缺一項就回 nil，不帶半套狀態
function W.ui(...)
    local caps = ...
    if not (MinidoracatUI and MinidoracatUI.v1) then pcall(require, "MinidoracatUI/V1") end
    local UI = MinidoracatUI and MinidoracatUI.v1
    if UI == nil or UI.API_MAJOR ~= 1 or (UI.API_REVISION or 0) < W.MIN_REV then return nil end
    local have = UI.CAPABILITIES or {}
    for _, cap in ipairs(caps or W.CAPS) do
        if have[cap] ~= true then return nil end
    end
    return UI
end

-- 框架太舊或缺元件：有 Toast 就用（不論版本），沒有就只寫 log；不 error（UI AGENTS 契約 3）
local function notify(text)
    local UI = MinidoracatUI and MinidoracatUI.v1
    if UI and UI.Toast and UI.Toast.show then
        pcall(UI.Toast.show, { title = getText("IGUI_MBLD_Title"), message = text, maxLines = 8 })
        return
    end
    print(LOG .. text)
end

function W.usingPad()
    return getJoypadData ~= nil and getJoypadData(W.playerNum) ~= nil
end

-- ===== 來源與管理員關掉的 =====

-- 「a;b;c」→ 集合，只快取上一次的字串（同 Entry.lua 的 setCache）
local function setCache()
    local lastRaw, lastSet
    return function(raw)
        raw = raw or ""
        if raw ~= lastRaw then
            lastSet = {}
            for part in raw:gmatch("[^;]+") do
                local v = trim(part)
                if v ~= "" then lastSet[v] = true end
            end
            lastRaw = raw
        end
        return lastSet
    end
end
local disabledSources, disabledTilesets = setCache(), setCache()

-- tileset 的來源："vanilla"、MOD ID，或 "?"（檔號對不到啟用中的 MOD）。檔號表還沒建就當場建一次（Sources.map）：
-- 整理第一段還沒建表，不建的話這段時間來源下拉沒有 MOD 名稱、關掉的來源會先列出來
function W.sourceOf(ts)
    local file = Index.setFile[ts]
    if not file or not Sources.isModFile(file) then return "vanilla" end
    return Sources.map()[file] or "?"
end

-- 管理員關掉的 tileset 或來源（沙盒 DisabledTilesets／DisabledSources；伺服器同一套，Entry.resolve 回 DISABLED）。
-- kind＝這一桶的種類：挖地下室只照種類開關，不看圖塊組與來源（同 Entry.resolve）
function W.blocked(ts, kind)
    if kind == "dig" then return false end
    local s = Entry.settings()
    if disabledTilesets(s.DisabledTilesets)[ts] then return true end
    local src = W.sourceOf(ts)
    return src ~= "vanilla" and disabledSources(s.DisabledSources)[src] == true
end

-- 圖塊組＝tileset 去掉結尾 _數字（Index.family 第二段才建，整理中先自己算）
function W.familyOf(ts)
    local fam = Index.family and Index.family[ts]
    if fam then return fam end
    return (ts:gsub("_%d+$", ""))
end

local modNames = {}
function W.modName(id)
    local name = modNames[id]
    if not name then
        local info = getModInfoByID and getModInfoByID(id)
        name = info and info:getName() or id
        modNames[id] = name
    end
    return name
end

function W.sourceLabel(src)
    if src == "vanilla" then return getText("IGUI_MBLD_Source_Vanilla") end
    if src == "?" then return getText("IGUI_MBLD_Source_Unknown") end
    return W.modName(src)
end

-- 由 key 排序（不用 table.sort：Kahlua 的實作是遞迴，深度有上限；家族規則）。由下而上的合併排序。
local function sortByKey(a)
    local n = #a
    if n < 2 then return a end
    local src, dst, width = a, {}, 1
    while width < n do
        local i = 1
        while i <= n do
            local mid, hi = math.min(i + width, n + 1), math.min(i + 2 * width, n + 1)
            local l, r, k = i, mid, i
            while l < mid and r < hi do
                if src[r].key < src[l].key then
                    dst[k] = src[r]
                    r = r + 1
                else
                    dst[k] = src[l]
                    l = l + 1
                end
                k = k + 1
            end
            while l < mid do dst[k] = src[l]; l = l + 1; k = k + 1 end
            while r < hi do dst[k] = src[r]; r = r + 1; k = k + 1 end
            i = i + 2 * width
        end
        src, dst = dst, src
        width = width * 2
    end
    if src ~= a then
        for i = 1, n do a[i] = src[i] end
    end
    return a
end
W.sortByKey = sortByKey
Recipes.sorter = sortByKey -- 配方項目照顯示名排（搜尋鍵開頭是小寫的顯示名；Recipes.scan 掃完排一次）

local function counted(label, n)
    return getText("IGUI_MBLD_Count", label, tostring(n))
end

-- ===== 篩選（純函式，離線可測）=====

local function append(out, arr)
    for i = 1, arr.n do
        out.n = out.n + 1
        out[out.n] = arr[i]
    end
end

-- 這位玩家看得到的配方項目（Recipes.shown）裡，對得上種類（want：種類 → true）、來源、圖塊組（fam）、原版分類（rcat）與
-- 搜尋字的，照顯示名接在 out 後面（項目 ID）。hit（可為 nil）：搜尋字沒對上搜尋鍵時再問它（命中種類或子種類名）
local function appendRecipes(out, st, want, fam, rcat, ql, hit)
    local list = Recipes.shown(W.playerNum).list
    for i = 1, list.n do
        local r = list[i]
        if want[r.kind] and (st.source == "all" or r.source == st.source) and (not rcat or r.category == rcat)
            and (not fam or r.family == fam) and (ql == "" or string.find(r.key, ql, 1, true) or (hit and hit(r))) then
            out.n = out.n + 1
            out[out.n] = r.id
        end
    end
end

-- 地下室那一桶的項目列不列：回填照這位玩家能不能填（Entry.fillShown：WhoCanFill，不看 KindDig；伺服器 Entry.resolve、
-- Server.notAllowed 同一套），挖掘關著時只在集合現在有格子（Basement.nonEmpty；客戶端是已同步的範圍）才列；挖的照 KindDig
-- （Entry.kindOn）。fillShown 放最後：挖掘關著又沒有地下室時不問。權限與地下室不在規則摘要裡，W.syncSettings 另外比對。
-- s＝Entry.settings()（可省）
function W.digShown(name, ...)
    local s = ... or Entry.settings()
    if name ~= Entry.DIG_FILL then return Entry.kindOn("dig", s) end
    return (Entry.kindOn("dig", s) or MinidoracatBuilder.Basement.nonEmpty())
        and Entry.fillShown(getSpecificPlayer(W.playerNum), s)
end
local function kindShown(k, s) return Entry.kindOn(k, s) or k == "dig" and W.digShown(Entry.DIG_FILL, s) end
-- 桶 arr（{ n, 名稱… }）裡列得出來的：只有地下室那一桶逐項看（W.digShown），其他照原樣。s＝Entry.settings()（可省）
function W.kindItems(k, arr, ...)
    local s = ...
    if k ~= "dig" or not arr then return arr end
    local out = { n = 0 }
    for i = 1, arr.n do
        if W.digShown(arr[i], s) then
            out.n = out.n + 1
            out[out.n] = arr[i]
        end
    end
    return out
end

-- 這個頁籤裡管理員沒關掉的種類（沙盒 Kind*，Entry.kindOn；伺服器同一套，Entry.resolve 回 DISABLED）。挖掘關著、回填還列得出來
-- （W.digShown）時地下室也算
local function tabKinds(tab)
    local s, out = Entry.settings(), {}
    for _, k in ipairs(W.TAB_KINDS[tab] or W.TAB_KINDS.all) do
        if kindShown(k, s) then out[#out + 1] = k end
    end
    return out
end
W.tabKinds = tabKinds

-- 管理員關掉了幾種。預設就關著的種類（Entry.KIND_OFF：水井）沒開不算：沒有人關它，算進去的話每台伺服器的狀態列都寫「關掉了 1 種」
function W.kindsOff()
    local s, n = Entry.settings(), 0
    for _, k in ipairs(Entry.KINDS) do
        if not Entry.kindOn(k, s) and not Entry.KIND_OFF[k] then n = n + 1 end
    end
    return n
end

-- 完整 sprite 名稱（大小寫照原樣）而且在目錄裡：回它所在的那一桶
local function exactBucket(q)
    if not q:find("_%d+$") or not Entry.sprite(q) then return nil end
    local ts = q:match("^(.*)_%d+$")
    local s = Entry.settings()
    for kind, sets in pairs(Index.bucket or {}) do
        local b = Entry.BUILDABLE[kind] and kindShown(kind, s) and not W.blocked(ts, kind) -- 目錄也收了車庫門，不能蓋
            and W.kindItems(kind, sets[ts], s)
        if b then
            for i = 1, b.n do
                if b[i] == q then return b end
            end
        end
    end
    return nil
end

-- 完整圖塊名不在目錄時，同一件東西在目錄裡的那一項。先換成能蓋的那一張（Entry.why 的 alt：開著的門、窗的狀態圖、
-- 拉上的窗簾、疊放圖、多格的其他格、樓梯的中頂片；能蓋的就是它自己），它不在目錄時再找併成一項的其他朝向
-- （Catalog 只留編號最小的那面）。回 那一項, 它的桶
local function listedAlt(q)
    local code, _, alt = Entry.why(q)
    if code and not alt then return nil end
    local b = alt and exactBucket(alt)
    if b then return alt, b end
    local target = alt or q
    local e = Entry.resolve(target)
    for d = 1, 4 do
        local f = e and Entry.face(e, d)
        local name = f and f:getName()
        b = name and name ~= target and exactBucket(name)
        if b then return name, b end
    end
    return nil
end

-- 種類 k 照來源 src 算好的子種類。子種類照來源算，而「整套」「換成」直接改 st.source、不經 W.setSource：
-- 所以快取記著是哪個來源算的，來源不同就當沒算過，不靠每個改來源的地方記得清。src 一律明傳（Kahlua 少傳的參數不保證是 nil）
local function subsOf(v, k, src)
    local s = v and v.subs and v.subs[k]
    if s and s.src == src then return s end
    return nil
end

-- 搜尋也比對種類名、子種類名與同義字（使用者 2026-12-09 選 kindSubAlias）。同義字是一個翻譯字串 IGUI_MBLD_SearchAliases：
-- 「種類=字,字;種類.子種類=字」，16 語都有這個鍵（verify 要鍵集一致），不用的留空。「其他」不比（每個種類都有）；容器的子種類
-- 是原版顯示名、不在 W.SUB_KINDS 的表裡，不比。每次搜尋現組（約一百次 getText），不快取。
-- 回 kinds（種類 → true）、subs（種類 → { 子種類 → true }；種類整個命中時不再記它的子種類）
local function kindHits(ql)
    local alias = {}
    for part in string.gmatch(getTextOrNull("IGUI_MBLD_SearchAliases") or "", "[^;]+") do
        local id, words = part:match("^%s*([%w_.]+)%s*=(.*)$")
        if id then alias[id] = string.lower(words) end
    end
    local kinds, subs = {}, {}
    for _, k in ipairs(W.TAB_KINDS.all) do
        if string.find(string.lower(Names.kind(k)) .. "|" .. (alias[k] or ""), ql, 1, true) then
            kinds[k] = true
        elseif type(W.SUB_KINDS[k]) == "table" then
            for _, s in ipairs(W.SUB_KINDS[k]) do
                if s ~= "other" and string.find(string.lower(W.subLabel(s)) .. "|" .. (alias[k .. "." .. s] or ""), ql, 1, true) then
                    subs[k] = subs[k] or {}
                    subs[k][s] = true
                end
            end
        end
    end
    return kinds, subs
end

-- 一項（id：項目 ID，sprite：它的圖名）是不是搜尋命中的子種類（sh：子種類 → true）。照組名分的直接算；照屬性分的看
-- W.v.subs 算好的，還沒算好回 false（W.refilter 照 W.searchWait 等它算）
local function subMatch(k, id, sprite, src, sh)
    local s = W.setSub(k, sprite and sprite:match("^(.*)_%d+$") or "")
    if s then return sh[s] == true end
    local done = subsOf(W.v, k, src)
    if not done then W.searchWait = W.searchWait or k end
    return done ~= nil and sh[done.of[id]] == true
end

-- 搜尋字命中的 tileset（命中＝整桶）與有名稱的項目。一般清單和最愛／最近使用共用，搜得到的範圍一樣。
-- 回 setHit（tileset → true）、nameHit（種類 → tileset → { n, 名稱… }，照名稱表順序）、named（名稱 → true）、
-- kindHit、subHit（kindHits）
local function queryHits(ql)
    local setHit, nameHit, named = {}, {}, {}
    local keys, sets = Index.setKey, Index.setName
    for i = 1, keys.n do
        if string.find(keys[i], ql, 1, true) then setHit[sets[i]] = true end
    end
    keys = Index.nameKey
    local nk, ns, ni = Index.nameKind, Index.nameSet, Index.nameItem
    for i = 1, keys.n do
        if string.find(keys[i], ql, 1, true) then
            local byKind = nameHit[nk[i]]
            if not byKind then
                byKind = {}
                nameHit[nk[i]] = byKind
            end
            local arr = byKind[ns[i]]
            if not arr then
                arr = { n = 0 }
                byKind[ns[i]] = arr
            end
            arr.n = arr.n + 1
            arr[arr.n] = ni[i]
            named[ni[i]] = true
        end
    end
    local kindHit, subHit = kindHits(ql)
    return setHit, nameHit, named, kindHit, subHit
end

-- 最愛、最近使用：幾十項，逐項解析（這個伺服器沒有、被關掉的 resolve 回 nil，就不列）。
-- 搜尋除了一般清單的命中（來源、圖塊組、英文原名），清單短，另外逐項比顯示名與完整圖塊名。
-- 配方項目照這位玩家看得到的（Recipes.shown），搜尋比它的搜尋鍵
local function filterList(st, list, ql, kinds)
    local want = {}
    for _, k in ipairs(kinds) do want[k] = true end
    local setHit, named, kindHit, subHit = EMPTY, EMPTY, EMPTY, EMPTY
    if ql ~= "" then
        local _
        setHit, _, named, kindHit, subHit = queryHits(ql)
    end
    local shown = Recipes.shown(W.playerNum).set
    local out = { n = 0 }
    for i = 1, list.n do
        local name = list[i]
        local r = shown[name]
        local e = not r and Entry.resolve(name)
        local hit
        if r then
            hit = want[r.kind] and (st.source == "all" or r.source == st.source)
                and (ql == "" or string.find(r.key, ql, 1, true) or kindHit[r.kind]
                    or (subHit[r.kind] and subMatch(r.kind, name, r.sprite, st.source, subHit[r.kind])))
        else
            hit = e and want[e.kind] and (e.kind ~= "dig" or W.digShown(name))
                and (st.source == "all" or W.sourceOf(e.tileset) == st.source)
                and (ql == "" or setHit[e.tileset] or named[name] or kindHit[e.kind]
                    or (subHit[e.kind] and subMatch(e.kind, name, name, st.source, subHit[e.kind]))
                    or string.find(string.lower(Names.of(name, e.kind) .. "|" .. name), ql, 1, true))
        end
        if hit then
            out.n = out.n + 1
            out[out.n] = name
        end
    end
    return out
end

-- 分類標籤上的數量：這個頁籤、來源下列得出來的筆數
function W.mineCount(list, kinds)
    return filterList({ source = W.st.source }, list, "", kinds).n
end

-- state＝{ query, tab, cat（"all"／"fav"／"recent"／"k:種類"／"s:種類:子種類"／"f:圖塊組"／"r:原版分類"）, source（"all"／"vanilla"／MOD ID）,
--          fav、recent（{ n, 名稱… }）}。回 names（{ n, 名稱… }）, jump（完整圖塊名命中時要選取的那一項；不在目錄時
--          改選同一件東西在目錄裡的那一項，listedAlt；是這位玩家看得到的配方的圖時選那個配方項目）。
-- 不逐項解析字串：沒有搜尋字時整桶接上；有搜尋字時只掃 Index.setKey（約 855 個，命中＝整桶）與
-- Index.nameKey（約 4 千個有名稱的項目），再照「種類 × tileset」的桶順序輸出。
-- 圖塊排在前面、配方項目接在後面（使用者 2026-11-12 選：配方排在前面時，牆頁要捲過一大段配方才看得到圖塊）；選原版分類（r:）時只列配方
local function listFor(st)
    local q = trim(st.query)
    local ql = string.lower(q)
    if q ~= "" then
        local b, jump = exactBucket(q), q
        if not b and q:find("_%d+$") then jump, b = listedAlt(q) end
        if b then
            local out = { n = 0 }
            append(out, b)
            return out, jump
        end
        local r = q:find("_%d+$") and Recipes.forSprite(W.playerNum, q)
        if r then return { n = 1, r.id }, r.id end
    end
    local kinds = tabKinds(st.tab)
    local cat = st.cat or "all"
    if cat == "fav" then return filterList(st, st.fav or EMPTY, ql, kinds), nil end
    if cat == "recent" then return filterList(st, st.recent or EMPTY, ql, kinds), nil end
    local fam, rcat
    local ck = W.catKind(cat) -- 子種類（s:）先列整個種類，W.filter 再濾
    if ck then
        for _, t in ipairs(kinds) do
            if t == ck then kinds = { ck } break end
        end
    elseif cat:sub(1, 2) == "f:" then
        fam = cat:sub(3)
    elseif cat:sub(1, 2) == "r:" then
        rcat = cat:sub(3)
    end
    local want = {}
    for _, k in ipairs(kinds) do want[k] = true end
    local out = { n = 0 }
    if rcat then
        appendRecipes(out, st, want, fam, rcat, ql, nil)
        return out, nil
    end
    local setHit, nameHit, named, kindHit, subHit
    if ql ~= "" then setHit, nameHit, named, kindHit, subHit = queryHits(ql) end
    -- 命中種類名的列整個種類；命中子種類名的列那個子種類：照組名分的看圖塊組就知道，照屬性分的要等 W.v.subs 算好
    -- （還沒算好時記 W.searchWait，W.refilter 等它算完再列）。只在這個種類有通過圖塊組、來源條件的桶時才問，
    -- 不替選著的圖塊組裡沒有的種類白算一輪
    local function subOfDone(k)
        local sh = subHit and subHit[k]
        if not sh or W.setSub(k, "") then return nil end
        local done = subsOf(W.v, k, st.source)
        if not done then W.searchWait = W.searchWait or k end
        return done and done.of
    end
    local bucket, kindSets = Index.bucket or EMPTY, Index.kindSets or EMPTY
    for _, k in ipairs(kinds) do
        local sets, byTs = kindSets[k], bucket[k]
        if sets and byTs then
            local hits = nameHit and nameHit[k]
            local whole, sh, of, asked = kindHit and kindHit[k], subHit and subHit[k], nil, false
            for j = 1, sets.n do
                local ts = sets[j]
                if (not fam or W.familyOf(ts) == fam) and (st.source == "all" or W.sourceOf(ts) == st.source)
                    and not W.blocked(ts, k) then
                    if whole or not setHit or setHit[ts] or (sh and sh[W.setSub(k, ts)]) then
                        append(out, W.kindItems(k, byTs[ts]))
                    else
                        if sh and not asked then asked, of = true, subOfDone(k) end
                        if of then -- 照屬性分的子種類命中的，加上名稱命中的，照桶的順序
                            local arr, picked = byTs[ts], { n = 0 }
                            for i = 1, arr.n do
                                local it = arr[i]
                                if sh[of[it]] or named[it] then
                                    picked.n = picked.n + 1
                                    picked[picked.n] = it
                                end
                            end
                            append(out, W.kindItems(k, picked))
                        elseif hits and hits[ts] then
                            append(out, W.kindItems(k, hits[ts]))
                        end
                    end
                end
            end
        end
    end
    appendRecipes(out, st, want, fam, nil, ql, ql ~= "" and function(r)
        if kindHit[r.kind] then return true end
        local sh = subHit[r.kind]
        if not sh then return false end
        return subMatch(r.kind, r.id, r.sprite, st.source, sh)
    end or nil)
    return out, nil
end

-- 上面的清單再套子種類（"s:" 分類，W.v.subs 算好的；還沒算好時 W.refilter 先不換清單）與「換成」條件（st.replace.match：
-- 名稱 → 朝向，W.openReplace）。換成還在算時列空的（空狀態寫「正在找」），不先列整個目錄再跳。整套（st.set，W.openSet）時
-- 清單就是那一套。完整圖塊名命中（jump）時列的是那一桶，不看分類，也不濾子種類
function W.filter(st)
    W.searchWait = nil -- listFor 這次再記（搜尋命中照屬性分、還沒算好的子種類）
    if st.set then return st.set.list, nil end
    local rp = st.replace
    if rp and not rp.match then return { n = 0 }, nil end
    local out, jump = listFor(st)
    local ck, sub = W.catKind(st.cat or "all")
    local done = sub and not jump and subsOf(W.v, ck, st.source)
    if done then
        local of, kept = done.of, { n = 0 }
        for i = 1, out.n do
            if of[out[i]] == sub then
                kept.n = kept.n + 1
                kept[kept.n] = out[i]
            end
        end
        out = kept
    end
    local m = rp and rp.match
    if not m then return out, jump end
    local kept = { n = 0 }
    for i = 1, out.n do
        if m[out[i]] then
            kept.n = kept.n + 1
            kept[kept.n] = out[i]
        end
    end
    if jump and not m[jump] then jump = nil end
    return kept, jump
end

-- ===== 子種類（使用者 2026-11-13 選 cat=three）：選了有子種類的種類時，左欄在它下面縮排列子種類 =====
-- 照圖塊屬性或圖塊組名算（W.subOf），不在目錄整理時算（目錄迴圈不多呼叫 Java）：選到那個種類才在 W.pump 分批算
-- （同「只看能蓋的」），結果 v.subs[種類]＝{ of（名稱 → 子種類）, items（{ id, n }，照顯示順序；不到兩個是空的） }，
-- 留到目錄重整、沙盒摘要或看得到的配方變了（W.refreshCatalog）、換來源（W.setSource）為止。配方項目照主圖算
W.SUB_KINDS = {
    light = { "switch", "lamp", "streetLight", "sign" },
    furniture = { "wallArt", "rug", "table", "rest", "tabletop", "other" },
    plant = { "ornamental", "grass" },
    floorOverlay = { "curb", "marking", "crack", "debris", "other" },
    wall = { "woodWall", "exteriorWall", "interiorWall", "commercial", "gable", "other" },
    floor = { "indoorFloor", "outdoorFloor", "flatRoof", "other" },
    door = { "plainDoor", "gate", "commercial", "other" },
    window = { "woodFrame", "whiteFrame", "metalFrame", "church", "commercial", "other" },
    roof = { "slope30", "slope45", "shallow", "other" },
    container = true, -- 照原版容器顯示名分組，項目最多的 W.SUB_TOP 組＋other
    -- 2026-12-09 計畫頁作答（柵欄 material、掛牆物、附著物、實心物件、柱子都分；離線量測 temp/subkinds-1209/）
    fence = { "woodFence", "metalFence", "lowWall", "railing", "barricade", "fenceDamaged", "other" },
    wallObject = { "wallTrim", "wallWear", "wallSign", "wallVine", "commercial", "other" },
    attached = { "attTrim", "attDoorWin", "commercial", "sign", "other" }, -- 招牌字塊占原版八成，排最後
    solid = { "solidInd", "solidLand", "solidStreet", "solidStruct", "commercial", "other" },
    post = { "fencePost", "woodWall", "exteriorWall", "interiorWall", "commercial", "gable", "other" },
}
-- 門框、窗框、牆面疊圖和牆在同一個圖塊組（帶洞的牆片、整面開口）：同一組子種類、同一份關鍵字（NAME_SUBS 下面）、同一組標籤
W.SUB_KINDS.doorFrame, W.SUB_KINDS.windowFrame, W.SUB_KINDS.wallOverlay = W.SUB_KINDS.wall, W.SUB_KINDS.wall, W.SUB_KINDS.wall
W.SUB_TOP = 8
local SUB_INDENT = "    " -- NavList 沒有縮排欄位：子種類的名稱前面補空白
-- 只看名稱的種類（這幾類的圖沒有分得出來的屬性）：圖塊組名（圖塊名去掉結尾 _數字、轉小寫）照順序比 { 子種類, 組名裡的字… }，
-- 先中先算，都沒中是 other。牆、地板、門、窗的關鍵字是 2026-11-16 拿原版加正式服圖塊包的目錄量過才定的；屋頂、門框、窗框
-- 是 1.0.0 量的（含圖塊包時屋頂的「其他」47%：圖塊包的屋頂組名看不出坡度）
local NAME_SUBS = {
    -- 路邊的漆線（street_trafficlines_curb_*）是標線，所以 trafficline 排在 curb 前面；地面交界的邊條（blends_*）歸路緣。
    -- 殘骸（倒在地上的破柵欄、壞掉的東西、廢料、亂葬坑）排在裂痕前；walls_house_*_MIRRORED 是牆上裂痕鋪在地上，歸裂痕
    floorOverlay = {
        { "marking", "trafficline" },
        { "debris", "fencing_damaged", "damaged_objects", "junk", "mass_grave" },
        { "crack", "overlay", "crack", "grime", "blood", "burnt", "footprint", "tire_mark", "walls_house" },
        { "curb", "curb", "blend", "edge" },
    },
    -- walls_exterior_roofs_*（原版牆圖的八成）是屋頂下的山牆與斜牆，roof 排第一；穀倉（location_barn_01）是木牆，排在 location_ 前面
    wall = {
        { "gable", "roof" },
        { "interiorWall", "interior", "wallpaper", "bathroom" },
        { "woodWall", "wood", "log", "barn" },
        { "exteriorWall", "exterior" },
        { "commercial", "commercial", "industr", "location_", "garage" },
    },
    -- 屋頂組裡的平面片是平屋頂；坡道片 1.0.0 起是自己的種類（ramp），留在地板的 ramps_* 是平台那種平片，歸其他
    floor = {
        { "flatRoof", "roof" },
        { "indoorFloor", "interior", "carpet" },
        { "outdoorFloor", "exterior", "street", "natural", "blend", "boulder", "flowerbed" },
    },
    door = {
        { "gate", "gate", "fenc" }, -- 柵欄門（fixtures_doors_fences_01）名稱也有 door
        { "plainDoor", "door" },
        { "commercial", "location_", "industr" },
    },
    -- fixtures_windows_wood／metal／white 是同一套窗型、框的顏色不同（看過圖）
    window = {
        { "woodFrame", "wood" },
        { "metalFrame", "metal" },
        { "whiteFrame", "white" },
        { "church", "church" },
        { "commercial", "commercial", "location_", "industr" },
    },
    -- 屋頂照坡度：組名帶 shallow 是緩坡、帶 _30_ 是 30 度（燒毀款、飾條照它的坡度）；45 度的組名沒有字樣，列出離線辨識
    -- 認成 45 度整套的原版組（exact，整個組名相等才算：pineville_roofs_01 不是 roofs_01）。這幾組 80 號以後也混了
    -- 緩坡片，但 roofs_03 的 80 號以後是 45 度片（看過對照圖），照組名分不開，整組歸 45 度
    roof = {
        { "shallow", "shallow" },
        { "slope30", "_30_" },
        { "slope45", exact = { roofs_01 = true, roofs_02 = true, roofs_03 = true, roofs_04 = true, roofs_05 = true,
            roofs_burnt_01 = true } },
    },
    -- 掛牆物：破損排在飾條前（pert_roofcaps_grime 歸破損）；walls_house_* 是外牆上的破洞與剝落（看過圖）
    wallObject = {
        { "wallWear", "grime", "crack", "blood", "decay", "damage", "burnt", "bullet", "walls_house_" },
        { "wallSign", "graffiti", "message", "sign", "advert", "poster", "billboard" },
        { "wallVine", "vine", "plant", "overgrown", "moss", "ivy" },
        { "wallTrim", "detailing", "trim", "details", "fireplace", "mansion", "wall_decorations", "walls_commercial" },
        { "commercial", "location_", "industr", "pitstop", "shop", "store", "coffee", "restaurant" },
    },
    attached = {
        { "sign", "sign", "brand", "advert" },
        { "attDoorWin", "door", "curtain", "window", "frame" },
        { "attTrim", "roof", "accent", "trim", "detailing", "details", "mansion", "decoration" },
        { "commercial", "location_", "industr", "sewer", "roastop", "road", "shop", "restaurant" },
    },
    -- 廢車場（junkyard_singles_*）排第一歸街道，不然 yard 會把它算進造景
    solid = {
        { "solidStreet", "junkyard" },
        { "solidInd", "industr", "pylon", "radio_tower", "power_station", "crane", "machine", "appliances", "railroad",
            "construction", "bunker", "cyberdrive" },
        { "solidLand", "slope", "raised", "ramp", "bridge", "pool", "rock", "boulder", "garden", "yard", "ornamental", "park",
            "cemetary", "camping" },
        { "solidStreet", "street", "road", "trash", "sign", "barricade", "corpse", "dead_animal" },
        { "solidStruct", "counter", "furniture", "crafted", "decor", "detailing", "house", "bathroom", "kitchen", "carpentry",
            "wall", "railing", "stair" },
        { "commercial", "location_", "recreational", "sports", "shop", "restaurant", "military", "medical", "school", "theatre",
            "church", "farm" },
    },
}
NAME_SUBS.doorFrame, NAME_SUBS.windowFrame, NAME_SUBS.wallOverlay = NAME_SUBS.wall, NAME_SUBS.wall, NAME_SUBS.wall
-- 柱子九成六是牆角柱：牆的關鍵字前面加柵欄柱
NAME_SUBS.post = { { "fencePost", "fenc", "railing", "gate" } }
for _, g in ipairs(NAME_SUBS.wall) do NAME_SUBS.post[#NAME_SUBS.post + 1] = g end
local NAME_OF = {} -- [種類][圖塊組名] → 子種類：一組只比一次（地面覆蓋、牆幾千項，圖塊組約一百個）；同一組在不同種類可能不同
for k in pairs(NAME_SUBS) do NAME_OF[k] = {} end
local function nameSub(rules, ts)
    local low = ts:lower()
    for _, g in ipairs(rules) do
        if g.exact and g.exact[low] then return g[1] end
        for i = 2, #g do
            if low:find(g[i], 1, true) then return g[1] end
        end
    end
    return "other"
end

-- 照圖塊組名分的種類裡，一個 tileset（圖塊名去掉結尾 _數字）的子種類；不照組名分的種類回 nil
function W.setSub(kind, ts)
    local rules = NAME_SUBS[kind]
    if not rules then return nil end
    local of = NAME_OF[kind]
    local sub = of[ts]
    if not sub then
        sub = nameSub(rules, ts)
        of[ts] = sub
    end
    return sub
end

-- 柵欄（使用者 2026-12-09 選 material）：組名先比（破損與燒毀、矮牆、欄杆），沒中的才看材質，材質也沒有的再比路障的組名。
-- 鐵絲網（原版只有 11 項）與帶刺鐵絲併進金屬；MaterialType 補圖塊包沒寫 Material 的。head 中了 runSubs 就不查圖。
-- 燈：帶 streetlight 的九成多是招牌，路燈只認組名（2026-12-09 選分出來）
local FENCE_HEAD = { { "fenceDamaged", "damaged", "burnt" }, { "lowWall", "_low" }, { "railing", "railing", "porch" } }
local FENCE_TAIL = { { "barricade", "blockade", "road", "street", "construction", "junkyard" } }
local STREET_LIGHT = { { "streetLight", "lighting_outdoor", "street_light", "utility" } }
local RULE_OF = { [FENCE_HEAD] = {}, [FENCE_TAIL] = {}, [STREET_LIGHT] = {} } -- 規則表 → 組名 → 子種類，一組只比一次
local function ruleName(rules, name)
    local ts = name and name:match("^(.*)_%d+$") or ""
    local of = RULE_OF[rules]
    local sub = of[ts]
    if not sub then
        sub = nameSub(rules, ts)
        of[ts] = sub
    end
    return sub ~= "other" and sub or nil
end

-- 分類 ID 對到的種類與子種類："k:light" → "light", nil；"s:light:switch" → "light", "switch"；其他 nil
function W.catKind(cat)
    if cat:sub(1, 2) == "k:" then return cat:sub(3), nil end
    return cat:match("^s:([^:]+):(.+)$")
end

-- 一項的子種類（p＝圖塊屬性，可能是 nil；name＝圖塊名，只有 NAME_SUBS 的種類用）。旗標要 IsoFlagType（bed），其他是字串鍵。
-- 容器回 "n:<原版顯示名>"：顯示名相同的型別併成一組，原版沒有翻譯的歸 other
function W.subOf(kind, p, ...)
    local name = ...
    if kind == "light" then
        if not p then return "lamp" end
        if B.Rules.switchProps(p) then return "switch" end
        if not p:has("streetlight") then return "lamp" end
        return ruleName(STREET_LIGHT, name) or "sign"
    elseif kind == "fence" then
        local s = ruleName(FENCE_HEAD, name)
        if s then return s end
        if p then
            local m, mt = p:get("Material") or "", p:get("MaterialType") or ""
            if m:sub(1, 5) == "Metal" or m == "SmallMetalPlates" or mt == "Metal" or p:get("FenceTypeLow") == "Barbwire" then
                return "metalFence"
            end
            if m == "Wood" or m == "Log" or mt == "Wood" or mt == "Wood_Solid" then return "woodFence" end
        end
        return ruleName(FENCE_TAIL, name) or "other"
    elseif kind == "furniture" then
        if not p then return "other" end
        if p:has("SeatMaterial") or p:has(IsoFlagType.bed) then return "rest" end -- 圖塊包的椅子只有 bed 旗標，床和座椅併一類
        if p:has("IsTable") then return "table" end
        if p:has("IsTableTop") then return "tabletop" end
        local mt = p:get("MoveType")
        if mt == "WallObject" then return "wallArt" end
        if mt == "FloorRug" then return "rug" end
        return "other"
    elseif kind == "plant" then
        return p and p:has("IsMoveAble") and "ornamental" or "grass"
    elseif kind == "container" then
        local t = p and p:get("container")
        local label = t and getTextOrNull("IGUI_ContainerTitle_" .. t)
        return label and ("n:" .. label) or "other"
    end
    return W.setSub(kind, name and name:match("^(.*)_%d+$") or "")
end

function W.subLabel(id)
    if id:sub(1, 2) == "n:" then return id:sub(3) end
    return getText("IGUI_MBLD_Sub_" .. id)
end

-- 開始算一個種類：和 W.categories 數的同一批（這個來源、管理員沒關掉的圖塊組＋看得到的配方）
local function startSubs(v, k)
    local list, src = { n = 0 }, W.st.source
    local sets, byTs = (Index.kindSets or EMPTY)[k], (Index.bucket or EMPTY)[k]
    for j = 1, sets and byTs and sets.n or 0 do
        local ts = sets[j]
        if (src == "all" or W.sourceOf(ts) == src) and not W.blocked(ts, k) then append(list, byTs[ts]) end
    end
    local shown = Recipes.shown(W.playerNum).list
    for i = 1, shown.n do
        local r = shown[i]
        if r.kind == k and (src == "all" or r.source == src) then
            list.n = list.n + 1
            list[list.n] = r.id
        end
    end
    v.subJob = { kind = k, src = src, list = list, i = 0, of = {} }
end

-- 種類 k 的子種類要等（還沒算好）：回 true，沒在算就開始算。不用分子種類、已經算好、目錄還在整理（整理中照整個種類列，
-- 整理完 W.refreshCatalog 再來）都回 false
local function waitSubs(v, k)
    if not W.SUB_KINDS[k] or subsOf(v, k, W.st.source) or (B.Catalog and B.Catalog.state or "ready") ~= "ready" then return false end
    if not (v.subJob and v.subJob.kind == k and v.subJob.src == W.st.source) then startSubs(v, k) end
    return true
end

-- 一張圖的子種類（給 runSubs 的 pcall 用：取屬性也包在裡面）
local function subOfSprite(k, spr, name)
    return W.subOf(k, spr and spr:getProperties(), name)
end

-- 每幀做一段（每項 4–9 次 Java 呼叫）；做完排好子種類、重排左欄，等著的清單照它重列
local function runSubs(v)
    local job = v.subJob
    if job.src ~= W.st.source then -- 算到一半來源換了：照新來源重算，舊的不收尾（不然會照舊來源重排左欄）
        startSubs(v, job.kind)
        return
    end
    local list, of, k, i = job.list, job.of, job.kind, job.i
    local t0 = getTimestampMs()
    while i < list.n do
        i = i + 1
        local name = list[i]
        local r = Recipes.byId[name]
        local sn = r and r.sprite or name
        -- 只看名稱的種類不查圖；柵欄組名就分得出來的（破損、矮牆、欄杆）也不查
        local spr = not NAME_SUBS[k] and not (k == "fence" and ruleName(FENCE_HEAD, sn)) and Entry.sprite(sn) or nil
        -- 哪個圖塊的屬性丟錯：歸到沒有屬性時的那一組（每個種類都列得到）、整輪只記一次 log，不要整個分類停住
        local ok, sub = pcall(subOfSprite, k, spr, sn)
        if not ok then
            if not job.err then print(LOG .. "sub-kind failed for " .. tostring(name) .. ": " .. tostring(sub)) end
            job.err, sub = true, W.subOf(k, nil)
        end
        of[name] = sub or "other"
        if i % 16 == 0 and getTimestampMs() - t0 >= BUDGET_MS then break end
    end
    job.i = i
    if i < list.n then return end
    local n = {}
    for j = 1, list.n do
        local s = of[list[j]]
        n[s] = (n[s] or 0) + 1
    end
    local items = {}
    if k == "container" then
        -- 項目多的在前（同數照名稱）；第 W.SUB_TOP 組之後併進 other
        local groups, other = {}, n.other or 0
        for s, c in pairs(n) do
            if s ~= "other" then groups[#groups + 1] = { id = s, n = c, key = string.format("%09d", 999999999 - c) .. s } end
        end
        sortByKey(groups)
        local demoted = {}
        for j, g in ipairs(groups) do
            if j <= W.SUB_TOP then items[#items + 1] = g else demoted[g.id], other = true, other + g.n end
        end
        if #groups > W.SUB_TOP then -- 有組被併進 other（Kahlua 沒有 next，不能用 next(demoted) 判空）
            for j = 1, list.n do
                if demoted[of[list[j]]] then of[list[j]] = "other" end
            end
        end
        if other > 0 then items[#items + 1] = { id = "other", n = other } end
    else
        for _, s in ipairs(W.SUB_KINDS[k]) do
            if n[s] then items[#items + 1] = { id = s, n = n[s] } end
        end
    end
    if #items < 2 then items = {} end -- 只有一組時和種類本身一樣，不列
    v.subs[k], v.subJob = { src = job.src, of = of, items = items }, nil
    local before = W.st.cat
    -- 子種類列出來；選著的子種類這次沒有了回它的種類。搜尋叫算的別的種類不在左欄展開，不重建左欄
    if W.catKind(W.st.cat or "all") == k then W.refreshCats(v) end
    local keep = v.subKeep
    if keep ~= nil or W.st.cat ~= before then
        v.subKeep = nil
        W.refilter(keep == true and W.st.cat == before)
    end
end
W.runSubs = runSubs -- 離線測試用（同 W.runAffordable）

-- 分類（NavList 群組；中窄版攤平成下拉）：我的／種類（選著的種類下面縮排列子種類）／建造配方的原版分類／圖塊組。數量照目前的頁籤與來源算，不含管理員
-- 關掉的；圖塊組只列這個來源有的（列別的來源的組，點下去是空清單）。配方項目照主圖算種類與圖塊組，另列原版的分類
-- （「配方：木工」；攤平成下拉時和種類「家具」分得出來）
function W.categories(tab)
    local kinds = tabKinds(tab)
    local src = W.st.source
    local bucket, kindSets = Index.bucket or EMPTY, Index.kindSets or EMPTY
    local kindN, famN, famList, total = {}, {}, {}, 0
    for _, k in ipairs(kinds) do
        local sets = kindSets[k]
        if sets then
            for j = 1, sets.n do
                local ts = sets[j]
                if (src == "all" or W.sourceOf(ts) == src) and not W.blocked(ts, k) then
                    local n = W.kindItems(k, bucket[k][ts]).n
                    kindN[k] = (kindN[k] or 0) + n
                    total = total + n
                    -- 挖地下室借用的原版圖名（invisible_01、underground_01）對玩家沒有意義，不列成圖塊組；種類那一列就是它們
                    if k ~= "dig" then
                        local f = W.familyOf(ts)
                        if not famN[f] then famList[#famList + 1] = f end
                        famN[f] = (famN[f] or 0) + n
                    end
                end
            end
        end
    end
    local want, rcN, rcList, recipeN, tileTotal = {}, {}, {}, {}, total
    for _, k in ipairs(kinds) do want[k] = true end
    local shown = Recipes.shown(W.playerNum).list
    for i = 1, shown.n do
        local r = shown[i]
        if want[r.kind] and (src == "all" or r.source == src) then
            kindN[r.kind] = (kindN[r.kind] or 0) + 1
            recipeN[r.kind] = (recipeN[r.kind] or 0) + 1
            total = total + 1
            local f = r.family
            if f then
                if not famN[f] then famList[#famList + 1] = f end
                famN[f] = (famN[f] or 0) + 1
            end
            if not rcN[r.category] then rcList[#rcList + 1] = r.category end
            rcN[r.category] = (rcN[r.category] or 0) + 1
        end
    end
    -- 最愛、最近使用的數量＝這個頁籤、來源下列得出來的（檔裡有、這個伺服器沒有的不算）
    local mine = { { id = "fav", label = counted(getText("IGUI_MBLD_Cat_Fav"), W.mineCount(Favorites.list, kinds)), icon = "markerStar" },
        { id = "recent", label = counted(getText("IGUI_MBLD_Cat_Recent"), W.mineCount(W.st.recent, kinds)), icon = "clock" } }
    -- 管理頁也要列出停用的圖塊，不能用管理頁數字推算目前可見的配方數。
    local function category(id, title, n, recipes)
        return { id = id, label = counted(title, n),
            breakdown = getText("IGUI_MBLD_CountBreakdown", tostring(n - recipes), tostring(recipes)) }
    end
    local kindItems = { category("all", getText("IGUI_MBLD_Cat_All"), total, total - tileTotal) }
    -- 選著的種類（或它的子種類）有算好的子種類：縮排列在它下面；攤平成下拉時寫「種類 · 子種類」（flat），收合也看得出是哪一種
    local openK = W.catKind(W.st.cat or "all")
    local subs = openK and subsOf(W.v, openK, W.st.source)
    for _, k in ipairs(kinds) do
        if kindN[k] then
            local kl = Names.kind(k)
            kindItems[#kindItems + 1] = category("k:" .. k, kl, kindN[k], recipeN[k] or 0)
            if k == openK and subs then
                for _, it in ipairs(subs.items) do
                    local sl = W.subLabel(it.id)
                    kindItems[#kindItems + 1] = { id = "s:" .. k .. ":" .. it.id, label = SUB_INDENT .. counted(sl, it.n),
                        flat = counted(kl .. getText("IGUI_MBLD_Sep") .. sl, it.n) }
                end
            end
        end
    end
    local famItems = {}
    for i, f in ipairs(famList) do
        local label = Names.family(f)
        famItems[i] = { id = "f:" .. f, label = counted(label, famN[f]), key = string.lower(label) }
    end
    sortByKey(famItems)
    local recItems = {}
    for i, c in ipairs(rcList) do
        local label = getText("IGUI_MBLD_Cat_Recipe", Recipes.categoryLabel(c))
        recItems[i] = { id = "r:" .. c, label = counted(label, rcN[c]), key = string.lower(label) }
    end
    sortByKey(recItems)
    local groups = { { title = getText("IGUI_MBLD_Group_Mine"), items = mine },
        { title = getText("IGUI_MBLD_Group_Kinds"), items = kindItems } }
    if #recItems > 0 then groups[#groups + 1] = { title = getText("IGUI_MBLD_Group_Recipes"), items = recItems } end
    groups[#groups + 1] = { title = getText("IGUI_MBLD_Group_Families"), items = famItems }
    return groups
end

-- 來源下拉：全部、原版、各 MOD（附圖塊數，只算這一版能蓋的；配方項目照定義它的 MOD）；管理員關掉的列在提示裡
function W.sources()
    local counts, order, total = {}, {}, 0
    local bucket, kindSets = Index.bucket or EMPTY, Index.kindSets or EMPTY
    for _, k in ipairs(tabKinds("all")) do
        local sets = kindSets[k]
        if sets then
            for j = 1, sets.n do
                local ts = sets[j]
                if not W.blocked(ts, k) then
                    local src = W.sourceOf(ts)
                    if not counts[src] then order[#order + 1] = src end
                    local n = W.kindItems(k, bucket[k][ts]).n
                    counts[src] = (counts[src] or 0) + n
                    total = total + n
                end
            end
        end
    end
    local shown = Recipes.shown(W.playerNum).list -- 看得到的都在全部頁籤的種類裡（Recipes 只給 Entry.BUILDABLE 的種類）
    for i = 1, shown.n do
        local src = shown[i].source
        if not counts[src] then order[#order + 1] = src end
        counts[src] = (counts[src] or 0) + 1
        total = total + 1
    end
    local opts = { { id = "all", label = counted(getText("IGUI_MBLD_Source_All"), total) } }
    if counts.vanilla then opts[2] = { id = "vanilla", label = counted(W.sourceLabel("vanilla"), counts.vanilla) } end
    local mods = {}
    for _, src in ipairs(order) do
        if src ~= "vanilla" then
            local label = W.sourceLabel(src)
            mods[#mods + 1] = { id = src, label = counted(label, counts[src]), key = string.lower(label) }
        end
    end
    sortByKey(mods)
    for _, o in ipairs(mods) do opts[#opts + 1] = { id = o.id, label = o.label } end
    local off = {}
    for id in pairs(disabledSources(Entry.settings().DisabledSources)) do off[#off + 1] = { key = W.modName(id) } end
    sortByKey(off)
    local tip = getText("IGUI_MBLD_Source_Tip")
    if #off > 0 then
        local names = {}
        for i, o in ipairs(off) do names[i] = o.key end
        tip = tip .. " " .. getText("IGUI_MBLD_Source_Disabled", tostring(#off), table.concat(names, getText("IGUI_MBLD_ListSep")))
    end
    return opts, tip
end

-- ===== 快取：貼圖、截好的字、缺料 =====

-- 掛葉樹的縮圖：本體與葉圖照同一張原畫布的比例與位置疊。drawTextureScaledAspect 照各自裁過的框置中
-- （UIElement.java:412-428），兩層會錯開；Uniform 會加上各自的裁邊位移（:390-404）。快選列（Hotbar）也用這支
function W.drawLayered(el, base, tex, x, y, w, h, a)
    local ow, oh = tex:getWidthOrig(), tex:getHeightOrig()
    if ow <= 0 or oh <= 0 then return end
    local s = math.min(w / ow, h / oh)
    local cx, cy = x + (w - ow * s) / 2, y + (h - oh * s) / 2
    el:drawTextureScaledUniform(base, cx, cy, s, a, 1, 1, 1)
    el:drawTextureScaledUniform(tex, cx, cy, s, a, 1, 1, 1)
end

-- 詳情大圖「放了東西時」：容器與疊圖（Index.full）是同一張原畫布的兩層，都不 splitIcon。照兩張實際有圖的範圍（裁邊位移＋
-- 裁後寬高）的聯集縮放、置中；疊圖沒超出容器圖時和空的那張（splitIcon 裁掉透明邊再置中）一樣大，換來換去容器不跳
function W.drawFull(el, base, over, x, y, w, h)
    local bx, by, ox, oy = base:getOffsetX(), base:getOffsetY(), over:getOffsetX(), over:getOffsetY()
    local x0, y0 = math.min(bx, ox), math.min(by, oy)
    local uw = math.max(bx + base:getWidth(), ox + over:getWidth()) - x0
    local uh = math.max(by + base:getHeight(), oy + over:getHeight()) - y0
    if uw <= 0 or uh <= 0 then return end
    local s = math.min(w / uw, h / uh)
    local cx, cy = x + (w - uw * s) / 2 - x0 * s, y + (h - uh * s) / 2 - y0 * s
    el:drawTextureScaledUniform(base, cx, cy, s, 1, 1, 1, 1)
    el:drawTextureScaledUniform(over, cx, cy, s, 1, 1, 1, 1)
end

local function texOf(v, name)
    local t = v.tex[name]
    if t == nil then
        local r = Recipes.byId[name]
        local tex, baseTex
        if r then
            tex = Recipes.icon(r) -- 原版建造視窗的圖示
        elseif B.Rules.DIG[name] then -- 挖地下室：ID 是原版的隱形地板、地圖的地下土塊，看不出用途（Names.digTex）
            tex = Names.digTex(name)
        else
            local _, base = B.Rules.treeSize(name, nil)
            if base then
                -- 掛葉落葉樹：本體與葉圖不 splitIcon，畫的時候照同一張原畫布疊（W.drawLayered）
                tex = getTexture(name)
                baseTex = getTexture(base)
            else
                tex = getTexture(name) -- 世界圖塊的貼圖；splitIcon 裁掉透明邊，引擎自己快取（Texture.java:1193-1215）
                if tex then tex = tex:splitIcon() end
            end
        end
        t = tex or false
        if v.texN >= CACHE_MAX then v.tex, v.texBase, v.texN = {}, {}, 0 end
        v.tex[name] = t
        v.texBase[name] = baseTex or false
        v.texN = v.texN + 1
    end
    return t or nil, v.texBase[name] or nil
end

local itemTex = {}
local function itemTexOf(ft)
    local t = itemTex[ft]
    if t == nil then
        local item = getScriptManager():FindItem(ft)
        t = item and item:getNormalTexture() or false
        itemTex[ft] = t
    end
    return t or nil
end

-- 缺料、缺工具或技能不夠（硬核「需要技能」，使用者 2026-11-02）：true；項目解析不了（Check.affordable 回 total nil）也算不能蓋。
-- 配方項目照原版建造視窗的判斷（Recipes.state：技能、學過、材料、工具）。
-- 每幀替看得到的格子補，所以包 pcall：哪個圖塊的屬性讓成本計算丟錯，標成缺料（不能蓋）並只記一次 log，
-- 不要每幀重丟、整個狀態列停住
local shortErrLogged = false
local function shortErr(name, err)
    if shortErrLogged then return end
    shortErrLogged = true
    print(LOG .. "cost check failed for " .. tostring(name) .. ": " .. tostring(err))
end
-- 需求記錄：同一份設定下和玩家無關的部分（Check.affordable 的 need：合計成本、技能門檻、是不是樹，加上只給管理員）照簽章
-- 共用一份（不存每項一份：三萬多項太佔記憶體）。v.needs＝名稱 → 記錄、v.needOf＝簽章 → 記錄，設定摘要變了和 v.mat 一起丟
-- （W.syncSettings）。夠不夠記在 v.enough（記錄 → 結果），只對同一份材料摘要（v.enoughS）有效：摘要換了整張重來，每種需求
-- 在新摘要上至少真的判一次，Materials.same 才讀得到該比的鍵。回填（DIG_FILL）照 WhoCanFill（不在設定摘要裡），不進快取
local OFF, BAD = { code = "off" }, { code = true }
local ADMIN = { admin = true }
local function needKey(rec)
    local t, parts = rec.total, {}
    for ft, n in pairs(t.items) do parts[#parts + 1] = ft .. "=" .. tostring(n) .. (t.strict[ft] and "!" or "") end
    for key, n in pairs(t.uses) do parts[#parts + 1] = "u:" .. key .. "=" .. tostring(n) end
    for _, tool in ipairs(t.tools) do parts[#parts + 1] = "t:" .. tool end -- 只看缺不缺，缺的工具清單順序不影響
    -- 一件的種類很少；插入排序不會走 Kahlua 的遞迴排序。
    for i = 2, #parts do
        local value, j = parts[i], i
        while j > 1 and parts[j - 1] > value do
            parts[j] = parts[j - 1]
            j = j - 1
        end
        parts[j] = value
    end
    return table.concat(parts, ";") .. "|" .. tostring(rec.perk) .. ":" .. tostring(rec.level) .. "|"
        .. tostring(rec.admin) .. "|" .. tostring(rec.tree)
end

-- 回 true（缺料、技能不夠、解析不了）、false（能蓋），或 "admin"（只給管理員、自己不是）、"off"（管理員單張關掉，
-- Items 的 off；有限水的水井圖沒載入的 WELL_TILES 也算）：這兩種不是缺料，方格畫鎖頭、提示說原因（Entry.why）
local function isShort(S, name)
    local r = Recipes.byId[name]
    if r then
        local ok, valid, can = pcall(Recipes.state, W.playerNum, r)
        if not ok then shortErr(name, valid) end
        return not (ok and valid and can)
    end
    local v = W.v
    local cache = v ~= nil and name ~= Entry.DIG_FILL
    local needs = cache and v.needs
    if cache and not needs then
        needs = {}
        v.needs, v.needOf = needs, {}
    end
    local rec, e = needs and needs[name], nil
    if not rec then
        local code
        e, code = Entry.resolve(name)
        rec = not e and ((code == "DISABLED" or code == "WELL_TILES") and OFF or BAD) or e.admin and ADMIN or {}
        if needs then needs[name] = rec end
    end
    if rec.code ~= nil then return rec.code end
    if rec.admin and B.Policy.locked(rec, getSpecificPlayer(W.playerNum)) then return "admin" end
    if rec == ADMIN then
        rec = { admin = true }
        if needs then needs[name] = rec end
    end
    local C = B.Check
    if not (C and C.affordable) then return false end
    local enough = cache and v.enough
    if cache and v.enoughS ~= S then
        enough = {}
        v.enough, v.enoughS = enough, S
    end
    if enough and enough[rec] ~= nil then return enough[rec] end
    local fresh = rec.total == nil
    local ok, missing, tools, total, skill = pcall(C.affordable, S, name, nil, e, rec)
    if not ok then
        shortErr(name, missing)
        return true
    end
    local d = total == nil or missing ~= nil or tools ~= nil or skill ~= nil
    if needs and fresh and rec.total then
        local key = needKey(rec)
        local same = v.needOf[key]
        if same then
            rec = same
            needs[name] = same
        else
            v.needOf[key] = rec
        end
    end
    if enough then enough[rec] = d end
    return d
end
W.isShort = isShort

-- 材料篩選（使用者 2026-11-12 選 dropdown）：照成本裡用到的材料分，不看玩家身上有沒有（那是「只看能蓋的」）。
-- 一項可以同時屬於好幾種（木板＋鐵皮的門兩種都列）；釘子、螺絲、螺栓、鐵絲、鉸鏈、電線、布料這類不歸類，都沒中的是 other。
-- 成本照倍率 1 算：倍率 0（免材料）時也分得出來。配方項目看會用掉的輸入能用的每一種物品
W.MATERIALS = { "all", "wood", "metal", "masonry", "glass", "log", "other" }
local MATERIAL_OF = {
    ["Base.Plank"] = "wood", ["Base.UnusableWood"] = "wood", ["Base.Twigs"] = "wood",
    ["Base.Log"] = "log", ["Base.GlassPanel"] = "glass",
    ["Base.SheetMetal"] = "metal", ["Base.SmallSheetMetal"] = "metal", ["Base.MetalBar"] = "metal",
    ["Base.MetalPipe"] = "metal", ["Base.SteelBar"] = "metal", ["Base.SteelBarHalf"] = "metal",
    ["Base.SteelBarQuarter"] = "metal", ["Base.SteelChunk"] = "metal", ["Base.SteelPiece"] = "metal",
    ["Base.ScrapMetal"] = "metal", ["Base.UnusableMetal"] = "metal", ["Base.CopperScrap"] = "metal",
    ["Base.ClayBrick"] = "masonry", ["Base.ClayTile"] = "masonry", ["Base.StoneBlock"] = "masonry",
    ["Base.Stone2"] = "masonry", ["Base.Sandbag"] = "masonry", ["Base.Dirtbag"] = "masonry",
    ["Base.Gravelbag"] = "masonry", ["Base.Claybag"] = "masonry", ["tag:base:concrete"] = "masonry",
}
local MATERIAL_SETS = {} -- 「metal+wood」→ 共用的集合：三萬多項各存一張表太佔記憶體

-- 這一項用到的材料：{ [W.MATERIALS 的 id] = true }；項目解析不了回 nil
local function materialsOf(name)
    local hit = {}
    local r = Recipes.byId[name]
    if r then
        local inputs = r.recipe:getInputs()
        for i = 0, inputs:size() - 1 do
            local inp = inputs:get(i)
            if inp:getResourceType() == ResourceType.Item and not inp:isKeep() then
                local items = inp:getPossibleInputItems()
                for j = 0, items:size() - 1 do
                    local m = MATERIAL_OF[items:get(j):getFullName()]
                    if m then hit[m] = true end
                end
            end
        end
    else
        local entry = Entry.resolve(name)
        if not entry then return nil end
        local sprites = {}
        for j, o in ipairs(Entry.cells(entry.spr)) do sprites[j] = o[4] end
        local total = Cost.sum(B.Policy.costs(entry.kind, sprites, 1, entry.spr, entry.name))
        for ft in pairs(total.items) do
            if MATERIAL_OF[ft] then hit[MATERIAL_OF[ft]] = true end
        end
        for key in pairs(total.uses) do
            if MATERIAL_OF[key] then hit[MATERIAL_OF[key]] = true end
        end
    end
    local key = ""
    for _, id in ipairs(W.MATERIALS) do
        if hit[id] then key = key .. id .. "+" end
    end
    if key == "" then key, hit = "other", { other = true } end
    MATERIAL_SETS[key] = MATERIAL_SETS[key] or hit
    return MATERIAL_SETS[key]
end
W.materialsOf = materialsOf

-- 分類只看項目與沙盒（成本怎麼收），整張快取到設定變了為止（W.syncSettings）；算不出來的不列（每一種材料都不列），
-- 只記一次 log（自己的旗標：和缺料檢查共用的話，先記過缺料的錯就看不到這邊的）
local matErrLogged = false
local function hasMaterial(v, name, id)
    local set = v.mat[name]
    if set == nil then
        local ok, res = pcall(materialsOf, name)
        if not ok and not matErrLogged then
            matErrLogged = true
            print(LOG .. "material check failed for " .. tostring(name) .. ": " .. tostring(res))
        end
        set = ok and res or false
        v.mat[name] = set
    end
    return set ~= false and set[id] == true
end

local function setDim(v, name, d)
    if v.dimN >= DIM_MAX then v.dim, v.dimN = {}, 0 end
    v.dim[name] = d
    v.dimN = v.dimN + 1
end

-- 字裡有中日文字（Kahlua 字串是 UTF-16 code unit：表意字、假名、全形字、補充平面字的 surrogate；諺文不算）
local function ideographic(word)
    for i = 1, #word do
        local c = word:byte(i)
        if (c >= 0x2E80 and c <= 0x9FFF) or (c >= 0xD800 and c <= 0xDFFF) or (c >= 0xF900 and c <= 0xFAFF)
            or (c >= 0xFE30 and c <= 0xFE4F) or (c >= 0xFF00 and c <= 0xFFEF) then
            return true
        end
    end
    return false
end

-- 框架 Text.wrap 遇到比行寬長的單字會在中間硬切（TextWrap.cut 沒有斷點時），方格的德文名斷成「Dunkelgraue／r Teppich」：
-- 先把放不下的單字截短加省略號（拉丁、西里爾、韓文詞）；有中日文字的字照框架逐字斷
local function fitWords(Text, s, w, font)
    if Text.fit(s, w, font) == s then return s end
    return (s:gsub("%S+", function(word)
        if ideographic(word) then return nil end
        local f = Text.fit(word, w, font)
        if f ~= word then return f end
    end))
end

-- s 斷成最多 max 行（框架 Text.wrap，rev 16）；斷不完時最後一行接上原文剩下的部分再 Text.fit，截掉的地方有省略號
function W.wrapMax(Text, s, w, font, max)
    s = fitWords(Text, s, w, font)
    local lines = Text.wrap(s, w, font)
    if #lines <= max then return lines end
    local out, pos = {}, 1
    for i = 1, max - 1 do
        out[i] = lines[i]
        local _, e = s:find(lines[i], pos, true)
        pos = (e or pos) + 1
    end
    out[max] = Text.fit(trim(s:sub(pos)), w, font)
    return out
end
local wrapMax = W.wrapMax

-- 方格名稱兩行：短名有換行（圖塊組／編號，Names.short）就各佔一行、各自截短，編號一定看得到；
-- 沒有（原版譯名）就斷成最多兩行
function W.tileLines(Text, s, w, font)
    local a, b = s:match("^(.-)\n(.*)$")
    if a then return { Text.fit(a, w, font), Text.fit(b, w, font) } end
    return wrapMax(Text, s, w, font, 2)
end

-- 方格的短名；整套（W.openSet）裡寫套裡的位置（西牆、柱子…）＋編號：種類混在一起，tileset 名都一樣。
-- 接成一行交給 tileLines 照字斷成兩行（不用換行分段）：位置字長的語言放不下時，方向字斷到第二行，被截的是後面的編號
function W.tileLabel(name)
    local set = W.st.set
    local off = set and set.at and set.at[name]
    if not off then return Names.short(name) end
    return getText("IGUI_MBLD_SetRole_" .. Sets.ROLES[off]) .. " " .. getText("IGUI_MBLD_Name_Num", name:match("_(%d+)$"))
end

-- 看得到的格子：補貼圖、斷好的短名（最多兩行）、缺料標記（有時間預算；沒做完的下一幀繼續）
local function prepareVisible(v)
    local grid = v.grid
    local items = grid:getItems()
    local n = #items
    if n == 0 then return end
    local tw = grid:tileWidth()
    if tw ~= v.textTW then v.text, v.textN, v.textTW = {}, 0, tw end
    local per, th, scroll = grid:perRow(), grid.rowHeight, grid.scrollOffset
    local firstI = math.floor(scroll / th) * per + 1
    local lastI = math.min(n, (math.floor((scroll + grid.height - 1) / th) + 1) * per)
    local t0 = getTimestampMs()
    for i = firstI, lastI do
        local name = items[i]
        texOf(v, name)
        if v.text[name] == nil then
            if v.textN >= CACHE_MAX then v.text, v.textN = {}, 0 end
            v.text[name] = W.tileLines(v.UI.Text, W.tileLabel(name), tw - 12, v.font)
            v.textN = v.textN + 1
        end
        if v.S and v.dim[name] == nil then setDim(v, name, isShort(v.S, name)) end
        if v.rot[name] == nil then
            if v.rotN >= CACHE_MAX then v.rot, v.rotN = {}, 0 end
            v.rot[name] = W.canTurn(name)
            v.rotN = v.rotN + 1
        end
        if getTimestampMs() - t0 >= BUDGET_MS then return end
    end
end

-- 放置時按旋轉鍵換得到別的朝向（或牆、柵欄、門框、窗框的另一面、屋頂的鏡像片）：照游標實際會用的那份算
-- （Turn.states；只有一個朝向時才換鏡像片，同 Cursor.new 的 mirrorName）。建造配方項目走原版游標，不標
function W.canTurn(name)
    local C, T = B.Cursor, B.Turn
    local e = C and T and Entry.resolve(name)
    return e ~= nil and e ~= false and (T.states(e).n > 1 or C.mirror(e) ~= nil)
end

-- 「放置時按 R 旋轉」；旋轉鍵沒綁時 nil
function W.turnHint()
    local key = getCore():getKey(KeybindId.ROTATE_BUILDING)
    if not (key and key > 0) then return nil end
    return getText("IGUI_MBLD_Tip_Rotate", getKeyName(key))
end

-- 格子的提示框與手把焦點說明：「名稱 · 還缺材料」；只給管理員、單張關掉的寫原因
function W.tipOf(v, name, ...)
    local short = ...
    if short == nil then short = v.dim[name] end
    local s = Names.of(name)
    if short == "admin" then return s .. getText("IGUI_MBLD_Sep") .. getText("IGUI_MBLD_Why_ADMIN_ONLY") end
    if short == "off" then
        local code, a = Entry.why(name)
        return s .. getText("IGUI_MBLD_Sep") .. W.whyText(code or "DISABLED_ITEM", a, name)
    end
    if short == true then
        -- 沒學會的配方（檢視未知配方開著時照列）寫沒學會、太暗寫太暗，不寫缺材料
        local r, why = Recipes.byId[name], "IGUI_MBLD_Tip_Short"
        if r and not Recipes.learned(W.playerNum, r) then why = "IGUI_MBLD_Recipe_NotLearned"
        elseif r and Recipes.dark(W.playerNum, r) then why = "IGUI_MBLD_Recipe_TooDark" end
        return s .. getText("IGUI_MBLD_Sep") .. getText(why)
    end
    if short == false then return s .. getText("IGUI_MBLD_Sep") .. getText("IGUI_MBLD_Tip_Ok") end
    return s
end

-- ===== 換成：同一組、同一條邊、同材料與工具的款式（W.openReplace，右鍵「換成...」）=====

-- 兩份成本的材料（{ [fullType] = 數量 }）、耗材次數（uses，天然地面的袋子也在這裡）與工具（清單，當集合比）都一樣
local function sameMap(a, b)
    for k, n in pairs(a or {}) do
        if (b or {})[k] ~= n then return false end
    end
    for k in pairs(b or {}) do
        if (a or {})[k] == nil then return false end
    end
    return true
end

-- 有沒有拆了退得回的整件材料（付的扣掉 fee，同 Place 的 refundable）：只收耗材次數的土、碎石地、整袋記在 fee 的
-- 黏土地，或倍率 0，拆除那行改寫「不退料」
local function anyItems(costs)
    for _, cc in ipairs(costs) do
        for ft, n in pairs(cc.items or {}) do
            if n > ((cc.fee or {})[ft] or 0) then return true end
        end
    end
    return false
end

local function sameCost(a, b)
    if not (sameMap(a.items, b.items) and sameMap(a.uses, b.uses)) then return false end
    if #a.tools ~= #b.tools then return false end
    local set = {}
    for _, t in ipairs(a.tools) do set[t] = true end
    for _, t in ipairs(b.tools) do
        if not set[t] then return false end
    end
    return true
end

-- 現在的價：照覆寫（Policy.costs）× 沙盒倍率（和詳情、伺服器同一份）；只收單格，取第一格
local function priceOf(kind, spr, mult)
    return B.Policy.costs(kind, { spr }, mult, spr, spr:getName())[1]
end

-- 這一項哪一面換得掉舊的那件：回朝向 0..4，或 nil。先比第 0 面的價：多數項目在這裡就淘汰，比找其他面便宜
-- （每一面要多查偏移、重算種類）；再找 Dismantle.swappable（同組、同一條邊、不是同一張、都單格）的那一面，
-- 不是第 0 面時那一面也要同價。
-- ponytail：第 0 面和舊的不同價、別的面同價的項目會漏掉（同一件各面的材質通常一樣）；要收就每一面都算價
local function replaceFace(rp, kind, name, mult)
    local spr = Entry.sprite(name)
    if not spr or not sameCost(rp.cost, priceOf(kind, spr, mult)) then return nil end
    local tileset, num = name:match("^(.*)_(%d+)$")
    local e = { name = name, spr = spr, kind = kind, tileset = tileset, num = tonumber(num) }
    local swappable = B.Dismantle.swappable
    for d = 0, 4 do
        local f = Entry.face(e, d)
        if f and (d == 0 or f ~= spr) and swappable(rp.kind, rp.spr, kind, f)
            and (d == 0 or sameCost(rp.cost, priceOf(kind, f, mult))) then
            return d
        end
    end
    return nil
end

-- 開始算：只掃同一組種類的桶（Dismantle.GROUP；沒列的＝同種類），管理員關掉的種類與圖塊組不掃。結果記在
-- st.replace.match，留到條件關掉、目錄整理完或沙盒改了（成本倍率）才重算（W.pump、W.syncSettings）
function W.startReplace(v, rp)
    local G, s = B.Dismantle.GROUP or EMPTY, Entry.settings()
    local g = G[rp.kind]
    local list, kinds = { n = 0 }, {}
    local bucket, kindSets = Index.bucket or EMPTY, Index.kindSets or EMPTY
    for _, k in ipairs(Entry.KINDS) do
        local sets, byTs = kindSets[k], bucket[k]
        if (k == rp.kind or (g and G[k] == g)) and Entry.kindOn(k, s) and sets and byTs then
            for j = 1, sets.n do
                local ts = sets[j]
                if not W.blocked(ts, k) then
                    local b = byTs[ts]
                    for i = 1, b.n do
                        list.n = list.n + 1
                        list[list.n] = b[i]
                        kinds[list.n] = k
                    end
                end
            end
        end
    end
    local mult = s.CostMultiplier or 1
    rp.cost = priceOf(rp.kind, rp.spr, mult)
    v.rep = { rp = rp, list = list, kinds = kinds, i = 0, match = {}, n = 0, mult = mult }
    v.repPct = 0
end

-- 每幀做一段（同「只看能蓋的」：每項要算成本、找朝向，一次做完會卡）；做完套用並回到頂端
local function runReplace(v)
    local job = v.rep
    local list, i = job.list, job.i
    local t0 = getTimestampMs()
    while i < list.n do
        i = i + 1
        -- 哪個圖塊的屬性讓成本計算丟錯就當不同材料，不要整個篩選停住（同 isShort）
        local ok, d = pcall(replaceFace, job.rp, job.kinds[i], list[i], job.mult)
        if ok and d then
            job.match[list[i]] = d
            job.n = job.n + 1
        end
        if i % 8 == 0 and getTimestampMs() - t0 >= BUDGET_MS then break end
    end
    job.i = i
    local pct = list.n > 0 and math.floor(i * 100 / list.n) or 100
    if pct ~= v.repPct then
        v.repPct = pct
        W.setStatus(v)
    end
    if i >= list.n then
        v.rep = nil
        job.rp.match, job.rp.count = job.match, job.n
        W.refilter(false)
    end
end

-- 換成條件的價寫成一行：「木板 2、釘子 4、鐵鎚」（沒有任何一項同材料時說明用）
local function priceText(cost)
    local parts = {}
    for ft, n in pairs(cost.items) do parts[#parts + 1] = getText("IGUI_MBLD_RowItem", getItemName(ft) or ft, tostring(n)) end
    for key, n in pairs(cost.uses or {}) do parts[#parts + 1] = getText("IGUI_MBLD_UseCount", Messages.useName(key), tostring(n)) end
    for _, t in ipairs(cost.tools) do parts[#parts + 1] = getTextOrNull("IGUI_MBLD_Tool_" .. t) or t end
    if #parts == 0 then return getText("IGUI_MBLD_Detail_NoMaterials") end
    return table.concat(parts, getText("IGUI_MBLD_ListSep"))
end

-- ===== 套用篩選 =====

-- 原因碼 → 玩家看的說明（Entry.why；右鍵挑圖塊的提示也用）。name＝那張圖：ENTITY 時查它有沒有建造配方
-- 第二個參數不叫 arg：標準 Lua 5.1 的 vararg 函式有一個隱含的區域變數 arg，會遮住同名的參數（Kahlua 沒有）
function W.whyText(code, detail, ...)
    local name = ...
    if code == "ENTITY" and name then
        -- 有功能、卻沒有建造配方的設施（咖啡機這類只有工作台、介面元件）：別叫玩家去學配方。
        -- Recipes.bySprite 收全部建造配方的每一張圖，這位玩家看不看得到都收
        Recipes.all()
        local r = Recipes.bySprite[name]
        if not r then
            code = "ENTITY_NONE"
        elseif r.onAdd == "ignoreFromBuildMenu" then
            -- 配方的 MOD 把它收在自己的介面：原版這支一律回 false（CraftRecipe_BuildMenu.lua:236-238；Neat Building 用它）
            return getText("IGUI_MBLD_Why_ENTITY_HIDDEN", detail and getRecipeDisplayName(detail) or r.name, W.sourceLabel(r.source))
        end
    end
    if code == "DISABLED_KIND" then
        -- 預設就關著的種類（水井）：沒有人關它，說「預設關閉、管理員可以打開」
        if Entry.KIND_OFF[detail] then code = "OFF_DEFAULT" end
        detail = Names.kind(detail)
    elseif code == "DISABLED_SOURCE" and detail then
        detail = W.modName(detail)
    elseif code == "ENTITY" and detail then
        -- 配方的顯示名稱（Translator.getRecipeName：沒有翻譯時回原名；LuaManager.java:8784-8789、Translator.java:691-701）
        detail = getRecipeDisplayName(detail)
    end
    return getTextOrNull("IGUI_MBLD_Why_" .. tostring(code), tostring(detail or "?")) or getText("IGUI_MBLD_Why_UNKNOWN")
end

-- 搜尋沒有結果時的標題與提示。完整圖塊名的說原因（原本叫玩家試較短的字，照做也找不到）：
-- 在目錄裡（或是這位玩家看得到的配方的圖）卻沒出現的，是被「只看能蓋的」或材料篩選濾掉；能蓋卻不在目錄的，
-- 是這版遊戲沒有它的貼圖（目錄只收有貼圖的），或目錄還在整理
function W.emptyQuery(q)
    local matEmpty = W.v ~= nil and W.v.matEmpty == true
    if not (q:find("_%d+$") and Entry.sprite(q)) then
        -- 搜到的項目全被材料濾掉：提示改說材料（試較短的字也找不到）
        return getText("IGUI_MBLD_Empty_Query", q), getText(matEmpty and "IGUI_MBLD_Empty_Material" or "IGUI_MBLD_Empty_QueryHint")
    end
    -- 實際列的是那張圖的整桶、替代項目或配方項目（listFor）：分類要照那個項目 ID 查，不能拿搜尋字查
    -- （狀態圖解析不了、配方要 recipe: ID）
    local alt = listedAlt(q)
    local r = Recipes.forSprite(W.playerNum, q)
    local item = exactBucket(q) and q or alt or (r and r.id)
    if item then
        -- 說材料的兩種情形：材料那關一項都沒過（v.matEmpty，runAffordable 記的），或要找的這一項自己沒用到那種材料
        -- （同一桶別項有過材料、卻被「只看能蓋的」濾掉時 matEmpty 是 false）。
        -- 其他才是「只看能蓋的」濾掉的
        local mat = W.st.material or "all"
        local byMat = matEmpty or (W.v ~= nil and mat ~= "all" and not hasMaterial(W.v, item, mat))
        return getText(byMat and "IGUI_MBLD_Empty_Material" or "IGUI_MBLD_Empty_Only"), nil
    end
    local code, arg = Entry.why(q)
    if code == "UNKNOWN" then return getText("IGUI_MBLD_Empty_Query", q), getText("IGUI_MBLD_Empty_QueryHint") end
    if not code then
        if not (B.Catalog and B.Catalog.state == "ready") then return getText("IGUI_MBLD_Catalog_Wait"), nil end
        code = "NO_TEXTURE"
    end
    return getText("IGUI_MBLD_Why_Title", q), W.whyText(code, arg, q)
end

local function prepareEmpty(v)
    local grid, st = v.grid, W.st
    v.emptyTitle, v.emptyHint = nil, nil
    if #grid:getItems() > 0 then
        v.clearBtn:setVisible(false)
        return
    end
    local cs = B.Catalog and B.Catalog.state
    local q = trim(st.query)
    local title, hint
    local rp = st.replace
    if cs == "failed" then
        title = getText("IGUI_MBLD_Catalog_Failed")
    elseif rp and not rp.match then
        title = cs == "ready" and getText("IGUI_MBLD_Replace_Finding", rp.label) or getText("IGUI_MBLD_Catalog_Wait")
    elseif rp and rp.count == 0 then
        -- 沒有任何一項同材料：寫出比的是哪一份價，玩家才知道為什麼（例：舊的是鐵皮牆，木牆都不列）
        title, hint = getText("IGUI_MBLD_Replace_None", rp.label), getText("IGUI_MBLD_Replace_NoneHint", priceText(rp.cost))
    elseif q ~= "" then
        title, hint = W.emptyQuery(q)
    elseif cs ~= "ready" then
        title = getText("IGUI_MBLD_Catalog_Wait")
    elseif v.matEmpty then
        -- 材料篩選下一項都沒有（runAffordable 記的；清單本來就空不算）：兩個篩選都開著、看最愛或最近使用時也說材料
        title = getText("IGUI_MBLD_Empty_Material")
    elseif st.cat == "fav" then
        title = getText("IGUI_MBLD_Empty_Fav")
    elseif st.cat == "recent" then
        title = getText("IGUI_MBLD_Empty_Recent")
    elseif st.only then
        title = getText("IGUI_MBLD_Empty_Only")
    else
        title = getText("IGUI_MBLD_Empty_None")
    end
    local w = math.max(40, grid.width - 24)
    local Text = v.UI.Text
    v.emptyTitle = Text.wrap(title, w, v.font)
    v.emptyHint = hint and Text.wrap(hint, w, v.font) or nil
    local b = v.clearBtn
    local room = grid.height - (q ~= "" and (b.height + 16) or 0)
    local lines = #v.emptyTitle + (v.emptyHint and #v.emptyHint or 0)
    if lines * (v.fh + 2) > room then
        v.emptyHint, lines = nil, #v.emptyTitle
    end
    v.emptyY = math.max(0, math.min(math.floor(grid.height * 0.25), room - lines * (v.fh + 2)))
    b:setVisible(q ~= "" and not v.page)
    b:setX(grid:getX() + math.floor((grid.width - b.width) / 2))
    b:setY(grid:getY() + v.emptyY + lines * (v.fh + 2) + 16)
end

function W.setStatus(v)
    local C = B.Catalog
    local cs = C and C.state
    v.statusLegend = false
    if cs == "failed" then
        v.statusText = v.UI.Text.fit(getText("IGUI_MBLD_Catalog_Failed"), v.status.width, v.font)
    elseif cs ~= "ready" then
        v.statusText = getText("IGUI_MBLD_Catalog_Running", tostring(v.catPct or 0))
    elseif v.aff then
        v.statusText = getText("IGUI_MBLD_Status_Checking", tostring(v.affPct or 0))
    elseif v.rep then
        v.statusText = getText("IGUI_MBLD_Status_Replacing", tostring(v.repPct or 0))
    else
        local n, off = tostring(#v.grid:getItems()), W.kindsOff()
        v.statusText = off > 0 and getText("IGUI_MBLD_Status_CountOff", n, tostring(off)) or getText("IGUI_MBLD_Status_Count", n)
        v.statusLegend = true -- 計數後面接方格標記的圖例（W.drawStatus）
    end
end

local function indexOf(list, name)
    for i = 1, #list do
        if list[i] == name then return i end
    end
    return nil
end

local function applyItems(v, list, jump, keep)
    local grid = v.grid
    grid:setItems(list)
    -- 重算（keep：整理進度、材料、最愛）留住玩家選的那格；換了條件，或還沒選時，才選完整圖塊名那一張（jump）
    -- v.reselect：關掉「找可用的框」回原本的清單時選回那扇門或窗（W.clearSet 設的，只用一次）。不直接設 v.selName：
    -- 清單分批篩選時跨幀才到這裡，中間 W.pump 會把 v.selName 寫回方格目前選的那格。那一項不在這份清單裡
    -- （分批還沒套用時玩家又用吸管挑了別的）就照平常的規則選
    local re, want = v.reselect, keep and v.selName or jump or v.selName
    v.reselect = nil
    local idx = re and indexOf(list, re) or nil
    if idx then
        want = re
    elseif want then
        idx = indexOf(list, want)
    end
    grid:setSelectedIndex(idx)
    if idx and (not keep or want ~= v.selName) then
        grid:scrollToIndex(idx)
    elseif not keep then
        grid:setScrollOffset(0)
    end
    v.selName = idx and want or nil
    v.detailDirty = true
    prepareEmpty(v)
    W.setStatus(v)
end

-- 完整圖塊名命中（jump）時 listFor 不看頁籤、分類、來源：畫面上的頁籤、左欄與分類下拉、來源也換成「全部」，才和
-- 方格列的一致（2026-11-17 實機：搜 roofs_01_0 後窄版下拉還寫「坡道」）。原本的記在 st.jumpPrev，搜尋字不再是
-- 完整圖塊名（改字、清掉）時換回去；玩家自己換頁籤、分類、來源（leaveJump）或開「換成」就不回去。
-- 回 true＝換回了原本的條件，清單要照它重列
local function syncJump(v, jump)
    local st = W.st
    if jump then
        if st.tab == "all" and (st.cat or "all") == "all" and st.source == "all" then return false end
        st.jumpPrev = st.jumpPrev or { tab = st.tab, cat = st.cat, source = st.source }
        st.tab, st.cat, st.source = "all", "all", "all"
    elseif st.jumpPrev then
        local p = st.jumpPrev
        st.jumpPrev = nil
        st.tab, st.cat, st.source = p.tab, p.cat, p.source
    else
        return false
    end
    v.tabs:setSelected(st.tab, true)
    W.refreshTabs(v) -- 換回的頁籤這段時間被管理員關掉了：回「全部」
    W.refreshSources(v) -- 換回的來源沒有了：回「全部」
    W.refreshCats(v)
    return not jump
end

-- keep＝true：保留捲動位置（整理進度、材料變動的重算）；false：換了條件，回到頂端或捲到選取
function W.refilter(keep)
    local v = W.v
    if not v then return end
    if not keep then W.resetPick(v) end -- 換了條件：之後點同一格只是選取，不接著上一下算雙擊
    local st = W.st
    st.fav = Favorites.list
    local out, jump = W.filter(st)
    if not st.set and syncJump(v, jump) then out, jump = W.filter(st) end
    -- 「只看能蓋的」還沒做完的那一批是換了條件（keep＝false，例：挑圖塊要選到那張）時，這次也照換了條件套，不然
    -- applyItems 會留住舊的選取
    if v.aff and not v.aff.keep then keep = false end
    -- 選著的子種類還在分批算（runSubs）：方格等算好再換（同「只看能蓋的」），中間有過換了條件的就照換了條件套
    local ck, sub = W.catKind(st.cat or "all")
    -- 搜尋命中照屬性分、還沒算好的子種類（W.searchWait，listFor 記的）也一樣等
    local wk = sub and not jump and not st.set and ck or (not jump and not st.set and W.searchWait) or nil
    if wk and v.subs and waitSubs(v, wk) then
        v.aff = nil
        v.subKeep = keep and v.subKeep ~= false
        W.setStatus(v)
        return
    end
    v.subKeep = nil
    local only, mat = st.only and v.S ~= nil, st.material or "all"
    if only or mat ~= "all" then
        -- 「只看能蓋的」與材料篩選：逐項查很貴（每項要解析與算成本），分批做，做完才換方格內容
        v.aff = { list = out, i = 0, out = { n = 0 }, jump = jump, keep = keep, only = only, mat = mat ~= "all" and mat or nil }
        v.affPct = 0
        W.setStatus(v)
        return
    end
    v.aff, v.matEmpty = nil, false
    applyItems(v, out, jump, keep)
end

local function runAffordable(v)
    local job = v.aff
    local list, out, i = job.list, job.out, job.i
    local t0 = getTimestampMs()
    while i < list.n do
        i = i + 1
        local name = list[i]
        local keep = not job.mat or hasMaterial(v, name, job.mat)
        if keep and job.mat then job.hit = true end
        if keep and job.only then
            local d = v.dim[name]
            if d == nil then d = isShort(v.S, name) end
            keep = not d
        end
        if keep then
            out.n = out.n + 1
            out[out.n] = name
        end
        if i % 16 == 0 and getTimestampMs() - t0 >= BUDGET_MS then break end
    end
    job.i = i
    local pct = list.n > 0 and math.floor(i * 100 / list.n) or 100
    if pct ~= v.affPct then
        v.affPct = pct
        W.setStatus(v)
    end
    if i >= list.n then
        -- 本來就沒有項目（list 是空的）不算被材料濾掉
        v.aff, v.matEmpty = nil, job.mat ~= nil and not job.hit and list.n > 0
        applyItems(v, out, job.jump, job.keep)
        -- ponytail：清單很長時玩家一直走動，摘要每秒變，會一輪接一輪重查；要省就改成只在背包變動時重查
        if v.affStale then
            v.affStale = false
            W.refilter(true)
        end
    end
end
W.runAffordable = runAffordable -- 離線測試用（同 W.isShort）

-- ===== 詳情（選取改變、材料摘要改變、版面改變時才重組畫圖指令）=====

local function add(ops, o)
    ops.n = ops.n + 1
    ops[ops.n] = o
end

local function text(ops, s, x, y, c, font)
    add(ops, { t = "text", s = s, x = x, y = y, c = c, f = font })
end

-- 一段字最多 max 行（預設兩行：名稱、來源、佔地這類短欄位放不下就截字加省略號）；回下一行的 y
local function para(v, ops, s, x, y, w, col, ...)
    local max = ...
    for _, line in ipairs(wrapMax(v.UI.Text, s, w, v.font, max or 2)) do
        text(ops, line, x, y, col, v.font)
        y = y + v.fh + 4
    end
    return y
end

-- 前面加警告圖示、整段用警告色（只能砸不退料、永久上鎖的窗：蓋之前要看得到，不截字）；回下一行的 y
local function warnLines(v, ops, s, y, w)
    local c, fh = v.colors, v.fh
    add(ops, { t = "icon", key = "warning", x = 0, y = y + math.floor((fh - 16) / 2), size = 16, c = c.warning })
    for _, line in ipairs(v.UI.Text.wrap(s, w - 20, v.font)) do
        text(ops, line, 20, y, c.warning, v.font)
        y = y + fh + 4
    end
    return y
end

local function costInfo(v, e)
    local sprites, cells = {}, Entry.cells(e.spr)
    for i, c in ipairs(cells) do sprites[i] = c[4] end
    local costs = B.Policy.costs(e.kind, sprites, Entry.settings().CostMultiplier or 1, e.spr, e.name)
    local total = Cost.sum(costs)
    local missing, tools
    local M = B.Materials
    if v.S and M and M.short and not v.S.cheat then missing, tools = M.short(v.S, total) end
    return total, costs, missing, tools
end

local function toolName(tag)
    return getTextOrNull("IGUI_MBLD_Tool_" .. tag) or tag
end

-- 材料一列：圖示（itex，可以是 nil）、名稱（最多兩行）、靠右的「有／要」；缺的整列警告色、數量左邊加警告圖示。回下一行的 y
local function matRow(v, ops, y, dw, itex, label, qty, short)
    local c, fh = v.colors, v.fh
    local col = short and c.warning or c.text
    local qtyW = getTextManager():MeasureStringX(v.font, qty)
    if itex then add(ops, { t = "tex", tex = itex, x = 0, y = y + math.floor((fh - 16) / 2), w = 16, h = 16 }) end
    add(ops, { t = "textR", s = qty, x = dw, y = y, c = col, f = v.font })
    if short then add(ops, { t = "icon", key = "warning", x = dw - qtyW - 20, y = y + math.floor((fh - 16) / 2), size = 16, c = c.warning }) end
    return para(v, ops, label, 20, y, dw - 20 - qtyW - (short and 22 or 4), col)
end

-- 耗材列的圖示：照標籤收的用代表的那種桶子，其他照 fullType
local USE_ICON = { [Cost.CONCRETE] = "Base.BucketClayCement" }

-- 硬核「需要技能」打開時：回 說明, 夠不夠（Check.skill，伺服器同一個判斷）；不要求技能回 nil
local function skillInfo(e)
    local C = B.Check
    if not (C and C.skill) then return nil end
    local perk, level, have, enough = C.skill(getSpecificPlayer(W.playerNum), e.kind, e.spr, nil, e.name)
    if not perk then return nil end
    local name = getText("IGUI_perks_" .. perk)
    if enough then return getText("IGUI_MBLD_Detail_Skill", name, tostring(level)), true end
    return getText("IGUI_MBLD_Detail_SkillShort", name, tostring(level), tostring(have)), false
end

-- 佔地（寬×深）：多格照 grid；樓梯照方向是 3×1 或 1×3、坡道沿上坡方向 n 格（上一層的平台都不算）。
-- 挖地下室照 Entry.cells 挖開的格子：地面的落腳處本來就有地板、樓梯上方的洞和樓梯同一格，都不另算。入口是樓梯三片
-- 加前方 3×2 的室，往南 3×5、往東 5×3；不是整個長方形時第三個回值是格線要畫的格子 { [列 × 寬 ＋ 欄]＝true }
local function footprint(spr, kind)
    if kind == "dig" then
        local x0, y0, x1, y1, dug = math.huge, math.huge, -math.huge, -math.huge, {}
        for _, c in ipairs(Entry.cells(spr)) do
            if c[5] ~= "platform" and c[5] ~= "hole" then
                dug[#dug + 1] = c
                x0, y0, x1, y1 = math.min(x0, c[1]), math.min(y0, c[2]), math.max(x1, c[1]), math.max(y1, c[2])
            end
        end
        local w, d = x1 - x0 + 1, y1 - y0 + 1
        if #dug == w * d then return w, d end
        local mask = {}
        for _, c in ipairs(dug) do mask[(c[2] - y0) * w + c[1] - x0] = true end
        return w, d, mask
    end
    local t = spr:getType()
    if B.Rules.typeCode(t) == "stairs" then
        if B.Rules.westStairs(t) then return 3, 1 end
        return 1, 3
    end
    local ramp = kind == "ramp" and Entry.rampSet and Entry.rampSet(spr)
    if ramp then
        if ramp.dx ~= 0 then return ramp.n, 1 end
        return 1, ramp.n
    end
    local grid = spr:getSpriteGrid()
    if not grid then return 1, 1 end
    return grid:getWidth(), grid:getHeight()
end
W.footprint = footprint -- 離線測試用（同 W.runSubs）

-- 預覽框高（detailFull）
local function boxHeight(v, dw)
    return math.min(math.floor(150 * v.s), math.floor(dw * 0.75))
end

-- 詳情的屋頂示範房：形狀只有 RP.st.shape 一份（只在屋頂助手面板選），這裡只夾出這一套做得出的來顯示、不寫回（換到 30 度
-- 那套時不洗掉 45 度的平頂；RP.fix 開面板時照同一規則夾）；方向照屋頂助手上次用的，不合就第一個。回形狀定義、方向
local function roofPick(v)
    local def
    for _, d in ipairs(v.roofShapes) do
        if d.id == B.RoofPanel.st.shape then def = d end
    end
    def = def or v.roofShapes[1]
    local dir = def.dirs[1]
    for _, d in ipairs(def.dirs) do
        if d == B.RoofPanel.st.dir then dir = d end
    end
    return def, dir
end

-- 放了東西時的疊圖（Index.full：目錄整理時反查）→ 容器圖、疊圖的貼圖；沒有回 nil。引擎只疊有容器的物件，爐子類建成
-- IsoStove 不疊（ContainerOverlays.java:141-147）
local function fullTex(e)
    local over = Index.full[e.name]
    if not over or B.Place.applianceOf(e.spr) == "IsoStove" or not B.Place.capacitiesOf(e.spr, true) then return nil end
    local base, tex = getTexture(e.name), getTexture(over)
    if base and tex then return base, tex end
    return nil
end

-- 你打開時看到的容量（ItemContainer.getEffectiveCapacity；背包視窗顯示這個，ISInventoryPage.lua:484）。Java 用 float 乘
-- （1.3F、0.7F）再取整，這裡先捨入到 float 的精度：容量 90 加「整齊」是 116，不是 117
local function toFloat(x)
    if x <= 0 then return 0 end
    local e = 1
    while e * 2 <= x do e = e * 2 end
    while e > x do e = e / 2 end
    local ulp = e / 8388608 -- float 尾數 23 位
    return math.floor(x / ulp + 0.5) * ulp
end
local function openedCap(cap, organized)
    if organized then return math.floor(math.max(toFloat(cap * 1.2999999523162842), cap + 1)) end
    return math.floor(math.max(toFloat(cap * 0.699999988079071), 1))
end

-- 蓋好後的容量那一行（Place.capacitiesOf：和蓋出來的同一份），沒有容器回 nil。sprites＝佔地每一格的圖（多格的原點那格不一定
-- 有容器）；raw＝不套倍率（建造配方）。一格：「容量：50」，一格兩個容器寫名稱（名稱同背包視窗）；每格一樣：「每格容量：50 ·
-- 格數：2」；不一樣照格子順序列。有整齊、雜亂特質時括號補你打開時的數字（使用者 2026-12-05 選）
local function capacityText(sprites, raw, player)
    local cells, keys = {}, {}
    for _, spr in ipairs(sprites) do
        local boxes = B.Place.capacitiesOf(spr, raw)
        if boxes then
            local k = {}
            for i, b in ipairs(boxes) do k[i] = tostring(b[1]) .. "=" .. b[2] end
            cells[#cells + 1], keys[#keys + 1] = boxes, table.concat(k, ",")
        end
    end
    if #cells == 0 then return nil end
    local same = true
    for i = 2, #keys do
        if keys[i] ~= keys[1] then same = false end
    end
    local sep = getText("IGUI_MBLD_ListSep")
    local function list(f)
        local parts = {}
        for ci = 1, same and 1 or #cells do
            local boxes = cells[ci]
            for _, b in ipairs(boxes) do
                local n = tostring(f(b[2]))
                if #boxes > 1 then n = (getTextOrNull("IGUI_ContainerTitle_" .. tostring(b[1])) or tostring(b[1])) .. " " .. n end
                parts[#parts + 1] = n
            end
        end
        return table.concat(parts, sep)
    end
    local s = list(function(cap) return cap end)
    if player and (player:hasTrait(CharacterTrait.ORGANIZED) or player:hasTrait(CharacterTrait.DISORGANIZED)) then
        local org = player:hasTrait(CharacterTrait.ORGANIZED)
        s = getText("IGUI_MBLD_Detail_CapacityOpen", s, list(function(cap) return openedCap(cap, org) end))
    end
    if same and #cells > 1 then return getText("IGUI_MBLD_Detail_CapacityEach", s, tostring(#cells)) end
    return getText("IGUI_MBLD_Detail_Capacity", s)
end
W.capacityText = capacityText -- 離線測試用（同 W.runSubs）

-- 詳情的大圖卡：原比例＋佔地格線，認得出整套的屋頂改畫示範房；從 y 開始畫，回下一個 y 與佔地寬、深
local function bigBox(v, ops, e, y)
    local c, s = v.colors, v.s
    local dw = v.detail.width
    local boxH = boxHeight(v, dw)
    add(ops, { t = "box", x = 0, y = y, w = dw, h = boxH, c = c.border or c.textFaint })
    -- 屋頂：這一套蓋在示範房上的樣子（RoofPanel.sample 照組、形狀、方向記住，這裡每秒重組只查表）
    local demo
    if v.roofShapes then
        local def, dir = roofPick(v)
        demo = B.RoofPanel.sample(v.roofSet, def.id, dir)
    end
    local tex, layer, base, over
    if not demo then
        tex, layer = texOf(v, e.name)
        base, over = fullTex(e)
    end
    if demo then
        local bw, bh = dw - 12, boxH - 12
        local sc = math.min(bw / demo.w, bh / demo.h)
        add(ops, { t = "iso", demo = demo, s = sc, x = 6 + (bw - demo.w * sc) / 2, y = y + 6 + (bh - demo.h * sc) / 2 })
    elseif over and v.fullOn then
        add(ops, { t = "full", base = base, over = over, x = 6, y = y + 6, w = dw - 12, h = boxH - 12 })
    elseif tex then
        if layer then
            add(ops, { t = "layer", base = layer, tex = tex, x = 6, y = y + 6, w = dw - 12, h = boxH - 12 })
        else
            add(ops, { t = "tex", tex = tex, x = 6, y = y + 6, w = dw - 12, h = boxH - 12 })
        end
    end
    local fw, fd, mask = footprint(e.spr, e.kind)
    local cell = math.max(6, math.floor(10 * s))
    local gridX = dw - 6
    if fw * fd > 1 and not demo then -- 1×1 不畫佔地格線
        gridX = dw - 6 - fw * cell
        add(ops, { t = "grid", x = gridX, y = y + boxH - 6 - fd * cell, cols = fw, rows = fd, cell = cell, c = c.textMuted,
            mask = mask })
    end
    -- 「放了東西時」切換鈕：大圖右下角、佔地格線左邊；找得到疊圖才出現（prepareDetail 照 v.fullShown 顯示）
    if over and v.fullBtn then
        local b = v.fullBtn
        b:setX(math.max(6, gridX - (gridX < dw - 6 and GAP or 0) - b.width))
        b:setY(y + boxH - 6 - b.height)
        v.fullShown = true
    end
    return y + boxH + GAP, fw, fd
end

-- 寬、中版（介面改版 1212：先寫能不能蓋，再列材料工具，大圖與參考資料在後）：名稱、缺幾樣、蓋之前要知道的警告、
-- 材料（圖示＋有／要）、工具、技能、種類說明、大圖卡、佔地與其他灰字
local function detailFull(v, ops, e, total, costs, missing, tools)
    local c = v.colors
    local dw = v.detail.width
    local Text, lh = v.UI.Text, v.fh + 4
    local pl = getSpecificPlayer(W.playerNum)
    local y = 0
    local fhM = getTextManager():getFontHeight(UIFont.Medium)
    -- 名稱最多三行，第三行接上剩下的字截短（完整 tileset ID 是搜尋要用的字，截掉處要看得出來）
    for _, line in ipairs(wrapMax(Text, Names.of(e.name, e.kind), dw, UIFont.Medium, 3)) do
        text(ops, line, 0, y, c.text, UIFont.Medium)
        y = y + fhM + 2
    end
    y = y + 2
    -- 還缺幾樣：和方格右上的 ⚠ 同一個判斷（isShort：缺料、缺工具、技能不夠；建造作弊與只給管理員的不算缺）
    local locked = B.Policy.locked(e, pl)
    local sk, enough = skillInfo(e)
    if v.S and not v.S.cheat and not locked then
        local n = tools and #tools or 0
        if missing then for _ in pairs(missing) do n = n + 1 end end -- 不能 pairs(EMPTY)：它是 { n = 0 }，會多算一樣
        if n > 0 then
            y = para(v, ops, getText("IGUI_MBLD_Detail_Short", tostring(n)), 0, y, dw, c.warning, math.huge)
        elseif sk and not enough then
            y = para(v, ops, getText("IGUI_MBLD_Detail_ShortSkill"), 0, y, dw, c.warning, math.huge)
        end
    end
    -- 只給管理員蓋、自己不是：名稱下面就寫（建造鈕按了會被伺服器拒絕）
    if locked then y = warnLines(v, ops, getText("IGUI_MBLD_Why_ADMIN_ONLY"), y, dw) + 2 end
    -- 屋頂助手按不了的原因（認不出整套、圖被關掉）：不捲動就看得到
    if v.roofWhy then y = para(v, ops, getText(v.roofWhy), 0, y, dw, c.textMuted, math.huge) + 2 end
    local p = e.spr:getProperties()
    -- 永久上鎖的窗照樣列（使用者 2026-10-30 選），蓋之前標出來：原版建構子設成永久上鎖，開窗一開頭就跳過
    -- （IsoWindow.java:91,737）；打破窗不看這個鎖（:264-306）
    if e.kind == "window" and p:has("WindowLocked") then
        y = warnLines(v, ops, getText("IGUI_MBLD_Detail_WindowLocked"), y, dw)
    end
    -- 牆型窗寫「不用窗框」，直接放在空邊；原版沒有窗框牆可配的全高窗指出它的框是哪一種（Rules.TALL_WINDOW，同 Place.caution）
    if e.kind == "window" then
        if B.Rules.framedWindow(e.spr) then
            y = warnLines(v, ops, getText("IGUI_MBLD_Detail_WindowNoFrame"), y, dw)
        else
            local frame = B.Rules.TALL_WINDOW[p:get("WindowShape") or ""]
            if frame then y = warnLines(v, ops, getText("IGUI_MBLD_Detail_WindowFrame_" .. frame), y, dw) end
        end
    end
    -- 只能砸、不退料、用斧頭砍的放在材料前面：照樣能蓋，不捲動就要看得到（設計稿）；一般拆除方式在後面的灰字
    local refund = Cost.refund and Cost.refund(e.kind, e.spr)
    if refund == "none" or refund == "chop" then -- 挖掉的地要用回填填回，另寫一句（砸也砸不回去）；回填本身不寫拆除方式；樹用斧頭砍
        if e.name ~= Entry.DIG_FILL then
            y = warnLines(v, ops, getText(e.kind == "dig" and "IGUI_MBLD_Refund_dig" or "IGUI_MBLD_Refund_" .. refund), y, dw)
        end
        -- 開著建造作弊時不能種樹（Check.item 的 TREE_CHEAT）：放之前就在詳情說
        if e.kind == "tree" and B.Materials.cheat(pl) then
            y = warnLines(v, ops, getText("IGUI_MBLD_Refuse_TREE_CHEAT"), y, dw)
        end
        -- 裝了 Basement Building 時兩邊都挖不了（Basement.pre 回 DIG_BD）：放之前就在詳情說；回填不受影響，不寫
        if e.kind == "dig" and e.name ~= Entry.DIG_FILL and B.Basement and B.Basement.bd() then
            y = warnLines(v, ops, getText("IGUI_MBLD_Refuse_DIG_BD"), y, dw)
        end
        -- 地下室三項的種類說明接在這裡（入口那段約 5 行，放最後預設大小要捲才看得到；使用者 2026-11-27 選）
        if e.kind == "dig" then
            y = y + 4
            local note = getText(e.name == Entry.DIG_CELL and "IGUI_MBLD_Note_digCell"
                or e.name == Entry.DIG_FILL and "IGUI_MBLD_Note_digFill" or "IGUI_MBLD_Note_digEntry")
            for _, line in ipairs(Text.wrap(note, dw, v.font)) do
                text(ops, line, 0, y, c.textMuted, v.font)
                y = y + lh
            end
        end
    end
    y = y + 4
    text(ops, getText("IGUI_MBLD_Detail_Materials"), 0, y, c.textMuted, v.font)
    y = y + lh
    local any, boxed, USE = false, false, B.Materials.USE
    -- 不只在身上時，下一行寫各從哪裡來（身上 4 · 旁邊的箱子 9）；S.parts／S.useParts 在讀過那一種之後才有
    local function sources(pt)
        if not (pt and (pt[2] > 0 or pt[3] > 0)) then return end
        local src = {}
        if pt[1] > 0 then src[#src + 1] = getText("IGUI_MBLD_From_Carried", tostring(pt[1])) end
        if pt[2] > 0 then src[#src + 1] = getText("IGUI_MBLD_From_Ground", tostring(pt[2])) end
        if pt[3] > 0 then src[#src + 1] = getText("IGUI_MBLD_From_Boxes", tostring(pt[3])) end
        y = para(v, ops, table.concat(src, getText("IGUI_MBLD_Sep")), 20, y, dw - 20, c.textMuted)
        boxed = boxed or pt[3] > 0
    end
    for ft, need in pairs(total.items) do
        any = true
        local k = B.Materials.keyOf(total, ft) -- 覆寫材料要耐久滿的那幾種只數全新的（同缺料判斷）
        y = matRow(v, ops, y, dw, itemTexOf(ft), getItemName(ft) or ft,
            getText("IGUI_MBLD_HaveNeed", tostring(v.S and v.S.items[k] or 0), tostring(need)), missing and missing[ft])
        sources(v.S and v.S.parts and v.S.parts[k])
    end
    -- 耗材寫次數：硬核「原版材料」（一桶黏土漿 4 次、噴槍 10 次、焊條 20 次）與碎石、泥土、沙地的袋子（一袋 4 次）
    for key, need in pairs(total.uses or EMPTY) do
        any = true
        y = matRow(v, ops, y, dw, itemTexOf(USE_ICON[key] or key), Messages.useName(key),
            getText("IGUI_MBLD_UsesHaveNeed", tostring(v.S and v.S.uses[key] or 0), tostring(need)),
            missing and missing[USE .. key])
        sources(v.S and v.S.useParts and v.S.useParts[key])
    end
    if not any then
        text(ops, getText("IGUI_MBLD_Detail_NoMaterials"), 0, y, c.text, v.font)
        y = y + lh
    end
    if boxed then y = para(v, ops, getText("IGUI_MBLD_From_BoxRule"), 0, y, dw, c.textMuted) end
    if #total.tools > 0 then
        y = y + 4
        text(ops, getText("IGUI_MBLD_Detail_Tools"), 0, y, c.textMuted, v.font)
        y = y + lh
        local lacking = {}
        for _, t in ipairs(tools or EMPTY) do lacking[t] = true end
        for _, t in ipairs(total.tools) do
            local col = lacking[t] and c.warning or c.text
            if lacking[t] then add(ops, { t = "icon", key = "warning", x = 0, y = y + math.floor((v.fh - 16) / 2), size = 16, c = c.warning }) end
            y = para(v, ops, toolName(t), 20, y, dw - 20, col)
        end
        if e.kind == "dig" then y = para(v, ops, getText("IGUI_MBLD_Detail_ToolWear"), 0, y, dw, c.textMuted) end
    end
    if sk then
        y = y + 4
        if enough then y = para(v, ops, sk, 0, y, dw, c.textMuted) else y = warnLines(v, ops, sk, y, dw) end
    end
    -- 管理員改過這一項的材料或技能（Items）：寫出來，玩家才知道為什麼和別台伺服器不一樣。沒改過的其他 MOD 圖塊寫明材料是照圖塊
    -- 估的：各 MOD 自己選單裡的配方讀不到，價錢會和原 MOD 不同（2026-12-02 Toy 回報台鋸，使用者要求寫清楚）
    local ov = B.Policy.override(e.spr, e.name)
    if ov and (ov.items or ov.perk) then
        y = para(v, ops, getText("IGUI_MBLD_Detail_ServerSet"), 0, y, dw, c.textMuted)
    elseif W.sourceOf(e.tileset) ~= "vanilla" then
        y = para(v, ops, getText("IGUI_MBLD_Detail_ModEstimate"), 0, y, dw, c.textMuted, math.huge)
    end
    -- 其他種類的說明（樓梯、屋頂、燈、窗簾）接在材料後面、大圖前面（使用者 2026-10-30 選詳情可以捲動；地下室三項的說明在
    -- 拆除那句後面，上面），擋得住的限制游標也會標。屋頂約一半的片不擋雨（沒有 BlockRain 也不是地板，
    -- IsoGridSquare.java:2656-2657 的 hasRainBlockingTile），換一句；路燈與發光招牌（sprite 帶 streetlight）引擎只在夜裡
    -- 點亮（LightingJNI.java:282-294），本工具接發電機的補亮也照這條（Lights.lua），換一句。接水管的（sprite 帶
    -- waterPiped：水槽、馬桶、浴缸、淋浴）照原版搬家具沒有自來水（Place.lua 寫 canBeWaterPiped），原版「接水管」是從上一層
    -- 3×3 的裝水容器取水（IsoObject.java:2478-2529,2687-2726），停水前沒有水源也給這個選項，玩家按了以為壞掉，換一句說明。
    -- 帶 makeWindowInvincible 的牆（商場鐵捲門）同一格的窗不能用互動鍵開關、爬過（IsoPlayer.java:5234-5237），寫出來。
    -- 帶 WallOverlay 的掛牆物（Rules.onWall）有牆時貼在牆上、牆沒了跟著消失，寫出來
    local key = e.kind
    if key == "roof" then
        if not (p:has(IsoFlagType.BlockRain) or p:has(IsoFlagType.solidfloor)) then key = "roofOpen" end
    elseif key == "light" and p:has("streetlight") then
        key = "lightStreet"
    elseif key == "wall" and p:has(IsoFlagType.makeWindowInvincible) then
        key = "shutter"
    elseif key == "plant" and not p:has("IsMoveAble") then
        key = "plantGrass" -- 草與野花：不能搬，原版「移除草」拿得掉（水井 well、能搬的植物照種類那句）
    elseif key == "well" and Entry.settings().FiniteWellWater == true then
        key = "wellFinite" -- 有限水（Place.wellName）：蓋好是空的 400 公升水箱
    elseif MinidoracatBuilder.Rules.onWall(key, e.spr) then
        key = "wallHang"
    elseif p:has(IsoFlagType.waterPiped) then
        key = "plumb"
    end
    local note = e.kind ~= "dig" and getTextOrNull("IGUI_MBLD_Note_" .. key) or nil
    if note and key:sub(1, 4) == "roof" then note = MinidoracatBuilder.Cursor.keyText(note) end
    if note then
        y = y + 4
        for _, line in ipairs(Text.wrap(note, dw, v.font)) do
            text(ops, line, 0, y, c.textMuted, v.font)
            y = y + lh
        end
    end
    local fw, fd
    y, fw, fd = bigBox(v, ops, e, y + 4)
    -- 朝向數照游標實際輪流的那份（Turn.states）；只有一個朝向的屋頂另有鏡像片
    local n = B.Turn.states(e).n
    local faces = n + (n == 1 and B.Cursor.mirror(e) and 1 or 0)
    local size = getText("IGUI_MBLD_Detail_Size", tostring(fw), tostring(fd), tostring(faces))
    local turn = W.canTurn(e.name) and W.turnHint()
    if turn then size = size .. getText("IGUI_MBLD_Sep") .. turn end
    y = para(v, ops, size, 0, y, dw, c.textMuted)
    -- 疊放上限照原版疊箱子：自己可疊又是桌面，下面那件也是桌面，總高 ≤ 96（Place.STACK_MAX；
    -- ISMoveableSpriteProps.lua:1772-1776），第 N 層要 N × Surface ≤ 96；引擎一格只記 8 種檯面高度，最多 8 層
    -- （Place.SURFACE_MAX，Check.item 擋）。疊兩個就超過、或自己不是桌面的（例：UMCTP
    -- 畫好高度的半箱）疊不上，不寫。自己帶 IsTableTop 的走前面放桌上那一支（:1751-1763，同格只放一件），自己帶 IsHigh
    -- 的放下後那格就有 IsHigh（疊放那支要沒有，:1772），也不寫
    local surf = tonumber(p:get("Surface")) or 0
    if p:has("IsStackable") and p:has("IsTable") and not p:has("IsTableTop") and not p:has("IsHigh") and surf > 0
        and surf * 2 <= B.Place.STACK_MAX then
        local layers = tostring(math.min(math.floor(B.Place.STACK_MAX / surf), B.Place.SURFACE_MAX))
        for _, line in ipairs(Text.wrap(getText("IGUI_MBLD_Detail_Stackable", layers), dw, v.font)) do
            text(ops, line, 0, y, c.textMuted, v.font)
            y = y + lh
        end
    end
    -- 蓋好後的耐久（Place.durabilityOf：和 Place.build 同一份數字；nil＝殭屍本來就不打，不寫）
    local hp, proofed, skilled = B.Place.durabilityOf(e.kind, e.spr, pl)
    if hp then
        local hk = proofed and "IGUI_MBLD_Detail_HealthProof" or skilled and "IGUI_MBLD_Detail_HealthSkill" or "IGUI_MBLD_Detail_Health"
        for _, line in ipairs(Text.wrap(getText(hk, tostring(math.floor(hp))), dw, v.font)) do
            text(ops, line, 0, y, c.textMuted, v.font)
            y = y + lh
        end
    end
    -- 蓋好後的容量（Discord 許願，2026-12-05）：多格的每一格都看
    local cellSprs = {}
    for i, cl in ipairs(Entry.cells(e.spr)) do cellSprs[i] = cl[4] end
    local cap = capacityText(cellSprs, false, pl)
    if cap then y = para(v, ops, cap, 0, y, dw, c.textMuted, math.huge) end
    -- 滑門：除了門框也能裝在牆頂橫條底下（Rules.slidingDoor；Place.check 門分支）
    if e.kind == "door" and B.Rules.slidingDoor(p) and not B.Rules.grouped(p) then
        for _, line in ipairs(Text.wrap(getText("IGUI_MBLD_Detail_SlidingDoorFrame"), dw, v.font)) do
            text(ops, line, 0, y, c.textMuted, v.font)
            y = y + lh
        end
    end
    -- 一般拆除方式（水面不收料、填平是換回原本的地面，種類說明已經寫了）。沒有整件材料（只收耗材次數的土、碎石地，或倍率 0）：
    -- 本工具拆照樣拆，只是不退料
    if refund and refund ~= "none" and refund ~= "chop" and e.kind ~= "water" then
        local rk = refund == "builder" and not anyItems(costs) and "builderNone" or refund
        for _, line in ipairs(Text.wrap(getText("IGUI_MBLD_Refund_" .. rk), dw, v.font)) do
            text(ops, line, 0, y, c.textMuted, v.font)
            y = y + lh
        end
    end
    -- 拆了不退的那幾件（Cost.of 的 fee：電器費、地磚的材質料；耗材次數，含天然地面的袋子），多格加總
    local kept, anyKept = {}, false
    for _, cc in ipairs(costs) do
        for ft, k in pairs(cc.fee or {}) do
            kept[ft] = (kept[ft] or 0) + k
            anyKept = true
        end
        for uk, k in pairs(cc.uses or {}) do
            kept[USE .. uk] = (kept[USE .. uk] or 0) + k
            anyKept = true
        end
    end
    if refund ~= "none" and anyKept then
        y = para(v, ops, getText("IGUI_MBLD_Refund_Kept", Messages.items(kept)), 0, y, dw, c.textMuted)
    end
    local parts = {}
    for perk, pts in pairs(Cost.xp(costs, pl)) do
        local s = string.format("%.1f", pts)
        if s:sub(-2) == ".0" then s = s:sub(1, -3) end
        parts[#parts + 1] = getText("IGUI_MBLD_XpItem", getText("IGUI_perks_" .. perk), s)
    end
    local xp = #parts > 0 and getText("IGUI_MBLD_Detail_Xp", table.concat(parts, getText("IGUI_MBLD_ListSep")))
        or getText("IGUI_MBLD_Detail_NoXp")
    for _, line in ipairs(Text.wrap(xp, dw, v.font)) do
        text(ops, line, 0, y, c.textMuted, v.font)
        y = y + lh
    end
    -- 來源寫完整的 tileset ID（搜尋要用）：放不下就換行、不截字（詳情可以捲動）。挖掘的三個項目借用原版圖名，
    -- 圖名與 tileset 對玩家沒有意義，這兩列都不寫
    if e.kind ~= "dig" then
        local src = getText("IGUI_MBLD_Detail_Source", W.sourceLabel(W.sourceOf(e.tileset)), e.tileset)
        for _, line in ipairs(Text.wrap(src, dw, v.font)) do
            text(ops, line, 0, y, c.textMuted, v.font)
            y = y + lh
        end
        -- 完整圖塊名（畫面上只看得到「blends street 01 #101」，玩家回報時給不出名稱；和 pzmap、TileZed 同寫法）
        for _, line in ipairs(Text.wrap(getText("IGUI_MBLD_Detail_Tile", e.name), dw, v.font)) do
            text(ops, line, 0, y, c.textMuted, v.font)
            y = y + lh
        end
    end
    return y
end

-- 窄版選取列：縮圖、名稱、「1×1 · 木板 2、釘子 4」（缺的整行用警告色＋警告圖示）
local function detailRow(v, ops, e, total, missing, tools)
    local c, fh = v.colors, v.fh
    local dw, dh = v.detail.width, v.detailBox.height
    local thumb = dh - 8
    local tex, base = texOf(v, e.name)
    if tex then
        add(ops, { t = "box", x = 0, y = 4, w = thumb, h = thumb, c = c.border })
        if base then
            add(ops, { t = "layer", base = base, tex = tex, x = 0, y = 4, w = thumb, h = thumb })
        else
            add(ops, { t = "tex", tex = tex, x = 0, y = 4, w = thumb, h = thumb })
        end
    end
    local x = thumb + GAP
    local Text = v.UI.Text
    local y = math.floor((dh - 2 * fh - 4) / 2)
    -- 只能砸、不退料或用斧頭砍的在名稱那行右邊標出來（窄版沒有完整詳情）
    local nameW = dw - x
    local refund = Cost.refund and Cost.refund(e.kind, e.spr)
    if (refund == "none" or refund == "chop") and e.name ~= Entry.DIG_FILL then
        local s = getText(e.kind == "dig" and "IGUI_MBLD_RefundShort_dig" or "IGUI_MBLD_RefundShort_" .. refund)
        local sw = getTextManager():MeasureStringX(v.font, s)
        if nameW - sw - GAP >= fh * 2 then
            add(ops, { t = "textR", s = s, x = dw, y = y, c = c.warning, f = v.font })
            nameW = nameW - sw - GAP
        else
            add(ops, { t = "icon", key = "warning", x = dw - 16, y = y + math.floor((fh - 16) / 2), size = 16, c = c.warning })
            nameW = nameW - 20
        end
    end
    text(ops, Text.fit(Names.of(e.name, e.kind), nameW, v.font), x, y, c.text, v.font)
    local fw, fd = footprint(e.spr, e.kind)
    local parts = {}
    for ft, need in pairs(total.items) do
        parts[#parts + 1] = getText("IGUI_MBLD_RowItem", getItemName(ft) or ft, tostring(need))
    end
    for key, need in pairs(total.uses or EMPTY) do
        parts[#parts + 1] = getText("IGUI_MBLD_UseCount", Messages.useName(key), tostring(need))
    end
    for _, t in ipairs(total.tools) do parts[#parts + 1] = toolName(t) end
    local short = missing ~= nil or tools ~= nil
    local sk, enough = skillInfo(e)
    if sk and not enough then
        parts[#parts + 1] = sk
        short = true
    end
    local line = getText("IGUI_MBLD_Size", tostring(fw), tostring(fd))
    if #parts > 0 then line = line .. getText("IGUI_MBLD_Sep") .. table.concat(parts, getText("IGUI_MBLD_ListSep")) end
    -- 裝了 Basement Building 時挖不了（Basement.pre 回 DIG_BD）：窄版沒有完整詳情，這一行換成那句；回填不受影響
    if e.kind == "dig" and e.name ~= Entry.DIG_FILL and B.Basement and B.Basement.bd() then
        line, short = getText("IGUI_MBLD_Refuse_DIG_BD"), true
    end
    if e.kind == "tree" and B.Materials.cheat(getSpecificPlayer(W.playerNum)) then
        line, short = getText("IGUI_MBLD_Refuse_TREE_CHEAT"), true
    end
    if B.Policy.locked(e, getSpecificPlayer(W.playerNum)) then line, short = getText("IGUI_MBLD_Why_ADMIN_ONLY"), true end
    if short then add(ops, { t = "icon", key = "warning", x = x, y = y + fh + 4 + math.floor((fh - 16) / 2), size = 16, c = c.warning }) end
    local tx = short and x + 20 or x
    text(ops, Text.fit(line, dw - tx, v.font), tx, y + fh + 4, short and c.warning or c.textMuted, v.font)
end

-- ===== 建造配方項目的詳情（Recipes.lua；設計稿）=====

-- 材料、工具與技能（Recipes.needs）和還缺不缺（Recipes.state，方格的缺料標示同一個判斷）。哪個 MOD 的配方讓原版的判斷
-- 丟錯：當不能蓋，只記一次 log（同 isShort）
local NO_NEEDS = { items = {}, tools = {}, skills = {}, learned = true } -- 丟錯不是沒學會
local function recipeNeeds(r)
    local ok, need = pcall(Recipes.needs, W.playerNum, r)
    if not ok then
        shortErr(r.id, need)
        need = NO_NEEDS
    end
    local okS, valid, can = pcall(Recipes.state, W.playerNum, r)
    if not okS then shortErr(r.id, valid) end
    return need, not (okS and valid and can)
end

-- 寬、中版（同 detailFull 的順序）：名稱、缺幾樣、沒學會／太暗、材料（有／要）、工具（用完還在）、技能，再來縮圖（原版的
-- 圖示＋佔地格線）與灰字（「建造配方 · 來源 · 原版分類」、照原版建造的說明、佔地與朝向數、耐久、容量）。缺的整列警告色，
-- 和原版建造視窗標紅的是同一份（Recipes.needs）。short 是方格 ⚠ 的同一個判斷（recipeNeeds）。回內容高
local function recipeFull(v, ops, r, need, short)
    local c, fh, s = v.colors, v.fh, v.s
    local dw = v.detail.width
    local Text, lh = v.UI.Text, fh + 4
    local y = 0
    local fhM = getTextManager():getFontHeight(UIFont.Medium)
    for _, line in ipairs(wrapMax(Text, r.name, dw, UIFont.Medium, 3)) do
        text(ops, line, 0, y, c.text, UIFont.Medium)
        y = y + fhM + 2
    end
    y = y + 2
    if short then
        local n, skill = 0, false
        for _, m in ipairs(need.items) do if not m.ok then n = n + 1 end end
        for _, t in ipairs(need.tools) do if not t.ok then n = n + 1 end end
        for _, k in ipairs(need.skills) do skill = skill or not k.ok end
        if n > 0 then
            y = para(v, ops, getText("IGUI_MBLD_Detail_Short", tostring(n)), 0, y, dw, c.warning, math.huge)
        elseif skill then
            y = para(v, ops, getText("IGUI_MBLD_Detail_ShortSkill"), 0, y, dw, c.warning, math.huge)
        end
    end
    if not need.learned then y = warnLines(v, ops, getText("IGUI_MBLD_Recipe_NotLearned"), y + 4, dw) end
    if need.dark then y = warnLines(v, ops, getText("IGUI_MBLD_Recipe_TooDark"), y + 4, dw) end
    y = y + 4
    text(ops, getText("IGUI_MBLD_Detail_Materials"), 0, y, c.textMuted, v.font)
    y = y + lh
    for _, m in ipairs(need.items) do
        y = matRow(v, ops, y, dw, m.tex, m.name, getText("IGUI_MBLD_HaveNeed", tostring(m.have), tostring(m.need)), not m.ok)
    end
    if #need.items == 0 then
        text(ops, getText("IGUI_MBLD_Detail_NoMaterials"), 0, y, c.text, v.font)
        y = y + lh
    end
    if #need.tools > 0 then
        y = y + 4
        text(ops, getText("IGUI_MBLD_Recipe_Tools"), 0, y, c.textMuted, v.font)
        y = y + lh
        for _, t in ipairs(need.tools) do
            y = matRow(v, ops, y, dw, t.tex, t.name, getText("IGUI_MBLD_HaveNeed", tostring(t.have), tostring(t.need)), not t.ok)
        end
    end
    for _, k in ipairs(need.skills) do
        y = y + 4
        if k.ok then
            y = para(v, ops, getText("IGUI_MBLD_Detail_Skill", k.name, tostring(k.level)), 0, y, dw, c.textMuted)
        else
            y = warnLines(v, ops, getText("IGUI_MBLD_Detail_SkillShort", k.name, tostring(k.level), tostring(k.have)), y, dw)
        end
    end
    y = y + 4
    local boxH = boxHeight(v, dw)
    add(ops, { t = "box", x = 0, y = y, w = dw, h = boxH, c = c.border or c.textFaint })
    local tex = texOf(v, r.id)
    if tex then add(ops, { t = "tex", tex = tex, x = 6, y = y + 6, w = dw - 12, h = boxH - 12 }) end
    local fw, fd, faces = Recipes.size(r)
    if r.info and fw * fd > 1 then -- 1×1 不畫佔地格線
        local cell = math.max(6, math.floor(10 * s))
        add(ops, { t = "grid", x = dw - 6 - fw * cell, y = y + boxH - 6 - fd * cell, cols = fw, rows = fd, cell = cell,
            c = c.textMuted })
    end
    y = y + boxH + GAP
    -- 來源、原版分類與「照原版建造」的說明：放不下就換行、不截字（詳情可以捲動）
    for _, s2 in ipairs({ getText("IGUI_MBLD_Recipe_Sub", W.sourceLabel(r.source), Recipes.categoryLabel(r.category)),
        getText("IGUI_MBLD_Recipe_Note") }) do
        for _, line in ipairs(Text.wrap(s2, dw, v.font)) do
            text(ops, line, 0, y, c.textMuted, v.font)
            y = y + lh
        end
    end
    if r.info then
        y = para(v, ops, getText("IGUI_MBLD_Detail_Size", tostring(fw), tostring(fd), tostring(faces)), 0, y, dw, c.textMuted)
        -- 配方的不可破壞設定來自作者，不是自由建造的防殭屍沙盒。
        local okH, hp, proof = pcall(Recipes.health, W.playerNum, r)
        if okH and proof then
            y = para(v, ops, getText("IGUI_MBLD_Detail_Unbreakable"), 0, y, dw, c.textMuted)
        elseif okH and hp then
            y = para(v, ops, getText("IGUI_MBLD_Detail_Health", tostring(math.floor(hp))), 0, y, dw, c.textMuted)
        end
        -- 容量照圖塊屬性、不套倍率（配方蓋的是原版物件，Place.fitContainers 不管）；成品不一定是這些圖時 Recipes.sprites 回 nil
        local okS, sprs = pcall(Recipes.sprites, r)
        local cap = okS and sprs and capacityText(sprs, true, getSpecificPlayer(W.playerNum))
        if cap then y = para(v, ops, cap, 0, y, dw, c.textMuted, math.huge) end
    end
    return y
end

-- 窄版選取列：縮圖、名稱、「配方 · 木板 4、釘子 4、鐵鎚」（還缺的整行用警告色＋警告圖示）
local function recipeRow(v, ops, r, need, short)
    local c, fh = v.colors, v.fh
    local dw, dh = v.detail.width, v.detailBox.height
    local thumb = dh - 8
    local tex = texOf(v, r.id)
    if tex then
        add(ops, { t = "box", x = 0, y = 4, w = thumb, h = thumb, c = c.border })
        add(ops, { t = "tex", tex = tex, x = 0, y = 4, w = thumb, h = thumb })
    end
    local x = thumb + GAP
    local Text = v.UI.Text
    local y = math.floor((dh - 2 * fh - 4) / 2)
    text(ops, Text.fit(r.name, dw - x, v.font), x, y, c.text, v.font)
    local parts = {}
    if not need.learned then parts[1] = getText("IGUI_MBLD_Recipe_NotLearned") end
    if need.dark then parts[#parts + 1] = getText("IGUI_MBLD_Recipe_TooDark") end
    for _, m in ipairs(need.items) do parts[#parts + 1] = getText("IGUI_MBLD_RowItem", m.name, tostring(m.need)) end
    for _, t in ipairs(need.tools) do parts[#parts + 1] = t.name end
    for _, k in ipairs(need.skills) do
        if not k.ok then parts[#parts + 1] = getText("IGUI_MBLD_Detail_SkillShort", k.name, tostring(k.level), tostring(k.have)) end
    end
    local line = getText("IGUI_MBLD_Recipe_Badge")
    if #parts > 0 then line = line .. getText("IGUI_MBLD_Sep") .. table.concat(parts, getText("IGUI_MBLD_ListSep")) end
    if short then add(ops, { t = "icon", key = "warning", x = x, y = y + fh + 4 + math.floor((fh - 16) / 2), size = 16, c = c.warning }) end
    local tx = short and x + 20 or x
    text(ops, Text.fit(line, dw - tx, v.font), tx, y + fh + 4, short and c.warning or c.textMuted, v.font)
end

-- 屋頂助手按不了的原因（RoofPanel.available 的第三個回傳）→ 句子
local ROOF_WHY = { NOFAMILY = "IGUI_MBLD_Roof_NoSet", DISABLED = "IGUI_MBLD_Roof_Err_DISABLED", OFF = "IGUI_MBLD_Roof_Err_OFF" }

-- 詳情底部的按鈕區（範圍 v.areaX／Y／W／H、v.quick 由 W.layout 記下；prepareDetail 換了 v.rowOver／rowSet／rowRoof 就重排）。
-- 用不到的鈕不排（介面改版 1212），寬、中版詳情拿回那幾列的高：「同格放置」「放到檯面上」只在種類能疊時排（伺服器關掉、
-- 「換成」中照排，停用帶 TipOff）；整套／找可用的框只在湊得到時排；屋頂片一律排屋頂助手（停用時提示寫原因），和整套同一格
local function placeButtons(v)
    local x, y, w, h, btnH = v.areaX, v.areaY, v.areaW, v.areaH, v.buildBtn.height
    local over, roof = v.rowOver == true, v.rowRoof == true
    local set = roof or v.rowSet == true
    local show, narrow = v.page ~= "filters", v.mode == "narrow"
    v.detailBox:setVisible(show)
    v.buildBtn:setVisible(show)
    v.favBtn:setVisible(show)
    v.readBtn:setVisible(narrow and not v.page)
    if not show then over, roof, set = false, false, false end
    v.overBtn:setVisible(over)
    v.onTopBtn:setVisible(over)
    v.roofBtn:setVisible(roof)
    v.setBtn:setVisible(set and not roof)
    v.qTileset:setVisible(v.quick)
    v.qSource:setVisible(v.quick)
    if not show then return end
    if not narrow or v.page == "detail" then
        local by = y + h - btnH
        -- 最愛按鈕至少放得下較長的標題（v.favW），建造按鈕拿剩下的，不小於自己的標題寬
        local bw = math.min(w - GAP - v.buildW, math.max(math.floor((w - GAP) / 2), v.favW))
        v.favBtn:setX(x)
        v.favBtn:setY(by)
        v.favBtn:setWidth(bw)
        v.buildBtn:setX(x + bw + GAP)
        v.buildBtn:setY(by)
        v.buildBtn:setWidth(w - bw - GAP)
        -- 「整套」（或屋頂助手）獨佔最愛／建造上面一列，「同格放置」「放到檯面上」並排在再上面一列；管理員快捷鈕再上面
        local top, half = by, math.floor((w - GAP) / 2)
        if set then
            top = top - btnH - GAP
            for _, b in ipairs({ v.setBtn, v.roofBtn }) do
                b:setX(x)
                b:setY(top)
                b:setWidth(w)
            end
        end
        if over then
            top = top - btnH - GAP
            local ow = half
            if v.overW + v.onTopW + GAP <= w then
                ow = v.overW + math.floor((w - GAP - v.overW - v.onTopW) / 2)
            elseif v.overW < half then
                ow = v.overW
            elseif v.onTopW < w - GAP - half then
                ow = w - GAP - v.onTopW
            end
            v.overBtn:setX(x)
            v.overBtn:setY(top)
            v.overBtn:setWidth(ow)
            v.onTopBtn:setX(x + ow + GAP)
            v.onTopBtn:setY(top)
            v.onTopBtn:setWidth(w - ow - GAP)
        end
        if v.quick then
            local qT, qS = v.qTileset, v.qSource
            local one = v.qTW <= half and v.qSW <= half
            top = top - (one and 1 or 2) * (btnH + GAP)
            qT:setX(x)
            qT:setY(top)
            qT:setWidth(one and half or w)
            qS:setX(one and (x + half + GAP) or x)
            qS:setY(one and top or (top + btnH + GAP))
            qS:setWidth(one and (w - half - GAP) or w)
        end
        v.detailBox:setHeight(math.max(btnH, top - GAP - y))
    else
        local by = y + math.floor((h - btnH) / 2)
        -- 最長語系也要留縮圖和兩行文字；放不下的標題由框架截字並顯示完整提示。
        local iconsW = ((set and 1 or 0) + (over and 2 or 0)) * (btnH + GAP)
        local limit = math.floor((w - iconsW - h - 3 * v.fh - 4 * GAP) / 3)
        local buildW, favW = math.min(v.buildW, limit), math.min(v.favW, limit)
        local bx = x + w - buildW
        v.buildBtn:setX(bx)
        v.buildBtn:setY(by)
        v.buildBtn:setWidth(buildW)
        local left = bx - GAP - favW
        v.favBtn:setX(left)
        v.favBtn:setY(by)
        v.favBtn:setWidth(favW)
        local readW = math.min(v.readW, limit)
        left = left - GAP - readW
        v.readBtn:setX(left)
        v.readBtn:setY(by)
        v.readBtn:setWidth(readW)
        -- 「整套」（或屋頂助手）在最愛左邊、「放到檯面上」「同格放置」再往左，都只有圖示（標題在 prepareDetail 清掉）
        local icons = { set and v.setBtn, set and v.roofBtn, over and v.onTopBtn, over and v.overBtn }
        for i = 1, 4 do
            local b = icons[i]
            if b then
                if b ~= v.roofBtn then left = left - GAP - btnH end
                b:setX(left)
                b:setY(by)
                b:setWidth(btnH)
            end
        end
        v.detailBox:setWidth(math.max(40, left - GAP - x))
    end
    v.detail:setWidth(v.detailBox:contentWidth())
end

local function prepareDetail(v)
    local ops = { n = 0 }
    local name = v.selName
    local r = name and Recipes.get(name)
    local e = not r and name and Entry.resolve(name) or nil
    local short
    if name ~= v.focusName then v.fullOn = false end -- 換一項時大圖回到空的（W.toggleFull）
    v.fullShown = false -- detailFull 找得到放了東西時的疊圖才設 true
    -- 「整套」：選著的是牆類而且湊得到兩項才能按，表的排法不同時寫「同一組」（W.setOf）；選著滑門、全高窗時是
    -- 「找可用的框」（W.framesOf）。窄版只有圖示，字在提示框。
    -- 換了項目、設定、目錄（catAt：整理狀態變了、進度重整）或看得到的配方（recipeSig）才重算：同一組那條要排整個
    -- tileset，這裡每秒跑
    local setKey = (e or r) and (name .. "|" .. tostring(v.digest) .. "|" .. tostring(v.catAt) .. "|" .. tostring(v.recipeSig))
        or nil
    if setKey ~= v.setKey then
        v.setKey, v.setInfo = setKey, setKey and (W.setOf(name) or W.framesOf(name)) or nil
        v.roofLate = true
    end
    -- 「屋頂助手」：選著屋頂就有這顆（晚綁定：沒載入就沒有），認得出整套才能按，認不出、圖被關掉時詳情寫原因（v.roofWhy）。
    -- 認整套要掃一整組圖，和整套一樣只在換項目、目錄或設定時算；貼圖遮罩還沒載好（RP.available 第二個回傳）時不記住、
    -- 也不寫原因（不是認不出），下一次重組詳情（選著東西時約每秒，SUMMARY_MS）再判。屋頂不是牆類、整套鈕一定按不了，
    -- 所以占它的位置（W.layout 排在同一處）。認得出時詳情畫示範房（detailFull），要先判；認得出時「屋頂助手」是主鈕（下面）
    local RP = B.RoofPanel
    local isRoof = e ~= nil and e.kind == "roof" and RP ~= nil and RP.available ~= nil
    if v.roofLate then
        local on, late, why = false, false, nil
        if isRoof then on, late, why = RP.available(name) end
        v.roofOn, v.roofLate = on == true, late == true
        v.roofWhy = why and ROOF_WHY[why] or nil
        v.roofSet = v.roofOn and B.Roof.family(name) or nil
        v.roofShapes = v.roofSet and B.Roof.shapes(v.roofSet) or nil
    end
    -- 詳情底部排哪幾顆（placeButtons）：變了才重排，焦點正在被藏起來的那顆上時換到別處
    local P = B.Place
    local kindOk = e ~= nil and P.OVERLAP[e.kind] == true
    local rowSet = v.setInfo ~= nil
    if kindOk ~= v.rowOver or rowSet ~= v.rowSet or isRoof ~= v.rowRoof then
        v.rowOver, v.rowSet, v.rowRoof = kindOk, rowSet, isRoof
        placeButtons(v)
        local F = v.UI.Focus
        if F and F.invalidate then F.invalidate(v.win) end
    end
    local h = v.detailBox.height -- 捲動容器照子元件下緣量捲動範圍
    local summary = v.mode == "narrow" and v.page ~= "detail"
    v.readBtn:setEnabled(name ~= nil)
    if r then
        local need
        need, short = recipeNeeds(r)
        if summary then
            recipeRow(v, ops, r, need, short)
        else
            h = math.max(h, recipeFull(v, ops, r, need, short))
        end
    elseif e then
        local total, costs, missing, tools = costInfo(v, e)
        local _, skillOk = skillInfo(e) -- 技能不夠也算「還缺」，和方格的缺料標示一樣（isShort）
        short = v.S ~= nil and (missing ~= nil or tools ~= nil or skillOk == false)
        if B.Policy.locked(e, getSpecificPlayer(W.playerNum)) then short = "admin" end
        if summary then
            detailRow(v, ops, e, total, missing, tools)
        else
            h = math.max(h, detailFull(v, ops, e, total, costs, missing, tools))
        end
    elseif name then
        -- 目錄裡有、現在解析不了：管理員剛關掉種類、來源或圖塊組，或規則改了（Entry.why 說是哪一個）
        -- 名稱（窄版一行）＋為什麼不能蓋，兩行；「建造」不能按的原因只寫在這裡，不能截掉
        local code, arg = Entry.why(name)
        local why = code and W.whyText(code, arg, name) or getText("IGUI_MBLD_Detail_Gone")
        local y = para(v, ops, Names.of(name), 0, 0, v.detail.width, v.colors.text, summary and 1 or 2)
        h = math.max(h, para(v, ops, why, 0, y, v.detail.width, v.colors.warning, math.huge)) -- 詳情會捲動，原因不截
    elseif v.mode ~= "narrow" then -- 沒選：四步上手清單（窄版的選取列空著就好）
        local dw, c = v.detail.width, v.colors
        text(ops, getText("IGUI_MBLD_Start_Title"), 0, 0, c.text, UIFont.Medium)
        local y = getTextManager():getFontHeight(UIFont.Medium) + GAP
        local ind = getTextManager():MeasureStringX(v.font, "4.") + 6
        for i = 1, 4 do
            text(ops, i .. ".", 0, y, c.textMuted, v.font)
            local key = "IGUI_MBLD_Start_" .. i .. (i == 3 and W.usingPad() and "_Pad" or "") -- 手把沒有點地與拖一排
            y = para(v, ops, getText(key), ind, y, dw - ind, c.text, math.huge) + 2
        end
        h = math.max(h, para(v, ops, getText("IGUI_MBLD_Detail_Pick"), 0, y + GAP, dw, c.textMuted, math.huge))
    end
    local fb = v.fullBtn
    if fb then
        fb:setActive(v.fullOn == true)
        if fb:getIsVisible() ~= v.fullShown then
            fb:setVisible(v.fullShown)
            local F = v.UI.Focus
            if F and F.invalidate then F.invalidate(v.win) end -- 焦點正在被藏起來的那顆上時換到別處
        end
    end
    v.detail:setHeight(h)
    -- 換了項目從頭看（拆除方式、材料在最前面）。選取有兩條路會變：方格點選（W.pump）與搜尋、篩選（applyItems
    -- 自己設 v.selName），都會走到這裡；每秒重組同一項時不動捲動位置
    if name ~= v.focusName then v.detailBox:setYScroll(0) end
    v.ops = ops
    v.focusName = name
    v.focusText = name and W.tipOf(v, name, short) or nil
    -- 窄版沒有詳情欄，停用的屋頂助手鈕手把又停不上去（Focus 跳過停用的）：原因接在格子的焦點說明後面
    if v.focusText and v.mode == "narrow" and isRoof and v.roofWhy then
        v.focusText = v.focusText .. getText("IGUI_MBLD_Sep") .. getText(v.roofWhy)
    end
    v.favBtn:setEnabled(name ~= nil)
    -- 沒給寬度建的框架按鈕 setTitle 時會照標題重算寬度（Controls.lua:260-269），排版給的寬度要設回去：
    -- 不然「移除最愛」撐寬後壓到「建造」（E2E ui-mp builder-uilang-1030en3）
    local fw = v.favBtn.width
    v.favBtn:setTitle(getText(name and Favorites.has(name) and "IGUI_MBLD_Fav_Remove" or "IGUI_MBLD_Fav_Add"))
    v.favBtn:setWidth(fw)
    v.buildBtn:setEnabled(e ~= nil or r ~= nil)
    local set = v.setInfo
    local key = set and set.button or "IGUI_MBLD_Set"
    v.setBtn:setTitle(summary and "" or getText(key))
    v.setBtn:setTooltip(getText(key .. "_Tip"))
    v.setBtn:setEnabled(set ~= nil)
    v.roofBtn:setTitle(summary and "" or getText("IGUI_MBLD_Entry_Roof"))
    v.roofBtn:setEnabled(v.roofOn == true)
    v.roofBtn:setTooltip(getText(v.roofWhy or "IGUI_MBLD_Entry_Roof_Tip")) -- 窄版沒有詳情欄，原因只看得到這裡
    -- 認得出整套的屋頂：「屋頂助手」是主鈕，「建造」退成一般鈕、標題寫明是逐片蓋（寬度照排版給的設回去，同最愛鈕）
    local roofMain = isRoof and v.roofOn == true
    v.roofBtn:setStyle(roofMain and "primary" or "normal")
    v.buildBtn:setStyle(roofMain and "normal" or "primary")
    local bw = v.buildBtn.width
    v.buildBtn:setTitle(getText(roofMain and "IGUI_MBLD_Build_Each" or "IGUI_MBLD_Build"))
    v.buildBtn:setWidth(bw)
    -- 「同格放置」與「放到檯面上」（W.toggleOverlap）：互斥；只在能疊的種類排（placeButtons），伺服器沒關掉（MaxPerSquare
    -- 大於 1）、不在「換成」條件下才能按（規劃中照樣可用）。窄版只有圖示
    local max = P.maxPerSquare()
    local can = kindOk and max > 1 and W.st.replace == nil
    v.overBtn:setTitle(summary and "" or v.overTitle)
    v.overBtn:setEnabled(can)
    v.overBtn:setActive(can and W.st.overlap == true)
    v.onTopBtn:setTitle(summary and "" or v.onTopTitle)
    v.onTopBtn:setEnabled(can)
    v.onTopBtn:setActive(can and W.st.overlap == 2)
    local offTip = max <= 1 and getText("IGUI_MBLD_Overlap_TipOff") or nil
    v.overOffTip = offTip
    local K = B.Keys
    v.overBtn:setTooltip(offTip or (K and K.tip and K.tip(getText("IGUI_MBLD_Overlap_Tip", tostring(max)), W.BIND_OVERLAP)
        or getText("IGUI_MBLD_Overlap_Tip", tostring(max))))
    v.onTopBtn:setTooltip(offTip or (K and K.tip and K.tip(getText("IGUI_MBLD_OnTop_Tip"), W.BIND_ONTOP)
        or getText("IGUI_MBLD_OnTop_Tip")))
    -- 管理員快捷鈕（W.layout 只在管理員的寬、中版排出來）：停用這一項的圖塊組；來源是 MOD 才能整個停用
    -- （DisabledSources 只收 MOD ID，原版的圖改用圖塊組或種類關）。挖地下室只照種類開關（Entry.resolve）：兩顆都不能按，
    -- 提示寫去哪裡關
    local dig = e ~= nil and e.kind == "dig"
    local src = e and W.sourceOf(e.tileset)
    local modSrc = not dig and src ~= nil and src ~= "vanilla" and src ~= "?"
    local digTip = dig and getText("IGUI_MBLD_Admin_DigKind") or nil
    v.qTileset:setEnabled(e ~= nil and not dig)
    v.qTileset:setTooltip(digTip)
    v.qSource:setEnabled(modSrc)
    v.qSource:setTooltip(digTip or src == "vanilla" and getText("IGUI_MBLD_Admin_VanillaSource") or nil)
end
W.prepareDetail = prepareDetail -- 離線測試用（同 W.runSubs）

-- 兩個窄版子頁共用原窗。不要重設清單、選取或搜尋；離開時焦點回到原控制項。
local function showPage(v, page)
    local prev, F = v.page, v.UI.Focus
    -- 滑鼠點進來不亮鍵盤焦點框，否則來源的焦點說明會蓋住下面幾個篩選。
    local ring = F and F.isKeyboardFocused and F.isKeyboardFocused(F.focused())
    v.UI.Dropdown.close(v.win)
    v.page = page
    W.layout()
    if prev == "detail" or page == "detail" then
        v.detailBox:setYScroll(0)
        v.detailDirty = false
        prepareDetail(v)
    end
    if F and F.focusControl then
        local target = page == "detail" and v.detailBox or page == "filters" and v.source
            or prev == "filters" and v.filtersBtn or v.grid
        if not F.focusControl(target, ring) and page == "detail" then F.focusControl(v.fullBtn, ring) end
    end
end

-- 手把右搖桿捲詳情（使用者 2026-10-30 選）。框架只在焦點落在捲動容器裡或捲動目標上時捲（Focus.lua:1310-1323,1372），
-- 焦點在方格時不捲，這裡補上；焦點在詳情或左邊分類（navBox 裡的 NavList）時交給框架，不重複捲。門檻、速度同框架
-- （同原版 ISPanelJoypad:doRightJoystickScrolling）
local function padScroll(v)
    local F = v.UI.Focus
    if not (F and F.holdsJoypad and F.focused and getJoypadAimingAxisY and F.holdsJoypad(v.win)) then return end
    local c = F.focused()
    if c == v.detailBox or c == v.nav or (c and c.parent == v.detail) then return end -- 詳情裡的屋頂形狀鈕也交給框架
    local data = getJoypadData(W.playerNum)
    local axis = data and getJoypadAimingAxisY(data.id) or 0
    if axis <= 0.75 and axis >= -0.75 then return end
    local box = v.detailBox
    local room = math.max(0, (box:getScrollHeight() or 0) - box.height)
    if room <= 0 then return end
    local ms = UIManager and UIManager.getMillisSinceLastRender and UIManager.getMillisSinceLastRender() or 33.3
    local step = 20 * ms / 33.3
    local y = (box:getYScroll() or 0) - (axis > 0 and step or -step)
    box:setYScroll(math.max(-room, math.min(0, y)))
end

-- 管理員改了沙盒（種類、來源、圖塊組、成本倍率；改了 SandboxVars 會整包轉送，GameClient.java:2547-2554）：重排頁籤、
-- 來源、分類與清單。回填列不列（W.digShown：WhoCanFill、這位玩家的權限、有沒有地下室）不在規則摘要裡，另外比，變了只重排
-- 頁籤與清單。開窗時比對一次（W.open），開著時每秒比對（W.pump）
function W.syncSettings(v)
    local dg = Entry.digest()
    local fill = W.digShown(Entry.DIG_FILL) == true
    if v.digest == dg and v.fillShown == fill then return end
    if v.digest and v.digest ~= dg then
        -- 成本倍率可能變了：缺料標示全部重算（材料摘要沒變也要，Materials.same 管不到成本）
        -- 材料分類照成本怎麼收（照配方收、硬核耗材），一起清
        v.S, v.dim, v.dimN, v.sumAt, v.mat = nil, {}, 0, 0, {}
        v.needs, v.needOf, v.enough, v.enoughS = nil, nil, nil, nil -- 需求記錄（isShort）：成本、技能門檻、分級都可能變
        v.rot, v.rotN = {}, 0 -- 關掉的種類或來源變了：另一面可能不能蓋了
        W.restartReplace(v) -- 成本倍率、關掉的種類或來源變了：同材料的款式重算
    end
    if v.digest then
        W.refreshTabs(v)
        W.refreshCatalog(v)
        v.detailDirty = true
    end
    v.digest, v.fillShown = dg, fill
    v.wellFinite = Entry.settings().FiniteWellWater == true -- 方格的「有限水」標記（W.drawTile；在規則摘要裡，改了才走到這）
end

-- ===== 每幀：狀態列面板的 prerender（排在方格前面）=====

-- 屋頂頁籤的說明列（issue #14）：原版屋頂被別的 MOD 拿掉屋頂屬性時才排。換頁籤的路徑很多（點頁籤、跳轉、換成、
-- 種類被關），由 W.pump 每幀比對、變了才重排
local function roofNoteWanted()
    local R = B.Roof
    return W.st.tab == "roof" and R ~= nil and R.vanillaStripped ~= nil and R.vanillaStripped() == true
end

-- 最愛分類的詢問列：42.23 以前的最愛少了幾個（Favorites.lost），0＝不排。同上，由 W.pump 比對
local function oldFavWanted()
    return W.st.cat == "fav" and Favorites.lost or 0
end

local function saveModOptions()
    if PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.save then
        pcall(PZAPI.ModOptions.save, PZAPI.ModOptions)
    end
end

function W.pump(panel)
    local v = W.v
    if not v then return end
    if v.opacityDirty and not (v.opacitySlider and v.opacitySlider._slider and v.opacitySlider._slider._drag) then
        v.opacityDirty = nil
        saveModOptions()
    end
    if roofNoteWanted() ~= (v.roofNoteOn == true) or oldFavWanted() ~= v.oldFavN then W.layout() end
    local now = getTimestampMs()
    if v.typedAt and now - v.typedAt >= W.DEBOUNCE_MS then
        v.typedAt = nil
        W.refilter(false)
    end
    if now - (v.syncAt or 0) >= SUMMARY_MS then
        v.syncAt = now
        W.syncSettings(v)
        W.syncEntry(v)
    end
    local C = B.Catalog
    local cs = C and C.state or "ready"
    if cs ~= v.catState then
        v.catState, v.catAt = cs, now
        W.restartReplace(v) -- 整理完（或重整）才算得出全部同材料的款式
        W.refreshCatalog(v)
    elseif cs == "running" then
        local i, n = C.progress()
        local pct = (i and n and n > 0) and math.floor(i * 100 / n) or 0
        if pct ~= v.catPct then
            v.catPct = pct
            W.setStatus(v)
        end
        if now - v.catAt >= CATALOG_MS then
            v.catAt = now
            W.refreshCatalog(v)
        end
    end
    local grid = v.grid
    local idx = grid:getSelectedIndex()
    local name = idx and grid:getItems()[idx] or nil
    if name ~= v.selName then
        v.selName = name
        v.detailDirty = true
    end
    -- 材料摘要每秒重算一次（地上 3×3 的材料也算）。不靠 OnContainerUpdate：伺服器扣料、發料時客戶端不一定觸發
    -- （E2E ui-mp 1027f：蓋完以後詳情與方格還照扣料前顯示）。
    local p = getSpecificPlayer(W.playerNum)
    if p and now - v.sumAt >= SUMMARY_MS then
        local M = B.Materials
        local S = M and M.summary and M.summary(p) or nil
        v.sumAt = now
        v.detailDirty = v.detailDirty or v.selName ~= nil -- 經驗照技能等級打折，等級變了材料不一定變
        -- 建造配方：原版的容器（背包、旁邊的容器與地上）裡的東西變了，配方的缺料標示也要重算；看得到的配方（學會新的、
        -- 升級換階的牆與地板）變了就重排分類與清單（Recipes.refresh）
        local okR, moved, sig, gen = pcall(Recipes.refresh, W.playerNum)
        if not okR then shortErr("recipes", moved) end
        -- 照圖蓋也呼叫 Recipes.refresh：「有變」被它先拿走時，照變過幾次認
        if okR then
            moved = moved or (v.recipeGen ~= nil and gen ~= v.recipeGen)
            v.recipeGen = gen
        end
        -- 大多時候沒變：沒變就留著舊的缺料標示，不清掉（清掉後要好幾幀才補回，格子會閃）
        if not (S and M.same(v.S, S)) or (okR and moved) then
            v.S = S
            v.dim, v.dimN = {}, 0
            v.detailDirty = true
            if W.st.only then
                if v.aff then v.affStale = true else W.refilter(true) end
            end
        end
        if okR and sig ~= v.recipeSig then W.refreshCatalog(v) end
    end
    if v.page == "detail" and not v.selName then showPage(v, nil) end
    if v.healthRevision ~= Recipes.healthRevision then
        v.healthRevision = Recipes.healthRevision
        if v.selName and Recipes.byId[v.selName] then v.detailDirty = true end
    end
    if v.detailDirty and v.page ~= "filters" then
        v.detailDirty = false
        prepareDetail(v)
    end
    v.pad = W.usingPad()
    if v.pad then padScroll(v) end
    v.padPicked = v.pad and W.st.picked or nil
    if not v.page then prepareVisible(v) end
    if v.aff then runAffordable(v) end
    if v.rep then runReplace(v) end
    -- 換了展開的種類（W.setCat）：這一幀才重排左欄；子種類分批算
    if v.catsDirty then
        v.catsDirty = false
        W.refreshCats(v)
    end
    if v.subJob then runSubs(v) end
end

function W.drawStatus(panel)
    local v = W.v
    if not (v and v.statusText) then return end
    local c = v.colors.textMuted
    panel:drawText(v.statusText, 0, 2, c.r, c.g, c.b, c.a or 1, v.font)
    if v.statusWOf ~= v.statusText then
        v.statusWOf, v.statusW = v.statusText, getTextManager():MeasureStringX(v.font, v.statusText)
    end
    local avail = panel.width
    if v.pad and v.page ~= "filters" then
        local hint, hw = v.padHint, v.padHintW
        if v.page == "detail" then hint, hw = v.padRead, v.padReadW
        elseif v.UI.Focus.focused() == v.readBtn then hint, hw = v.padDetail, v.padDetailW end
        if v.statusW + GAP + hw <= avail then
            panel:drawTextRight(hint, avail, 2, c.r, c.g, c.b, c.a or 1, v.font)
            avail = avail - hw - GAP
        end
    end
    if not v.statusLegend or v.page then return end
    local x = v.statusW + 2 * GAP
    if x + 2 * (16 + 4) + v.legWarnW + 2 * GAP + v.legLockW > avail then return end
    local wc, iy = v.colors.warning, math.max(0, math.floor((v.fh - 16) / 2) + 2)
    v.UI.Icons.draw(panel, "warning", x, iy, 16, wc, 1)
    panel:drawText(v.legWarn, x + 20, 2, c.r, c.g, c.b, c.a or 1, v.font)
    x = x + 20 + v.legWarnW + 2 * GAP
    v.UI.Icons.draw(panel, "lock", x, iy, 16, wc, 1)
    panel:drawText(v.legLock, x + 20, 2, c.r, c.g, c.b, c.a or 1, v.font)
end

local function drawLines(panel, v, lines, c)
    for i = 1, #lines do
        panel:drawText(lines[i], 0, (i - 1) * (v.fh + 2), c.r, c.g, c.b, c.a or 1, v.font)
    end
end

function W.drawRoofNote(panel)
    local v = W.v
    if v and v.roofNoteLines then drawLines(panel, v, v.roofNoteLines, v.colors.warning) end
end

function W.drawOldFav(panel)
    local v = W.v
    if v and v.oldFavLines then drawLines(panel, v, v.oldFavLines, v.colors.text) end
end

function W.drawDetail(panel)
    local v = W.v
    if not v then return end
    local ops, h = v.ops, panel.height
    for i = 1, ops.n do
        local o = ops[i]
        if o.y < h then
            local t, c = o.t, o.c
            if t == "text" then
                panel:drawText(o.s, o.x, o.y, c.r, c.g, c.b, c.a or 1, o.f)
            elseif t == "textR" then
                panel:drawTextRight(o.s, o.x, o.y, c.r, c.g, c.b, c.a or 1, o.f)
            elseif t == "tex" then
                panel:drawTextureScaledAspect(o.tex, o.x, o.y, o.w, o.h, 1, 1, 1, 1)
            elseif t == "layer" then
                W.drawLayered(panel, o.base, o.tex, o.x, o.y, o.w, o.h, 1)
            elseif t == "full" then
                W.drawFull(panel, o.base, o.over, o.x, o.y, o.w, o.h)
            elseif t == "iso" then -- 示範房（RoofPanel.sample：已照遠到近排好、原尺寸像素），縮放 o.s 倍
                local d, sc = o.demo, o.s
                for k = 1, #d do
                    local it = d[k]
                    panel:drawTextureScaled(it.tex, o.x + it.x * sc, o.y + it.y * sc, it.w * sc, it.h * sc, 1, 1, 1, 1)
                end
            elseif t == "icon" then
                v.UI.Icons.draw(panel, o.key, o.x, o.y, o.size, c, 1)
            elseif t == "box" then
                panel:drawRect(o.x, o.y, o.w, o.h, 1, c.r, c.g, c.b)
            elseif t == "grid" then -- mask：只畫這些格（列 × cols ＋ 欄），沒有就整個長方形
                for r = 0, o.rows - 1 do
                    for k = 0, o.cols - 1 do
                        if not o.mask or o.mask[r * o.cols + k] then
                            panel:drawRectBorder(o.x + k * o.cell, o.y + r * o.cell, o.cell + 1, o.cell + 1, c.a or 1, c.r, c.g, c.b)
                        end
                    end
                end
            end
        end
    end
end

-- 方格一格（框架 pcall 每個可見格每幀呼叫；Widgets/TileGrid.lua:184-228）：只讀 prepareVisible 備好的東西
function W.drawTile(v, el, name, x, y, w, h, state)
    local c = v.colors
    local d = v.dim[name]
    local dim = d == true or d == "admin" or d == "off"
    local base = v.texBase[name]
    local tex = v.tex[name]
    -- 缺料的格子照樣能選、能按建造，不是停用：縮圖只淡一點、名稱用次要字色（原本 0.45 與
    -- textDisabled 量到 1.83:1、3.45:1）。缺料靠右上的警告圖示標（設計稿）
    local a = dim and 0.8 or 1
    local bg = c.border
    el:drawRect(x + 4, y + 4, w - 8, v.iconH, 1, bg.r, bg.g, bg.b)
    if base and tex then
        W.drawLayered(el, base, tex, x + 4, y + 4, w - 8, v.iconH, a)
    elseif tex then
        el:drawTextureScaledAspect(tex, x + 4, y + 4, w - 8, v.iconH, a, 1, 1, 1)
    end
    -- 建造配方項目：縮圖左下角標「配方」（accent 底；左上留給手把的已選取勾、右上是缺料）。有限水開著時水井、水泵同一處
    -- 標「有限水」（使用者 2026-12-22；配方項目沒有水井）
    local badge, bw
    if Recipes.byId[name] then
        badge, bw = v.badge, v.badgeW
    elseif v.wellFinite and B.Rules.wellFinite(name) then
        badge, bw = v.wellBadge, v.wellBadgeW
    end
    if badge and bw > w - 6 then
        -- 窄卡片（欄數多、字寬的語言）截字：TileGrid 逐格畫，畫出卡片外會壓到隔壁格。全文在詳細資料
        local fit = v.badgeFit[badge]
        if not (fit and fit.w == w) then
            local text = v.UI.Text.fit(badge, w - 12, v.font)
            fit = { w = w, text = text, bw = getTextManager():MeasureStringX(v.font, text) + 6 }
            v.badgeFit[badge] = fit
        end
        badge, bw = fit.text, fit.bw
    end
    if badge and badge ~= "" then -- 連「...」都放不下時 Text.fit 回空字串：不畫空色塊
        local ac, on = c.accent, c.onAccent or c.text
        local by = y + 4 + v.iconH - v.fh
        el:drawRect(x + 3, by, bw, v.fh, 0.9, ac.r, ac.g, ac.b)
        el:drawText(badge, x + 6, by, on.r, on.g, on.b, 1, v.font)
    end
    -- 放置時能旋轉的：左上角標旋轉圖示（右上是缺料、左下是配方；手把已選取的勾也在左上，那時不畫）
    if v.rot[name] and name ~= v.padPicked then v.UI.Icons.draw(el, "reload", x + 3, y + 3, 14, c.textMuted, 1) end
    local lines = v.text[name]
    if lines then
        local col = dim and c.textMuted or c.text
        local cx, ty = x + math.floor(w / 2), y + v.iconH + 6
        for i = 1, #lines do
            el:drawTextCentre(lines[i], cx, ty, col.r, col.g, col.b, col.a or 1, v.font)
            ty = ty + v.fh + 2
        end
    end
    if dim then
        -- 只給管理員、單張關掉的畫鎖頭（不是缺料，備料也蓋不了）；缺料畫警告
        local wc, icon = c.warning, d == true and "warning" or "lock"
        local dark = c.surface
        el:drawRect(x + w - 20, y + 2, 18, 18, 1, dark.r, dark.g, dark.b)
        if not v.UI.Icons.draw(el, icon, x + w - 18, y + 2, 16, wc, 1) then
            el:drawText("!", x + w - 10, y + 2, wc.r, wc.g, wc.b, 1, v.font)
        end
    end
    if name == v.padPicked then
        -- 手把：已選取（再按一次 A 就建造）畫 accent 雙框＋左上的勾，和焦點框分開（設計稿）。
        -- 不用 warning：這個視窗的 warning 是缺料
        local ac = c.accent
        el:drawRectBorder(x, y, w, h, 1, ac.r, ac.g, ac.b)
        el:drawRectBorder(x + 1, y + 1, w - 2, h - 2, 1, ac.r, ac.g, ac.b)
        v.UI.Icons.draw(el, "check", x + 3, y + 3, 16, ac, 1)
    end
end

-- 方格自己的繪製後面畫空狀態（畫在父視窗會被清單的 stencil 吃掉；pitfalls.md:314-318）
function W.gridRender(grid)
    local v = grid.target
    v.UI.TileGrid.render(grid)
    local lines = v.emptyTitle
    if not lines then return end
    local c = v.colors
    local cx, y = math.floor(grid.width / 2), v.emptyY
    for i = 1, #lines do
        grid:drawTextCentre(lines[i], cx, y, c.text.r, c.text.g, c.text.b, 1, v.font)
        y = y + v.fh + 2
    end
    lines = v.emptyHint
    if lines then
        local m = c.textMuted
        for i = 1, #lines do
            grid:drawTextCentre(lines[i], cx, y, m.r, m.g, m.b, 1, v.font)
            y = y + v.fh + 2
        end
    end
end

function W.focusLabel(v, name)
    if name ~= nil and name == v.focusName then return v.focusText end
    return nil
end

-- 滑鼠停在格子上的提示：「名稱 · 材料夠不夠 · 雙擊直接建造」（手把、鍵盤的焦點說明另外是 W.focusLabel）
function W.tileTip(v, name)
    if not name then return nil end
    local Sep = getText("IGUI_MBLD_Sep")
    local turn = v.rot[name] and W.turnHint()
    return W.tipOf(v, name) .. (turn and (Sep .. turn) or "") .. Sep .. getText("IGUI_MBLD_Tip_DoubleClick")
end

-- ===== 動作 =====

-- 管理員關掉的種類（沙盒 Kind*）：頁籤裡的種類全關就停用那個頁籤（框架 Tabs:setItemEnabled，rev 12），選著的回「全部」。
-- 框架有逐項提示（rev 28，CAPABILITIES.tabsItemTooltip）時，停用的頁籤滑鼠停上去說為什麼，重新啟用就清掉
function W.refreshTabs(v)
    local s = Entry.settings()
    local tip = v.UI.CAPABILITIES.tabsItemTooltip == true and getText("IGUI_MBLD_TabOff_Tip") or nil
    local opts = { { id = "all", label = getText("IGUI_MBLD_Tab_all") } }
    for i = 2, #W.TABS do
        local id, on = W.TABS[i], false
        for _, k in ipairs(W.TAB_KINDS[id]) do
            if kindShown(k, s) then
                on = true
                break
            end
        end
        v.tabs:setItemEnabled(id, on)
        if on then opts[#opts + 1] = { id = id, label = getText("IGUI_MBLD_Tab_" .. id) } end
        if tip then v.tabs:setItemTooltip(id, not on and tip or nil) end
        if not on and W.st.tab == id then
            W.st.tab = "all"
            v.tabs:setSelected("all", true)
        end
    end
    if v.tabMenu then
        v.tabMenu:setOptions(opts)
        v.tabMenu:setSelected(W.st.tab, true)
    end
end

-- 換成條件重算（開啟、目錄狀態變了、沙盒改了）：還在整理就先等，W.pump 在整理完時再叫一次
function W.restartReplace(v)
    local rp = W.st.replace
    v.rep = nil
    if not rp then return end
    rp.match, rp.count = nil, nil
    if (B.Catalog and B.Catalog.state or "ready") == "ready" then W.startReplace(v, rp) end
    W.setStatus(v)
end

-- 右鍵「換成...」（Menu.lua）：開視窗、清搜尋，頁籤切到那件的種類所在的頁籤，分類與來源回「全部」（同材料的款式
-- 不限來源），清單只列換得掉那件的同材料款式；搜尋列上方出現可關掉的條件鈕（W.clearReplace）。選一項按「建造」照常開
-- 游標，朝向先轉到換得掉的那一面（W.build）。name＝那件現在的 sprite 名稱
function W.openReplace(playerNum, name)
    local spr = Entry.sprite(name)
    local kind = spr and B.Rules.classify(spr)
    if not kind or not W.open(playerNum) then return false end
    local v, st = W.v, W.st
    st.replace = { name = name, spr = spr, kind = kind, label = Names.of(name, kind) }
    st.jumpPrev = nil -- 頁籤、分類、來源照「換成」定，清搜尋後不回搜完整圖塊名之前的（syncJump）
    if st.set then -- 一次只開一個條件
        st.set = nil
        v.text, v.textN = {}, 0
    end
    v.search:setText("") -- 靜默，不觸發 onChange
    st.query, v.typedAt = "", nil
    -- 跨頁籤的同組（牆、柵欄在「牆」頁、門框窗框在「門窗」頁，Dismantle.GROUP）停在「全部」，不然窗框被頁籤濾掉
    local tab = "all"
    if not B.Dismantle.GROUP[kind] then
        for i = 2, #W.TABS do
            for _, k in ipairs(W.TAB_KINDS[W.TABS[i]]) do
                if k == kind and #tabKinds(W.TABS[i]) > 0 then tab = W.TABS[i] end
            end
        end
    end
    st.tab, st.cat, st.source = tab, "all", "all"
    v.tabs:setSelected(tab, true)
    v.source:setSelected("all", true)
    v.UI.Dropdown.close(v.win)
    W.refreshCats(v)
    W.restartReplace(v)
    W.layout()
    W.refilter(false)
    return true
end

-- 條件鈕的 ✕：回到一般目錄（頁籤、分類、來源照現在的）
function W.clearReplace()
    local v = W.v
    W.st.replace = nil
    if not v then return end
    v.rep = nil
    W.layout()
    W.refilter(false)
end

-- ===== 整套（設計稿，使用者 2026-11-01 選 filter）=====

-- 整套與「同一組」列的種類：牆頁籤的牆類＋門窗頁籤的框。其他種類不能按「整套」
local SET_KINDS = { "wall", "post", "windowFrame", "doorFrame", "fence", "wallOverlay" }
local IS_SET_KIND = {}
for _, k in ipairs(SET_KINDS) do IS_SET_KIND[k] = true end

-- 在目錄裡（Index 那一桶有它）、沒被管理員關掉：回它的種類（Sets.of 對位置）
local function listedKind(name)
    local e = Entry.resolve(name)
    local arr = e and not W.blocked(e.tileset, e.kind) and Index.bucket and Index.bucket[e.kind] and Index.bucket[e.kind][e.tileset]
    for i = 1, arr and arr.n or 0 do
        if arr[i] == name then return e.kind end
    end
    return nil
end

-- 同一個 tileset、牆類的配方項目（這位玩家看得到的，照顯示名）：設計稿「整套照主圖的圖塊組，列同一組的配方和
-- 圖塊」，接在圖塊後面（同 listFor）
local function setRecipes(tileset)
    local out = { n = 0 }
    local list = Recipes.shown(W.playerNum).list
    for i = 1, list.n do
        local r = list[i]
        if r.tileset == tileset and IS_SET_KIND[r.kind] then
            out.n = out.n + 1
            out[out.n] = r.id
        end
    end
    return out
end

-- 選著的這一項的整套：{ name, list = { n, 名稱… }, at（名稱 → 套裡的位置；同一組沒有）, button（按鈕的翻譯鍵）,
-- chip（條件鈕標題） }；不是牆類、或湊不到兩項回 nil。表的排法不是原版牆的（Sets.of 回 nil）時改列同一個 tileset 的
-- 牆類，照編號排，按鈕寫「同一組」。配方項目照主圖的 tileset 接在後面；選著的是配方時一律「同一組」
function W.setOf(name)
    local r = Recipes.get(name)
    local e = not r and Entry.resolve(name) or nil
    local kind, ts
    if r then kind, ts = r.kind, r.tileset elseif e then kind, ts = e.kind, e.tileset end
    if not (ts and IS_SET_KIND[kind]) then return nil end
    local recipes, list = setRecipes(ts), { n = 0 }
    if e then
        local tiles, at = Sets.of(name, listedKind)
        if tiles then
            append(list, tiles)
            append(list, recipes)
            local _, base = Sets.locate(name)
            return { name = name, list = list, at = at, button = "IGUI_MBLD_Set", chip = getText("IGUI_MBLD_Set_Chip",
                Names.tileset(ts) .. getText("IGUI_MBLD_Sep") .. getText("IGUI_MBLD_Name_Num", tostring(base))) }
        end
    end
    local rows, s = {}, Entry.settings()
    for _, k in ipairs(SET_KINDS) do
        local arr = not W.blocked(ts, k) and Entry.kindOn(k, s) and Index.bucket and Index.bucket[k] and Index.bucket[k][ts]
        for i = 1, arr and arr.n or 0 do rows[#rows + 1] = { key = tonumber(arr[i]:match("_(%d+)$")), name = arr[i] } end
    end
    sortByKey(rows)
    for _, x in ipairs(rows) do
        list.n = list.n + 1
        list[list.n] = x.name
    end
    append(list, recipes)
    if list.n < 2 then return nil end
    return { name = name, list = list, button = "IGUI_MBLD_SetTileset",
        chip = getText("IGUI_MBLD_SetTileset_Chip", Names.tileset(ts)) }
end

-- ===== 找可用的框（使用者 2026-11-23 選；Workshop fairytale：橫條在牆面疊圖裡難找）=====

-- 滑門、沒有窗框牆可配的全高窗另外認的框（Place.check 的 tallFrame）在目錄裡照形狀分好：{ [WindowShape] = { n, 名稱… } }。
-- 只掃牆面疊圖與門框兩個種類（放下去是獨立物件、不是窗），每張查一次屬性（Rules.frameOf）；記在 v.frames，目錄、沙盒
-- 變了（W.refreshCatalog）才重掃。兩個朝向都列：門窗按旋轉鍵換邊。清單是放置端接受的一部分：滑門也放得進一般門框、
-- 全高窗也放得進形狀不合的窗框牆（會露牆），那兩種各有自己的分類，不列
-- shortcut: 兩桶一次掃完（原版約 1,300 張），圖塊包讓這兩個種類上萬張時改成像子種類那樣在 W.pump 分批
local FRAME_KINDS = { "wallOverlay", "doorFrame" }
local function frameIndex()
    local v = W.v
    if v and v.frames then return v.frames end
    local idx, s, frameOf = {}, Entry.settings(), B.Rules.frameOf
    local bucket, kindSets = Index.bucket or EMPTY, Index.kindSets or EMPTY
    for _, k in ipairs(FRAME_KINDS) do
        local sets, byTs = kindSets[k], bucket[k]
        for j = 1, sets and byTs and Entry.kindOn(k, s) and sets.n or 0 do
            local ts = sets[j]
            local arr = not W.blocked(ts, k) and byTs[ts]
            for i = 1, arr and arr.n or 0 do
                local spr = Entry.sprite(arr[i])
                local shape = spr and frameOf(spr:getProperties())
                if shape then
                    local list = idx[shape]
                    if not list then
                        list = { n = 0 }
                        idx[shape] = list
                    end
                    list.n = list.n + 1
                    list[list.n] = arr[i]
                end
            end
        end
    end
    if v then v.frames = idx end
    return idx
end

-- 選著的這一項的「可用的框」，形狀同 W.setOf 回的（沒有 at：格子照一般短名；list 是 v.frames 裡共用的表，不能改）。
-- reselect：條件鈕 ✕ 回去時選回這一項（下一步就是裝它）。不是滑門或全高窗（條件同詳情那兩句）、目錄裡沒有
-- 同形狀的框回 nil（配方項目解析不到圖，一樣是 nil）。不併進 W.setOf：快選列第二排也用它（Hotbar.lua），
-- 放滑門時不該列出兩百多張橫條
function W.framesOf(name)
    local e = Entry.resolve(name)
    if not e then return nil end
    local R, p, shape = B.Rules, e.spr:getProperties(), nil
    if e.kind == "window" and not R.framedWindow(e.spr) then
        shape = p:get("WindowShape")
        if not R.TALL_WINDOW[shape or ""] then shape = nil end
    elseif e.kind == "door" and R.slidingDoor(p) and not R.grouped(p) then
        shape = R.SLIDING_FRAME
    end
    local list = shape and frameIndex()[shape]
    if not list then return nil end
    return { name = name, list = list, reselect = true, button = "IGUI_MBLD_Frames",
        chip = getText("IGUI_MBLD_Frames_Chip", Names.of(name, e.kind)) }
end

-- 「整套」：清單換成選著那一項的那一套（prepareDetail 算好的 v.setInfo；滑門、全高窗時是「找可用的框」那份清單）；
-- 頁籤、分類、來源回「全部」、清搜尋（同 openReplace），按條件鈕的 ✕ 回到開之前的（W.clearSet）。換頁籤、分類、
-- 來源或搜尋就離開整套、不回去（leaveSet）。一次只開一個條件：換成條件關掉
function W.openSet()
    local v, st = W.v, W.st
    local set = v and v.setInfo
    if not set then return end
    v.page = nil
    set.prev = st.set and st.set.prev or { tab = st.tab, cat = st.cat, source = st.source, query = st.query }
    st.set, st.replace, v.rep = set, nil, nil
    st.tab, st.cat, st.source, st.query, v.typedAt = "all", "all", "all", "", nil
    v.search:setText("") -- 靜默，不觸發 onChange
    v.tabs:setSelected("all", true)
    v.source:setSelected("all", true)
    v.UI.Dropdown.close(v.win)
    v.text, v.textN = {}, 0 -- 格子改寫套裡的位置
    W.refreshCats(v)
    W.layout()
    W.refilter(false)
end

-- 條件鈕的 ✕（整套）：回到開整套之前的頁籤、來源、分類與搜尋字（那個頁籤的種類全被關掉了回「全部」，refreshTabs；
-- 那個分類這個來源沒有了也回「全部」，refreshCats）。找可用的框（set.reselect）另外選回那扇門或窗（applyItems）
function W.clearSet()
    local v, st = W.v, W.st
    local cur = st.set
    local prev = cur and cur.prev
    st.set = nil
    if not v then return end
    v.text, v.textN = {}, 0
    if prev then
        if cur.reselect then v.reselect = cur.name end
        st.tab, st.source, st.cat, st.query = prev.tab, prev.source, prev.cat, prev.query
        v.tabs:setSelected(st.tab, true)
        W.refreshTabs(v) -- 沙盒變了自動退出時（refreshSet），原本的頁籤可能已經被關掉
        v.source:setSelected(st.source, true)
        v.search:setText(st.query) -- 靜默
        W.refreshCats(v)
    end
    W.layout()
    W.refilter(false)
end

-- 條件鈕按下：關掉開著的那個條件
function W.clearChip()
    if W.st.set then W.clearSet() else W.clearReplace() end
end

-- 玩家自己換了頁籤、分類、來源或搜尋：離開整套（不回原本的），條件鈕收起
local function leaveSet(v)
    if not W.st.set then return end
    W.st.set = nil
    v.text, v.textN = {}, 0
    W.layout()
end

-- 搜尋字是完整圖塊名（右鍵挑圖塊、吸管填的，或玩家自己打的）時，清單停在那張圖所在的一桶或那個配方項目（listFor 不看
-- 頁籤、分類、來源）。玩家換頁籤、分類或來源就是要看別的：清掉它，清單照新的條件列；選著的那格在新清單裡就留著
-- （applyItems）。2026-11-03 Workshop 回報：挑圖塊之後換什麼清單都不動
local function leaveJump(v)
    W.st.jumpPrev = nil -- 玩家自己換了條件：之後清掉搜尋字也不回搜完整圖塊名之前的（syncJump）
    local q = trim(W.st.query)
    local full = q:find("_%d+$") ~= nil
    if not (exactBucket(q) or (full and (listedAlt(q) or Recipes.forSprite(W.playerNum, q)))) then return end
    v.search:setText("") -- 靜默，不觸發 onChange
    W.st.query, v.typedAt = "", nil
end

-- 沙盒或目錄變了（W.refreshCatalog）：整套照原本那一項重算，被關掉的成員拿掉、重新打開的補回；湊不成了照 ✕
-- 回到開整套之前的清單
local function refreshSet(v)
    local cur = W.st.set
    if not cur then return end
    local set = W.setOf(cur.name) or W.framesOf(cur.name)
    if not set then return W.clearSet() end
    set.prev = cur.prev
    W.st.set = set
    v.text, v.textN = {}, 0
    if set.chip ~= cur.chip then W.layout() end -- 整套與同一組互換（牆被關掉、又打開）：條件鈕標題跟著換
end

-- 搜尋欄填這個字（右鍵挑圖塊、吸管填完整圖塊名：清單換成它所在的那一桶並選到它，W.filter）。整套與換成條件
-- 都關掉：挑的那張不一定在套裡、也不一定換得掉那件
function W.setQuery(q)
    local v = W.v
    if not v then return end
    leaveSet(v)
    if W.st.replace then
        W.st.replace, v.rep = nil, nil
        W.layout()
    end
    v.search:setText(q) -- 靜默，不觸發 onChange
    W.st.query = q
    v.typedAt = nil
    W.refilter(false)
end

-- 選著的分類這次沒列出來時：是子種類、它的種類還在，而且子種類還在算（waitSubs）就留著，左欄先標那個種類；算好了沒有
-- 這個子種類回它的種類；其他回「全部」。選著種類或它的子種類時，沒算過就開始算（算好 runSubs 再叫這裡列出來）
function W.refreshCats(v)
    local st = W.st
    local groups = W.categories(st.tab)
    if v.tabMenu then v.tabMenu:setSelected(st.tab, true) end
    local ck, sub = W.catKind(st.cat or "all")
    local flat, found, kindFound = {}, false, false
    for _, g in ipairs(groups) do
        for _, it in ipairs(g.items) do
            if it.breakdown then it.label = it.label .. getText("IGUI_MBLD_Sep") .. it.breakdown end
            flat[#flat + 1] = { id = it.id, label = it.flat or it.label }
            if it.id == st.cat then found = true end
            if ck and it.id == "k:" .. ck then kindFound = true end
        end
    end
    local wait = kindFound and v.subs ~= nil and waitSubs(v, ck)
    if not found then st.cat = (sub and kindFound) and (wait and st.cat or "k:" .. ck) or "all" end
    local shown = (found or not wait) and st.cat or "k:" .. ck
    v.nav:setGroups(groups)
    v.nav:setSelected(shown, true)
    v.cat:setOptions(flat)
    v.cat:setSelected(shown, true)
end

function W.refreshSources(v)
    local opts, tip = W.sources()
    local found = false
    for _, o in ipairs(opts) do
        if o.id == W.st.source then found = true break end
    end
    if not found then W.st.source = "all" end
    v.source:setOptions(opts)
    v.source:setSelected(W.st.source, true)
    v.source.tooltip = tip
end

function W.refreshCatalog(v)
    v.subs, v.subJob, v.frames = {}, nil, nil -- 目錄、沙盒或看得到的配方變了：子種類、能當框的圖（frameIndex）重算
    v.recipeSig = Recipes.shown(W.playerNum).sig -- W.pump 每秒比它：看得到的配方變了才重整
    refreshSet(v)
    W.refreshSources(v)
    W.refreshCats(v)
    W.refilter(true)
end

function W.onTab(v, id)
    if id == W.st.tab then return end
    leaveSet(v)
    leaveJump(v)
    W.st.tab = id
    v.UI.Dropdown.close(v.win)
    W.refreshCats(v)
    W.refilter(false)
end

-- 展開的種類換了（子種類要收起或列出來）不在這裡重排左欄：NavList 的點選回呼結束後還會照舊列號設游標，
-- 這時換列會讓游標停到別列（NavList.lua onMouseUp），交給下一幀的 W.pump
function W.setCat(id)
    local v = W.v
    if not v or id == nil or id == W.st.cat then return end
    leaveSet(v)
    leaveJump(v)
    if W.catKind(id) ~= W.catKind(W.st.cat or "all") then v.catsDirty = true end
    W.st.cat = id
    v.nav:setSelected(id, true)
    v.cat:setSelected(id, true)
    W.refilter(false)
end

function W.setSource(id)
    if id == nil or id == W.st.source then return end
    if W.v then
        leaveSet(W.v)
        leaveJump(W.v)
    end
    W.st.source = id
    if W.v then
        W.v.subs, W.v.subJob = {}, nil -- 子種類照來源算（容器的前 8 組也是）
        W.refreshCats(W.v) -- 分類的數量與圖塊組照來源算；選著的組這個來源沒有就回「全部」
    end
    W.refilter(false)
end

function W.setOnly(checked)
    W.st.only = checked == true
    W.refilter(true)
end

-- 材料篩選（下拉）：換了條件，回到頂端
function W.setMaterial(id)
    if id == nil or id == (W.st.material or "all") then return end
    W.st.material = id
    W.refilter(false)
end

-- 「同格放置」（mode＝true，預設）與「放到檯面上」（mode＝2）：兩顆互斥，再按同一個關掉；鈕的樣子在 prepareDetail 更新
function W.toggleOverlap(...)
    local mode = ...
    if mode == nil then mode = true end
    if mode ~= true and mode ~= 2 then return end
    if W.st.overlap == mode then W.st.overlap = nil else W.st.overlap = mode end
    if W.v then W.v.detailDirty = true end
end

local function overlapMode()
    local o = W.st.overlap
    return (o == true or o == 2) and o or nil
end

function W.onQuery(text)
    W.st.query = text or ""
    if W.v then
        leaveSet(W.v)
        W.v.typedAt = getTimestampMs()
    end
end

function W.clearSearch()
    local v = W.v
    if not v then return end
    leaveSet(v)
    v.search:setText("") -- 靜默，不觸發 onChange
    W.st.query = ""
    v.typedAt = nil
    W.refilter(false)
end

-- 最近用的存在 recent.txt（Recent.lua，重開遊戲還在）；W.st.recent 是同一份（listFor、分類數量讀它）
function W.addRecent(name)
    Recent.add(name)
    W.st.recent = Recent.list()
end

local function showHotbar(pn)
    local H = B.Hotbar
    if not H then return end
    local ok, err = pcall(H.show, pn)
    if not ok then print(LOG .. "hotbar failed: " .. tostring(err)) end
end

-- ===== 放置中：換項目、吸管鍵、換項目鍵、拆掉剛蓋的（快選列與按鍵用）=====

-- 這位玩家正在放的項目（本工具的建造游標，或建造配方開的游標）；沒有回 nil
local function placing(pn)
    local H = B.Hotbar
    return H and H.current(pn)
end
W.placing = placing

-- 游標不收，換成 name：朝向照舊游標的（Cursor.pickState 找最近的那一面）、疊放照視窗的設定（疊放鍵會同步它）、同一種的
-- 上下層照舊。開不了（項目不能蓋，Cursor／Recipes 已發通知）時舊游標照舊、回 nil。
-- 記進最近用的，但已經在清單裡的不搬到最前面：快選列第一排不會在手指下跳動，換項目鍵也才輪得下去
function W.swapTo(playerNum, name)
    local C = B.Cursor
    local old = C and C.get(playerNum)
    if old and old.area then old = nil end
    if C then C.onEnd = W.onCursorEnd end
    Recipes.onEnd = W.onCursorEnd
    W.st.picked = nil
    local ok, o
    if Recipes.get(name) then
        ok, o = pcall(Recipes.build, playerNum, name)
        if ok and o then o.mbldId = name end
    elseif C then
        ok, o = pcall(C.start, playerNum, name, old and old.d or 0, overlapMode())
        if ok and o and old and old.entry.kind == o.entry.kind then o.up = old.up end
    end
    if ok == false then print(LOG .. "swap failed: " .. tostring(o)) end
    if not (ok and o) then return nil end
    local list, seen = Recent.list(), false
    for i = 1, list.n do
        if list[i] == name then seen = true break end
    end
    if not seen then W.addRecent(name) end
    showHotbar(playerNum)
    local v = W.v
    if v and not seen then
        W.refreshCats(v)
        if W.st.cat == "recent" then W.refilter(true) end
    end
    return o
end

-- 吸管鍵（Cursor:pickValid）點到 obj：它自己能蓋（或同一件東西有能蓋的那一項、是看得到的配方的圖）就換成它；不然掛在它
-- 上面的圖（Menu.clicked）只有一張能蓋就換成那張；好幾張或沒有交給 Menu.pickAt（跳同一份「挑圖塊」清單、不能蓋的寫原因、
-- 選了開視窗，或說這一格沒有可挑的），游標照舊
function W.pickSwap(playerNum, obj)
    local M = B.Menu
    if not (M and obj) then return end
    local function item(name)
        -- 挖掘三項借用的原版圖：點到的是地圖上的東西，不是要挖；封頂只由補封頂放（同 Menu 的 why）
        if B.Rules.DIG[name] or name == Entry.SEAL then return nil end
        local code, _, alt = Entry.why(name)
        local spr = (not code or alt) and Entry.sprite(alt or name)
        if spr and not spr:hasNoTextures() then return alt or name end
        local r = Recipes.forSprite(playerNum, name)
        return r and r.id or nil
    end
    -- 掛葉的樹（Place.build 與原版侵蝕都把季節葉圖掛在本體上）：先挑葉圖那一項，挑不到才照本體
    local att = instanceof(obj, "IsoTree") and obj:getAttachedAnimSprite()
    local leaf = att and att:size() > 0 and att:get(0):getParentSprite()
    local spr = obj:getSprite()
    local pick = leaf and leaf:getName() and item(leaf:getName()) or spr and spr:getName() and item(spr:getName())
    if not pick then
        local n = 0
        for _, name in ipairs(M.clicked(obj)) do
            local it = item(name)
            if it and it ~= pick then pick, n = it, n + 1 end
        end
        if n ~= 1 then return M.pickAt(playerNum, nil, obj) end
    end
    W.swapTo(playerNum, pick)
end

-- 換項目鍵：換成最近用的清單裡排在目前這一項後面的那一項（到底從頭；目前這一項不在清單裡就從第一項起）
function W.nextRecent(playerNum)
    local cur = placing(playerNum)
    local list = Recent.list()
    if not cur or list.n == 0 then return end
    local at = 0
    for i = 1, list.n do
        if list[i] == cur then at = i break end
    end
    for k = 1, list.n do
        local name = list[(at + k - 1) % list.n + 1]
        if name ~= cur and W.swapTo(playerNum, name) then return end
    end
end

-- 拆掉剛蓋的（按鍵與視窗按鈕）：最後一次送出的那一批（Queue.undoLast，退料照拆除）；上一批是挖掘時把挖開的回填
-- （Queue.undoDig）；都沒有就說一聲
function W.undoLast(playerNum)
    local Q, p = B.Queue, getSpecificPlayer(playerNum or W.playerNum or 0)
    if not (Q and p) then return 0 end
    local n = 0
    if Q.last(p) then n = Q.undoLast(p) elseif Q.lastDig(p) then n = Q.undoDig(p) end
    if n == 0 then Messages.toast(p, getText("IGUI_MBLD_Undo_None"), getText("IGUI_MBLD_Title")) end
    if W.v then W.syncEntry(W.v) end
    return n
end

-- 放置模式鍵：切換目前游標的「同格放置」（mode＝true，預設）或「放到檯面上」（mode＝2）；兩顆互斥、規劃中照樣可用
function W.toggleCursorOverlap(playerNum, ...)
    local mode = ...
    if mode == nil then mode = true end
    if mode ~= true and mode ~= 2 then return end
    local C, P = B.Cursor, B.Place
    local c = C and C.get(playerNum)
    if not c or c.area then return end
    local p = c.character
    if P.maxPerSquare() <= 1 then return Messages.toast(p, getText("IGUI_MBLD_Overlap_TipOff"), getText("IGUI_MBLD_Title")) end
    if P.OVERLAP[c.entry.kind] ~= true then
        return Messages.toast(p, getText("IGUI_MBLD_Overlap_TipKind"), getText("IGUI_MBLD_Title"))
    end
    if c.overlap == mode then c.overlap = nil else c.overlap = mode end
    c.kgen = nil -- 下一幀重算：可蓋格子與標籤（同格放置／放到檯面上）
    W.st.overlap = c.overlap
    if W.v then W.v.detailDirty = true end
end

-- ===== 入口列：藍圖、拆除一區、規劃、拆掉剛蓋的 =====
-- 藍圖與規劃的模組（PlanPanel、PlanLibrary、PlanMode）晚綁：沒載入就不排那顆鈕

-- 藍圖面板或藍圖庫開了，建造視窗收起（不疊在一起）
function W.openPlans()
    local pn, M = W.playerNum, B.PlanMode
    local opened
    if M and M.plan and M.plan() and B.PlanPanel then
        opened = B.PlanPanel.open(pn)
    elseif B.PlanLibrary then
        opened = B.PlanLibrary.open(pn)
    end
    -- plansClosed：工坊是被藍圖面板收起的（PlanMode.pickUp 讀，放下後要不要重開工坊）
    if opened then W.plansClosed = W.visible(); W.close() end
    return opened
end

-- 屋頂助手：照選著的屋頂開面板（RoofPanel.open，晚綁定）；形狀照 RP.st.shape（詳情與面板共用）。按鈕在 prepareDetail 認得出整套時才能按
function W.openRoof()
    local RP, v = B.RoofPanel, W.v
    local name = v and v.selName
    if name and RP and RP.open then RP.open(W.playerNum, name) end
end

-- 拆除一區：開長方形游標（Area.start，同右鍵選單），視窗收起
function W.startArea()
    local A = B.Area
    if not A then return end
    A.start(W.playerNum)
    local C = B.Cursor
    local c = C and C.get(W.playerNum)
    if c and c.area then W.close() end
end

-- 規劃中再按＝完成（改過的先問覆蓋或另存，PlanMode.askFinish）
function W.togglePlan()
    local M = B.PlanMode
    if M and M.planning and M.planning() and M.askFinish then
        M.askFinish()
    elseif M and M.toggle then
        M.toggle(W.playerNum)
    end
    if W.v then W.syncEntry(W.v) end
end

-- 規劃開著、有沒有剛蓋的：每秒（W.pump）與按了以後對一次，變了才設
function W.syncEntry(v)
    local M, Q = B.PlanMode, B.Queue
    local on = M ~= nil and M.planning ~= nil and M.planning() == true
    if on ~= v.planOn then
        v.planOn = on
        v.planBtn:setActive(on)
    end
    local p = getSpecificPlayer(W.playerNum)
    local can = Q ~= nil and p ~= nil and (Q.last(p) ~= nil or Q.lastDig(p))
    if can ~= v.undoOn then
        v.undoOn = can
        v.undoBtn:setEnabled(can)
    end
end

function W.toggleFavorite()
    local v = W.v
    local name = v and v.selName
    if not name then return end
    local _, saved = Favorites.toggle(name)
    if not saved then notify(getText("IGUI_MBLD_Fav_NotSaved")) end
    v.detailDirty = true
    W.refreshCats(v)
    if W.st.cat == "fav" then W.refilter(true) end
end

-- 詢問列的「加回」「不用」：沒寫成就留著詢問列
function W.answerOldFav(addBack)
    local v = W.v
    if not v then return end
    if not Favorites.answer(addBack) then
        notify(getText("IGUI_MBLD_Fav_NotSaved"))
        return
    end
    W.refreshCats(v)
    W.refilter(true)
    W.layout() -- 收起詢問列；詳情的最愛鈕也跟著重算
end

-- 開啟 Steam 指南；開不了（非 Steam、遮罩關閉）時複製網址並跳通知（重用 PlanLibrary.openWorkshop／copy），複製不了就直接顯示網址
function W.openFaqGuide()
    local id = trim(getText("IGUI_MBLD_Faq_GuideId"))
    local L = B.PlanLibrary
    if id ~= "" and L and L.openWorkshop and L.openWorkshop(id) then return true end
    local url = "https://steamcommunity.com/sharedfiles/filedetails/?id=" .. id
    local copied = false
    if L and L.copy then
        copied = L.copy(url)
    elseif Clipboard and Clipboard.setClipboard then
        copied = pcall(Clipboard.setClipboard, url) == true
    end
    local msg = copied and getText("IGUI_MBLD_Faq_Copied") or url
    local p = getSpecificPlayer and getSpecificPlayer(W.playerNum) or nil
    if Messages and Messages.toast then
        Messages.toast(p, msg, getText("IGUI_MBLD_Title"))
    else
        notify(msg)
    end
    return false
end

-- 詳情大圖換成放了東西時的樣子，再按一次換回空的（使用者 2026-12-05 選：預設空的、要點才看）；換一項時回到空的（prepareDetail）
function W.toggleFull()
    local v = W.v
    if not v then return end
    v.fullOn = not v.fullOn
    v.detailDirty = true
end

-- 常見問題小視窗：非模態 Dialog，四題短答用 "\n" 分段，確認後開指南
function W.openFaq()
    local UI = W.ui({ "dialog" })
    if not (UI and UI.Dialog and UI.Dialog.show) then
        notify(getText("IGUI_MBLD_NeedFramework"))
        return nil
    end
    local parts = {}
    local FAQ_KEYS = {
        { "IGUI_MBLD_Faq_Q1", "IGUI_MBLD_Faq_A1" },
        { "IGUI_MBLD_Faq_Q2", "IGUI_MBLD_Faq_A2" },
        { "IGUI_MBLD_Faq_Q3", "IGUI_MBLD_Faq_A3" },
        { "IGUI_MBLD_Faq_Q4", "IGUI_MBLD_Faq_A4" },
    }
    for i = 1, #FAQ_KEYS do
        if i > 1 then parts[#parts + 1] = "" end
        parts[#parts + 1] = getText(FAQ_KEYS[i][1])
        parts[#parts + 1] = getText(FAQ_KEYS[i][2])
    end
    local s = W.v and W.v.s or 1
    local sw = getPlayerScreenWidth and getPlayerScreenWidth(W.playerNum) or 1920
    local theme = UI.Theme.create({ variant = "dark" })
    return UI.Dialog.show({
        title = getText("IGUI_MBLD_Faq"),
        text = table.concat(parts, "\n"),
        confirmText = getText("IGUI_MBLD_Faq_Guide"),
        cancelText = getText("IGUI_MBLD_Close"),
        modal = false,
        opaque = UI.CAPABILITIES.opaqueWindow == true,
        theme = theme,
        width = math.min(sw - 40, math.floor(460 * s)),
        onResult = function(ok)
            if ok then MinidoracatBuilder.Window.openFaqGuide() end
        end,
    })
end

-- 「管理」：管理面板（Admin.lua；權限由原版沙盒封包檢查，這裡只決定看不看得到）
function W.openAdmin()
    local A = B.Admin
    if A and A.available() and A.canManage() then A.open(W.playerNum) end
end

-- 詳情的管理員快捷鈕：對所有玩家停用選著那一項的圖塊組或來源（Admin.quick 先跳確認）。挖地下室只照種類開關，不管
function W.quickDisable(field)
    local v, A = W.v, B.Admin
    local e = v and v.selName and Entry.resolve(v.selName)
    if not (e and e.kind ~= "dig" and A and A.available() and A.canManage()) then return end
    if field == "tileset" then
        A.quick(W.playerNum, "tileset", e.tileset)
        return
    end
    local src = W.sourceOf(e.tileset)
    if src ~= "vanilla" and src ~= "?" then A.quick(W.playerNum, "source", src) end
end

-- 建造：交給 Cursor，視窗收起、直接進放置（使用者 2026-10-29：按建造後視窗應該自動關閉）；游標結束時
-- （右鍵取消、項目不能蓋）W.onCursorEnd 把視窗叫回來。手把玩家另外交還手把（原版只在沒有 UI 焦點時把按鍵交給游標，
-- JoyPadSetup.lua:325,363-366）：Window:setVisible(false) 會 Focus.releaseJoypad（Widgets/Window.lua:336-348）。
-- 建造配方項目開原版的游標（Recipes.build），結束時一樣叫回視窗
function W.build()
    local v = W.v
    local name = v and v.selName
    if not name then return end
    local r = Recipes.get(name)
    local C = B.Cursor
    if not r and not (C and C.start) then
        print(LOG .. "Cursor is missing, cannot start building")
        return
    end
    W.addRecent(name)
    W.st.picked = nil
    if C then C.onEnd = W.onCursorEnd end
    Recipes.onEnd = W.onCursorEnd
    v.hiddenForBuild = true
    v.win:setVisible(false)
    -- 回 nil＝沒開游標（項目不能蓋，Cursor 已發通知），不會有 onEnd：收起的視窗要自己回來
    -- 換成條件下，朝向先轉到換得掉那件的那一面（W.startReplace 記的）
    local ok, res
    if r then
        ok, res = pcall(Recipes.build, W.playerNum, name)
        if not ok then print(LOG .. "Recipes.build failed: " .. tostring(res)) end
        if ok and res then
            res.mbldId = name -- 快選列、換項目鍵認得現在放的是哪一項（Hotbar.current）
            showHotbar(W.playerNum) -- 圖塊游標由 Cursor.start 開快選列
        end
    else
        local rp = W.st.replace
        -- 換成條件下不帶同格／檯面模式：玩家要的是換掉那一件
        ok, res = pcall(C.start, W.playerNum, name, rp and rp.match and rp.match[name] or 0,
            not rp and overlapMode() or nil)
        if not ok then print(LOG .. "Cursor.start failed: " .. tostring(res)) end
    end
    if not (ok and res) then
        W.onCursorEnd(W.playerNum)
        showHotbar(W.playerNum) -- 手上原本的游標還在（放置中從 Dock 開的視窗）：快選列留著；沒在放置時不會開
    end
    W.refreshCats(v) -- 「最近使用」的數量
    if W.st.cat == "recent" then W.refilter(true) end
end

-- Cursor 的 deactivate 呼叫：建造時收起的視窗回來；手把玩家接回手把焦點（setVisible(true) 只接玩家 0，Window.lua:329-334；
-- 鍵盤滑鼠玩家 getJoypadData 是 nil，takeJoypad 不動作，Focus.lua:1031-1035）。放置中從 Dock 打開過視窗（W.open 清掉
-- hiddenForBuild）就不再動它。
function W.onCursorEnd(playerNum)
    local H = B.Hotbar
    if H then H.hide() end
    local v = W.v
    if not (v and v.hiddenForBuild) then return end
    v.hiddenForBuild = false
    v.win:setVisible(true)
    v.win:bringToTop()
    local F = v.UI.Focus
    if F and F.takeJoypad and not (F.holdsJoypad and F.holdsJoypad(v.win)) then F.takeJoypad(v.win, playerNum or 0) end
end

-- 吸管（設計稿，使用者 2026-11-01 選 button）：視窗收起，點世界裡一格（Menu.pickAt：
-- 點到的那件能蓋、格上也只有它能蓋就選到它，其他跳出右鍵「挑圖塊」同一份清單），選到或右鍵取消時視窗回來。手把不開（Cursor.startPick 回 nil，
-- 按鈕也不排出來）
function W.startPick()
    local v, C, M = W.v, B.Cursor, B.Menu
    if not (v and C and C.startPick and M and M.pickAt) then return end
    local pn = W.playerNum
    local lines = { getText("IGUI_MBLD_Pick_Label"), getText("IGUI_MBLD_Pick_Many"),
        getText("IGUI_MBLD_Pick_HintClick") .. getText("IGUI_MBLD_HintSep") .. getText("IGUI_MBLD_HintCancel") }
    local function back() W.onCursorEnd(pn) end
    local o
    o = C.startPick(pn, {
        preview = function(x, y, _, _, z) return { cells = { { x, y, z } }, lines = lines } end,
        release = function(x, y, _, _, z)
            back()
            M.pickAt(pn, getCell():getGridSquare(x, y, z), o and o.picked) -- 按下時點到的物件（Cursor.onObjectLeftMouseButtonDown）
        end,
        -- 右鍵、換了別的游標：視窗回來。被建造游標取代（吸管開著時從 Dock 開視窗按「建造」，Cursor.start 設 replaced）
        -- 時不叫：W.build 剛把視窗收起
        cancel = function() if not (o and o.replaced) then back() end end,
    })
    if not o then return end
    -- 開游標時舊的建造游標先收掉（它叫 W.onCursorEnd），所以開好才收視窗
    v.hiddenForBuild = true
    v.win:setVisible(false)
end

-- 方格 onPick：滑鼠點、Enter、Space、手把 A（方向鍵只移游標，不觸發；Widgets/TileGrid.lua:26-31）。同一格再一次＝建造：
-- 手把再按一次 A（設計稿）；滑鼠、鍵盤在 DOUBLE_MS 內（使用者 2026-11-03 選雙擊）。第二下按在方格上，放開時
-- 建造鍵不算按過（Mouse.isButtonDownUICheck，Mouse.java:94-107），不會在視窗收起後的位置蓋下去，同按「建造」鈕。
-- W.build 照 selName 蓋，selName 要等 pump 才跟上方格的選取：第二下時還沒跟上（兩下在同一幀之間）就只當選取，
-- 不蓋上一個選的。換了條件（W.refilter 的 keep＝false）、開關視窗時重新數（W.resetPick）
local DOUBLE_MS = 500 -- 照引擎的雙擊間隔（UIManager.getDoubleClickInterval，UIManager.java:1301）
function W.onPick(v, name)
    if name == nil then return end
    local now, last = getTimestampMs(), v.pickedAt
    -- 時鐘往回調時差值是負的：照家族 pitfalls「X 毫秒內」的寫法要 now >= last
    local quick = last ~= nil and now >= last and now - last <= DOUBLE_MS
    -- 手把再按一次 A 不限時間；指派了手把卻用滑鼠點的照雙擊算：滑鼠按下時左鍵是按著的（Mouse.update 在 UIManager
    -- 分派 onMouseDown 之前更新，isMouseButtonDown＝Mouse.isButtonDown，LuaManager.java:7966-7968）。
    -- 有手把又用鍵盤 Enter 的照手把算
    local pad = W.usingPad() and not isMouseButtonDown(0)
    if W.st.picked == name and v.selName == name and (pad or quick) then
        W.build()
        return
    end
    W.st.picked, v.pickedAt = name, now
end

function W.resetPick(v)
    W.st.picked = nil
    if v then v.pickedAt = nil end
end

-- 手把 Y：加入／移除最愛（框架 Focus 不處理 X、Y，Focus.lua:1113）；其他鍵照框架
function W.onJoypadDown(win, button, joypadData)
    if Joypad and button == Joypad.YButton then
        W.toggleFavorite()
        return
    end
    W.v.UI.Window.onJoypadDown(win, button, joypadData)
end

-- ===== 建窗與版面 =====

-- 方格：一排 W.st.perRow 格，格寬＝方格寬扣掉框架一律預留的 12px 捲軸後平分（TileGrid.lua:58,71-77）。框架只在 new
-- 收 tileW、沒有改格寬的 API（TileGrid.lua:338-366；ARCH §3.22），所以格寬變了（拖滑桿、拉視窗）就換一個新方格：
-- 清單、選取、第一列的第一格與焦點搬過去；缺料、最愛、貼圖存在 v 上照用。拉視窗時每次 onResize 都可能換，不等大小
-- 穩定：多的只是一個元件，名稱照新格寬重新斷行本來就每次發生（prepareVisible 有時間預算），等穩定反而會先閃一下
-- 舊格寬算出的格數再跳回來。
local function gridTileW(w)
    return math.max(1, math.floor((w - 12) / W.st.perRow))
end

function W.placeGrid(v, x, y, w, h)
    local old, tw = v.grid, gridTileW(w)
    if old and tw == v.gridTW then
        if old.width ~= w or old.height ~= h then old:resize(w, h) end
        old:setX(x)
        old:setY(y)
        return
    end
    local UI, win = v.UI, v.win
    local g = UI.TileGrid.new({ x = x, y = y, width = w, height = h, tileW = tw, tileH = v.tileH, theme = v.theme,
        target = v, label = getText("IGUI_MBLD_Grid"), drawTile = W.drawTile,
        onPick = function(target, name) MinidoracatBuilder.Window.onPick(target, name) end,
        focusLabel = function(target, name) return MinidoracatBuilder.Window.focusLabel(target, name) end,
        tooltip = function(target, name) return MinidoracatBuilder.Window.tileTip(target, name) end })
    g.render = W.gridRender
    v.grid, v.gridTW = g, tw
    win:addChild(g)
    -- 清除搜尋鈕畫在方格上：方格換新的以後要再排到它後面，不然被方格蓋住、點不到
    win:removeChild(v.clearBtn)
    win:addChild(v.clearBtn)
    if not old then return end
    local F = UI.Focus
    local focused = F and F.focused and F.focused() == old
    local ring = focused and F.isKeyboardFocused and F.isKeyboardFocused(old)
    local idx = old:getSelectedIndex()
    local before = math.floor(old.scrollOffset / old.rowHeight) * old:perRow() -- 第一列第一格前面有幾格
    old:setVisible(false) -- 滑鼠停在舊方格時的提示框：owner 看不見就自己收掉（ISToolTip.lua:57-61）
    win:removeChild(old)
    g:setItems(old:getItems())
    g:setSelectedIndex(idx)
    g:setScrollOffset(math.floor(before / g:perRow()) * g.rowHeight)
    if focused then
        F.focusControl(g, ring)
        if idx then g:scrollToIndex(idx) end
    end
end

-- 保留查詢、兩層分類和入口；其餘原控制項移入同窗，不另存一份篩選狀態。
local function compactHeader(v, inner, top, rowH, pick)
    local h = math.max(v.cat.height, v.filtersBtn.height)
    local x, y = PAD, top + rowH + GAP
    local pw = pick and v.pickBtn.width + GAP or 0
    v.pickBtn:setY(top)
    v.search:setY(top)
    local right = PAD + inner
    for i = #v.entry, 1, -1 do
        local b = v.entry[i]
        if b.on then
            local btn = b.btn
            btn:setTitle(b.short or "")
            btn:setWidth(btn.height)
            if b.right then
                right = right - btn.width - GAP
                btn:setX(right + GAP)
                btn:setY(top)
            end
        end
    end
    local fx = right - v.filtersBtn.width
    v.filtersBtn:setX(fx)
    v.filtersBtn:setY(top)
    if v.chip:getIsVisible() then
        v.chip:setWidth(math.min(v.chip.width, math.floor(inner / 3)))
        fx = fx - v.chip.width - GAP
        v.chip:setX(fx)
        v.chip:setY(top)
    end
    v.search:setWidth(fx - PAD - pw - GAP)
    local tw = math.floor(inner * 0.26)
    v.tabMenu:setX(x)
    v.tabMenu:setY(y)
    v.tabMenu:setWidth(tw)
    x = x + tw + GAP
    local edge = PAD + inner
    for i = #v.entry, 1, -1 do
        local b = v.entry[i]
        if b.on and not b.right then
            edge = edge - b.btn.width
            b.btn:setX(edge)
            b.btn:setY(y)
            edge = edge - GAP
        end
    end
    v.cat:setX(x)
    v.cat:setY(y)
    v.cat:setWidth(edge - x)
    return y + h + GAP
end

local function filterPage(v, inner, y)
    for _, b in ipairs({ v.source, v.material, v.only, v.rowSlider, v.opacitySlider }) do
        b:setX(PAD)
        b:setY(y)
        y = y + b.height + GAP
    end
    v.source:setWidth(inner)
    v.roofNote:setY(y)
end

-- 最愛分類的詢問列（oldFavWanted）：字在左邊換行，兩顆鈕靠右，主體往下推；回下一列的 y
local function placeOldFav(v, inner, y)
    if v.oldFavN == 0 then return y end
    local yes, no, ask = v.oldFavYes, v.oldFavNo, v.oldFavAsk
    local tw = inner - yes.width - no.width - 2 * GAP
    v.oldFavLines = v.UI.Text.wrap(getText("IGUI_MBLD_Fav_OldAsk", tostring(v.oldFavN)), tw, v.font)
    local th = #v.oldFavLines * (v.fh + 2)
    local h = math.max(th, yes.height)
    ask:setX(PAD)
    ask:setY(y + math.floor((h - th) / 2))
    ask:setWidth(tw)
    ask:setHeight(th)
    no:setX(PAD + inner - no.width)
    yes:setX(PAD + inner - no.width - GAP - yes.width)
    yes:setY(y + math.floor((h - yes.height) / 2))
    no:setY(yes.y)
    return y + h + GAP
end

function W.layout()
    local v = W.v
    if not v then return end
    local win, s = v.win, v.s
    local ww, wh = win.width, win.height
    -- 門檻和 W.create 算預設寬同一個取整（字級 2：s = 1.1875，預設寬 902；不取整要 902.5，1080p 會落在中版）
    local mode = "narrow"
    if wh >= math.floor(420 * s) then
        if ww >= math.floor(760 * s) then mode = "wide" elseif ww >= math.floor(560 * s) then mode = "medium" end
    end
    if mode ~= v.mode then v.UI.Dropdown.close(win) end
    v.mode = mode
    local inner = ww - 2 * PAD
    local y = win:contentTop() + GAP
    local top, sh = y, getPlayerScreenHeight(W.playerNum)
    -- 條件鈕（換成 W.openReplace、整套 W.openSet，一次只開一個）：搜尋列上方一列；寬度照標題、放不下就截字
    local rp, set, chip = W.st.replace, W.st.set, v.chip
    chip:setVisible(rp ~= nil or set ~= nil)
    if rp or set then
        chip:setTitle(set and set.chip or getText("IGUI_MBLD_Replace_Chip", rp.label))
        chip:setTooltip(getText(set and "IGUI_MBLD_Set_ChipTip" or "IGUI_MBLD_Replace_ChipTip"))
        chip:fitWidth()
        if chip.width > inner then chip:setWidth(inner) end
        chip:setX(PAD)
        chip:setY(y)
        y = y + chip.height + GAP
    end
    -- 第一列：吸管（手把不排）＋搜尋＋來源（＋只看能蓋的）
    local rowH = math.max(v.search.height, v.source.height)
    local pick = not W.usingPad()
    v.pickBtn:setVisible(pick)
    local pw = pick and (v.pickBtn.width + GAP) or 0
    local ddW = math.max(math.floor(140 * s), math.min(math.floor(240 * s), math.floor(inner * 0.3)))
    -- 框架 Checkbox 的寬剛好是開關加字寬（MinidoracatUI Widgets/Controls.lua:727-733），三種排法都多留 6 px，字才不貼右邊
    local cbW = v.only.width + math.floor(6 * s)
    local cbRow1 = mode ~= "narrow" and inner - pw - ddW - cbW - 2 * GAP >= math.floor(200 * s)
    local searchW = inner - pw - ddW - GAP - (cbRow1 and (cbW + GAP) or 0)
    if pick then
        v.pickBtn:setX(PAD)
        v.pickBtn:setY(y + math.floor((rowH - v.pickBtn.height) / 2))
    end
    v.search:setX(PAD + pw)
    v.search:setY(y)
    v.search:setWidth(searchW)
    v.source:setX(PAD + pw + searchW + GAP)
    v.source:setY(y)
    v.source:setWidth(ddW)
    if cbRow1 then
        v.only:setX(PAD + inner - cbW)
        v.only:setY(y + math.floor((rowH - v.only.height) / 2))
    end
    y = y + rowH + GAP
    -- 第二列：一排幾格（使用者 2026-10-29：搜尋列下方）；「只看能蓋的」放不進第一列、放得進這一列時排在滑桿右邊
    local pr = v.rowSlider
    local cbRowS = not cbRow1 and inner - pr.width - GAP >= cbW
    -- 材料篩選（W.setMaterial）：這一列滑桿（與勾選）右邊放得下就放，放不下自己占下一列
    local md = v.material
    local mx = PAD + pr.width + GAP + (cbRowS and (cbW + GAP) or 0)
    local mdRowS = PAD + inner - mx >= md.width
    -- 不透明度優先排在材料旁邊，放不下再借用兩組工具鈕之間的空位。
    local opS = v.opacitySlider
    local leftEnd = mdRowS and (mx + md.width + GAP) or mx
    local opOn = PAD + inner - leftEnd >= opS.width
    local hS = cbRowS and math.max(pr.height, v.only.height) or pr.height
    if mdRowS then hS = math.max(hS, md.height) end
    if opOn then hS = math.max(hS, opS.height) end
    pr:setX(PAD)
    pr:setY(y + math.floor((hS - pr.height) / 2))
    if cbRowS then
        v.only:setX(PAD + pr.width + GAP)
        v.only:setY(y + math.floor((hS - v.only.height) / 2))
    end
    if opOn then
        opS:setX(PAD + inner - opS.width)
        opS:setY(y + math.floor((hS - opS.height) / 2))
    end
    y = y + hS + GAP
    md:setX(mdRowS and mx or PAD)
    md:setY(mdRowS and (y - GAP - hS + math.floor((hS - md.height) / 2)) or y)
    if not mdRowS then y = y + md.height + GAP end
    -- 入口列：藍圖、拆除一區、規劃、拆掉剛蓋的、屋頂顯示靠左；常見問題、管理（right）靠右（介面改版 1212：常駐，不隨選取
    -- 藏起來）。全部帶標題放得下就帶標題（寬、中版），放不下（窄版）全部只放圖示（方形，標題在提示框；常見問題沒有圖示，寫
    -- short 的「?」）；不混排，免得看起來少了幾顆。模組沒載入、手把不能用、不是管理員的不排（隱藏的不進焦點順序）
    local eh, need, nOn = 0, 0, 0
    for _, b in ipairs(v.entry) do
        b.on = b.avail()
        b.btn:setVisible(b.on)
        if b.on then
            nOn = nOn + 1
            need = need + b.w + (nOn > 1 and GAP or 0)
            eh = math.max(eh, b.btn.height)
        end
    end
    local full = need <= inner
    local ex, rw = PAD, 0
    for _, b in ipairs(v.entry) do
        if b.on then
            b.btn:setTitle(full and b.title or b.short or "")
            b.btn:setWidth(full and b.w or b.btn.height)
            b.btn:setY(y)
            if b.right then
                rw = rw + b.btn.width + GAP
            else
                b.btn:setX(ex)
                ex = ex + b.btn.width + GAP
            end
        end
    end
    if not opOn and ex + opS.width <= PAD + inner - rw then
        opOn = true
        eh = math.max(eh, opS.height)
        opS:setX(PAD + inner - rw - opS.width)
        opS:setY(y + math.floor((eh - opS.height) / 2))
    end
    local rx = PAD + inner - rw + GAP -- 靠右那組從右邊界往左排、彼此照順序由左而右
    for _, b in ipairs(v.entry) do
        if b.on and b.right then
            b.btn:setX(rx)
            rx = rx + b.btn.width + GAP
        end
    end
    if nOn > 0 then y = y + eh + GAP end
    local cbPlaced = cbRow1 or cbRowS
    -- 第三列：種類頁籤（＋中窄版的分類下拉）
    v.tabs:setX(PAD)
    v.tabs:setY(y)
    local h2 = v.tabs.height
    local foldTabs = v.tabs.width > inner
    local tabW = foldTabs and math.floor(inner * 0.36) or v.tabs.width
    local catW = inner - tabW - GAP
    v.tabMenu:setX(PAD)
    v.tabMenu:setY(y)
    v.tabMenu:setWidth(tabW)
    if foldTabs then h2 = v.tabMenu.height end
    local catRow2 = mode ~= "wide" and catW >= math.floor(140 * s)
    v.cat:setVisible(mode ~= "wide")
    if catRow2 then
        v.cat:setX(PAD + tabW + GAP)
        v.cat:setY(y)
        v.cat:setWidth(catW)
        h2 = math.max(h2, v.cat.height)
    end
    y = y + h2 + GAP
    -- 第四列：放不下的分類下拉與勾選
    local catRow3 = mode ~= "wide" and not catRow2
    if catRow3 or not cbPlaced then
        local x, h3 = PAD, 0
        if catRow3 then
            local w3 = cbPlaced and inner or (inner - cbW - GAP)
            v.cat:setX(x)
            v.cat:setY(y)
            v.cat:setWidth(w3)
            x, h3 = x + w3 + GAP, v.cat.height
        end
        if not cbPlaced then
            v.only:setX(x)
            v.only:setY(y)
            h3 = math.max(h3, v.only.height)
        end
        y = y + h3 + GAP
    end
    -- 屋頂頁籤的說明列（roofNoteWanted）：整段換行、排在頁籤下面，主體往下推
    local note = v.roofNote
    v.roofNoteOn = roofNoteWanted()
    note:setVisible(v.roofNoteOn)
    v.roofNoteLines = nil
    if v.roofNoteOn then
        v.roofNoteLines = v.UI.Text.wrap(getText("IGUI_MBLD_Roof_Stripped"), inner, v.font)
        local nh = #v.roofNoteLines * (v.fh + 2)
        note:setX(PAD)
        note:setY(y)
        note:setWidth(inner)
        note:setHeight(nh)
        y = y + nh + GAP
    end
    v.oldFavN = oldFavWanted()
    y = placeOldFav(v, inner, y)
    -- 主體與狀態列
    local statusH = v.fh + 4
    v.status:setX(PAD)
    v.status:setY(wh - PAD - statusH)
    v.status:setWidth(inner - 16) -- 右下角留給縮放把手
    v.status:setHeight(statusH)
    local btnH = v.buildBtn.height
    local rowHt = math.max(2 * v.fh + 8, btnH + 8)
    local footer = PAD + statusH + GAP
    local narrow = mode == "narrow"
    local fixed = footer + (narrow and rowHt + GAP or 0)
    local compact = narrow and y + fixed + v.tileH > sh
    if v.compact ~= compact then v.UI.Dropdown.close(win) end
    v.compact = compact
    if compact then
        y = placeOldFav(v, inner, compactHeader(v, inner, top, rowH, pick))
        foldTabs = true
    end
    local minH = math.min(sh, y + fixed + v.tileH)
    win.minHeight = math.min(sh, math.max(math.floor(320 * s), minH))
    if wh < minH or wh > sh then
        win:setHeight(math.min(sh, math.max(wh, minH)))
        return W.layout()
    end
    if not narrow or (not compact and v.page == "filters") then v.page = nil end
    local list, filters = not v.page, v.page == "filters"
    v.backBtn:setVisible(not list)
    v.filtersBtn:setVisible(compact and list)
    local showFilters = filters or (list and not compact)
    v.source:setVisible(showFilters)
    v.material:setVisible(showFilters)
    v.only:setVisible(showFilters)
    v.rowSlider:setVisible(showFilters)
    opS:setVisible(showFilters and (filters or opOn))
    v.tabs:setVisible(list and not foldTabs)
    v.tabMenu:setVisible(list and foldTabs)
    v.cat:setVisible(list and mode ~= "wide")
    v.search:setVisible(list)
    note:setVisible(v.roofNoteOn and showFilters)
    for _, e in ipairs({ v.oldFavAsk, v.oldFavYes, v.oldFavNo }) do e:setVisible(list and v.oldFavN > 0) end
    if not list then
        v.pickBtn:setVisible(false)
        chip:setVisible(false)
        for _, b in ipairs(v.entry) do b.btn:setVisible(false) end
        v.backBtn:setX(PAD)
        v.backBtn:setY(top)
        if filters then filterPage(v, inner, top + v.backBtn.height + GAP) end
    end
    local bodyH = wh - footer - y
    local gx, gw, gh = PAD, inner, bodyH
    v.navBox:setVisible(mode == "wide")
    if mode == "wide" then
        local navW = math.max(math.floor(150 * s), math.min(math.floor(220 * s), math.floor(inner * 0.2)))
        v.navBox:setX(PAD)
        v.navBox:setY(y)
        v.navBox:setWidth(navW)
        v.navBox:setHeight(bodyH)
        v.nav:setWidth(v.navBox:contentWidth())
        gx, gw = PAD + navW + GAP, inner - navW - GAP
    end
    -- 詳情與底部按鈕：這裡定範圍，按鈕怎麼排、詳情多高（寬、中版）或多寬（窄版）照選著的項目在 placeButtons 算
    v.quick = v.adminEntry.on and mode ~= "narrow"
    if mode ~= "narrow" then
        local dw = mode == "wide" and math.max(math.floor(220 * s), math.floor(inner * 0.28))
            or math.max(math.floor(200 * s), math.floor(inner * 0.38))
        -- 預留兩顆按鈕換標題後的寬度；翻譯再長也保留一半給圖塊。
        dw = math.max(dw, math.min(v.favW + GAP + v.buildW, math.floor((gw - GAP) / 2)))
        gw = gw - dw - GAP
        local dx = PAD + inner - dw
        v.areaX, v.areaY, v.areaW, v.areaH = dx, y, dw, bodyH
        v.detailBox:setX(dx)
        v.detailBox:setY(y)
        v.detailBox:setWidth(dw)
    else
        gh = bodyH - rowHt - GAP
        local ry = y + gh + GAP
        if v.page == "detail" then
            ry = top + v.backBtn.height + GAP
            rowHt = wh - footer - ry
        end
        v.areaX, v.areaY, v.areaW, v.areaH = PAD, ry, inner, rowHt
        v.detailBox:setX(PAD)
        v.detailBox:setY(ry)
        v.detailBox:setWidth(inner)
        v.detailBox:setHeight(rowHt)
    end
    placeButtons(v)
    W.placeGrid(v, gx, y, gw, gh)
    v.grid:setVisible(list)
    v.detailDirty = true
    prepareEmpty(v)
    local F = v.UI.Focus
    if F and F.invalidate then F.invalidate(win) end
end

local function button(v, title, style, onClick)
    local b = v.UI.Button.new({ x = 0, y = 0, title = title, style = style, theme = v.theme, onClick = onClick })
    b:fitWidth()
    v.win:addChild(b)
    return b
end

function W.create(UI)
    local st = W.st
    local theme = UI.Theme.create({ variant = "dark" })
    theme.alpha = W.alpha or 1 -- 框架只拿它乘底色與邊框，文字、圖示不乘（Widgets/Window.lua:60-65）；這個 theme 只給工坊
    local font = UIFont.Small
    local tm = getTextManager()
    local fh = tm:getFontHeight(font)
    local s = fh / 16 -- 字級比例：門檻與尺寸乘它
    local pn = W.playerNum
    -- 用該玩家的畫面範圍，不用 getCore() 全螢幕（分割畫面；LuaManager.java:3925-3951）
    local sx, sy = getPlayerScreenLeft(pn), getPlayerScreenTop(pn)
    local sw, sh = getPlayerScreenWidth(pn), getPlayerScreenHeight(pn)
    -- 靠右、不越過畫面中央：角色在畫面中央；放置時視窗收起，但放置中可以從 Dock 再打開，那時不能蓋住要蓋的地方
    -- （1080p 實機用 0.62 時視窗從中央左邊開始，虛影整個被蓋住）。寬版要 760*s，半個畫面放不下就用中版。
    local want = math.max(math.floor(760 * s), math.floor(sw * 0.47))
    local half = math.floor(sw / 2) - 20
    if want > half then want = math.max(half, math.floor(560 * s)) end
    local w = math.max(math.floor(360 * s), math.min(sw - 40, want))
    local h = math.max(math.floor(320 * s), math.min(sh - 80, math.max(math.floor(420 * s), math.floor(sh * 0.7))))
    h = math.min(h, sh) -- 字級大、畫面矮時 320×縮放就超過畫面（W.layout 再看放不放得下）
    local v = { UI = UI, theme = theme, colors = theme.colors, font = font, fh = fh, s = s,
        tex = {}, texBase = {}, texN = 0, text = {}, textN = 0, dim = {}, dimN = 0, rot = {}, rotN = 0, mat = {}, subs = {}, ops = EMPTY,
        sumAt = 0 }
    v.iconH = math.floor(56 * s)
    v.tileH = 4 + v.iconH + 4 + 2 * fh + 2 + 6 -- 縮圖＋兩行名稱（W.drawTile）
    st.perRow = st.perRow or W.loadPerRow() -- 第一次開窗才讀檔
    local opts = { x = math.max(sx, sx + sw - w - 20), y = sy + 60, width = w, height = h,
        title = getText("IGUI_MBLD_Title"), icon = "house", theme = theme, resizable = true,
        minWidth = math.floor(360 * s), minHeight = math.min(math.floor(320 * s), sh),
        onResize = function() MinidoracatBuilder.Window.layout() end,
        onClose = function() MinidoracatBuilder.Window.onClosed() end }
    -- 疊在別的視窗上時看得清楚（SH/Client.lua:44-47）。opaque 時框架不乘 theme.alpha（Widgets/Window.lua:148-149），調淡時不給
    if UI.CAPABILITIES.opaqueWindow == true and (W.alpha or 1) >= 1 then opts.opaque = true end
    local win = UI.Window.new(opts)
    win.onEscape = function()
        if v.page then showPage(v, nil) else win:close() end
        return true
    end
    win.onFocusShoulder = function(_, delta)
        if not v.page then v.tabs:selectRelative(delta) end
    end
    win.onJoypadDirDown = function(self, data)
        local F = UI.Focus
        if v.mode == "narrow" and not v.page and v.selName and st.picked == v.selName and F.focused() == v.grid
            and F.focusControl(v.readBtn, true) then return end
        UI.Window.onJoypadDirDown(self, data)
    end
    win.onJoypadDown = W.onJoypadDown
    v.win = win
    W.v = v

    -- 狀態列先加：它的 prerender 是每幀的幫浦，要排在方格前面
    local status = ISPanel:new(PAD, 0, 100, fh + 4)
    status:initialise()
    status.background = false
    status.prerender = W.pump
    status.render = W.drawStatus
    win:addChild(status)
    v.status = status
    -- 說明列（W.layout 排、render 畫字）：只顯示、不收滑鼠
    local function noteBar(render)
        local p = ISPanel:new(PAD, 0, 100, fh + 4)
        p.wantMouseEvents = false
        p:initialise()
        p.background = false
        p.render = render
        p:setVisible(false)
        win:addChild(p)
        return p
    end
    v.roofNote = noteBar(W.drawRoofNote) -- 屋頂頁籤
    v.oldFavAsk = noteBar(W.drawOldFav) -- 最愛分類的詢問

    -- 條件鈕（換成、整套；排在搜尋前面：焦點順序照畫面由上而下）：chip 樣式選中狀態＋關閉圖示，按了關掉那個條件
    v.chip = UI.Button.new({ x = PAD, y = 0, title = "", icon = "close", style = "chip", active = true, theme = theme,
        tooltip = getText("IGUI_MBLD_Replace_ChipTip"), onClick = function() MinidoracatBuilder.Window.clearChip() end })
    v.chip:setVisible(false)
    win:addChild(v.chip)
    v.search = UI.TextField.new({ x = PAD, y = 0, width = 200, text = st.query, placeholder = getText("IGUI_MBLD_Search"),
        clearButton = true, theme = theme, onChange = function(_, t) MinidoracatBuilder.Window.onQuery(t) end })
    -- 吸管（W.startPick）：搜尋欄左邊的方形圖示鈕，先加（焦點順序由左而右）；手把不排（W.layout）
    local sh = v.search.height
    v.pickBtn = UI.Button.new({ x = PAD, y = 0, width = sh, height = sh, title = "", icon = "locate", theme = theme,
        tooltip = getText("IGUI_MBLD_Pick_Tip"), onClick = function() MinidoracatBuilder.Window.startPick() end })
    win:addChild(v.pickBtn)
    win:addChild(v.search)
    v.filtersBtn = UI.Button.new({ x = PAD, y = 0, width = sh, height = sh, title = "", icon = "sliders", theme = theme,
        tooltip = getText("IGUI_MBLD_Filters_View"), onClick = function() showPage(v, "filters") end })
    v.filtersBtn.fullTitle = getText("IGUI_MBLD_Filters_View")
    win:addChild(v.filtersBtn)
    v.backBtn = button(v, getText("IGUI_MBLD_Lib_Back"), nil, function() showPage(v, nil) end)
    v.source = UI.Dropdown.new({ x = 0, y = 0, width = 160, options = { { id = "all", label = getText("IGUI_MBLD_Source_All") } },
        selected = "all", maxRows = 12, theme = theme, target = v,
        onChange = function(_, id) MinidoracatBuilder.Window.setSource(id) end })
    win:addChild(v.source)
    v.only = UI.Checkbox.new({ x = 0, y = 0, label = getText("IGUI_MBLD_OnlyAffordable"), checked = st.only, theme = theme,
        tooltip = getText("IGUI_MBLD_OnlyAffordable_Tip"), onChange = function(_, c) MinidoracatBuilder.Window.setOnly(c) end })
    win:addChild(v.only)
    -- 材料篩選：寬度照最長的選項（沒給寬度＝自動），W.layout 只排位置
    local matOpts = {}
    for i, id in ipairs(W.MATERIALS) do matOpts[i] = { id = id, label = getText("IGUI_MBLD_Material_" .. id) } end
    v.material = UI.Dropdown.new({ x = 0, y = 0, options = matOpts, selected = st.material or "all", maxRows = 12,
        theme = theme, target = v, tooltip = getText("IGUI_MBLD_Material_Tip"),
        onChange = function(_, id) MinidoracatBuilder.Window.setMaterial(id) end })
    win:addChild(v.material)
    -- 一排幾格：拖動時每換一格就重排（W.setPerRow）；整列是一個焦點目標，左右鍵與手把十字鍵調整（Controls.lua:1313-1316）
    v.rowSlider = UI.SliderRow.new({ x = PAD, y = 0, width = math.floor(200 * s), label = getText("IGUI_MBLD_PerRow"),
        min = W.PER_ROW_MIN, max = W.PER_ROW_MAX, step = 1, value = st.perRow, theme = theme,
        format = function(n) return getText("IGUI_MBLD_PerRow_Value", tostring(math.floor(n + 0.5))) end,
        onChange = function(_, n) MinidoracatBuilder.Window.setPerRow(n) end })
    win:addChild(v.rowSlider)
    v.opacitySlider = UI.SliderRow.new({ x = PAD, y = 0, width = math.floor(200 * s), label = getText("IGUI_MBLD_Opacity"),
        min = W.OPACITY_MIN, max = W.OPACITY_MAX, step = W.OPACITY_STEP,
        value = W.opacityPct or math.floor((W.alpha or 1) * 100 + 0.5), tooltip = getText("IGUI_MBLD_Opacity_Tip"), theme = theme,
        format = function(n) return getText("IGUI_MBLD_Opacity_Value", tostring(math.floor(n + 0.5))) end,
        onChange = function(_, n) MinidoracatBuilder.Window.setOpacity(n) end })
    win:addChild(v.opacitySlider)
    -- 入口列（W.layout 排在材料篩選下面）：給了寬度建，setTitle 不會照標題重算寬度；先照標題量一次（w），窄的時候只放圖示
    local function entry(key, icon, fn, avail, ...)
        local style = ...
        local title = getText(key)
        local b = UI.Button.new({ x = 0, y = 0, width = 100, title = title, icon = icon, style = style, theme = theme,
            tooltip = getText(key .. "_Tip"), onClick = fn })
        b:fitWidth()
        win:addChild(b)
        return { btn = b, w = b.width, title = title, avail = avail }
    end
    local Wn = MinidoracatBuilder.Window
    v.entry = {
        entry("IGUI_MBLD_Entry_Plans", "document", function() Wn.openPlans() end,
            function() return B.PlanPanel ~= nil or B.PlanLibrary ~= nil end),
        -- 長方形游標只用滑鼠（Cursor.startArea 對手把回 nil），同吸管鈕手把不排
        entry("IGUI_MBLD_Entry_Area", "zone", function() Wn.startArea() end,
            function() return B.Area ~= nil and not W.usingPad() end),
        entry("IGUI_MBLD_Entry_Plan", "clipboardCheck", function() Wn.togglePlan() end,
            function() return B.PlanMode ~= nil end, "chip"),
        -- 框架 rev 28 才有 undo 圖示，舊框架照舊借 reload
        entry("IGUI_MBLD_Entry_Undo", (UI.API_REVISION or 0) >= 28 and "undo" or "reload",
            function() Wn.undoLast(Wn.playerNum) end, function() return true end),
    }
    local RV = B.RoofView
    if RV and RV.button then
        local title = getText("IGUI_MBLD_RoofView")
        -- 建造視窗分割畫面共用一個：點的時候才讀現在是哪位玩家（同 undo 鈕讀 Wn.playerNum）
        local rb = RV.button(UI, theme, function() return Wn.playerNum end, { width = 100, title = title, icon = "house" })
        rb:fitWidth()
        win:addChild(rb)
        v.roofViewBtn = rb
        v.entry[#v.entry + 1] = { btn = rb, w = rb.width, title = title, avail = function() return B.RoofView ~= nil end }
    end
    -- 靠右的常見問題（W.openFaq）與「管理」（只有能改沙盒的玩家看得到，Admin.canManage）：無框的 ghost 樣式，和左邊的入口分開。
    -- 框架沒有問號圖示，常見問題的圖示模式寫「?」
    local function right(key, tip, icon, fn, avail, short)
        local title = getText(key)
        local b = UI.Button.new({ x = 0, y = 0, width = 100, title = title, icon = icon, style = "ghost", theme = theme,
            tooltip = tip, onClick = fn })
        b:fitWidth()
        win:addChild(b)
        local rec = { btn = b, w = b.width, title = title, avail = avail, right = true, short = short }
        v.entry[#v.entry + 1] = rec
        return rec
    end
    v.faqBtn = right("IGUI_MBLD_Faq", getText("IGUI_MBLD_Faq"), nil, function() MinidoracatBuilder.Window.openFaq() end,
        function() return true end, "?").btn
    v.faqBtn.fullTitle = getText("IGUI_MBLD_Faq") -- 圖示模式標題是「?」：框架焦點說明不讀有標題鈕的提示，讀 fullTitle
    v.adminEntry = right("IGUI_MBLD_Admin_Button", getText("IGUI_MBLD_Admin_ButtonTip"), "settings", function() MinidoracatBuilder.Window.openAdmin() end,
        function()
            local A = B.Admin
            return A ~= nil and A.available() and A.canManage()
        end, nil)
    v.adminBtn = v.adminEntry.btn
    v.planBtn, v.undoBtn = v.entry[3].btn, v.entry[4].btn
    v.undoBtn:setEnabled(false)
    v.undoOn, v.planOn = false, false
    local tabItems = {}
    for i, id in ipairs(W.TABS) do tabItems[i] = { id = id, label = getText("IGUI_MBLD_Tab_" .. id) } end
    -- 視窗裡第一個 Tabs：手把 LB／RB 切它（Widgets/Window.lua:315-325）
    v.tabs = UI.Tabs.new({ x = PAD, y = 0, items = tabItems, selected = st.tab, theme = theme, target = v,
        onSelect = function(_, id) MinidoracatBuilder.Window.onTab(v, id) end })
    win:addChild(v.tabs)
    win.minWidth = math.max(win.minWidth, math.min(v.tabs.width + 2 * PAD, sw - 40))
    v.tabMenu = UI.Dropdown.new({ x = PAD, y = 0, width = 160, options = tabItems, selected = st.tab, maxRows = #tabItems,
        theme = theme, tooltip = getText("IGUI_MBLD_Category"), onChange = function(_, id) v.tabs:setSelected(id) end })
    win:addChild(v.tabMenu)
    v.cat = UI.Dropdown.new({ x = 0, y = 0, width = 160, options = { { id = "all", label = getText("IGUI_MBLD_Cat_All") } },
        selected = "all", maxRows = 12, theme = theme, target = v,
        onChange = function(_, id) MinidoracatBuilder.Window.setCat(id) end })
    win:addChild(v.cat)
    v.oldFavYes = button(v, getText("IGUI_MBLD_Fav_OldYes"), "primary", function() MinidoracatBuilder.Window.answerOldFav(true) end)
    v.oldFavNo = button(v, getText("IGUI_MBLD_Fav_OldNo"), nil, function() MinidoracatBuilder.Window.answerOldFav(false) end)
    v.navBox = UI.ScrollPanel.new({ x = PAD, y = 0, width = 180, height = 200, theme = theme })
    win:addChild(v.navBox)
    v.nav = UI.NavList.new({ x = 0, y = 0, width = v.navBox:contentWidth(), groups = {}, theme = theme, target = v,
        onSelect = function(_, id) MinidoracatBuilder.Window.setCat(id) end })
    v.navBox:addChild(v.nav)
    v.clearBtn = button(v, getText("IGUI_MBLD_ClearSearch"), nil, function() MinidoracatBuilder.Window.clearSearch() end)
    v.clearBtn:setVisible(false)
    -- 詳情放在捲動容器裡（使用者 2026-10-30 選：預設大小畫不下燈的說明時捲動看）：面板高＝內容高（prepareDetail 設），
    -- 容器照子元件下緣量捲動範圍、裁掉可視區外（框架 ScrollPanel §3.18）。裡面沒有焦點目標時，框架把容器本身當
    -- kind="scroll" 目標（方向鍵、PgUp／PgDn 捲）；有「放了東西時」鈕時焦點落在鈕上，方向鍵不逐行捲，
    -- PgUp／PgDn 與手把右搖桿照常（Focus.lua:1415-1437）
    v.detailBox = UI.ScrollPanel.new({ x = 0, y = 0, width = 100, height = 100, theme = theme })
    win:addChild(v.detailBox)
    local detail = ISPanel:new(0, 0, 100, 100)
    detail:initialise()
    detail.background = false
    -- prerender：引擎先 prerender、再畫子元件、最後才 render（UIElement.java render）；掛 render 時大圖蓋過「放了東西時」
    detail.prerender = W.drawDetail
    v.detailBox:addChild(detail)
    v.detail = detail
    -- 「放了東西時」（W.toggleFull）：詳情大圖右下角，chip 畫得出開著的狀態；找得到疊圖才出現（detailFull 排位置）
    v.fullBtn = UI.Button.new({ x = 0, y = 0, title = getText("IGUI_MBLD_Detail_Full"), style = "chip", theme = theme,
        tooltip = getText("IGUI_MBLD_Detail_Full_Tip"), onClick = function() MinidoracatBuilder.Window.toggleFull() end })
    v.fullBtn:fitWidth()
    v.fullBtn:setVisible(false)
    detail:addChild(v.fullBtn)
    -- 「整套」（W.openSet）：寬、中版在最愛、建造上面一列，窄版是最愛左邊的圖示鈕；標題、提示、能不能按照選著的項目
    -- （prepareDetail）。給了寬度，setTitle 不會照標題重算寬度
    v.setBtn = UI.Button.new({ x = 0, y = 0, width = 100, title = getText("IGUI_MBLD_Set"), icon = "layers", theme = theme,
        tooltip = getText("IGUI_MBLD_Set_Tip"), onClick = function() MinidoracatBuilder.Window.openSet() end })
    v.setBtn:setEnabled(false)
    -- 「同格放置」與「放到檯面上」（W.toggleOverlap）：chip 樣式畫得出開著的狀態；先照標題量一次寬度，之後寬度由 W.layout 給
    v.overTitle = getText("IGUI_MBLD_Overlap")
    v.overBtn = UI.Button.new({ x = 0, y = 0, width = 100, title = v.overTitle, icon = "copy", style = "chip", theme = theme,
        onClick = function() MinidoracatBuilder.Window.toggleOverlap(true) end })
    v.overBtn:fitWidth()
    v.overW = v.overBtn.width
    v.overBtn:setEnabled(false)
    v.onTopTitle = getText("IGUI_MBLD_OnTop")
    v.onTopBtn = UI.Button.new({ x = 0, y = 0, width = 100, title = v.onTopTitle, icon = "eject", style = "chip", theme = theme,
        onClick = function() MinidoracatBuilder.Window.toggleOverlap(2) end })
    v.onTopBtn:fitWidth()
    v.onTopW = v.onTopBtn.width
    v.onTopBtn:setEnabled(false)
    win:addChild(v.overBtn)
    win:addChild(v.onTopBtn)
    win:addChild(v.setBtn)
    -- 「屋頂助手」（W.openRoof）：選著屋頂時取代整套鈕（同一格、焦點順序也在同一處），認得出整套才能按（prepareDetail）
    v.roofBtn = UI.Button.new({ x = 0, y = 0, width = 100, title = getText("IGUI_MBLD_Entry_Roof"), icon = "house",
        theme = theme, tooltip = getText("IGUI_MBLD_Entry_Roof_Tip"),
        onClick = function() MinidoracatBuilder.Window.openRoof() end })
    v.roofBtn:setVisible(false)
    win:addChild(v.roofBtn)
    v.readBtn = UI.Button.new({ x = 0, y = 0, title = getText("IGUI_MBLD_Detail_Open"), icon = "document", theme = theme,
        onClick = function() if v.selName then showPage(v, "detail") end end })
    v.readBtn.fullTitle = getText("IGUI_MBLD_Detail_Open")
    v.readBtn:fitWidth()
    v.readW = v.readBtn.width
    v.readBtn:setEnabled(false)
    win:addChild(v.readBtn)
    -- 最愛按鈕寬度照兩種標題較長的那個（窄版要固定寬）
    v.favBtn = button(v, getText("IGUI_MBLD_Fav_Remove"), nil, function() MinidoracatBuilder.Window.toggleFavorite() end)
    local favW = v.favBtn.width
    v.favBtn:setTitle(getText("IGUI_MBLD_Fav_Add"))
    v.favBtn:fitWidth()
    v.favW = math.max(favW, v.favBtn.width)
    -- 建造鈕寬度照兩種標題較長的那個（選著認得出整套的屋頂時寫「建造（逐片）」，prepareDetail）
    v.buildBtn = button(v, getText("IGUI_MBLD_Build_Each"), "primary", function() MinidoracatBuilder.Window.build() end)
    local buildW = v.buildBtn.width
    v.buildBtn:setTitle(getText("IGUI_MBLD_Build"))
    v.buildBtn:fitWidth()
    v.buildW = math.max(buildW, v.buildBtn.width)
    v.padHint = getText("IGUI_MBLD_PadHint")
    v.padHintW = tm:MeasureStringX(font, v.padHint)
    v.padRead, v.padDetail = getText("IGUI_MBLD_PadRead"), getText("IGUI_MBLD_PadDetail")
    v.padReadW, v.padDetailW = tm:MeasureStringX(font, v.padRead), tm:MeasureStringX(font, v.padDetail)
    -- 狀態列圖例（W.drawStatus）：方格右上 ⚠ 與鎖頭的意思，字與寬量一次
    v.legWarn, v.legLock = getText("IGUI_MBLD_Status_LegendWarn"), getText("IGUI_MBLD_Status_LegendLock")
    v.legWarnW, v.legLockW = tm:MeasureStringX(font, v.legWarn), tm:MeasureStringX(font, v.legLock)
    v.badge = getText("IGUI_MBLD_Recipe_Badge") -- 方格裡配方項目左下角的標記（W.drawTile 每幀只讀這兩個）
    v.badgeW = tm:MeasureStringX(font, v.badge) + 6
    v.wellBadge = getText("IGUI_MBLD_Well_Badge") -- 有限水開著時水井、水泵同一處的標記
    v.badgeFit = {} -- 標記 → 窄卡片截過的字（換字型時跟著重建）
    v.wellBadgeW = tm:MeasureStringX(font, v.wellBadge) + 6
    -- 詳情的管理員快捷鈕：W.layout 只在管理員的寬、中版排出來（Admin.lua）。用有框的預設樣式（ghost 沒有框，看起來像說明
    -- 文字）；不 setTitle，W.layout 給的寬度不會被重算
    v.qTileset = button(v, getText("IGUI_MBLD_Admin_DisableTileset"), nil,
        function() MinidoracatBuilder.Window.quickDisable("tileset") end)
    v.qSource = button(v, getText("IGUI_MBLD_Admin_DisableSource"), nil,
        function() MinidoracatBuilder.Window.quickDisable("source") end)
    v.qTW, v.qSW = v.qTileset.width, v.qSource.width

    win:addToUIManager()
    if ISLayoutManager and ISLayoutManager.RegisterWindow then -- addToUIManager 之後（QU/Window.lua:240-243）
        pcall(ISLayoutManager.RegisterWindow, "MinidoracatBuilderWindow", UI.Window, win)
    end
    -- 開窗的寬度也要放得下頁籤：minWidth 只擋玩家拉窄，算出來的寬度（或上次存的）可能更窄（1366 寬時 EN 頁籤要 750 px）
    if win.width < win.minWidth then
        local nw = math.min(sw - 40, win.minWidth)
        win:setX(math.max(sx, sx + sw - nw - 20))
        win:setWidth(nw)
    end
    W.layout()
    -- 通知欄（右上）別蓋住視窗右上的「只看能蓋的」：開著時把通知往下推（框架 rev 12 Toast.setAvoid；同 owner 重登記＝取代）
    local caps, T = UI.CAPABILITIES, UI.Toast
    if caps and caps.toastAvoid and T and T.setAvoid then T.setAvoid("MinidoracatBuilder.Window", W.toastAvoid) end
    v.catState = B.Catalog and B.Catalog.state or "ready"
    v.catAt = getTimestampMs()
    W.restartReplace(v) -- 框架換版重建視窗時，留著的換成條件重算
    W.refreshTabs(v)
    W.refreshCatalog(v)
    W.refreshKeyTips(v)
    return v
end

-- Toast.setAvoid 的範圍：視窗開著回它的 x, y, w, h，關著回 nil（每幀可能叫好幾次，不配置）
function W.toastAvoid()
    local win = W.v and W.v.win
    if not (win and win:getIsVisible()) then return nil end
    return win:getX(), win:getY(), win.width, win.height
end

-- 建到一半出錯：收掉半成品，下次重建
local function discard()
    local v = W.v
    W.v = nil
    if v and v.win then
        pcall(function()
            v.win:setVisible(false)
            v.win:removeFromUIManager()
        end)
    end
end

function W.visible()
    return W.v ~= nil and W.v.win:getIsVisible()
end

function W.open(playerNum)
    local UI = W.ui()
    if UI == nil then
        notify(getText("IGUI_MBLD_NeedFramework"))
        return false
    end
    W.playerNum = playerNum or 0
    -- 選項「用到時才整理」：第一次開窗才開始整理；在 W.create 前叫，視窗記下的狀態一開始就是 running
    if B.Catalog then B.Catalog.need() end
    Favorites.ensure()
    W.st.recent = Recent.list() -- 第一次開窗才讀 recent.txt
    local v = W.v
    if v == nil or v.UI ~= UI then
        discard()
        local ok, err = pcall(W.create, UI)
        if not ok then
            print(LOG .. "window build failed: " .. tostring(err))
            discard()
            return false
        end
        v = W.v
    end
    v.hiddenForBuild = false
    W.plansClosed = nil
    v.sumAt = 0 -- 下一幀就重算材料
    W.resetPick(v) -- 關了又開：第一下只是選取
    W.syncSettings(v)
    W.refreshKeyTips(v)
    v.win:setVisible(true) -- 框架 Window：Focus.onFocus＋takeJoypad（Widgets/Window.lua:336-348）
    v.win:bringToTop()
    return true
end

function W.close()
    local v = W.v
    if not v then return end
    v.hiddenForBuild = false
    if v.win:getIsVisible() then v.win:close() end
end

function W.toggle(playerNum)
    if W.visible() then W.close() else W.open(playerNum) end
end

function W.onClosed()
    local v = W.v
    if v then
        if v.opacityDirty then
            v.opacityDirty = nil
            saveModOptions()
        end
        v.UI.Dropdown.close(v.win) -- 只關這個視窗的下拉（ARCH §3.17）
        if v.page then
            v.page = nil
            v.detailBox:setYScroll(0)
            W.layout()
        end
    end
end

-- ===== 入口：Dock、按鍵、ModOptions =====

W.showDock = W.showDock ~= false

local function tick(o, id)
    local t = o:getOption(id)
    return t == nil or t:getValue() ~= false
end

local LEGACY_OPACITY = { [1] = 100, [2] = 75, [3] = 50 }

local function clampOpacity(v)
    v = tonumber(v)
    if not v or v ~= v then return W.OPACITY_DEFAULT end
    return math.max(W.OPACITY_MIN, math.min(W.OPACITY_MAX, math.floor(v + 0.5)))
end

-- 原版選項檔 Zomboid/Lua/ModOptions.ini 的讀取器。42.23 原版改用 GameFile.MOD_OPTIONS 讀寫這個主檔（PZAPI/ModOptions.lua），
-- getFileReader 卻會先讀本 MOD 自己的 mod_storage 裡同名的私檔（ModStorage.java:140-152），所以改讀 GameFile
local function modOptionsReader()
    local ok, list = pcall(function() return GameFile.MOD_OPTIONS:lines() end)
    if not (ok and list) then return nil end
    local i = -1
    return { readLine = function()
        i = i + 1
        if i < list:size() then return list:get(i) end
    end, close = function() end }
end

-- 建選項前讀 ModOptions.ini 舊的 combobox 行並換算百分比：在主選單直接按套用也不會把舊設定寫回 100
function W.migrateOpacityIni()
    local pct = W.OPACITY_DEFAULT
    local reader = modOptionsReader()
    if not reader then return pct end
    local readOk = pcall(function()
        while true do
            local line = reader:readLine()
            if line == nil then break end
            local t = {}
            for s in string.gmatch(line, "[^|]+") do t[#t + 1] = s end
            if t[2] == "MinidoracatBuilderFor42" and t[3] == "WindowOpacity" then
                if t[1] == "combobox" then
                    local mapped = LEGACY_OPACITY[tonumber(trim(t[4]))]
                    if mapped then pct = mapped end
                    W.iniLegacy = mapped -- readOptions 見到同一行讀進的 selected 不再套一次
                elseif t[1] == "slider" then
                    local num = tonumber(trim(t[4]))
                    if num then pct = clampOpacity(num) end
                end
            end
        end
    end)
    pcall(function() reader:close() end)
    if not readOk then return W.OPACITY_DEFAULT end
    return pct
end

-- 主視窗按鈕的快捷鍵提示：開窗、建窗與選項頁按套用後刷新（屋頂顯示鈕沒有自己的鍵，只刷新說明）
function W.refreshKeyTips(v)
    if not v then return end
    local K = B.Keys
    if not (K and K.tip) then return end
    if v.pickBtn then v.pickBtn:setTooltip(K.tip(getText("IGUI_MBLD_Pick_Tip"), W.BIND_PICK)) end
    if v.overBtn then
        v.overBtn:setTooltip(v.overOffTip or K.tip(getText("IGUI_MBLD_Overlap_Tip", tostring(B.Place.maxPerSquare())), W.BIND_OVERLAP))
    end
    if v.onTopBtn then
        v.onTopBtn:setTooltip(v.overOffTip or K.tip(getText("IGUI_MBLD_OnTop_Tip"), W.BIND_ONTOP))
    end
    if v.undoBtn then v.undoBtn:setTooltip(K.tip(getText("IGUI_MBLD_Entry_Undo_Tip"), W.BIND_UNDO)) end
    -- 從這顆鈕開的屋頂顯示小窗開著時提示收著（RoofView buildPanel，蓋住第一個選項），關窗時 RoofView 自己設回
    local RV = B.RoofView
    if v.roofViewBtn and RV and not (RV.panel and RV.panel.anchor == v.roofViewBtn) then
        v.roofViewBtn:setTooltip(RV.tip())
    end
end

function W.readOptions()
    if not W.options then return end
    W.showDock = tick(W.options, "ShowDock")
    local op = W.options:getOption("WindowOpacity")
    if op then
        -- ModOptions.ini 還留著舊版 combobox 行時，ModOptions.load 會把序號寫進 selected（PZAPI/ModOptions.lua:320）：換算並清掉。
        -- 和建選項時讀到的是同一行（W.iniLegacy）就只清掉：起始值已經換算過，再套會蓋掉玩家在主選單選項頁剛改的值。
        -- 框架備份只還原同型別的行（MinidoracatUI ModOptionsBackup.lua:99），不會還原舊 combobox 行
        if op.selected ~= nil then
            local legacy = LEGACY_OPACITY[tonumber(op.selected)]
            op.selected = nil
            if legacy and legacy ~= W.iniLegacy then
                if op.setValue then op:setValue(legacy) else op.value = legacy end
            end
        end
        W.opacityPct = clampOpacity(op:getValue())
    else
        W.opacityPct = W.OPACITY_DEFAULT
    end
    W.alpha = W.opacityPct / 100
    local R = B.RoofShow if R then R.sync() end
end

function W.applyOptions()
    W.readOptions()
    local UI = W.ui({ "dock" })
    if UI and UI.Dock then UI.Dock.refresh() end
    if B.RoofView and B.RoofView.refresh then B.RoofView.refresh() end
    -- 框架每幀讀這兩個欄位（Widgets/Window.lua:63,148）：視窗開著也當場換
    local v, a = W.v, W.alpha or 1
    if v then
        v.theme.alpha = a
        v.win.opaque = a >= 1 and v.UI.CAPABILITIES.opaqueWindow == true
        if v.opacitySlider and v.opacitySlider.setValue then
            v.opacitySlider:setValue(W.opacityPct or clampOpacity(a * 100), true)
        end
        W.refreshKeyTips(v)
    end
end

-- 主視窗不透明度滑桿：夾限、寫進 ModOptions 並立即套用；拖曳中先記髒旗標、放開滑桿才存 ModOptions.ini
function W.setOpacity(pct)
    pct = clampOpacity(pct)
    local op = W.options and W.options:getOption("WindowOpacity")
    if op then
        op.selected = nil
        if op.setValue then op:setValue(pct) else op.value = pct end
    else
        W.opacityPct = pct
        W.alpha = pct / 100
    end
    local v = W.v
    local dragging = v and v.opacitySlider and v.opacitySlider._slider and v.opacitySlider._slider._drag == true
    if dragging then
        v.opacityDirty = true
    else
        if v then v.opacityDirty = nil end
        saveModOptions()
    end
    W.applyOptions()
    return pct
end

-- Dock 回呼每幀被 pcall：只讀快取，不配置（UI ARCH §3.16）。入口圖照家族定案用彩色「遊戲物品風」（UI ARCH 第 1004 行；
-- 使用者 2026-10-29 選鎚子＋手鋸，生成紀錄在 MinidoracatUIFor42 scripts/dock/dock-icons-source.json）；讀不到圖時 Dock 改畫 iconKey
W.dockSpec = {
    id = "builder",
    order = 80,
    icon = "media/ui/MinidoracatBuilder/dock_build.png",
    iconKey = "house",
    bind = W.BIND,
    label = function() return MinidoracatBuilder.Window.dockLabel end,
    onClick = function() MinidoracatBuilder.Window.toggle(0) end,
    isAvailable = function() return MinidoracatBuilder.Window.showDock end,
}

function W.registerDock()
    W.dockLabel = getText("IGUI_MBLD_Title")
    local UI = W.ui({ "dock" })
    W.docked = UI ~= nil and UI.Dock ~= nil and UI.Dock.register(W.dockSpec) == true
    return W.docked
end

-- 預設不綁：家族主鍵盤沒有四項全過的空單鍵（FD repos.md:66；QU/Entry.lua:96-101 同法）
function W.initBinds()
    if keyBinding == nil then return end
    table.insert(keyBinding, { value = "[MinidoracatBuilder]" })
    table.insert(keyBinding, { value = W.BIND, key = (Keyboard and Keyboard.KEY_NONE) or 0 })
    -- 換層（屋頂、地板的游標；Cursor.rotateKey 讀）：筆電沒有 PgUp／PgDn 的玩家可以改
    table.insert(keyBinding, { value = "MinidoracatBuilder_LayerUp", key = Keyboard and Keyboard.KEY_PRIOR or 0 })
    table.insert(keyBinding, { value = "MinidoracatBuilder_LayerDown", key = Keyboard and Keyboard.KEY_NEXT or 0 })
    -- 放置中的四個鍵：單鍵都被原版或家族占了（同上），預設用組合鍵。原版綁 Z、O、N 的是不帶修飾鍵的那一項，同一個鍵另有
    -- 帶修飾鍵的綁定而且按的正好是它時，原版那一項不算按到（Core.invalidBindingShiftCtrl，Core.java:2366-2401）；欄位 shift、
    -- ctrl 由按鍵設定頁讀進去（MainOptions.lua:3478-3479）
    if Keyboard then
        table.insert(keyBinding, { value = W.BIND_PICK, key = Keyboard.KEY_Z, shift = true })
        table.insert(keyBinding, { value = W.BIND_OVERLAP, key = Keyboard.KEY_O, shift = true })
    end
    table.insert(keyBinding, { value = W.BIND_ONTOP, key = (Keyboard and Keyboard.KEY_NONE) or 0 })
    if Keyboard then
        table.insert(keyBinding, { value = W.BIND_NEXT, key = Keyboard.KEY_N, shift = true })
        table.insert(keyBinding, { value = W.BIND_UNDO, key = Keyboard.KEY_Z, ctrl = true })
    end
    -- 切換「不拿建造工具也顯示同層屋頂」（RoofShow.toggle）：預設不綁
    table.insert(keyBinding, { value = W.BIND_SHOW_ROOFS, key = (Keyboard and Keyboard.KEY_NONE) or 0 })
end

function W.onKeyPressed(key)
    if key == nil or key == 0 then return end
    local core = getCore()
    -- isKey 連修飾鍵、替代鍵一起比；沒綁時回 false（Core.java:2405-2408）。主選單、載入中也收得到按鍵（1.0.0 回報），那時
    -- 沒有玩家：不開視窗（材料、技能、佇列都照 getSpecificPlayer(W.playerNum) 算）
    if core:isKey(W.BIND, key) and getSpecificPlayer(0) then W.toggle(0) end
    if core:isKey(W.BIND_SHOW_ROOFS, key) and getSpecificPlayer(0) then B.RoofShow.toggle(0) end
    -- 放置中的鍵只給玩家 0（鍵盤滑鼠；分割畫面的其他玩家用手把）。吸管鍵是按住的，由 Cursor:isValid 讀
    if not placing(0) then return end
    if core:isKey(W.BIND_OVERLAP, key) then
        W.toggleCursorOverlap(0, true)
    elseif core:isKey(W.BIND_ONTOP, key) then
        W.toggleCursorOverlap(0, 2)
    elseif core:isKey(W.BIND_NEXT, key) then
        W.nextRecent(0)
    elseif core:isKey(W.BIND_UNDO, key) then
        -- 預設和規劃的「上一步」同一組 Ctrl+Z（PlanMode.initBinds）：規劃開著時交給它，不拆真的東西
        local M = B.PlanMode
        if not (M and M.planning and M.planning()) then W.undoLast(0) end
    end
end

if first then
    if PZAPI and PZAPI.ModOptions then
        local o = PZAPI.ModOptions:create("MinidoracatBuilderFor42", "UI_MinidoracatBuilder_Options")
        o:addTickBox("ShowDock", "UI_MinidoracatBuilder_ShowDock", true, "UI_MinidoracatBuilder_ShowDock_tooltip")
        o:addTickBox("ShowRoofs", "UI_MinidoracatBuilder_ShowRoofs", false, "UI_MinidoracatBuilder_ShowRoofs_tooltip")
        o:addTickBox("ShowRoofsAlways", "UI_MinidoracatBuilder_ShowRoofsAlways", false, "UI_MinidoracatBuilder_ShowRoofsAlways_tooltip")
        -- 樓上的屋頂（UpperRoofs.MODES）：項目順序就是存檔裡的序號，只往後加
        local ur = o:addComboBox("UpperRoofs", "UI_MinidoracatBuilder_UpperRoofs")
        ur:addItem("UI_MinidoracatBuilder_UpperRoofs_Off", false)
        ur:addItem("UI_MinidoracatBuilder_UpperRoofs_Ghost", true)
        ur:addItem("UI_MinidoracatBuilder_UpperRoofs_Real", false)
        o:addDescription("UI_MinidoracatBuilder_UpperRoofs_tooltip")
        o:addSlider("WindowOpacity", "UI_MinidoracatBuilder_Opacity",
            W.OPACITY_MIN, W.OPACITY_MAX, W.OPACITY_STEP, W.migrateOpacityIni(), nil)
        -- 原版選項頁的滑桿不顯示 tooltip（MainOptions.lua:3019-3044），說明改寫在下面；
        -- 說明沒有 id、getValue，存檔與備份都跳過（PZAPI/ModOptions.lua:263；MinidoracatUI ModOptionsBackup.lua:133,180）
        o:addDescription("UI_MinidoracatBuilder_Opacity_tooltip")
        -- 進遊戲不整理目錄，介面第一次要用才開始（Catalog.boot 在 OnGameStart 直接讀這個值；Catalog.need）。
        -- 排最後、在 ModOptionsBackup.protect 之前（備份才收得到）
        o:addTickBox("LazyCatalog", "UI_MinidoracatBuilder_LazyCatalog", false, nil)
        o:addDescription("UI_MinidoracatBuilder_LazyCatalog_tooltip")
        o.apply = function() MinidoracatBuilder.Window.applyOptions() end
        W.options = o
        -- 框架 rev 23 備份：載入時、原版讀設定之前呼叫（UI AGENTS 契約 7；QU/Entry.lua:59-66）
        local UI = W.ui({ "modOptionsBackup" })
        if UI and UI.ModOptionsBackup then UI.ModOptionsBackup.protect(o) end
    end
    -- 框架 rev 24 更新概要：玩家更新後第一次進遊戲，右上角跳這版的重點（UI AGENTS 契約 8）。release_train.py ready 用
    -- regex 讀這段：四欄寫字面字串、一欄一行；這版寫了新概要才把 since 改成本版（家族 conventions.md「遊戲內更新概要」）
    local news = W.ui({ "whatsNew" })
    if news and news.WhatsNew then
        news.WhatsNew.register({
            modId = "MinidoracatBuilderFor42",
            since = "1.22.2",
            name = "UI_MinidoracatBuilder_Options",
            text = "IGUI_MBLD_WhatsNew",
        })
    end
    Events.OnGameBoot.Add(function() MinidoracatBuilder.Window.initBinds() end)
    Events.OnKeyPressed.Add(function(key) MinidoracatBuilder.Window.onKeyPressed(key) end)
    Events.OnGameStart.Add(function()
        MinidoracatBuilder.Window.readOptions()
        MinidoracatBuilder.Window.registerDock()
    end)
end

return W
