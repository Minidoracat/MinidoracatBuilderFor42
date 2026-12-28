-- 接線（第六階段，設計稿「燈與開關」）：右鍵選單的線路項目、接線模式（游標＋家族框架面板），送 circuit／wire 給伺服器、
-- 收 circuit 回覆（server/MinidoracatBuilder/Circuits.lua）。線路只在伺服器，這裡每次都問、不存；選單用 modData 的
-- builderEntry 判斷要不要列（只給畫面看，伺服器照帳本重查）。
require "MinidoracatBuilder/Check"
require "MinidoracatBuilder/Messages"
require "MinidoracatBuilder/Names"
require "MinidoracatBuilder/Window"
require "MinidoracatBuilder/Cursor"

MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local Wiring = B.Wiring or {}
B.Wiring = Wiring
local Messages, Names, CC = B.Messages, B.Names, B.Check.CIRCUIT

local LOG = "[MinidoracatBuilderFor42] "
local MODULE = "MinidoracatBuilder"
local KEEP = 32 -- Wiring.results 只留最近幾筆
local BUSY_MS = 5000 -- 送出後這麼久沒回覆就不再等（伺服器每個指令都回，這是保險）
local PAD, GAP, SW = 8, 6, 10
-- 接線模式的外框顏色（設計稿）：這個開關綠、已接黃、可接白、別條線路灰。綠色盲分不出綠與黃，所以每種
-- 另配一個框架圖示（UI.Icons，rev 2／6），世界上與面板圖例畫同一個；缺圖示時退回 ASCII 字（Kahlua 字串字面值不能有非 ASCII）
local COLOR = { this = { 0, 1, 0 }, wired = { 1, 0.85, 0.4 }, free = { 0.95, 0.95, 0.95 }, other = { 0.55, 0.55, 0.55 } }
local ICON = { this = "plug", wired = "check", free = "plus", other = "lock" }
local ALT = { this = "S", wired = "v", free = "+", other = "x" }
local ICOL = {}
for k, c in pairs(COLOR) do ICOL[k] = { r = c[1], g = c[2], b = c[3], a = 1 } end
local MARK = 16 -- 世界上狀態圖示的邊長（同 Cursor 的警告三角）
-- 開關本身（回覆沒有 side；side＝"t" 是點的目標、"l" 是線路上的燈）回這些碼時接線模式關掉
local FATAL = { GONE = true, NOT_LOADED = true, NOT_SWITCH = true, TOO_FAR = true, OFF = true, NOT_ALLOWED = true, STATE = true }
-- 放燈沒自動接上的原因 → 翻譯鍵（伺服器 Circuits.lampPlaced）
local MISS = { MULTI = "IGUI_MBLD_Wire_Miss_MULTI", FULL = "IGUI_MBLD_Wire_Miss_FULL",
    OUT_OF_RANGE = "IGUI_MBLD_Wire_Miss_OUT_OF_RANGE", DENIED = "IGUI_MBLD_Wire_Miss_DENIED" }

Wiring.results = {} -- 伺服器的 circuit 回覆，新的在後（E2E 讀）
Wiring.mode = nil   -- 目前的接線模式：{ player, pn, sw = { x, y, z, e }, id, nS, nL, cand, byPos, pick, busy, busyAt, cursor, win }
                    -- pick：格子 → 下一次點要選的那一個的鍵（keyOf）
local lastQ = getTimestampMs() % 1000000
local waiting = {}  -- 請求編號 → 收到回覆時呼叫

local function keyOf(c) return c.x .. "," .. c.y .. "," .. c.z .. "," .. c.e end
local function posOf(x, y, z) return x .. "," .. y .. "," .. z end
local function title() return getText("IGUI_MBLD_Wire_Title") end

-- 送出後 BUSY_MS 內算還在等（時鐘往回跳時不算，pitfalls「getTimestampMs 會往回跳」）
local function busy(m)
    if not m.busy then return false end
    local t = getTimestampMs()
    return t >= m.busyAt and t - m.busyAt < BUSY_MS
end

-- 送 circuit／wire。單機直接交給伺服器程式（同一個 Lua 狀態，回呼在這裡面就跑完）。回請求編號
function Wiring.send(player, cmd, args, onReply)
    lastQ = lastQ % 2000000000 + 1
    local q = lastQ
    args.q = q
    waiting[q - KEEP] = nil
    waiting[q] = onReply
    if isClient() then
        sendClientCommand(player, MODULE, cmd, args)
    elseif B.Circuits then
        B.Circuits.command(player, cmd, args)
    end
    return q
end

local function at(o)
    local sq = o:getSquare()
    return { x = sq:getX(), y = sq:getY(), z = sq:getZ(), e = o:getSprite():getName() }
end

-- 客戶端那一格上 sprite 名稱是 e 的 IsoLightSwitch
local function objAt(c)
    local sq = getCell():getGridSquare(c.x, c.y, c.z)
    local objs = sq and sq:getObjects()
    for i = 0, (objs and objs:size() or 0) - 1 do
        local o = objs:get(i)
        if instanceof(o, "IsoLightSwitch") and o:getSprite() and o:getSprite():getName() == c.e then return o end
    end
    return nil
end

local CODES = { OFF = true, NOT_ALLOWED = true, STATE = true, BAD_REQUEST = true, RATE_LIMITED = true, NOT_LOADED = true,
    GONE = true, NOT_SWITCH = true, NOT_WIRABLE = true, TOO_FAR = true, SAFEHOUSE = true, FULL = true, OUT_OF_RANGE = true,
    NOT_ENCLOSED = true, PART_UNLOADED = true, NOT_WIRED = true, INTERNAL = true }

