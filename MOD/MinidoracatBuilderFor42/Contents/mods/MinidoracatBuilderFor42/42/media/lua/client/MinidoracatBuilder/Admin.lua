-- 管理面板（設計稿）：管理員設定種類、來源、圖塊組誰能蓋（所有人／只給管理員／關）、逐項覆寫（Items），改規則頁的沙盒值。
-- 改開關只改面板裡的草稿；按「套用」才寫沙盒，走原版沙盒封包（不新增網路指令）：
--   多人：當下從 getSandboxOptions() 複製一份、只改本 MOD 的鍵、sendToServer。伺服器先驗 Capability.SandboxOptions
--   （PacketTypes.java:294-299,417），再存檔、轉送給每個連線（GameServer.java:1732-1750），客戶端收到後 toLua 更新
--   SandboxVars（GameClient.java:2547-2554）。伺服器不回成功或失敗：SandboxVars 變成送出的值才算成功，10 秒沒變算失敗。
--   單機：直接 set 原版選項再 toLua（存檔時 GameWindow.java:1019-1027 寫進 map_sand.bin）。
-- 原版沙盒頁同一條路：ISServerSandboxOptionsUI.lua:762-771,794-795。
-- 每幀路徑（清單格、狀態列、說明文字的 render）只畫備好的字串；字串在狀態改變時才組。
if isServer() then return end

require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Window"
require "MinidoracatBuilder/Names"
require "MinidoracatBuilder/Index"
require "MinidoracatBuilder/Sources"
require "MinidoracatBuilder/Policy"

local B = MinidoracatBuilder
local first = B.Admin == nil
local Admin = B.Admin or {}
B.Admin = Admin
local Entry, W, Names, Index, Policy = B.Entry, B.Window, B.Names, B.Index, B.Policy

local LOG = "[MinidoracatBuilderFor42] "
local PREFIX = "MinidoracatBuilder."
-- 沙盒封包的字串以 2 位元組（有號 short）記 UTF-8 長度，超過 32767 讀回空字串（GameWindow.java:1250-1263）。
-- 這裡量的是字元數：MOD ID 與 tileset 名稱都是 ASCII，字元數＝位元組數。
Admin.MAX_STRING = 32000
Admin.TIMEOUT_MS = 10000
local PAD, GAP = 8, 6
local NAV_EMS = 28 -- NavList 寬度上限（字高倍數）：寬視窗裡列尾控制項不離名稱太遠
-- 三段：所有人／只給管理員／關。草稿與 Admin.apply 的值；舊框架的開關：開＝原本的非關段（沒有就所有人）、關＝off
local MODES = { "all", "admin", "off" }
local MODE_OK = { all = true, admin = true, off = true }
local EMPTY = {}

