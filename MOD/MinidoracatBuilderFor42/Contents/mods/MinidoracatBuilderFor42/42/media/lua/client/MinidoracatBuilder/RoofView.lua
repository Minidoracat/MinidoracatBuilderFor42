-- 屋頂顯示展開框：整合 ShowRoofs、ShowRoofsAlways 與 UpperRoofs（和選項頁同三個 ModOptions），點「屋頂顯示」鈕開關。
-- 框架沒有彈出選單元件且家族規定不用原版選單外觀（UI ARCHITECTURE.md:17），改做成小的 UI.Window。
-- 同時只開一個；RoofShow／Window／Messages／UpperRoofs 採晚綁定，避免提早載入 RoofShow 改變事件順序。
require "MinidoracatBuilder/Keys"

MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local RV = B.RoofView or {}
B.RoofView = RV
local Keys = B.Keys

local LOG = "[MinidoracatBuilderFor42] "
local PAD, GAP = 8, 6
RV.BIND = "MinidoracatBuilder_ShowRoofs"
RV.CAPS = { "window", "controls", "dropdown" }

local function opt(id)
    local o = B.Window and B.Window.options
    return o and o:getOption(id)
end

local function optBool(id)
    local t = opt(id)
    return t ~= nil and t:getValue() == true
end

local function optUpper()
    local t = opt("UpperRoofs")
    local v = t and t:getValue()
    if type(v) == "number" and math.floor(v) == v and v >= 1 and v <= 3 then return v end
    return 2
end

local function isSplit()
    return getNumActivePlayers ~= nil and getNumActivePlayers() > 1
end

local function wrap(UI, text, w, font)
    return UI.Text and UI.Text.wrap and UI.Text.wrap(text, w, font) or { text }
end

-- 切換鍵切的是「不拿工具也顯示」（RoofShow），按鍵提示放在那個勾選框，不放在開框的鈕上
local function applySplit(p, split)
    p.split = split
    p.cbAlways:setEnabled(not split)
    p.cbAlways:setTooltip(split and getText("IGUI_MBLD_RoofView_Split")
        or Keys.tip(getText("UI_MinidoracatBuilder_ShowRoofsAlways_tooltip"), RV.BIND))
end

function RV.tip()
    return getText("IGUI_MBLD_RoofView_Tip")
end

function RV.close()
    local p = RV.panel
    if p and p.win then p.win:close() end
end

local function placeWindow(win, pn, w, h, anchor)
    local sx = getPlayerScreenLeft and getPlayerScreenLeft(pn) or 0
    local sy = getPlayerScreenTop and getPlayerScreenTop(pn) or 0
    local sw = getPlayerScreenWidth and getPlayerScreenWidth(pn) or 1920
    local sh = getPlayerScreenHeight and getPlayerScreenHeight(pn) or 1080
    local x, y
    if anchor and anchor.getAbsoluteX and anchor.getAbsoluteY then
        x = anchor:getAbsoluteX()
        y = anchor:getAbsoluteY() + (anchor.height or 0) + 2
        if y + h > sy + sh then y = anchor:getAbsoluteY() - h - 2 end
    else
        x = sx + math.floor((sw - w) / 2)
        y = sy + math.floor((sh - h) / 2)
    end
    x = math.max(sx, math.min(x, sx + sw - w))
    y = math.max(sy, math.min(y, sy + sh - h))
    win:setX(x)
    win:setY(y)
end

local function anchorAlwaysOnTop(anchor)
    local el = anchor
    for _ = 1, 16 do
        if type(el) ~= "table" then break end
        if el.parent == nil then return el.alwaysOnTop == true end
        el = el.parent
    end
    return false
end

