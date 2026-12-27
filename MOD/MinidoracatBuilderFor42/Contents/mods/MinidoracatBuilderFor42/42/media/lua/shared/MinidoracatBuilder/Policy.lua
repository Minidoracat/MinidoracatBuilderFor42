-- 誰能蓋（分級）與逐項覆寫（沙盒 AdminKinds／AdminSources／AdminTilesets／OpenTilesets／NewTilesets／Items）。兩端共用：
-- 客戶端顯示，伺服器在 Entry.resolve、Check.item 照當下的沙盒重算。
--
-- Items：一項一筆、以「;」分隔；一筆用「|」分欄，第一欄是圖名，後面每欄自己認得出是哪一種、順序不拘、可省：
--   給誰：open（所有人）／admin（只給管理員）／off（關）
--   技能：技能ID:等級（例 Woodwork:6，0–10）
--   材料：物品:數量，多種用「+」連（例 Base.Plank:3+Base.Nails:2，數量 1–100，最多 6 種）；物品後面加「-use」是照次數收
--     （例 Base.Wire-use:3＝鐵絲 3 次；能這樣寫的見 Cost.per）
-- 例：fixtures_railings_01_24|Woodwork:6|Base.Plank:3+Base.Nails:2;  只改分級：walls_exterior_house_01_0|admin;
-- 壞的一筆整筆略過、記一行 log，不丟錯；只有材料壞了（物品沒載入、數量、種類數、下限）的只丟材料、給誰與技能照舊
-- （build 的 live）；技能壞了（技能 MOD 移除、等級超界）而且寫了 admin／off 的只丟技能，那張圖照樣不開放。同一張圖寫
-- 兩次，後面的贏；但救回的那筆不蓋過合法的那筆，只有它的 admin／off 照樣算（取較嚴的）。
--
-- 優先序：任何一層「關」就是關（Entry.resolve 回 DISABLED，管理員也不能蓋）；否則單張寫了給誰照單張；再否則取種類、
-- 來源、圖塊組三者最嚴的（圖塊組不在 AdminTilesets／OpenTilesets 就照 NewTilesets）。
--
-- 管理頁用：Policy.parse（字串 → 表）、Policy.encode（表 → 字串）、Policy.read＋Policy.validate（驗一筆）、
-- Policy.remaining（還剩幾個位元組）。
require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Cost"

MinidoracatBuilder = MinidoracatBuilder or {}
local Policy = MinidoracatBuilder.Policy or {}
MinidoracatBuilder.Policy = Policy
local Entry, Cost, Rules = MinidoracatBuilder.Entry, MinidoracatBuilder.Cost, MinidoracatBuilder.Rules

Policy.MAX = 32000 -- Items 一欄的上限（位元組）：典型一筆約 60 位元組，放得下約 500 筆
Policy.MAX_ITEMS, Policy.MAX_COUNT, Policy.MAX_LEVEL = 6, 100, 10
Policy.WHO = { open = true, admin = true, off = true }

local LOG = "[MinidoracatBuilderFor42] Items: "
local adminKinds, adminSources, adminTilesets, openTilesets =
    Entry.setCache(), Entry.setCache(), Entry.setCache(), Entry.setCache()

local function trim(s) return (s:match("^%s*(.-)%s*$")) end

