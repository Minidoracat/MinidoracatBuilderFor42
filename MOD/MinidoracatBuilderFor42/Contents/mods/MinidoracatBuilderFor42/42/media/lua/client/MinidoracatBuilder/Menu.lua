-- 右鍵的項目都收在父項目「自由建造」（IGUI_MBLD_Title，Menu.root）底下，子項不帶字尾。
-- 「拆除」（設計稿「拆」）：本 MOD 蓋的、本工具能拆的東西（Dismantle.kindOf）寫名稱列出，停上去亮出要拆的
-- 每一片；滑鼠指著的那片屋頂排第一（Menu.roofAt）。選了送一件的拆除清單（Client.dismantleMany），伺服器收下才走過去、排動作。這裡的判斷只給選單看：不能拆的照樣
-- 列出、變灰並寫原因（超過 Check.inReach 的變灰，例：差兩層；其他距離不查，選了會先走過去；建造作弊不走）；能不能拆、退什麼料由伺服器重查（Server.dismantle）。本 MOD 蓋的、
-- 不歸本工具拆的（能搬、原版拆解、只能砸、窗簾）也列，變灰並寫該用原版哪個動作。
-- 「拆除一區...」（Area.start，只用滑鼠）與「換成...」（Window.openReplace）。
-- 「挑圖塊」（使用者 2026-10-31 定案）：點到的格子上每一張圖，選了就打開建造視窗、用完整圖塊名搜尋，
-- 選到那一項；不能蓋的照樣列出、變紅並寫原因（Entry.why）。建造視窗的吸管（Window.startPick → Menu.pickAt）用同一份清單。
-- 建造配方的圖（玩家看得到那個配方時）選到那個配方項目（使用者 2026-11-09 設計稿）。
require "MinidoracatBuilder/Dismantle"
require "MinidoracatBuilder/Names"
require "MinidoracatBuilder/Messages"
require "MinidoracatBuilder/Client"
require "MinidoracatBuilder/Area"
require "MinidoracatBuilder/RepairMenu"
require "MinidoracatBuilder/Recipes"
require "MinidoracatBuilder/Indoor"
require "MinidoracatBuilder/UpperRoofs"

local Dismantle, Names = MinidoracatBuilder.Dismantle, MinidoracatBuilder.Names
local Messages, Client = MinidoracatBuilder.Messages, MinidoracatBuilder.Client
local Entry, Area, Recipes = MinidoracatBuilder.Entry, MinidoracatBuilder.Area, MinidoracatBuilder.Recipes
local Menu = MinidoracatBuilder.Menu or {}
MinidoracatBuilder.Menu = Menu

