-- 一項能不能蓋：伺服器 complete() 與客戶端預覽共用同一份判斷（從 Server.complete 抽出）。
-- 伺服器：照順序查（目錄重算 → 距離（座標）→ 補格子 → 安全屋 → 可放置 → 技能（硬核）），通過後材料、放置、扣料、
-- 經驗仍在 Server.complete。客戶端 preview：不補格子、不寫任何東西，格子不存在就略過要格子的檢查（交給伺服器），
-- 材料用 Materials.summary 的摘要估。客戶端的結果只給畫面看，伺服器照樣每格重算。
require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Cost"
require "MinidoracatBuilder/Place"
require "MinidoracatBuilder/Materials"
require "MinidoracatBuilder/Basement"
require "MinidoracatBuilder/Policy"

MinidoracatBuilder = MinidoracatBuilder or {}
local Check = MinidoracatBuilder.Check or {}
MinidoracatBuilder.Check = Check
local Entry, Cost, Rules = MinidoracatBuilder.Entry, MinidoracatBuilder.Cost, MinidoracatBuilder.Rules
local Place, Materials = MinidoracatBuilder.Place, MinidoracatBuilder.Materials
local Policy = MinidoracatBuilder.Policy

local LOG = "[MinidoracatBuilderFor42] "
-- Safehouse 的 denies 選項：伺服器照常寫稽核、推通知；預覽只判定（docs/public-api.md「opts 的欄位」）
local DENY = {
    build = { [false] = { label = "MinidoracatBuilder:build" },
        [true] = { label = "MinidoracatBuilder:build", preview = true } },
    dismantle = { [false] = { label = "MinidoracatBuilder:dismantle" },
        [true] = { label = "MinidoracatBuilder:dismantle", preview = true } },
    wire = { [false] = { label = "MinidoracatBuilder:wire" }, [true] = { label = "MinidoracatBuilder:wire", preview = true } },
}
-- 請求的錨點離玩家最遠幾格（點畫面遠處再走過去也夠；只為限制喚醒表與亂點的位置）。Check.inReach 用
Check.INTENT_REACH = 100
-- 線路（第六階段，設計稿）：一條最多幾個開關、幾片燈；燈和每個開關、接線的人和目標：水平各軸幾格內、樓層差幾層內。
-- 伺服器 Circuits 照它判斷，客戶端 Wiring 照它寫說明。燈數照沙盒 MaxLightsPerCircuit（Check.maxLights）：MAX_L 是預設
-- 也是下限，TOP_L 是上限
Check.CIRCUIT = { MAX_S = 4, MAX_L = 16, TOP_L = 64, RANGE = 16, LEVELS = 2 }

-- 沙盒值，沒設時用 default
function Check.setting(name, default)
    local v = Entry.settings()[name]
    if v == nil then return default end
    return v
end
local setting = Check.setting

-- 一條線路最多幾片燈：沙盒 MaxLightsPerCircuit 夾在 MAX_L～TOP_L，讀不到（沒設、不是數字）用 MAX_L。每次即時讀，
-- 管理員改沙盒不用重開；伺服器只照自己讀到的算
function Check.maxLights()
    local CC, n = Check.CIRCUIT, tonumber(setting("MaxLightsPerCircuit", nil))
    if not n or n ~= n then return CC.MAX_L end
    return math.max(CC.MAX_L, math.min(CC.TOP_L, math.floor(n)))
end

-- 請求的錨點 (x, y, z) 在收請求的範圍內：水平各軸 INTENT_REACH 格內、樓層差 ≤ 1。Server.intent、Server.dismantleIntent
-- 與游標預覽共用。建造作弊不限（使用者 2026-11-02 選照原版：作弊時不走過去、點哪裡蓋哪裡，ISBuildingObject.lua:212、
-- 拆的 ISDestroyCursor.lua:24）。
function Check.inReach(player, x, y, z)
    if Materials.cheat(player) then return true end
    local near = Check.INTENT_REACH
    return math.abs(x + 0.5 - player:getX()) <= near and math.abs(y + 0.5 - player:getY()) <= near
        and math.abs(z - math.floor(player:getZ())) <= 1
end

