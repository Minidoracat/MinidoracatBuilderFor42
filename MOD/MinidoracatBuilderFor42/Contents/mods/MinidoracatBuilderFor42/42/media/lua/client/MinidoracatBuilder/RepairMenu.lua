require "MinidoracatBuilder/Repair"
require "MinidoracatBuilder/Area"

local B = MinidoracatBuilder
local Repair, Client, Messages = B.Repair, B.Client, B.Messages
local Menu = {}
B.RepairMenu = Menu

local function title() return getText("IGUI_MBLD_Repair_Title") end

local function refusal(code, extra)
    if code == "CHANGED" then return getText("IGUI_MBLD_Repair_Changed") end
    if code == "NO_ROOM" then return getText("IGUI_MBLD_Refuse_NO_ROOM_One") end
    return Messages.refusal(code, extra)
end

local function price(cost)
    local items = {}
    for ft, n in pairs(cost.items) do items[ft] = n end
    for key, n in pairs(cost.uses) do items[B.Materials.USE .. key] = n end
    local need = Messages.items(items)
    local text = need == "" and getText("IGUI_MBLD_Detail_NoMaterials") or getText("IGUI_MBLD_Repair_Cost", need)
    if #cost.tools > 0 then text = text .. getText("IGUI_MBLD_Sep") .. Messages.tools(cost.tools) end
    return text
end

