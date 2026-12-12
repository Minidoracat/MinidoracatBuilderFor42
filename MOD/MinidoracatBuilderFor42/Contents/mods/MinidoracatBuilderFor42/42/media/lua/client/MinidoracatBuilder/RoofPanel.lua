-- 屋頂助手面板：選形狀、方向、山牆、樓層，按「拖出範圍」拖一個長方形，Roof.layout 排出的片整批加進藍圖
-- （PlanMode.addMany：一步，復原一次整個收回）。形狀只在這裡選（建造視窗詳情只畫示範房）；詳情的「屋頂助手」鈕只認
-- RoofPanel.available／open。
-- 拖範圍用 Cursor.startArea（一區拆除、框選同一個長方形游標）：拖的是地面上房子的範圍，屋頂排在規劃樓層的正上方。
-- 手把沒有長方形游標（startArea 回 nil，使用者 2026-11-01 裁定手把不做長方形）：拖出範圍鈕停用並說明。
-- 框架缺或太舊時只跳通知（UI AGENTS 契約 3：不 error）。PlanMode、Window、Index、Names 都晚綁定。
require "MinidoracatBuilder/Roof"
require "MinidoracatBuilder/Messages"
require "MinidoracatBuilder/RoofView"

MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local RP = B.RoofPanel or {}
B.RoofPanel = RP
local Roof, Messages = B.Roof, B.Messages

local LOG = "[MinidoracatBuilderFor42] "
local PAD, GAP = 8, 6
RP.CAPS = { "window", "controls", "dropdown", "scrollPanel" }
-- 這次的選擇（關掉再開照舊）：pn、set（Roof.family）、shape、dir、gableTs（山牆圖塊組，"" 是不放）、gable（Roof.gableFamily）、
-- gableWait（選了山牆但它的貼圖還沒載好，gable 還是 nil：排之前與面板每 0.5 秒再認一次）
RP.st = { gableTs = "" }
-- PlanMode.addMany 的失敗碼 → 屋頂自己的句子（addMany 失敗時不跳通知）。TOO_HIGH 和 Roof.layout 的同一句（兩種都是超過藍圖層數）
local ADD_WHY = { FULL = "IGUI_MBLD_Roof_Err_FULL", TOO_WIDE = "IGUI_MBLD_Roof_Err_PLAN_WIDE",
    TOO_HIGH = "IGUI_MBLD_Roof_Err_TOO_HIGH", OFF = "IGUI_MBLD_Roof_Err_OFF" }

local function title() return getText("IGUI_MBLD_Roof_Title") end

-- 認得出整套、而且規劃模式有整批加片的入口（PlanMode.addMany）才給。回 能不能用, 還沒載好, 原因：還沒載好＝true 時貼圖
-- 遮罩還沒建好，不是認不出（呼叫的不要記住這次的結果，晚點再問，原因是 nil）；不能用時的原因 OFF＝沒有 addMany、
-- NOFAMILY＝這一組排不成整棟、DISABLED＝要用的圖被沙盒關掉（Roof.shapes 一種都不給）
function RP.available(name)
    local PM = B.PlanMode
    if not (PM and PM.addMany) then return false, false, "OFF" end
    local set, late = Roof.family(name)
    if late then return false, true, nil end
    if not set then return false, false, "NOFAMILY" end
    if #Roof.shapes(set) == 0 then return false, false, "DISABLED" end
    return true, false, nil
end

-- 形狀與方向夾回這一套做得出的；回形狀定義
function RP.fix()
    local st = RP.st
    local list, def = Roof.shapes(st.set), nil
    for _, s in ipairs(list) do
        if s.id == st.shape then def = s end
    end
    def = def or list[1]
    st.shape = def and def.id
    local dirs = def and def.dirs or {}
    local ok = false
    for _, d in ipairs(dirs) do
        if d == st.dir then ok = true end
    end
    if not ok then st.dir = dirs[1] end
    return def
end

-- 選山牆組：認不出或坡度不同（族不同）回 false，選擇退回不放；貼圖還沒載好時留著選擇、記 gableWait、回 true
function RP.pickGable(ts)
    local st = RP.st
    local g, late = nil, false
    if ts ~= "" then g, late = Roof.gableFamily(ts) end
    if g and st.set and g.fam == st.set.fam then
        st.gable, st.gableTs, st.gableWait = g, ts, false
        return true
    end
    if late then
        st.gable, st.gableTs, st.gableWait = nil, ts, true
        return true
    end
    st.gable, st.gableTs, st.gableWait = nil, "", false
    return ts == ""
end

local memo = {}
-- 大範圍排一次要好幾毫秒（64×64 四坡離線量約 9 ms，遊戲裡更慢）：排一次超過 SLOW_MS 的範圍，SLOW_EVERY 內再問回上一份
RP.SLOW_MS = 4
RP.SLOW_EVERY = 5000
-- 山牆還沒認出來（gableWait）先再認一次；還是沒載好就不排（排了會少山牆）：GABLE_WAIT。
-- 形狀、方向先夾回這一套做得出的：建造視窗詳情對別套按形狀也寫 RP.st.shape，組合可能不合法（Roof.layout 會丟錯）
local function layout(x1, y1, x2, y2, z)
    local st = RP.st
    if not RP.fix() then return nil, "DISABLED" end
    if st.gableWait then RP.pickGable(st.gableTs) end
    if st.gableWait then return nil, "GABLE_WAIT" end
    return Roof.layout(st.set, st.shape, st.dir, x1, y1, x2, y2, z, st.gable)
end