-- 接線的拒絕碼 → 一句話（翻譯鍵 IGUI_MBLD_WireRefuse_<碼>）
function Wiring.refusal(code)
    if not CODES[code] then return getText("IGUI_MBLD_WireRefuse_Other", tostring(code)) end
    local key = "IGUI_MBLD_WireRefuse_" .. code
    if code == "TOO_FAR" then return getText(key, tostring(CC.RANGE)) end
    if code == "FULL" then return getText(key, tostring(CC.MAX_S), tostring(B.Check.maxLights())) end
    if code == "OUT_OF_RANGE" then return getText(key, tostring(CC.RANGE), tostring(CC.LEVELS)) end
    return getText(key)
end

-- 接線結果常會接上「另有 N 盞…」兩句：CatLang 字型下英文要 7 行（builder-input-1029e），法、西、德文更寬，最多 12 行
local function tell(player, text) Messages.toast(player, text, title(), 12) end

local function refused(player, code)
    if code == "PERM_DENIED" then return end -- Safehouse 拒絕時自己推了通知（同 Cursor 的 tell）
    tell(player, Wiring.refusal(code))
end

-- 放燈沒自動接上（房間裡有本工具的開關時才回）：原因＋手動接的方法
local function missText(why)
    local key = MISS[why]
    if not key then return nil end
    local reason = why == "FULL" and getText(key, tostring(B.Check.maxLights()))
        or why == "OUT_OF_RANGE" and getText(key, tostring(CC.RANGE))
        or getText(key)
    return getText("IGUI_MBLD_Wire_LampMiss", reason)
end

