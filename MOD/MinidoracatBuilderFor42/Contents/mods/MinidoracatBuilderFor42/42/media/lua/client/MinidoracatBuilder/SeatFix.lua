-- 坐車的人畫回座位（常駐、沒有選項）：車停在 z≠0（坡道上的平台、地下室）時，引擎畫車會把相機原點的樓層高度減掉
-- （ModelSlotRenderData.java:237-239），畫坐在車上的人卻沒減（:314-333 的 inVehicle 分支），人就被畫高（地下室是低）一層。
-- 只有座位設 showPassenger 的車畫得出車裡的人（IsoGameCharacter.java:6582-6587；原版車都沒設，KI5 系、Tesla 有）。
-- 這裡每 tick 把這種座位的偏移往下挪車所在的樓層數，疊在引擎當下的值上（上車時 outside、坐好 inside）：引擎與封包重設
-- 偏移（BaseVehicle.java:1684,2117,2224-2227,2537；VehicleEnterPacket、enterRSync）都在同一幀 OnTick 之前（GameWindow.java:286,363），
-- 繪製在之後（:691），重設的那一幀就補回。往下挪的量照車身姿態換算成車身座標（getWorldPos 的 z 只把原點除 2.44949，
-- :1886-1897），斜著時乘客的邏輯位置（getPassengerWorldPos，:1925-1940）x、y 也不變；setPassenger 不送封包（:1816-1829）。
-- 42.17～42.23.0-rc2 都是同一個寫法；官方修好後這裡會反向偏一層，所以只在驗過的版本作用（重驗步驟在知識庫）。
MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local S = B.SeatFix or {}
B.SeatFix = S

local LOG = "[MinidoracatBuilderFor42] "
local LEVEL = 3 * 0.8164967 -- 一層的高度（ModelSlotRenderData.java:239）
local MAX_MINOR = 23 -- 驗過的最新 42.x
-- shortcut: 遠端玩家在樓上或地下室剛上車，最多晚 250 ms 才修；有人回報再改成每 tick 全掃
local EVERY = 250 -- 多久重列一次坐在車上的遠端玩家（ms）
local SAME = 0.001 -- 讀回的偏移和上次寫的差這麼少＝沒人動過
local MOVE = 0.01 -- 該有的偏移和現在差超過這麼多才寫（車身姿態微動時不必每 tick 寫）

-- state：角色 → { v 車, seat, bx/by/bz 引擎給的偏移（含車模型偏移）, sx/sy/sz 寫完後的偏移, gen 最後處理的 tick }
local state, remote, at, gen = {}, {}, 0, 0
local L, W = Vector3f.new(), Vector3f.new()

local function near(dx, dy, dz, eps)
    return math.abs(dx) < eps and math.abs(dy) < eps and math.abs(dz) < eps
end

function S.verified()
    local v = getCore():getGameVersion()
    return v:getMajor() == 42 and v:getMinor() <= MAX_MINOR -- 下限由 mod.info 的 versionMin 擋
end

local function fix(p)
    local v = p:getVehicle()
    if not v then return end
    local st, z = state[p], v:getZ()
    if z == 0 and not st then return end
    local seat = v:getSeat(p)
    if seat < 0 or not v:showPassenger(seat) then return end -- 留著的狀態由 tick 尾清
    if st and (st.v ~= v or st.seat ~= seat) then st = nil end -- 換車或換座位：當下的值就是引擎給的
    if z == 0 and not st then return end
    v:getPassengerLocalPos(seat, L)
    local lx, ly, lz = L:x(), L:y(), L:z()
    local bx, by, bz = lx, ly, lz
    if st and near(lx - st.sx, ly - st.sy, lz - st.sz, SAME) then bx, by, bz = st.bx, st.by, st.bz end
    local wx, wy, wz = bx, by, bz
    if z ~= 0 then -- 世界往上在車身座標的分量（放平時是 0,1,0）乘上要往下挪的高度
        local d = z * LEVEL
        local o = v:getWorldPos(0, 0, 0, W):z()
        wx = bx - d * (v:getWorldPos(1, 0, 0, W):z() - o)
        wy = by - d * (v:getWorldPos(0, 1, 0, W):z() - o)
        wz = bz - d * (v:getWorldPos(0, 0, 1, W):z() - o)
    end
    if not near(wx - lx, wy - ly, wz - lz, MOVE) then
        local m = v:getScript():getModel():getOffset() -- getPassengerLocalPos 含車模型偏移，setPassenger 只收座位的
        W:set(wx - m:x(), wy - m:y(), wz - m:z())
        v:setPassenger(seat, p, W)
        lx, ly, lz = wx, wy, wz
    end
    if z == 0 then state[p] = nil return end
    st = st or {}
    state[p] = st
    st.v, st.seat, st.bx, st.by, st.bz, st.sx, st.sy, st.sz, st.gen = v, seat, bx, by, bz, lx, ly, lz, gen
end

function S.tick()
    if not S.on then return end
    gen = gen + 1
    for i = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(i)
        if p then fix(p) end
    end
    if isClient() then -- 單機的 getOnlinePlayers 每次新建空清單（LuaManager.java:4474-4479），不叫
        local now = getTimestampMs()
        if math.abs(now - at) >= EVERY then
            at = now
            remote = {}
            local list = getOnlinePlayers()
            for i = 0, list:size() - 1 do
                local p = list:get(i)
                if p:getVehicle() and not p:isLocalPlayer() then remote[#remote + 1] = p end
            end
        end
        for i = 1, #remote do fix(remote[i]) end
    end
    local gone
    for p, st in pairs(state) do
        if st.gen ~= gen then gone = gone or {} gone[#gone + 1] = p end
    end
    if gone then for i = 1, #gone do state[gone[i]] = nil end end
end

-- 還記著幾個在修的座位（測試看有沒有收乾淨）
function S.count()
    local n = 0
    for _ in pairs(state) do n = n + 1 end
    return n
end

S.on = S.verified()
if not S.on then
    local v = getCore():getGameVersion()
    print(LOG .. "seat fix off: game " .. v:getMajor() .. "." .. v:getMinor() .. " not verified (max 42." .. MAX_MINOR .. ")")
end

Events.OnTick.Add(S.tick)

return S
