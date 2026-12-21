-- 室內檢查（定稿 1.3 甲-1、甲-2）：右鍵「這裡算室內嗎？」查點到那一格所在的區域一次（不常駐；室內判定讀本機就夠：探針 P7
-- 多人兩端的區域數字一致），框裡逐行寫結果；沒圍起來時另向伺服器查缺口（Gaps、Client.askGaps；只在框開著時掛 OnTick 等回覆、
-- OnPostRender 畫地上標示）。「補封頂」把缺的格子排成封頂（Entry.SEAL，看不見的地板）整批加進藍圖（PlanMode.addMany，
-- 復原一次整個收回），照圖蓋才付料，材料、走位、權限全走既有的放置流程。
-- 算不算室內讀引擎的實際值（isInARoom／isOutside），不照蓋了幾成自己推。探針 P7c（乾淨地、5×5 封閉區）：單機與多人客戶端
-- 蓋到 13 片引擎就替整區建房間（連沒蓋的格都 isInARoom＝true、isOutside＝false；WorldRegionToMetaGrid 的
-- getRoofedPercentage≥0.5），旁邊有地圖房子的房間定義時不建（P7b）；多人伺服器從不建，只有 25 片全蓋靠區域的 isPlayerRoom
-- （IsoGridSquare.java:10007-10009）才算，沒蓋的格 isOutside＝true。所以多人分兩行：客戶端實際值，和照伺服器規則算的那行
-- （區域 getRoofCnt＝getSquareSize，兩端區域數字一致，P7）；淋雨、體溫照伺服器。「再蓋 N 格」只寫全蓋保證的那個數。
-- 作物看 isOutside，房名含 greenhouse 的房間不套室內扣血（SFarmingSystem.lua:144-168,221）。睡眠、心情有沒有看室內沒查全，不寫。
-- 框架缺或太舊時只跳通知（UI AGENTS 契約 3：不 error）。PlanMode、Window 晚綁定。
require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Messages"
require "MinidoracatBuilder/Plan"
require "MinidoracatBuilder/Gaps"

MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local Indoor = B.Indoor or {}
B.Indoor = Indoor
local Entry, Messages, Gaps = B.Entry, B.Messages, B.Gaps

local LOG = "[MinidoracatBuilderFor42] "
local PAD, GAP = 8, 6
Indoor.MAX = 1000 -- 同區逐格查最多幾格，超過寫「範圍太大」
Indoor.SHOW = 6 -- 缺的格子列出幾個座標
if Indoor.marks == nil then Indoor.marks = true end -- 地上標示開關（預設開）
local MAX_Z = 31
local GAP_WAIT_MS, GAP_RETRY_MS, GAP_MAX_TRIES = 5000, 2500, 2
-- 客戶端少 2 格：兩端各用自己那端的玩家座標，邊界上差一兩格時伺服器安靜丟，面板會等到逾時
local REACH = Gaps.REACH - 2
local GHOST_TEX = { "media/textures/MinidoracatBuilder/WallGhostN2x.png", "media/textures/MinidoracatBuilder/WallGhostW2x.png" }
local RED_KIND = { [1] = true, [4] = true, [5] = true }
local GAP_KEY = {
    [1] = "IGUI_MBLD_Indoor_Gap_Wall",
    [2] = "IGUI_MBLD_Indoor_Gap_DoorOpen",
    [3] = "IGUI_MBLD_Indoor_Gap_DoorBare",
    [4] = "IGUI_MBLD_Indoor_Gap_PostWall",
    [5] = "IGUI_MBLD_Indoor_Gap_Post",
    [6] = "IGUI_MBLD_Indoor_Gap_Stale",
    [7] = "IGUI_MBLD_Indoor_Gap_Inner",
}
local GAP_TONE = { [1] = "bad", [2] = "bad", [3] = "bad", [4] = "bad", [5] = "bad", [6] = "note", [7] = "note" }
local VALID_V = { gaps = true, closed = true, wide = true, wait = true }
local gapSeq, lastAskAt, hooked, ghostSprites = 0, nil, false, nil
local DX, DY = { 1, -1, 0, 0 }, { 0, 0, 1, -1 }
-- PlanMode.addMany 的失敗碼 → 句子（藍圖上限三句和規劃模式畫的時候同一句）
local ADD_WHY = { FULL = "IGUI_MBLD_PlanFull", TOO_WIDE = "IGUI_MBLD_PlanTooWide", TOO_HIGH = "IGUI_MBLD_PlanTooHigh",
    OFF = "IGUI_MBLD_Indoor_Err_OFF" }

local function title(z) return getText("IGUI_MBLD_Menu_Indoor") .. " " .. Messages.floor(z) end

local function bit(f, b) return f > 0 and math.floor(f / b) % 2 == 1 end

-- 區域算的「蓋住」（DataChunk.recalcRoofs，DataChunk.java:652-701），getRoofCnt 數的就是它：讀區域自己的格子旗標
-- （IsoRegions.getSquareFlags，和 getRoofCnt 同一份資料，客戶端沒讀進格子的位置也查得到）。由上往下傳：有地板（16）的層
-- 往下蓋；下一層沒旗標又不是封閉區就斷；收到的層有樓梯（32）也算蓋住；中間那層不是封閉區就不再往下傳
-- （挑高房間：探針 P7 z0、z1 有牆、z2 鋪地板，z0 每格都算蓋住）。
-- shortcut: 不知道 8×8 區塊的最高層（highestZ），那層的樓梯照算、只有 z0 的區塊照算樓梯；只差在區塊邊上的樓梯頂，真遇到再讀 DataChunk
function Indoor.covered(x, y, z)
    local down = false -- 從上一層傳下來的
    for zz = MAX_Z, z, -1 do
        local f = IsoRegions.getSquareFlags(x, y, zz)
        local h = down or bit(f, 32)
        if h then
            local r = IsoRegions.getIsoWorldRegion(x, y, zz)
            local enc = r ~= nil and r:isEnclosed()
            if f <= 0 and not enc then
                h = false
            elseif zz == z then
                return r ~= nil
            else
                h = enc
            end
        elseif zz == z then
            return false
        end
        down = h or bit(f, 16)
    end
    return false
