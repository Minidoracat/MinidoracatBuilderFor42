-- 按鍵文字與按鈕提示：從 MainOptions.keys / MainOptions.keyText 讀目前綁定的主鍵、替代鍵與修飾鍵（Shift/Ctrl/Alt），
-- 沒有 MainOptions 時退回 getCore():getKey / getAltKey（沒有修飾鍵）。不快取那張表：MainOptions.loadKeys 重跑會換新表。
-- 不用原版 MainOptions.getKeyPrefix（同時有兩個修飾鍵時只留後一個，MainOptions.lua:3666-3678）；
-- 也不用 getCore():getKeyBinding（Core.KeyBinding 沒在 LuaManager 曝光給 Lua）。
MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local Keys = B.Keys or {}
B.Keys = Keys

local function keyName(code)
    if type(code) ~= "number" or code <= 0 then return nil end
    local s = getKeyName and getKeyName(code)
    if type(s) ~= "string" or s == "" or s == "NONE" then return nil end
    return s
end

-- 依 bind 找綁定紀錄：key, altCode, shift, ctrl, alt
-- 玩家在選項頁改綁會就地更新 MainOptions.keyText（MainOptions.lua:3818-3821），套用存檔（:3701-3739）不會改寫 MainOptions.keys；
-- 按返回取消時跑 MainOptions.loadKeys 重建 MainOptions.keys 與 Core，不還原 keyText（:3686）。
-- 所以兩邊都有時，若 keyText 和 getCore():getKey 對不上而 keys 對得上，改用 keys；否則優先用 keyText。
local function find(bind)
    local core = getCore and getCore()
    local coreKey = core and core.getKey and core:getKey(bind)
    local MO = MainOptions
    if type(MO) == "table" then
        local kt, ks
        if type(MO.keyText) == "table" then
            for _, v in ipairs(MO.keyText) do
                if type(v) == "table" and not v.value and not v.isModBind and v.txt and v.txt.getName
                    and v.txt:getName() == bind then
                    kt = { key = tonumber(v.keyCode) or 0, altCode = tonumber(v.altCode) or 0,
                        shift = v.shift == true, ctrl = v.ctrl == true, alt = v.alt == true }
                    break
                end
            end
        end
        if type(MO.keys) == "table" then
            for _, v in ipairs(MO.keys) do
                if type(v) == "table" and v.value == bind then
                    ks = { key = tonumber(v.key) or 0, altCode = tonumber(v.altCode) or 0,
                        shift = v.shift == true, ctrl = v.ctrl == true, alt = v.alt == true }
                    break
                end
            end
        end
        if kt and ks then
            if coreKey ~= nil and kt.key ~= coreKey and ks.key == coreKey then
                return ks.key, ks.altCode, ks.shift, ks.ctrl, ks.alt
            end
            return kt.key, kt.altCode, kt.shift, kt.ctrl, kt.alt
        end
        if kt then return kt.key, kt.altCode, kt.shift, kt.ctrl, kt.alt end
        if ks then return ks.key, ks.altCode, ks.shift, ks.ctrl, ks.alt end
    end
    local key = tonumber(coreKey) or 0
    local altCode = tonumber(core and core.getAltKey and core:getAltKey(bind)) or 0
    return key, altCode, false, false, false
end

-- 修飾鍵套在主鍵與替代鍵兩個上（引擎判斷按下時兩個都要配修飾鍵，Core.java:2358-2408）；滑鼠鍵（代碼 10000 起）不套
local function formatKey(code, shift, ctrl, alt)
    local name = keyName(code)
    if not name or code >= 10000 then return name end
    local prefix = ""
    if ctrl then prefix = prefix .. "Ctrl+" end
    if alt then prefix = prefix .. "Alt+" end
    if shift then prefix = prefix .. "Shift+" end
    return prefix .. name
end

-- 回傳目前綁定的鍵名（例如 "Ctrl+Z"、"Ctrl+Z / Ctrl+F5"）；都沒綁時回傳 nil
function Keys.text(bind)
    if type(bind) ~= "string" or bind == "" then return nil end
    local key, altCode, shift, ctrl, alt = find(bind)
    local main = formatKey(key, shift, ctrl, alt)
    local altName = altCode ~= key and formatKey(altCode, shift, ctrl, alt) or nil
    if main and altName then return main .. " / " .. altName end
    return main or altName
end

-- 在用途提示後面加上目前綁定的按鍵（沒綁時提示可在按鍵設定指定）
function Keys.tip(tip, bind)
    local k = Keys.text(bind)
    local tag = k and getText("IGUI_MBLD_Key_Bound", k) or getText("IGUI_MBLD_Key_Unbound")
    if type(tip) == "string" and tip ~= "" then return tip .. " " .. tag end
    return tag
end

return Keys
