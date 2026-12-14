-- 建造時顯示同層屋頂（ModOptions「ShowRoofs」，預設關）：拿著本工具的游標（建造、一區、框選、規劃、配方、接線）時，
-- 玩家那一層不屬建築的屋頂片不再被淡到 0.05（淡出只認 WestRoofB/M/T，FBORenderCell.java:2196-2199）。
-- 游標的 beforeWorldRender（FBORenderCell.java:279 → 4747-4775，早於 RenderTiles :286 裡算透明度）把附近屋頂 sprite 的型別換成
-- 引擎沒用到的替身（IsoObjectType.java:17-18,32 只有定義），同一段世界繪製最後的 DoBuilding（:315 → IsoCell.java:2611
-- OnDoTileBuilding2）換回；換著的是 RenderTiles 與其後的 renderlast、砍樹記號（:286-314）。42.23 兩個事件改名
-- OnDoTileBuilding_Keyboard／_Joypad（42.23.0-rc4 IsoCell.java:1036,1040、FBORenderCell.java:219-251 先後不變），舊名不再註冊。
-- 這個檔在 client 資料夾，比註冊原版
-- DoTileBuilding 的 server 資料夾先載入（LuaManager.java:1246-1250、GameLoadingState.java:149），所以換回早於原版補建游標格子
-- （ISBuildingObject.lua:110-112）與游標 render；比這個檔更早註冊的其他 MOD 的同一事件回呼會讀到替身（只在顯示屋頂的
-- 這台、那一幀）。OnPostRender、OnTickEvenPaused 是保底。
-- 不能整段游標期間都換著：那時第一次踩上某棟房屋屋頂，屋頂修補找不到屋頂、不補地板，卻把房間記成已補過並存檔
-- （IsoRoofFixer.java:86-104,297-300）。
--
-- 不拿建造工具也顯示（ModOptions「ShowRoofsAlways」，預設關；切換鍵 MinidoracatBuilder_ShowRoofs 預設不綁）：沒有游標時世界
-- 繪製前唯一能跑 Lua 的是 OnTick（世界更新之後，IngameState.java:1562）；暫停時 states.update() 整個不跑、只發
-- OnTickEvenPaused（GameWindow.java:354,362-368）。沒暫停時 OnTickEvenPaused 在世界更新之前（IngameState.java:1346），不在那裡換。
-- 所以換上掛在 OnTick（frame）與「暫停才換」的 OnTickEvenPaused（paused）；換回是 OnPostRender（主要）、OnRenderTick（每幀都發，
-- 遊戲內主選單面板建立時打開開關，MainScreen.lua:726,1765-1770；別的 MOD 關得掉，所以只當同一幀的保底）、下一幀的 tick()。
-- 順序：Events.X.Add 一律加在最後、發事件時照清單順序（Lua/Event.java:25-70,98），換上的回呼排越後面，讀到替身的別人越少。
-- frame、paused 每幀在 tick() 裡摘下再掛回、排到最後（本工具的目錄整理、框選掃描都是進遊戲後才動態掛的）；
-- **不可以改成檔案載入時註冊**。剩下讀得到替身的：比這個檔早註冊的 OnPostRender、繪製中的處理器、一幀中途才掛上的
-- OnTick 的第一次執行（本工具自己的四個入口各加一行 RS.restore 擋掉）。
-- 沒等到 OnPostRender 就不再換（drawn）：睡著全黑、玩家 0 不存在、世界繪製丟例外、存檔縮圖等幀外繪製都不發 OnPostRender
-- （IngameState.java:1195-1200,1288-1302,1391-1397），最多白換一幀；睡著與分割畫面直接不換。
MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local RS = B.RoofShow or {}
B.RoofShow = RS

local T = IsoObjectType
local SWAP = { [T.WestRoofB] = T.UNUSED9, [T.WestRoofM] = T.UNUSED10, [T.WestRoofT] = T.UNUSED24 }
-- 玩家同層半徑（格）、單次掃描最多記幾種 sprite、重掃間隔（ms）
local R, MAX, EVERY = 20, 256, 500