-- 面板要的框架能力：建造視窗的全部，加上確認框與可停用的頁籤
local CAPS = {}
for i, cap in ipairs(W.CAPS) do CAPS[i] = cap end
CAPS[#CAPS + 1] = "dialog"
CAPS[#CAPS + 1] = "tabsEnabled"

-- 規則頁：sandbox-options.txt 的順序。預設值只給離線、沒有 SandboxVars 時用
Admin.RULES = {
    { key = "Enabled", kind = "bool", default = true },
    { key = "WhoCanUse", kind = "enum", count = 2, default = 1 },
    { key = "WhereCanBuild", kind = "enum", count = 2, default = 1 },
    { key = "WhoCanFill", kind = "enum", count = 3, default = 1 },
    { key = "MaxDistance", kind = "number", min = 2, max = 8, step = 1, default = 3 },
    { key = "MaxCellsPerDrag", kind = "number", min = 1, max = 64, step = 1, default = 32 },
    { key = "MaxPerSquare", kind = "number", min = 1, max = 5, step = 1, default = 3 },
    { key = "CostMultiplier", kind = "number", min = 0, max = 10, step = 0.05, default = 1 },
    { key = "RequireSkill", kind = "bool", default = false },
    { key = "RecipeMaterials", kind = "bool", default = false },
    { key = "ZombieProof", kind = "bool", default = false },
    { key = "ZombieProofDoors", kind = "bool", default = false },
    { key = "ContainerCapacityMultiplier", kind = "number", min = 1, max = 10, step = 0.1, default = 1,
        note = "IGUI_MBLD_Admin_CapacityNote" }, -- 說明前多一句：設成 1 就不接管
    { key = "FiniteWellWater", kind = "bool", default = false }, -- 種類頁水井那列跟著草稿標有限水／無限水（Panel:kindItem）
    { key = "AllowAutoBuild", kind = "bool", default = true },
    { key = "MaxLightsPerCircuit", kind = "number", min = 16, max = 64, step = 1, default = 16 },
}
local TABS = { "kinds", "sources", "tilesets", "items", "rules" }
local ROW_MAX = 6 -- 逐項一筆最多幾種材料（Policy.MAX_ITEMS）
local FIND_MAX = 100 -- 逐項搜尋最多列幾張可加的圖

local function trim(s)
    return (s or ""):match("^%s*(.-)%s*$")
end

local function counted(label, n)
    return getText("IGUI_MBLD_Count", label, tostring(n))
end

-- 沙盒值相等：數字差 1e-3 內（double 選項來回會有誤差），其他照 ==
local function same(a, b)
    if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 1e-3 end
    return a == b
end

local function parseSet(raw)
    local set = {}
    for part in (raw or ""):gmatch("[^;]+") do
        local id = trim(part)
        if id ~= "" then set[id] = true end
    end
    return set
end

local function catalogReady()
    return B.Catalog ~= nil and B.Catalog.state == "ready"
end

-- 框架有 Toast 就用（同 Window.lua 的 notify），沒有只寫 log
local function tell(text)
    local UI = MinidoracatUI and MinidoracatUI.v1
    if UI and UI.Toast and UI.Toast.show then
        pcall(UI.Toast.show, { title = getText("IGUI_MBLD_Admin_Title"), message = text, maxLines = 8 })
        return
    end
    print(LOG .. text)
end

-- apply 的失敗碼 → 給管理員看的句子（NOTHING 不必說）
local function errText(err, key)
    if err == "NOTHING" then return nil end
    if err == "NO_PERMISSION" then return getText("IGUI_MBLD_Admin_NoPermission") end
    if err == "BUSY" then return getText("IGUI_MBLD_Admin_Busy") end
    if err == "TOO_LONG" then
        -- 逐項設定是一筆一筆的：說「刪掉幾筆」（和容量行同一句），不是清單類的「打開一些」
        if key == "Items" then return getText("IGUI_MBLD_Admin_ItemsFull", tostring(Policy.MAX)) end
        return getText("IGUI_MBLD_Admin_TooLong", getText("Sandbox_MinidoracatBuilder_" .. tostring(key)))
    end
    return getText("IGUI_MBLD_Admin_Error", key and (tostring(err) .. " " .. tostring(key)) or tostring(err))
end

-- ===== 權限與能力 =====

function Admin.available()
    return W.ui(CAPS) ~= nil
end

-- 和原版沙盒封包同一個判斷（PacketTypes.java:294-296）：看這條連線的角色（haveAccess，LuaManager.java:4460-4463；
-- 分割畫面的玩家共用一條連線，個別玩家的 getRole 可能和連線的不同），合作模式的主機另外放行（isCoopHost，:9153-9154）。
-- UI 放行而封包被拒時伺服器記反作弊點數（PacketTypes.java:304-305）。不用 checkPermissions（客戶端一律回 true）。
function Admin.canManage()
    if not isClient() then return true end -- 單機：本機玩家就是主機
    return isCoopHost() or haveAccess("SandboxOptions") == true
end

-- ===== 合併與套用 =====

-- raw：伺服器現在的分號字串；changes[id] = true（關掉，加進去）或 false（打開，拿掉）。沒改到的 id 照舊。
-- 結果排序後用分號接（ScriptParser 拿逗號當欄位分隔）。不用 table.sort（Kahlua 的是遞迴、深度有上限；家族規則）
function Admin.merge(raw, changes)
    local set = parseSet(raw)
    for id, off in pairs(changes or EMPTY) do
        if off then set[id] = true else set[id] = nil end
    end
    local out = {}
    for id in pairs(set) do out[#out + 1] = { key = id } end
    W.sortByKey(out)
    for i = 1, #out do out[i] = out[i].key end
    return table.concat(out, ";")
end

local poll

local function finish(ok)
    local p = Admin.pending
    Admin.pending = nil
    Events.OnTick.Remove(poll) -- 原版同法（DebugUIs/ISFastTeleportMove.lua:24）
    if p and p.onDone then
        local good, err = pcall(p.onDone, ok)
        if not good then print(LOG .. "admin apply callback failed: " .. tostring(err)) end
    end
    if Admin.win then Admin.win:applied(ok) end
end

local function arrived(expect)
    local s = Entry.settings()
    for k, v in pairs(expect) do
        if not same(s[k], v) then return false end
    end
    return true
end

-- 送出後每 tick 比對（只在等待中掛著）
poll = function()
    local p = Admin.pending
    if not p then
        Events.OnTick.Remove(poll)
    elseif arrived(p.expect) then
        finish(true)
    elseif getTimestampMs() - p.at > Admin.TIMEOUT_MS then
        finish(false)
    end
end

-- 逐項一筆字串的圖名（第一欄）；壞筆也認得出是哪一張
local function partName(part)
    return trim((part or ""):match("^([^|;]*)"))
end
Admin.partName = partName

-- raw：伺服器現在的 Items；changes[圖名] = 一筆字串（Policy.encode 的寫法，結尾「;」可省）或 ""（拿掉）。
-- 每筆都照伺服器同一套 Policy.read＋validate 驗（伺服器讀時還會再驗，壞筆留下什麼見 Policy 的 build）。沒改到的照舊；
-- 現在就壞的筆（別的 MOD 沒載入、手改打錯）原樣留著，除非這次改了同一張圖。回字串，或 nil＋BAD_ITEM＋圖名
function Admin.mergeItems(raw, changes)
    local map, bad = Policy.check(raw)
    for name, part in pairs(changes or EMPTY) do
        part = type(part) == "string" and trim((part:gsub(";%s*$", ""))) or nil
        if part == "" then
            map[name] = nil
        else
            local rec, ok = part and Policy.read(part), false
            if rec then ok = Policy.validate(rec) end
            if not ok or rec.name ~= name then return nil, "BAD_ITEM", tostring(name) end
            map[name] = (rec.who or rec.perk or rec.items) and rec or nil -- 只寫圖名＝沒覆寫什麼，不佔位
        end
    end
    local keep = {}
    for _, b in ipairs(bad) do
        if changes[partName(b.part)] == nil then keep[#keep + 1] = b.part .. ";" end
    end
    return Policy.encode(map) .. table.concat(keep)
end

-- changes = { kinds = { [種類] = 段 }, sources = { [MOD ID] = 段 }, tilesets = { [tileset] = 段 }, items = { [圖名] = 一筆 },
--             rules = { [選項短名] = 值 } }，每段都可省略。段＝"all"／"admin"／"off"；種類也收布林（只開關 Kind*、
-- 不動只給管理員的清單），來源、圖塊組也收布林（true＝關、false＝開，只動關掉的清單；詳情的快捷鈕、E2E 用）。
-- 圖塊組照 NewTilesets（這次一起改的值優先）存：跟「其他圖塊組」一樣的段不列名，不一樣才寫進 AdminTilesets／OpenTilesets。
-- onDone(ok) 選填：伺服器的值到了（或單機改好）時 true，逾時 false。
-- 回 true，或 false＋原因碼（BUSY／NO_PERMISSION／NOTHING／TOO_LONG／UNKNOWN_KIND／UNKNOWN_MODE／UNKNOWN_OPTION／BAD_ITEM）＋鍵。
function Admin.apply(changes, ...)
    local onDone = ...
    if Admin.pending then return false, "BUSY" end
    if not Admin.canManage() then return false, "NO_PERMISSION" end
    changes = changes or EMPTY
    local s = Entry.settings()
    local expect, any = {}, false
    local keyOf = Entry.KIND_KEY or EMPTY
    local adminK, offSrc, adminSrc, offTs, adminTs, openTs = {}, {}, {}, {}, {}, {}
    for kind, v in pairs(changes.kinds or EMPTY) do
        local key = keyOf[kind]
        if not key then return false, "UNKNOWN_KIND", tostring(kind) end
        if type(v) == "boolean" then
            expect[key] = v
        elseif MODE_OK[v] then
            expect[key] = v ~= "off"
            adminK[kind] = v == "admin"
        else
            return false, "UNKNOWN_MODE", tostring(kind)
        end
        any = true
    end
    for id, v in pairs(changes.sources or EMPTY) do
        if type(v) == "boolean" then
            offSrc[id] = v
        elseif MODE_OK[v] then
            offSrc[id], adminSrc[id] = v == "off", v == "admin"
        else
            return false, "UNKNOWN_MODE", tostring(id)
        end
    end
    local nt = (changes.rules or EMPTY).NewTilesets
    if nt == nil then nt = s.NewTilesets end
    local ntAdmin = tonumber(nt) == 2
    for ts, v in pairs(changes.tilesets or EMPTY) do
        if type(v) == "boolean" then
            offTs[ts] = v
        elseif MODE_OK[v] then
            offTs[ts], adminTs[ts], openTs[ts] = v == "off", v == "admin" and not ntAdmin, v == "all" and ntAdmin
        else
            return false, "UNKNOWN_MODE", tostring(ts)
        end
    end
    -- 字串從這台客戶端收到的最新值合併：別的管理員先套用、廣播已經到了的別項留著。不用 next（家族閘門：Kahlua 禁用全域）
    local function hasAny(t)
        for _ in pairs(t or EMPTY) do return true end
        return false
    end
    for key, t in pairs({ AdminKinds = adminK, DisabledSources = offSrc, AdminSources = adminSrc, DisabledTilesets = offTs,
        AdminTilesets = adminTs, OpenTilesets = openTs }) do
        if hasAny(t) then
            expect[key] = Admin.merge(s[key], t)
            any = true
        end
    end
    if hasAny(changes.items) then
        local raw, err, key = Admin.mergeItems(s.Items, changes.items)
        if not raw then return false, err, key end
        expect.Items = raw
        any = true
    end
    for k, v in pairs(changes.rules or EMPTY) do
        expect[k] = v
        any = true
    end
    if not any then return false, "NOTHING" end
    local live = getSandboxOptions()
    -- 先全部檢查再動手：set 遇到不存在的選項會丟例外（SandboxOptions.java:568-579），單機時會改到一半
    for k, v in pairs(expect) do
        if type(v) == "string" and Policy.bytes(v) > Admin.MAX_STRING then return false, "TOO_LONG", k end
        if live:getOptionByName(PREFIX .. k) == nil then return false, "UNKNOWN_OPTION", k end
    end
    if isClient() then
        -- 套用當下才複製：別的 MOD 的值與別的管理員改的值照這台最後收到的（伺服器每次收到都廣播整份，GameServer.java:1732-1746）。
        -- 封包是整份快照、伺服器整份照存（SandboxOptions.java:463-505）：兩人在對方的廣播到之前同時套用，後到的蓋掉先到的
        -- （原版伺服器沙盒視窗同樣送整份，ISServerSandboxOptionsUI.lua:762-771）。要不掉得在伺服器合併，不在這裡做
        local copy = SandboxOptions.new()
        copy:copyValuesFrom(live)
        for k, v in pairs(expect) do copy:set(PREFIX .. k, v) end
        copy:sendToServer() -- SandboxOptions.java:1103-1107
        Admin.pending = { expect = expect, at = getTimestampMs(), onDone = onDone }
        Events.OnTick.Add(poll)
        if Admin.win then Admin.win:setStatus() end
    else
        for k, v in pairs(expect) do live:set(PREFIX .. k, v) end
        live:toLua() -- SandboxVars 這時才更新（SandboxOptions.java:279-285）
        Admin.pending = { expect = expect, onDone = onDone }
        finish(true)
    end
    return true
end

-- ===== 詳情的快捷鈕：停用這個圖塊組／來源 =====

local function quickCount(isTileset, id)
    if not catalogReady() then return nil end
    if isTileset then return Index.sets[id] or 0 end
    local n, sn = 0, Index.setName
    for i = 1, sn.n do
        local ts = sn[i]
        if W.sourceOf(ts) == id then n = n + (Index.sets[ts] or 0) end
    end
    return n
end

-- field："tileset" 或 "source"（MOD ID；原版不會進來）
function Admin.quick(playerNum, field, id)
    local UI = W.ui(CAPS)
    if UI == nil or type(id) ~= "string" or id == "" then return false end
    if not Admin.canManage() then
        tell(getText("IGUI_MBLD_Admin_NoPermission"))
        return false
    end
    local isTileset = field == "tileset"
    local name = isTileset and id or W.modName(id)
    local what = isTileset and "Tileset" or "Source"
    local n = quickCount(isTileset, id)
    local text = n and getText("IGUI_MBLD_Admin_Quick" .. what, name, tostring(n))
        or getText("IGUI_MBLD_Admin_Quick" .. what .. "NoCount", name)
    UI.Dialog.show({ title = getText(isTileset and "IGUI_MBLD_Admin_DisableTileset" or "IGUI_MBLD_Admin_DisableSource"),
        text = text, confirmText = getText("IGUI_MBLD_Admin_TurnOff"), cancelText = getText("UI_Cancel"),
        danger = true, opaque = true, theme = UI.Theme.create({ variant = "dark" }),
        onResult = function(ok)
            if not ok then return end
            local changes = isTileset and { tilesets = { [id] = true } } or { sources = { [id] = true } }
            local sent, err, key = Admin.apply(changes, function(done)
                tell(done and getText("IGUI_MBLD_Admin_QuickDone", name) or getText("IGUI_MBLD_Admin_Failed"))
            end)
            if not sent then
                local msg = errText(err, key)
                if msg then tell(msg) end
            end
        end })
    return true
end

-- ===== 伺服器紀錄：五本帳本的筆數、檔數、大小（伺服器指令 ledgers，Server.ledgers；伺服器只限速、不查權限） =====

Admin.LEDGERS = { "floors", "overlays", "ledger", "circuits", "basements" } -- 認得的 id；名稱 IGUI_MBLD_Admin_Ledger_<id>
Admin.LEDGER_GAP_MS, Admin.LEDGER_WAIT_MS = 3000, 5000
-- asked＝上次向伺服器要的時間；rows＝收到的那份組好的行（nil＝這次還沒收到）
Admin.ledger = Admin.ledger or { asked = nil, rows = nil }
local KNOWN_LEDGER = {}
for _, id in ipairs(Admin.LEDGERS) do KNOWN_LEDGER[id] = true end

-- 不到 1 MB 用整數 KB（無條件進位：有紀錄的小帳本不會顯示成 0 KB），以上用一位小數 MB；單位不翻譯
function Admin.sizeText(bytes)
    if bytes < 1048576 then return math.ceil(bytes / 1024) .. " KB" end
    local t = math.floor(bytes * 10 / 1048576 + 0.5)
    return math.floor(t / 10) .. "." .. t % 10 .. " MB"
end

-- 非負、印得成整數的數字（Kahlua 的數字 ≥1e14 印成科學記號，家族 conventions「玩家身分」第 4 點）；NaN 比較都是 false
local function ledgerNum(v)
    v = tonumber(v)
    if v and v >= 0 and v < 1e14 then return math.floor(v) end
    return nil
end

-- list＝伺服器送來的陣列，形狀不可信：不是表、項目缺欄位或不是數字、id 不認得的都跳過
function Admin.ledgerLines(list)
    local out = {}
    if type(list) ~= "table" then return out end
    for _, r in ipairs(list) do
        if type(r) == "table" and type(r.id) == "string" and KNOWN_LEDGER[r.id] then
            local n, files, bytes = ledgerNum(r.n), ledgerNum(r.shards), ledgerNum(r.bytes)
            if n and files and bytes then
                out[#out + 1] = getText("IGUI_MBLD_Admin_LedgerRow", getText("IGUI_MBLD_Admin_Ledger_" .. r.id), tostring(n),
                    tostring(files), Admin.sizeText(bytes))
            end
        end
    end
    return out
end

-- 面板畫哪一種：rows（有數字：這次要的已經回了，或還在等、先畫上一次的）、wait（要了還不到 LEDGER_WAIT_MS、沒有上一次的）、
-- none（沒有回報：伺服器是舊版、沒有帳本，或這次要的等過頭了；上一次的數字不再畫，免得被當成現在的）
function Admin.ledgerState(now)
    local L = Admin.ledger
    local within = L.asked and now >= L.asked and now - L.asked < Admin.LEDGER_WAIT_MS
    if L.rows and #L.rows > 0 and (within or not L.waiting) then return "rows" end
    if L.waiting and within then return "wait" end
    return "none"
end

function Admin.onLedgers(args)
    Admin.ledger.rows = Admin.ledgerLines(type(args) == "table" and args.list or nil)
    Admin.ledger.waiting = false
    if Admin.win then Admin.win:layoutLedgers() end
end

-- 面板打開、切到規則頁時要一次，兩次至少隔 LEDGER_GAP_MS（時鐘往回調不算）。單機同一個 Lua 環境，當場回覆
function Admin.askLedgers(playerNum)
    local L, now = Admin.ledger, getTimestampMs()
    if L.asked and now >= L.asked and now - L.asked < Admin.LEDGER_GAP_MS then return false end
    L.asked, L.waiting = now, true
    if L.rows and #L.rows == 0 then L.rows = nil end -- 上次沒有內容：這次照「讀取中」等；有內容的留著到新的來
    local player = getSpecificPlayer(playerNum or 0)
    if player then
        if isClient() then
            sendClientCommand(player, "MinidoracatBuilder", "ledgers", {})
        elseif B.Server and B.Server.ledgers then
            B.Server.ledgers(player)
        end
    end
    if Admin.win then Admin.win:layoutLedgers() end
    return true
end

-- ===== 面板 =====

local Panel = {}
Panel.__index = Panel
Admin.Panel = Panel -- 不建視窗也能驗草稿與存檔的對應

local MODE_AT = { all = 1, admin = 2, off = 3 }

local function centered(el, s, sw, x, w, y, col, font)
    el:drawText(s, x + math.floor((w - sw) / 2), y, col.r, col.g, col.b, col.a or 1, font)
end

-- 圖塊組清單的一列：名稱、項目數、三段（所有人／管理員／關）。框架的分段選擇只在 NavList 裡，這裡照它的數值自己畫
-- （NavList.lua drawChoice）：well 底＋框；選中段＝selected 底＋2px accent 底線＋text 色，滑鼠停的段 hover 底；
-- 列太窄時精簡成 "<" 目前段 ">"。字串與幾何在 bind 時組好（Panel:segGeom），render 只畫
local Cell = ISPanel:derive("MinidoracatBuilderAdminCell")
function Cell:render()
    if not self.row then return end
    local p, list = self.p, self.list
    local c, Skin = p.colors, p.UI.Skin
    local mx = list:isMouseOver() and list:indexAt(list:getMouseX(), list:getMouseY()) == self.index and list:getMouseX() or nil
    -- 選取列（鍵盤方向鍵、手把移動的那一列）要看得到：清單只記 selectedIndex，不自己畫（VirtualList.lua:94-96）
    local hl = list:isSelected(self.index) and (c.selected or c.hover) or mx and c.hover
    if hl then self:drawRect(0, 0, self.width, self.height, hl.a or 1, hl.r, hl.g, hl.b) end
    local t = self.sel ~= 3 and c.text or c.textMuted
    self:drawText(self.label, PAD, self.ty, t.r, t.g, t.b, t.a or 1, p.font)
    if self.count then
        local m = c.textMuted
        self:drawTextRight(self.count, self.countX, self.ty, m.r, m.g, m.b, m.a or 1, p.font)
    end
    local g, a = self.g, self.alpha
    local x, y, w, h = g.x, 2, g.cw, self.height - 4
    if w <= 0 then return end
    local shape = Skin.shapeOf(p.theme, "control")
    Skin.fill(self, x, y, w, h, c.well, shape, a)
    Skin.border(self, x, y, w, h, c.border, shape, a)
    local off = a < 1 and (c.textDisabled or c.textFaint) or nil
    local over = not off and mx and p:segAt(g, mx) or nil
    local font = p.font
    if g.compact then
        local aw = math.min(p.fh, w)
        centered(self, "<", g.ltW, x, aw, self.ty, off or (over == 1 and c.text or c.textMuted), font)
        centered(self, ">", g.gtW, x + w - aw, aw, self.ty, off or (over == 2 and c.text or c.textMuted), font)
        local o = g[self.sel]
        if o then centered(self, o.fit, o.fitW, x + aw, w - 2 * aw, self.ty, off or c.text, font) end
        return
    end
    for k = 1, g.n do
        local o = g[k]
        local sx, tc = x + o.x, c.textMuted
        if k == self.sel then
            Skin.fill(self, sx + 2, y + 2, o.w - 4, h - 4, c.selected, shape, a)
            local ac = c.accent
            self:drawRect(sx + 6, y + h - 4, o.w - 12, 2, (ac.a or 1) * a, ac.r, ac.g, ac.b)
            tc = c.text
        elseif k == over then
            Skin.fill(self, sx + 2, y + 2, o.w - 4, h - 4, c.hover, shape, a)
            tc = c.text
        end
        centered(self, o.label, o.tw, sx, o.w, self.ty, off or tc, font)
    end
end

-- 逐項清單的一列：第一行名稱（或「加一筆：…」），第二行圖名＋摘要或錯在哪（錯誤色）
local ItemCell = ISPanel:derive("MinidoracatBuilderAdminItemCell")
function ItemCell:render()
    if not self.row then return end
    local p, list = self.p, self.list
    local c = p.colors
    local hl = list:isSelected(self.index) and (c.selected or c.hover)
        or list:isMouseOver() and list:indexAt(list:getMouseX(), list:getMouseY()) == self.index and c.hover
    if hl then self:drawRect(0, 0, self.width, self.height, hl.a or 1, hl.r, hl.g, hl.b) end
    local t, m = c.text, self.row.bad and c.errorText or c.textMuted
    self:drawText(self.l1, PAD, 4, t.r, t.g, t.b, t.a or 1, p.font)
    self:drawText(self.l2, PAD, 4 + p.fh, m.r, m.g, m.b, m.a or 1, p.font)
end

local function newPane(parent, x, y, w, h)
    local pane = ISPanel:new(x, y, w, h)
    pane:initialise()
    pane.background = false
    parent:addChild(pane)
    return pane
end

-- 每段（翻譯的 "\n" 起新段）照寬度斷行；Text.wrap 回的是框架快取，只讀
local function paragraphs(UI, s, w, font)
    local out = {}
    for para in string.gmatch(tostring(s) .. "\n", "([^\n]*)\n") do
        if para ~= "" then
            local lines = UI.Text.wrap(para, w, font)
            for i = 1, #lines do out[#out + 1] = lines[i] end
        end
    end
    return out
end

-- 最多兩行：放不下的接在第二行後面截掉
local function twoLines(UI, s, w, font)
    local lines = paragraphs(UI, s, w, font)
    if #lines > 2 then lines = { lines[1], UI.Text.fit(table.concat(lines, " ", 2), w, font) } end
    return lines
end

function Panel:kindMode(k)
    return self.edit.kinds[k] or self.base.kinds[k] or "all"
end

function Panel:srcMode(id)
    return self.edit.sources[id] or self.base.src[id] or "all"
end

-- 圖塊組沒列名時照「其他圖塊組」（NewTilesets，草稿優先）：每列畫的是實際生效的段
function Panel:tsBase(ts)
    return self.base.ts[ts] or (tonumber(self:rule("NewTilesets")) == 2 and "admin" or "all")
end

function Panel:tsMode(ts)
    return self.edit.tilesets[ts] or self:tsBase(ts)
end

-- 舊框架（沒有分段選擇）的開關打開：回到原本的非關段，沒有就所有人
local function onMode(m)
    return m ~= nil and m ~= "off" and m or "all"
end

-- NavList 一列的列尾：分段選擇（rev 30），同列給開關當舊框架的退路（ARCH §3.19：choice 無效時退回 switch）
function Panel:modeCtl(getM, putM, baseMode)
    return {
        choice = { options = self.modeOpts, get = getM, set = putM, enabled = self.editable },
        switch = { get = function() return getM() ~= "off" end,
            set = function(on) putM(on and onMode(baseMode()) or "off") end, enabled = self.editable } }
end

function Panel:rule(key)
    local v = self.edit.rules[key]
    if v == nil then return self.base.rules[key] end
    return v
end

-- 草稿只存和目前值不同的項目：改回原值就拿掉，改動數＝草稿項數
function Panel:put(part, id, v, baseV)
    if same(v, baseV) then self.edit[part][id] = nil else self.edit[part][id] = v end
    local n = 0
    for _, t in pairs(self.edit) do
        for _ in pairs(t) do n = n + 1 end
    end
    self.n = n
    if n == 0 then self.failed = false end
    self.error = nil
    self:setStatus()
end

-- ----- 種類頁：照建造視窗的頁籤分組 -----

-- 種類頁一列的名稱。挖掘開著也挖不了（土牆圖塊沒載入）時接原因：先短句（檔號與 console.txt，預設寬度放得下），
-- 再接全文；全文放不下時列被截字，滑鼠停在列上就看得到整句（NavList 截字提示）。裝了 Basement Building 時接 DIG_BD 那句。
-- 這頁只管圖塊，數字標「圖塊」（建造視窗的總數另含配方，使用者裁定 split）；接原因的地下室列仍用短的「名稱（數字）」，
-- 標了「圖塊」短句在西、葡、法、德、土、波文放不下（verify_local 的 check_dig_note 量的就是這個寫法）。
-- 水井那列接「無限水」或「有限水」（finite＝規則頁的草稿值，使用者 2026-12-22）；有限水開著、本 MOD 的水井圖沒載入時
-- 改接短句與全文（同地下室：不退回無限水，Entry.resolve 的 WELL_TILES）
function Admin.kindLabel(k, n, finite)
    local label = Names.kind(k)
    local note
    local sep = getText("IGUI_MBLD_Sep")
    if k == "dig" and B.Basement then
        if not B.Basement.patched() then
            note = sep .. getText("IGUI_MBLD_Admin_DigPatch") .. sep .. getText("IGUI_MBLD_Why_DIG_PATCH")
        elseif B.Basement.bd() then
            note = sep .. getText("IGUI_MBLD_Refuse_DIG_BD")
        end
    elseif k == "well" then
        if finite and not B.Rules.wellReady() then
            note = sep .. getText("IGUI_MBLD_Admin_WellTiles") .. sep .. getText("IGUI_MBLD_Why_WELL_TILES")
        else
            note = sep .. getText(finite and "IGUI_MBLD_Water_Finite" or "IGUI_MBLD_Water_Endless")
        end
    end
    if n then label = note and counted(label, n) or getText("IGUI_MBLD_Admin_KindTiles", label, tostring(n)) end
    return note and label .. note or label
end

function Panel:kindItem(k)
    local item = self:modeCtl(function() return self:kindMode(k) end,
        function(id) self:put("kinds", k, id, self.base.kinds[k]) end, function() return self.base.kinds[k] end)
    item.id, item.label = k, Admin.kindLabel(k, self.ready and (Index.kindCount[k] or 0) or nil,
        self:rule("FiniteWellWater") == true)
    return item
end

function Panel:buildKinds()
    local keyOf = Entry.KIND_KEY or EMPTY
    local groups, seen = {}, {}
    for _, tab in ipairs(W.TABS) do
        if tab ~= "all" then
            local items = {}
            for _, k in ipairs(W.TAB_KINDS[tab] or EMPTY) do
                if keyOf[k] and not seen[k] then
                    seen[k] = true
                    items[#items + 1] = self:kindItem(k)
                end
            end
            if #items > 0 then groups[#groups + 1] = { title = getText("IGUI_MBLD_Tab_" .. tab), items = items } end
        end
    end
    -- 不在任何頁籤的種類（不該有）也列出來，免得關不掉
    local rest = {}
    for _, k in ipairs(Entry.KINDS or EMPTY) do
        if not seen[k] then rest[#rest + 1] = self:kindItem(k) end
    end
    if #rest > 0 then groups[#groups + 1] = { items = rest } end
    self.kindNav:setGroups(groups)
end

-- ----- 來源頁：有圖塊的 MOD，加上目前關著但沒載入的 -----

function Panel:buildSources()
    local counts, order = {}, {}
    if self.ready then
        local sn = Index.setName
        for i = 1, sn.n do
            local ts = sn[i]
            local src = W.sourceOf(ts)
            if src ~= "vanilla" and src ~= "?" then
                if not counts[src] then
                    counts[src] = 0
                    order[#order + 1] = src
                end
                counts[src] = counts[src] + (Index.sets[ts] or 0)
            end
        end
    end
    for _, t in ipairs({ self.base.src, self.edit.sources }) do
        for id in pairs(t) do
            if counts[id] == nil then
                counts[id] = false
                order[#order + 1] = id
            end
        end
    end
    local rows = {}
    for i, id in ipairs(order) do
        local name = W.modName(id)
        local row = self:modeCtl(function() return self:srcMode(id) end,
            function(m) self:put("sources", id, m, self.base.src[id] or "all") end, function() return self.base.src[id] end)
        row.id, row.key, row.label = id, string.lower(name), counts[id] and counted(name, counts[id]) or name
        rows[i] = row
    end
    W.sortByKey(rows)
    self.srcNav:setGroups({ { items = rows } })
    local note = getText("IGUI_MBLD_Admin_SourcesHint")
    if not self.ready then
        note = getText("IGUI_MBLD_Admin_Building")
    elseif #rows == 0 then
        note = getText("IGUI_MBLD_Admin_NoSources")
    end
    self.srcNote = self.UI.Text.fit(note, self.innerW, self.font)
end

-- ----- 圖塊組頁：篩選＋虛擬清單（800 多列） -----

local function tsRow(ts, n)
    local fam = ts:match("^(.-)_%d+$") or ts
    local shown = getTextOrNull("IGUI_MBLD_Family_" .. fam) -- 有譯名才接在後面（同 Names.tileset 的鍵）
    local label = shown and (ts .. "  " .. Names.tileset(ts)) or ts
    return { ts = ts, key = string.lower(ts), q = string.lower(label), label = label, n = n }
end

function Panel:buildTilesets()
    local rows, have = {}, {}
    if self.ready then
        local sn = Index.setName
        for i = 1, sn.n do
            local ts = sn[i]
            have[ts] = true
            rows[#rows + 1] = tsRow(ts, Index.sets[ts])
        end
    end
    for _, t in ipairs({ self.base.ts, self.edit.tilesets }) do
        for ts in pairs(t) do
            if not have[ts] then
                have[ts] = true
                rows[#rows + 1] = tsRow(ts, nil)
            end
        end
    end
    W.sortByKey(rows)
    self.tsAll = rows
    self.tsNote = twoLines(self.UI, getText(self.ready and "IGUI_MBLD_Admin_TilesetsHint" or "IGUI_MBLD_Admin_Building"),
        self.innerW, self.font)
    self:filterTilesets(self.filter:getText())
end

function Panel:filterTilesets(text)
    local q = string.lower(trim(text))
    local all = self.tsAll or EMPTY
    local out = all
    if q ~= "" then
        out = {}
        for _, r in ipairs(all) do
            if string.find(r.q, q, 1, true) then out[#out + 1] = r end
        end
    end
    self.tsList:setItems(out)
end

-- 清單放不下 3 列時收起兩行說明（小畫面、大字級；E2E f1130pui-b5 只剩約 15 px）
function Panel:layoutTs()
    local list, pane = self.tsList, self.panes.tilesets
    local full = self.tsNoteY + 2 * self.fh + GAP
    self.tsNoteShown = pane.height - full >= 3 * (list.rowHeight + list.padding) + list.padding
    local y = self.tsNoteShown and full or self.tsNoteY
    if list:getY() ~= y or list.height ~= pane.height - y then
        list:setY(y)
        list:resize(list.width, pane.height - y)
    end
end

-- 三段的幾何（cell 座標），同 NavList rev 30：段寬＝字寬＋16、整組靠右留 PAD；可用寬（列寬−44）放不下全段再留 4 個字高
-- 給名稱時精簡：框寬＝min(最寬選項＋2 字高, max(可用−4 字高, 可用的一半))，兩端各一格字高寬的箭頭。照列寬快取
function Panel:segGeom(w)
    local g = self.segG
    if g and g.w == w then return g end
    local tm, fh, font, fit = getTextManager(), self.fh, self.font, self.UI.Text.fit
    g = { w = w, n = #MODES, ltW = tm:MeasureStringX(font, "<"), gtW = tm:MeasureStringX(font, ">") }
    local total, widest = 0, 0
    for k, id in ipairs(MODES) do
        local label = getText("IGUI_MBLD_Admin_Mode_" .. id)
        local tw = tm:MeasureStringX(font, label)
        g[k] = { label = label, tw = tw, x = total, w = tw + 16 }
        total, widest = total + tw + 16, math.max(widest, tw)
    end
    local avail = w - 44
    g.compact = avail - total < 4 * fh
    g.cw = total
    if g.compact then
        g.cw = math.max(0, math.min(widest + 2 * fh, math.max(avail - 4 * fh, math.floor(avail / 2))))
        for _, o in ipairs(g) do
            o.fit = fit(o.label, math.max(0, g.cw - 2 * fh), font)
            o.fitW = tm:MeasureStringX(font, o.fit)
        end
    end
    g.x = w - PAD - g.cw
    self.segG = g
    return g
end

-- x（cell 座標）落在第幾段；精簡時 1＝左半（上一個）、2＝右半（下一個）。框左邊多算 4px、右邊算到列尾
function Panel:segAt(g, x)
    if x < g.x - 4 or g.cw <= 0 then return nil end
    if g.compact then return x < g.x + g.cw / 2 and 1 or 2 end
    for k = g.n, 2, -1 do
        if x >= g.x + g[k].x then return k end
    end
    return 1
end

function Panel:bindCell(cell, row, index)
    local fh = self.fh
    cell.index, cell.row = index, row
    cell.sel = MODE_AT[self:tsMode(row.ts)]
    cell.alpha = self.editable() and 1 or 0.45
    cell.ty = math.floor((cell.height - fh) / 2)
    cell.g = self:segGeom(cell.width)
    cell.countX = cell.g.x - GAP
    local right = cell.countX
    cell.count = row.n and tostring(row.n) or nil
    if cell.count then right = right - getTextManager():MeasureStringX(self.font, cell.count) - GAP end
    cell.label = self.UI.Text.fit(row.label, right - PAD, self.font)
end

-- k＝段號（精簡時 1＝上一個、2＝下一個）；nil＝換到下一段（列本身按 Enter／A）
function Panel:pickTileset(row, k)
    if not self.editable() then return end
    local g = self:segGeom(self.tsList:cellWidth())
    local cur = MODE_AT[self:tsMode(row.ts)]
    local to = k
    if not k or g.compact then to = k == 1 and (cur + 1) % 3 + 1 or cur % 3 + 1 end
    self:put("tilesets", row.ts, MODES[to], self:tsBase(row.ts))
    self.tsList:setItems(self.tsList:getItems()) -- revision 加一：可見列重綁（VirtualList.lua:78-86）
end

-- 「其他圖塊組」改了：沒列名的圖塊組跟著變；草稿裡變得跟新的預設一樣的拿掉（存檔時只列例外）
function Panel:putNT(v)
    self:put("rules", "NewTilesets", v, self.base.rules.NewTilesets)
    for ts, m in pairs(self.edit.tilesets) do
        if m == self:tsBase(ts) then self:put("tilesets", ts, m, m) end
    end
    self.tsList:setItems(self.tsList:getItems())
end

-- 鍵盤／手把：左右在「列、第 1 段…最後一段」之間移（到邊交回框架），Enter／空白／A 選游標那段；換列保留段號
function Panel:tsKey(list, key, row)
    if not row then return false end
    local g = self:segGeom(list:cellWidth())
    local n = g.compact and 2 or g.n
    local seg = math.min(self.tsSeg or 0, n)
    if key == Keyboard.KEY_RIGHT then
        if seg >= n then return false end
        self.tsSeg = seg + 1
    elseif key == Keyboard.KEY_LEFT then
        if seg <= 0 then return false end
        self.tsSeg = seg - 1
    elseif key == Keyboard.KEY_RETURN or key == Keyboard.KEY_NUMPADENTER or key == Keyboard.KEY_SPACE then
        self:pickTileset(row, seg > 0 and seg or nil)
    else
        return false
    end
    return true
end

-- 焦點框：游標在段上時框那一段，在列上框整列（Focus 讀 focusRect；cell 在 x＝0，VirtualList.lua:211-212）
function Panel:tsFocusRect(list)
    local i, w = list:getSelectedIndex(), list:cellWidth()
    if not i then return 0, 0, list.width, list.height end
    local y = list.padding + (i - 1) * (list.rowHeight + list.padding) - list.scrollOffset
    local g = self:segGeom(w)
    local seg = math.min(self.tsSeg or 0, g.compact and 2 or g.n)
    if seg == 0 or g.cw <= 0 then return 0, y, w, list.rowHeight end
    local x, sw = g.x, math.min(self.fh, g.cw)
    if not g.compact then
        x, sw = g.x + g[seg].x, g[seg].w
    elseif seg == 2 then
        x = g.x + g.cw - sw
    end
    return x, y + 2, sw, list.rowHeight - 4
end

-- ----- 逐項頁：容量、搜尋、清單（已設的在前、搜到可加的在後）；點一列開編輯器 -----

local function itemName(ft)
    local item = B.Cost.itemOf(ft)
    return item and item:getDisplayName() or tostring(ft)
end

local function perkName(id)
    local p = Perks.FromString(id) -- 認不得回 Perks.MAX（同 Policy 的 perkOk）
    return p and p ~= Perks.MAX and p ~= Perks.None and PerkFactory.getPerkName(p) or id
end

-- 技能下拉：原版技能頁同一份清單（ISCharacterInfo.lua:268-272：父類別是 None 的是分類，不列）；id＝Perk 的 toString
local function perkOptions()
    local out, list = {}, PerkFactory.PerkList
    for i = 0, list:size() - 1 do
        local perk = list:get(i)
        if perk:getParent() ~= Perks.None then
            local name = perk:getName()
            out[#out + 1] = { id = tostring(perk), label = name, key = string.lower(name) }
        end
    end
    W.sortByKey(out)
    return out
end

-- { [fullType] = 數量 } → 「名稱 數量 · …」照名稱排；byUse 裡的數量是次數，寫「名稱 N 次」
local function itemsText(items, byUse)
    local out = {}
    for ft, n in pairs(items or EMPTY) do
        local s = itemName(ft)
        out[#out + 1] = { key = string.lower(s), s = byUse and byUse[ft] and getText("IGUI_MBLD_UseCount", s, tostring(n))
            or s .. " " .. tostring(n) }
    end
    W.sortByKey(out)
    for i, o in ipairs(out) do out[i] = o.s end
    return table.concat(out, getText("IGUI_MBLD_Sep"))
end

-- Items 的 open 在畫面上跟三段的「所有人」同一個字
local function whoLabel(who)
    return getText("IGUI_MBLD_Admin_Mode_" .. (who == "open" and "all" or who))
end

-- 編輯器欄位 → 一筆字串（沒寫任何設定＝""，存檔時拿掉）
local function partOf(cur)
    local f = { cur.name }
    if cur.who then f[#f + 1] = cur.who end
    if cur.perk then f[#f + 1] = cur.perk .. ":" .. tostring(cur.level or 0) end
    local m = {}
    for _, r in ipairs(cur.rows) do
        local ft, c = trim(r.ft), trim(r.cnt)
        if ft ~= "" or c ~= "" then m[#m + 1] = ft .. (r.use and "-use:" or ":") .. c end
    end
    if #m > 0 then f[#f + 1] = table.concat(m, "+") end
    return #f > 1 and table.concat(f, "|") or ""
end

-- 這一列的物品一件幾次（不能照次數收的是 false，Cost.per），是不是一定要收整件（倍率 0 也照收、拆掉拿得回的，cur.floor）
local function unitOf(cur, r)
    local ft = trim(r.ft)
    return ft:match("^[%w_%-]+%.[%w_%-]+$") and B.Cost.per[ft] or false, cur.floor[ft] ~= nil
end

-- 換了物品：新的不能照次數收就換回「件」
local function setFt(cur, r, ft)
    r.ft = ft
    local per, floor = unitOf(cur, r)
    if r.use and (floor or not per) then
        r.use = false
        r.unit:setSelected("item", true)
    end
end

-- 材料列先自己看（Policy.read 遇到這些只會說整筆格式錯）：回原因碼＋那一列的 fullType
local function rowsWhy(cur)
    local seen = {}
    for _, r in ipairs(cur.rows) do
        local ft, c = trim(r.ft), trim(r.cnt)
        if ft ~= "" or c ~= "" then
            if not ft:match("^[%w_%-]+%.[%w_%-]+$") or not B.Cost.itemOf(ft) then return "ITEM", ft end
            local n = tonumber(c)
            if not n or n % 1 ~= 0 or n < 1 or n > Policy.MAX_COUNT then return "COUNT", ft end
            if seen[ft] then return "DUP", ft end
            seen[ft] = true
        end
    end
end

local function whyText(why, detail)
    if why == "ITEM" or why == "COUNT" or why == "USES" or why == "FLOOR" or why == "DUP" or why == "BAG" then
        detail = (detail == nil or detail == "") and "?" or itemName(detail)
    end
    return getText("IGUI_MBLD_Admin_ItemWhy_" .. tostring(why), tostring(detail or ""))
end

function Panel:itemBase(name)
    local b = self.base
    return b.items[name] or b.bad[name] and b.bad[name].part or ""
end

function Panel:itemPart(name)
    local v = self.edit.items[name]
    if v == nil then v = self:itemBase(name) end
    return v
end

-- 一筆的問題（給人看的一句）＋rec＋原因碼、細節；沒問題回 nil, rec（同伺服器 Policy.read＋validate）
function Panel:itemWhy(part)
    local rec, why = Policy.read(part)
    local ok, detail
    if rec then
        ok, why, detail = Policy.validate(rec)
        if ok then return nil, rec end
    end
    return whyText(why, detail), rec, why, detail
end

-- 照草稿存下去後 Items 還剩幾個位元組：沙盒原本那份的剩餘（reload 時 Policy.remaining 算一次，搜尋每打一字都會叫這裡），
-- 改到的筆照 UTF-8 位元組增減，每筆含結尾「;」
function Panel:itemsLeft()
    local left = self.base.itemsLeft
    for name, part in pairs(self.edit.items) do
        local old = self:itemBase(name)
        left = left - (part == "" and 0 or Policy.bytes(part) + 1) + (old == "" and 0 or Policy.bytes(old) + 1)
    end
    return left
end

-- 搜尋可加的圖：完整圖名（不在目錄的也算）、有名稱的項目（顯示名｜原名）、圖塊組名命中就列它能蓋的全部；最多 FIND_MAX 張
function Panel:findSprites(q)
    local out, seen = {}, {}
    local function add(name, kind)
        if #out < FIND_MAX and not seen[name] then
            seen[name] = true
            out[#out + 1] = { name = name, kind = kind }
        end
    end
    if Policy.validate({ name = q }) then add(q, nil) end -- 完整圖名照伺服器同一套驗：多格家具的非原點片這類不列
    if not self.ready then return out end
    local ql = string.lower(q)
    local keys, items, kinds = Index.nameKey, Index.nameItem, Index.nameKind
    for i = 1, keys.n do
        if #out >= FIND_MAX then break end
        if Entry.BUILDABLE[kinds[i]] and string.find(keys[i], ql, 1, true) then add(items[i], kinds[i]) end
    end
    keys = Index.setKey
    for i = 1, keys.n do
        if #out >= FIND_MAX then break end
        if string.find(keys[i], ql, 1, true) then
            local ts = Index.setName[i]
            for _, kind in ipairs(Entry.KINDS or EMPTY) do
                local b = Entry.BUILDABLE[kind] and Index.bucket[kind] and Index.bucket[kind][ts]
                for j = 1, b and b.n or 0 do add(b[j], kind) end
            end
        end
    end
    return out
end

function Panel:itemSummary(rec)
    local out = {}
    if rec.who then out[#out + 1] = whoLabel(rec.who) end
    if rec.perk then out[#out + 1] = perkName(rec.perk) .. " " .. tostring(rec.level) end
    if rec.items then out[#out + 1] = itemsText(rec.items, rec.byUse) end
    return table.concat(out, getText("IGUI_MBLD_Sep"))
end

function Panel:buildItems()
    if not self.itemList then return end
    local q = trim(self.itemFilter:getText())
    local ql = string.lower(q)
    local names, rows, have = {}, {}, {}
    for _, t in ipairs({ self.base.items, self.base.bad, self.edit.items }) do
        for name in pairs(t) do names[name] = true end
    end
    -- 搜尋每打一字就重列：同一筆字串的驗證結果記著（reload 時清掉）
    local memo = self.whyMemo or {}
    self.whyMemo = memo
    for name in pairs(names) do
        local part = self:itemPart(name)
        if part ~= "" then
            have[name] = true
            local m = memo[part]
            if not m then
                m = { self:itemWhy(part) }
                memo[part] = m
            end
            local why, rec = m[1], m[2]
            local label = Names.of(name, rec and rec.kind) or name
            if ql == "" or string.find(string.lower(label .. "|" .. name), ql, 1, true) then
                rows[#rows + 1] = { name = name, key = string.lower(label), label = label,
                    sub = why or (name .. getText("IGUI_MBLD_Sep") .. self:itemSummary(rec)), bad = why ~= nil }
            end
        end
    end
    W.sortByKey(rows)
    if q ~= "" then
        for _, f in ipairs(self:findSprites(q)) do
            if not have[f.name] then
                rows[#rows + 1] = { name = f.name, add = true, sub = f.name,
                    label = getText("IGUI_MBLD_Admin_ItemsAdd", Names.of(f.name, f.kind) or f.name) }
            end
        end
    end
    self.itemList:setItems(rows)
    local empty = #rows == 0 and getText(q == "" and "IGUI_MBLD_Admin_ItemsEmpty" or "IGUI_MBLD_Admin_ItemsNone") or nil
    self.itemEmpty = empty and paragraphs(self.UI, empty, self.innerW, self.font) or nil
    self:noteItems()
    self:syncItems()
end

-- 最上面一行：還能存多少；滿了用錯誤色
function Panel:noteItems()
    local left = self:itemsLeft()
    local s = left > 0 and getText("IGUI_MBLD_Admin_ItemsRoom", tostring(math.floor(left / 60)), tostring(left))
        or getText("IGUI_MBLD_Admin_ItemsFull", tostring(Policy.MAX))
    self.itemNote = self.UI.Text.fit(s, self.innerW, self.font)
    self.itemNoteColor = left > 0 and self.colors.textMuted or self.colors.errorText
end

function Panel:pickItem(row)
    if not row then return end
    if row.add and self:itemsLeft() < #row.name + 8 then -- 最短的一筆（圖名|admin;）也放不下
        self.error = getText("IGUI_MBLD_Admin_ItemsFull", tostring(Policy.MAX))
        self:setStatus()
        return
    end
    self:openItem(row.name)
end

function Panel:openItem(name)
    local cur = self.edit.items[name] ~= nil and self.curs[name]
    if not cur then
        local part = self:itemPart(name)
        cur = { name = name, rows = {}, level = 0 }
        local why, rec
        if part ~= "" then why, rec = self:itemWhy(part) end
        local probe = { name = name } -- 圖本身能不能設（同伺服器 Policy.validate：不存在、不能蓋、非原點片都不行）
        if not Policy.validate(probe) or part ~= "" and not rec then
            cur.broken = part ~= "" and part or name -- 認不得的圖、整筆格式壞：只能刪
            cur.text = why or whyText("NAME", nil)
        else
            local spr = Entry.sprite(name)
            cur.kind = probe.kind
            cur.sprites = {}
            for j, o in ipairs(Entry.cells(spr)) do cur.sprites[j] = o[4] end
            cur.floor = Policy.floorOf(cur.kind, cur.sprites)
            local auto = B.Cost.sum(B.Cost.forCells(cur.kind, cur.sprites, 1))
            cur.auto, cur.autoUses = auto.items, auto.uses
            if rec then
                cur.who, cur.perk, cur.level = rec.who, rec.perk, rec.level or 0
                local byUse = rec.byUse or EMPTY
                for ft, n in pairs(rec.items or EMPTY) do
                    cur.rows[#cur.rows + 1] = { key = ft, ft = ft, cnt = tostring(n), use = byUse[ft] == true }
                end
                for ft, n in pairs(rec.dups or EMPTY) do -- 同一種又寫件又寫次：兩列都列出來，標錯讓管理員挑
                    cur.rows[#cur.rows + 1] = { key = ft, ft = ft, cnt = tostring(n), use = not byUse[ft] }
                end
                W.sortByKey(cur.rows)
            end
        end
        self.curs[name] = cur
    end
    self.cur = cur
    self:buildEditor()
    self:checkItem(true)
    self:syncItems()
end

function Panel:closeItem()
    self.cur = nil
    self:buildItems()
end

function Panel:deleteItem()
    local name = self.cur.name
    self.curs[name] = nil
    self:put("items", name, "", self:itemBase(name))
    self:closeItem()
end

-- 第一次按：從自動算的材料開始改（數量照倍率 1、最多 6 種）；之後每按一次加一列空白
function Panel:addRow()
    local rows = self.cur.rows
    if #rows >= ROW_MAX then return end
    local first = #rows == 0
    if first then
        for ft, n in pairs(self.cur.auto or EMPTY) do
            rows[#rows + 1] = { key = ft, ft = ft, cnt = tostring(math.min(n, Policy.MAX_COUNT)) }
        end
        W.sortByKey(rows)
        for i = #rows, ROW_MAX + 1, -1 do rows[i] = nil end
    end
    if not first or #rows == 0 then rows[#rows + 1] = { ft = "", cnt = "" } end
    self:buildEditor()
    self:checkItem()
end

function Panel:removeRow(i)
    table.remove(self.cur.rows, i)
    self:buildEditor()
    self:checkItem()
end

-- 材料欄旁的放大鏡：框架的物品挑選疊層蓋住視窗內容區，挑到的 fullType 填進那一列
function Panel:pickMaterial(i)
    local UI, win = self.UI, self.win
    if not self.picker then
        self.picker = UI.ItemPicker.new({ theme = self.theme, font = self.font, title = getText("IGUI_MBLD_Admin_ItemPickMat"),
            target = self, onPick = function(t, rec) t:setMaterial(rec.fullType) end })
        -- 疊層的背板用 surface 色，深色主題 a=0.8，底下編輯器的字會透上來（E2E f1130pui-b6 截圖）：先鋪一層不透明的同色
        local pre, bg = self.picker.prerender, self.colors.surface
        self.picker.prerender = function(pk)
            pk:drawRect(0, 0, pk.width, pk.height, 1, bg.r, bg.g, bg.b)
            pre(pk)
        end
        win:addChild(self.picker)
        -- 疊層開著時頁面的控制項不該被方向鍵走到（ARCHITECTURE §3.14 焦點接線）
        win.keyboardTargets = function(w)
            if self.picker:isOpen() then return self.picker:keyboardTargets() end
            return UI.Focus.collectTargets(w)
        end
    end
    self.pickRow = i
    local top = win:contentTop()
    self.picker:setX(0)
    self.picker:setY(top)
    self.picker:resize(win.width, win.height - top)
    self.picker:open()
end

function Panel:setMaterial(ft)
    local r = self.cur and self.editable() and self.cur.rows[self.pickRow]
    if not r then return end
    setFt(self.cur, r, ft)
    r.ftField:setText(ft) -- setText 不觸發 onChange
    self:checkItem()
end

-- 欄位改了：重組這一筆、驗、放進草稿；錯的那一格標紅（setInvalid 也是鍵盤焦點的說明）。opened＝剛打開、還沒改：只驗不放
-- （重組會照名稱重排，壞筆放進草稿就擋住整個面板的套用）
function Panel:checkItem(...)
    local opened = ...
    local cur = self.cur
    if not cur or cur.broken then
        if cur then cur.bad = true end
        self:layoutEditor()
        return
    end
    local part = partOf(cur)
    local why, detail = rowsWhy(cur)
    local text, rec
    if why then
        text = whyText(why, detail)
    elseif part ~= "" then
        text, rec, why, detail = self:itemWhy(part)
        if not text then part = Policy.encode({ [cur.name] = rec }):sub(1, -2) end
    end
    cur.bad = text ~= nil
    cur.text = text or getText(part == "" and "IGUI_MBLD_Admin_ItemNothing" or "IGUI_MBLD_Admin_ItemOk")
    for _, r in ipairs(cur.rows) do
        local mine = trim(r.ft) == (detail or false)
        if r.ftField then
            r.ftField:setInvalid(mine and (why == "ITEM" or why == "DUP" or why == "USES" or why == "FLOOR" or why == "BAG"), text)
            r.cntField:setInvalid(mine and why == "COUNT", text)
        end
    end
    if not opened then self:put("items", cur.name, part, self:itemBase(cur.name)) end
    self:noteItems()
    self:layoutEditor()
    self:syncUnits()
    self:noteMaterials()
end

-- 每列的「件／次」：能照次數收的才有得選（已經寫成次的照列，才換得回件），其他只畫「件」（buildEditor 的 body.render）。
-- 一定要收整件的停在「件」、變灰，提示寫原因
function Panel:syncUnits()
    local cur, on, changed = self.cur, self.editable(), false
    if not cur or cur.broken then return end
    for _, r in ipairs(cur.rows) do
        if r.unit then
            local per, floor = unitOf(cur, r)
            local show = per ~= false or r.use == true
            changed = changed or r.unit:isVisible() ~= show
            r.unit:setVisible(show)
            r.unit:setEnabled(on and (r.use or not floor))
            r.unit:setTooltip(floor and getText("IGUI_MBLD_Admin_ItemUseFloor", itemName(trim(r.ft)))
                or getText("IGUI_MBLD_Admin_ItemUnit"))
        end
    end
    if changed and self.UI.Focus and self.UI.Focus.invalidate then self.UI.Focus.invalidate(self.win) end
end

-- 材料列下面的說明：照次數收的一件幾次、自動算的價、下限；改一列就重算
function Panel:noteMaterials()
    local cur, notes = self.cur, {}
    for _, r in ipairs(cur.rows) do
        local per, floor = unitOf(cur, r)
        if per and floor then
            notes[#notes + 1] = getText("IGUI_MBLD_Admin_ItemUseFloor", itemName(trim(r.ft)))
        elseif per and r.use then
            notes[#notes + 1] = getText("IGUI_MBLD_Admin_ItemUseNote", itemName(trim(r.ft)), tostring(per))
        end
    end
    for _, m in ipairs({ { cur.auto, "IGUI_MBLD_Admin_ItemAutoCost", cur.autoUses }, { cur.floor, "IGUI_MBLD_Admin_ItemFloor" } }) do
        local parts = { itemsText(m[1], nil) }
        if parts[1] == "" then parts[1] = nil end
        -- 耗材照自動算（覆寫改不到）：天然地面的袋子不開硬核也收，寫出來管理員才知道
        for key, n in pairs(m[3] or EMPTY) do
            parts[#parts + 1] = getText("IGUI_MBLD_UseCount", B.Messages.useName(key), tostring(n))
        end
        if parts[1] then notes[#notes + 1] = getText(m[2], table.concat(parts, getText("IGUI_MBLD_Sep"))) end
    end
    notes[#notes + 1] = getText("IGUI_MBLD_Admin_ItemMatNote")
    cur.notes = paragraphs(self.UI, table.concat(notes, "\n"), self.edW, self.font)
    self.edBody:setHeight(self.edNoteY + #cur.notes * self.fh + GAP)
end

-- 編輯器上方那兩行（錯誤或「沒問題」）
function Panel:layoutEditor()
    local cur = self.cur
    if not cur then return end
    local lines = twoLines(self.UI, cur.text or "", self.edW or self.innerW, self.font)
    cur.lines, cur.color = lines, cur.bad and self.colors.errorText or self.colors.textMuted
end

function Panel:buildEditor()
    local UI, theme, font, fh, c = self.UI, self.theme, self.font, self.fh, self.colors
    local pane, cur = self.panes.items, self.cur
    UI.Dropdown.close(self.win)
    if self.edBox then pane:removeChild(self.edBox) end
    local box = UI.ScrollPanel.new({ x = PAD, y = self.itemTop, width = self.innerW, height = pane.height - self.itemTop,
        theme = theme })
    pane:addChild(box)
    local cw = box:contentWidth()
    local body = ISPanel:new(0, 0, cw, 1) -- 先加：畫在控制項底下
    body:initialise()
    body.background = false
    box:addChild(body)
    local texts, ctls, y = {}, {}, 0
    local itemUnit = getText("IGUI_MBLD_Admin_ItemUnit_item")
    local function text(s, ty, col) texts[#texts + 1] = { s = s, y = ty, c = col } end
    local function add(ctl)
        box:addChild(ctl)
        ctls[#ctls + 1] = ctl
        return ctl
    end
    local btnH = fh + 10
    add(UI.Button.new({ x = 0, y = 0, height = btnH, title = getText("IGUI_MBLD_Admin_ItemBack"), style = "ghost", theme = theme,
        target = self, onClick = function(t) t:closeItem() end }))
    local del = add(UI.Button.new({ x = 0, y = 0, height = btnH, title = getText("IGUI_MBLD_Admin_ItemDelete"), style = "danger",
        theme = theme, target = self, onClick = function(t) t:deleteItem() end }))
    del:setX(cw - del.width)
    y = btnH + GAP
    text(UI.Text.fit(Names.of(cur.name, cur.kind) or cur.name, cw, font), y, c.text)
    y = y + fh
    text(UI.Text.fit(cur.kind and (cur.name .. getText("IGUI_MBLD_Sep") .. Names.kind(cur.kind)) or cur.name, cw, font), y,
        c.textMuted)
    y = y + fh + GAP
    cur.statusY = y
    y = y + 2 * fh + GAP
    self.edLevel, self.edMore = nil, nil
    if cur.broken then
        for _, line in ipairs(paragraphs(UI, cur.broken, cw, font)) do
            text(line, y, c.textMuted)
            y = y + fh
        end
    else
        local ddW = math.floor(cw * 0.45) -- 同規則頁的比例
        local function labeled(label, ctl)
            ctl._focusLabel = label
            text(UI.Text.fit(label, cw - ddW - GAP, font), y + math.floor((ctl.height - fh) / 2), c.text)
            add(ctl)
            y = y + ctl.height + GAP
        end
        local who = { { id = "tileset", label = getText("IGUI_MBLD_Admin_ItemWho_tileset") } }
        for _, id in ipairs({ "open", "admin", "off" }) do who[#who + 1] = { id = id, label = whoLabel(id) } end
        labeled(getText("IGUI_MBLD_Admin_ItemWho"), UI.Dropdown.new({ x = cw - ddW, y = y, width = ddW, options = who,
            selected = cur.who or "tileset", theme = theme, target = self,
            onChange = function(t, id)
                t.cur.who = id ~= "tileset" and id or nil
                t:checkItem()
            end }))
        local perks = { { id = "auto", label = getText("IGUI_MBLD_Admin_ItemAuto") } }
        for _, o in ipairs(perkOptions()) do perks[#perks + 1] = o end
        labeled(getText("IGUI_MBLD_Admin_ItemSkill"), UI.Dropdown.new({ x = cw - ddW, y = y, width = ddW, options = perks,
            selected = cur.perk or "auto", theme = theme, target = self,
            onChange = function(t, id)
                t.cur.perk = id ~= "auto" and id or nil
                t.edLevel:setEnabled(t.editable() and t.cur.perk ~= nil)
                t:checkItem()
            end }))
        self.edLevel = add(UI.SliderRow.new({ x = 0, y = y, width = cw, label = getText("IGUI_MBLD_Admin_ItemLevel"),
            labelWidth = cw - ddW, min = 0, max = Policy.MAX_LEVEL, step = 1, value = cur.level or 0, theme = theme,
            target = self, onChange = function(t, v)
                t.cur.level = math.floor(v + 0.5)
                t:checkItem()
            end }))
        y = y + self.edLevel.height + GAP * 2
        text(UI.Text.fit(getText("IGUI_MBLD_Admin_ItemMaterials"), cw / 2, font), y + 5, c.text)
        self.edMore = add(UI.Button.new({ x = 0, y = y, height = btnH, theme = theme, target = self,
            title = getText(#cur.rows == 0 and "IGUI_MBLD_Admin_ItemCustomMat" or "IGUI_MBLD_Admin_ItemAddMat"),
            onClick = function(t) t:addRow() end }))
        self.edMore:setX(cw - self.edMore.width)
        y = y + btnH + GAP
        local cntW, rmW = 4 * fh, btnH
        local pickW = UI.ItemPicker and btnH or 0 -- 舊框架沒有物品挑選疊層：只能手打
        local units = { { id = "item", label = itemUnit },
            { id = "use", label = getText("IGUI_MBLD_Admin_ItemUnit_use") } }
        for i, r in ipairs(cur.rows) do
            r.unit = UI.Dropdown.new({ x = 0, y = y, options = units, selected = r.use and "use" or "item", theme = theme,
                target = self, onChange = function(t, id)
                    r.use = id == "use"
                    t:checkItem()
                end })
            r.unit._focusLabel = getText("IGUI_MBLD_Admin_ItemUnit")
            local unitW = r.unit.width -- 沒給寬度＝照最長的選項
            local ftW = cw - cntW - unitW - rmW - 3 * GAP - (pickW > 0 and pickW + GAP or 0)
            r.ftField = add(UI.TextField.new({ x = 0, y = y, width = ftW, text = r.ft,
                placeholder = "Base.Plank", theme = theme, onChange = function(_, s)
                    setFt(cur, r, s)
                    self:checkItem()
                end }))
            if pickW > 0 then
                local pick = add(UI.Button.new({ x = ftW + GAP, y = y, width = pickW, height = r.ftField.height, title = "",
                    icon = "search", style = "ghost", theme = theme, target = self, onClick = function(t) t:pickMaterial(i) end }))
                pick:setTooltip(getText("IGUI_MBLD_Admin_ItemPickMat"))
                pick._focusLabel = getText("IGUI_MBLD_Admin_ItemPickMat")
            end
            r.cntField = add(UI.TextField.new({ x = cw - cntW - unitW - rmW - 2 * GAP, y = y, width = cntW, text = r.cnt, onlyNumbers = true,
                maxLength = 3, theme = theme, onChange = function(_, s)
                    r.cnt = s
                    self:checkItem()
                end }))
            r.unit:setX(cw - unitW - rmW - GAP)
            r.unit:setHeight(r.ftField.height)
            add(r.unit)
            local rm = add(UI.Button.new({ x = cw - rmW, y = y, width = rmW, height = r.ftField.height, title = "", icon = "close",
                style = "ghost", theme = theme, target = self, onClick = function(t) t:removeRow(i) end }))
            rm:setTooltip(getText("IGUI_MBLD_Admin_ItemRemoveMat"))
            rm._focusLabel = getText("IGUI_MBLD_Admin_ItemRemoveMat")
            y = y + r.ftField.height + 2
        end
        y = y + GAP
    end
    body:setHeight(y + GAP) -- 說明的高度另算（noteMaterials）
    self.edBox, self.edCtls, self.edW, self.edBody, self.edNoteY = box, ctls, cw, body, y
    body.render = function(el)
        for i = 1, #texts do
            local t = texts[i]
            el:drawText(t.s, 0, t.y, t.c.r, t.c.g, t.c.b, t.c.a or 1, font)
        end
        local st = self.cur
        if st and st.lines then
            local k = st.color
            for i, s in ipairs(st.lines) do el:drawText(s, 0, st.statusY + (i - 1) * fh, k.r, k.g, k.b, k.a or 1, font) end
        end
        local m = c.textMuted
        for i, s in ipairs(st and st.notes or EMPTY) do el:drawText(s, 0, y + (i - 1) * fh, m.r, m.g, m.b, m.a or 1, font) end
        for _, r in ipairs(st and st.rows or EMPTY) do -- 只能收件的列：沒有下拉，寫一個字
            if r.unit and not r.unit:isVisible() then
                el:drawText(itemUnit, r.unit.x + 10, r.unit.y + math.floor((r.unit.height - fh) / 2),
                    m.r, m.g, m.b, m.a or 1, font)
            end
        end
    end
    self.itemsShown = nil -- 換了一批控制項：焦點目標重算
    self:syncItems()
end

-- 清單／編輯器誰顯示；送出中鎖住編輯器
function Panel:syncItems()
    if not self.itemList then return end
    local editing = self.cur ~= nil
    self.itemFilter:setVisible(not editing)
    self.itemList:setVisible(not editing)
    if self.edBox then self.edBox:setVisible(editing) end
    if not editing and self.edBox then
        self.panes.items:removeChild(self.edBox)
        self.edBox, self.edCtls, self.edLevel, self.edMore = nil, nil, nil, nil
    end
    local on = self.editable()
    for _, ctl in ipairs(self.edCtls or EMPTY) do ctl:setEnabled(on) end
    if self.edLevel then self.edLevel:setEnabled(on and self.cur.perk ~= nil) end
    if self.edMore then self.edMore:setEnabled(on and #self.cur.rows < ROW_MAX) end
    self:syncUnits()
    if self.itemsShown ~= editing and self.UI.Focus and self.UI.Focus.invalidate then
        self.itemsShown = editing
        self.UI.Focus.invalidate(self.win)
    end
end

-- ----- 規則頁：勾選框、下拉、滑桿，名稱與說明用沙盒頁的翻譯 -----

local function stepped(v, step)
    if step == math.floor(step) then return math.floor(v + 0.5) end
    return math.floor(v * 100 + 0.5) / 100
end

function Panel:buildRules(pane)
    local UI, theme, font, fh = self.UI, self.theme, self.font, self.fh
    local box = UI.ScrollPanel.new({ x = PAD, y = 0, width = pane.width - 2 * PAD, height = pane.height, theme = theme })
    pane:addChild(box)
    local cw = box:contentWidth()
    local body = ISPanel:new(0, 0, cw, 1) -- 先加：畫在控制項底下
    body:initialise()
    body.background = false
    box:addChild(body)
    local texts, y = {}, GAP
    self.ruleCtl = {}
    for _, r in ipairs(Admin.RULES) do
        local key, name = r.key, "Sandbox_MinidoracatBuilder_" .. r.key
        local label = getText(name)
        local ctl
        if r.kind == "bool" then
            ctl = UI.Checkbox.new({ x = 0, y = y, width = cw, label = label, theme = theme, target = self,
                onChange = function(t, checked)
                    t:put("rules", key, checked == true, t.base.rules[key])
                    if key == "FiniteWellWater" then t:buildKinds() end -- 水井那列的有限水／無限水（Admin.kindLabel）
                end })
        elseif r.kind == "enum" then
            local opts = {}
            for v = 1, r.count do opts[v] = { id = v, label = getText(name .. "_option" .. v) } end
            local ddW = math.floor(cw * 0.45)
            ctl = UI.Dropdown.new({ x = cw - ddW, y = y, width = ddW, options = opts, selected = r.default, theme = theme,
                target = self, onChange = function(t, id) t:put("rules", key, id, t.base.rules[key]) end })
            ctl._focusLabel = label
            texts[#texts + 1] = { s = UI.Text.fit(label, cw - ddW - GAP, font), y = y + math.floor((ctl.height - fh) / 2),
                c = self.colors.text }
        else
            ctl = UI.SliderRow.new({ x = 0, y = y, width = cw, label = label, labelWidth = math.floor(cw * 0.45),
                min = r.min, max = r.max, step = r.step, value = r.default, theme = theme, target = self,
                onChange = function(t, v) t:put("rules", key, stepped(v, r.step), t.base.rules[key]) end })
        end
        box:addChild(ctl)
        self.ruleCtl[key] = ctl
        y = y + ctl.height + 2
        local desc = getText(name .. "_tooltip")
        if r.note then desc = getText(r.note) .. "\n" .. desc end
        for _, line in ipairs(paragraphs(UI, desc, cw, font)) do
            texts[#texts + 1] = { s = line, y = y, c = self.colors.textMuted }
            y = y + fh
        end
        y = y + GAP * 2
    end
    -- 最下面的伺服器紀錄接在這後面；字串與 body 高度由 layoutLedgers 照狀態重組
    self.ruleTexts, self.ruleN, self.ruleBody, self.ruleW, self.ledgerTop = texts, #texts, body, cw, y
    self:layoutLedgers()
    body.render = function(el)
        for i = 1, #texts do
            local t = texts[i]
            el:drawText(t.s, 0, t.y, t.c.r, t.c.g, t.c.b, t.c.a or 1, font)
        end
    end
end

-- 規則頁最下面的「伺服器紀錄」：標題（一般文字色）、每本帳本一行或讀取中／沒有回報、一段說明（textMuted）。
-- 狀態變了才重組（onLedgers、askLedgers、pump），render 只畫 texts；長行照內容寬換行
function Panel:layoutLedgers()
    local texts = self.ruleTexts
    if not texts then return end -- 規則頁還沒建好
    for i = #texts, self.ruleN + 1, -1 do texts[i] = nil end
    local UI, font, fh, cw, c = self.UI, self.font, self.fh, self.ruleW, self.colors
    local state = Admin.ledgerState(getTimestampMs())
    self.ledgerShown = state
    local y = self.ledgerTop
    texts[#texts + 1] = { s = UI.Text.fit(getText("IGUI_MBLD_Admin_Ledgers"), cw, font), y = y, c = c.text }
    y = y + fh + 2
    local function add(s)
        for _, line in ipairs(paragraphs(UI, s, cw, font)) do
            texts[#texts + 1] = { s = line, y = y, c = c.textMuted }
            y = y + fh
        end
    end
    if state == "rows" then
        for _, s in ipairs(Admin.ledger.rows) do add(s) end
    else
        add(getText(state == "wait" and "IGUI_MBLD_Admin_LedgersLoading" or "IGUI_MBLD_Admin_LedgersNoReply"))
    end
    y = y + GAP
    add(getText("IGUI_MBLD_Admin_LedgersNote"))
    self.ruleBody:setHeight(y + GAP)
end

-- 控制項照草稿顯示（不回呼）；送出中整面鎖住
function Panel:syncControls()
    local editable = self.editable()
    for _, r in ipairs(Admin.RULES) do
        local ctl, v = self.ruleCtl[r.key], self:rule(r.key)
        if r.kind == "bool" then
            ctl:setChecked(v == true, true)
        elseif r.kind == "enum" then
            ctl:setSelected(math.floor((tonumber(v) or r.default) + 0.5), true)
        else
            ctl:setValue(tonumber(v) or r.default, true)
        end
        ctl:setEnabled(editable)
    end
    self.kindNav:refresh()
    self.srcNav:refresh()
    self.ntNav:refresh()
    self.tsList:setItems(self.tsList:getItems())
    self:syncItems()
end

-- ----- 草稿與狀態列 -----

-- 七個字串整串比：別人改了哪一個都算過期
local RAW_KEYS = { "DisabledSources", "AdminSources", "DisabledTilesets", "AdminTilesets", "OpenTilesets", "AdminKinds", "Items" }

-- 從 SandboxVars 重讀。自己的套用成功、按「還原」：草稿清掉。重新打開面板、設定被別人或快捷鈕改了：keep＝true，草稿只留
-- 和新值還不一樣的項目（不然開關照舊值畫，按套用時又把剛改的蓋回去；關掉再開不丟還沒套用的改動）
-- 解碼同伺服器（Policy.tier）：關 > 只給管理員 > 開放；圖塊組沒列名的照 NewTilesets
function Panel:reload(...)
    local keep = ...
    local s, old = Entry.settings(), keep and self.edit
    local b = { kinds = {}, src = {}, ts = {}, rules = {}, items = {}, bad = {}, raw = {} }
    for _, k in ipairs(RAW_KEYS) do b.raw[k] = s[k] or "" end
    local adminK = parseSet(s.AdminKinds)
    for _, k in ipairs(Entry.KINDS or EMPTY) do
        b.kinds[k] = Entry.kindSet(k, s) == false and "off" or adminK[k] and "admin" or "all"
    end
    for _, m in ipairs({ { b.src, "AdminSources", "admin" }, { b.src, "DisabledSources", "off" },
        { b.ts, "OpenTilesets", "all" }, { b.ts, "AdminTilesets", "admin" }, { b.ts, "DisabledTilesets", "off" } }) do
        for id in pairs(parseSet(s[m[2]])) do m[1][id] = m[3] end
    end
    local map, bad = Policy.check(s.Items)
    -- 同一張圖有合法的筆、或好幾筆都壞：列現行設定（給誰、技能、材料可能來自不同筆；草稿同寫法，不含結尾「;」），只改一欄
    -- 存回去，其他欄才會和現在生效的一樣。只有一筆壞的照原文列，標出哪裡壞
    local live, many = Policy.parse(s.Items), {}
    for name in pairs(map) do many[name] = true end
    for _, x in ipairs(bad) do
        local name = partName(x.part)
        local old = b.bad[name]
        if old then many[name] = true end
        -- 都沒生效時不留寫 open 的那筆（改好技能就會放寬），除非每一筆都是
        if not old or (Policy.read(old.part) or EMPTY).who == "open" then b.bad[name] = x end
    end
    for name in pairs(many) do
        if live[name] then b.items[name] = Policy.encode({ [name] = live[name] }):sub(1, -2) end
    end
    for _, r in ipairs(Admin.RULES) do
        local v = s[r.key]
        if v == nil then v = r.default end
        b.rules[r.key] = v
    end
    b.rules.NewTilesets = tonumber(s.NewTilesets) or 1
    b.itemsLeft = Policy.remaining(b.raw.Items)
    self.base, self.whyMemo = b, nil
    self.edit = { kinds = {}, sources = {}, tilesets = {}, items = {}, rules = {} }
    local n = 0
    if old then
        -- rules 先：圖塊組的原值照草稿裡的 NewTilesets
        for _, part in ipairs({ "rules", "kinds", "sources", "tilesets", "items" }) do
            for id, v in pairs(old[part]) do
                local cur = part == "sources" and self:srcMode(id) or part == "tilesets" and self:tsBase(id)
                    or part == "items" and self:itemBase(id) or b[part][id]
                if not same(v, cur) then
                    self.edit[part][id] = v
                    n = n + 1
                end
            end
        end
    else
        self.cur, self.curs = nil, {} -- 草稿清掉：逐項頁回清單
    end
    self.n, self.failed, self.error = n, self.failed == true and n > 0, nil
    self:rebuild()
    self:syncControls()
    self:setStatus()
end

function Panel:rebuild()
    self.ready = catalogReady()
    self:buildKinds()
    self:buildSources()
    self:buildTilesets()
    self:buildItems()
end

-- SandboxVars 和面板讀進來的值不一樣了（別的管理員或快捷鈕改的）
function Panel:stale()
    local s, b = Entry.settings(), self.base
    for _, k in ipairs(RAW_KEYS) do
        if (s[k] or "") ~= b.raw[k] then return true end
    end
    for k, m in pairs(b.kinds) do
        if (Entry.kindSet(k, s) == false) ~= (m == "off") then return true end
    end
    for _, r in ipairs(Admin.RULES) do
        local v = s[r.key]
        if v ~= nil and not same(v, b.rules[r.key]) then return true end
    end
    return (tonumber(s.NewTilesets) or 1) ~= b.rules.NewTilesets
end

function Panel:layoutFoot()
    local x = self.foot.width - PAD - self.applyBtn.width
    self.applyBtn:setX(x)
    self.revertBtn:setX(x - GAP - self.revertBtn.width)
end

-- 設計稿的四態：clean／dirty／sending／failed，另加沒有權限與套用前就被擋下（error）
function Panel:setStatus()
    local c = self.colors
    self.allowed = Admin.canManage()
    local sending = Admin.pending ~= nil
    local text, color
    if not self.allowed then
        text, color = getText("IGUI_MBLD_Admin_NoPermission"), c.errorText
    elseif sending then
        text, color = getText("IGUI_MBLD_Admin_Sending"), c.textMuted
    elseif self.error then
        text, color = self.error, c.errorText
    elseif self.failed then
        text, color = getText("IGUI_MBLD_Admin_Failed"), c.errorText
    elseif self.n > 0 then
        text, color = getText("IGUI_MBLD_Admin_Dirty", tostring(self.n)), c.text
    else
        text, color = getText("IGUI_MBLD_Admin_Clean"), c.textMuted
    end
    local title = getText(self.failed and not sending and "IGUI_MBLD_Admin_Retry" or "IGUI_MBLD_Admin_Apply")
    if title ~= self.applyBtn.title then
        self.applyBtn:setTitle(title) -- 沒給寬度建的按鈕 setTitle 會重算寬度（Controls.lua:260-269）：重排
        self:layoutFoot()
    end
    self.revertBtn:setEnabled(not sending and self.n > 0)
    self.applyBtn:setEnabled(self.allowed and not sending and self.n > 0)
    -- 狀態列在按鈕上面、用整個寬度，最多兩行（失敗的說明在 EN、DE、FR、PL 放在按鈕旁一行放不下：E2E admin-mp 1031c）。
    -- Text.wrap 回框架快取，只讀；超過兩行時第二行接上其餘再截
    local lines = self.UI.Text.wrap(text, self.innerW, self.font)
    local out = { lines[1] or "" }
    if #lines == 2 then
        out[2] = lines[2]
    elseif #lines > 2 then
        local rest = {}
        for i = 2, #lines do rest[#rest + 1] = lines[i] end
        out[2] = self.UI.Text.fit(table.concat(rest, " "), self.innerW, self.font)
    end
    self.statusLines = out
    self.statusColor = color
    self:fitFoot()
    if self.locked ~= sending then
        self.locked = sending
        self:syncControls()
    end
end

-- 狀態只有一行時第二行不佔高度：底部跟著長縮，內容區與貼著它底邊的清單、捲動區一起改高
function Panel:fitFoot()
    local n = #self.statusLines > 1 and 2 or 1
    if n == self.footN or not self.panes then return end
    self.footN = n
    local foot, footH = self.foot, n * self.fh + GAP + self.btnH
    local d = foot.height - footH
    foot:setY(foot:getY() + d)
    foot:setHeight(footH)
    self.revertBtn:setY(footH - self.btnH)
    self.applyBtn:setY(footH - self.btnH)
    for _, pane in pairs(self.panes) do
        local h = pane.height
        pane:setHeight(h + d)
        for _, el in pairs(pane.children) do
            if el:getY() + el.height == h then
                if el.resize then el:resize(el.width, el.height + d) else el:setHeight(el.height + d) end
            end
        end
    end
    self:layoutTs()
end

function Panel:applied(ok)
    local mine = self.sent
    self.sent = false
    if ok then
        self:reload(not mine) -- 快捷鈕的套用：面板的草稿留著，只留和新值還不一樣的
        if mine then tell(getText("IGUI_MBLD_Admin_Applied")) end
        return
    end
    if mine then
        self.failed = true
        tell(getText("IGUI_MBLD_Admin_Failed")) -- 和成功一樣跳通知：等待中關掉面板也看得到
    end
    self:setStatus()
end

function Panel:onApply()
    if self.n == 0 or Admin.pending then return end
    -- 逐項有錯先擋在這裡、說是哪一筆（Admin.apply 只回 BAD_ITEM）
    for name, part in pairs(self.edit.items) do
        local why = part ~= "" and self:itemWhy(part)
        if why then
            self.error = getText("IGUI_MBLD_Admin_ItemsBad", Names.of(name) or name, why)
            self:setStatus()
            return
        end
    end
    self.sent = true
    self.failed, self.error = false, nil
    local ok, err, key = Admin.apply(self.edit)
    if not ok then
        self.sent = false
        self.error = errText(err, key)
        self:setStatus()
    end
end

-- 狀態列的 prerender：每秒看一次權限、目錄、SandboxVars（只比對，不配置）
function Panel:pump()
    local now = getTimestampMs()
    if now < self.checkAt then return end
    self.checkAt = now + 1000
    if catalogReady() ~= self.ready then
        self:rebuild()
        self:syncControls()
    end
    if not Admin.pending and self:stale() then
        self:reload(true)
    elseif Admin.canManage() ~= self.allowed then
        self:setStatus()
    end
    if self.ruleTexts and Admin.ledgerState(now) ~= self.ledgerShown then self:layoutLedgers() end -- 等滿 5 秒沒回
end

function Panel:show(id)
    self.tab = id
    for _, t in ipairs(TABS) do self.panes[t]:setVisible(t == id) end
    self.UI.Dropdown.close(self.win)
    if id == "rules" then Admin.askLedgers(self.playerNum) end
    if id == "items" then self:buildItems() end
end

-- ----- 建面板 -----

function Panel:buildLists(bodyY, bodyH)
    local UI, theme, w, fh = self.UI, self.theme, self.w, self.fh
    local navW = function(box) return math.min(box:contentWidth(), NAV_EMS * fh) end
    local panes = {}
    for _, t in ipairs(TABS) do panes[t] = newPane(self.win, 0, bodyY, w, bodyH) end
    self.panes = panes
    -- 種類
    local box = UI.ScrollPanel.new({ x = PAD, y = 0, width = self.innerW, height = bodyH, theme = theme })
    panes.kinds:addChild(box)
    self.kindNav = UI.NavList.new({ x = 0, y = 0, width = navW(box), groups = {}, theme = theme, target = self })
    box:addChild(self.kindNav)
    -- 來源：上面一行說明
    local noteH = fh + GAP
    panes.sources.render = function(el)
        local c = self.colors.textMuted
        if self.srcNote then el:drawText(self.srcNote, PAD, 0, c.r, c.g, c.b, c.a or 1, self.font) end
    end
    box = UI.ScrollPanel.new({ x = PAD, y = noteH, width = self.innerW, height = bodyH - noteH, theme = theme })
    panes.sources:addChild(box)
    self.srcNav = UI.NavList.new({ x = 0, y = 0, width = navW(box), groups = {}, theme = theme, target = self })
    box:addChild(self.srcNav)
    -- 圖塊組：篩選欄、「其他圖塊組」一列、一行說明、清單
    self.filter = UI.TextField.new({ x = PAD, y = 0, width = self.innerW, placeholder = getText("IGUI_MBLD_Admin_Filter"),
        clearButton = true, theme = theme, onChange = function(_, text) self:filterTilesets(text) end })
    panes.tilesets:addChild(self.filter)
    -- NavList.new 當下就讀 get，那時還沒 reload（self.base 是 nil）；reload 後 syncControls 會 refresh
    local nt = function() return self.base and tonumber(self:rule("NewTilesets")) == 2 and 2 or 1 end
    local ntKey = "Sandbox_MinidoracatBuilder_NewTilesets"
    self.ntNav = UI.NavList.new({ x = PAD, y = self.filter.height + GAP, width = math.min(self.innerW, NAV_EMS * fh), theme = theme,
        target = self, groups = { { items = { { id = "NewTilesets", label = getText(ntKey),
            choice = { options = { { id = 1, label = getText(ntKey .. "_option1") }, { id = 2, label = getText(ntKey .. "_option2") } },
                get = nt, set = function(v) self:putNT(v) end, enabled = self.editable },
            switch = { get = function() return nt() == 1 end, set = function(on) self:putNT(on and 1 or 2) end,
                enabled = self.editable } } } } } })
    panes.tilesets:addChild(self.ntNav)
    local noteY = self.ntNav:getY() + self.ntNav.height + GAP
    self.tsNoteY = noteY
    panes.tilesets.render = function(el)
        local c, lines, y = self.colors.textMuted, self.tsNote or EMPTY, noteY
        if not self.tsNoteShown then
            -- 說明收起來時只留「建置中…」，畫在清單列的下面（放不下就不畫）
            local l = self.tsList
            lines, y = self.ready and EMPTY or lines, l:getY() + math.min(l:contentHeight(), l.height) + GAP
            if y + #lines * fh > el.height then return end
        end
        for i, s in ipairs(lines) do el:drawText(s, PAD, y + (i - 1) * fh, c.r, c.g, c.b, c.a or 1, self.font) end
    end
    local listY = noteY + noteH + fh
    self.tsList = UI.VirtualList.new({ x = PAD, y = listY, width = self.innerW, height = bodyH - listY,
        rowHeight = math.max(24, fh + 8), padding = 2,
        createCell = function(list)
            local cell = Cell:new(0, 0, 0, 0)
            cell.background = false
            cell.p, cell.list = self, list
            return cell
        end,
        bindCell = function(_, cell, row, index) self:bindCell(cell, row, index) end,
        unbindCell = function(_, cell) cell.row = nil end,
        -- 鍵盤 Enter／手把 A 先被 onKey 接走，走到這裡的只有滑鼠：照按下那點的段（onMouseDown 記的 x，下面包一層）
        onSelect = function(list, row)
            local k = self:segAt(self:segGeom(list:cellWidth()), list.downX or list:getMouseX())
            if k then self:pickTileset(row, k) end
        end,
        onKey = function(list, key, row) return self:tsKey(list, key, row) end,
        colors = { thumb = self.colors.textFaint, thumbHover = self.colors.textMuted, track = self.colors.hover } })
    self.tsList:initialise()
    local down = self.tsList.onMouseDown
    self.tsList.onMouseDown = function(list, x, y)
        list.downX = x
        return down(list, x, y)
    end
    self.tsList.focusRect = function(list) return self:tsFocusRect(list) end
    panes.tilesets:addChild(self.tsList)
    -- 逐項：一行容量、搜尋欄、清單（兩行一列）；編輯器蓋在搜尋欄的位置（buildEditor）
    panes.items.render = function(el)
        local c = self.itemNoteColor
        if self.itemNote and c then el:drawText(self.itemNote, PAD, 0, c.r, c.g, c.b, c.a or 1, self.font) end
        local m, lines = self.colors.textMuted, not self.cur and self.itemEmpty
        for i = 1, lines and #lines or 0 do
            el:drawText(lines[i], PAD, self.itemList:getY() + GAP + (i - 1) * fh, m.r, m.g, m.b, m.a or 1, self.font)
        end
    end
    self.itemTop = noteH
    self.itemFilter = UI.TextField.new({ x = PAD, y = noteH, width = self.innerW, placeholder = getText("IGUI_MBLD_Admin_ItemsSearch"),
        clearButton = true, theme = theme, onChange = function() self:buildItems() end })
    panes.items:addChild(self.itemFilter)
    local itemY = noteH + self.itemFilter.height + GAP
    self.itemList = UI.VirtualList.new({ x = PAD, y = itemY, width = self.innerW, height = bodyH - itemY,
        rowHeight = 2 * fh + 8, padding = 2,
        createCell = function(list)
            local cell = ItemCell:new(0, 0, 0, 0)
            cell.background = false
            cell.p, cell.list = self, list
            return cell
        end,
        bindCell = function(_, cell, row, index)
            local fit, cw = self.UI.Text.fit, cell.width - 2 * PAD
            cell.index, cell.row = index, row
            cell.l1, cell.l2 = fit(row.label, cw, self.font), fit(row.sub, cw, self.font)
        end,
        unbindCell = function(_, cell) cell.row = nil end,
        onSelect = function(_, row) self:pickItem(row) end,
        colors = { thumb = self.colors.textFaint, thumbHover = self.colors.textMuted, track = self.colors.hover } })
    self.itemList:initialise()
    panes.items:addChild(self.itemList)
    self:buildRules(panes.rules)
end

-- 底部：上面兩行狀態（整個寬度），下面一排按鈕靠右
function Panel:buildFoot(footY, footH, btnH)
    local UI, theme = self.UI, self.theme
    local foot = newPane(self.win, 0, footY, self.w, footH)
    self.foot = foot
    foot.prerender = function() self:pump() end
    foot.render = function(el)
        local c, lines = self.statusColor, self.statusLines
        if lines and c then
            for i = 1, #lines do
                el:drawText(lines[i], PAD, (i - 1) * self.fh, c.r, c.g, c.b, c.a or 1, self.font)
            end
        end
    end
    local by = footH - btnH
    self.revertBtn = UI.Button.new({ x = 0, y = by, height = btnH, title = getText("IGUI_MBLD_Admin_Revert"), theme = theme,
        target = self, onClick = function(t) t:askRevert() end })
    self.applyBtn = UI.Button.new({ x = 0, y = by, height = btnH, title = getText("IGUI_MBLD_Admin_Apply"),
        style = "primary", theme = theme, target = self, onClick = function(t) t:onApply() end })
    foot:addChild(self.revertBtn)
    foot:addChild(self.applyBtn)
    self:layoutFoot()
end

-- 「還原」：有還沒套用的草稿（self.n＝草稿項數）先問，按確認才丟掉；沒有就直接重讀。框開著時面板被換掉就不動
function Panel:askRevert()
    if self.n == 0 then return self:reload() end
    self.UI.Dialog.show({ title = getText("IGUI_MBLD_Admin_RevertTitle"),
        text = getText("IGUI_MBLD_Admin_RevertText", tostring(self.n)), confirmText = getText("IGUI_MBLD_Admin_Revert"),
        cancelText = getText("UI_Cancel"), danger = true, opaque = true, theme = self.theme,
        onResult = function(ok)
            if ok and Admin.win == self then self:reload() end
        end })
end

function Panel.new(UI, playerNum)
    local theme = UI.Theme.create({ variant = "dark" })
    local font = UIFont.Small
    local fh = getTextManager():getFontHeight(font)
    local s = fh / 16 -- 字級比例（同 Window.lua 的 W.create）
    local self = setmetatable({ UI = UI, theme = theme, colors = theme.colors, font = font, fh = fh,
        playerNum = playerNum, checkAt = 0, n = 0, locked = false,
        edit = { kinds = {}, sources = {}, tilesets = {}, items = {}, rules = {} }, curs = {} }, Panel)
    self.editable = function() return Admin.pending == nil end
    self.modeOpts = {}
    for i, id in ipairs(MODES) do self.modeOpts[i] = { id = id, label = getText("IGUI_MBLD_Admin_Mode_" .. id) } end
    local items = {}
    for i, id in ipairs(TABS) do items[i] = { id = id, label = getText("IGUI_MBLD_Admin_Tab_" .. id) } end
    -- 視窗裡第一個 Tabs：手把 LB／RB 切它（Widgets/Window.lua:315-325）
    self.tabs = UI.Tabs.new({ x = PAD, y = 0, items = items, selected = "kinds", theme = theme, target = self,
        onSelect = function(t, id) t:show(id) end })
    -- 用該玩家的畫面範圍（分割畫面；LuaManager.java:3925-3951，同 Window.lua）。1280×720 時 560×600
    local sx, sy = getPlayerScreenLeft(playerNum), getPlayerScreenTop(playerNum)
    local sw, sh = getPlayerScreenWidth(playerNum), getPlayerScreenHeight(playerNum)
    local w = math.min(sw - 40, math.max(math.floor(560 * s), self.tabs.width + 2 * PAD))
    local h = math.min(sh - 40, math.floor(600 * s))
    self.w, self.innerW = w, w - 2 * PAD
    local win = UI.Window.new({ x = sx + math.floor((sw - w) / 2), y = sy + math.floor((sh - h) / 2), width = w, height = h,
        title = getText("IGUI_MBLD_Admin_Title"), icon = "settings", theme = theme, opaque = true,
        onClose = function(wnd) UI.Dropdown.close(wnd) end }) -- 只關這個視窗的下拉（ARCH §3.17）
    win.onEscape = function()
        if self.picker and self.picker:isOpen() then
            self.picker:cancel()
            return true
        end
        win:close()
        return true
    end
    self.win = win
    Admin.win = self -- 建到一半出錯時 discard 收得到
    local top = win:contentTop() + GAP
    self.tabs:setY(top)
    win:addChild(self.tabs)
    local btnH = fh + 10
    self.btnH, self.footN = btnH, 1
    local footH = fh + GAP + btnH -- 狀態先一行，兩行時 fitFoot 長高
    local footY = h - PAD - footH
    local bodyY = top + self.tabs.height + GAP
    self:buildFoot(footY, footH, btnH)
    self:buildLists(bodyY, footY - GAP - bodyY)
    self:layoutTs()
    self:show("kinds")
    win:addToUIManager()
    return self
end

local function discard()
    local p = Admin.win
    Admin.win = nil
    if p and p.win then
        pcall(function()
            p.win:setVisible(false)
            p.win:removeFromUIManager()
        end)
    end
end

function Admin.open(playerNum)
    local UI = W.ui(CAPS)
    if UI == nil then
        tell(getText("IGUI_MBLD_NeedFramework"))
        return false
    end
    playerNum = playerNum or 0
    if not Admin.canManage() then
        tell(getText("IGUI_MBLD_Admin_NoPermission"))
        return false
    end
    -- 選項「用到時才整理」：面板的清單要目錄，還沒開始就現在開始（面板自己等 catalogReady）
    if B.Catalog then B.Catalog.need() end
    local p = Admin.win
    if p == nil or p.UI ~= UI or p.playerNum ~= playerNum then
        discard()
        local ok, err = pcall(Panel.new, UI, playerNum)
        if not ok then
            print(LOG .. "admin panel build failed: " .. tostring(err))
            tell(getText("IGUI_MBLD_Admin_BuildFailed")) -- 框架版本已經過 W.ui(CAPS)，走到這裡是本 MOD 的錯；細節在 console
            discard()
            return false
        end
        p = Admin.win
    elseif p.win:getIsVisible() then
        p.win:bringToTop() -- 已經開著：不丟掉還沒套用的草稿
        return true
    end
    if p.sent or p.failed then
        p:setStatus() -- 等待中或失敗：草稿留著（「再試一次」要用），不重讀
    else
        p:reload(true)
    end
    Admin.askLedgers(playerNum)
    p.win:setVisible(true) -- 框架 Window：Focus.onFocus＋takeJoypad（Widgets/Window.lua:336-348）
    p.win:bringToTop()
    return true
end

function Admin.close()
    local p = Admin.win
    if p and p.win:getIsVisible() then p.win:close() end
end

-- 角色換了（原版管理面板同兩個事件：ISAdminPanelUI.lua:421,441）：重排建造視窗的「管理」鈕；沒有權限了就關面板
function Admin.onRoles()
    local Win = MinidoracatBuilder.Window
    if Win.v then Win.layout() end
    local p = Admin.win
    if p and p.win:getIsVisible() and not Admin.canManage() then Admin.close() end
end

if first then
    Events.OnRolesReceived.Add(function() MinidoracatBuilder.Admin.onRoles() end) -- RolesPacket.java:117
    Events.RefreshCheats.Add(function() MinidoracatBuilder.Admin.onRoles() end)   -- ExtraInfoPacket.java:224
end

return Admin