-- 自動接線（放開關、按「接同一房間」、放燈）的結果
local function wiredText(r)
    local text
    if r.auto == "lamp" then
        if r.miss then return missText(r.miss) end
        text = getText("IGUI_MBLD_Wire_LampJoined")
    elseif r.jx then
        text = getText("IGUI_MBLD_Wire_AutoJoined", tostring(r.jx), tostring(r.jy), tostring(#(r.l or {})))
    elseif (r.n or 0) > 0 then
        text = getText("IGUI_MBLD_Wire_Auto", tostring(r.n))
    elseif #(r.l or {}) > 0 then
        text = getText("IGUI_MBLD_Wire_AutoNoNew", tostring(#r.l))
    elseif r.full then
        text = getText("IGUI_MBLD_Wire_AutoFull", tostring(B.Check.maxLights()))
    else
        text = getText(r.later and "IGUI_MBLD_Wire_AutoNone" or "IGUI_MBLD_Wire_AutoNoneManual")
    end
    if r.mapRoom then text = text .. " " .. getText("IGUI_MBLD_Wire_MapRoom") end
    if (r.taken or 0) > 0 then text = text .. " " .. getText("IGUI_MBLD_Wire_Taken", tostring(r.taken)) end
    if (r.skipped or 0) > 0 then text = text .. " " .. getText("IGUI_MBLD_Wire_Skipped", tostring(r.skipped)) end
    return text
end

-- 回覆的 who（操作的人的 onlineID）→ 本機的那位玩家；找不到用玩家 0（分割畫面）
local function localPlayer(who)
    if who ~= nil then
        for i = 0, 3 do
            local p = getSpecificPlayer(i)
            if p and p:getOnlineID() == who then return p end
        end
    end
    return getSpecificPlayer(0)
end

-- circuit：{ q, who, code, side, id, s = { { x, y, z, e } }, l, cand = { { x, y, z, e, k, c } }, auto, n, taken, skipped,
-- later, jx, jy, moved, op, note }。player：單機時伺服器程式直接傳操作的人
function Wiring.onServerCommand(cmd, args, ...)
    local player = ...
    if cmd ~= "circuit" then return end
    local list = Wiring.results
    list[#list + 1] = args
    if #list > KEEP then table.remove(list, 1) end
    player = player or localPlayer(args.who)
    if args.note == "UNLOADED" then return tell(player, getText("IGUI_MBLD_Wire_Unloaded", tostring(args.n))) end
    if args.auto then
        if args.code then return refused(player, args.code) end
        local text = wiredText(args)
        if text then tell(player, text) end
        return
    end
    local h = args.q and waiting[args.q]
    if h then
        waiting[args.q] = nil
        h(args)
    end
end

Events.OnServerCommand.Add(function(module, command, args)
    if module == MODULE and command == "circuit" then MinidoracatBuilder.Wiring.onServerCommand(command, args or {}) end
end)

-- ---------------------------------------------------------------- 接線模式：外框

local function unmark(m)
    for _, o in ipairs(m.marked or {}) do
        o:setHighlighted(m.pn, false, false)
        o:setOutlineHighlight(m.pn, false)
    end
    m.marked = {}
end

local function mark(m, o, rgb)
    o:setHighlighted(m.pn, true, false)
    o:setHighlightColor(m.pn, rgb[1], rgb[2], rgb[3], 1)
    o:setOutlineHighlight(m.pn, true)
    o:setOutlineHighlightCol(m.pn, rgb[1], rgb[2], rgb[3], 1)
    m.marked[#m.marked + 1] = o
end

-- 外框＋狀態圖示：圖示照格子排，同一格好幾個時往右排開；只收找得到物件的（m.icons，畫的時候不配置）
local function remark(m)
    unmark(m)
    local icons, per = { n = 0 }, {}
    local function add(o, c, k)
        mark(m, o, COLOR[k])
        local p = posOf(c.x, c.y, c.z)
        local i = (per[p] or 0) + 1
        per[p] = i
        icons.n = icons.n + 1
        icons[icons.n] = { x = c.x, y = c.y, z = c.z, k = k, dx = (i - 1) * (MARK + 4) }
    end
    local sw = objAt(m.sw)
    if sw then add(sw, m.sw, "this") end
    for _, c in ipairs(m.cand or {}) do
        local o = objAt(c)
        if o then add(o, c, c.status) end
    end
    m.icons = icons
end

-- 伺服器回的這條線路與附近可接的 → 狀態、外框。一格可能有好幾個（byPos 存清單，pick 記下一次要選的那一個的鍵）
function Wiring.apply(m, r)
    m.id = r.id
    local inS, inL = {}, {}
    for _, c in ipairs(r.s or {}) do inS[keyOf(c)] = true end
    for _, c in ipairs(r.l or {}) do inL[keyOf(c)] = true end
    m.nS, m.nL = math.max(1, #(r.s or {})), #(r.l or {})
    if r.cand then m.cand = r.cand end
    m.byPos = {}
    for _, c in ipairs(m.cand or {}) do
        local k = keyOf(c)
        if (c.k == "l" and inL[k]) or (c.k == "s" and inS[k]) then
            c.status = "wired"
        elseif c.c == nil then
            c.status = "free"
        else
            c.status = "other"
        end
        local p = posOf(c.x, c.y, c.z)
        local list = m.byPos[p] or {}
        list[#list + 1] = c
        m.byPos[p] = list
    end
    remark(m)
end

-- 那一格現在選的燈或開關（不含這個開關自己）、第幾個、共幾個
function Wiring.at(x, y, z)
    local m = Wiring.mode
    local p = posOf(x, y, z)
    local list = m and m.byPos and m.byPos[p]
    if not list then return nil end
    local want, i = m.pick[p], 1
    for j, c in ipairs(list) do
        if keyOf(c) == want then
            i = j
            break
        end
    end
    return list[i], i, #list
end

-- 滑鼠停在哪一個候選的圖上（滑鼠用）。照引擎點物件的算法：圖的左上角＝格子在畫面上的位置減物件的 offsetX／offsetY
-- （IsoSprite.java:595-604；renderYOffset 另加，IsoObject.java:3573），isoToScreenX 已扣攝影機、除縮放（LuaManager.java:3786-3793）；
-- 圖外不算，圖內看那一點透不透明（isMaskClicked），同 FBORenderObjectPicker.java:153-194,446-455；淡出看不見的（targetAlpha 0，
-- 例：擋住視線被切掉的牆上的燈）不算，同 :68、:298。指燈頭、牆上的燈時，滑鼠下的地板格是後面那一格（E2E builder-bili-1109a），
-- 所以先照圖找。好幾格都中時照引擎的順序取最後一格：層高大的，同一層 y 大的、再來 x 大的（FBORenderObjectPicker.java:195-199,
-- 247-251，從尾端往前挑 :337；引擎在層高之後另比 render layer，Lua 讀不到）。那一格從現在輪到的（m.pick）往後找第一個命中的：
-- 只有一個中就是它（指著哪個選哪個），好幾個都中時點一次換下一個命中的。
-- 比游標那一層（zmin）低的候選不算：從樓上看，下一層的燈被這層的地板蓋住，引擎點到的是地板（同上，層高先比），
-- 0.6.1 照游標那格找時也點不到下一層。回選到的、它在疊在滑鼠那點的幾個裡排第幾、共幾個（面板提示
-- 「再點一次換下一個」照這個數，只疊一個時不提示），或 nil
function Wiring.atMouse(pn, zmin)
    local m = Wiring.mode
    if not (m and m.cand) then return nil end
    local mx, my, zoom, ts = getMouseX(), getMouseY(), getCore():getZoom(pn), Core.getTileScale()
    local w, h, rank, hit, at = 64 * ts, 128 * ts, nil, nil, nil
    for _, c in ipairs(m.cand) do -- 每幀跑：排在已中的那格前面的不取物件
        local r = c.z * 1e11 + c.y * 100000 + c.x
        local o = c.z >= (zmin or c.z) and (not rank or r >= rank) and objAt(c)
        if o and o:getTargetAlpha(pn) > 0 then
            local lx = math.floor((mx - isoToScreenX(pn, c.x, c.y, c.z)) * zoom + o:getOffsetX())
            local ly = math.floor((my - isoToScreenY(pn, c.x, c.y, c.z)) * zoom + o:getOffsetY() + o:getRenderYOffset() * ts)
            if lx >= 0 and lx < w and ly >= 0 and ly < h and o:isMaskClicked(lx, ly) then
                if r ~= rank then rank, hit, at = r, {}, c end
                hit[keyOf(c)] = true
            end
        end
    end
    if not rank then return nil end
    -- 從那一格輪到的往後找：部分疊在滑鼠那點時也照樣輪到下一個命中的，不會卡在第一個
    local p = posOf(at.x, at.y, at.z)
    local list, want, start, nth, n = m.byPos[p], m.pick[p], 1, {}, 0
    for j, c in ipairs(list) do
        local k = keyOf(c)
        if k == want then start = j end
        if hit[k] then
            n = n + 1
            nth[j] = n
        end
    end
    for k = 0, #list - 1 do
        local j = (start - 1 + k) % #list + 1
        if nth[j] then return list[j], nth[j], n end
    end
end

-- 送一個接線指令（op＝add／remove／join／room／clear，c＝點到的那一個）。回覆前不收下一個。onDone：成功（apply 之後），
-- 或被拒而接線模式還開著時呼叫（限流不算）。busy 在送出前設：單機的回覆在 send 裡面就到了，回呼清掉 busy 之後
-- 不能再被 send 的回傳值蓋回去
function Wiring.op(op, ...)
    local c, onDone = ...
    local m = Wiring.mode
    if not m or busy(m) then return nil end
    local args = { op = op, x = m.sw.x, y = m.sw.y, z = m.sw.z, e = m.sw.e, cand = true }
    if c then args.tx, args.ty, args.tz, args.te = c.x, c.y, c.z, c.e end
    m.busy, m.busyAt = true, getTimestampMs()
    return Wiring.send(m.player, "wire", args, function(r)
        if Wiring.mode ~= m then return end
        m.busy = nil
        if r.code then
            refused(m.player, r.code)
            if FATAL[r.code] and not r.side then return Wiring.close() end
            if onDone and r.code ~= "RATE_LIMITED" then onDone() end
            return
        end
        Wiring.apply(m, r)
        if onDone then onDone() end
        if op == "room" then
            tell(m.player, wiredText(r))
        elseif r.moved and op == "add" then
            tell(m.player, getText("IGUI_MBLD_Wire_Moved"))
        end
    end)
end

-- 點一個：c（游標照圖選到的那一個），沒給時是 (x, y, z) 那一格現在選的那個。開關＝接成雙切（已在這條線路就拿掉）；
-- 燈＝加入或移除。那一格有好幾個時，回覆後下一次點換下一個：記物件的鍵（apply 會重排清單，記第幾個會指回剛操作的
-- 那一個）。被拒也換（不然每次都拒的那一個會擋住同一格其他的），限流不換
function Wiring.click(x, y, z, ...)
    local c = ...
    local m = Wiring.mode
    if c then x, y, z = c.x, c.y, c.z else c = Wiring.at(x, y, z) end
    if not c then return nil end
    local p, ck = posOf(x, y, z), keyOf(c)
    local n = #(m and m.byPos and m.byPos[p] or {})
    local function advance()
        if n < 2 or Wiring.mode ~= m then return end
        local list = m.byPos[p] or {}
        m.pick[p] = nil
        for j, o in ipairs(list) do
            if keyOf(o) == ck then
                m.pick[p] = keyOf(list[j % #list + 1])
                break
            end
        end
    end
    return Wiring.op(c.k == "s" and "join" or c.status == "wired" and "remove" or "add", c, advance)
end

-- 向伺服器要這條線路與附近可接的（打開時）
function Wiring.refresh(m)
    m.busy, m.busyAt = true, getTimestampMs()
    return Wiring.send(m.player, "circuit", { x = m.sw.x, y = m.sw.y, z = m.sw.z, e = m.sw.e, cand = true }, function(r)
        if Wiring.mode ~= m then return end
        m.busy = nil
        if r.code then
            refused(m.player, r.code)
            return Wiring.close()
        end
        Wiring.apply(m, r)
    end)
end

-- 游標停的那一格的說明：「加入：名稱（1／2）」。已在這條線路上的（燈或開關）＝移除
function Wiring.hoverText(c, i, n)
    local key = (c.status == "wired" and "IGUI_MBLD_Wire_PadRemove") or (c.k == "s" and "IGUI_MBLD_Wire_PadJoin")
        or "IGUI_MBLD_Wire_PadAdd"
    local s = getText(key, Names.of(c.e, "light"))
    if n > 1 then s = s .. " " .. getText("IGUI_MBLD_Wire_PickOf", tostring(i), tostring(n)) end
    return s
end

-- 面板那一行：原文（手把提示用）換了才重截成面板寬
local function setHover(m, s)
    if s == m.hoverRaw then return end
    m.hoverRaw = s
    m.hoverText = s and m.fit and m.fit(s, m.textW, m.font) or s
end

-- ---------------------------------------------------------------- 接線模式：游標
-- 原版 ISBuildingObject 的子類別（同 Cursor.lua）：引擎照常呼叫 isValid → render → 放開左鍵或手把 A 時 tryBuild。
-- 只用來選格子；右鍵、手把 B 照原版取消。點到物件時原版的開燈、開門由 onObjectLeftMouseButtonDown 擋（下方）。

local WireCursor, Class = {}, nil

function WireCursor:getSprite() return self.mode.sw.e end
function WireCursor:rotateKey() end
function WireCursor:rotateMouse() end
function WireCursor:beforeWorldRender() local R = B.RoofShow if R then R.before(self.player) end end -- 建造時顯示同層屋頂

-- 點燈接線時不讓原版順便開關燈（原版只在拖曳物件有這個方法時才擋，ISObjectClickHandler.lua:315-318；點號呼叫，
-- 第一個參數是被點的物件，不是游標）。builder-input-1029c／d：沒有這個方法時，點一下燈就被切一次
function WireCursor.onObjectLeftMouseButtonDown()
    return true
end

function WireCursor:isValid(square)
    local m = self.mode
    if not self.joypad and B.Cursor.mouseOverUI(nil) then
        self.hover = nil
        setHover(m, nil)
        return false
    end
    local c, i, n
    if not self.joypad then c, i, n = Wiring.atMouse(m.pn, square:getZ()) end
    if not c then c, i, n = Wiring.at(square:getX(), square:getY(), square:getZ()) end
    self.hover = c
    setHover(m, c and Wiring.hoverText(c, i, n) or nil)
    return c ~= nil and not busy(m)
end

-- 停在可以點的那一個：它那一格畫好色（照圖選到的不一定在滑鼠下那格），再用它自己的圖畫一次（一格好幾個時看得出選的是
-- 哪個）。沒有可以點的：滑鼠那格畫灰色（使用者 2026-11-09 選：不畫紅色，玩家看到整片紅以為壞了）
function WireCursor:render(x, y, z)
    local h = self.hover
    if not h then
        self:getFloorCursorSprite():RenderGhostTileColor(x, y, z, 0.55, 0.55, 0.55, 0.6)
        return
    end
    local good = getCore():getGoodHighlitedColor()
    self:getFloorCursorSprite():RenderGhostTileColor(h.x, h.y, h.z, good:getR(), good:getG(), good:getB(), 0.8)
    local named = IsoSpriteManager.instance:getNamedMap()
    local spr = named:containsKey(h.e) and named:get(h.e)
    if spr then spr:RenderGhostTileColor(h.x, h.y, h.z, 0, 0, 1, 1, 1, 0.6) end
end

function WireCursor:tryBuild(x, y, z) Wiring.click(x, y, z, self.hover) end

function WireCursor:deactivate()
    local m = Wiring.mode
    if m and m.cursor == self then Wiring.close() end
end

-- 手把：A 加入或移除（放開 A 時原版 DoTileBuilding 呼叫 tryBuild，見 Cursor:onJoypadPressButton）、X 接同一房間、
-- LB 全部拔掉（手把按不到面板上的鈕）、Y 回角色位置、B 離開（原版）；RB 不轉向
function WireCursor:onJoypadPressButton(joypadIndex, joypadData, button)
    if button == Joypad.XButton then
        Wiring.op("room")
        return
    end
    if button == Joypad.LBumper then
        if (self.mode.nL or 0) > 0 then Wiring.confirmClear() end -- 線路沒有燈時沒東西可拔，不送
        return
    end
    if button == Joypad.BButton or button == Joypad.YButton then
        ISBuildingObject.onJoypadPressButton(self, joypadIndex, joypadData, button)
    end
end

function WireCursor:getAPrompt() return self.mode.hoverRaw end
function WireCursor:getXPrompt() return getText("IGUI_MBLD_Wire_Room") end
function WireCursor:getLBPrompt() return (self.mode.nL or 0) > 0 and getText("IGUI_MBLD_Wire_Clear") or nil end
function WireCursor:getRBPrompt() return nil end

local function newCursor(m)
    if not Class then
        Class = ISBuildingObject:derive("MinidoracatBuilderWireCursor")
        for k, v in pairs(WireCursor) do Class[k] = v end
    end
    local o = setmetatable({}, Class)
    Class.__index = Class
    o:init()
    o.character, o.player, o.mode = m.player, m.pn, m
    o.dragNilAfterPlace = false
    o.isYButtonResetCursor = true
    o.joypad = JoypadState.players[m.pn + 1] ~= nil
    return o
end

-- ---------------------------------------------------------------- 接線模式：面板（家族框架 Window）

local LINES = 5 -- 線路、上限、圖例兩列、游標停的那一個；說明另算（窄畫面會換行）

-- 狀態圖示，缺圖時畫字。墊 surface 底（同 Cursor 的記號層），在亮的地板上也看得清楚
local function drawMark(el, UI, k, x, y, ...)
    local bg = ...
    if bg then UI.Skin.fill(el, x - 2, y - 2, MARK + 4, MARK + 4, bg, nil, 1) end
    if not UI.Icons.draw(el, ICON[k], x, y, MARK, ICOL[k], 1) then
        el:drawText(ALT[k], x + 4, y, COLOR[k][1], COLOR[k][2], COLOR[k][3], 1, UIFont.Small)
    end
end

-- 世界上的記號層：每個標了外框的物件那一格中央畫它的狀態圖示（畫法同 Cursor 的 marksRender：1×1 元件不裁切，
-- backMost 不蓋在介面上，不收滑鼠）
local Marks
local function noClick() return false end
local function marksRender(self)
    local m = Wiring.mode
    if not m or m.marks ~= self or not m.icons then return end
    local UI, pn, ox, oy, bg, list = self.UI, m.pn, self:getAbsoluteX(), self:getAbsoluteY(), m.colors.surface, m.icons
    for i = 1, list.n do
        local it = list[i]
        local sx = isoToScreenX(pn, it.x + 0.5, it.y + 0.5, it.z) - ox - MARK / 2 + it.dx
        local sy = isoToScreenY(pn, it.x + 0.5, it.y + 0.5, it.z) - oy - MARK / 2
        drawMark(self, UI, it.k, sx, sy, bg)
    end
end

local function drawPanel(panel)
    local m = Wiring.mode
    if not m then return end
    local c, mu, f, fh = m.colors.text, m.colors.textMuted, m.font, m.fh
    local y = 0
    local line1 = m.nS and getText("IGUI_MBLD_Wire_Circuit", tostring(m.nS), tostring(m.nL)) or getText("IGUI_MBLD_Wire_Loading")
    panel:drawText(line1, 0, y, c.r, c.g, c.b, c.a or 1, f)
    y = y + fh
    panel:drawText(m.limit, 0, y, mu.r, mu.g, mu.b, mu.a or 1, f)
    y = y + fh + 4
    for row = 0, 1 do
        local x = 0
        for i = 1, 2 do
            local it = m.legend[row * 2 + i]
            local rgb = COLOR[it.k]
            panel:drawRect(x, y + math.floor((fh - SW) / 2), SW, SW, 1, rgb[1], rgb[2], rgb[3])
            drawMark(panel, m.UI, it.k, x + SW + 4, y + math.floor((fh - MARK) / 2))
            panel:drawText(it.s, x + SW + MARK + 8, y, c.r, c.g, c.b, c.a or 1, f)
            x = x + m.legendW
        end
        y = y + fh
    end
    y = y + 4
    for _, s in ipairs(m.hint) do
        panel:drawText(s, 0, y, mu.r, mu.g, mu.b, mu.a or 1, f)
        y = y + fh
    end
    if m.hoverText then panel:drawText(m.hoverText, 0, y, c.r, c.g, c.b, c.a or 1, f) end
end

local function buildPanel(m, UI)
    local theme = UI.Theme.create({ variant = "dark" })
    local font = UIFont.Small
    local tm = getTextManager()
    local fh = tm:getFontHeight(font)
    m.colors, m.font, m.fh, m.UI, m.theme = theme.colors, font, fh, UI, theme
    m.limit = getText("IGUI_MBLD_Wire_Limit", tostring(CC.MAX_S), tostring(B.Check.maxLights()))
    m.legend = { { k = "this", s = getText("IGUI_MBLD_Wire_LegendThis") }, { k = "wired", s = getText("IGUI_MBLD_Wire_LegendWired") },
        { k = "free", s = getText("IGUI_MBLD_Wire_LegendFree") }, { k = "other", s = getText("IGUI_MBLD_Wire_LegendOther") } }
    local hints = { getText("IGUI_MBLD_Wire_Hint1"), getText("IGUI_MBLD_Wire_Hint3"), getText("IGUI_MBLD_Wire_Hint2") }
    local w = tm:MeasureStringX(font, getText("IGUI_MBLD_Wire_Circuit", "4", tostring(B.Check.maxLights())))
    w = math.max(w, tm:MeasureStringX(font, m.limit))
    m.legendW = 0
    for _, it in ipairs(m.legend) do m.legendW = math.max(m.legendW, SW + MARK + 8 + tm:MeasureStringX(font, it.s) + 12) end
    w = math.max(w, m.legendW * 2)
    for _, s in ipairs(hints) do w = math.max(w, tm:MeasureStringX(font, s)) end
    local pn = m.pn
    w = math.min(w, getPlayerScreenWidth(pn) - 40 - PAD * 2) -- 小畫面大字級時面板不超出畫面，說明換行
    m.hint = {}
    for _, s in ipairs(hints) do
        for _, ln in ipairs(UI.Text.wrap(s, w, font)) do m.hint[#m.hint + 1] = ln end -- wrap 回框架快取，只讀，抄出來
    end
    m.fit, m.textW = UI.Text and UI.Text.fit, w -- 游標停的那一行截成面板寬（名稱長短不一）
    local opts = { x = getPlayerScreenLeft(pn) + 20, y = getPlayerScreenTop(pn) + 80, width = w + PAD * 2, height = 100,
        title = title(), icon = "plug", theme = theme,
        onClose = function() MinidoracatBuilder.Wiring.close() end }
    if UI.CAPABILITIES.opaqueWindow == true then opts.opaque = true end
    local win = UI.Window.new(opts)
    win.onEscape = function()
        win:close()
        return true
    end
    local top = win:contentTop() + GAP
    local text = ISPanel:new(PAD, top, w, fh * (LINES + #m.hint) + 8)
    text:initialise()
    text.background = false
    text.render = drawPanel
    win:addChild(text)
    local function button(label, style, fn)
        local b = UI.Button.new({ x = 0, y = 0, title = label, style = style, theme = theme, onClick = fn })
        b:fitWidth()
        win:addChild(b)
        return b
    end
    local room = button(getText("IGUI_MBLD_Wire_Room"), nil, function() MinidoracatBuilder.Wiring.op("room") end)
    local clear = button(getText("IGUI_MBLD_Wire_Clear"), "danger", function() MinidoracatBuilder.Wiring.confirmClear() end)
    local done = button(getText("IGUI_MBLD_Wire_Done"), "primary", function() MinidoracatBuilder.Wiring.close() end)
    local by = top + text.height + GAP
    room:setX(PAD)
    clear:setX(PAD + room.width + GAP)
    local total = PAD + room.width + GAP + clear.width + GAP + done.width + PAD
    if total > win.width then win:setWidth(total) end
    -- 開在右邊（同 Indoor.lua 的使用者裁定）：左邊是原版的圖示欄，玩家站在畫面正中間，燈與開關在他附近
    local sx = getPlayerScreenLeft(pn)
    win:setX(math.max(sx, sx + getPlayerScreenWidth(pn) - win.width - 40))
    done:setX(win.width - PAD - done.width)
    for _, b in ipairs({ room, clear, done }) do b:setY(by) end
    local sTop, sh = getPlayerScreenTop(pn), getPlayerScreenHeight(pn)
    -- shortcut: 只吃掉底部留白（960×540 德文字級 5 差 2 px），比 PAD 還超出時按鈕會被切，要再矮就得讓說明捲動
    win:setHeight(math.min(by + done.height + PAD, sh))
    if win.y + win.height > sTop + sh then win:setY(math.max(sTop, sTop + sh - win.height)) end
    win:addToUIManager()
    if JoypadState.players[pn + 1] then setJoypadFocus(pn, nil) end -- 手把留給游標（框架顯示視窗時會接手手把）
    m.win = win
    if not Marks then
        Marks = ISUIElement:derive("MinidoracatBuilderWireMarks")
        Marks.render, Marks.onRightMouseDown, Marks.onRightMouseUp = marksRender, noClick, noClick
    end
    local mk = Marks:new(0, 0, 1, 1)
    mk.wantMouseEvents = false
    mk.UI = UI
    mk:initialise()
    mk:addToUIManager()
    mk:backMost()
    m.marks = mk
end

-- 「全部拔掉」：先跳確認框寫出盞數，按了確認才送 clear（一按就拿掉整條線路的燈、不能復原；同一區拆除
-- 的確認：danger 樣式、寫出數量）。框不擋操作、開在游標旁（框架 rev 26 的 modal／anchor；舊框架忽略這兩個欄位，照舊
-- 置中加遮罩）。線路上沒有燈時沒有東西會丟，直接送。確認時接線模式已經關掉或換了開關就不送
function Wiring.confirmClear()
    local m = Wiring.mode
    if not m or not m.nL or busy(m) then return nil end
    if m.nL == 0 then return Wiring.op("clear") end
    local UI = MinidoracatUI and MinidoracatUI.v1
    if not (UI and UI.Dialog and UI.CAPABILITIES and UI.CAPABILITIES.dialog) then
        tell(m.player, getText("IGUI_MBLD_NeedFramework"))
        return nil
    end
    if m.confirm then return nil end
    m.confirm = UI.Dialog.show({ title = getText("IGUI_MBLD_Wire_ClearConfirm", tostring(m.nL)),
        text = getText("IGUI_MBLD_Wire_ClearText"), confirmText = getText("IGUI_MBLD_Wire_Clear"),
        cancelText = getText("UI_Cancel"), danger = true, opaque = true, theme = m.theme, modal = false,
        anchor = not JoypadState.players[m.pn + 1] and "mouse" or nil,
        onResult = function(ok)
            m.confirm = nil
            if ok and Wiring.mode == m then MinidoracatBuilder.Wiring.op("clear") end
        end })
    -- 框架一律把手把焦點交給第 1 位玩家（Widgets/Window.lua onShown）；分割畫面其他位開的框換給他自己。
    -- 焦點仍在「取消」：框裡第一個控制項就是它，框架替 danger 框預設的也是
    local F = UI.Focus
    if m.pn ~= 0 and F and F.takeJoypad and JoypadState.players[m.pn + 1] then
        F.releaseJoypad(m.confirm)
        F.takeJoypad(m.confirm, m.pn)
    end
    return m.confirm
end

-- 開接線模式：sw＝{ x, y, z, e }（本工具的開關）。先向伺服器要這條線路與附近可接的，回來才有外框
function Wiring.open(playerNum, sw)
    local player = getSpecificPlayer(playerNum)
    if not player then return false end
    local UI = B.Window.ui({ "window", "controls", "textWrap" })
    if not UI then
        Messages.toast(player, getText("IGUI_MBLD_NeedFramework"), title())
        return false
    end
    Wiring.close()
    local m = { player = player, pn = playerNum, sw = sw, marked = {}, cand = {}, pick = {} }
    Wiring.mode = m
    local ok, err = pcall(buildPanel, m, UI)
    if not ok then
        print(LOG .. "wiring panel failed: " .. tostring(err))
        Wiring.close()
        return false
    end
    m.cursor = newCursor(m)
    getCell():setDrag(m.cursor, playerNum)
    Wiring.refresh(m)
    return Wiring.mode == m
end

function Wiring.close()
    local m = Wiring.mode
    if not m then return end
    Wiring.mode = nil
    unmark(m)
    if m.confirm then
        local UI = MinidoracatUI and MinidoracatUI.v1
        pcall(UI.Dialog.close, m.confirm, false)
        m.confirm = nil
    end
    for _, k in ipairs({ "win", "marks" }) do -- 建到一半出錯時可能只有其中一個
        local el = m[k]
        if el then
            el:setVisible(false)
            el:removeFromUIManager()
        end
    end
    if m.cursor and getCell():getDrag(m.pn) == m.cursor then getCell():setDrag(nil, m.pn) end
end

-- ---------------------------------------------------------------- 右鍵選單

local function ours(o) return o:hasModData() and o:getModData().builderEntry ~= nil end

local function lightR(o)
    local p = o:getSprite() and o:getSprite():getProperties()
    return p ~= nil and p:has("lightR"), p
end

-- 本工具的開關、或接得上的燈（本工具蓋的、能搬的）；招牌不算開關（Rules.switchProps）
local function kindOf(o)
    if not instanceof(o, "IsoLightSwitch") then return nil end
    local lit, p = lightR(o)
    if not p then return nil end
    if not lit then return ours(o) and B.Rules.switchProps(p) and "s" or nil end
    if ours(o) or p:has("IsMoveAble") then return "l" end
    return nil
end

local function highlight(_, menu, on, list)
    for _, c in ipairs(list or {}) do
        local o = objAt(c)
        if o then
            o:setHighlighted(menu.player, on, false)
            o:setHighlightColor(menu.player, COLOR.this[1], COLOR.this[2], COLOR.this[3], 1)
            o:setOutlineHighlight(menu.player, on)
            o:setOutlineHighlightCol(menu.player, COLOR.this[1], COLOR.this[2], COLOR.this[3], 1)
        end
    end
end

function Wiring.openFromMenu(playerNum, o) return Wiring.open(playerNum, at(o)) end

function Wiring.openFromLamp(playerNum, st)
    if st.sw then Wiring.open(playerNum, st.sw) end
end

-- 拔線：伺服器回了才說結果
function Wiring.unplug(playerNum, o)
    local player = getSpecificPlayer(playerNum)
    local args = at(o)
    args.op = "unplug"
    return Wiring.send(player, "wire", args, function(r)
        if r.code then return refused(player, r.code) end
        tell(player, getText("IGUI_MBLD_Wire_Unplugged"))
    end)
end

-- 燈：「線路」子選單（在父項目「自由建造」裡，Menu.root）。先列出來（變灰），伺服器回了再填：由幾個開關控制（游標移上去時那些開關亮綠框）、拔線、
-- 打開接線模式（開第一個開關的）。原版選單關掉後選項表會收回重用（ISContextMenu.lua:849-856 清空、:1088-1092 收回、
-- :1199-1215 子選單也重用）：送出前在三個選項上都記請求編號，回覆到時三個的編號都對、而且都還在子選單裡才改
local function lampMenu(context, playerNum, player, o, label)
    local opt = context:addOption(label)
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    local info = sub:addOption(getText("IGUI_MBLD_Wire_Loading"))
    local st = {}
    -- 回覆前與沒有接線時拔線、打開接線模式不能選：標籤後面加「（不能選）」，不只靠原版的紅字
    local unplugText, openText = getText("IGUI_MBLD_Menu_Unplug"), getText("IGUI_MBLD_Menu_OpenWiring")
    local unplug = sub:addOption(getText("IGUI_MBLD_Menu_NoUse", unplugText), playerNum, Wiring.unplug, o)
    local open = sub:addOption(getText("IGUI_MBLD_Menu_NoUse", openText), playerNum, Wiring.openFromLamp, st)
    info.notAvailable, unplug.notAvailable, open.notAvailable = true, true, true
    local q = lastQ % 2000000000 + 1
    local mine = { info, unplug, open }
    for _, it in ipairs(mine) do it.mbldQ = q end
    local function current()
        local inSub = {}
        for _, it in ipairs(sub.options or {}) do inSub[it] = true end
        for _, it in ipairs(mine) do
            if it.mbldQ ~= q or not inSub[it] then return false end
        end
        return true
    end
    Wiring.send(player, "circuit", at(o), function(r)
        if not current() then return end
        if r.code == "RATE_LIMITED" then
            info.name = getText("IGUI_MBLD_Menu_Retry")
        elseif r.code then
            info.name = Wiring.refusal(r.code)
        elseif #(r.s or {}) == 0 then
            info.name = getText("IGUI_MBLD_Menu_NotWired")
        else
            info.name = getText("IGUI_MBLD_Menu_ControlledBy", tostring(#r.s))
            info.notAvailable = false
            info.onHighlight, info.onHighlightParams = highlight, { r.s }
            unplug.notAvailable, open.notAvailable = false, false
            unplug.name, open.name = unplugText, openText
            st.sw = r.s[1]
        end
        sub:setWidth(sub:calcWidth())
    end)
end

-- 原版沒列「開燈／關燈」時補上（沒有房間又不能改裝、或客戶端算沒電，ISWorldObjectContextMenuLogic.java:369-371、
-- ISWorldObjectContextMenu.lua:1225-1235）。選了照原版走過去、排 ISToggleLightAction，伺服器照線路或原版處理。
-- 同一格有好幾個時，選項名稱後面加物件名稱分得出來
local function toggleMenu(context, worldobjects, playerNum, o, named)
    local sq = o:getSquare()
    if (sq:getRoom() ~= nil or o:getCanBeModified()) and o:canSwitchLight() then return end
    local label = getText(o:isActivated() and "ContextMenu_Turn_Off" or "ContextMenu_Turn_On")
    if named then label = getText("IGUI_MBLD_Menu_Named", label, Names.of(o:getSprite():getName(), "light")) end
    context:addOption(label, worldobjects, ISWorldObjectContextMenu.onToggleLight, o, playerNum)
end

function Wiring.fill(playerNum, context, worldobjects, test)
    local player = getSpecificPlayer(playerNum)
    if not player or player:getVehicle() then return end
    -- 管理員關掉了：伺服器只拒接線，不列接線與線路；開燈／關燈照列（按開關不看這個設定）
    local wiring = B.Check.setting("Enabled", true) ~= false
    local found, done = {}, {}
    for _, w in ipairs(worldobjects) do
        local sq = w:getSquare()
        if sq and not done[sq] then
            done[sq] = true
            local objs = sq:getObjects()
            for i = 0, objs:size() - 1 do
                local o = objs:get(i)
                local k = kindOf(o)
                if k and (wiring or ours(o)) then found[#found + 1] = { o = o, k = k } end
            end
        end
    end
    if #found == 0 then return end
    if test then return ISWorldObjectContextMenu.setTest() end -- 手把：有選項就回報（ISWorldObjectContextMenu.lua:122-125）
    local many = #found > 1
    -- 接線、線路進父項目「自由建造」（Menu.root，和 Menu.fill 共用一個）；開燈／關燈補項留在最外層
    for _, f in ipairs(found) do
        local name = many and Names.of(f.o:getSprite():getName(), "light") or nil
        if wiring and f.k == "s" then
            local label = getText("IGUI_MBLD_Menu_Wire")
            if name then label = getText("IGUI_MBLD_Menu_Named", label, name) end
            B.Menu.root(context):addOption(label, playerNum, Wiring.openFromMenu, f.o)
        elseif wiring then
            local label = getText("IGUI_MBLD_Menu_Circuit")
            if name then label = getText("IGUI_MBLD_Menu_Named", label, name) end
            lampMenu(B.Menu.root(context), playerNum, player, f.o, label)
        end
        if ours(f.o) then toggleMenu(context, worldobjects, playerNum, f.o, many) end
    end
end

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    return MinidoracatBuilder.Wiring.fill(playerNum, context, worldobjects, test)
end)

return Wiring