-- per[pn]：該玩家附近的屋頂 sprite list[i] 與原型別 orig[i]（sprite 整個圖塊共用，換一次整片地圖同名的都換）、
-- 這次世界更新以來換過沒有 used、換著時在哪幾層 zs（收起後要重畫）、上次掃描的時間與位置 at、x、y、z
local per = {}
local cur -- 現在換著的那份 per[pn]
local block, hooked = false, false
-- always：選項 ShowRoofsAlways（sync 讀進來）；live：不拿游標那四個回呼掛著沒有；drawn：上一次換了之後收到 OnPostRender 沒有；
-- fresh：附近可能多了新款屋頂（選項剛開、載入了格子、自己蓋好、多人別人蓋好），站著不動也要重掃一次
local always, live, drawn, fresh = false, false, true, false
-- held[pn]：這一幀那位玩家的游標叫過 RS.before（tick 換一張新表；anyHeld＝這一幀有設過，沒設過 tick 不碰）；
-- 樓上的屋頂（UpperRoofs）拿它決定 RS.wanted 的 idle
local held, anyHeld = {}, false

-- 斜屋頂片（引擎淡出、換替身認的 WestRoofB/M/T）：是的回原型別，不是回 nil。換著替身時回 nil。樓上的屋頂共用這一份
function RS.slope(spr)
    local t = spr and spr:getType()
    return t and SWAP[t] and t or nil
end

-- 屋頂片（樓上的屋頂畫的範圍）："slope" 斜屋頂片（RS.slope）；原版屋頂圖塊（roofs_ 開頭）裡當地板用的 "flat" 平屋頂、
-- 其餘的 "other"（山牆板、屋脊飾片）；都不是回 nil。同層替身只換 "slope" 那一類。名稱判定照圖塊名記下來，不重算
local KIND = {}
function RS.piece(spr)
    if not spr then return nil end
    if RS.slope(spr) then return "slope" end
    local n = spr:getName()
    if not n then return nil end
    local k = KIND[n]
    if k == nil then
        k = n:sub(1, 6) == "roofs_" and (spr:getProperties():has(IsoFlagType.solidfloor) and "flat" or "other") or false
        KIND[n] = k
    end
    return k or nil
end

-- 換回；樓上的屋頂（UpperRoofs「真的屋頂」）的假 grid 跟著同一個時機換回。after＝true：叫的人在 OnPostRender（世界畫完了），
-- UpperRoofs 拿來分「世界繪製前就被換回」（世界繪製前沒有 Lua 事件，IngameState.java:1180-1200）
function RS.restore(...)
    local s = cur
    if not s then return end
    local after = ...
    local U = B.UpperRoofs if U then U.off(after == true) end
    for i = 1, s.n do s.list[i]:setTileType(s.orig[i]) end
    cur = nil
end

local function opt(id)
    local o = B.Window and B.Window.options
    local t = o and o:getOption(id)
    return t ~= nil and t:getValue() == true
end

-- ShowRoof 只保留它改過的斜片，不替玩家開選項，也不連帶打開樓上的屋頂。
local function mode(pn, idle)
    if block then return nil end
    local all = always or (not idle and opt("ShowRoofs"))
    if not all and not B.showRoofTiles then return nil end
    if idle or not all then
        if getNumActivePlayers() > 1 then return nil end
        local p = getSpecificPlayer(pn)
        if not p or p:isAsleep() then return nil end
    end
    return all and "all" or "showroof"
end

function RS.wanted(pn, idle)
    return mode(pn, idle) == "all"
end

-- 讀選項（進遊戲、套用選項）與按切換鍵時叫：只記值，真正的掛與摘在下一次 tick()
function RS.sync()
    always = opt("ShowRoofsAlways")
    fresh = true
    local U = B.UpperRoofs if U then U.sync() end
    local RV = B.RoofView if RV and RV.refresh then RV.refresh() end
end

function RS.touch()
    fresh = true
    local U = B.UpperRoofs if U then U.touch() end
end