-- 硬核「需要技能」（沙盒 RequireSkill）：回 技能 ID, 要的等級, 玩家的等級, 夠不夠；沒打開或這種不要求技能回 nil。
-- 建造作弊（Materials.cheat，同扣料）當夠。Check.item、建造視窗詳情與 Check.affordable 共用。levels＝Materials.summary
-- 的 S.levels（技能 ID → 等級，讀到才查並記下），給了就照它讀，摘要比對（Materials.same）才看得出等級變了。
-- name＝請求的項目 ID：管理員覆寫了技能時照覆寫（Policy.override：先照 spr、再照 name）
function Check.skill(player, kind, spr, ...)
    local levels, name = ...
    if setting("RequireSkill", false) ~= true then return nil end
    local ov = Policy.override(spr, name)
    local perk, level
    if ov and ov.perk then
        perk, level = ov.perk, ov.level
    else
        perk, level = Cost.skillOf(kind, spr)
    end
    if not perk then return nil end
    local have = (levels and levels[perk]) or (player and player:getPerkLevel(Perks.FromString(perk))) or 0
    return perk, level, have, have >= level or (player ~= nil and Materials.cheat(player))
end

-- 玩家到佔地最近一格的水平距離（格中心）、樓層差、最近的那一格。樓梯的平台不算（在上一層，靠近它不等於靠近樓梯）。
local function reach(player, cells)
    local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
    local best, dz, near = math.huge, math.huge, nil
    for _, c in ipairs(cells) do
        local dx, dy = c.x + 0.5 - px, c.y + 0.5 - py
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist < best and c.role ~= "platform" then best, dz, near = dist, math.abs(c.z - pz), c end
    end
    return best, dz, near
end

