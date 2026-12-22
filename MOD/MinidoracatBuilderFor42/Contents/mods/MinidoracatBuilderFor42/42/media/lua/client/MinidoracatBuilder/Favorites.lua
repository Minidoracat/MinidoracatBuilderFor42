-- 最愛：存 MinidoracatBuilder/favorites.txt，一行一個項目 ID（sprite 名稱。建造配方項目是
-- recipe:＋配方全名，例 recipe:Base.RainCollector_Tarp，Recipes.lua），最後一行是 END。
-- 一個檔涵蓋所有伺服器：這個伺服器沒有的名稱照樣留在檔裡（換回有那個 MOD 的伺服器還在），
-- 只在視窗列出時略過（Window 的最愛分類逐項 Entry.resolve，解析不了的不列；配方項目照 Recipes.shown，這位玩家
-- 看不到的不列）。
-- getFileReader／getFileWriter 的路徑：42.22 相對 Zomboid/Lua，寫入時自動建資料夾（LuaManager.java:5910-5937,6687-6719）；
-- 42.23 起寫一律寫 Zomboid/mod_storage/minidoracatbuilderfor42/，讀時那裡沒有這個檔才讀舊的 Zomboid/Lua/
-- （ModStorage.java:175-189,217-233）。所以讀之前不能先建檔：新位置的空檔會遮住舊版存的最愛（readFile）。
-- 引擎會吞掉讀寫錯誤：檔案在卻打不開時 getFileReader 回 nil（和檔案不存在一樣），讀到一半出錯時 readLine 回 nil
-- （和讀完一樣，MethodCaller.java:34-42），寫入走 PrintWriter 不丟錯。所以讀要看到最後一行 END 才算完整，
-- 寫完要讀回來比對；沒讀完整就不寫，免得拿殘缺的清單蓋掉檔裡的最愛。
-- 新位置有檔時舊檔就被遮住：42.23 剛更新時舊版 MOD 先建了空檔，玩家那時加過最愛的，舊的就不見了。和「更新後自己移除過」
-- 從檔案分不出來，所以少了的在最愛分類問一次（lost、answer），回答過就在檔裡記一行 ASKED。
require "MinidoracatBuilder/Entry" -- parse 換挖一格舊代號要 Entry；Favorites 比 Entry 先載（字母序）時沒有它就丟錯
MinidoracatBuilder = MinidoracatBuilder or {}
local Favorites = MinidoracatBuilder.Favorites or {}
MinidoracatBuilder.Favorites = Favorites

local LOG = "[MinidoracatBuilderFor42] "
Favorites.FILE = "MinidoracatBuilder/favorites.txt"
Favorites.BACKUP = "MinidoracatBuilder/favorites-before-save.txt" -- 改最愛檔之前另存的一份（store、recover）
local KEPT = "#kept" -- 備份檔的第一行。沒有這行的不是這裡寫完整的，不拿來補
local END = "#end"
local ASKED = "#asked" -- 問過了，或舊檔的一個都沒少：不再問。parse 略過 # 開頭的，舊版 MOD 照樣讀得了
local MAX_NAME = 128 -- 同 Entry.sprite 的上限

-- 檔案內容 → list（{ n, 名稱… }，照檔案順序）、set（名稱 → true）。空行、前後空白、重複、過長、# 開頭的略過。
-- 最近用的（Recent.lua）也走這裡：1.5.x 存的挖一格舊代號（Entry.OLD_DIG_CELL）換成現在的 Entry.DIG_CELL。
-- 這兩個檔只收得到目錄與吸管選得到的項目，封頂（同一張圖）從來進不來，所以檔裡的舊代號一定是挖一格
function Favorites.parse(text)
    local list, set = { n = 0 }, {}
    local E = MinidoracatBuilder.Entry
    for line in (text or ""):gmatch("[^\r\n]+") do
        local name = line:match("^%s*(.-)%s*$")
        if name == E.OLD_DIG_CELL then name = E.DIG_CELL end
        if name ~= "" and #name <= MAX_NAME and name:sub(1, 1) ~= "#" and not set[name] then
            set[name] = true
            list.n = list.n + 1
            list[list.n] = name
        end
    end
    return list, set
