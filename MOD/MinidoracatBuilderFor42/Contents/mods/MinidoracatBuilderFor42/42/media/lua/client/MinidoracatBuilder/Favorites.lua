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
require "MinidoracatBuilder/Entry" -- parse 換挖一格舊代號要 Entry；Favorites 比 Entry 先載（字母序）時沒有它就丟錯
MinidoracatBuilder = MinidoracatBuilder or {}
local Favorites = MinidoracatBuilder.Favorites or {}
MinidoracatBuilder.Favorites = Favorites

local LOG = "[MinidoracatBuilderFor42] "
Favorites.FILE = "MinidoracatBuilder/favorites.txt"
local END = "#end"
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

function Favorites.serialize(list)
    local lines = {}
    for i = 1, list.n do lines[i] = list[i] end
    lines[#lines + 1] = END
    return table.concat(lines, "\n") .. "\n"
end

Favorites.list, Favorites.set = { n = 0 }, {}
local loaded = false

-- 42.23 起這個 MOD 寫檔的位置（絕對路徑，/ 分隔）：getMyDocumentFolder＝Zomboid 資料夾（Core.java:1253），
-- 底下 mod_storage/<modid 小寫>/（ZomboidFileSystem.java:906，ModStorage.java:69）。拿不到 Zomboid 資料夾回 nil
function Favorites.storagePath(file)
    if type(getMyDocumentFolder) ~= "function" then return nil end
    local ok, root = pcall(getMyDocumentFolder)
    if not (ok and root) then return nil end
    return root .. "/mod_storage/minidoracatbuilderfor42/" .. file
end

-- readLine 回幾個值：讀到檔尾回 1 個 nil；Java 讀到一半出錯（例如檔被關掉）被吞掉時回 0 個值，pcall 也照樣成功
-- （MethodCaller.java:34-43；42.22.2、42.23 RC4 實測，家族 pitfalls.md「正常 EOF」）。呼叫要直接當最後一個參數傳進來
local function oneValue(...)
    return select("#", ...) == 1, (...)
end

-- 整個檔（路徑同 getFileReader）讀成一行一個的陣列，不建檔。回 行, true；沒有這個檔回 {}, false；
-- 檔案在卻打不開、或讀到一半出錯回 nil（不回讀到的前半，免得之後整份重寫時少了後半）。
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
    return lines, true
end

-- 讀得到的那份檔是 0 byte 嗎：另開位元組讀取（和 getFileReader 讀同一個檔，ModStorage.java:140-152），
-- 第一個 byte 是 -1（EOF）才算。不靠 readLine 讀到 0 行判斷：檔不是空的卻讀到 0 行時（readFile 沒抓到的錯誤）不能刪
local function zeroBytes(st, file)
    local input = st:dataInput(file)
    if not input then return false end
    local ok, byte = pcall(function() return input:read() end)
    pcall(function() input:close() end)
    return ok and byte == -1
end

-- 第一次載入用（最愛、plans-used.txt）。1.14.0 在 42.23 讀之前先用附加模式開一次寫入，在新位置留下 0 byte 的檔，
-- 遮住 Zomboid/Lua 裡舊版存的檔。讀到 0 行時：真的是 0 byte 才刪新位置那份（ModStorage.java:158 只刪新位置）、
-- 再讀一次（落到舊檔）；不是 0 byte＝讀的時候出錯，回 nil（不載入、不准寫）。刪不成時新位置本來就沒有檔才算空
-- （讀到的是舊版先建的空檔），不然回 nil：新位置的空檔還在，照空的寫會永遠遮住舊檔。
-- 刻意清空的檔是 "#end"，不是 0 byte，不會讓舊檔回來。寫完讀回比對只用 readFile：比對失敗時不能刪檔
function Favorites.readFirst(file)
    local lines, opened = Favorites.readFile(file)
    if not opened or #lines > 0 or type(getModStorage) ~= "function" then return lines end
    local st = getModStorage()
    if not (st and zeroBytes(st, file)) then return nil end
    if st:delete(file) == true then
        print(LOG .. "removed an empty " .. file .. " that hid the file saved before 42.23")
        lines, opened = Favorites.readFile(file)
        if opened and #lines == 0 and not zeroBytes(st, file) then return nil end
        return lines
    end
    local p = Favorites.storagePath(file)
    if not p or type(fileExists) ~= "function" then return nil end
    local ok, there = pcall(fileExists, p)
    if ok and there == false then return lines end
    return nil
end

-- 空檔（第一次用）或最後一行是 END 才算讀完整；沒讀完整時不載入，下次再讀，也不准寫
function Favorites.load()
    local ok, lines = pcall(Favorites.readFirst, Favorites.FILE)
    loaded = ok and lines ~= nil and (#lines == 0 or lines[#lines] == END)
    if loaded then
        Favorites.list, Favorites.set = Favorites.parse(table.concat(lines, "\n"))
    else
        print(LOG .. "favorites not loaded: the file could not be read completely")
    end
end

-- 回 true＝寫進檔案了（讀回來和要寫的一樣）
function Favorites.save()
    if not loaded then
        print(LOG .. "favorites not saved: the file could not be read")
        return false
    end
    local text = Favorites.serialize(Favorites.list)
    local ok = pcall(function()
        local writer = getFileWriter(Favorites.FILE, true, false)
        if not writer then error("no writer") end
        writer:write(text)
        writer:close()
    end)
    local okRead, lines = pcall(Favorites.readFile, Favorites.FILE)
    local saved = ok and okRead and lines ~= nil and table.concat(lines, "\n") .. "\n" == text
    if not saved then print(LOG .. "favorites save failed: the file does not hold what was written") end
    return saved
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
    Favorites.ensure()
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
    return Favorites.set[name] == true, Favorites.save()
end

return Favorites