-- 同一層：玩家走得到最近那一格嗎。在兩格圍成的範圍外加一圈裡，沿 canReachTo 找路：牆（含透明牆）、關著的門窗都擋
-- （IsoGridSquare.java:934-956；照 pitfalls「伺服器驗證要查可及性」）。o＝牆另一側那格的位移（BEYOND）或 nil：走得到那格也算，
-- 牆角的（斜的）貼著那個角的四格都算。
-- 只讀已有的格子（getGridSquare 不建格子）。ponytail：範圍最大約 (2×MaxDistance＋3)² 格，每次判斷跑一次。
-- 樓上外牆外側的裝飾（Place.trimSide 的邊）：要貼的那面牆的另一側是哪一格，牆角是斜對角那格
local BEYOND = { N = { 0, -1 }, W = { -1, 0 }, S = { 0, 1 }, E = { 1, 0 }, SE = { -1, -1 }, NW = { 1, 1 } }
local function reachable(player, c, o)
    local pz = math.floor(player:getZ())
    if c.z ~= pz then return true end -- 上下樓層另由樓層差限制
    local px, py = math.floor(player:getX()), math.floor(player:getY())
    local cell = getCell()
    local start = cell:getGridSquare(px, py, pz)
    if not start then return false end
    local bx, by = c.x + (o and o[1] or 0), c.y + (o and o[2] or 0)
    local x0, x1 = math.min(px, c.x, bx) - 1, math.max(px, c.x, bx) + 1
    local y0, y1 = math.min(py, c.y, by) - 1, math.max(py, c.y, by) + 1
    local seen, queue, head = { [px .. "," .. py] = true }, { start }, 1
    while queue[head] do
        local sq = queue[head]
        head = head + 1
        local x, y = sq:getX(), sq:getY()
        if (x == c.x or x == bx) and (y == c.y or y == by) then return true end
        for dy = -1, 1 do
            for dx = -1, 1 do
                local nx, ny = x + dx, y + dy
                local k = nx .. "," .. ny
                if not seen[k] and nx >= x0 and nx <= x1 and ny >= y0 and ny <= y1 then
                    local nsq = cell:getGridSquare(nx, ny, pz)
                    if nsq and sq:canReachTo(nsq) then
                        seen[k] = true
                        queue[#queue + 1] = nsq
                    end
                end
            end
        end
    end
    return false
end
-- 安全屋：原版（照名字，conventions 殘餘風險）＋ Safehouse 的 v1.denies（細分權限，伺服器拒絕時它自己推通知）。
-- 預覽時格子可能不存在：要格子的原版查詢略過（交給伺服器），denies 照座標查（格子不必存在）。
-- 能進別人安全屋的管理員不擋：伺服器照 Policy.can；客戶端由 isSafeHouse 自己看角色（SafeHouse.java:205-210）。
-- why＝"build"（預設）、"dismantle" 或 "wire"（接線，Circuits）：拆除、接線一樣要 BUILD 權限（原版大錘、ISDismantleAction
-- 也是），但不看 WhereCanBuild。bit＝選用的權限位元名（預設 "BUILD"，原版拆解傳 "MOVE"）。
function Check.safehouse(player, c, preview, ...)
    local why, bit = ...
    why = why or "build"
    if c.sq and not (isServer() and Policy.can(player, Capability.CanGoInsideSafehouses))
        and SafeHouse.isSafeHouse(c.sq, player:getUsername(), true) ~= nil then
        return "SAFEHOUSE"
    end
    local api = MinidoracatSafehouse and MinidoracatSafehouse.v1
    if api and api.API_MAJOR == 1 and type(api.CAPABILITIES) == "table" and api.CAPABILITIES.denies == true
        and api.denies(player, c.x, c.y, c.z, api.BITS[bit or "BUILD"] or api.BITS.BUILD, DENY[why][preview == true]) then
        return "PERM_DENIED"
    end
    if why == "build" and c.sq and setting("WhereCanBuild", 1) == 2 and SafeHouse.getSafeHouse(c.sq) == nil then
        return "OUTSIDE_SAFEHOUSE"
    end
    return nil
end
local safehouseCode = Check.safehouse

-- 玩家離 cells（{ x, y, z, role }）最近一格不超過 MaxDistance、樓層差 ≤ 1，同一層的還要走得到（edge＝Place.nearSide：true 不查，
-- 一條邊的走得到那面牆的任一側就算）。預覽時最近那一格還沒有格子就不查走得到（伺服器會補格子再查）。回 code, extra 或 nil。
-- 建造作弊不查（同 Check.inReach：角色不走過去，原地蓋、原地拆）。
function Check.near(player, cells, edge, preview)
    if Materials.cheat(player) then return nil end
    local dist, dz, nearest = reach(player, cells)
    if not nearest or dist > setting("MaxDistance", 3) or dz > 1 then
        local c = nearest or cells[1]
        return "TOO_FAR", { x = c.x, y = c.y, z = c.z }
    end
    if edge ~= true and not (preview and not getCell():getGridSquare(nearest.x, nearest.y, nearest.z))
        and not reachable(player, nearest, edge and BEYOND[edge] or nil) then
        return "UNREACHABLE", { x = nearest.x, y = nearest.y, z = nearest.z }
    end
    return nil
end

-- 格上有會動的東西（人、殭屍、動物；車也算：BaseVehicle.postupdate 把車加進車心那一格的清單，BaseVehicle.java:3802-3806）。
-- me＝不算的那個角色：游標預覽（walk）時下指令的玩家本人，Client.build 會先走到旁邊的格子再動手（walkTo 的站位不挑這件
-- 佔的格子）。伺服器與建造作弊（原地蓋、不走開）不帶，站在上面照樣算。
-- 拆地下室正上方的地板（Dismantle.check）與一區拆除預覽的戳記（Area.stamp）也用這一份
function Check.occupied(sq, me)
    local list = sq:getMovingObjects()
    return not list:isEmpty() and not (me ~= nil and list:size() == 1 and list:get(0) == me)
end

-- fn(a, b, c) 的單一回傳值照 memo[slot][key] 記（nil 記成 false）；沒有 memo（或鍵是 nil）照算。三個引數都要傳（Kahlua 少傳不補 nil）
local function once(memo, slot, key, fn, a, b, c)
    if not memo or key == nil then return fn(a, b, c) end
    local t = memo[slot]
    local v = t[key]
    if v == nil then
        v = fn(a, b, c) or false
        t[key] = v
    end
    return v or nil
end

-- 蓋 name（項目 ID）朝向 d、原點 anchor＝{ x, y, z }。回 code, extra, info：
--   code＝nil 通過；否則伺服器的拒絕碼（Place.check 的原因碼照傳，沒有時 BLOCKED）。extra＝拒絕附帶的欄位（x, y, z／need, tools
--   ／SKILL 的 perk, level, have）。
--   info＝{ entry, spr, cells = { { x, y, z, spr, sq, yoff, cost, over }, ... }, sprites, costs, total, replace, pay, back }，
--   算到哪填到哪（over＝這一格是照同格放置或放到檯面上放的，見 opts.overlap）。
-- 原地替換（單格、不是樓梯）：格上有本工具蓋的同一組另一款（Dismantle.replaceable）時，它不算擋（Place.check 的
-- replacing），info.replace＝{ obj, kind, plan, had, estimated }；舊的不能拆（裡面有東西、框上裝著門窗）回 NOT_EMPTY／ATTACHED。
-- had＝舊的退料表：伺服器照 Place.refundOf（查不到是 nil，Server.complete 回 NOT_OURS，一樓地板照一般蓋）；預覽照
-- Dismantle.estimateRefund。地板一律換；其他只在舊的擋住新的時（不帶 replacing 的 Place.check 放不下）才換。
-- had 有值時 info.pay, info.back＝Check.net(total.items, had)（要補的、會退的），info.need＝這次要付的整份（補的料、耗材、工具）。
-- opts.preview：客戶端預覽（見檔頭）；opts.summary＝Materials.summary 的結果，有才查材料（建造作弊不查，照伺服器；
-- 替換時只查要補的料與新舊工具）。
-- opts.walk（配 preview）：游標預覽，Client.build 會先走到旁邊再蓋，所以距離只照 Server.intent 收請求的規則
-- （Check.inReach），不看 MaxDistance、不查走不走得到（伺服器 complete 時照樣查；建造作弊兩邊都不查）；換地板的佔用檢查
-- 不算玩家本人（occupied）。
-- opts.planned（配 preview）：游標一排裡前面可蓋的屋頂或地板格（Place.roofAt、Place.floorAt），後面的格子可以靠它撐著。
-- opts.overlap：true＝同格放置、2＝放到檯面上（Place.check 的 overlap；只對 Place.OVERLAP 的種類有用）。玩家在建造視窗打開，
-- 隨請求送到伺服器（Server.intent 的 o），伺服器只帶這一欄（沒有 preview，照樣補格子、不查摘要）。開著時不找原地替換：玩家要的是放上去。
-- opts.needTop（配 overlap＝2）：照圖蓋的檯面片，那一格不是墊在檯面上（Place.check 的 over）就回 NO_SURFACE，不落回地上。
-- 請求帶 t 時伺服器也帶（Server.intent）
-- opts.memo（配 preview）：游標一次拖曳共用的空表（Cursor.preview 每次拖曳一張），每格都一樣的結果（項目解析、朝向、佔地、
-- 技能、單格的成本；回填的整塊載入、塊裡的入口、格與格走不走得過，Basement.fillPre 的 memo.fill）只算一次。別次呼叫不帶它，
-- 照當下的設定重算。
-- opts.whole（配 preview，只有回填）：右鍵回填整座那一批共用的空表（Menu.fillAll 每次點一張；錨點一定是 Basement.fillOrder
-- 排好的整座）。往下傳給 Basement.fillPre：照遠的先填不會切斷，跳過 FILL_CUT 的連通判斷（入口會不會關住人照查），整塊的
-- 載入檢查每塊只掃一次。
-- 伺服器 complete 不帶、也不從請求讀：伺服器逐格照全部檢查重算。
-- 伺服器（opts 為 nil 或只有 overlap）不查材料：Server.complete 自己 plan。
function Check.item(player, name, d, anchor, ...)
    local opts = ...
    local preview = opts ~= nil and opts.preview == true
    local walk = preview and opts.walk == true
    local planned = preview and opts.planned or nil
    local memo = preview and opts.memo or nil
    local info = {}
    local entry, code
    if memo and memo.entry ~= nil then
        entry, code = memo.entry or nil, memo.code
    else
        entry, code = Entry.resolve(name) -- 設定可能在施工途中被改
        if memo then
            memo.entry, memo.code, memo.face, memo.cells, memo.skill, memo.cost = entry or false, code, {}, {}, {}, {}
            memo.tier = {}
        end
    end
    if not entry then return code, nil, info end
    local overlap = opts ~= nil and Place.OVERLAP[entry.kind] == true and (opts.overlap == true or opts.overlap == 2)
        and opts.overlap or false
    local needTop = overlap == 2 and opts.needTop == true
    info.entry = entry
    if Policy.locked(entry, player) then return "ADMIN_ONLY", nil, info end
    if entry.kind == "tree" then -- 種樹一定要付料（作弊時伺服器不扣料）、只在一樓：補格子之前就擋
        if Materials.cheat(player) then return "TREE_CHEAT", nil, info end
        if anchor[3] ~= 0 then return "TREE_OUTDOOR", nil, info end
    end
    local spr = once(memo, "face", d, Entry.face, entry, d, nil)
    if not spr then return "BAD_FACE", nil, info end
    spr = Entry.alternate(spr, anchor[1], anchor[2]) -- 交替柵欄：這一格放的那張（成本、放置、記號都照它）
    info.spr = spr
    -- 實際放的那張（別的朝向、交替柵欄）自己也照分級：單張關掉、只給管理員的都算；那張沒寫給誰時照請求的項目寫的
    if spr ~= entry.spr then
        local tier = once(memo, "tier", spr, Policy.tierOf, spr, entry.kind, entry.name)
        if tier == "off" then return "DISABLED", nil, info end
        if tier == "admin" and not Policy.isAdmin(player) then return "ADMIN_ONLY", nil, info end
    end
    local cells, sprites = {}, {}
    -- 車庫門：寬度 w＝錨點第 5 欄（Server.intent 只收車庫門帶它），2..MaxCellsPerDrag；雙開門與其他項目照 Entry.cells
    local set = entry.kind == "door" and Entry.doorSet(spr)
    local offs
    if set and set.garage then
        local w = anchor[5]
        if type(w) ~= "number" or w % 1 ~= 0 or w < 2 or w > math.max(2, setting("MaxCellsPerDrag", 32)) then
            return "BAD_REQUEST", nil, info
        end
        offs = Entry.groupCells(set, w)
    else
        offs = once(memo, "cells", spr, Entry.cells, spr, nil, nil)
    end
    for j, o in ipairs(offs) do
        cells[j] = { x = anchor[1] + o[1], y = anchor[2] + o[2], z = anchor[3] + o[3], spr = o[4], role = o[5] }
        sprites[j] = o[4]
    end
    info.cells, info.sprites = cells, sprites
    -- 回填點在入口的洞上：先換成正下方那片樓梯再量（不然站二樓送 z=0 也構得到）
    if name == Entry.DIG_FILL then MinidoracatBuilder.Basement.fillHole(cells[1]) end
    -- 先用座標驗距離，通過才補格子（補格子會改世界）
    if walk then
        if not Check.inReach(player, anchor[1], anchor[2], anchor[3]) then
            return "TOO_FAR", { x = anchor[1], y = anchor[2], z = anchor[3] }, info
        end
    else
        -- 挖的格子是實心土，不查走得到；回填照拆除（Dismantle.check）：同一層要走得到，隔一層照格距
        local edge = entry.kind == "dig" and name ~= Entry.DIG_FILL
            or Place.nearSide(entry.kind, spr, anchor[1], anchor[2], anchor[3])
        local why, extra = Check.near(player, cells, edge, preview)
        if why == "TOO_FAR" then extra = { x = anchor[1], y = anchor[2], z = anchor[3] } end
        if why then return why, extra, info end
    end
    -- 地下室（Basement.pre 只讀座標與已有的格子）：加開入口（skip）時兩旁已挖的格子不再挖，從這次的格子拿掉。
    -- 「挖這一格」是從已挖的那一側往外挖：角色要站在地下一層、這格東南西北的鄰格上，那一格已經挖開（Check.near 對 dig
    -- 不查走得到）。游標預覽（walk：Client.build 會先走過去）與建造作弊（同 Check.near）不查。
    -- 回填（Basement.fillPre）另一套：填的是入口樓梯的一片時整組補進 cells、sprites
    if name == Entry.DIG_FILL then
        local code, extra = MinidoracatBuilder.Basement.fillPre(player, cells, sprites, preview, planned,
            preview and opts.whole or nil, memo)
        if code then return code, extra, info end
    elseif entry.kind == "dig" then
        local B = MinidoracatBuilder.Basement
        local code, extra, skip = B.pre(player, entry, cells, anchor, planned, preview)
        if code then return code, extra, info end
        if name == Entry.DIG_CELL and not walk and not Materials.cheat(player) then
            local c = cells[1]
            local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
            if pz ~= c.z or math.abs(px - c.x) + math.abs(py - c.y) ~= 1 or not B.has(px, py, pz) then
                return "DIG_STAND", { x = c.x, y = c.y, z = c.z }, info
            end
        end
        if skip then
            local kc, ks = {}, {}
            for j, c in ipairs(cells) do
                if c.role ~= "dig" then
                    kc[#kc + 1], ks[#ks + 1] = c, sprites[j]
                end
            end
            cells, sprites = kc, ks
            info.cells, info.sprites = cells, sprites
        end
    end
    local cell = getCell()
    -- 封頂（Entry.SEAL）只補在房間上面：二樓以上、正下方那格有地板。格上已經有地板（排程後別人鋪的樓板、地圖的樓板）
    -- 就不放：那格已經蓋住，不准走下面的地板原地替換把樓板換成看不見的地板（PlanCheck.built 把這種格算蓋好）
    if name == Entry.SEAL then
        local c = cells[1]
        local below = c.z >= 1 and cell:getGridSquare(c.x, c.y, c.z - 1)
        if not (below and below:getFloor()) then return "BLOCKED", { x = c.x, y = c.y, z = c.z }, info end
        local at = cell:getGridSquare(c.x, c.y, c.z)
        if at and at:getFloor() then return "BLOCKED", { x = c.x, y = c.y, z = c.z }, info end
    end
    for _, c in ipairs(cells) do
        -- 兩層樓高的物件在上一層的那幾片：那裡要已經有樓層（格子存在而且上面有東西），不然放不下。先查再補格子，
        -- 兩端回同一個原因，伺服器也不會為了被拒的請求在半空補出空格子。樓梯的平台片（role）不算：伺服器會在上面蓋平台
        if c.z > anchor[3] and not c.role then
            local up = cell:getGridSquare(c.x, c.y, c.z)
            if not (up and up:getObjects():size() > 0) then return "NO_UPPER", { x = c.x, y = c.y, z = c.z }, info end
        end
        if preview then
            c.sq = cell:getGridSquare(c.x, c.y, c.z)
        else
            c.sq = Place.square(c.x, c.y, c.z)
            if not c.sq then return "NOT_LOADED", { x = c.x, y = c.y, z = c.z }, info end
        end
    end
    -- 回填照拆除查安全屋（Basement.fillPre 逐格用 "dismantle" 查過，不看 WhereCanBuild）
    for _, c in ipairs(name ~= Entry.DIG_FILL and cells or {}) do
        local sh = safehouseCode(player, c, preview)
        if sh then return sh, { x = c.x, y = c.y, z = c.z }, info end
    end
    -- 面向 N／W 的窗簾掛在南邊、東邊那格的窗框上（Place 的 curtainOk）：窗框那格也要能蓋
    if entry.kind == "curtain" then
        local f = spr:getProperties():get("Facing")
        local dx, dy = f == "W" and 1 or 0, f == "N" and 1 or 0
        if dx + dy > 0 then
            local c = cells[1]
            local fc = { x = c.x + dx, y = c.y + dy, z = c.z }
            fc.sq = cell:getGridSquare(fc.x, fc.y, fc.z)
            local sh = safehouseCode(player, fc, preview)
            if sh then return sh, { x = fc.x, y = fc.y, z = fc.z }, info end
        end
    end
    -- 原地替換：只換單格的（多格、樓梯拆的時候會動到別片）。地板一格只有一片，一律換；其他只在舊的那件擋住新的時才換
    -- （不帶 replacing 的 Place.check 放不下），放得下就照舊同格共存（不同朝向的掛件、同格的屋頂片、桌上的東西）
    local Dismantle = MinidoracatBuilder.Dismantle
    local old, oldKind
    if not overlap and #cells == 1 and entry.kind ~= "stairs" and entry.kind ~= "dig" and cells[1].sq and Dismantle then
        local c = cells[1]
        old, oldKind = Dismantle.replaceable(c.sq, entry.kind, c.spr)
        if old and entry.kind ~= "floor" then
            -- 後兩個參數明寫：Kahlua 少傳的參數不保證是 nil（家族 pitfalls「少傳的參數」）
            local ok, fits = pcall(Place.check, entry.kind, c.spr, c.sq, player, c.role, planned, nil, false)
            if ok and fits then old, oldKind = nil, nil end
        end
        if old then
            local plan = Dismantle.plan(old, oldKind)
            local why = Dismantle.blocked(oldKind, plan)
            if why then return why, { x = c.x, y = c.y, z = c.z }, info end
            local had, estimated
            if preview then had, estimated = Dismantle.estimateRefund(old, oldKind) else had = Place.refundOf(old) end
            info.replace = { obj = old, kind = oldKind, plan = plan, had = had, estimated = estimated }
        end
    end
    for j, c in ipairs(cells) do
        if c.sq then
            local ok, fine, yoff, over = pcall(Place.check, entry.kind, c.spr, c.sq, player, c.role, planned, old, overlap)
            if not ok then
                print(LOG .. "check failed e=" .. name .. ": " .. tostring(fine))
                return "INTERNAL", nil, info
            end
            if not fine then return yoff or "BLOCKED", { x = c.x, y = c.y, z = c.z }, info end
            if needTop and over ~= true then return "NO_SURFACE", { x = c.x, y = c.y, z = c.z }, info end
            -- 引擎一格只記 8 種檯面高度，第 9 種加進去會丟例外（Place.surfaceFull）；照疊到頂說。原地替換的舊件照算（先蓋新的）
            if Place.surfaceFull(c.sq, c.spr, yoff) then return "STACK_FULL", { x = c.x, y = c.y, z = c.z }, info end
            -- 換地板是先拆舊的再放新的（Place.clearFloor），兩個封包之間那格沒有地板：正下方那一層有格子時（樓上的樓板、
            -- 地下室正上方的一樓地板），站在上面的人會掉下去受傷。格上有人、殭屍或動物回 OCCUPIED
            if entry.kind == "floor" and c.sq:getFloor() and cell:getGridSquare(c.x, c.y, c.z - 1)
                and Check.occupied(c.sq, walk and not Materials.cheat(player) and player or nil) then
                return "OCCUPIED", { x = c.x, y = c.y, z = c.z }, info
            end
            -- 這一格施工會連著拆掉的那件（原版的地板藏匿處、樓梯清掉的帶容器植物）裡還有東西：拆了東西就沒了，先清空
            -- （同替換的 NOT_EMPTY）
            local clears = Place.clearsAt(entry.kind, c.role, c.sq)
            if clears and Place.losesItems(c.sq, clears) then
                return "NOT_EMPTY", { x = c.x, y = c.y, z = c.z }, info
            end
            c.yoff, c.over = yoff, over == true or nil
            for k2 = j + 1, #cells do -- 多格之間不能隔著牆（ISMoveableSpriteProps.lua:1616-1716 的 isWallBetweenParts）
                local o = cells[k2]
                if o.sq and o.z == c.z and math.abs(o.x - c.x) + math.abs(o.y - c.y) == 1 and c.sq:isSomethingTo(o.sq) then
                    return "BLOCKED", { x = o.x, y = o.y, z = o.z }, info
                end
            end
        elseif (entry.kind == "roof" and not Place.roofAt(c.x, c.y, c.z, planned))
            or (entry.kind == "floor" and not Place.floorAt(c.x, c.y, c.z, planned))
            or (Entry.EDGE[entry.kind] and not Place.edgeHeldAt(entry.kind, c.spr, c.x, c.y, c.z))
            or Rules.onFloor(entry.kind, c.spr)
            or (c.z ~= 0 and not Place.emptyOk(entry.kind, c.spr, c.role)
                and not Place.trimSide(entry.kind, c.spr, c.x, c.y, c.z)) then
            -- 預覽：上一層的格子常常還沒建，屋頂、地板與格邊的東西（牆、框、柵欄、門窗）照座標查撐不撐得住；
            -- 地面覆蓋（半格這類）要掛在那格的地板上，沒有格子就沒有地板（伺服器補了格子照樣走上面那段，回同一個 BLOCKED）；
            -- 其他要地板的種類（掛件、牆上物件、家具…，Place.emptyOk）伺服器補出的空格子上也放不下，貼得到牆的裝飾例外
            return "BLOCKED", { x = c.x, y = c.y, z = c.z }, info
        elseif needTop then
            -- 格子還不存在就沒有檯面（照圖蓋要等檯面的片，同上面有格子時的 NO_SURFACE）
            return "NO_SURFACE", { x = c.x, y = c.y, z = c.z }, info
        end
    end
    -- 預覽照摘要讀技能等級（記下讀過的技能）：之後只升技能、背包沒變，Materials.same 才看得出來
    local perk, level, have, enough
    local sk = memo and memo.skill[spr]
    if sk then
        perk, level, have, enough = sk[1], sk[2], sk[3], sk[4]
    else
        perk, level, have, enough = Check.skill(player, entry.kind, spr,
            preview and opts.summary and opts.summary.levels or nil, entry.name)
        if memo then memo.skill[spr] = { perk, level, have, enough } end
    end
    if perk and not enough then return "SKILL", { perk = perk, level = level, have = have }, info end
    -- 單格的成本一次拖曳只算一次（多格的整組可能被修剪，照算）；costs、total 被這次拖曳的格子共用，下游只讀
    local one = memo and #sprites == 1 and sprites[1]
    local cc = one and memo.cost[one]
    local costs, total
    if cc then
        costs, total = cc[1], cc[2]
    else
        costs = Policy.costs(entry.kind, sprites, setting("CostMultiplier", 1), spr, entry.name)
        total = Cost.sum(costs)
        if one then memo.cost[one] = { costs, total } end
    end
    for j, c in ipairs(cells) do c.cost = costs[j] end
    info.costs, info.total = costs, total
    local need = total
    if info.replace and info.replace.had then
        info.pay, info.back = Check.net(total.items, info.replace.had)
        local tools = Cost.sum({ total, { items = {}, tools = Dismantle.tools(oldKind, info.replace.plan) } }).tools
        need = { items = info.pay, tools = tools, uses = total.uses, strict = total.strict } -- 耗材不在舊的退料表裡：照付
        info.need = need
    end
    local S = preview and opts.summary
    if S and not S.cheat then
        local missing, tools = Materials.short(S, need)
        if missing or tools then
            return missing and "NO_MATERIAL" or "NO_TOOL", { need = missing, tools = tools }, info
        end
    end
    return nil, nil, info
end

-- 原地替換的差額：need＝新的要付的、had＝舊的退料表（值可能是字串：伺服器寫的 buildMaterials 是字串）。
-- 回 pay（新的比舊的多、要補的）, back（舊的比新的多、照拆除退 1..v 的），都是 { [fullType] = 數量 }。
-- 兩端共用：游標寫字、Server.complete 扣料與退料
function Check.net(need, had)
    local pay, back = {}, {}
    for ft, n in pairs(need) do
        local v = n - (tonumber(had[ft]) or 0)
        if v > 0 then pay[ft] = v end
    end
    for ft, h in pairs(had) do
        local v = (tonumber(h) or 0) - (need[ft] or 0)
        if v > 0 then back[ft] = v end
    end
    return pay, back
end

-- 目錄變暗、「只看能蓋的」用：材料、工具、耗材，以及硬核技能（使用者 2026-11-02：技能不夠也算不能蓋）。朝向 0、
-- 全部格子。S＝Materials.summary 的結果；multiplier 省略時用沙盒 CostMultiplier。回 missing, tools, total, skill
-- （missing、tools 同 Materials.short；skill＝技能不夠時 { perk, level, have }；建造作弊時都夠，樹除外：作弊時不能種，回 total nil）。
-- 項目解析不了（不存在、不能蓋、被管理員關掉）回 nil, nil, nil：total 是 nil 就是不能蓋，不是夠料。
-- 選用尾參 entry＝呼叫端已解好的 Entry.resolve(name)（省一次解析）；need＝呼叫端留著的需求記錄：同一份設定下和玩家無關的
-- 部分（total、技能門檻 perk／level、tree），空表進來就算好填上，有 total 就照它判、不再解析與算成本（設定變了由呼叫端丟掉）
local NO_LEVELS = {}
function Check.affordable(S, name, ...)
    local multiplier, entry, need = ...
    if not (need and need.total) then
        entry = entry or Entry.resolve(name)
        if not entry then return nil, nil, nil end
        local sprites = {}
        for j, o in ipairs(Entry.cells(entry.spr)) do sprites[j] = o[4] end
        local total = Cost.sum(Policy.costs(entry.kind, sprites, multiplier or setting("CostMultiplier", 1), entry.spr, entry.name))
        local perk, level = Check.skill(nil, entry.kind, entry.spr, NO_LEVELS, entry.name) -- 只拿門檻
        need = need or {}
        need.perk, need.level, need.tree, need.total = perk, level, entry.kind == "tree", total
    end
    local total = need.total
    if S.cheat then
        if need.tree then return nil, nil, nil end -- Check.item 的 TREE_CHEAT
        return nil, nil, total
    end
    local missing, tools = Materials.short(S, total)
    local perk, level, skill = need.perk, need.level, nil
    if perk then -- 夠不夠同 Check.skill 後半
        local player = S.player
        local have = (S.levels and S.levels[perk]) or (player and player:getPerkLevel(Perks.FromString(perk))) or 0
        if not (have >= level or (player ~= nil and Materials.cheat(player))) then skill = { perk = perk, level = level, have = have } end
    end
    return missing, tools, total, skill
end

return Check