-- 一筆字串（不含結尾的「;」）→ rec＝{ name, who, perk, level, items＝{ [fullType]＝數量 }, n＝材料種數,
-- byUse＝{ [fullType]＝true }：數量是次數的那幾種（沒有就 nil） }，或 nil, "FORMAT"。只看寫法，值合不合法由 Policy.validate 驗；
-- 同一種寫了好幾次的後面幾次記在 rec.dups（{ { fullType, 數量, 是不是次數 }… }），也留給 validate：只丟材料，給誰照舊
function Policy.read(part)
    local fields = {}
    for f in (part .. "|"):gmatch("([^|]*)|") do fields[#fields + 1] = trim(f) end
    local rec = { name = fields[1] }
    if not rec.name or rec.name == "" or rec.name:find("%s") then return nil, "FORMAT" end
    for i = 2, #fields do
        local f = fields[i]
        if Policy.WHO[f] then
            if rec.who then return nil, "FORMAT" end
            rec.who = f
        elseif f:find(".", 1, true) then
            if rec.items then return nil, "FORMAT" end
            rec.items, rec.n = {}, 0
            local uses = false -- 這一欄有沒有照次數收的
            for m in (f .. "+"):gmatch("([^+]*)%+") do
                local ft, cnt = m:match("^%s*([%w_%-]+%.[%w_%-]+)%s*:%s*(%d+)%s*$")
                if not ft then return nil, "FORMAT" end
                local base = ft:match("^(.+%..+)%-use$")
                if base and Cost.itemOf(ft) then base = nil end -- 別的 MOD 真有一種物品叫這個名字：照件收（舊設定的意思）
                ft = base or ft
                uses = uses or base ~= nil
                rec.n = rec.n + 1
                if rec.items[ft] then
                    rec.dups = rec.dups or {}
                    rec.dups[#rec.dups + 1] = { ft, tonumber(cnt), base ~= nil }
                else
                    rec.items[ft] = tonumber(cnt)
                    if base then
                        rec.byUse = rec.byUse or {}
                        rec.byUse[ft] = true
                    end
                end
            end
            if rec.dups and not uses then return nil, "FORMAT" end -- 沒有照次數收的舊寫法照舊整筆壞
        else
            local perk, lv = f:match("^(%a+):(%d+)$")
            if not perk or rec.perk then return nil, "FORMAT" end
            rec.perk, rec.level = perk, tonumber(lv)
        end
    end
    return rec
end

-- 能寫的技能：原版技能頁列的那些（Admin 的技能下拉同一份）。父類別是 None 的是分類（Crafting、Combat…），不能升級、
-- 等級永遠 0，不算（ISCharacterInfo.lua:268-272）
function Policy.perkOk(id)
    local p = Perks.FromString(id) -- 認不得的 ID 回 Perks.MAX（PerkFactory.Perks.FromString）
    return p ~= nil and p ~= Perks.MAX and p ~= Perks.None and p:getParent() ~= Perks.None
end

-- 驗一筆（Policy.read 的結果）。合法回 true，並在 rec 填上 kind、cells（目錄那一張的格數）、floor（下限）；
-- 不合法回 false, 原因碼, 細節：NAME 圖名不存在、不是能蓋的種類或不是自己一個項目（多格的其他格、樓梯／整組門／坡道的
-- 其他片：覆寫照放的那張與請求的那張查，寫在這些片上不會生效）、WHO、PERK 不是有效技能、LEVEL 不在 0–10、
-- TOO_MANY 材料超過 6 種、DUP 同一種寫了好幾次、ITEM 物品不存在（細節＝fullType）、COUNT 數量不在 1–100、USES 這種不能照次數
-- 收、FLOOR 低於倍率 0 也照收的（細節＝fullType：要寫、而且至少 Policy.floorOf 那麼多件；照次數收的不算）。TOO_MANY 起
-- 是材料壞了：現行設定只丟材料（build 的 live）
function Policy.validate(rec)
    local spr = rec.name ~= Entry.DIG_FILL and Entry.sprite(rec.name)
    local kind = spr and Entry.standalone(spr, rec.name)
    if not kind then return false, "NAME" end
    if rec.who ~= nil and not Policy.WHO[rec.who] then return false, "WHO" end
    if rec.perk ~= nil and not Policy.perkOk(rec.perk) then return false, "PERK", rec.perk end
    local lv = rec.level
    if rec.perk ~= nil and not (type(lv) == "number" and lv % 1 == 0 and lv >= 0 and lv <= Policy.MAX_LEVEL) then
        return false, "LEVEL"
    end
    local sprites = {}
    for j, o in ipairs(Entry.cells(spr)) do sprites[j] = o[4] end
    if rec.items then
        local n = 0
        for _ in pairs(rec.items) do n = n + 1 end
        if n > Policy.MAX_ITEMS then return false, "TOO_MANY" end
        if rec.dups then return false, "DUP", rec.dups[1][1] end
        local byUse = rec.byUse or {}
        for ft, cnt in pairs(rec.items) do
            if type(ft) ~= "string" or not ft:match("^[%w_%-]+%.[%w_%-]+$") or not Cost.itemOf(ft) then
                return false, "ITEM", ft
            end
            if not (type(cnt) == "number" and cnt % 1 == 0 and cnt >= 1 and cnt <= Policy.MAX_COUNT) then
                return false, "COUNT", ft
            end
            if byUse[ft] and not Cost.per[ft] then return false, "USES", ft end
        end
        for ft, cnt in pairs(Policy.floorOf(kind, sprites)) do
            if (byUse[ft] and 0 or rec.items[ft] or 0) < cnt then return false, "FLOOR", ft end
        end
        -- 天然地面的袋子照次數自動收（Cost.BAGS，issue #25）：材料再寫同一種袋子就變成整袋加次數。規則版本 37 以前
        -- 下限逼管理員寫進的那一袋，build 拿掉（新寫的照這裡擋）
        for ft in pairs(Cost.sum(Cost.forCells(kind, sprites, 1)).uses) do
            if Cost.BAGS[ft] and rec.items[ft] then return false, "BAG", ft end
        end
    end
    rec.kind, rec.cells = kind, #sprites
    return true
end

-- 下限：倍率 0 也照收的那一份（拆解產出、窗簾、地磚木底板、燈泡、門五金…，Cost.of），拆掉拿得回的不會比這多
function Policy.floorOf(kind, sprites)
    return Cost.sum(Cost.forCells(kind, sprites, 0)).items
end

-- Policy.validate 驗材料那一段回的原因碼
local ITEMS_WHY = { TOO_MANY = true, DUP = true, ITEM = true, COUNT = true, USES = true, FLOOR = true }

-- 整份字串 → map＝{ [圖名]＝rec }（只收合法的）, bad＝{ { part, why, detail }… }（給管理頁標出來）。
-- live＝現行設定（Policy.parse）：壞筆、重複各記一行；只有材料壞了的筆（別的 MOD 沒載入、更新後下限變高）材料不生效、
-- 照自動價收，給誰與技能照舊：整筆略過會把只給管理員、關掉的放寬成所有人能蓋。救回的筆只剩圖名時不佔位（會遮住請求那張
-- 的覆寫），也不蓋過同名的合法筆（管理頁存檔把壞筆排到最後，順序會變）。技能壞了的筆（卡 #581：移除技能 MOD）只在寫了
-- admin／off 時丟掉技能再驗一次，材料也壞再照上面救；open 不救（會蓋過種類、來源、圖塊組的只給管理員），沒寫給誰的照舊
-- 略過。救回的 admin／off 記在 limits，最後和同名那筆取較嚴的：原來是哪一筆贏，存檔重排過就分不出來。管理頁
-- （Policy.check）照舊整筆列進 bad
local function build(raw, live)
    local map, bad, salvaged, limits = {}, {}, {}, {}
    for part in (raw or ""):gmatch("[^;]+") do
        part = trim(part)
        if part ~= "" then
            local rec, why = Policy.read(part)
            local ok, detail
            if rec then ok, why, detail = Policy.validate(rec) end
            local fixed = false
            if live and not ok and (why == "PERK" or why == "LEVEL") and (rec.who == "admin" or rec.who == "off") then
                print(LOG .. "'" .. part .. "': skill ignored (" .. why .. "), still " .. rec.who)
                rec.perk, rec.level, fixed = nil, nil, true
                ok, why, detail = Policy.validate(rec)
            end
            -- 規則版本 37 以前下限逼寫進的袋子（BAG，issue #25）：兩邊都拿掉那幾袋照合法筆用，給誰、技能、其他材料與同名筆的
            -- 先後照舊。不當壞筆救回：救回的輸給前面同名的合法筆、管理頁存檔又把壞筆排到最後，管理員限制會被前面那筆開放
            -- 蓋掉；管理頁存檔時那幾袋就不寫回去
            while not ok and why == "BAG" do
                if live then print(LOG .. "'" .. part .. "': " .. tostring(detail) .. " ignored (charged by uses)") end
                rec.items[detail] = nil
                local left = false
                for _ in pairs(rec.items) do left = true end
                if not left then rec.items = nil end
                ok, why, detail = Policy.validate(rec)
            end
            if live and not ok and ITEMS_WHY[why] and (rec.who ~= nil or rec.perk ~= nil) then
                print(LOG .. "'" .. part .. "': materials ignored (" .. why .. (detail and (" " .. tostring(detail)) or "")
                    .. "), automatic price")
                rec.items, fixed = nil, true
                ok = Policy.validate(rec)
            end
            if ok then
                if fixed and (rec.who == "admin" or rec.who == "off") and limits[rec.name] ~= "off" then limits[rec.name] = rec.who end
                local prev = map[rec.name]
                local keepPrev = fixed and prev and not salvaged[prev]
                if live and prev then
                    print(LOG .. "duplicate " .. rec.name .. (keepPrev and ", the valid one wins" or ", the later one wins"))
                end
                if not keepPrev then
                    map[rec.name] = rec
                    if fixed then salvaged[rec] = true end
                end
            else
                bad[#bad + 1] = { part = part, why = why, detail = detail }
                if live then
                    print(LOG .. "skipped '" .. part .. "' (" .. tostring(why) .. (detail and (" " .. tostring(detail)) or "") .. ")")
                end
            end
        end
    end
    for name, who in pairs(limits) do
        if map[name].who ~= "off" then map[name].who = who end
    end
    return map, bad
end

-- 現行設定用：依字串快取（沙盒沒變就回同一份，別改回傳的表）
local lastRaw, lastMap, lastBad
function Policy.parse(raw)
    raw = raw or ""
    if raw == lastRaw then return lastMap, lastBad end
    lastMap, lastBad = build(raw, true)
    lastRaw = raw
    return lastMap, lastBad
end

-- 管理頁驗草稿用：每次重算、不動 parse 的快取、不記 log（回傳的表可以改）
function Policy.check(raw) return build(raw, false) end

-- 表的鍵照字串排好（Kahlua 不用 table.sort，同 Store.sorted；管理頁存檔時才跑，幾百筆插入排序夠快）
local function sortedKeys(t)
    local keys, n = {}, 0
    for k in pairs(t) do
        n = n + 1
        local j = n
        while j > 1 and keys[j - 1] > k do
            keys[j] = keys[j - 1]
            j = j - 1
        end
        keys[j] = k
    end
    return keys
end

-- map（Policy.parse 的格式，或管理頁自己組的 { [圖名]＝{ who, perk, level, items, byUse } }）→ 字串。照圖名、物品名排序，
-- 同一份設定編出來一定一樣
function Policy.encode(map)
    local out = {}
    for _, name in ipairs(sortedKeys(map)) do
        local rec = map[name]
        local f = { name }
        if rec.who then f[#f + 1] = rec.who end
        if rec.perk then f[#f + 1] = rec.perk .. ":" .. tostring(rec.level) end
        if rec.items then
            local fts = sortedKeys(rec.items)
            for i, ft in ipairs(fts) do
                fts[i] = ft .. (rec.byUse and rec.byUse[ft] and "-use:" or ":") .. tostring(rec.items[ft])
            end
            if #fts > 0 then f[#f + 1] = table.concat(fts, "+") end
        end
        out[#out + 1] = table.concat(f, "|") .. ";"
    end
    return table.concat(out)
end

-- 字串寫成 UTF-8 的位元組數（沙盒封包照這個記長度）。Kahlua 的字串是 UTF-16：byte 回碼元、# 是碼元數（同 Plan.lua）；
-- 代理對兩個碼元合起來 4 位元組。標準 Lua（離線測試）的字串本來就是 UTF-8 位元組
local UTF16 = pcall(string.char, 0x100) -- Kahlua 的 char 收得下 255 以上的碼元；標準 Lua 超過 255 丟錯
function Policy.bytes(s)
    local n = #s
    if not UTF16 then return n end
    for i = 1, #s do
        local c = s:byte(i)
        if c >= 0x800 then
            n = n + ((c >= 0xD800 and c <= 0xDFFF) and 1 or 2)
        elseif c >= 0x80 then
            n = n + 1
        end
    end
    return n
end

-- 這份字串還剩幾個位元組可寫（負的就是超過上限）
function Policy.remaining(raw) return Policy.MAX - Policy.bytes(raw or "") end

-- 單張的覆寫：rec 或 nil
function Policy.item(name, ...)
    local s = ... or Entry.settings()
    return Policy.parse(s.Items)[name]
end

-- 分級："open"／"admin"／"off"。Entry.resolve 已經判過種類、來源、圖塊組的「關」；這裡只剩單張與只給管理員的清單。
-- 挖地下室不看來源、圖塊組（同 Entry.resolve）
function Policy.tier(name, kind, tileset, mod, s)
    local rec = Policy.parse(s.Items)[name]
    if rec and rec.who then return rec.who end
    if adminKinds(s.AdminKinds)[kind] then return "admin" end
    if kind == "dig" then return "open" end
    if (mod and adminSources(s.AdminSources)[mod]) or adminTilesets(s.AdminTilesets)[tileset] then return "admin" end
    if openTilesets(s.OpenTilesets)[tileset] then return "open" end
    return tonumber(s.NewTilesets) == 2 and "admin" or "open"
end

-- spr 這一張自己的分級（kind＝項目的種類）：實際放的那張和請求的不同時（別的朝向、交替柵欄）Check.item 也照它查。
-- 單張寫了給誰：先照放的那張、再照請求的那張（name，可省；同 Policy.override），都沒寫才照種類、來源、圖塊組
function Policy.tierOf(spr, kind, ...)
    local asked = ...
    local name, s = spr:getName(), Entry.settings()
    local map = Policy.parse(s.Items)
    local rec = asked and not (map[name] and map[name].who) and map[asked]
    if rec and rec.who then return rec.who end
    local Sources = MinidoracatBuilder.Sources
    local file = Sources.fileOf(spr:getID())
    local mod = Sources.isModFile(file) and Sources.map()[file] or nil
    return Policy.tier(name, kind, name:match("^(.*)_%d+$"), mod, s)
end

-- 伺服器：這位玩家有沒有能力 cap。玩家的角色與 checkPermissions 都說有才算，只看一邊不夠準
function Policy.can(player, cap)
    local role = player:getRole()
    return role ~= nil and role:hasCapability(cap) == true and checkPermissions(player, cap) == true
end

-- 管理員：能力 UseBuildCheat（能開建造作弊的角色；不是「開著建造作弊」）。伺服器照 Policy.can；客戶端問自己的角色
-- （客戶端的 checkPermissions 一律回 true，LuaManager.java:3182-3191；同 Entry.fillShown）；單機算
function Policy.isAdmin(player)
    if isServer() then return Capability ~= nil and Policy.can(player, Capability.UseBuildCheat) end
    if isClient() then
        local role = player and player:getRole()
        return role ~= nil and role:hasCapability(Capability.UseBuildCheat) == true
    end
    return true
end

-- entry（Entry.resolve 的結果）這位玩家蓋不了：只給管理員而他不是
function Policy.locked(entry, player) return entry.admin == true and not Policy.isAdmin(player) end

-- 放 spr（實際放的那張：朝向、交替柵欄換過的）時用的覆寫：先照放的那張，沒有再照請求的那張（name）
function Policy.override(spr, name)
    local map = Policy.parse(Entry.settings().Items)
    return (spr and map[spr:getName()]) or (name and map[name]) or nil
end

-- 各格成本（同 Cost.forCells）：有覆寫材料時照 Cost.forItem
function Policy.costs(kind, sprites, multiplier, spr, name)
    local ov = Policy.override(spr, name)
    if ov and ov.items then return Cost.forItem(kind, sprites, multiplier, ov) end
    return Cost.forCells(kind, sprites, multiplier)
end

return Policy