local function buildPanel(UI, theme, pn, anchor)
    local font = UIFont.Small
    local tm = getTextManager()
    local fh = tm:getFontHeight(font)
    local s = fh / 16
    local sx = getPlayerScreenLeft and getPlayerScreenLeft(pn) or 0
    local sw = getPlayerScreenWidth and getPlayerScreenWidth(pn) or 1920
    local sh = getPlayerScreenHeight and getPlayerScreenHeight(pn) or 1080

    local cbShow = UI.Checkbox.new({ x = PAD, y = 0, label = getText("UI_MinidoracatBuilder_ShowRoofs"),
        checked = optBool("ShowRoofs"), theme = theme, font = font,
        tooltip = getText("UI_MinidoracatBuilder_ShowRoofs_tooltip"),
        onChange = function(_, v) if B.RoofShow then B.RoofShow.set("ShowRoofs", v) end end })
    local cbAlways = UI.Checkbox.new({ x = PAD, y = 0, label = getText("UI_MinidoracatBuilder_ShowRoofsAlways"),
        checked = optBool("ShowRoofsAlways"), theme = theme, font = font,
        onChange = function(_, v) if B.RoofShow then B.RoofShow.set("ShowRoofsAlways", v) end end })
    local upperLabel = getText("UI_MinidoracatBuilder_UpperRoofs")
    local labW = tm:MeasureStringX(font, upperLabel)
    local ddOpts = {
        { id = 1, label = getText("UI_MinidoracatBuilder_UpperRoofs_Off") },
        { id = 2, label = getText("UI_MinidoracatBuilder_UpperRoofs_Ghost") },
        { id = 3, label = getText("UI_MinidoracatBuilder_UpperRoofs_Real") },
    }
    local ddW = 0
    for _, it in ipairs(ddOpts) do ddW = math.max(ddW, tm:MeasureStringX(font, it.label) + math.floor(40 * s)) end
    local w = math.max(math.floor(320 * s), cbShow.width + 2 * PAD, cbAlways.width + 2 * PAD,
        labW + GAP + ddW + 2 * PAD)
    w = math.min(sw - 20, w)
    local innerW = w - 2 * PAD

    -- anchor＝開這個小窗的鈕（開著時收掉它的提示；Window.refreshKeyTips 看它決定要不要設回）
    local self = { UI = UI, pn = pn, theme = theme, font = font, fh = fh, anchor = anchor,
        cbShow = cbShow, cbAlways = cbAlways, upperLabel = upperLabel }
    local win = UI.Window.new({ x = sx, y = 0, width = w, height = 100,
        title = getText("IGUI_MBLD_RoofView"), theme = theme, opaque = true,
        onClose = function(wnd)
            UI.Dropdown.close(wnd)
            if RV.panel == self then RV.panel = nil end
            if anchor and anchor.setTooltip then anchor:setTooltip(RV.tip()) end
            -- 框架 close 只隱藏，重開建新的：從 UIManager 移除（UIManager.RemoveElement）
            wnd:removeFromUIManager()
        end })
    win.onEscape = function()
        win:close()
        return true
    end
    self.win = win

    -- 底層畫標籤與說明，不攔截滑鼠免得吃掉關閉鈕與拖曳標題列
    local body = ISPanel:new(0, 0, w, 100)
    body.wantMouseEvents = false
    body:initialise()
    body.background = false
    body.render = function()
        local c = theme.colors
        if self.split and self.splitY and self.splitLines then
            local wc = c.warning or c.textMuted
            for i = 1, #self.splitLines do
                body:drawText(self.splitLines[i], PAD, self.splitY + (i - 1) * fh, wc.r, wc.g, wc.b, 1, font)
            end
        end
        body:drawText(self.upperLabel, PAD, self.upperY, c.text.r, c.text.g, c.text.b, 1, font)
        local mc = c.textMuted
        for i = 1, #self.noteLines do
            body:drawText(self.noteLines[i], PAD, self.noteY + (i - 1) * fh, mc.r, mc.g, mc.b, 1, font)
        end
    end
    win:addChild(body)
    self.body = body

    local y = win:contentTop() + GAP
    cbShow:setY(y)
    win:addChild(cbShow)
    y = y + cbShow.height + GAP

    cbAlways:setY(y)
    win:addChild(cbAlways)
    y = y + cbAlways.height + GAP

    local split = isSplit()
    self.splitLines = wrap(UI, getText("IGUI_MBLD_RoofView_Split"), innerW, font)
    if split then
        self.splitY = y
        y = y + #self.splitLines * fh + GAP
    end
    applySplit(self, split)

    local ddX, ddWidth
    if innerW - labW - GAP >= math.floor(140 * s) then
        ddX = PAD + labW + GAP
        ddWidth = innerW - labW - GAP
    else
        self.upperY = y
        y = y + fh + GAP
        ddX = PAD
        ddWidth = innerW
    end
    local ddUpper = UI.Dropdown.new({ x = ddX, y = y, width = ddWidth, options = ddOpts, selected = optUpper(),
        tooltip = getText("UI_MinidoracatBuilder_UpperRoofs_tooltip"), theme = theme, font = font,
        onChange = function(_, id) if B.RoofShow then B.RoofShow.set("UpperRoofs", id) end end })
    win:addChild(ddUpper)
    self.ddUpper = ddUpper
    if not self.upperY then self.upperY = y + math.floor((ddUpper.height - fh) / 2) end
    y = y + ddUpper.height + GAP

    self.noteLines = wrap(UI, getText("IGUI_MBLD_RoofView_Note"), innerW, font)
    self.noteY = y
    y = y + #self.noteLines * fh + PAD

    local h = math.min(sh - 20, y)
    win:setHeight(h)
    body:setHeight(h)
    placeWindow(win, pn, w, h, anchor)
    win:addToUIManager()
    -- 屋頂助手在小畫面（960x540）會設 alwaysOnTop：從它身上打開時同步置頂，避免展開框被壓在後面
    if anchorAlwaysOnTop(anchor) then
        win.alwaysOnTop = true
        win:setAlwaysOnTop(true)
    end
    win:setVisible(true)
    win:bringToTop()
    -- 展開時來源鈕的提示會蓋住第一個選項：開著時收掉，關窗（onClose）再設回
    if anchor and anchor.setTooltip then anchor:setTooltip(nil) end
    return self