end

-- 引擎的 haveRoof（IsoCell.checkHaveRoof，IsoCell.java:4392-4408）：上面任一層有 solidfloor 或 BlockRain 就算，中間圍不圍、
-- 樓梯都不管。isOutside＝不在房間而且沒有 haveRoof（IsoGridSquare.java:7306），伺服器不替自建房建房間（roomId 一直是 -1）
local function haveRoof(cell, x, y, z)
    for zz = z + 1, MAX_Z do
        local s = cell:getGridSquare(x, y, zz)
        if s and s:hasRainBlockingTile() then return true end
    end
    return false
end

local function mapRoom(s) return s ~= nil and s:getRoom() ~= nil and not s:isUserDefinedRoom() end

-- 原版作物的溫室：這格的房間定義名稱含 greenhouse（SFarmingSystem.lua:162-168）
local function greenhouse(s)
    local room = s:getRoom()
    local def = room and room:getRoomDef()
    return def ~= nil and string.contains(string.lower(def:getName() or ""), "greenhouse")
end

-- 音效另判室外（42.22.2 FMODAmbientWallLevelData.java:183-202）。只查點到的格子：
-- 地圖房間的關聯範圍比牆多一格；下方有房間時，屋頂上的加蓋不適用。
local function checkSoundTile(res, sq)
    if sq:getRoom() or res.outside then return end
    local grid = getWorld():getMetaGrid()
    if not grid then res.soundUnknown = true return end
    local b = grid:getAssociatedBuildingAt(res.x, res.y)
    if not b or b:isUserDefined() then return end
    local cell = getCell()
    local missing = false
    for z = res.z - 1, 0, -1 do
        local below = cell:getGridSquare(res.x, res.y, z)
        if not below then missing = true
        elseif below:getRoom() then return end
    end
    if missing then res.soundUnknown = true else res.soundShared = true end
end

-- 只提示本區臨外的牆和門，不把室內隔間、窗或疊在實牆上的裝飾算進去。
-- 先看同方向實牆，再看轉角、門片（FMODAmbientWallLevelData.java:110-181）。
local F = IsoFlagType
local function checkSoundEdge(res, s, other, d)
    if not s or not other then res.soundUnknown = true return end
    if not other:isOutside() or other:isInARoom() then return end
    local north = d >= 3
    local edge = (d == 1 or d == 3) and other or s -- 東、南的邊在鄰格
    if edge:has(north and F.WallN or F.WallW) then
        local wall = edge:getWall(north)
        if wall then
            local p = wall:getProperties()
            if p:has(north and F.HoppableN or F.HoppableW) or p:has(F.SpearOnlyAttackThrough) then
                res.soundWall = true
            end
            return
        end
    end
    if edge:has(F.WallNW) or edge:has(north and F.WindowN or F.WindowW) then return end
    local frame = edge:has(north and F.DoorWallN or F.DoorWallW)
        or edge:has(north and "DoorWallNTrans" or "DoorWallWTrans")
        or edge:has(north and IsoObjectType.doorFrN or IsoObjectType.doorFrW)
    if frame or edge:has(north and F.doorN or F.doorW) then
        local door = edge:getDoor(north and GridSquareEdgeFacingDirection.NORTH_SOUTH or GridSquareEdgeFacingDirection.EAST_WEST)
        if door then
            if door:IsOpen() then res.soundOpen = true end
        elseif frame then
            res.soundFrame = true
        else
            res.soundUnknown = true
        end
    elseif edge:has(north and F.WallNTrans or F.WallWTrans) or edge:has("WallNWTrans") then
        res.soundWall = true
    end
end