-- 示範房（詳情的縮圖）：5×4 的房子，z=0 一圈磚牆（walls_exterior_house_02 的 96 西牆、97 北牆、98 西北角、99 轉角柱；
-- scripts/gen_basement_tiles.py 的註記），屋頂照 Roof.layout 不看世界排在 z=1。天花板片（Roof.FILL）也畫：沒有山牆時從側面
-- 看得到那一層的天花板，不畫會看進牆裡（f1128roof-ch2 實蓋截圖對照）。
-- 山牆照面板現在選的（同一族、雙斜或單斜才放；預設不放，使用者裁定）。回 { w, h, [i] = { tex, x, y, w, h } }（貼圖原尺寸的
-- 像素、已照遠到近排好、左上角 0, 0）或 nil（排不出、貼圖都拿不到）。照 (組, 形狀, 方向, 山牆, 沙盒摘要) 記住：換項目或形狀
-- 才排一次；沙盒改了（天花板、山牆組被關掉或開回來）重排
local DEMO_X, DEMO_Y = 4, 3 -- 房子佔 0..DEMO_X × 0..DEMO_Y
local WALL = "walls_exterior_house_02_"
local demo = {}
function RP.sample(set, shape, dir)
    local g = RP.st.gable
    if not (g and g.fam == set.fam and (shape == "gable" or shape == "shed")) then g = nil end
    local key = set.ts .. "_" .. set.base .. "|" .. tostring(shape) .. "|" .. tostring(dir) .. "|" .. (g and g.ts or "") .. "|"
        .. tostring(B.Entry.digest())
    if demo[key] ~= nil then return demo[key] or nil end
    local out = {}
    -- 畫的順序照引擎：一層一層，同一層先畫全部地板再畫其他，同一類由遠到近（x＋y 小的先），同一格牆先於屋頂片
    local function put(name, x, y, z, floor, wall)
        local tex = getTexture(name)
        if tex then
            out[#out + 1] = { tex = tex, gx = x, gy = y, gz = z,
                k = ((z * 2 + (floor and 0 or 1)) * 100 + x + y) * 2 + (wall and 0 or 1) }
        end
    end
    for x = 0, DEMO_X do
        put(WALL .. (x == 0 and 98 or 97), x, 0, 0, false, true)
        put(WALL .. 97, x, DEMO_Y + 1, 0, false, true)
    end
    for y = 0, DEMO_Y do
        if y > 0 then put(WALL .. 96, 0, y, 0, false, true) end
        put(WALL .. 96, DEMO_X + 1, y, 0, false, true)
    end
    put(WALL .. 99, DEMO_X + 1, DEMO_Y + 1, 0, false, true)
    local groups = Roof.layout(set, shape, dir, 0, 0, DEMO_X, DEMO_Y, 1, g, true)
    for _, grp in ipairs(groups or {}) do
        local kind = grp.id == Roof.FILL and "floor" or nil
        if not kind then
            local spr = B.Entry.sprite(grp.id)
            kind = spr and B.Rules.classify(spr)
        end
        if kind then
            for _, c in ipairs(grp.cells) do put(grp.id, c[1], c[2], c[3], kind == "floor", kind == "wall") end
        end
    end
    if not groups or #out == 0 then
        demo[key] = false
        return nil
    end
    for i = 2, #out do -- 穩定插入排序（家族不用 table.sort；最多幾十片）
        local it, j = out[i], i - 1
        while j >= 1 and out[j].k > it.k do
            out[j + 1] = out[j]
            j = j - 1
        end
        out[j + 1] = it
    end
    -- 等角：格子往東一格右下 (寬/2, 寬/4)、往南一格左下、上一層往上 1.5 個寬（2x 圖 128 寬：64、32、192）；
    -- 貼圖照原版圖塊清單畫法加上裁切位移（SeamEditorUI_TileList.lua:222）
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, it in ipairs(out) do
        local t = it.tex
        local fw = t:getWidthOrig()
        it.x = (it.gx - it.gy) * fw / 2 + t:getOffsetX()
        it.y = (it.gx + it.gy) * fw / 4 - it.gz * fw * 1.5 + t:getOffsetY()
        it.w, it.h = t:getWidth(), t:getHeight()
        x0, y0 = math.min(x0, it.x), math.min(y0, it.y)
        x1, y1 = math.max(x1, it.x + it.w), math.max(y1, it.y + it.h)
    end
    for _, it in ipairs(out) do it.x, it.y = it.x - x0, it.y - y0 end
    out.w, out.h = x1 - x0, y1 - y0
    demo[key] = out
    return out
end