end

function RV.open(pn, ...)
    local anchor = ...
    local W, Messages = B.Window, B.Messages
    local player = getSpecificPlayer and getSpecificPlayer(pn or 0)
    local UI = W and W.ui and W.ui(RV.CAPS)
    if UI == nil then
        if Messages and Messages.toast then
            Messages.toast(player, getText("IGUI_MBLD_NeedFramework"), getText("IGUI_MBLD_Title"))
        end
        return false
    end
    RV.close()
    local theme = UI.Theme.create({ variant = "dark" })
    local ok, p = pcall(buildPanel, UI, theme, pn or 0, anchor)
    if not ok then
        print(LOG .. "roof view panel build failed: " .. tostring(p))
        return false
    end
    RV.panel = p
    return true
end

function RV.toggle(pn, ...)
    if RV.panel then
        RV.close()
        return false
    end
    return RV.open(pn, ...)
end

-- 選項頁或切換鍵改動後呼叫：silent 重設三個元件與分割畫面停用狀態（不觸發 onChange、不重存檔）
function RV.refresh()
    local p = RV.panel
    if not p then return end
    p.cbShow:setChecked(optBool("ShowRoofs"), true)
    p.cbAlways:setChecked(optBool("ShowRoofsAlways"), true)
    p.ddUpper:setSelected(optUpper(), true)
    applySplit(p, isSplit())
end

-- 建一顆「屋頂顯示」鈕（標題、說明、點了開關展開框）。pn 可以是函式：點的時候才讀玩家編號
function RV.button(UI, theme, pn, ...)
    local opts = (...) or {}
    local btn
    btn = UI.Button.new({
        x = opts.x or 0,
        y = opts.y or 0,
        width = opts.width,
        height = opts.height,
        title = opts.title or getText("IGUI_MBLD_RoofView"),
        icon = opts.icon,
        style = opts.style,
        font = opts.font,
        theme = theme,
        tooltip = RV.tip(),
        onClick = function() RV.toggle((type(pn) == "function" and pn() or pn) or 0, btn) end,
    })
    return btn
end

return RV