-- 查 sq 所在的區域。回 { x, y, z, under（地下：ours／room／wait／adopt／none，見下）, enclosed, inroom、outside（這格在客戶端的引擎實際值）,
-- mp、srvIn、srvOutside（多人：照伺服器規則算的這格）, kill（沙盒「室內作物死亡」）, greenhouse（原版作物的溫室，多人只認
-- 地圖房間：伺服器不替自建房建房間）, size, roof（引擎的格數與蓋住格數）,
-- big（超過 MAX 格，不逐格查）, room、dry、open（同區各格：算室內／擋雨但不算室內／露天的格數，多人照伺服器規則；
-- 客戶端沒有格子的位置不算）, joined（區域裡同時有地圖房子的格子和不是的格子：擴建連著原本的房子；整區都是地圖房子
-- 就是原版房子本身，不算）, missing＝{ { x, y }… } 沒蓋住的格子,
-- fix＝{ { x, y, z + 1, 0 }… } 其中補得了封頂的, upper（上一層也是封閉區＝挑高，缺口在更上面）、nofloor（地上沒有地板）各幾格 }
function Indoor.check(sq)
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local res = { x = x, y = y, z = z, missing = {}, fix = {}, room = 0, dry = 0, open = 0, upper = 0, nofloor = 0 }
    -- 引擎查 z < 0 的區域會陣列越界（Circuits.lua:300），地下只看這一格：有房間就算室內（房名分本工具的與地圖／別的 MOD 的）；
    -- 沒房間但在本工具的地下室集合＝延後批次還沒登錄（Basement.growLater，停手約 GROW_QUIET 毫秒）；都不是而 z=-1 有地板＝
    -- 別人留下的地下格，在旁邊挖一格會被收進來（BasementLedger orphans）
    if z < 0 then
        local room = sq:getRoom()
        local def = room and room:getRoomDef()
        if def then
            res.under = def:getName() == B.Basement.ROOM and "ours" or "room"
        elseif B.Basement.has(x, y, z) then
            res.under = "wait"
        else
            res.under = (z == -1 and sq:getFloor()) and "adopt" or "none"
        end
        return res
    end
    res.map = mapRoom(sq)
    local r = IsoRegions.getIsoWorldRegion(x, y, z)
    res.enclosed = r ~= nil and r:isEnclosed()
    res.inroom, res.outside = sq:isInARoom(), sq:isOutside()
    local srvFull = res.enclosed and r:getRoofCnt() == r:getSquareSize()
    if isClient() then
        res.mp = true
        res.srvIn = srvFull or res.map
        res.srvOutside = not res.map and not haveRoof(getCell(), x, y, z)
    end
    local opt = getSandboxOptions():getOptionByName("KillInsideCrops")
    res.kill = opt ~= nil and opt:getValue() == true
    res.greenhouse = (not res.mp or res.map) and greenhouse(sq)
    if res.inroom then checkSoundTile(res, sq) end
    -- 沒圍起來的區域漏到外面（探針 P7 缺一片牆時 5,178 格），格數沒有意義，不逐格查
    if not res.enclosed then return res end
    res.size, res.roof = r:getSquareSize(), r:getRoofCnt()
    if res.size > Indoor.MAX then
        res.big = true
        return res
    end
    -- 沿四鄰走同一個區域（照 Circuits.regionObjects）：只用座標查區域，客戶端沒有格子的位置也查得到
    local cell, id = getCell(), r:getID()
    local seen, queue, head = { [x .. "," .. y] = true }, { x, y }, 1
    local anyMap, anyOwn = false, false
    while head < #queue and head < 2 * Indoor.MAX do
        local cx, cy = queue[head], queue[head + 1]
        head = head + 2
        local s = cell:getGridSquare(cx, cy, z)
        local cov = Indoor.covered(cx, cy, z)
        if s then
            local inroom, outside = s:isInARoom(), s:isOutside()
            local m = mapRoom(s)
            if res.mp then
                inroom = srvFull or m
                outside = not m and not haveRoof(cell, cx, cy, z)
            end
            if inroom then
                res.room = res.room + 1
            elseif outside then
                res.open = res.open + 1
            else
                res.dry = res.dry + 1
            end
            if m then anyMap = true else anyOwn = true end
        end
        if not cov then
            res.missing[#res.missing + 1] = { cx, cy }
            -- 封頂排在上一層、正下方要有地板（Check.item）；最高層上面沒有樓層
            local up = z < MAX_Z and IsoRegions.getIsoWorldRegion(cx, cy, z + 1)
            if up and up:isEnclosed() then
                res.upper = res.upper + 1
            elseif z < MAX_Z and s and s:getFloor() then
                res.fix[#res.fix + 1] = { cx, cy, z + 1, 0 }
            elseif z < MAX_Z then
                res.nofloor = res.nofloor + 1
            end
        end
        for d = 1, 4 do
            local nx, ny = cx + DX[d], cy + DY[d]
            local k = nx .. "," .. ny
            if seen[k] == nil then
                local nr = IsoRegions.getIsoWorldRegion(nx, ny, z)
                seen[k] = nr ~= nil and nr:getID() == id
                if seen[k] then
                    queue[#queue + 1] = nx
                    queue[#queue + 1] = ny
                end
            end
            -- 凹角的兩條外邊共用一個鄰格，格子只查一次區域，邊要各看一次。
            if res.inroom and not seen[k] then checkSoundEdge(res, s, cell:getGridSquare(nx, ny, z), d) end
        end
    end
    if res.inroom and (res.room + res.dry + res.open < res.size) then res.soundUnknown = true end
    res.joined = anyMap and anyOwn
    return res
end

-- 框裡的每一行：{ { s, tone }… }，tone＝ok／bad／note（顏色只是輔助，字本身寫出有沒有、算不算）
function Indoor.lines(res)
    local out = {}
    local function add(tone, key, ...)
        out[#out + 1] = { s = getText(key, ...), tone = tone }
    end
    if res.gone then add("note", "IGUI_MBLD_Indoor_Gone") end -- 重新檢查時原格已卸載：下面是上一次的結果
    if res.under then
        local u = res.under
        if u == "ours" or u == "room" then
            add("ok", u == "ours" and "IGUI_MBLD_Indoor_Under" or "IGUI_MBLD_Indoor_UnderRoom")
        elseif u == "wait" then
            add("note", "IGUI_MBLD_Indoor_UnderWait")
        else
            add("bad", "IGUI_MBLD_Indoor_UnderNot")
            if u == "adopt" then
                -- 建議靠挖一格：裝了 Basement Building（Basement.pre 回 DIG_BD）或挖不了（管理員關掉、土牆補丁沒生效）
                -- 時照做也挖不了，改說為什麼挖不了
                local off = B.Basement.bd() and "DIG_BD" or Entry.why(Entry.DIG_CELL)
                if off then
                    out[#out + 1] = { s = Messages.refusal(off:sub(1, 8) == "DISABLED" and "DISABLED" or off), tone = "note" }
                else
                    add("note", "IGUI_MBLD_Indoor_UnderAdopt", tostring(B.Basement.MAX))
                end
            end
        end
        return out
    end
    -- 伺服器照區域牆位元算出已經圍好（這邊的區域還沒更新）：不寫「沒圍起來」，只留下面伺服器那行。
    -- 地圖原有建築的範圍牆拆光也算室內（格子的房間照地圖定義，拆物件不會改）：沒圍起來不寫，下面另寫 MapRoom 那句（issue #33）
    local gapClosed = res.gap and res.gap.v == "closed" and res.gap.s == "done"
    if not gapClosed and (res.enclosed or not res.map) then
        add(res.enclosed and "ok" or "bad", res.enclosed and "IGUI_MBLD_Indoor_Closed" or "IGUI_MBLD_Indoor_Open")
    end
    if res.gap then
        local g = res.gap
        if g.s == "due" or g.s == "sent" then
            add("note", "IGUI_MBLD_Indoor_Gap_Ask")
        elseif g.s == "far" then
            add("note", "IGUI_MBLD_Indoor_Gap_TooFar", tostring(REACH))
        elseif g.s == "timeout" then
            add("bad", "IGUI_MBLD_Indoor_Gap_Timeout")
        elseif g.s == "done" then
            if g.v == "closed" then
                add("ok", "IGUI_MBLD_Indoor_Gap_Closed")
            elseif g.v == "wide" then
                add("note", "IGUI_MBLD_Indoor_Gap_Wide")
            elseif g.v == "wait" then
                add("note", g.due and "IGUI_MBLD_Indoor_Gap_Wait" or "IGUI_MBLD_Indoor_Gap_WaitEnd")
            elseif g.v == "gaps" then
                local byKind, counts, total = {}, {}, 0
                for _, seg in ipairs(g.segs or {}) do
                    local kd = seg.kind
                    if not byKind[kd] then
                        byKind[kd] = {}
                        counts[kd] = 0
                    end
                    local list = byKind[kd]
                    list[#list + 1] = seg
                    counts[kd] = counts[kd] + seg.len
                    if kd <= 5 then total = total + seg.len end
                end
                -- 總數只算補了就圍得起來的 1–5 類（6 類已在重算）；截斷時數字不完整，有 7 類（通到隔壁）時隔壁那區不一定圍好，
                -- 補完也不保證，都不寫
                if total > 0 and not g.more and not byKind[7] then
                    add("bad", "IGUI_MBLD_Indoor_Gap_Sum", tostring(total), tostring(g.c or 0))
                end
                local sideN = getText("IGUI_MBLD_Indoor_Side_N")
                local sideW = getText("IGUI_MBLD_Indoor_Side_W")
                for kd = 1, 7 do
                    local list = byKind[kd]
                    if list and #list > 0 then
                        local parts = {}
                        local shown = math.min(#list, Indoor.SHOW)
                        for i = 1, shown do
                            local seg = list[i]
                            if seg.len > 1 then
                                local ex, ey = seg.x, seg.y
                                if seg.side == 1 then ex = seg.x + seg.len - 1 else ey = seg.y + seg.len - 1 end
                                parts[i] = seg.x .. "," .. seg.y .. "-" .. ex .. "," .. ey .. " "
                                    .. (seg.side == 1 and sideN or sideW)
                            else
                                parts[i] = seg.x .. "," .. seg.y .. " " .. (seg.side == 1 and sideN or sideW)
                            end
                        end
                        local coords = table.concat(parts, "  ") .. (#list > Indoor.SHOW and " ..." or "")
                        local key = GAP_KEY[kd]
                        if kd == 6 and not g.due then key = "IGUI_MBLD_Indoor_Gap_StaleEnd" end -- 自動再查用完了或沒回應
                        add(GAP_TONE[kd], key, tostring(counts[kd]), coords)
                    end
                end
                if g.more then add("note", "IGUI_MBLD_Indoor_Gap_More", tostring(Gaps.MAX_SEGS)) end
                if (g.far or 0) > 0 then add("note", "IGUI_MBLD_Indoor_Gap_Far", tostring(g.far)) end
            end
            -- 自動再查沒回應：上面留上一次的結果與標示
            if g.lost then add("bad", "IGUI_MBLD_Indoor_Gap_Timeout") end
        end
    end
    local left = res.size and res.size - res.roof or 0
    if res.size then add(left == 0 and "ok" or "bad", "IGUI_MBLD_Indoor_Roof", tostring(res.roof), tostring(res.size)) end
    if res.big then add("bad", "IGUI_MBLD_Indoor_Big", tostring(Indoor.MAX)) end
    local function state(inroom, outside)
        return inroom and "IGUI_MBLD_Indoor_In" or outside and "IGUI_MBLD_Indoor_Open_Sky" or "IGUI_MBLD_Indoor_Dry"
    end
    -- 淋雨、體溫、作物照伺服器：多人以伺服器那行為準
    local inroom, outside = res.inroom, res.outside
    if res.mp then
        add(res.inroom and "ok" or "bad", "IGUI_MBLD_Indoor_Here", getText(state(res.inroom, res.outside)))
        add(res.srvIn and "ok" or "bad", "IGUI_MBLD_Indoor_Srv", getText(state(res.srvIn, res.srvOutside)))
        inroom, outside = res.srvIn, res.srvOutside
    else
        add(inroom and "ok" or "bad", state(inroom, outside))
    end
    if res.map then add("note", "IGUI_MBLD_Indoor_MapRoom") end
    if res.inroom then
        if res.soundShared then add("note", "IGUI_MBLD_Indoor_SoundShared") end
        if res.soundWall then add("note", "IGUI_MBLD_Indoor_SoundWall") end
        if res.soundOpen then add("note", "IGUI_MBLD_Indoor_SoundOpen") end
        if res.soundFrame then add("note", "IGUI_MBLD_Indoor_SoundFrame") end
        if res.soundUnknown or res.big or not (res.enclosed or res.map) then add("note", "IGUI_MBLD_Indoor_SoundUnknown") end
    end
    if res.enclosed and not res.big then
        if res.mp and res.inroom ~= res.srvIn and left > 0 then
            add("note", "IGUI_MBLD_Indoor_Differ", tostring(left))
        elseif inroom then
            -- 已算室內但沒蓋滿（單機蓋住至少一半就建房間）：只寫事實。多人伺服器已算、這邊還沒刷新：等一下再查
            if left > 0 then
                add("note", "IGUI_MBLD_Indoor_InPart", tostring(left))
            elseif res.mp and not res.inroom then
                add("note", "IGUI_MBLD_Indoor_Wait")
            end
        elseif left > 0 then
            add("note", "IGUI_MBLD_Indoor_FillAll", tostring(left))
        else
            add("note", "IGUI_MBLD_Indoor_Wait")
        end
    end
    if res.enclosed and not res.big and (res.dry > 0 or res.open > 0) then
        add("note", "IGUI_MBLD_Indoor_Cells", tostring(res.room), tostring(res.dry), tostring(res.open))
    end
    if res.joined then add("note", "IGUI_MBLD_Indoor_Joined") end
    local opt = getText("Sandbox_KillInsideCrops")
    if outside then
        add("note", "IGUI_MBLD_Indoor_Crop_Out")
    else
        local die = res.kill and not res.greenhouse
        add(die and "bad" or "note", die and "IGUI_MBLD_Indoor_Crop_Die"
            or res.kill and "IGUI_MBLD_Indoor_Crop_House" or "IGUI_MBLD_Indoor_Crop_Ok", opt)
    end
    local n = #res.missing
    if n > 0 then
        local at = {}
        for i = 1, math.min(n, Indoor.SHOW) do at[i] = res.missing[i][1] .. "," .. res.missing[i][2] end
        add("bad", "IGUI_MBLD_Indoor_Missing", tostring(n), table.concat(at, "  ") .. (n > Indoor.SHOW and " ..." or ""))
        if res.nofloor > 0 then add("note", "IGUI_MBLD_Indoor_NoFloor", tostring(res.nofloor)) end
        if res.upper > 0 then add("note", "IGUI_MBLD_Indoor_Upper", tostring(res.upper)) end
        if #res.fix > 0 then add("note", "IGUI_MBLD_Indoor_FixHint") end
    end
    -- 規則那一句單獨一個 key：單機蓋住至少一半（getRoofedPercentage≥0.5）、多人全蓋，要改只改這一句的 16 語
    add("note", "IGUI_MBLD_Indoor_Rule")
    add("note", "IGUI_MBLD_Indoor_Note")
    return out
end

-- 藍圖已排了別的地板片的格子（照圖蓋缺料中斷後才來查之類）：{ ["x,y,z"（藍圖座標）] = true }。多格地板照朝向展開佔地
-- （Runner.footOf，同照圖蓋算哪幾格會換），錨點不在那格也算
local function plannedFloors(plan)
    local out, footOf = {}, B.Runner.footOf
    B.Plan.each(plan, function(p)
        local item = plan.items[p.it]
        local id = item and item.id
        local e = type(id) == "string" and id ~= Entry.SEAL and id:sub(1, 7) ~= "recipe:" and Entry.resolve(id)
        if e and e.kind == "floor" then
            for _, f in ipairs(footOf(id, p.d)) do out[(p.x + f[1]) .. "," .. (p.y + f[2]) .. "," .. (p.z + f[3])] = true end
        end
    end)
    return out
end

-- 補封頂：開規劃（沒開的話）、規劃樓層換到上一層（加進去的白框看得到），缺格整批加進藍圖。回 加了幾片，或 nil。
-- 先算藍圖放不放得下：放不下時規劃、樓層都不動（沒有藍圖時照新藍圖的原點算）。藍圖同格已排了別的地板的不排：
-- 那片蓋好就蓋住了，兩片都排的話照圖蓋會互相替換（Check.item 也不准封頂換掉已有的地板）
function Indoor.fix(playerNum, res)
    local PM = B.PlanMode
    local player = getSpecificPlayer(playerNum)
    local function fail(key)
        Messages.toast(player, getText(key), title(res.z))
        return nil
    end
    if not (PM and PM.addMany) then return fail(ADD_WHY.OFF) end
    -- 管理員關掉地板種類或 invisible_01 圖塊組：照圖蓋時伺服器照樣擋，這裡先說
    local off = Entry.why(Entry.SEAL)
    if off then
        Messages.toast(player, Messages.refusal(off:sub(1, 8) == "DISABLED" and "DISABLED" or off), title(res.z))
        return nil
    end
    local plan = PM.plan()
    if not (plan and plan.ox) then
        plan = B.Plan.new("")
        plan.ox, plan.oy, plan.oz = res.x, res.y, res.z
    end
    local cells, floors = {}, plannedFloors(plan)
    for _, c in ipairs(res.fix) do
        if not floors[(c[1] - plan.ox) .. "," .. (c[2] - plan.oy) .. "," .. (c[3] - plan.oz)] then cells[#cells + 1] = c end
    end
    if #cells == 0 then
        Messages.toast(player, getText("IGUI_MBLD_Indoor_InPlan"), title(res.z))
        return 0
    end
    local over = PM.overflow(plan, cells, Entry.SEAL, 0)
    if over then return fail(ADD_WHY[over] or ADD_WHY.OFF) end
    if not PM.planning() and not PM.toggle(playerNum) then return fail(ADD_WHY.OFF) end
    PM.setLevel(res.z + 1)
    local n, why = PM.addMany(playerNum, { { id = Entry.SEAL, cells = cells } })
    if not n then return fail(ADD_WHY[why] or ADD_WHY.OFF) end
    local say = n > 0 and getText("IGUI_MBLD_Indoor_Added", tostring(n)) or getText("IGUI_MBLD_Indoor_InPlan")
    Messages.toast(player, say, title(res.z))
    return n
end

-- ---------------------------------------------------------------- 結果框（框架 Window，同一區拆除的確認面板寫法）

local Panel = {}
Panel.__index = Panel

Indoor.fnTick = Indoor.fnTick or function() MinidoracatBuilder.Indoor.tick() end
Indoor.fnRender = Indoor.fnRender or function() MinidoracatBuilder.Indoor.renderMarks() end

local function hook(on)
    if hooked == on then return end
    hooked = on
    if on then
        Events.OnTick.Add(Indoor.fnTick)
        Events.OnPostRender.Add(Indoor.fnRender)
    else
        Events.OnTick.Remove(Indoor.fnTick)
        Events.OnPostRender.Remove(Indoor.fnRender)
    end
end

local function syncMarks()
    local p = Indoor.panel
    local g = p and p.res and p.res.gap
    if p and Indoor.marks and g and g.s == "done" and g.v == "gaps" and g.segs and #g.segs > 0 then
        Indoor.marking = g.segs
    else
        Indoor.marking = nil
    end
end

local function loadGhosts()
    if ghostSprites ~= nil then return ghostSprites end
    if not (IsoSprite and IsoSprite.new) then return nil end
    ghostSprites = {}
    for i, tex in ipairs(GHOST_TEX) do
        local s = IsoSprite.new()
        s:LoadSingleTexture(tex)
        ghostSprites[i] = s
    end
    return ghostSprites
end

-- 地上標示（只在面板開著時掛 OnPostRender；玩家站在那一層才畫；不配置表）。分割畫面每個視口各觸發一次、觸發前引擎把
-- 目前玩家換成那個視口的（IngameState.java:1197-1200,1292-1293）：只畫在開面板那位的視口
function Indoor.renderMarks()
    local segs = Indoor.marking
    local p = Indoor.panel
    if not (segs and p and p.res) then return end
    local player = getSpecificPlayer(p.playerNum or 0)
    local z = p.res.z
    if not player or getPlayer() ~= player or math.floor(player:getZ()) ~= z then return end
    local sprites = loadGhosts()
    if not sprites then return end
    for i = 1, #segs do
        local seg = segs[i]
        local spr = sprites[seg.side]
        if spr then
            local r, g, b = 1, 0.8, 0.3
            if RED_KIND[seg.kind] then r, g, b = 1, 0.12, 0.12 end
            local dx, dy = 1, 0
            if seg.side == 2 then dx, dy = 0, 1 end
            for k = 0, seg.len - 1 do
                spr:RenderGhostTileColor(seg.x + dx * k, seg.y + dy * k, z, r, g, b, 0.85)
            end
        end
    end
end

local function discard(p)
    if Indoor.panel == p then
        Indoor.panel = nil
        Indoor.marking = nil
        hook(false)
    end
    if p and p.win then
        pcall(function()
            p.win:setVisible(false)
            p.win:removeFromUIManager()
        end)
    end
end

-- 手把右搖桿捲結果（同 Window.lua 的 padScroll）：焦點在捲動區時框架自己捲（Focus.lua:1372），焦點在按鈕或還沒
-- 按過十字鍵時框架不捲，這裡補；門檻、速度同框架
local function padScroll(p)
    local F, box = p.UI.Focus, p.box
    if not (F and F.holdsJoypad and F.focused and getJoypadAimingAxisY and F.holdsJoypad(p.win)) or F.focused() == box then return end
    local data = getJoypadData(p.playerNum)
    local axis = data and getJoypadAimingAxisY(data.id) or 0
    if axis <= 0.75 and axis >= -0.75 then return end
    local room = math.max(0, (box:getScrollHeight() or 0) - box.height)
    if room <= 0 then return end
    local ms = UIManager and UIManager.getMillisSinceLastRender and UIManager.getMillisSinceLastRender() or 33.3
    local y = (box:getYScroll() or 0) - (axis > 0 and 20 or -20) * ms / 33.3
    box:setYScroll(math.max(-room, math.min(0, y)))
end

-- 捲動區（框架 kind="scroll"）上下鍵：框架捲一行，捲到底（頂）還是當「已處理」（Focus.lua scrollBy 夾住後回 true），
-- 手把沒有 Tab，十字鍵就走不到下面的按鈕（de6 960×540 實機）。到邊時這裡照框架說明「到邊就移到上／下一個目標」移過去
local function boxKey(p, key)
    local box, F = p.box, p.UI.Focus
    local room = math.max(0, (box:getScrollHeight() or 0) - box.height)
    if room <= 0 or not (F and F.step) then return false end -- 沒捲軸時框架自己會移
    local y = box:getYScroll() or 0
    if key == Keyboard.KEY_DOWN and y <= -room + 0.5 then return F.step(p.win, 1) end
    if key == Keyboard.KEY_UP and y >= -0.5 then return F.step(p.win, -1) end
    return false
end

function Panel.new(UI, playerNum, res, lines, old)
    local theme = UI.Theme.create({ variant = "dark" })
    local s = getTextManager():getFontHeight(UIFont.Small) / 16 -- 字級比例（同 Window.lua 的 W.create）
    local w = math.min(getPlayerScreenWidth(playerNum) - 40, math.floor(400 * s))
    local self = setmetatable({ UI = UI, playerNum = playerNum, res = res, theme = theme }, Panel)
    local win = UI.Window.new({ x = 0, y = 0, width = w, height = 100, title = title(res.z), theme = theme, opaque = true,
        onClose = function() discard(self) end })
    win.onEscape = function()
        win:close()
        return true
    end
    self.win = win
    Indoor.panel = self -- 建到一半出錯時 Indoor.show 收得到
    self:fill(res, lines, old)
    win:addToUIManager()
    return self
end

-- 放結果與按鈕。非同步結果到了時對同一個 Window 再放一次（Indoor.show 的 inPlace）：先拿掉上一次放的，不重新加進
-- UIManager（AddUI 接在清單尾端、一律畫在最上層，UIManager.java:112-116,499-503；框架 onShown 會接走鍵盤與手把焦點）
function Panel:fill(res, lines, old)
    local UI, win, playerNum, theme = self.UI, self.win, self.playerNum, self.theme
    for _, el in ipairs(self.kids or {}) do win:removeChild(el) end
    local kids = {}
    self.kids, self.res = kids, res
    local c = theme.colors
    local tone = { ok = c.text, bad = c.warning, note = c.textMuted }
    local font = UIFont.Small
    local tm = getTextManager()
    local fh = tm:getFontHeight(font)
    local sx, sy = getPlayerScreenLeft(playerNum), getPlayerScreenTop(playerNum)
    local sw, sh = getPlayerScreenWidth(playerNum), getPlayerScreenHeight(playerNum)
    local w = win.width
    -- 結果放捲動區（右邊留捲軸槽，同 Capture 的摘要區）：小解析度、大字放不下時捲動，按鈕一直在視窗裡（de1 960×540 實機溢出）
    local box = UI.ScrollPanel.new({ x = 0, y = 0, width = w, height = fh, theme = theme })
    local innerW = box:contentWidth() - PAD
    local rows, y = {}, 0
    for _, l in ipairs(lines) do
        for _, line in ipairs(UI.Text.wrap(l.s, innerW, font)) do -- 框架快取，只讀；德文長句照寬度換行
            rows[#rows + 1] = { s = line, y = y, c = tone[l.tone] }
            y = y + fh
        end
        y = y + 2
    end
    local btnH = fh + 10
    local top = win:contentTop() + GAP

    -- 準備按鈕並計算可能折行的高度
    local btns = {}
    local function makeBtn(label, style, onClick)
        local bw = math.min(tm:MeasureStringX(font, label) + 20, w - PAD * 2)
        local b = UI.Button.new({ x = 0, y = 0, width = bw, height = btnH, title = label,
            style = style, theme = theme, font = font, onClick = onClick })
        btns[#btns + 1] = b
    end
    if #res.fix > 0 and not res.big then
        makeBtn(getText("IGUI_MBLD_Indoor_Fix", tostring(#res.fix)), "primary", function()
            if Indoor.fix(playerNum, res) then win:close() end
        end)
    end
    if res.gap ~= nil then
        local markLabel = getText(Indoor.marks and "IGUI_MBLD_Indoor_Marks_On" or "IGUI_MBLD_Indoor_Marks_Off")
        makeBtn(markLabel, nil, function()
            Indoor.marks = not Indoor.marks
            syncMarks()
            if Indoor.panel == self and self.win then
                Indoor.show(playerNum, res, { x = win:getX(), y = win:getY() }, true)
            end
        end)
    end
    makeBtn(getText("IGUI_MBLD_Indoor_Recheck"), nil, function()
        Indoor.recheck(playerNum)
    end)
    makeBtn(getText("UI_Close"), nil, function() win:close() end)

    -- 由右往左排，放不下時折成多列（每列各自靠右對齊）
    local rowLists, curRow, curW = {}, {}, 0
    for _, b in ipairs(btns) do
        local need = curW == 0 and b.width or (curW + GAP + b.width)
        if curW > 0 and need > w - PAD * 2 then
            rowLists[#rowLists + 1] = curRow
            curRow, curW = { b }, b.width
        else
            curRow[#curRow + 1] = b
            curW = need
        end
    end
    if #curRow > 0 then rowLists[#rowLists + 1] = curRow end
    local btnAreaH = #rowLists * btnH + math.max(0, #rowLists - 1) * GAP

    local below = GAP + btnAreaH + PAD
    local view = math.max(fh, math.min(y, sh - 40 - top - below))
    local h = top + view + below
    win:setHeight(h)
    if old then
        win:setX(math.max(sx, math.min(old.x, sx + sw - w)))
        win:setY(math.max(sy, math.min(old.y, sy + sh - h)))
    else
        -- 開在右邊、上下置中：玩家站在畫面正中間，檢查的房子和地上標的缺口在他附近，開在正中間會蓋住，補牆時也點到框上
        -- （2026-12-03 導覽試跑 tour-indoor；使用者裁定改開在側邊）。右邊留 40 同導覽錄影原本拖過去的位置
        win:setX(math.max(sx, sx + sw - w - 40))
        win:setY(sy + math.floor((sh - h) / 2))
    end
    box:setY(top)
    box:setHeight(view)
    win:addChild(box)
    kids[#kids + 1] = box
    self.box = box
    box.onFocusKey = function(_, key) return boxKey(self, key) end
    local body = ISPanel:new(0, 0, box:contentWidth(), y)
    body:initialise()
    body.background = false
    body.render = function(el)
        padScroll(self)
        for i = 1, #rows do
            local r = rows[i]
            el:drawText(r.s, PAD, r.y, r.c.r, r.c.g, r.c.b, r.c.a or 1, font)
        end
    end
    box:addChild(body)

    local by = top + view + GAP
    for _, rlist in ipairs(rowLists) do
        local rx = w - PAD
        for i = #rlist, 1, -1 do
            local b = rlist[i]
            rx = rx - b.width
            b:setX(rx)
            b:setY(by)
            rx = rx - GAP
        end
        for _, b in ipairs(rlist) do
            win:addChild(b)
            kids[#kids + 1] = b
        end
        by = by + btnH + GAP
    end
end

local function inReach(player, res)
    if not (player and res) then return false end
    local px, py = math.floor(player:getX()), math.floor(player:getY())
    return math.abs(res.x - px) <= REACH and math.abs(res.y - py) <= REACH
end

local function nextDue(now)
    if lastAskAt and now >= lastAskAt and now - lastAskAt < Gaps.MS then
        return lastAskAt + Gaps.MS
    end
    return now
end

-- 非同步結果到了（或走太遠、逾時）：同一個框原位換內容，不搶前景與焦點
local function refresh(p)
    if p.win then Indoor.show(p.playerNum, p.res, { x = p.win:getX(), y = p.win:getY() }, true) end
end

local function sendGap(p, g, now)
    local player = getSpecificPlayer(p.playerNum or 0)
    if not inReach(player, p.res) then
        g.s, g.due, g.sentAt = "far", nil, nil
        syncMarks()
        refresh(p)
        return
    end
    gapSeq = gapSeq % 2000000000 + 1
    local n = gapSeq
    g.s, g.n, g.due, g.sentAt = "sent", n, nil, now
    lastAskAt = now
    if B.Client and B.Client.askGaps then
        B.Client.askGaps(player, n, p.res.x, p.res.y, p.res.z)
    end
end

function Indoor.tick()
    local p = Indoor.panel
    local g = p and p.res and p.res.gap
    if not g then return end
    local now = getTimestampMs()
    if g.s == "due" then
        if now >= g.due or g.due - now > 60000 then
            sendGap(p, g, now)
        end
    elseif g.s == "sent" then
        local at = g.sentAt or now
        if now < at then g.sentAt = now; return end
        if now - at >= GAP_WAIT_MS then
            g.sentAt = nil
            if g.v then -- 自動再查沒回應：留著上一次的結果與標示，加一行逾時
                g.s, g.lost = "done", true
            else
                g.s = "timeout"
            end
            syncMarks()
            refresh(p)
        end
    elseif g.s == "done" and g.due then
        if now >= g.due or g.due - now > 60000 then
            sendGap(p, g, now)
        end
    end
end

local function parseSegs(flat)
    local out = {}
    if type(flat) ~= "table" then return out end
    for i = 1, #flat - 4, 5 do
        local x, y = tonumber(flat[i]), tonumber(flat[i + 1])
        local side, len, kd = tonumber(flat[i + 2]), tonumber(flat[i + 3]), tonumber(flat[i + 4])
        if x and y and side and len and kd
            and x == math.floor(x) and y == math.floor(y)
            and (side == 1 or side == 2)
            and len == math.floor(len) and len >= 1 and len <= 64
            and kd == math.floor(kd) and kd >= 1 and kd <= 7 then
            out[#out + 1] = { x = x, y = y, side = side, len = len, kind = kd }
        end
    end
    return out
end

function Indoor.onGaps(args)
    local p = Indoor.panel
    local g = p and p.res and p.res.gap
    if not (p and g and g.s == "sent") then return end
    if type(args) ~= "table" or args.n ~= g.n or not VALID_V[args.v] then return end
    local v = args.v
    g.s = "done"
    g.v = v
    g.segs = v == "gaps" and parseSegs(args.g) or {}
    g.c = tonumber(args.c) or 0
    g.more = args.more == true
    g.far = tonumber(args.far) or 0
    g.fix = tonumber(args.fix) or 0
    g.sentAt = nil
    g.due = nil
    g.lost = nil
    if (v == "wait" or g.fix > 0) and (g.tries or 0) < GAP_MAX_TRIES then
        g.tries = (g.tries or 0) + 1
        g.due = getTimestampMs() + GAP_RETRY_MS
    end
    syncMarks()
    refresh(p)
end

local function toastLines(player, res, lines)
    local t = {}
    for i, l in ipairs(lines) do t[i] = l.s end
    Messages.toast(player, table.concat(t, "\n"), title(res.z), #t + 4)
    return false
end

-- inPlace＝框已開著時原位換內容（Panel:fill），換不了才重建。換新框時不拆事件：OnTick 回呼裡拆掉再掛回，回呼被接到清單尾端，
-- 排在後面的那一個會被跳過一次（Event.java:52-64）
function Indoor.show(playerNum, res, old, inPlace)
    local player = getSpecificPlayer(playerNum)
    if not player then return false end
    local lines = Indoor.lines(res)
    local W = B.Window
    local UI = W and W.ui({ "window", "controls", "textWrap", "scrollPanel" })
    if UI == nil then return toastLines(player, res, lines) end
    local prev = Indoor.panel
    if inPlace and prev and prev.win then
        local ok, err = pcall(prev.fill, prev, res, lines, old)
        if ok then
            syncMarks()
            return true
        end
        print(LOG .. "indoor panel refill failed: " .. tostring(err))
    end
    if prev then
        Indoor.panel = nil -- discard 只收掉舊框，不拆事件
        prev.win:close()
    end
    local ok, p = pcall(Panel.new, UI, playerNum, res, lines, old)
    if not ok then
        print(LOG .. "indoor panel build failed: " .. tostring(p))
        discard(Indoor.panel) -- Panel.new 建到一半已設 Indoor.panel：連框一起收；nil 時只清標示、拆事件
        return toastLines(player, res, lines)
    end
    Indoor.panel = p
    syncMarks()
    hook(true)
    p.win:setVisible(true) -- 框架 Window：Focus.onFocus＋takeJoypad（鍵盤 Tab、手把十字鍵選按鈕）
    p.win:bringToTop()
    return true
end

local function openAt(playerNum, sq, old)
    local player = getSpecificPlayer(playerNum)
    if not (player and sq) then return false end
    local res = Indoor.check(sq)
    local W = B.Window
    local UI = W and W.ui({ "window", "controls", "textWrap", "scrollPanel" })
    if UI ~= nil and not res.under and not res.enclosed and not res.map then
        if inReach(player, res) then
            res.gap = { s = "due", due = nextDue(getTimestampMs()), tries = 0 }
        else
            res.gap = { s = "far", tries = 0 }
        end
    end
    return Indoor.show(playerNum, res, old, nil)
end

-- 右鍵「這裡算室內嗎？」：查一次、開結果框（同時只開一個，新的取代舊的）。框架缺或建不起來時把結果寫成通知
function Indoor.open(playerNum, sq)
    return openAt(playerNum, sq, nil)
end

-- 「重新檢查」：原位重查（受 2 秒冷卻）。原來那格已卸載時不改查腳下（結果會換成別的地方），照舊結果標「走近再查」
function Indoor.recheck(playerNum)
    local p = Indoor.panel
    local player = getSpecificPlayer(playerNum)
    if not player then return false end
    local sq, old = nil, nil
    if p and p.res then
        sq = getCell():getGridSquare(p.res.x, p.res.y, p.res.z)
        if p.win then old = { x = p.win:getX(), y = p.win:getY() } end
        if sq == nil then
            if p.res.gap then p.res.gap = { s = "far", tries = 0 } else p.res.gone = true end
            return Indoor.show(playerNum, p.res, old, true)
        end
    end
    if sq == nil then sq = player:getCurrentSquare() end
    return openAt(playerNum, sq, old)
end

return Indoor