local function scan(s, x, y, z)
    local list, orig, seen, n = {}, {}, {}, 0 -- 每次換一份：清單只有這一次附近的，走遠了不累積
    local cell, tiles, restored = getCell(), B.showRoofTiles, 0
    for i = x - R, x + R do
        for j = y - R, y + R do
            local sq = cell:getGridSquare(i, j, z)
            if sq and sq:HasSlopedRoof() then
                local objs = sq:getObjects()
                for k = 0, objs:size() - 1 do
                    local spr = objs:get(k):getSprite()
                    local o = RS.slope(spr) -- 掃描前已換回（RS.before 開頭），不會收到自己留下的替身
                    if o and not seen[spr] and n < MAX then
                        n = n + 1
                        -- 把補過的片排在前面。同一幀先畫 ShowRoof、再拿游標畫全部，只換清單長度，不重掃。
                        local at = n
                        if tiles and tiles[spr] then
                            restored = restored + 1
                            at = restored
                            list[n], orig[n] = list[at], orig[at]
                        end
                        list[at], orig[at], seen[spr] = spr, o, true
                    end
                end
            end
        end
    end
    s.list, s.orig, s.total, s.restored = list, orig, n, restored
end

-- 載入 chunk 時串流執行緒算格子型別（IsoChunk.java:2398-2467，WorldStreamer.java:480），可能正好在換著的那段；
-- 主執行緒在尋路收進這個 chunk 前發 LoadGridsquare（IsoChunk.java:3834 早於 :3864），這時已換回，重算一次。
-- 每載入一格叫一次，所以第一次換型別才掛；之後不拿掉：算好的 chunk 何時交付主執行緒（暫停、大量載入）沒有上限
local function loaded(sq)
    RS.touch() -- 傳送、剛進場：區塊晚到，站著不動也要掃到（樓上的屋頂一起）
    if sq:has(T.UNUSED9) or sq:has(T.UNUSED10) or sq:has(T.UNUSED24) then sq:RecalcProperties() end
end

-- 換上；有換上回 true。idle＝不拿游標（frame）。游標的四個呼叫點走 RS.before、只傳 pn：Kahlua 不補 nil，
-- 不能讓它們少傳第二個參數
local function before(pn, idle)
    RS.restore() -- 上一段繪製沒走到 DoBuilding（游標指在地圖外）或分割畫面的另一位玩家
    local show = mode(pn, idle)
    if not show then return false end
    local p = getSpecificPlayer(pn)
    if not p then return false end
    local x, y, z = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local s = per[pn]
    if not s then
        s = { list = {}, orig = {}, n = 0, at = 0, used = false }
        per[pn] = s
    end
    local now = getTimestampMs()
    -- 換層立刻掃；游標定時重掃（附近新蓋的、收起再拿、選項關了再開）；不拿游標時站著不動不掃，換了格或 fresh 才掃
    if s.z ~= z or (math.abs(now - s.at) >= EVERY and (not idle or fresh or s.x ~= x or s.y ~= y)) then
        s.at, s.x, s.y, s.z, fresh = now, x, y, z, false
        scan(s, x, y, z)
    end
    local restart = not s.full
    s.used = show
    if show == "all" then s.full = true end
    s.n = show == "all" and s.total or s.restored
    s.zs = s.zs or {}
    s.zs[z] = true
    if not hooked then
        hooked = true
        Events.LoadGridsquare.Add(loaded)
    end
    cur = s
    -- 樓上的屋頂「真的屋頂」同一個時機換上；它換過的層併進來，停的時候 flush 一起重畫
    local U = B.UpperRoofs
    local zs = show == "all" and U and U.on(pn, idle, restart)
    if zs then for k in pairs(zs) do s.zs[k] = true end end
    for i = 1, s.n do s.list[i]:setTileType(SWAP[s.orig[i]]) end
    return true
end

function RS.before(pn)
    held[pn], anyHeld = true, true
    return before(pn, false)
end

-- pn 這一幀拿著本工具的游標沒有（游標的 beforeWorldRender 早於同一位玩家的 OnPostRender，IngameState.java:1195-1200）
function RS.held(pn) return held[pn] == true end

-- 不拿游標（OnTick，世界更新之後、世界繪製之前）
local function frame()
    if drawn and before(0, true) then drawn = false end
end

-- 暫停時 OnTick 不發；沒暫停時這個事件在世界更新之前，不換
local function paused()
    if isGamePaused() then frame() end
end

local function rendered()
    drawn = true
    RS.restore(true)
end