local function send(player, items)
    -- 確認期間消失的目標不再送，免得伺服器綁到同格新蓋的同款物件。
    local total, n = #items, 0
    for _, it in ipairs(items) do
        if Client.still(it) then n = n + 1; items[n] = it end
    end
    if n == 0 then return Messages.toast(player, refusal("CHANGED", nil), title()) end
    for i = n + 1, total do items[i] = nil end
    Client.repairMany(player, items, function(s)
        if s.refused and s.done == 0 then return end
        if total == 1 and s.skipped.PERM_DENIED then return end -- 安全屋自己通知
        local key = s.stopped and "IGUI_MBLD_Repair_Stopped" or "IGUI_MBLD_Repair_Result"
        local lines = { getText(key, tostring(s.done), tostring(total)) }
        local paid = s.paid and Messages.items(s.paid)
        if paid and paid ~= "" then lines[#lines + 1] = paid end
        if n < total then s.skipped.CHANGED = (s.skipped.CHANGED or 0) + total - n end
        for code, count in pairs(s.skipped) do
            if count == 1 then
                lines[#lines + 1] = refusal(code, s.reasons and s.reasons[code])
            else
                local why = code == "NO_MATERIAL" and getText("IGUI_MBLD_Repair_Missing")
                    or (Messages.UNBUILD_CODES[code] and Messages.unbuildShort(code) or refusal(code, nil))
                lines[#lines + 1] = getText("IGUI_MBLD_Area_Skipped", tostring(count), why)
            end
        end
        Messages.toast(player, table.concat(lines, getText("IGUI_MBLD_Sep")), title())
    end)
end

function Menu.one(player, it)
    send(player, { it })
end

local function item(o)
    local kind = Repair.kindOf(o)
    if kind then return B.Area.item({ obj = o, name = o:getSprite():getName(), kind = kind, route = "repair" }) end
end

-- 放開才掃一遍；拖曳中只畫範圍，不重跑拆除或材料檢查。
function Menu.collect(player, x1, y1, x2, y2, z)
    local cell, items = getCell(), {}
    for y = math.min(y1, y2), math.max(y1, y2) do
        for x = math.min(x1, x2), math.max(x1, x2) do
            local sq = cell:getGridSquare(x, y, z)
            local objects = sq and sq:getObjects()
            for i = 0, (objects and objects:size() or 0) - 1 do
                local it = item(objects:get(i))
                if it then items[#items + 1] = it end
            end
        end
    end
    return items
end

-- 同一種材料有些件要求全新、有些只要完整，不能把全新條件套到整批。
local function shortage(player, costs, total)
    local S = B.Materials.summary(player)
    local strict = total.strict
    total.strict = nil
    local missing, tools = B.Materials.short(S, total)
    for ft in pairs(strict) do
        local need = 0
        for _, c in ipairs(costs) do
            if c.strict and c.strict[ft] then need = need + c.items[ft] end
        end
        local lack = need - S.items[B.Materials.FULL .. ft]
        if lack > 0 then
            missing = missing or {}
            missing[ft] = math.max(missing[ft] or 0, lack)
        end
    end
    return missing, tools
end

function Menu.confirm(player, items)
    local max = B.Check.setting("MaxCellsPerDrag", 32)
    local queue, costs, reason, over, skipped = {}, {}, nil, false, 0
    for _, it in ipairs(items) do
        local code, extra, cost = Repair.check(player, it.obj, true)
        if code then
            skipped = skipped + 1
            reason = reason or refusal(code, extra)
        elseif #queue >= max then
            over = true
        else
            queue[#queue + 1], costs[#costs + 1] = it, cost
        end
    end
    if #queue == 0 then return Messages.toast(player, reason or refusal("CHANGED", nil), title()) end
    local UI = MinidoracatUI and MinidoracatUI.v1
    if not (UI and UI.Dialog and UI.CAPABILITIES and UI.CAPABILITIES.dialog) then
        return Messages.toast(player, getText("IGUI_MBLD_NeedFramework"), title())
    end
    local lines = { getText("IGUI_MBLD_Repair_Count", tostring(#queue), tostring(skipped)) }
    if reason then lines[#lines + 1] = reason end
    if over then lines[#lines + 1] = getText("IGUI_MBLD_Repair_Limit", tostring(max)) end
    if not B.Materials.cheat(player) then
        local total = B.Cost.sum(costs)
        lines[#lines + 1] = price(total)
        local missing, tools = shortage(player, costs, total)
        if missing or tools then
            lines[#lines + 1] = refusal(missing and "NO_MATERIAL" or "NO_TOOL", { need = missing, tools = tools })
        end
        lines[#lines + 1] = getText("IGUI_MBLD_Repair_Warning")
    end
    local mark = Client.mark(player)
    UI.Dialog.show({ title = title(), text = table.concat(lines, "\n"), confirmText = title(),
        cancelText = getText("UI_Cancel"), opaque = true, theme = UI.Theme.create({ variant = "dark" }),
        onResult = function(ok) if ok and not Client.stale(player, mark) then send(player, queue) end end })
end

function Menu.start(player)
    local function outline(x1, y1, x2, y2) return B.Area.outline(x1, y1, x2, y2, title()) end
    B.Cursor.startArea(player:getPlayerNum(), {
        preview = outline, outline = outline,
        release = function(x1, y1, x2, y2, z) Menu.confirm(player, Menu.collect(player, x1, y1, x2, y2, z)) end,
    })
end

function Menu.add(context, player, targets, others, canArea, cancel, highlight, tip)
    if B.Check.setting("ZombieProof", false) then return end
    local function add(t)
        local it = t.obj and not t.overlay and item(t.obj)
        if not it then return end
        local code, extra, cost = Repair.check(player, it.obj, true)
        local label = getText("IGUI_MBLD_Menu_Named", title(), B.Names.of(it.name, it.kind))
        local opt = context:addOption(label, player, Menu.one, it)
        highlight(opt, it, getCore():getGoodHighlitedColor())
        if code then
            opt.notAvailable = true
            tip(opt, refusal(code, extra))
        else
            local text = getText("IGUI_MBLD_Detail_Health", tostring(it.obj:getHealth()) .. "/" .. tostring(it.obj:getMaxHealth()))
            if not B.Materials.cheat(player) then
                text = text .. " <LINE> " .. price(cost)
                local plan, missing, tools = B.Materials.plan(player, cost)
                if not plan then
                    text = text .. " <LINE> " .. refusal(missing and "NO_MATERIAL" or "NO_TOOL", { need = missing, tools = tools })
                end
            end
            tip(opt, cancel and (text .. " <LINE> " .. cancel) or text)
        end
    end
    for _, t in ipairs(targets) do add(t) end
    for _, t in ipairs(others) do add(t) end
    if canArea then
        local opt = context:addOption(getText("IGUI_MBLD_Repair_Area"), player, Menu.start)
        if cancel then tip(opt, cancel) end
    end
end

return Menu