-- 點到的格子上、以及正上方那格的屋頂與封頂（在上一層的從底下點不到：從屋裡點地板就拆得到頭上那片），本 MOD 蓋的東西，
-- 含點到的格子上本 MOD 掛的地面覆蓋與牆上疊圖（Dismantle.overlays）。同一件（多格、樓梯三片）只列一次（Area.scan）。
-- 回 targets, others：targets＝本工具拆的 { obj 或 overlay, kind, plan, name＝sprite 名稱, route = "builder" }；
-- others＝不歸本工具拆的（點到的格子上，route＝pickup／scrap／none／sheet，見 Area.route）
function Menu.targets(worldobjects)
    local found, seen, done = {}, {}, {}
    for _, w in ipairs(worldobjects) do
        local sq = w:getSquare()
        if sq and not done[sq] then
            done[sq] = true
            Area.scan(sq, seen, found, false)
            Area.scan(getCell():getGridSquare(sq:getX(), sq:getY(), sq:getZ() + 1), seen, found, true)
        end
    end
    local out, others = {}, {}
    for _, t in ipairs(found) do
        if t.route == "builder" then out[#out + 1] = t else others[#others + 1] = t end
    end
    return out, others
end

-- t（Area.scan 的一項）拆的是不是有 o 這一片
local function holds(t, o)
    for _, r in ipairs(t.plan and t.plan.remove or {}) do
        if r == o then return true end
    end
    return false
end

-- 滑鼠那一點畫的是哪片屋頂（issue #45）：回本工具拆得掉的那一項（同 Menu.targets），不是屋頂、看不到、不歸本工具拆時回 nil。
-- 右鍵點到的格子是引擎挑的，樓上收起來的、畫成虛影的屋頂它挑不到，落在後面的牆或樓下的地板上，選單就列不出玩家指的那片。
-- 這裡照圖找：從最前面（樓層高、x + y 大）往後看每一層在滑鼠下的格子，圖伸得到那一點的只有 x 差與 y 差相差 1 以內的
-- （圖寬正好一格的菱形，同 FBORenderObjectPicker 的候選格）。虛影疊在整個畫面上面，比引擎照畫的前面；引擎照畫的前面有東西
-- 擋著就不算。同一格裡牆在斜屋頂後面，屋頂優先；平屋頂是地板，上面的東西會擋住它
local BESIDE = { { 1, 0 }, { 0, 1 }, { 0, 0 } }
function Menu.roofAt(pn)
    local seen, ghosts = MinidoracatBuilder.UpperRoofs.seer(pn)
    local mx, my, zoom, ts, cell = getMouseX(), getMouseY(), getCore():getZoom(pn), Core.getTileScale(), getCell()
    -- 算式同 Wiring.atMouse。虛影畫在固定的位置，不看物件自己的偏移；64×128 的舊尺寸圖引擎放大兩倍畫（IsoSprite.java:520-527、1491-1493）
    local function clicked(o, x, y, z, ghost)
        local ox, oy = 32 * ts, 96 * ts
        if not ghost then ox, oy = o:getOffsetX(), o:getOffsetY() + o:getRenderYOffset() * ts end
        local lx = (mx - isoToScreenX(pn, x, y, z)) * zoom + ox
        local ly = (my - isoToScreenY(pn, x, y, z)) * zoom + oy
        if lx < 0 or lx >= 64 * ts or ly < 0 or ly >= 128 * ts then return false end
        local tex = o:getSprite():getTextureForCurrentFrame(IsoDirections.N)
        local k = tex and tex:getWidthOrig() == 64 and tex:getHeightOrig() == 128 and 2 or 1
        return o:isMaskClicked(math.floor(lx / k), math.floor(ly / k))
    end
    local hit, ghost, done
    local function look(x, y, z)
        local sq = cell:getGridSquare(x, y, z)
        local objs, shut, flat = sq and sq:getObjects(), false, nil
        for n = objs and objs:size() - 1 or -1, 0, -1 do
            local o = objs:get(n)
            local v, roof = seen(o, sq, x, y, z)
            if v and (v == 2 or not done) and clicked(o, x, y, z, v == 2) then
                if v == 2 then
                    hit, ghost = o, true
                    return
                elseif roof and o:isFloor() then
                    flat = o
                elseif roof then
                    hit, done = o, true
                else
                    shut = true
                end
            end
        end
        if flat and not (done or shut) then hit, done = flat, true end
        done = done or shut
    end
    for z = 31, math.min(math.floor(getSpecificPlayer(pn):getZ()), 0), -1 do -- 31＝最高一層（IsoCell.maxHeight - 1）
        if ghost or done and not ghosts then break end
        local x, y = math.floor(screenToIsoX(pn, mx, my, z)), math.floor(screenToIsoY(pn, mx, my, z))
        for k = 4, -1, -1 do
            for _, d in ipairs(BESIDE) do
                if not ghost and (ghosts or not done) then look(x + k + d[1], y + k + d[2], z) end
            end
        end
    end
    if not hit then return nil end
    local found = {}
    Area.scan(hit:getSquare(), {}, found, false)
    for _, t in ipairs(found) do
        if t.route == "builder" and holds(t, hit) then return t end
    end
    return nil
end

-- 選單開著時那件可能已被別人拆掉（Area.item 回 nil）：什麼都不送
function Menu.onPick(player, t)
    local it = Area.item(t)
    if it then Client.dismantleMany(player, { it }) end
end

-- 停上去亮出那件的每一片、離開熄（原版 ISDisassembleMenu.createMenu 的 onHighlight 寫法；ISContextMenu.lua:236-240 呼叫）。
-- 掛上去的圖沒有自己的物件，亮它掛著的那一件（地板或牆）
local function onHighlight(_, menu, on, list, color)
    for _, o in ipairs(list) do
        if on then
            o:setHighlightColor(menu.player, color)
            o:setOutlineHighlightCol(menu.player, color)
        end
        o:setHighlighted(menu.player, on, false)
        o:setOutlineHighlight(menu.player, on)
    end
end

local function highlight(opt, t, color)
    local list = t.overlay and { t.overlay.host } or (t.plan and t.plan.remove) or { t.obj }
    opt.onHighlightParams = { list, color }
    opt.onHighlight = onHighlight
end

local function tip(opt, text)
    local t = ISWorldObjectContextMenu.addToolTip()
    t.description = text
    opt.toolTip = t
end

-- 這個玩家正在拆、還沒輪到的件數（Client.pendingUnbuild.left；輪完清成 nil）：新的拆除會取消它們（每人一個請求），
-- 選項先說
local function unbuildLeft(player)
    local b = Client.pendingUnbuild
    if not (b and b.player == player) then return 0 end
    return b.left or 0
end

-- cancels＝接在說明後面的「會取消正在拆的 N 件」（沒有時是空字串）。不能選的列標籤後面加狀態字（IGUI_MBLD_Menu_No*）：
-- 原版只把它畫成紅字（ISContextMenu.lua:441-443），對比低又只靠顏色；E2E 照「以那句開頭」比對，不受影響
local function addOne(context, label, player, t, cancels)
    local code, extra = Dismantle.check(player, t.kind, t.plan, true)
    -- 差兩層以上：伺服器收請求時就拒（Server.dismantleIntent 同一份 Check.inReach），走過去、拿了工具也沒用，先說這個
    local sq = t.overlay and t.overlay.sq or t.obj:getSquare()
    if sq and not MinidoracatBuilder.Check.inReach(player, sq:getX(), sq:getY(), sq:getZ()) then code, extra = "TOO_FAR", nil end
    local opt = context:addOption(code and getText("IGUI_MBLD_Menu_NoDismantle", label) or label, player, Menu.onPick, t)
    highlight(opt, t, getCore():getBadHighlitedColor())
    if code then
        opt.notAvailable = true
        tip(opt, Messages.unbuildRefusal(code, extra))
    else
        tip(opt, getText("IGUI_MBLD_Unbuild_RefundTip") .. cancels)
    end
    return opt
end

-- 本 MOD 蓋的、不歸本工具拆的：變灰，說明寫該用原版哪個動作（重用詳情的拆除方式 IGUI_MBLD_Refund_<route>）
local function addOther(context, label, t)
    local opt = context:addOption(getText("IGUI_MBLD_Menu_NoDismantle", label))
    opt.notAvailable = true
    highlight(opt, t, getCore():getBadHighlitedColor())
    tip(opt, getText("IGUI_MBLD_Refund_" .. t.route))
    return opt
end

-- 能原地換掉的那件（設計稿；和 Dismantle.replaceable 同一份條件）。封頂看不見、只從樓下點得到，站樓下會以為在換腳下的地板：不列
local function swappable(t)
    return t.obj ~= nil and t.name ~= Entry.SEAL and Dismantle.replaceableOld(t.kind, t.obj, t.plan)
end

-- 「換成...」：打開建造視窗，只列和那件同一組、同材料的款式（Window.openReplace）
function Menu.replace(playerNum, name)
    local W = MinidoracatBuilder.Window
    if W and W.openReplace then W.openReplace(playerNum, name) end
end

-- 一件物件的每一張圖：物件本身、掛在它上面的疊圖（地圖的地面與牆面疊圖讀地圖時掛到地板或牆上，
-- CellLoader.java:201-264；IsoObject.getAttachedAnimSprite :1824、IsoSpriteInstance.getName :86）、overlaySprite
-- （IsoObject.getOverlaySprite :4904）。只收「名稱_編號」的 tiledef 圖，同一張只列一次（seen），加進 out
local function objectTiles(o, out, seen)
    local function add(name)
        if name and not seen[name] and name:find("_%d+$") then
            seen[name] = true
            out[#out + 1] = name
        end
    end
    local spr = o:getSprite()
    add(spr and spr:getName())
    local att = o:getAttachedAnimSprite()
    for j = 0, att and att:size() - 1 or -1 do
        local a = att:get(j)
        add(a and a:getName())
    end
    local ov = o:getOverlaySprite()
    add(ov and ov:getName())
end

-- 一個格子上每一張圖（objectTiles）
local function squareTiles(sq, out, seen)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do objectTiles(objects:get(i), out, seen) end
end

-- 點到的格子上每一張圖（squareTiles），不設上限（比畫面高時原版選單會捲動，ISContextMenu.lua:603-607）。回 { 名稱, ... }
function Menu.tiles(worldobjects)
    local out, seen, done = {}, {}, {}
    for _, w in ipairs(worldobjects) do
        local sq = w:getSquare()
        if sq and not done[sq] then
            done[sq] = true
            squareTiles(sq, out, seen)
        end
    end
    return out
end

-- 吸管點到的那一件（obj）的圖；它沒有圖塊的圖（地上的物品）時是那一格的全部
function Menu.clicked(obj)
    local out = {}
    objectTiles(obj, out, {})
    return #out > 0 and out or Menu.tiles({ obj })
end

-- 「當作藍圖的材料箱」（照圖蓋缺料時角色走來拿，Runner）：點到的格子上每個容器，地上有藍圖時才列。
-- 回 { { c＝容器, i＝已點名的第幾個（沒有＝nil）, title }… }
function Menu.planBoxes(worldobjects)
    local B = MinidoracatBuilder
    local R, PM = B.Runner, B.PlanMode
    if not (R and R.boxOf and PM and PM.plan and PM.plan()) then return {} end
    local out, done = {}, {}
    for _, w in ipairs(worldobjects) do
        local sq = w:getSquare()
        if sq and not done[sq] then
            done[sq] = true
            local objs = sq:getObjects()
            for i = 0, objs:size() - 1 do
                local o = objs:get(i)
                for ci = 0, o:getContainerCount() - 1 do
                    local c = o:getContainerByIndex(ci)
                    -- 名稱同原版背包頁（ISInventoryPage.lua:1727-1728）
                    local title = c:getCustomName() or getTextOrNull("IGUI_ContainerTitle_" .. c:getType())
                        or getTextOrNull("IGUI_ContainerTitle_" .. c:getDisplayType()) or c:getType()
                    out[#out + 1] = { c = c, i = R.boxOf(c), title = title }
                end
            end
        end
    end
    return out
end

-- 點名或取消點名；寫檔失敗時說一聲
function Menu.toggleBox(playerNum, box)
    local R = MinidoracatBuilder.Runner
    if not R then return end
    local ok
    if box.i then ok = R.removeBox(box.i) else ok = R.addBox(box.c) end
    if not ok then Messages.toast(getSpecificPlayer(playerNum), getText("IGUI_MBLD_Menu_PlanBoxFailed")) end
end

local function addBoxes(context, playerNum, boxes)
    for _, b in ipairs(boxes) do
        local label = getText(b.i and "IGUI_MBLD_Menu_PlanBoxOff" or "IGUI_MBLD_Menu_PlanBox")
        local opt = context:addOption(getText("IGUI_MBLD_Menu_Named", label, b.title), playerNum, Menu.toggleBox, b)
        tip(opt, getText(b.i and "IGUI_MBLD_Menu_PlanBoxOffTip" or "IGUI_MBLD_Menu_PlanBoxTip"))
    end
end

-- 選了一張：打開建造視窗，搜尋欄填完整圖塊名（W.setQuery：清單換成它所在的那一桶並選到它；不在目錄時改選同一件
-- 東西能蓋的那一項，或說明原因）
function Menu.pickTile(playerNum, name)
    local W = MinidoracatBuilder.Window
    if W and W.open(playerNum) then W.setQuery(name) end
end

-- 挖地下室的三個項目 ID 借用原版的圖名（Rules.DIG）：世界上本來就有同名的物件（地圖的地下土塊），點到的是它們，
-- 不是本 MOD 能蓋的東西：照有挖掘之前一樣當不能蓋的原版圖（同 Rules.kindOf 的 UNLISTED：LUA）。
-- 封頂（Entry.SEAL，引擎補的或本工具補的隱形地板）也不收：只由室內檢查的補封頂放
local function why(name)
    if MinidoracatBuilder.Rules.DIG[name] or name == Entry.SEAL then return "LUA" end
    return Entry.why(name)
end

-- 子選單一列：能蓋的「種類：名稱」；同一件東西有能蓋的那一項時（開著的門、多格的其他格…）照樣能選，寫那一項的種類；
-- 建造配方的圖寫「配方：配方名」；其他不能蓋的變紅、標籤後面加「（不能蓋）」、停上去寫原因（紅字是原版「不能選」的顏色，
-- ISContextMenu.lua:441-443）。名稱用易讀名（Names.of；沒有原版譯名時拼成的名稱已經以種類開頭，就不再加種類），
-- 完整圖塊名放在提示裡
local function addPick(sub, playerNum, name)
    local r = Recipes.forSprite(playerNum, name)
    if r then
        local opt = sub:addOption(getText("IGUI_MBLD_Menu_Named", getText("IGUI_MBLD_Recipe_Badge"), r.name), playerNum,
            Menu.pickTile, name)
        tip(opt, name)
        return
    end
    local code, arg, alt = why(name)
    local e = not code and Entry.resolve(name) or (alt and Entry.resolve(alt))
    -- 挖掘借用的原版圖與封頂照原名：Names.of 會叫成挖掘項目的名稱，看起來像能挖
    local raw = not e and (MinidoracatBuilder.Rules.DIG[name] or name == Entry.SEAL)
    local label = raw and name or Names.of(name, e and e.kind)
    if e then
        local k = Names.kind(e.kind)
        if label:sub(1, #k) ~= k then label = getText("IGUI_MBLD_Menu_Named", k, label) end
    end
    local bad = code and not alt
    local opt = sub:addOption(bad and getText("IGUI_MBLD_Menu_NoBuild", label) or label, playerNum, Menu.pickTile, name)
    tip(opt, bad and MinidoracatBuilder.Window.whyText(code, arg, name) .. " <LINE> " .. name or name)
    if bad then opt.notAvailable = true end
end

-- 選單接下來兩個 tick 再置頂一次（開著才做）。吸管放開時視窗同一幀回來（框架 setVisible → Focus.onFocus 置頂），
-- 同一批置頂的介面照它們在 UIManager 裡原本的先後排（UIManager.java:543-557），視窗建得比玩家的右鍵選單晚，
-- 會蓋在選單上面（E2E hardcore-mp builder-hardcore-1102b）。放開跟 OnTick 誰先跑不一定，所以做兩次
local function keepOnTop(menu)
    local left = 2
    local function tick()
        left = left - 1
        if left <= 0 then Events.OnTick.Remove(tick) end
        if menu:getIsVisible() then menu:bringToTop() end
    end
    Events.OnTick.Add(tick)
end

-- 吸管（Window.startPick）點了一格：按下時引擎照圖點到的物件（obj，Cursor.onObjectLeftMouseButtonDown）在哪一格就列那一格
-- （指著牆、門的上半時滑鼠下的地板格是牆後那一格；別層看得到的東西也拿得到），沒點到物件時列滑鼠那格（sq）。
-- 只有一張能蓋（或同一件東西有能蓋的那一項、或是看得到的配方的圖）而且就在點到的那一件上，就直接選；好幾張、或點到的那一件
-- 不能蓋（不默默換成同格的地板，issue #40）就在滑鼠旁跳出和右鍵「挑圖塊」子選單同一份清單（addPick，不能蓋的寫原因）；
-- 格子上沒有圖就說一聲
function Menu.pickAt(playerNum, sq, ...)
    local obj = ...
    sq = obj and obj:getSquare() or sq
    local tiles = {}
    if sq then squareTiles(sq, tiles, {}) end
    if #tiles == 0 then
        Messages.toast(getSpecificPlayer(playerNum), getText("IGUI_MBLD_Pick_None"), getText("IGUI_MBLD_Title"))
        return
    end
    local only, n = nil, 0
    for _, name in ipairs(tiles) do
        local code, _, alt = why(name) -- 能蓋的回 nil
        if not code or alt or Recipes.forSprite(playerNum, name) then only, n = name, n + 1 end
    end
    local hit = not obj
    for _, name in ipairs(obj and Menu.clicked(obj) or {}) do hit = hit or name == only end
    if n == 1 and hit then return Menu.pickTile(playerNum, only) end
    local menu = ISContextMenu.get(playerNum, getMouseX(), getMouseY())
    for _, name in ipairs(tiles) do addPick(menu, playerNum, name) end
    keepOnTop(menu)
end

-- 這一次右鍵的「自由建造」子選單（issue #3）：本 MOD 的項目都加在這裡，只有一項也不攤平；開燈／關燈的補項留在最外層
-- （Wiring.toggleMenu）。同一次右鍵再呼叫回同一個：Menu.fill、Wiring.fill 是各自的事件回呼、先後不定，所以照這次的選項表找。
-- 原版每次開選單先清空選項表，選項收回重用時整張 wipe（ISContextMenu.lua:849-856、:1088-1092、:1166-1188），
-- 所以只認還在 context.options 裡、帶 mbldSub 的那一項，拿不到上一次右鍵的。只在真的要加項目時呼叫（不留空的父項目）
function Menu.root(context)
    for _, o in ipairs(context.options) do
        if o.mbldSub then return o.mbldSub end
    end
    local sub = ISContextMenu:getNew(context)
    local opt = context:addOption(getText("IGUI_MBLD_Title"))
    context:addSubMenu(opt, sub)
    opt.mbldSub = sub
    return sub
end

-- 回填整座：點了才逐格預覽（Cursor.preview 帶材料摘要，同游標拖一片的順序與檢查：工具、距離、格上有東西，Basement.fillOrder
-- 由遠到近、入口最後；帶 whole：照這個順序整座填不會切斷，Basement.fillPre 不逐格查連通），開始前有一格不能填就說第一個
-- 原因、整座不送；都能填就排成手拖的一組（Queue.push 照 MaxCellsPerDrag 分批，伺服器逐格照現況全部重驗；走不過去或填了會
-- 切斷通路的跳過，別的原因被拒就停在那一格，已填的不回復）。at＝Menu.fillTarget 開選單時記下的整塊：選單開著時塊可能被併、被切、被填（tilesAt 給的是活的表，
-- 原地改），點下時重查，格子不同就請他重開選單，不帶過時的 whole（whole 會略過切斷的預檢）。
-- 填好的格子不能復原：檢查都過了先跳確認框寫出格數（沒帶 confirmed），按了確認再從頭跑一次（晚綁定，框開著時塊可能又變）
function Menu.fillAll(player, at, ...)
    local confirmed = ...
    local B, anchors = MinidoracatBuilder, {}
    local now = Menu.fillTarget(at.x, at.y, at.z)
    local same = now and now.n == at.n
    for k in pairs(same and now.keys or {}) do
        if not at.keys[k] then same = false break end
    end
    if not same then return Messages.toast(player, getText("IGUI_MBLD_Menu_FillAll_Changed")) end
    for _, t in pairs(now.tiles) do anchors[#anchors + 1] = { t[1], t[2], -1, 0 } end
    anchors = B.Basement.fillOrder(anchors)
    for _, r in ipairs(B.Cursor.preview(player, Entry.DIG_FILL, 0, anchors, B.Materials.summary(player), nil, {})) do
        if r.code then return Messages.toast(player, Messages.refusal(r.code, r.extra)) end
    end
    if confirmed then return B.Queue.push(player, Entry.DIG_FILL, anchors) end
    local UI = MinidoracatUI and MinidoracatUI.v1
    if not (UI and UI.Dialog and UI.CAPABILITIES and UI.CAPABILITIES.dialog) then
        return Messages.toast(player, getText("IGUI_MBLD_NeedFramework"), getText("IGUI_MBLD_Title"))
    end
    UI.Dialog.show({ title = getText("IGUI_MBLD_Menu_FillAll_Ask"),
        text = getText("IGUI_MBLD_Menu_FillAll_AskText", tostring(now.n)), confirmText = getText("IGUI_MBLD_Menu_FillAll_Go"),
        cancelText = getText("UI_Cancel"), danger = true, opaque = true, theme = UI.Theme.create({ variant = "dark" }),
        onResult = function(ok)
            if ok then MinidoracatBuilder.Menu.fillAll(player, at, true) end
        end })
end

-- (x, y, z) 所在那一整塊：{ x, y, z, n＝格數, keys＝{ [格鍵] = true }（開選單當時的複本）, tiles＝活的表 }，不在地下室回 nil
function Menu.fillTarget(x, y, z)
    local tiles = MinidoracatBuilder.Basement.tilesAt(x, y, z)
    if not tiles then return nil end
    local keys, n = {}, 0
    for k in pairs(tiles) do keys[k], n = true, n + 1 end
    return { x = x, y = y, z = z, n = n, keys = keys, tiles = tiles }
end

-- 點在地下室的格子（或入口的洞）上、這位玩家能回填（Entry.fillShown：WhoCanFill 不是「沒有人」，「只有管理員」時要是管理員）
-- 就加「回填整座（N 格）」
local function addFillAll(context, player, sq)
    local at = Entry.fillShown(player) and Menu.fillTarget(sq:getX(), sq:getY(), sq:getZ())
    if not at then return end
    local opt = context:addOption(getText("IGUI_MBLD_Menu_FillAll", tostring(at.n)), player, Menu.fillAll, at)
    opt.toolTip = ISWorldObjectContextMenu.addToolTip()
    opt.toolTip.description = getText("IGUI_MBLD_Menu_FillAll_tooltip")
end

-- 拆除：一件直接列「拆除：名稱」，好幾件時展開成子選單、每件寫名稱（滑鼠指著的那片屋頂排第一，不歸本工具拆的排在後面、變灰）。
-- 「拆除一區...」（手把不開：長方形游標只用滑鼠）點到格子或東西就列：區域裡原版的東西也能拆（原版拆解、大鎚）。
-- 能原地換的加「換成...」。挑圖塊：一律子選單。
-- 點到格子就加「這裡算室內嗎？」（Indoor.open，空地上也列：自建房子不算室內時從這裡查、補封頂）
function Menu.fill(playerNum, context, worldobjects, test)
    local player = getSpecificPlayer(playerNum)
    if not player or player:getVehicle() then return end
    local targets, others = Menu.targets(worldobjects)
    local top = getJoypadData(playerNum) == nil and Menu.roofAt(playerNum) or nil
    local cuts = { top }
    for _, t in ipairs(targets) do
        if not (top and holds(t, top.obj)) then cuts[#cuts + 1] = t end
    end
    local tiles = MinidoracatBuilder.Window and Menu.tiles(worldobjects) or {}
    local n = #cuts + #others
    local boxes = Menu.planBoxes(worldobjects)
    local isq = worldobjects[1] and worldobjects[1]:getSquare()
    if n == 0 and #tiles == 0 and #boxes == 0 and not isq then return end
    if test then return ISWorldObjectContextMenu.setTest() end -- 手把：有選項就回報（ISWorldObjectContextMenu.lua:122-125）
    context = Menu.root(context) -- 以下全部加進父項目；原本的子選單變成第二層
    addBoxes(context, playerNum, boxes)
    if isq then
        context:addOption(getText("IGUI_MBLD_Menu_Indoor"), playerNum, MinidoracatBuilder.Indoor.open, isq)
        addFillAll(context, player, isq)
    end
    local B = MinidoracatBuilder
    local Cursor = B.Cursor
    local canArea = (n > 0 or isq) and getJoypadData(playerNum) == nil and Cursor and Cursor.startArea
    if n == 0 and #tiles == 0 and not canArea then return end
    local left, lines = unbuildLeft(player), {}
    if left > 0 then lines[1] = getText("IGUI_MBLD_Menu_CancelsUnbuild", tostring(left)) end
    -- 拆除也清佇列、作廢建造請求（Client.dismantleMany）：圖塊排隊中的與配方拖的一排還沒蓋的格子一起停，先說
    local rows = Cursor and Cursor.cancels(player) or 0
    if rows > 0 then lines[#lines + 1] = getText(rows == 1 and "IGUI_MBLD_ReplaceOne" or "IGUI_MBLD_Replace", tostring(rows)) end
    local cancel = #lines > 0 and table.concat(lines, " <LINE> ") or nil
    local function addArea()
        local opt = context:addOption(getText("IGUI_MBLD_Menu_Area"), playerNum, Area.start)
        if cancel then tip(opt, cancel) end
    end

    local cancels = cancel and (" <LINE> " .. cancel) or ""
    local label = getText("IGUI_MBLD_Menu_Dismantle")
    local into = context
    if n > 1 then
        into = ISContextMenu:getNew(context)
        context:addSubMenu(context:addOption(label), into)
    end
    local function named(t)
        local name = Names.of(t.name, t.kind)
        -- 水井、水泵標有限水或無限水（使用者 2026-12-22）：有限水的是本 MOD 的圖（Place.wellName），拆了裡面的水跟著沒
        if t.kind == "well" then
            name = getText("IGUI_MBLD_Count", name, getText(B.Rules.wellBase(t.name) and "IGUI_MBLD_Water_Finite"
                or "IGUI_MBLD_Water_Endless"))
        end
        return n > 1 and name or getText("IGUI_MBLD_Menu_Named", label, name)
    end
    for _, t in ipairs(cuts) do addOne(into, named(t), player, t, cancels) end
    for _, t in ipairs(others) do addOther(into, named(t), t) end
    if canArea then addArea() end
    B.RepairMenu.add(context, player, targets, others, canArea, cancel, highlight, tip)
    local swaps = {}
    for _, t in ipairs(targets) do
        if swappable(t) then swaps[#swaps + 1] = t end
    end
    if #swaps > 0 then
        local good, rlabel = getCore():getGoodHighlitedColor(), getText("IGUI_MBLD_Menu_Replace")
        local sub = context
        if #swaps > 1 then
            sub = ISContextMenu:getNew(context)
            context:addSubMenu(context:addOption(rlabel), sub)
        end
        for _, t in ipairs(swaps) do
            highlight(sub:addOption(#swaps > 1 and Names.of(t.name, t.kind) or rlabel, playerNum, Menu.replace, t.name), t, good)
        end
    end
    if #tiles > 0 then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(context:addOption(getText("IGUI_MBLD_Menu_Pick")), sub)
        for _, name in ipairs(tiles) do addPick(sub, playerNum, name) end
    end
end

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    return MinidoracatBuilder.Menu.fill(playerNum, context, worldobjects, test)
end)

-- 指著虛影按右鍵，引擎挑到的是後面那件；那格玩家還沒看過（屋外、隔壁房間）時原版連選單都不開（ISObjectClickHandler.lua 的
-- doRClick 看 isSeen）。原版沒開、滑鼠又指著本工具拆得掉的屋頂，就拿那片照原版同一支函式開。條件照原版：按下與放開點到同一件、
-- 不到 500 毫秒、不是連按兩下、放開時沒有人清掉 rdownObject（取消選單的慣例，Cursor.onRightMouseUp）；按下時拿著游標、
-- 用手把的不開。那格看過的話原版一定開了（或照它自己的規矩不給開），交易中原版自己開了一份提示，都不再開
local down
function Menu.onRightDown(object)
    down = { o = object, at = getTimestampMs(), busy = getCell():getDrag(0) ~= nil or ISObjectClickHandler.isDoubleClick }
end

function Menu.onRightUp(object, x, y)
    local d, player = down, getSpecificPlayer(0)
    down = nil
    if not d or d.busy or d.opened or d.o ~= object or math.abs(getTimestampMs() - d.at) >= 500 then return end
    if not player or player:isDead() or player:getVehicle() or getJoypadData(0) then return end
    local sq, trade = instanceof(object, "IsoMovingObject") and object:getCurrentSquare() or object:getSquare(), ISTradingUI.GetUIForPlayer(player)
    if sq and sq:isSeen(0) or trade and trade:isVisible() then return end
    local t = Menu.roofAt(0)
    if t then ISContextManager.getInstance().createWorldMenu(0, t.obj, { t.obj }, x, y) end
end

-- 只有滑鼠那位（玩家 0）真的開了才算：分割畫面另一位、手把提示的試探（test）也會叫
Events.OnPreFillWorldObjectContextMenu.Add(function(pn, _, _, test)
    if down and pn == 0 and not test then down.opened = true end
end)
-- 原版的處理在 server 目錄、比這裡晚載入。這一個排在它前面（它做完會自己清掉 rdownObject）：OnRightMouseUp 全部跑完了
-- （UIManager.java:750-756），看有沒有人取消
Events.OnObjectRightMouseButtonUp.Add(function()
    if down and ISObjectClickHandler.rdownObject ~= down.o then down = nil end
end)
-- 這兩個進遊戲才掛：排在原版後面才知道它開了沒
Events.OnGameStart.Add(function()
    if Menu.clickHooked then return end
    Menu.clickHooked = true
    Events.OnObjectRightMouseButtonDown.Add(function(o) MinidoracatBuilder.Menu.onRightDown(o) end)
    Events.OnObjectRightMouseButtonUp.Add(function(o, x, y) MinidoracatBuilder.Menu.onRightUp(o, x, y) end)
end)

return Menu
