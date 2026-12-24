-- 只修本工具蓋的牆類。原版拆解路線不影響修理資格。
require "MinidoracatBuilder/Check"

local B = MinidoracatBuilder
local Check, Entry = B.Check, B.Entry
local Repair = {}
B.Repair = Repair
local WALL = { wall = true, fence = true, post = true, windowFrame = true }

function Repair.kindOf(obj)
    if not obj or not obj:hasModData() or not instanceof(obj, "IsoThumpable") or obj:isFloor() then return nil end
    local id = obj:getModData().builderEntry
    local spr = id and obj:getSprite()
    if not spr or spr:getName() ~= id or obj:getName() ~= id or not obj:isDismantable() then return nil end
    local hp = obj:getHealth()
    if hp <= 0 or hp >= obj:getMaxHealth() or not obj:isThumpable() or B.Place.protected(obj)
        or Check.setting("ZombieProof", false) then return nil end
    local kind = B.Rules.classify(spr)
    if WALL[kind] then return kind end
    return nil
end

-- 預覽時還沒走過去。只讀物件的原上限；不重算舊牆耐久，不動退料表。
function Repair.check(player, obj, preview)
    local kind = Repair.kindOf(obj)
    local sq = kind and obj:getSquare()
    if not sq then return "CHANGED" end
    local spr = obj:getSprite()
    local grid = spr:getSpriteGrid()
    local anchor = grid and grid:getAnchorSprite() or spr
    local e, why = Entry.resolve(anchor:getName())
    if not e then return why end
    if B.Policy.locked(e, player) then return "ADMIN_ONLY" end
    local c = { sq = sq, x = sq:getX(), y = sq:getY(), z = sq:getZ() }
    if not preview then
        local code, extra = Check.near(player, { c }, B.Place.edgeSide(kind, spr, c.x, c.y, c.z) ~= nil, false)
        if code then return code, extra end
    end
    local code = Check.safehouse(player, c, preview, "build")
    if code then return code end
    local sprites = { spr }
    if grid then
        for i, cell in ipairs(Entry.cells(anchor)) do sprites[i] = cell[4] end
    end
    local each = B.Policy.costs(kind, sprites, Check.setting("CostMultiplier", 1), anchor, e.name)
    local cost = grid and B.Cost.sum(each) or each[1]
    local max = obj:getMaxHealth()
    local lost = max - obj:getHealth()
    -- 覆寫價記在第一片，修理按整組均攤。先乘再除，每件每項只進位一次。
    local total = max * #sprites
    for ft, n in pairs(cost.items) do cost.items[ft] = math.ceil(n * lost / total) end
    for key, n in pairs(cost.uses) do cost.uses[key] = math.ceil(n * lost / total) end
    return nil, nil, cost
end

return Repair