end

-- 第二個參數（選用）：END 前面多寫的一行（ASKED）
function Favorites.serialize(list, ...)
    local mark = ...
    local lines = {}
    for i = 1, list.n do lines[i] = list[i] end
    if mark then lines[#lines + 1] = mark end
    lines[#lines + 1] = END
    return table.concat(lines, "\n") .. "\n"
end

Favorites.list, Favorites.set = { n = 0 }, {}
Favorites.lost = 0 -- 舊檔有、現在清單沒有的個數；大於 0 才問（Window 的最愛分類）
local loaded = false
local asked = false
local old = nil -- 還沒回答時留著舊檔的清單
local kept = nil -- 最愛檔現在的內容（store 另存的就是它）
local guard = false -- 這一場存最愛要先另存一份：有舊的沒回答、舊檔在卻讀不到、或上次的備份還在

-- Zomboid 資料夾底下的絕對路徑（/ 分隔）：getMyDocumentFolder＝Zomboid 資料夾（Core.java:1253）。拿不到回 nil
local function zomboidPath(file)
    if type(getMyDocumentFolder) ~= "function" then return nil end
    local ok, root = pcall(getMyDocumentFolder)
    if not (ok and root) then return nil end
    return root .. "/" .. file
end

-- 42.23 起這個 MOD 寫檔的位置：mod_storage/<modid 小寫>/（ZomboidFileSystem.java:906，ModStorage.java:69）
function Favorites.storagePath(file)
    return zomboidPath("mod_storage/minidoracatbuilderfor42/" .. file)
end

-- readLine 回幾個值：讀到檔尾回 1 個 nil；Java 讀到一半出錯（例如檔被關掉）被吞掉時回 0 個值，pcall 也照樣成功
-- （MethodCaller.java:34-43；42.22.2、42.23 RC4 實測，家族 pitfalls.md「正常 EOF」）。呼叫要直接當最後一個參數傳進來
local function oneValue(...)
    return select("#", ...) == 1, (...)
end

-- 讀得到的那份檔是 0 byte 嗎：另開位元組讀取（和 getFileReader 讀同一個檔，ModStorage.java:140-152），第一個 byte 是 -1（EOF）才算
local function zeroBytes(file)
    local st = getModStorage()
    local input = st and st:dataInput(file)
    if not input then return false end
    local ok, byte = pcall(function() return input:read() end)
    pcall(function() input:close() end)
    return ok and byte == -1
end

-- 整個檔（路徑同 getFileReader）讀成一行一個的陣列，不建檔。回 行, true；沒有這個檔回 {}, false；
-- 檔案在卻打不開、讀到一半出錯、或不是 0 byte 卻讀到 0 行，回 nil（不回讀到的前半，免得之後整份重寫時少了後半）。
-- cacheFileExists 要明確回 false 才算沒有檔：它丟錯被吞掉時回 nil，不能當成沒有檔去寫
-- （42.21 起都有，42.22 LuaManager.java:5568）。藍圖庫的 plans-used.txt 也用這個（PlanLibrary.loadUsed）
function Favorites.readFile(file)
    local reader = getFileReader(file, false)
    if not reader then
        if cacheFileExists(file) == false then return {}, false end
        return nil
    end
    local lines = {}
    while true do
        local got, line = oneValue(reader:readLine())
        if not got then
            pcall(function() reader:close() end)
            return nil
        end
        if line == nil then break end
        lines[#lines + 1] = line
    end
    reader:close()
    if #lines == 0 and not zeroBytes(file) then return nil end
    return lines, true
end

-- 第一次載入用（最愛、plans-used.txt）。1.14.0 在 42.23 讀之前先用附加模式開一次寫入，在新位置留下 0 byte 的檔，
-- 遮住 Zomboid/Lua 裡舊版存的檔。讀到 0 byte 的檔時刪新位置那份（ModStorage.java:158 只刪新位置）、
-- 再讀一次（落到舊檔）。刪不成時新位置本來就沒有檔才算空
-- （讀到的是舊版先建的空檔），不然回 nil：新位置的空檔還在，照空的寫會永遠遮住舊檔。
-- 刻意清空的檔是 "#end"，不是 0 byte，不會讓舊檔回來。寫完讀回比對只用 readFile：比對失敗時不能刪檔
function Favorites.readFirst(file)
    local lines, opened = Favorites.readFile(file)
    if not opened or #lines > 0 then return lines end
    if getModStorage():delete(file) == true then
        print(LOG .. "removed an empty " .. file .. " that hid the file saved before 42.23")
        return (Favorites.readFile(file))
    end
    local p = Favorites.storagePath(file)
    if not p or type(fileExists) ~= "function" then return nil end
    local ok, there = pcall(fileExists, p)
    if ok and there == false then return lines end
    return nil
end

-- 整份寫進 file，回 true＝寫進去了（讀回來和要寫的一樣）。開檔就清空，中途當掉會留下空的或半份
local function put(file, text)
    local ok = pcall(function()
        local writer = getFileWriter(file, true, false)
        if not writer then error("no writer") end
        writer:write(text)
        writer:close()
    end)
    local okRead, lines = pcall(Favorites.readFile, file)
    local saved = ok and okRead and lines ~= nil and table.concat(lines, "\n") .. "\n" == text
    if not saved then print(LOG .. "favorites save failed: " .. file .. " does not hold what was written") end
    return saved
end

-- 上次留下的備份（store）：最愛檔只寫到一半的用它補回去，補好或不必補就刪備份。沒有備份回 true；回 false＝補不回去，
-- 這次不能載入（readFirst 會刪掉 0 byte 的最愛檔改讀舊檔，之後一存，備份裡的就沒了）
local function recover()
    local back, there = Favorites.readFile(Favorites.BACKUP)
    if there == false then return true end
    guard = true
    local lines = back and Favorites.readFile(Favorites.FILE)
    if not lines then return false end
    if lines[#lines] == END then
        kept = table.concat(lines, "\n") .. "\n" -- 上次其實寫進去了，只是讀回時出錯
    elseif back[1] == KEPT and back[#back] == END then
        kept = table.concat(back, "\n", 2) .. "\n"
        if not put(Favorites.FILE, kept) then return false end
    end
    getModStorage():delete(Favorites.BACKUP)
    return true
end

-- 寫最愛檔，回 true＝寫進去了。guard 時先把檔裡現在的內容另存一份：寫到一半當掉，下次載入補回原樣、照樣再問，不會落到
-- 舊檔。寫好就刪備份，留著會在以後蓋掉更新的清單；沒刪成的話這一場每次都會重寫它，下次載入再刪。沒有舊檔的人不多寫這個檔
local function store(text)
    if guard then
        local ok, ready = pcall(recover) -- 上次沒寫成、只剩備份是完整的：先補回去，不能把它蓋掉
        if not (ok and ready and put(Favorites.BACKUP, KEPT .. "\n" .. kept)) then return false end
    end
    if not put(Favorites.FILE, text) then return false end
    kept = text
    if guard then getModStorage():delete(Favorites.BACKUP) end
    return true
end

-- 42.23 以前的檔（Zomboid/Lua）讀成行；沒有、是空的或讀不完整回 nil。自己讀會先讀到新位置那份，所以請 UI 框架的函式讀：引擎照
-- 最近的 MOD 函式決定位置（LuaManager.java:1339-1363），它的位置沒有同名檔，就落到舊檔。引擎沒說保證這樣，框架那支也是
-- 內部用的：讀不到而舊檔其實在，就不問、記一行 log，下次載入再試；玩家照指南自己貼回
local function readOld()
    local ok, Files = pcall(require, "MinidoracatUI/IniFiles")
    if ok and type(Files) == "table" and type(Files.read) == "function" then
        local okRead, lines = pcall(Files.read, Favorites.FILE)
        if okRead and lines and lines ~= Files.MISSING then
            if lines[#lines] == END then return lines end
            if #lines == 0 then return nil end
        end
    end
    local p = zomboidPath("Lua/" .. Favorites.FILE)
    if not p or type(fileExists) ~= "function" then return nil end
    local okThere, there = pcall(fileExists, p)
    if okThere and there == true then
        guard = true
        print(LOG .. "favorites saved before 42.23 could not be read: Zomboid/Lua/" .. Favorites.FILE)
    end
    return nil
end

local function countLost()
    local n = 0
    for i = 1, old and old.n or 0 do
        if not Favorites.set[old[i]] then n = n + 1 end
    end
    Favorites.lost = n
end

-- 空檔（第一次用）或最後一行是 END 才算讀完整；沒讀完整時不載入，下次再讀，也不准寫
function Favorites.load()
    guard = false
    local ok, lines = pcall(function() return recover() and Favorites.readFirst(Favorites.FILE) or nil end)
    loaded = ok and lines ~= nil and (#lines == 0 or lines[#lines] == END)
    asked, old, Favorites.lost = false, nil, 0
    if not loaded then
        print(LOG .. "favorites not loaded: the file could not be read completely")
        return
    end
    kept = table.concat(lines, "\n") .. "\n"
    Favorites.list, Favorites.set = Favorites.parse(kept)
    if #lines == 0 then return end -- 兩個位置都沒有檔
    for i = 1, #lines do
        if lines[i] == ASKED then asked = true end
    end
    if asked then return end
    local before = readOld()
    if not before then return end
    old = Favorites.parse(table.concat(before, "\n"))
    countLost()
    if Favorites.lost == 0 then
        asked, old = true, nil -- 不必問；下次存檔時順便記，不為了記這件事多寫一次檔
    else
        guard = true
    end
end

-- 回 true＝寫進檔案了
function Favorites.save()
    if not loaded then
        print(LOG .. "favorites not saved: the file could not be read")
        return false
    end
    local done = asked or old ~= nil and Favorites.lost == 0 -- 自己把舊的一個一個加齊了，也算回答過
    if not store(Favorites.serialize(Favorites.list, done and ASKED or nil)) then return false end
    if done then asked, old = true, nil end
    return true
end

-- 回答「要不要加回舊的」：加回＝舊的在前、現在的在後；不加＝清單照舊。寫好才算回答過，回 true；回 false＝沒寫成，
-- 清單不變、之後照樣問
function Favorites.answer(addBack)
    if not old then return false end
    local both = Favorites.serialize(Favorites.list)
    if addBack then both = Favorites.serialize(old) .. both end
    local list, set = Favorites.parse(both)
    if not store(Favorites.serialize(list, ASKED)) then return false end
    Favorites.list, Favorites.set, Favorites.lost = list, set, 0
    asked, old = true, nil
    return true
end

-- 第一次用到才讀檔（不在載入 Lua 時碰硬碟）
function Favorites.ensure()
    if not loaded then Favorites.load() end
end

function Favorites.has(name)
    return Favorites.set[name] == true
end

-- 加入或移除，馬上寫檔；回新的狀態（true＝現在是最愛）, 有沒有寫進檔案
function Favorites.toggle(name)
    local seen = Favorites.set[name]
    Favorites.ensure()
    -- 開窗時讀不到、現在才讀到，而且已經是玩家要的樣子：不能照讀到的反過來改
    if Favorites.set[name] ~= seen then return not seen, true end
    local list = Favorites.list
    if Favorites.set[name] then
        Favorites.set[name] = nil
        local out = { n = 0 }
        for i = 1, list.n do
            if list[i] ~= name then
                out.n = out.n + 1
                out[out.n] = list[i]
            end
        end
        Favorites.list = out
    else
        Favorites.set[name] = true
        list.n = list.n + 1
        list[list.n] = name
    end
    countLost()
    return Favorites.set[name] == true, Favorites.save()
end

return Favorites