-- 形狀鈕一排（Roof.shapes 給什麼列什麼，不寫死）：面板用。chip 樣式、選著的亮起；一列放不下就換行。
-- 回 { { id, btn }, … }, 總高
function RP.shapeButtons(UI, theme, parent, x, y, w, shapes, sel, onShape)
    local list, cx, cy, rowH = {}, x, y, 0
    for _, d in ipairs(shapes) do
        local id = d.id
        local b = UI.Button.new({ x = 0, y = 0, title = getText("IGUI_MBLD_Roof_Shape_" .. id), style = "chip",
            active = id == sel, theme = theme, onClick = function() onShape(id) end })
        b:fitWidth()
        if b.width > w then b:setWidth(w) end
        if cx > x and cx + b.width > x + w then cx, cy = x, cy + rowH + GAP end
        b:setX(cx)
        b:setY(cy)
        cx, rowH = cx + b.width + GAP, b.height
        parent:addChild(b)
        list[#list + 1] = { id = id, btn = b }
    end
    return list, #list > 0 and (cy + rowH - y) or 0
end

-- 樓層字（規劃那層 z → 「N 樓」／「地下 N 層」，和藍圖、游標同一個寫法）
local floorText = Messages.floor

-- 拖的範圍外緣在 z 那一層有沒有一圈牆（屋頂排在牆的那一層會蓋進牆裡，通常要往上一層）：北、西兩邊看範圍內那排格子的
-- 北、西牆，南、東兩邊看範圍外那排（y2+1、x2+1）的北、西牆（牆只掛在格子的北、西邊；門框、窗框、單獨佔邊的牆型窗也算，Place.wallOn）。
-- 至少一半的邊有牆才算一圈：中庭隔牆、旁邊一面高牆、沒載入的格子都湊不到一半（只提示，不自動改樓層，使用者 11-30 裁定）
function RP.walled(x1, y1, x2, y2, z)
    local cell = getCell()
    if not cell then return false end
    local n, hit = 0, 0
    local function at(x, y, north)
        n = n + 1
        local s = cell:getGridSquare(x, y, z)
        if s and B.Place.wallOn(s, north) then hit = hit + 1 end
    end
    for x = x1, x2 do
        at(x, y1, true)
        at(x, y2 + 1, true)
    end
    for y = y1, y2 do
        at(x1, y, false)
        at(x2 + 1, y, false)
    end
    return hit * 2 >= n
end

-- 長方形游標的預覽（Cursor.startArea 的 cb.preview）：每一片畫那張圖的虛影（天花板片疊在斜片底下看不清，只畫地框；同一格
-- 第二片起不再畫地框）。字：「形狀 尺寸 片數，放在 N 樓」與「放開／右鍵」兩行；所選那層這一圈有牆（RP.walled）、山牆底下
-- 補不了牆時中間多一行警告。天花板那句（HALF）寫在面板說明，不在游標上。游標每秒再問一次：
-- 每次都重排（排法照世界現況：屋頂層已有地板的格子不補天花板、底下有直牆才補山牆下的牆；大範圍見 SLOW_MS），範圍、樓層、
-- 選擇與排出來的每一片的位置、提示都沒變才回同一份（游標拿到同一份就不重畫；位置用雜湊比：兩格地板換位置時片數不變）；
-- 山牆還沒認出來時每次都再認一次，認出來了 key 跟著變
function RP.preview(x1, y1, x2, y2)
    local st, PM = RP.st, B.PlanMode
    local z = PM and PM.level and PM.level()
    if not (st.set and z) then return { cells = {}, lines = {} } end
    if st.gableWait then RP.pickGable(st.gableTs) end
    local base = table.concat({ st.set.ts, tostring(st.set.base), tostring(x1), tostring(y1), tostring(x2), tostring(y2),
        tostring(z), tostring(st.shape), tostring(st.dir), st.gableTs, tostring(st.gableWait) }, ",")
    local t = getTimestampMs()
    if memo.base == base and memo.cost > RP.SLOW_MS and t >= memo.at and t - memo.at < RP.SLOW_EVERY then return memo.res end
    local groups, code = layout(x1, y1, x2, y2, z)
    local warn = groups and code
    local walled = groups ~= nil and RP.walled(x1, y1, x2, y2, z)
    local n, h = 0, 0
    for _, g in ipairs(groups or {}) do
        n = n + #g.cells
        for _, c in ipairs(g.cells) do h = (h * 31 + c[1] * 7919 + c[2] * 104729 + c[3] * 1299709) % 2147483647 end
    end
    local key = table.concat({ base, tostring(n), tostring(h), tostring(not groups and code), tostring(warn and warn.GAP),
        tostring(walled) }, ",")
    memo.base, memo.at, memo.cost = base, t, getTimestampMs() - t
    if memo.key == key then return memo.res end
    local cells, seen = {}, {}
    local text
    if groups then
        for _, g in ipairs(groups) do
            local spr = g.id ~= Roof.FILL and g.id or nil
            for _, c in ipairs(g.cells) do
                local k = c[1] .. "," .. c[2] .. "," .. c[3]
                if spr or not seen[k] then
                    cells[#cells + 1] = { x = c[1], y = c[2], z = c[3], good = true, spr = spr, bare = seen[k] }
                    seen[k] = true
                end
            end
        end
        text = getText("IGUI_MBLD_Roof_Preview", getText("IGUI_MBLD_Sub_slope" .. st.set.fam),
            getText("IGUI_MBLD_Roof_Shape_" .. st.shape), tostring(math.abs(x2 - x1) + 1), tostring(math.abs(y2 - y1) + 1),
            tostring(n), floorText(z))
    else
        text = getText("IGUI_MBLD_Roof_Err_" .. code)
    end
    local lines = { text }
    if walled then lines[#lines + 1] = { getText("IGUI_MBLD_Roof_Walled", floorText(z), floorText(z + 1)), "warning" } end
    if warn and warn.GAP then lines[#lines + 1] = { getText("IGUI_MBLD_Roof_Warn_GAP", tostring(warn.GAP)), "warning" } end
    lines[#lines + 1] = getText("IGUI_MBLD_Area_HintRelease") .. getText("IGUI_MBLD_HintSep") .. getText("IGUI_MBLD_HintCancel")
    local res = { cells = cells, lines = lines }
    memo.key, memo.res = key, res
    return res
end

-- 面板上的結果列（沒開面板時改跳通知，不給按鈕）
local function status(player, text, warn, ...)
    if RP.panel then return RP.panel:setStatus(text, warn, ...) end
    Messages.toast(player, text, title())
end

-- 放開：排出來的片整批加進藍圖（一步）；排不出或加不進去用通知說原因。
-- 寫進藍圖之前：所選那層這一圈有牆（RP.walled）先不寫，面板問「改到上一層」或「照樣放在這層」（RP.resolve；手把也按得到）。
-- 規劃是助手自己開的（st.own：開面板或放開時才開，使用者本來不在規劃裡）：加進去就結束規劃（存檔），藍圖原本是空的給
-- 「照圖蓋」一鍵；原本就有別的片只寫整張共幾片、打開藍圖總覽（不一鍵蓋到舊的）。使用者本來就在規劃中：留在規劃、跳通知（照舊）。
-- 第 5 個參數 keep（選用，用 ... 收）＝真時不問牆、照所選那層放
function RP.release(x1, y1, x2, y2, ...)
    local keep = ...
    local st, PM = RP.st, B.PlanMode
    local player = getSpecificPlayer(st.pn or 0)
    if not (st.set and PM and PM.addMany) then return false end
    if not PM.planning() then
        if not PM.toggle(st.pn) then
            Messages.toast(player, getText(ADD_WHY.OFF), title())
            return false
        end
        st.own = true
        if player then PM.setLevel(math.floor(player:getZ()) + 1) end
    end
    local z = PM.level()
    local groups, code = layout(x1, y1, x2, y2, z)
    if not groups then
        Messages.toast(player, getText("IGUI_MBLD_Roof_Err_" .. code), title())
        return false
    end
    if not keep and RP.panel and RP.walled(x1, y1, x2, y2, z) then
        st.pend = { x1, y1, x2, y2, z = z }
        RP.panel:setStatus(getText("IGUI_MBLD_Roof_Walled", floorText(z), floorText(z + 1)), true,
            { getText("IGUI_MBLD_Roof_ToLevel", floorText(z + 1)), function() RP.resolve(z + 1) end },
            { getText("IGUI_MBLD_Roof_KeepLevel", floorText(z)), function() RP.resolve(z) end })
        return false
    end
    local plan = PM.plan()
    local before = plan and plan.n or 0
    local n, why = PM.addMany(st.pn, groups)
    if not n then
        Messages.toast(player, getText(ADD_WHY[why] or ADD_WHY.OFF), title())
        return false
    end
    -- 整批都已在藍圖（addMany 回 0，沒記復原步驟）：只說已在藍圖，不給復原指示
    if n == 0 then
        Messages.toast(player, getText("IGUI_MBLD_Roof_InPlan"), title())
        return true
    end
    if st.own and before == 0 and PM.stopEdit() then
        st.own = nil
        -- 這一鍵只蓋這次排的這張、在這個位置：記下藍圖、版本與原點，按下時換了、改過、搬走就不蓋（RP.go）
        local plan = PM.plan()
        local want = plan and { plan, plan.rev, plan.ox, plan.oy, plan.oz } or {}
        status(player, getText("IGUI_MBLD_Roof_Queued", tostring(n)), false,
            { getText("IGUI_MBLD_Plan_Go"), function() RP.go(want) end })
    elseif st.own and before > 0 and PM.askFinish() then
        -- 藍圖原本就有別的片：不給一鍵（會連舊的一起蓋），結束規劃、打開藍圖總覽（存過的檔先問覆寫或另存）
        st.own = nil
        local plan2 = PM.plan()
        status(player, getText("IGUI_MBLD_Roof_Total", tostring(n), tostring(plan2 and plan2.n or before + n)), false)
    else
        -- 使用者本來就在規劃中（或存檔失敗、留在規劃裡）：說片數與下一步（材料箱、照圖蓋、復原整個收回）
        Messages.toast(player, getText("IGUI_MBLD_Roof_Added", tostring(n)), title())
    end
    if code and code.GAP then Messages.toast(player, getText("IGUI_MBLD_Roof_Warn_GAP", tostring(code.GAP)), title()) end
    return true
end

-- 有牆的那一問：放在 z 那層（改到上一層：那層再有一圈牆就再問；照樣放：不再問）。樓層被藍圖的上下限夾住、改不到時說原因、不放
function RP.resolve(z)
    local st, PM = RP.st, B.PlanMode
    local p = st.pend
    st.pend = nil
    if RP.panel then RP.panel:setStatus(nil) end
    if not (p and PM) then return false end
    if not PM.planning() then -- 問著的時候使用者自己結束了規劃：重開（同放開時）
        if not PM.toggle(st.pn) then return false end
        st.own = true
    end
    PM.setLevel(z)
    if PM.level() ~= z then
        status(getSpecificPlayer(st.pn or 0), getText("IGUI_MBLD_Roof_Err_TOO_HIGH"), true)
        return false
    end
    return RP.release(p[1], p[2], p[3], p[4], z == p.z)
end

-- 「照圖蓋」一鍵（藍圖原本是空的、助手自己開的規劃已結束）：開始了就收起面板，開始不了把原因寫在面板上。
-- want＝放開時記下的 { 藍圖, 版本, 原點 x, y, z }（用 ... 收）：按下時地上換了別張、改過或搬到別處，或照圖蓋已在跑
-- （P.onGo 會變成暫停），不叫 P.onGo、收掉這一鍵、說原因
function RP.go(...)
    local want = ...
    local st, P, PM = RP.st, B.PlanPanel, B.PlanMode
    local player = getSpecificPlayer(st.pn or 0)
    local plan = PM and PM.plan and PM.plan()
    if want and (not plan or plan ~= want[1] or plan.rev ~= want[2] or plan.ox ~= want[3] or plan.oy ~= want[4]
        or plan.oz ~= want[5]) then
        return status(player, getText("IGUI_MBLD_Run_PLAN_GONE"), true)
    end
    if P and P.running and P.running() then return status(player, getText("IGUI_MBLD_Plan_Start_BUSY"), true) end
    local why = getText("IGUI_MBLD_Lib_NoPlanMode")
    if P and P.onGo then why = P.onGo(st.pn or 0) end
    if why then
        return status(player, why, true, { getText("IGUI_MBLD_Plan_Go"), function() RP.go(want) end })
    end
    if RP.panel then RP.panel.win:close() end
end

-- 拖出範圍：長方形游標每邊最多藍圖的上限；手把回 nil。上一次的結果列、沒答的那一問收掉
function RP.drag(pn)
    local Cursor, Plan = B.Cursor, B.Plan
    memo.base = nil -- 新的一次拖曳從頭排，不沿用上一次拖曳的節流
    RP.st.pend = nil
    if RP.panel then RP.panel:setStatus(nil) end
    local o = Cursor and Cursor.startArea and Cursor.startArea(pn, {
        side = Plan and Plan.MAX_SIDE or 64,
        preview = function(x1, y1, x2, y2) return RP.preview(x1, y1, x2, y2) end,
        release = function(x1, y1, x2, y2) RP.release(x1, y1, x2, y2) end,
        cancel = function() end,
    })
    if not o then Messages.toast(getSpecificPlayer(pn), getText("IGUI_MBLD_Roof_Drag_Pad"), title()) end
    return o
end

-- ---------------------------------------------------------------- 面板

local Panel = {}
Panel.__index = Panel

local function dirLabel(shape, d)
    return getText(shape == "gable" and "IGUI_MBLD_Roof_Axis_" .. d or "IGUI_MBLD_Roof_Dir_" .. d)
end

-- 山牆下拉：「不放」＋目錄裡子種類「山牆與斜牆」的牆圖塊組（Window.subOf 照組名分）；選了才辨識那一組
local function gableOptions()
    local opts = { { id = "", label = getText("IGUI_MBLD_Roof_Gable_None") } }
    local Index, W, Names = B.Index, B.Window, B.Names
    local order = Index and Index.kindSets and Index.kindSets.wall
    for i = 1, order and order.n or 0 do
        local ts = order[i]
        if W and W.subOf and W.subOf("wall", nil, ts .. "_0") == "gable" then
            opts[#opts + 1] = { id = ts, label = Names and Names.tileset(ts) or ts }
        end
    end
    return opts
end

local function wrap(UI, text, w, font)
    return UI.Text and UI.Text.wrap and UI.Text.wrap(text, w, font) or { text }
end

function Panel.new(UI, pn)
    local st = RP.st
    local theme = UI.Theme.create({ variant = "dark" })
    local font = UIFont.Small
    local tm = getTextManager()
    local fh = tm:getFontHeight(font)
    local s = fh / 16
    local self = setmetatable({ UI = UI, pn = pn, theme = theme, font = font, fh = fh, rows = {} }, Panel)
    local sx, sy = getPlayerScreenLeft(pn), getPlayerScreenTop(pn)
    local sw, sh = getPlayerScreenWidth(pn), getPlayerScreenHeight(pn)
    local w = math.min(sw - 20, math.floor(360 * s))
    local win = UI.Window.new({ x = 0, y = 0, width = w, height = 100, title = title(), theme = theme, opaque = true,
        onClose = function(wnd)
            UI.Dropdown.close(wnd)
            if RP.panel == self then RP.panel = nil end
            -- 框架的 close 只隱藏，下次開又建新的：從 UIManager 拿掉（引擎排到這一幀處理完才移除，UIManager.RemoveElement）
            wnd:removeFromUIManager()
        end })
    win.onEscape = function()
        win:close()
        return true
    end
    self.win = win
    -- 整窗一張底層面板畫樓層字與底部決定區的字，先加：畫在控制項底下。長到整窗高、蓋住標題列，不收滑鼠：
    -- 收了會吃掉關閉鈕與拖標題列（issue #15；子元件吃掉後視窗只收 onMouseDownOutside，UIElement.java:1069-1132）
    local body = ISPanel:new(0, 0, w, 100)
    body.wantMouseEvents = false
    body:initialise()
    body.background = false
    body.render = function() self:draw() end
    win:addChild(body)
    self.body = body

    -- 頂列（固定）：「屋頂放在 N 樓」、-、+（直接改規劃的樓層），靠右「屋頂顯示」；一列放不下時「屋頂顯示」自己在上面一列
    local function step(n)
        local PM = B.PlanMode
        if PM and PM.level and PM.level() then PM.setLevel(PM.level() + n) end
    end
    local y = win:contentTop() + GAP
    local down = UI.Button.new({ x = 0, y = y, title = "-", theme = theme, font = font, onClick = function() step(-1) end })
    local up = UI.Button.new({ x = 0, y = y, title = "+", theme = theme, font = font, onClick = function() step(1) end })
    -- 樓層字寬照最寬的樓層量（地下最深、最高層）：-、+ 不隨樓層左右跳
    local lvW = 0
    for _, z in ipairs({ -32, 31 }) do
        lvW = math.max(lvW, tm:MeasureStringX(font, getText("IGUI_MBLD_Roof_Level", floorText(z))))
    end
    local RV = B.RoofView
    if RV and RV.button then
        local rv = RV.button(UI, theme, pn, { x = PAD, y = y, font = font })
        rv:fitWidth()
        if rv.width > w - 2 * PAD then rv:setWidth(w - 2 * PAD) end
        rv:setX(w - PAD - rv.width)
        win:addChild(rv)
        self.roofViewBtn = rv
        if PAD + lvW + GAP + down.width + GAP + up.width + GAP + rv.width > w - PAD then y = y + rv.height + GAP end
    end
    down:setX(math.min(PAD + lvW + GAP, w - PAD - up.width - GAP - down.width))
    up:setX(down:getX() + down.width + GAP)
    down:setY(y)
    up:setY(y)
    win:addChild(down)
    win:addChild(up)
    self.levelY = y + math.floor((up.height - fh) / 2)
    y = y + up.height + GAP

    -- 中段（捲動區）：形狀、方向、山牆與說明。底層面板畫標籤與說明（不收滑鼠：滾輪交給捲動區）；座標都是捲動區的內容座標，
    -- 右邊留捲軸槽。下拉的清單是頂層 popup（Dropdown.lua:431-452），不會被捲動區裁掉；焦點進來時捲動區自己捲到看得見
    local box = UI.ScrollPanel.new({ x = 0, y = y, width = w, height = fh, theme = theme })
    win:addChild(box)
    self.box, self.boxTop = box, y
    local bw = box:contentWidth()
    local inner = ISPanel:new(0, 0, bw, 100)
    inner.wantMouseEvents = false
    inner:initialise()
    inner.background = false
    inner.render = function() self:drawInner() end
    box:addChild(inner)
    self.inner = inner

    local labW = 0
    for _, k in ipairs({ "IGUI_MBLD_Roof_Shape", "IGUI_MBLD_Roof_Dir", "IGUI_MBLD_Roof_Gable" }) do
        labW = math.max(labW, tm:MeasureStringX(font, getText(k)))
    end
    local cx, cw = PAD + labW + GAP, bw - PAD - labW - GAP
    y = 0
    local function row(key, ctl)
        self.rows[#self.rows + 1] = { s = getText(key), y = y + math.floor((ctl.height - fh) / 2) }
        box:addChild(ctl)
        y = y + ctl.height + GAP
    end
    -- 形狀：一排鈕（RP.shapeButtons）。形狀、方向只有 RP.st 一份，改了叫建造視窗詳情重組（示範房跟著換）
    local function touch()
        local W = B.Window
        if W and W.v then W.v.detailDirty = true end
    end
    self.shapeBtns, self.shapeH = RP.shapeButtons(UI, theme, box, cx, y, cw, Roof.shapes(st.set), st.shape, function(id)
        RP.st.shape = id
        self:syncDirs()
        touch()
    end)
    local bh = self.shapeBtns[1] and self.shapeBtns[1].btn.height or fh
    self.rows[#self.rows + 1] = { s = getText("IGUI_MBLD_Roof_Shape"), y = y + math.floor((bh - fh) / 2) }
    y = y + math.max(self.shapeH, fh) + GAP
    self.dirDD = UI.Dropdown.new({ x = cx, y = y, width = cw, options = {}, placeholder = "-", theme = theme, target = self,
        onChange = function(_, id) RP.st.dir = id; touch() end })
    row("IGUI_MBLD_Roof_Dir", self.dirDD)
    self.gableDD = UI.Dropdown.new({ x = cx, y = y, width = cw, options = gableOptions(), selected = st.gableTs,
        tooltip = getText("IGUI_MBLD_Roof_Gable_Tip"), theme = theme, target = self, onChange = function(t, id)
            t.gableBad = not RP.pickGable(id)
            t.gableTs = RP.st.gableTs
            if t.gableBad then t.gableDD:setSelected("", true) end
        end })
    self.gableTs = st.gableTs -- 下拉現在顯示的；和 RP.st.gableTs 不同＝被再認改掉了（Panel:draw）
    self.catState = B.Catalog and B.Catalog.state -- 目錄還在整理時開的：清單不全，整理狀態變了重填（Panel:draw）
    row("IGUI_MBLD_Roof_Gable", self.gableDD)
    -- 山牆是什麼：下拉下面一句白話，哪些形狀補哪幾面寫在提示（使用者 2026-12-03 計畫頁第 6 點）
    self.gableHelp, self.gableHelpX, self.gableHelpY = wrap(UI, getText("IGUI_MBLD_Roof_GableHelp"), cw, font), cx, y - GAP
    y = y - GAP + #self.gableHelp * fh + GAP

    -- 說明：三個步驟（拖範圍、放開加進藍圖、照圖蓋），之後只排適用的（Panel:paras）：天花板那句（游標上不寫，只在這裡講一次；
    -- 平頂不補天花板）、山牆認不出的那句、45 度沒配山牆
    local pw = bw - PAD
    self.hint = {}
    for i = 1, 3 do
        for _, line in ipairs(wrap(UI, getText("IGUI_MBLD_Roof_Step" .. i), pw, font)) do self.hint[#self.hint + 1] = line end
    end
    self.hintY = y
    self.half = wrap(UI, getText("IGUI_MBLD_Roof_Warn_HALF"), pw, font)
    self.bad = wrap(UI, getText("IGUI_MBLD_Roof_Gable_Bad"), pw, font)
    -- 45 度雙斜、單斜沒放山牆：側面看得到空心（建築編輯器的 45 度房子都配山牆）
    self.h45 = wrap(UI, getText("IGUI_MBLD_Roof_Hint45"), pw, font)

    -- 底部決定區（固定，由上而下）：結果字、結果鈕（Panel:setStatus）、手把時一行說明、「拖出範圍」（一直在最底；Panel:fit）
    local innerW = w - 2 * PAD
    self.innerW = innerW
    local drag = UI.Button.new({ x = PAD, y = 0, width = innerW, title = getText("IGUI_MBLD_Roof_Drag"), style = "primary",
        theme = theme, font = font, onClick = function() RP.drag(pn) end })
    if JoypadState.players[pn + 1] then
        drag:setEnabled(false)
        drag:setTooltip(getText("IGUI_MBLD_Roof_Drag_Pad"))
        self.padLines = wrap(UI, getText("IGUI_MBLD_Roof_Drag_Pad"), innerW, font)
    end
    win:addChild(drag)
    self.drag = drag
    self.statusBtns = {}
    self.sy, self.sh = sy, sh
    self.contentH = self:paras()
    inner:setHeight(self.contentH)
    self:fit()
    local h = win.height
    win:setX(sx + math.floor((sw - w) / 2))
    -- 規劃工具列（PlanMode 的 Bar：畫面上方 y=8、標題加兩排按鈕，約 3 行高）每次重建都排到最上層。置中會碰到它時
    -- 放得下就排在它下面；放不下（960x540、字級 5）就讓本面板一直在最上層，免得形狀、方向下拉被蓋住
    local top, barB = sy + math.floor((sh - h) / 2), sy + 8 + 3 * (fh + 10) + 30
    if top < barB and barB + h <= sy + sh then top = barB end
    win:setY(top)
    self:syncDirs()
    win:addToUIManager()
    if top < barB then
        win.alwaysOnTop = true
        win:setAlwaysOnTop(true) -- 要在 addToUIManager 之後才生效（ISUIElement）
    end
    return self
end

-- 說明段落只排適用的，從三步驟往下累加（不為看不到的段落留位置）：天花板那句不是平頂才有、山牆認不出（gableBad）、
-- 45 度雙斜或單斜沒配山牆。記下各段的 y（nil＝不畫），回捲動區的內容總高
function Panel:paras()
    local st, fh = RP.st, self.fh
    local y = self.hintY + #self.hint * fh + GAP
    self.halfY, self.badY, self.h45Y = nil, nil, nil
    if st.shape ~= "flat" then self.halfY, y = y, y + #self.half * fh + GAP end
    if self.gableBad then self.badY, y = y, y + #self.bad * fh + GAP end
    if st.set and st.set.fam == "45" and st.gableTs == "" and (st.shape == "gable" or st.shape == "shed") then
        self.h45Y, y = y, y + #self.h45 * fh + GAP
    end
    return y - GAP
end

-- 排底部決定區、定視窗高：視窗照內容長高到畫面高減 40，再高就不長、改縮中段（中段可捲，決定區一直在視窗裡）。
-- 超出畫面底就往上移
function Panel:fit()
    local win, fh, btns = self.win, self.fh, self.statusBtns
    local d = self.drag.height
    if self.status then d = d + #self.status * fh + GAP end
    for i = 1, #btns do d = d + btns[i].height + GAP end
    if self.padLines then d = d + #self.padLines * fh + GAP end
    local view = self.contentH
    local h = self.boxTop + view + GAP + d + PAD
    local maxH = self.sh - 40
    if h > maxH then
        view = math.max(fh, view - (h - maxH))
        h = self.boxTop + view + GAP + d + PAD
    end
    self.box:setHeight(view)
    local y = self.boxTop + view + GAP
    self.statusY = y
    if self.status then y = y + #self.status * fh + GAP end
    for i = 1, #btns do
        btns[i]:setY(y)
        y = y + btns[i].height + GAP
    end
    self.padY = y
    if self.padLines then y = y + #self.padLines * fh + GAP end
    self.drag:setY(y)
    win:setHeight(h)
    self.body:setHeight(h)
    if win:getY() + h > self.sy + self.sh then win:setY(math.max(self.sy, self.sy + self.sh - h)) end
    local F = self.UI.Focus
    if F and F.invalidate then F.invalidate(win) end
end

-- 結果列：一段字（warn＝警告色）加最多兩顆整排寬的鈕（{ 標題, onClick }，第一顆是主鈕；有主鈕時「拖出範圍」退成一般鈕）。
-- text＝nil 收掉。排在底部決定區（Panel:fit）；按鈕是一般框架鈕，手把照焦點走得到
function Panel:setStatus(text, warn, ...)
    local a, b = ...
    local win, UI = self.win, self.UI
    for _, btn in ipairs(self.statusBtns) do win:removeChild(btn) end
    self.statusBtns, self.status, self.statusWarn = {}, nil, warn == true
    if text then
        self.status = wrap(UI, text, self.innerW, self.font)
        for i, spec in ipairs({ a or false, b or false }) do
            if spec then
                local btn = UI.Button.new({ x = PAD, y = 0, width = self.innerW, title = spec[1], style = i == 1 and "primary" or nil,
                    theme = self.theme, font = self.font, onClick = spec[2] })
                win:addChild(btn)
                self.statusBtns[#self.statusBtns + 1] = btn
            end
        end
    end
    self.drag:setStyle(a and "normal" or "primary")
    self:fit()
end

-- 形狀鈕亮起選著的那顆；方向下拉照目前的形狀換選項，沒有方向的（四坡、平頂）停用。山牆下拉只在雙斜、單斜可選（另兩種不放山牆，
-- 選擇留著）
function Panel:syncDirs()
    local def = RP.fix()
    for _, s in ipairs(self.shapeBtns) do s.btn:setActive(s.id == RP.st.shape) end
    local st, opts = RP.st, {}
    for _, d in ipairs(def and def.dirs or {}) do opts[#opts + 1] = { id = d, label = dirLabel(st.shape, d) } end
    self.dirDD:setOptions(opts)
    self.dirDD:setSelected(st.dir, true)
    self.dirDD:setEnabled(#opts > 0)
    self.gableDD:setEnabled(st.shape == "gable" or st.shape == "shed")
end

local function lines(el, t, x, y, c, fh, font)
    for i = 1, #t do el:drawText(t[i], x, y + (i - 1) * fh, c.r, c.g, c.b, 1, font) end
end

-- 每幀（整窗底層）：目錄整理狀態變了（開面板時還在整理、沙盒改了重整）重填山牆下拉；山牆再認；說明段落的總高變了才重設
-- 捲動區內容高、重排視窗；畫樓層字（樓層變了才重組）、結果字、手把說明
function Panel:draw()
    local cs = B.Catalog and B.Catalog.state
    if cs ~= self.catState then
        self.catState = cs
        self.gableDD:setOptions(gableOptions())
        self.gableDD:setSelected(RP.st.gableTs, true)
    end
    -- 山牆的貼圖還沒載好（gableWait）：每 0.5 秒再認一次。選擇被再認改掉（認不出、坡度不同，退回不放；這裡或排之前的再認）
    -- 時下拉跟著換、顯示那句
    local st = RP.st
    if st.gableWait and getTimestampMs() >= (self.gableAt or 0) then
        self.gableAt = getTimestampMs() + 500
        RP.pickGable(st.gableTs)
    end
    if self.gableTs ~= st.gableTs then
        self.gableBad = st.gableTs == "" and self.gableTs ~= ""
        self.gableTs = st.gableTs
        self.gableDD:setSelected(st.gableTs, true)
    end
    local ch = self:paras()
    if ch ~= self.contentH then
        self.contentH = ch
        self.inner:setHeight(ch)
        self:fit()
    end
    local c, font, b, fh = self.theme.colors, self.font, self.body, self.fh
    local PM = B.PlanMode
    local z = PM and PM.level and PM.level()
    if z ~= self.z then
        self.z = z
        self.levelText = z and getText("IGUI_MBLD_Roof_Level", floorText(z)) or ""
    end
    b:drawText(self.levelText, PAD, self.levelY, c.text.r, c.text.g, c.text.b, 1, font)
    if self.status then lines(b, self.status, PAD, self.statusY, self.statusWarn and c.warning or c.text, fh, font) end
    if self.padLines then lines(b, self.padLines, PAD, self.padY, c.textMuted, fh, font) end
end

-- 每幀（捲動區底層）：標籤、山牆白話、說明段落（Panel:paras 排好的）
function Panel:drawInner()
    local c, font, b, fh = self.theme.colors, self.font, self.inner, self.fh
    for i = 1, #self.rows do
        local r = self.rows[i]
        b:drawText(r.s, PAD, r.y, c.text.r, c.text.g, c.text.b, 1, font)
    end
    local mc, wc = c.textMuted, c.warning
    lines(b, self.gableHelp, self.gableHelpX, self.gableHelpY, mc, fh, font)
    lines(b, self.hint, PAD, self.hintY, mc, fh, font)
    if self.halfY then lines(b, self.half, PAD, self.halfY, mc, fh, font) end
    if self.badY then lines(b, self.bad, PAD, self.badY, wc, fh, font) end
    if self.h45Y then lines(b, self.h45, PAD, self.h45Y, wc, fh, font) end
end

-- 開面板（同時只開一個，新的取代舊的）：認不出整套、沒有 addMany、沒有框架、建不起來、規劃開不了回 false（後三種跳通知）。
-- 面板建好才開規劃、把規劃樓層設成玩家那層加 1（屋頂預設蓋在上一層，同建造游標的 LAYERED）：失敗時規劃、樓層、選擇都不動。
-- Panel.new 最後一步才 addToUIManager，建到一半出錯不會留下視窗。形狀、方向照 RP.st（建造視窗詳情按形狀也是寫它）
local KEEP = { "pn", "set", "shape", "dir", "gable", "gableTs", "gableWait" }
function RP.open(playerNum, name)
    local PM, W = B.PlanMode, B.Window
    local player = getSpecificPlayer(playerNum)
    if not (player and PM and PM.addMany) then return false end
    local set = Roof.family(name)
    if not (set and #Roof.shapes(set) > 0) then return false end
    local UI = W and W.ui and W.ui(RP.CAPS)
    if UI == nil then
        Messages.toast(player, getText("IGUI_MBLD_NeedFramework"), getText("IGUI_MBLD_Title"))
        return false
    end
    -- 選項「用到時才整理」：山牆下拉要目錄，還沒開始就現在開始（整理完 Panel:draw 重填）
    if B.Catalog then B.Catalog.need() end
    local st, was = RP.st, {}
    for _, k in ipairs(KEEP) do was[k] = st[k] end
    local function undo(text)
        for _, k in ipairs(KEEP) do st[k] = was[k] end
        Messages.toast(player, getText(text), title())
        return false
    end
    st.pn, st.set = playerNum, set
    if st.gable and st.gable.fam ~= set.fam then st.gable, st.gableTs = nil, "" end
    RP.fix()
    if RP.panel then RP.panel.win:close() end
    local ok, p = pcall(Panel.new, UI, playerNum)
    if not ok then
        print(LOG .. "roof panel build failed: " .. tostring(p))
        return undo("IGUI_MBLD_Roof_BuildFailed")
    end
    local own = not PM.planning() -- 規劃是助手開的：放開加進藍圖後自己結束（RP.release）
    if own and not PM.toggle(playerNum) then
        p.win:close()
        return undo(ADD_WHY.OFF)
    end
    st.own, st.pend = own or nil, nil
    PM.setLevel(math.floor(player:getZ()) + 1)
    RP.panel = p
    p.win:setVisible(true)
    p.win:bringToTop()
    return true
end

return RP