-- chunk 層重畫時屋簷以不透明烤進快取（FBORenderCell.java:1257-1290；透明度 <1 的才每幀重算，:2936），收起游標後沒人再標髒。
-- sprite 全圖共用，換著時視野內哪一塊重畫都可能烤到，所以標那位玩家 chunk map 裡的每一塊
local function flush(pn, s)
    local cm = getCell():getChunkMap(pn)
    if cm then
        local w = math.floor(cm:getWidthInTiles() / 8)
        for i = 0, w - 1 do
            for j = 0, w - 1 do
                local ch = cm:getChunk(i, j)
                if ch then
                    for z in pairs(s.zs) do ch:invalidateRenderChunkLevel(z, FBORenderChunk.DIRTY_REDRAW) end
                end
            end
        end
    end
    s.zs, s.full = nil, nil
end

local function tick()
    RS.restore()
    block = false
    if anyHeld then held, anyHeld = {}, false end
    local needed = always or B.showRoofTiles ~= nil
    if needed ~= live then
        live = needed
        local f = live and "Add" or "Remove"
        Events.OnTick[f](frame)
        Events.OnTickEvenPaused[f](paused)
        Events.OnRenderTick[f](RS.restore)
        Events.OnObjectAdded[f](RS.touch) -- 多人時別人蓋的（單機不發，自己蓋的由 Queue.onResult 叫 touch）
    end
    if live then -- 排到最後
        Events.OnTick.Remove(frame)
        Events.OnTick.Add(frame)
        Events.OnTickEvenPaused.Remove(paused)
        Events.OnTickEvenPaused.Add(paused)
    end
    for pn, s in pairs(per) do
        -- 全部切回只顯示 ShowRoof 時，其餘屋頂也要恢復原版淡出。
        if s.zs and (not s.used or (s.full and s.used == "showroof")) then flush(pn, s) end
        s.used = false
    end
end

-- 存檔畫縮圖也呼叫游標的 beforeWorldRender，卻不發 OnPostRender（GameWindow.java:1034-1037）：存檔起到下一次世界更新前不換
local function saving()
    RS.restore()
    block = true
end

-- 設定 ModOptions 屋頂顯示選項（ShowRoofs／ShowRoofsAlways／UpperRoofs）、存檔並同步；UpperRoofs 收 1..N 整數序號或模式字串
function RS.set(id, value)
    local o = B.Window and B.Window.options
    local t = o and o:getOption(id)
    if not t then return false end
    if id == "UpperRoofs" or t.type == "combobox" then
        if type(value) == "string" then
            local modes = B.UpperRoofs and B.UpperRoofs.MODES
            local hit
            for i, m in ipairs(modes or {}) do
                if m == value then hit = i break end
            end
            value = hit
        end
        if type(value) ~= "number" or math.floor(value) ~= value or value < 1 then return false end
        local limit = type(t.values) == "table" and #t.values or (B.UpperRoofs and B.UpperRoofs.MODES and #B.UpperRoofs.MODES)
        if limit and limit > 0 and value > limit then return false end
    elseif id == "ShowRoofs" or id == "ShowRoofsAlways" or t.type == "tickbox" then
        value = value == true
    else
        return false
    end
    t:setValue(value)
    if PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.save then PZAPI.ModOptions:save() end
    RS.sync()
    return true
end

-- 切換鍵：等於在選項頁勾或取消（存檔），下一次 tick() 掛或摘
function RS.toggle(pn)
    local o = B.Window and B.Window.options
    local t = o and o:getOption("ShowRoofsAlways")
    if not t then return end
    if not RS.set("ShowRoofsAlways", not t:getValue()) then return end
    B.Messages.toast(getSpecificPlayer(pn), getText(always and "IGUI_MBLD_Roofs_Always" or "IGUI_MBLD_Roofs_Default"),
        getText("IGUI_MBLD_Title"))
end

-- 建造游標類別在第一次用到時才從這張表複製（Cursor.lua 的 base），所以掛在這裡就好；規劃與配方的游標各自掛
local C = B.Cursor or {}
B.Cursor = C
function C.beforeWorldRender(self) RS.before(self.player) end

-- compat-4222: 42.22 的 OnDoTileBuilding2／3；兩版各只掛一次，兩種名稱都不存在時仍報錯。
local buildKeyboard = Events.OnDoTileBuilding_Keyboard or Events.OnDoTileBuilding2
local buildJoypad = Events.OnDoTileBuilding_Joypad or Events.OnDoTileBuilding3
buildKeyboard.Add(RS.restore)
buildJoypad.Add(RS.restore)
Events.OnPostRender.Add(rendered)
Events.OnTickEvenPaused.Add(tick)
Events.OnSave.Add(saving)

return RS
