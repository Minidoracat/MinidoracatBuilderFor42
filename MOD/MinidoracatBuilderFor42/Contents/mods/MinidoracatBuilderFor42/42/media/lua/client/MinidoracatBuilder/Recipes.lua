-- 建造配方項目（使用者 2026-11-09 在設計稿 https://share.onorca.dev/a/4dy0caYOlmPY 選 all、mix、kinds、tile）：建造視窗也列
-- 原版與 MOD 的建造配方，和圖塊放在同一個頁籤、分類與整套裡；選了開原版自己的游標，材料、技能、時間與拆除都照原版
-- （本 MOD 不加網路指令，放下以後全是原版建造的路）。
-- 清單和原版建造視窗同一份（BuildLogic:getAllBuildableRecipes，ISBuildPanel.lua:39-44），篩法也同原版：沒學過的
-- （BaseCraftingLogic.java:162-176）、OnAddToMenu 回 false 的（ISTiledIconPanel.lua:193-197）不列；另外不列管理員關掉的種類。
-- 項目 ID＝"recipe:"＋配方全名（例 recipe:Base.RainCollector_Tarp）；圖塊項目照舊是 sprite 名稱。
-- 主圖本工具目錄已經列了的（配方的地板）不另列配方版（使用者同日選 tile）；目錄列不列照當下的開關看（visible）。
require "MinidoracatBuilder/Rules"
require "MinidoracatBuilder/Entry"
require "MinidoracatBuilder/Messages"

MinidoracatBuilder = MinidoracatBuilder or {}
local Recipes = MinidoracatBuilder.Recipes or {}
MinidoracatBuilder.Recipes = Recipes
local Rules, Entry, Messages = MinidoracatBuilder.Rules, MinidoracatBuilder.Entry, MinidoracatBuilder.Messages

local LOG = "[MinidoracatBuilderFor42] "
Recipes.PREFIX = "recipe:"

-- Recipes.onEnd(playerNum)：Window 設定；本 MOD 開的配方游標離開時（右鍵、手把 B、換了別的游標）呼叫，換成本工具另一個
-- 游標時不呼叫（同 Cursor.onEnd）
Recipes.list = nil    -- { n, 項目… }：全部配方項目，第一次用到才掃，整場遊戲留著
Recipes.byId = {}     -- 項目 ID → 項目
Recipes.bySprite = {} -- 配方的每一張圖 → 項目（吸管、右鍵挑圖塊、搜完整圖塊名）
local alternatives = {} -- 只替共用同一張圖的配方保留其他候選，依玩家可見性決定用哪一個
Recipes.gen = 0       -- 掃過幾次（Window 照它重排）

-- 每個 Java 容器清單都照原版建造視窗拿（背包、袋子、旁邊的容器與地上；ISBuildPanel.lua:214-221）。介面還沒建好時回 nil
local function containersOf(player)
    local ok, c = pcall(ISInventoryPaneContextMenu.getContainers, player)
    return ok and c or nil
end

-- 新的 BuildLogic：先跑一次 getAllBuildableRecipes，getWallCoveringParams 要查它填的表（BuildLogic.java:90-97,153-174，
-- 沒跑會 NPE）。原版視窗切過「手動選材料」的玩家，新 logic 會照那個模式、不自己填材料（BuildLogic.java:41-56）；
-- 本 MOD 沒有手動選的介面，一律自動
local function newLogic(player)
    local L = BuildLogic.new(player, nil, nil)
    L:getAllBuildableRecipes()
    L:setManualSelectInputs(false)
    return L
end

local function upperFirst(s)
    return s:sub(1, 1):upper() .. s:sub(2)
end

-- 原版建造視窗的分頁名（ISWidgetRecipeCategories.lua:100）；沒有譯名照原字
function Recipes.categoryLabel(cat)
    return getTextOrNull("IGUI_CraftingCategories_" .. upperFirst(cat)) or cat
end

local function sourceName(src)
    if src == "vanilla" then return getText("IGUI_MBLD_Source_Vanilla") end
    local info = getModInfoByID and getModInfoByID(src)
    return info and info:getName() or src
end

-- 放在哪個種類的頁籤：牆面油漆、壁紙、灰泥沒有主圖，放牆面疊圖；其他照主圖的屬性（Rules.recipeKind；車庫門歸門）。
-- 分不出種類的（集雨桶、鍛造爐這類）放家具
local function kindOf(spr, cover)
    if cover then return "wallOverlay" end
    local kind = spr and Rules.recipeKind(spr)
    return kind and Entry.BUILDABLE[kind] and kind or "furniture"
end

-- 一個配方 → 項目，或 nil（不列）。info＝它的圖塊設定（SpriteConfigManager.ObjectInfo），牆面油漆這類沒有
local function rowOf(L, cr, info, bySprite)
    local names, main, cover
    if info then
        names = info:getScript():getAllTileNames()
        main = names:size() > 0 and names:get(0) or nil
    else
        -- 沒有圖塊設定：牆面油漆、壁紙、灰泥開原版的油漆和壁紙游標（ISBuildPanel.lua:341-350）；都不是的原版視窗也開不了
        L:setRecipe(cr)
        cover = L:getWallCoveringParams() ~= nil
        if not cover then return nil end
    end
    local spr = main and Entry.sprite(main)
    -- 來源照配方所在的 entity 認（同名）：配方自己的 getModID 是整批腳本解析完才填的，回的是最後載入那個腳本檔的 MOD
    -- （CraftRecipeComponentScript.java:54-56、ScriptManager.java:1534,1633-1635），裝了帶腳本的 MOD 後每個配方都算成它
    local owner = getScriptManager():getGameEntityScript(cr:getScriptObjectFullType())
    local src = owner and owner:getModID() or cr:getModID()
    src = (src == nil or src == "pz-vanilla") and "vanilla" or src
    local name, cat = cr:getTranslationName() or cr:getName(), cr:getCategory()
    local ts = main and main:match("^(.*)_%d+$") or nil
    -- tileset、圖塊組照主圖（整套、分類用；圖塊組同 Index.addSetKey 的算法）
    local r = { id = Recipes.PREFIX .. cr:getScriptObjectFullType(), recipe = cr, info = info, cover = cover == true,
        sprite = main, tileset = ts, family = ts and (ts:match("^(.-)_%d+$") or ts) or nil, kind = kindOf(spr, cover),
        category = cat, source = src, name = name, learn = cr:needToBeLearn(), onAdd = cr:getOnAddToMenu(),
        tile = spr and Rules.classify(spr) and main or nil } -- 主圖本工具也分得出種類（沒帶 EntityScript）：目錄列它時只列圖塊
    -- 搜尋鍵（小寫）：顯示名｜原名｜原版分類｜來源
    r.key = string.lower(name .. "|" .. cr:getName() .. "|" .. Recipes.categoryLabel(cat) .. "|" .. sourceName(src))
    -- 主圖分得出種類的配方多半藏著（visible）：別蓋掉同一張圖另一個配方的對照（例 Neat Building 門框與原版門框共用的牆圖）
    for j = 0, names and names:size() - 1 or -1 do
        local n = names:get(j)
        local prev = bySprite[n]
        if not prev then
            bySprite[n] = r
        elseif prev ~= r then
            local more = alternatives[n] or {}
            alternatives[n] = more
            if r.tile then
                if more[#more] ~= r then more[#more + 1] = r end
            else
                more[#more + 1], bySprite[n] = prev, r
            end
        end
    end
    return r
end

-- 掃一次全部建造配方。player 只給 BuildLogic 建構子用（讀它的 modData）
function Recipes.scan(player)
    Rules.ensure()
    local L = newLogic(player)
    -- 配方 → 圖塊設定：照原版視窗取的同一個元件（ObjectInfo.getRecipe 和 getAllBuildableRecipes 都取第一個 CraftRecipe 元件）
    local infos, infoOf = SpriteConfigManager.GetObjectInfoList(), {}
    for i = 0, infos:size() - 1 do
        local info = infos:get(i)
        local c = info:getRecipe()
        local cr = c and c:getCraftRecipe()
        if cr then infoOf[cr] = info end
    end
    local list, byId, bySprite = { n = 0 }, {}, {}
    alternatives = {}
    local all = L:getAllBuildableRecipes()
    for i = 0, all:size() - 1 do
        local cr = all:get(i)
        -- 哪個 MOD 的配方資料讓這裡丟錯就跳過那一個，不讓整份清單出不來
        local ok, r = pcall(rowOf, L, cr, infoOf[cr], bySprite)
        if not ok then
            print(LOG .. "recipe skipped: " .. tostring(r))
        elseif r and not byId[r.id] then
            list.n = list.n + 1
            list[list.n] = r
            byId[r.id] = r
        end
    end
    if Recipes.sorter then Recipes.sorter(list) end -- Window 給的合併排序（照 key，就是顯示名）
    Recipes.list, Recipes.byId, Recipes.bySprite = list, byId, bySprite
    Recipes.gen = Recipes.gen + 1
    print(LOG .. "recipes: " .. list.n .. " listed of " .. all:size() .. " buildable")
end

-- 全部配方項目；還沒掃就先掃（要有玩家：分割畫面時第一個在的）
function Recipes.all()
    if not Recipes.list then
        for pn = 0, 3 do
            local player = getSpecificPlayer(pn)
            if player then
                Recipes.scan(player)
                return Recipes.list
            end
        end
        return { n = 0 }
    end
    return Recipes.list
end

-- 配方項目；不是 recipe: 開頭的（圖塊項目）回 nil、不觸發掃描
function Recipes.get(id)
    if type(id) ~= "string" or id:find(Recipes.PREFIX, 1, true) ~= 1 then return nil end
    Recipes.all()
    return Recipes.byId[id]
end

-- 主圖或代表圖（樓梯底片等）可蓋時只列圖塊。單張與種類停用仍要擋，來源／圖塊組停用則照原版列配方。
local function visible(player, r, s, digest)
    if not Entry.kindOn(r.kind, s) then return false end
    if r.tile then
        if r.tileDigest ~= digest then
            local code, _, alt = Entry.why(r.tile)
            local tile = (not code or alt) and Entry.sprite(alt or r.tile)
            r.hideRecipe = code == "DISABLED_ITEM" or code == "DISABLED_KIND" or (tile and not tile:hasNoTextures())
            r.tileDigest = digest
        end
        if r.hideRecipe then return false end
    end
    local cr = r.recipe
    if r.learn and not CraftRecipeManager.hasPlayerLearnedRecipe(cr, player) then return false end
    if r.onAdd and not callLuaBool(r.onAdd, { player = player, recipe = cr }) then return false end
    return true
end

local EMPTY = { list = { n = 0 }, set = {}, sig = "" }
local shownBy = {} -- playerNum → { player, digest, gen, list, set, sig }

local function compute(player)
    local all, s, digest = Recipes.all(), Entry.settings(), Entry.digest()
    local list, set, h, v = { n = 0 }, {}, 0, 0
    for i = 1, all.n do
        local r = all[i]
        local ok, yes = pcall(visible, player, r, s, digest)
        if ok and yes then
            list.n = list.n + 1
            list[list.n] = r
            set[r.id] = r
            h = (h * 31 + i) % 2147483647
            -- 技能與學過夠不夠：升級、學會時會變，Recipes.refresh 比它決定要不要清原版的快取
            local okV, valid = pcall(CraftRecipeManager.isValidRecipeForCharacter, r.recipe, player, nil, nil)
            if okV and valid then v = (v * 31 + i) % 2147483647 end
        end
    end
    return { player = player, digest = digest, gen = Recipes.gen, list = list, set = set, sig = list.n .. ":" .. h,
        valid = v }
end

-- 這位玩家看得到的配方項目：{ list = { n, 項目… }（照 Recipes.list 的順序）, set（ID → 項目）, sig（清單有沒有變） }。
-- 沙盒、玩家或掃描換了才重算；學會新配方、升級換階由 Recipes.refresh 每秒重算
function Recipes.shown(pn)
    local player = getSpecificPlayer(pn)
    if not player then return EMPTY end
    local c = shownBy[pn]
    if not c or c.player ~= player or c.gen ~= Recipes.gen or c.digest ~= Entry.digest() then
        c = compute(player)
        shownBy[pn] = c
    end
    return c
end

-- 這張圖屬於這位玩家看得到的配方：回那個項目
function Recipes.forSprite(pn, name)
    Recipes.all()
    local r = Recipes.bySprite[name]
    if not r then return nil end
    local shown = Recipes.shown(pn).set
    if shown[r.id] then return shown[r.id] end
    local more = alternatives[name]
    if more then
        local tile
        for i = #more, 1, -1 do
            local pick = shown[more[i].id]
            if pick and not pick.tile then return pick end
            tile = tile or pick
        end
        return tile
    end
    return nil
end

-- ===== 能不能蓋與詳情（視窗用）=====

-- 視窗用的 BuildLogic（每位玩家一個；不交給游標：詳情換配方時會 setRecipe，交給游標就會蓋錯）
local probes = {} -- playerNum → { player, L }
local function probeOf(pn, player)
    local p = probes[pn]
    if not p or p.player ~= player then
        p = { player = player, L = newLogic(player) }
        probes[pn] = p
        local c = containersOf(player)
        if c then p.L:setContainers(c) end
    end
    return p.L
end

-- 視窗每秒呼叫（照圖蓋有配方片時 PlanCheck 也呼叫）：換容器、重算看得到的清單。容器裡的東西變了，原版只留還選著、還在的
-- 那幾件（BaseCraftingLogic.java:587-624），新拿到的要 autoPopulateInputs 才填進去（同 sync；不然詳情選著同一個配方時
-- 「有」的數量停在舊的）。
-- 原版快取的 canPerform 也先查技能、學過與太暗（CraftRecipeData.canPerform），快取卻只在容器變了才重算：看得到的配方裡有哪個
-- 「技能、學過夠不夠」變了（升級、學會），或太暗與否變了（開燈、拿起手電筒），就 setRecipes 清快取（:574-578；probe 的
-- 完整清單本來就空，只清快取），也回有變，視窗才會清掉方格的缺料標示（W.pump）。建造作弊（isBuildCheat）切換也算：
-- 單機 debug 時材料摘要的 cheat 本來就是 true（ISBuildMenu.cheat），只靠摘要比對看不出它變了。
-- 回 這一次有沒有變, 清單的 sig, 變過幾次（呼叫的不只一個：「有變」只有先呼叫的拿得到，各自比次數才不會漏）
function Recipes.refresh(pn)
    local player = getSpecificPlayer(pn)
    if not player then return false, "" end
    local c = containersOf(player)
    local L = probeOf(pn, player)
    local changed = c ~= nil and L:setContainers(c) == true
    if changed then L:autoPopulateInputs() end
    local s = compute(player)
    shownBy[pn] = s
    local p = probes[pn]
    local key = s.valid .. (player:tooDarkToRead() and "d" or "") .. (player:isBuildCheat() and "c" or "")
    if p.valid ~= key then
        if p.valid ~= nil then L:setRecipes(ArrayList.new()) end
        p.valid, changed = key, true
    end
    if changed then p.gen = (p.gen or 0) + 1 end
    return changed, s.sig, p.gen or 0
end

-- 能不能蓋，同原版建造視窗的清單（ISRecipeScrollingListBox.lua:38-49）：回 技能與學過夠不夠, 材料與工具夠不夠。
-- 建造作弊照原版只認 isBuildCheat。第二個值讀原版的快取：容器變了、或 Recipes.refresh 看到技能、學過或太暗變了才重算
function Recipes.state(pn, r)
    local player = getSpecificPlayer(pn)
    if not player then return false, false end
    if player:isBuildCheat() then return true, true end
    local valid = CraftRecipeManager.isValidRecipeForCharacter(r.recipe, player, nil, nil)
    local info = probeOf(pn, player):getCachedRecipeInfo(r.recipe) -- 原版的物件池：當下讀完，不留著
    return valid, info:isCanPerform()
end

-- 學會了沒：不看沙盒「檢視未知配方」（它只管列不列；isValidRecipeForCharacter 也不看），同原版合成視窗標「沒學會」的判斷
-- （isRecipeKnown(recipe, true)，IsoGameCharacter.java:11858-11865）。沒學會的配方開著那個選項時照列，方格標缺、詳情寫原因
function Recipes.learned(pn, r)
    local player = getSpecificPlayer(pn)
    return not r.learn or player == nil or player:isRecipeKnown(r.recipe, true)
end

-- 太暗做不了：原版 canPerform 在太暗、配方又沒有 CanBeDoneInDark 標籤時不給做（CraftRecipeData.java:753-754；原版建造
-- 配方只有營火有），原版視窗的標題列寫「太暗」（ISWidgetTitleHeader.lua:196-199）。手上或身上有亮著的燈就不算暗
function Recipes.dark(pn, r)
    local player = getSpecificPlayer(pn)
    return player ~= nil and not r.recipe:canBeDoneInDark() and player:tooDarkToRead()
end

-- 詳情要畫的材料、工具（用完還在的）、技能。和原版建造視窗的材料欄同一套（ISWidgetInput.lua:177-207,483-545）：夠不夠照
-- isInputSatisfied、數量照 getInputCount／getIntAmount、名稱照已經找到的那件，沒有就照能用的第一種。只列物品：原版建造配方
-- 沒有液體、能量的輸入。回 { items = { 列… }, tools = { 列… }, skills = { 列… }, learned（Recipes.learned）, dark（Recipes.dark） }
function Recipes.needs(pn, r)
    local player = getSpecificPlayer(pn)
    local out = { items = {}, tools = {}, skills = {}, learned = true, dark = false }
    if not player then return out end
    local L, cr = probeOf(pn, player), r.recipe
    if L:getRecipe() ~= cr then L:setRecipe(cr) end
    local cheat = player:isBuildCheat()
    out.learned = cheat or Recipes.learned(pn, r)
    out.dark = not cheat and Recipes.dark(pn, r)
    local inputs = cr:getInputs()
    for i = 0, inputs:size() - 1 do
        local inp = inputs:get(i)
        if inp:getResourceType() == ResourceType.Item then
            local items = L:getSatisfiedInputItems(inp)
            if items:size() == 0 then items = inp:getPossibleInputItems() end
            local it = items:size() > 0 and items:get(0) or nil
            local into = inp:isKeep() and out.tools or out.items
            into[#into + 1] = { name = it and it:getDisplayName() or "?", tex = it and it:getNormalTexture() or nil,
                need = inp:getIntAmount(), have = L:getInputCount(inp), ok = cheat or L:isInputSatisfied(inp) }
        end
    end
    for i = 0, cr:getRequiredSkillCount() - 1 do
        local rs = cr:getRequiredSkill(i)
        local have = player:getPerkLevel(rs:getPerk())
        out.skills[#out.skills + 1] = { name = PerkFactory.getPerkName(rs:getPerk()), level = rs:getLevel(), have = have,
            ok = cheat or have >= rs:getLevel() }
    end
    return out
end

-- 縮圖：原版建造視窗同一張（CraftRecipe:getIconTexture，ISRecipeScrollingListBox.lua:196），沒有就用主圖
function Recipes.icon(r)
    local t = r.recipe:getIconTexture()
    if t == nil and r.sprite then
        t = getTexture(r.sprite)
        if t then t = t:splitIcon() end
    end
    return t
end

-- 佔地（寬, 深）與朝向數：第一個有的朝向（面 0..3＝北、西、南、東，SpriteConfigManager.java:50-63）；沒有圖塊設定的 1×1
function Recipes.size(r)
    local info, w, h, faces = r.info, 1, 1, 0
    for f = 0, 3 do
        local face = info and info:getFace(f)
        if face then
            if faces == 0 then w, h = face:getWidth(), face:getHeight() end
            faces = faces + 1
        end
    end
    return w, h, math.max(1, faces)
end

-- 成品沿用施工那件 IsoThumpable、也不改它耐久的 OnCreate（buildRecipeCode.lua 逐支讀過：只排物件順序、設可上灰泥、
-- 清格上雜物或補樓梯頂的地板）。其他的（windowGlass 換成 IsoWindow :542-551、composter、campfire、barrelOven、
-- butcheringHook、feedingTrough、barricade 這類，和別的 MOD 的回呼）成品不一定是它，不推算
local KEEPS_THUMPABLE = {
    ["BuildRecipeCode.fenceOrWall.OnCreate"] = true, -- :625-639
    ["BuildRecipeCode.fenceOrWallCanBePlastered.OnCreate"] = true, -- :641-644
    ["BuildRecipeCode.door.OnCreate"] = true, -- :646-658
    ["BuildRecipeCode.doorFrame.OnCreate"] = true, -- :660-662
    ["BuildRecipeCode.doorFrameCanBePlastered.OnCreate"] = true, -- :664-666
    ["BuildRecipeCode.windowFrame.OnCreate"] = true, -- :668-670
    ["BuildRecipeCode.windowFrameCanBePlastered.OnCreate"] = true, -- :672-674
    ["BuildRecipeCode.canBePlastered.OnCreate"] = true, -- :220-223
    ["BuildRecipeCode.floor.OnCreate"] = true, -- :372-437
    ["BuildRecipeCode.stairs.OnCreate"] = true, -- :225-342
}
-- 只算耐久、不推算成品圖的 OnCreate：Neat Building 的 NewWall 先跑原版 fenceOrWall.OnCreate，之後只換掉轉角格設定 id 是
-- WallNW／WallSE 的柱子，不改剛蓋那件的耐久（nb_buildrecipecode.lua NewWall.OnCreate；全檔只有 BigGate 呼叫 setHealth）
local HEALTH_ONLY = { ["NB_BuildRecipeCode.NewWall.OnCreate"] = true }

-- 自訂配方的耐久由作者回報：OnCreate 全名 → fn(CraftRecipe, 查看的角色)，
-- 回 正整數 hp, false／nil, true（打不壞）／nil（未知）。只供詳情顯示，不改物件、扣料或伺服器判定；不快取，每次照當下角色問
local providers = {}
local warned = {} -- 診斷鍵（OnCreate 名稱；登記的另加 "add "）→ 已寫幾次（同一個壞掉的提供者不洗 log）
Recipes.healthRevision = 0 -- 每多一筆新登記加一（Window 照它刷新開著的詳情）

local function warn(name, msg)
    local k = tostring(name)
    local n = warned[k] or 0
    if n >= 3 then return end
    warned[k] = n + 1
    print(LOG .. "recipe health " .. k .. ": " .. msg)
end

-- 登記一個 OnCreate 的耐久提供者 → boolean。名稱精確比對；同名同函式重登回 true、不加版次；內建、別的函式已登記、
-- 參數不對回 false，不覆寫
function Recipes.addHealth(onCreateName, fn)
    if type(onCreateName) ~= "string" or onCreateName == "" or type(fn) ~= "function" then
        warn("add " .. tostring(onCreateName), "rejected: needs (string, function)")
        return false
    end
    if KEEPS_THUMPABLE[onCreateName] or HEALTH_ONLY[onCreateName] then
        warn("add " .. onCreateName, "rejected: built-in")
        return false
    end
    local had = providers[onCreateName]
    if had then
        if had == fn then return true end
        warn("add " .. onCreateName, "rejected: another function already registered")
        return false
    end
    providers[onCreateName] = fn
    Recipes.healthRevision = Recipes.healthRevision + 1
    return true
end

-- 問提供者；出錯或回傳不合約定都當未知（nil），寫有限次診斷
local function provided(name, fn, playerNum, r)
    local ok, hp, proof = pcall(fn, r.recipe, getSpecificPlayer(playerNum))
    if not ok then
        warn(name, "provider failed: " .. tostring(hp))
    elseif hp == nil and proof == true then
        return nil, true
    elseif type(hp) == "number" and proof == false and hp >= 1 and hp < math.huge and hp == math.floor(hp) then
        return hp, false
    elseif hp ~= nil or proof ~= nil then
        warn(name, "invalid return: " .. tostring(hp) .. ", " .. tostring(proof))
    end
    return nil
end

-- 蓋好後的耐久 → hp, proof：hp＝同原版建好時寫的 maxHealth（ISBuildIsoEntity.lua:666-677），proof＝true 是打不壞
-- （只有提供者會回）。都 nil＝不顯示：OnCreate 有登記提供者時照它回（成品可能不是普通 thumpable，不看下面的腳本欄位）；
-- 其他的腳本寫 isThumpable=false（:904 → ISBuildUtil.lua:379 setIsThumpable）、isProp 的照家具放不走這段（:606-611），
-- 或 OnCreate（:749-752，SpriteConfigScript.getOnCreate 是腳本寫的函式全名）不在上表與 HEALTH_ONLY
function Recipes.health(playerNum, r)
    local sc = r.info and r.info:getScript()
    if not sc then return nil end
    local onCreate = sc:getOnCreate()
    local fn = onCreate and providers[onCreate]
    if fn then return provided(onCreate, fn, playerNum, r) end
    if sc:isProp() or not sc:getIsThumpable() then return nil end
    if onCreate and not (KEEPS_THUMPABLE[onCreate] or HEALTH_ONLY[onCreate]) then return nil end
    local m = getSandboxOptions():getOptionByName("ConstructionBonusPoints"):getValue()
    return math.max(sc:getHealth(), 0) + sc:getBonusHealth() * (({ 0.5, 0.7, 1, 1.3, 1.5 })[m] or 1)
        + r.recipe:getHighestRelevantSkillLevel(getSpecificPlayer(playerNum)) * sc:getSkillBaseHealth()
end

-- 蓋好後每一格的圖（第一個有的朝向，同 Recipes.size），詳情算容量用。成品不一定是這些圖時回 nil：OnCreate 不在上表
-- （例：堆肥箱建成 IsoCompost，容量另算）
function Recipes.sprites(r)
    local sc = r.info and r.info:getScript()
    if not sc then return nil end
    local onCreate = sc:getOnCreate()
    if onCreate and not KEEPS_THUMPABLE[onCreate] then return nil end
    for f = 0, 3 do
        local face = r.info:getFace(f)
        if face then
            local out = {}
            for z = 0, face:getzLayers() - 1 do
                for x = 0, face:getWidth() - 1 do
                    for y = 0, face:getHeight() - 1 do
                        local t = face:getTileInfo(x, y, z)
                        local spr = t and not t:isEmpty() and Entry.sprite(t:getSpriteName())
                        if spr then out[#out + 1] = spr end
                    end
                end
            end
            return out
        end
    end
    return nil
end

-- ===== 建造：開原版的游標 =====

local live = {} -- { { pn, cursor, L, player, sq, at }, … }：游標還在，或放完動作還在跑，或拖的一排還沒蓋完

-- 擋不擋放：同原版視窗建游標時（ISBuildPanel.lua:329-336）：材料、工具、技能或學過不夠、太暗，或動作還在跑。
-- row＝能拖一排的游標：動作在跑也不擋，再放一次取代還沒蓋的（同圖塊項目；Recipes.build）
local function blocked(L, player, ...)
    local row = ...
    return (not row and L:isCraftActionInProgress()) or not (L:canPerformCurrentRecipe() or player:isBuildCheat())
end

-- 規劃開著（PlanMode，晚綁定：在別的檔、可能還沒載入）：配方游標放下記進藍圖、不蓋
local function planning()
    local PM = MinidoracatBuilder.PlanMode
    return PM ~= nil and PM.planning ~= nil and PM.planning() == true
end

-- 游標擋不擋放（blockBuild）。規劃開著時材料、工具、技能、太暗都不擋，只照地形：原版 isValid 先看 blockBuild，再看
-- haveMaterial 裡的鎚子（noNeedHammer 為假就要有鎚子，ISBuildIsoEntity.lua:444-454、ISBuildingObject.lua:425-430），
-- 所以兩個一起換，關掉規劃時換回原本的。照圖蓋送的（runCells）不是玩家手上的游標，不經過這裡
local function gate(o, L, player)
    if o.mbldRun then return end
    local plan = planning()
    if o.mbldHammer == nil then o.mbldHammer = o.noNeedHammer == true end
    o.noNeedHammer = plan or o.mbldHammer
    o.blockBuild = not plan and blocked(L, player, o.mbldRow)
    o.mbldPlan = plan
end

-- 換容器：東西有變時同原版視窗重填材料（ISBuildPanel.lua:214-221；setContainers 只留還在的那幾件，
-- BaseCraftingLogic.java:587-624）。o＝游標還在時重算擋不擋（原版 onUpdateContainers → createBuildIsoEntity，
-- ISBuildPanel.lua:301-308）
local function sync(o, L, player)
    local c = containersOf(player)
    if c and L:setContainers(c) then L:autoPopulateInputs() end
    if o then gate(o, L, player) end
end

-- 走過去的路上換容器：單機的 create 照 logic 記的容器扣料，離起點旁的箱子超過 2.5 格就整個扣料失敗、什麼都不蓋
-- （BaseCraftingLogic.java:767-790）。原版視窗同法，玩家換格子就換（ISBuildPanel.lua:185-221）；站著不動時每秒一次，
-- 接得到拿起、放下的東西（原版靠背包頁 refreshBackpacks 標 drawDirty，ISInventoryPage.lua:1537-1539）。
-- 游標不在、動作也不在跑、也沒有拖的一排要接著蓋就不追（isPlayerDoingAction 是保險：走不到、佇列清掉時原版也會經
-- onActionComplete 清掉進行中，ISBuildingObject.lua:285-290、ISBuildAction.lua:192-197）
local advance, endRow -- 拖一排的下一格、一排結束（下面「拖一排」那段）
-- playerNum → 拖的一排還沒蓋完的：{ cursor, r, cells, i, placed, parts, action, doneAt, ok, checked, interrupted,
-- check／silent／onDone（照圖蓋送的，Recipes.runCells）, stuck（這一格走不過去或沒地方站的原因碼）, skipped（跳過幾格）,
-- codes＝{ [原因碼] = 幾格 }, skips＝{ [第幾格] = { code, x, y, z } }, walked（連著幾格真的走過去卻過不去）,
-- n（拖了幾格；cells 後面可能接著補蓋的，again） }
local rows = {}
local function follow()
    local R = MinidoracatBuilder.RoofShow if R then R.restore() end -- 動態掛的 OnTick 第一次排在 RoofShow 換上之後；下一格要驗格子
    local keep, t = {}, getTimestampMs()
    for _, a in ipairs(live) do
        local held = getCell():getDrag(a.pn) == a.cursor
        local row = rows[a.pn]
        local mine = row ~= nil and row.cursor == a.cursor
        -- 那個座位換了角色（死了重生、分割畫面換人）或角色死了：不再追，它拖的一排放掉，不替舊角色再送動作
        -- （死者 isPlayerDoingAction 回 false，ISTimedActionQueue.lua:269-275，不擋的話會被當成佇列空了）
        if getSpecificPlayer(a.pn) ~= a.player or a.player:isDead() then
            if mine then endRow(a.pn, row) end
        elseif held or mine or (a.L:isCraftActionInProgress() and ISTimedActionQueue.isPlayerDoingAction(a.player)) then
            keep[#keep + 1] = a
            local sq = a.player:getCurrentSquare()
            if (sq and sq ~= a.sq) or t < a.at or t - a.at >= 1000 then
                a.sq, a.at = sq or a.sq, t
                sync(held and a.cursor or nil, a.L, a.player)
            end
            if mine then advance(a.pn, row, t) end
        end
    end
    live = keep
    if #keep == 0 then Events.OnTick.Remove(follow) end
end

-- 動作跑完（蓋好、被打斷、被伺服器拒絕：ISBuildingObject.lua:291-303 → BuildLogic.stopCraftAction）：換容器、用掉的
-- 材料換成還在的、重算擋不擋，同原版視窗重建游標（ISBuildPanel.lua:310-336,414-422）。o＝游標（addEventListener 的 target）。
-- 游標關了但它拖的一排還在蓋時照做：下一格要照用掉以後的材料判斷（refresh 會 autoPopulateInputs，BaseCraftingLogic.java:630-645）
local function onStopCraft(o)
    local row = rows[o.player]
    if getCell():getDrag(o.player) ~= o and not (row and row.cursor == o) then return end
    local L, player = o.buildPanelLogic, o.character
    local c = containersOf(player)
    if c and L:setContainers(c) then L:autoPopulateInputs() end
    L:refresh()
    gate(o, L, player)
end

-- 動作開始前要拿在手上的工具，同原版視窗（ISBuildPanel.lua:223-244,323-326）：背包裡第一件能用的完整類型，沒有回 nil
local function toolOf(input, inv)
    if not input then return nil end
    local types = input:getPossibleInputItems()
    for i = 0, types:size() - 1 do
        local found = inv:getAllTypeEvalRecurse(types:get(i):getFullName(), ISBuildIsoEntity.predicateMaterial)
        if found:size() > 0 then return found:get(0):getFullType() end
    end
    return nil
end

-- 引擎換掉或清掉游標時呼叫：IsoCell.setDrag 用 rawget 拿游標身上的 deactivate（IsoCell.java:2558-2567）。只放在本 MOD
-- 開的這個游標上，不改原版類別
local function deactivate(self)
    Recipes.hideHint(self.player)
    if self.replaced or not Recipes.onEnd then return end
    local ok, err = pcall(Recipes.onEnd, self.player)
    if not ok then print(LOG .. "onEnd failed: " .. tostring(err)) end
end

-- 這位玩家目前的配方游標（本 MOD 開的；別的 MOD 或原版視窗開的回 nil）。主選單、載入中沒有世界（getCell() 是 nil），
-- 按鍵與放開右鍵的事件照樣進來
function Recipes.cursor(pn)
    local cell = getCell()
    local d = cell and cell:getDrag(pn)
    if d and d.mbldRecipe then return d end
    return nil
end

-- ===== 取代前一排的提示（使用者 2026-10-29：配方拖一排照舊取代前一排，放開前提示會取消前一排剩下的 N 格。
-- 2026-11-16 起圖塊項目再拖一排改成接在後面蓋（queue=append，Queue.lua），配方拖一排與拆除照舊清佇列、取消排著的）=====
-- 原版游標沒有本工具的標籤框，配方游標另外在滑鼠右下（手把：游標那格）畫同一句（IGUI_MBLD_Replace），上面先列預覽提醒
-- （mbldWarn：坡頂出口、全高窗配不上框，同圖塊游標的 Cursor:texts）。框只顯示、不收滑鼠（同 Cursor 的標籤框），放在滑鼠右下
-- (32, 10)，不會蓋在滑鼠底下（Cursor.mouseOverUI 才不會把它當成介面）
local hints, HintPanel, hintColors = {}, nil, nil
local function noClick() return false end

local function hintRender(self)
    local o = getCell():getDrag(self.pn)
    local warn = o and o.mbldRecipe and o.mbldWarn
    local text = o and o.mbldRecipe and o.mbldHint
    if not (text or warn) then return self:setVisible(false) end
    local mx, my
    if JoypadState.players[self.pn + 1] then
        if not (o.xJoypad and o.zJoypad) then return end
        mx, my = isoToScreenX(self.pn, o.xJoypad, o.yJoypad, o.zJoypad), isoToScreenY(self.pn, o.xJoypad, o.yJoypad, o.zJoypad)
    else
        mx, my = getMouseX(), getMouseY()
    end
    local tm, font = getTextManager(), UIFont.Small
    local fh, w = tm:getFontHeight(font), text and tm:MeasureStringX(font, text) or 0
    if warn then for _, s in ipairs(warn) do w = math.max(w, tm:MeasureStringX(font, s)) end end
    w = w + 12
    local h = ((warn and #warn or 0) + (text and 1 or 0)) * fh + 8
    -- 同 Cursor 的標籤框：超出這位玩家的畫面（分割畫面時是自己那一塊；isoToScreenX 已加上那塊的左上角，
    -- LuaManager.isoToScreenX）右、下緣就翻到滑鼠另一邊，再夾在左、上緣內。最長的譯文約 62 個字，
    -- 小字型比四人分割的一塊（960 寬）窄，不換行
    local left, top = getPlayerScreenLeft(self.pn), getPlayerScreenTop(self.pn)
    local x, y = mx + 32, my + 10
    if x + w > left + getPlayerScreenWidth(self.pn) then x = mx - 16 - w end
    if y + h > top + getPlayerScreenHeight(self.pn) then y = my - 10 - h end
    self:setX(math.max(left, x))
    self:setY(math.max(top, y))
    self:setWidth(w)
    self:setHeight(h)
    local UI, c = MinidoracatUI.v1, hintColors
    UI.Skin.fill(self, 0, 0, w, h, c.surface, nil, 1)
    UI.Skin.border(self, 0, 0, w, h, c.border, nil, 1)
    local ty = 4
    if warn then
        for _, s in ipairs(warn) do
            self:drawText(s, 6, ty, c.warning.r, c.warning.g, c.warning.b, 1, font)
            ty = ty + fh
        end
    end
    if text then self:drawText(text, 6, ty, c.warning.r, c.warning.g, c.warning.b, 1, font) end
end

local function hintPanel(pn)
    local h = hints[pn]
    if h then return h end
    if not HintPanel then
        HintPanel = ISUIElement:derive("MinidoracatBuilderRecipeHint")
        HintPanel.render, HintPanel.onRightMouseDown, HintPanel.onRightMouseUp = hintRender, noClick, noClick
        hintColors = MinidoracatUI.v1.Theme.create({ variant = "dark" }).colors -- 同 Cursor 的標籤框（框架深色色票）
    end
    h = HintPanel:new(0, 0, 1, 1)
    h.wantMouseEvents, h.pn = false, pn
    h:initialise()
    h:addToUIManager()
    h:setVisible(false)
    hints[pn] = h
    return h
end

local function hideHint(pn)
    local h = hints[pn]
    if h and h:getIsVisible() then h:setVisible(false) end
end
Recipes.hideHint = hideHint -- 游標的 deactivate 用（它寫在這段前面）

-- 預覽提醒（Place.caution）：只提醒、不擋，伺服器不算。o 現在那一面放在 (x, y, z) 時，面上每一格有圖的都問；碼照出現順序
-- 加進 list（同一種只加一次，list[碼]＝true 記著），回 list（沒有碼、list 又是 nil 時回 nil）。Place.caution 丟錯時印一次，
-- 之後這場遊戲不再叫（照樣能放）
local cautionOff = false
local function cautions(o, x, y, z, list)
    if cautionOff or not Entry.EDGE[o.mbldKind] then return list end
    local face = o:getFace()
    for yy = 0, face and face:getHeight() - 1 or -1 do
        for xx = 0, face:getWidth() - 1 do
            local t = face:getTileInfo(xx, yy, 0)
            local name = t and t:getSpriteName()
            local spr = name and Entry.sprite(name)
            local sq = spr and getCell():getGridSquare(x + xx, y + yy, z)
            if sq then
                local ok, w = pcall(MinidoracatBuilder.Place.caution, o.mbldKind, spr, sq)
                if not ok then
                    cautionOff = true
                    print(LOG .. "caution failed: " .. tostring(w))
                    return list
                end
                if w then
                    list = list or {}
                    if not list[w] then list[w], list[#list + 1] = true, w end
                end
            end
        end
    end
    return list
end

-- 單格游標的提醒：換格、換面或過半秒才重算（同 preview 的半秒；別人蓋了牆、坡道）。playerNum → { cursor, x, y, z, d, at, list }
local warned = {}
local function warnsAt(o, x, y, z)
    if cautionOff or not Entry.EDGE[o.mbldKind] then return nil end
    local c, t = warned[o.player], getTimestampMs()
    if c and c.cursor == o and c.x == x and c.y == y and c.z == z and c.d == o.nSprite and t >= c.at and t - c.at < 500 then
        return c.list
    end
    local list = cautions(o, x, y, z, nil)
    warned[o.player] = { cursor = o, x = x, y = y, z = z, d = o.nSprite, at = t, list = list }
    return list
end

-- 每幀（游標的 render 之後）：放下去會取消幾格。能拖的游標放下會清佇列（startRow）：拖的一排還沒蓋的、圖塊項目排隊中的
-- 都算；不能拖的照原版排在後面，只取消拖的一排還沒送的。warn＝這次可放的格子的提醒碼（cautions；nil＝沒有）。
-- 字只在格數或提醒變了才換（warn 在重算之間是同一張表）
local function updateHint(o, warn)
    local pn = o.player
    local plan = planning()
    -- 規劃開關換了：重算擋不擋（規劃不看材料）；規劃時放下不蓋、不取消什麼，不提示取消（提醒照樣寫：規劃的牆照圖蓋時一樣擋路）
    if plan ~= o.mbldPlan then gate(o, o.buildPanelLogic, o.character) end
    local n = 0
    if o.canBeBuild and not o.blockBuild and not plan then
        local C = MinidoracatBuilder.Cursor
        n = o.mbldRow and C and C.cancels(o.character) or Recipes.left(pn, false)
    end
    if n ~= o.mbldHintN then
        o.mbldHintN = n
        o.mbldHint = n > 0 and getText(n == 1 and "IGUI_MBLD_ReplaceOne" or "IGUI_MBLD_Replace", tostring(n)) or nil
    end
    if warn ~= o.mbldWarnOf then
        o.mbldWarnOf, o.mbldWarn = warn, nil
        if warn then
            o.mbldWarn = {}
            for i, w in ipairs(warn) do o.mbldWarn[i] = getText("IGUI_MBLD_Warn_" .. w) end
        end
    end
    if o.mbldHint or o.mbldWarn then
        local h = hintPanel(pn)
        if not h:getIsVisible() then h:setVisible(true) end
    else
        hideHint(pn)
    end
end

-- 不能拖的配方游標：原版的畫法，再更新提示（canBeBuild 是 DoTileBuilding 在 render 前剛照這格算的，ISBuildingObject.lua:148）
local function singleRender(self, x, y, z, square)
    ISBuildIsoEntity.render(self, x, y, z, square)
    updateHint(self, self.canBeBuild and warnsAt(self, x, y, z) or nil)
end

-- ===== 拖一排（使用者 2026-11-12：配方項目也能拖一排；先在 9950X3D 實測，單機與專用伺服器都可行）=====
-- 圖塊同種類能拖的（Cursor.DRAG）而且每一面都只佔一格的配方，游標實例換上 rotateMouse、render、tryBuild 與
-- onActionComplete（只掛在本 MOD 開的實例上，不改原版類別）：按住拖記下拉到哪裡，整排照 Cursor.anchors 排（一排、長方形、
-- 沒有那一面都同圖塊項目；超過每排上限的標 OVER_MAX 不送，不像圖塊項目分批），每格照原版 isValid 與材料夠做幾次
-- （getPossibleCraftCount）畫白或紅；
-- 放開後一格接一格送原版 tryBuild，每一格都是完整的原版建造動作（材料、技能、工具與伺服器驗證照原版，本 MOD 不送指令）。
-- 原版每格動作結束（蓋好、打斷、走路途中取消、被伺服器拒絕）都呼叫同一支收尾（setOnComplete／setOnCancel 那一刻游標上的
-- onActionComplete，ISBuildingObject.lua:207-208、ISBuildAction.lua:156-241），收尾不帶參數；送每格前把游標的 onActionComplete
-- 換成記著「哪一排第幾格」的那一支，別的動作晚到的收尾就對不上這一格。蓋好要兩件事都成立：
-- (1) 動作正常結束：單機在 perform 裡收尾，那時 Java 動作 finished() 為真（時間到了，BaseAction.java:174-176）；多人的客戶端
--     只在伺服器回報完成時 forceComplete（ISBuildAction.lua:116-121,176-182；waitForFinished，不會自己 perform），
--     isForceComplete() 為真；打斷、走不到、被拒兩者都是假，當場停。
-- (2) 那格真的出現那一面的圖：動作正常結束不代表蓋出來了（單機 perform 不看 create 的回傳，ISBuildAction.lua:228-241；
--     多人伺服器 BuildAction.perform 一律回 true，BuildAction.java:109-117），例如結束前有車開進那格、材料被別人拿走。
--     單機 create 在收尾前就跑完，沒有就是沒蓋出來；多人見 CONFIRM_MS。
-- 蓋好就等那格的動作退出佇列（多人那一刻它還在佇列裡）、佇列空了、換容器重填材料、還做得了才送下一格，沒蓋好就整排停下。
-- 每格的建造動作照 onStartCraft 記下（原版 tryBuild 先 startCraftAction(buildAction) 再排進佇列，ISBuildingObject.lua:205-209,266；
-- 成功也不回傳值），用 ISTimedActionQueue.hasAction 追：原版拒收（拖屍體、睡著，ISTimedActionQueue.lua:157-169）不回呼、
-- 佇列被重設也不回呼，看到它不在佇列又沒收尾就停下。那格做完後佇列裡有別的動作（玩家插了吃東西這類），照被打斷停下，
-- 不等它跑完或被取消再接著蓋。
-- 一排的狀態放在 rows／views，不放在游標上：原版 tryBuild 用 copyTable 深拷游標交給動作（ISBuildingObject.lua:200），
-- 深拷不防循環，也會整份跟著送。手把不拖（同圖塊項目，使用者 10-29 裁定）。
local views = {} -- playerNum → 拖曳中的預覽：{ cursor, ax, ay, az, ex, ey, d, at, list, ok }
-- 多人時動作正常結束、那格的物件還沒到最多等多久。照原始碼物件應該先到：伺服器在 BuildAction.perform 裡同步跑原版
-- Actions.build（shared/ActionManager.lua 的 create）並當場送 AddItemToMap（IsoObject.transmitCompleteItemToClients），
-- 之後才送 BuildAction 的完成（ActionManager.java:71-83）；兩種封包都是 RELIABLE_ORDERED、同一條 ordering 1（@PacketSetting），
-- 客戶端在主迴圈照順序處理（GameClient.mainLoopDealWithNetData；AddItemToMap 不延後，AddItemToMapPacket.processClient）。
-- 實測（builder-rdprobe-1112a-mp）收尾那一刻每格都已在格上。這裡的等待只防原始碼沒看到的延後路徑，取 5 秒：
-- 比網路重送與一兩次卡頓都寬，等到還沒有就照沒蓋出來停下、通知
local CONFIRM_MS = 5000
-- nSprite（1..4＝西、北、東、南，ISBuildingObject.lua:486-516）→ 圖塊設定的面（0..3＝北、西、南、東，ISBuildIsoEntity.lua:784-818）
local FACE_OF = { 1, 0, 3, 2 }

-- 那一面第一格有圖的（先列後行）：圖名, 離錨點幾格 dx, dy。多半就是左上那格（錨點那格，ISBuildIsoEntity.lua:463-478）；
-- 曬架、木炭窯這幾種原版設施有的面左上那格是空的（設定檔寫 false，TileInfo 沒有圖名）。d 不是 1..4 或沒有那一面回 nil
local function tileOf(info, d)
    local f = FACE_OF[d]
    local face = f and info:getFace(f)
    if not face then return nil end
    for y = 0, face:getHeight() - 1 do
        for x = 0, face:getWidth() - 1 do
            local t = face:getTileInfo(x, y, 0)
            local name = t and t:getSpriteName()
            if name then return name, x, y end
        end
    end
    return nil
end

-- 那一面每一格（同原版 render、isValid 的三層迴圈，ISBuildIsoEntity.lua:81-117,458-482：有圖或會擋的才算），離錨點幾格：
-- { { dx, dy, dz, 圖名（只會擋、沒有圖的是 nil）, TileInfo }, … }。d 不是 1..4 或沒有那一面回 nil
local function faceParts(info, d)
    local f = FACE_OF[d]
    local face = f and info:getFace(f)
    if not face then return nil end
    local out = {}
    for z = 0, face:getzLayers() - 1 do
        for x = 0, face:getWidth() - 1 do
            for y = 0, face:getHeight() - 1 do
                local t = face:getTileInfo(x, y, z)
                local name = t and t:getSpriteName()
                if name or (t and t:isBlocking()) then out[#out + 1] = { x, y, z, name, t } end
            end
        end
    end
    return out
end

-- 這個配方怎麼拖（Cursor.DRAG 的 fill／ring／edge），不能拖回 nil：種類不在 DRAG，或有一面不只一格（多格的那幾格要一起
-- 驗、一起蓋，一格一格接著送會互相擋）
function Recipes.dragMode(r)
    local mode = r.info and MinidoracatBuilder.Cursor.DRAG[r.kind]
    if not mode then return nil end
    for i = 0, 3 do
        local f = r.info:getFace(i)
        if f and (f:getWidth() ~= 1 or f:getHeight() ~= 1) then return nil end
    end
    return mode
end

-- 換到第 d 面：getSprite 設 north／west（isValidPerSquare 看它），getFace 換面、補 spriteCache
local function face(o, d)
    o.nSprite = d
    o:getSprite()
    o:getFace()
end

-- 拖曳中的整排：照 Cursor.anchors 排，每格換到自己的面跑原版 isValid；可蓋的照順序扣做得了的次數，扣完的畫紅。
-- 按下那格、拉到哪格、朝向沒變時半秒重算一次（材料、別人蓋了東西）
local function preview(o, ax, ay, az, ex, ey)
    local v, t = views[o.player], getTimestampMs()
    if v and v.cursor == o and v.ax == ax and v.ay == ay and v.az == az and v.ex == ex and v.ey == ey and v.d == o.nSprite
        and t >= v.at and t - v.at < 500 then
        return v
    end
    local d = o.nSprite
    local list = MinidoracatBuilder.Cursor.anchors({ canDrag = true, entry = { kind = o.mbldKind }, sides = o.mbldSides,
        d = d, max = o.mbldMax }, ax, ay, az, ex, ey)
    -- 規劃開著時不照材料扣（只照地形，gate）
    local left = (o.character:isBuildCheat() or o.mbldPlan) and math.huge or o.buildPanelLogic:getPossibleCraftCount(false)
    local ok, warn = 0, nil
    for _, a in ipairs(list) do
        if a[4] then
            face(o, a[4])
            a.spr = tileOf(o.objectInfo, a[4])
            if not a.code and left > 0 then
                o:ensureSquaresExist(a[1], a[2], a[3])
                local sq = getCell():getGridSquare(a[1], a[2], a[3])
                a.ok = sq ~= nil and o:isValid(sq)
                -- 可放的格子問預覽提醒（這時游標換在這格的面上，cautions 照它讀）
                if a.ok then ok, left, warn = ok + 1, left - 1, cautions(o, a[1], a[2], a[3], warn) end
            end
        end
    end
    face(o, d)
    v = { cursor = o, ax = ax, ay = ay, az = az, ex = ex, ey = ey, d = d, at = t, list = list, ok = ok, warn = warn }
    views[o.player] = v
    return v
end

-- 按住左鍵時每幀呼叫（ISBuildingObject.lua:119），x, y 是滑鼠那格：記下拉到哪裡，不照原版往拖的方向轉
local function rowMouse(self, x, y)
    if self.square then self.lineX, self.lineY = x, y end
end

-- 沒在拖照原版畫一格；拖曳中畫整排（顏色同原版：ISBuildIsoEntity.lua:46-68,109-111），至少一格可蓋就算可蓋
-- （DoTileBuilding 在 render 之後才看 canBeBuild，ISBuildingObject.lua:148-174）
local function rowRender(self, x, y, z, square)
    local held = self.isLeftDown or self.build
    if not held then self.lineX, self.lineY = nil, nil end
    if not (held and self.lineX and (self.lineX ~= x or self.lineY ~= y)) then
        ISBuildIsoEntity.render(self, x, y, z, square)
        return updateHint(self, self.canBeBuild and warnsAt(self, x, y, z) or nil)
    end
    local v = preview(self, x, y, z, self.lineX, self.lineY)
    local good, bad, floor = getCore():getGoodHighlitedColor(), getCore():getBadHighlitedColor(), self.tileSprite
    for _, a in ipairs(v.list) do
        local spr, c = a.spr and self.spriteCache[a.spr], a.ok and good or bad
        if spr and a.ok then
            spr:RenderGhostTileColor(a[1], a[2], a[3], 0, 0, 1, 1, 1, 0.6)
        elseif spr then
            spr:RenderGhostTileColor(a[1], a[2], a[3], 0, 0, 0.65, 0.2, 0.2, 0.6)
        end
        floor:RenderGhostTileColor(a[1], a[2], a[3], c:getR(), c:getG(), c:getB(), 0.8)
    end
    self.canBeBuild = v.ok > 0
    updateHint(self, v.warn)
end

-- 那個 Java 動作是不是做完了（單機時間到 perform、多人伺服器回報完成）；還沒開始、拿不到都算沒有
local function performed(a)
    local j = a and a.action
    if not j then return false end
    local fine, done = pcall(function() return j:isForceComplete() or j:finished() end)
    return fine and done == true
end

-- 動作收尾（本 MOD 開的配方游標實例都掛這支）：42.23 的原版收尾另照當下材料重設 blockBuild（ISBuildingObject.lua:303-307），
-- 蓋掉 onStopCraft 剛照 gate 算的（規劃開著時不擋）。玩家的游標收尾後再照 gate 算一次；照圖蓋送的（mbldRun）不經 gate、
-- 缺料交給建造動作回報成 short，換回原值，不然 sendable 的 isValid（ISBuildIsoEntity.lua:450）把缺料當成地形擋住
local function actionDone(self)
    local block = self.blockBuild
    ISBuildingObject.onActionComplete(self)
    if self.mbldRun then
        self.blockBuild = block
    else
        gate(self, self.buildPanelLogic, self.character)
    end
end

-- 多人收尾時建造可能還沒出列；等物件同步時，玩家排在它後面的動作可能已經取消。
local function noteInterruption(row)
    if row.interrupted or row.i >= #row.cells then return end
    local q = ISTimedActionQueue.getTimedActionQueue(row.cursor.character).queue
    if q[1] and q[#q] ~= row.action then row.interrupted = true end
end

-- 一格動作的收尾（原版先收尾再通知，ISBuildingObject.lua:291-303）：還是這一排的這一格才記下結果
local function cellDone(self, row, i)
    actionDone(self)
    if rows[self.player] == row and row.i == i and not row.doneAt then
        row.doneAt, row.ok = getTimestampMs(), performed(row.action)
        if row.ok then noteInterruption(row) end
    end
end

-- 照圖蓋送的（row.check）格子沒經過游標的預覽：送前照原版 isValid 驗地形（原版建造動作不再驗，ISBuildAction.lua:38-55）
local function sendable(o, c)
    if not c.spr then return false end
    o:ensureSquaresExist(c[1], c[2], c[3])
    local sq = getCell():getGridSquare(c[1], c[2], c[3])
    return sq ~= nil and o:isValid(sq)
end

-- 這一格前面的走路走不過去時記在 row.stuck，advance 跳過這一格（issue #46）；玩家自己按移動、按取消的不記，照舊整排停。
-- 前幾格走失敗過、現在的地形看得出隔開的，不等它白走約 5 秒（Client.sealed）
local function guard(row)
    local player, Client = row.cursor.character, MinidoracatBuilder.Client
    local function failed()
        row.stuck, row.walked = "UNREACHABLE", (row.walked or 0) + 1
        Client.stray(player)
    end
    for _, a in ipairs(ISTimedActionQueue.getTimedActionQueue(player).queue) do
        local walk = a.Type == "ISWalkToTimedAction"
        if walk or a.Type == "ISPathFindAction" then
            if Client.sealed(player, a) then
                row.stuck = "UNREACHABLE"
                return ISTimedActionQueue.clear(player)
            end
            if walk then
                a.forceStop = function(w)
                    if w.result == BehaviorResult.Failed then failed() end
                    ISBaseTimedAction.forceStop(w)
                end
            else
                a:setOnFail(failed)
            end
        end
    end
end

-- 送下一格：換到那格的面再交給原版 tryBuild（它深拷游標，那格的面跟著動作走），送完換回游標原本的面。
-- 走不到時原版當場呼叫 onActionComplete（ISBuildingObject.lua:283-285）。sending＝正在送的那一排，onStartCraft 把動作記到它身上。
-- 照圖蓋送的格子驗不過時不送，回 false, "missing"：這時前面的格子都蓋好或跳過了（不然這排早停了），Runner 照 onDone 的 placed 與
-- skips 對回被擋住的那格
local sending
local function send(row)
    row.action, row.doneAt, row.ok, row.checked, row.stuck = nil, nil, nil, nil, nil
    local o = row.cursor
    local d = o.nSprite
    row.i = row.i + 1
    local c = row.cells[row.i]
    face(o, c[4])
    if row.check and not sendable(o, c) then
        face(o, d)
        return false, "missing"
    end
    local i = row.i
    o.onActionComplete = function(self) return cellDone(self, row, i) end
    sending = row
    ISBuildIsoEntity.tryBuild(o, c[1], c[2], c[3])
    sending = nil
    face(o, d)
    if row.doneAt then row.stuck = "NO_ROOM" else guard(row) end -- 當場就收尾＝找不到地方站
    return true
end

-- 原版 tryBuild 開始一格時 BuildLogic 發的 onStartCraft（BuildLogic.java:214-228）：記下這格的建造動作
local function onStartCraft(o, action)
    if sending and sending.cursor == o then sending.action = action end
end

-- 這個請求（Client.pending／pendingUnbuild）是不是這個角色的：分割畫面時別的玩家的請求不能動
local function ownedBy(req, player)
    return req ~= nil and req.player == player
end

-- 開始一排：每人只留一個請求（同 Client.build）：這個角色還沒輪完的圖塊建造、拆除請求作廢，清掉角色的動作佇列（正在蓋的
-- 那格當場收尾，實測），舊的一排換成這一排。cells＝{ { x, y, z, d, spr }, … }；run＝照圖蓋送的（Recipes.runCells）：{ onDone }
local function startRow(o, cells, ...)
    local run = ...
    local pn, Client, player = o.player, MinidoracatBuilder.Client, o.character
    -- 照「停下」處理：圖塊建造排著的全部取消（放開前標籤已寫出格數，Cursor.cancels 讀 Queue）
    local Q = MinidoracatBuilder.Queue
    if Q then Q.cancel(player) end
    if ownedBy(Client.pending, player) then Client.pending = nil end
    if ownedBy(Client.pendingUnbuild, player) then Client.pendingUnbuild = nil end
    ISTimedActionQueue.clear(player)
    local parts = {}
    for i, c in ipairs(cells) do
        -- 排隊虛影畫那一面每一格有圖的（多格配方照圖蓋送來的整件）
        local ps = {}
        for _, t in ipairs(c.spr and faceParts(o.objectInfo, c[4]) or {}) do
            local spr = t[4] and o.spriteCache[t[4]]
            if spr then ps[#ps + 1] = { c[1] + t[1], c[2] + t[2], c[3] + t[3], spr, 0 } end
        end
        if ps[1] then parts[i] = ps end
    end
    local row = { cursor = o, r = Recipes.byId[o.mbldR], cells = cells, n = #cells, i = 0, placed = 0, skipped = 0, codes = {},
        skips = {}, parts = parts }
    if run then row.check, row.silent, row.onDone = true, true, run.onDone end
    local old = rows[pn]
    rows[pn] = row
    if old then endRow(pn, old) end
    local sent, why = send(row)
    if not sent then endRow(pn, row, why) end
end

-- 規劃開著時放下：格子（世界座標 { x, y, z, 面 }）交給 PlanMode.addCells 記進藍圖，不蓋
local function record(o, cells)
    local out = {}
    for i, c in ipairs(cells) do out[i] = { c[1], c[2], c[3], c[4] } end
    local ok, err = pcall(MinidoracatBuilder.PlanMode.addCells, o.player, o.mbldR, out)
    if not ok then print(LOG .. "plan addCells failed: " .. tostring(err)) end
end

-- 玩家自己動手：照圖蓋先暫停，才排玩家的動作（暫停會取消照圖蓋排著的，排在後面就會清掉玩家的）。
-- 照圖蓋自己送的走 Recipes.runCells → startRow，不經過叫這支的入口
local function handOver(player)
    local R = MinidoracatBuilder.Runner
    if not (R and R.manual) then return end
    local ok, err = pcall(R.manual, player)
    if not ok then print(LOG .. "runner manual failed: " .. tostring(err)) end
end

-- 放開左鍵或手把 A，而且可蓋（ISBuildingObject.lua:171-174）：拖曳中送整排可蓋的格子，不然送按下那一格
local function rowBuild(self, x, y, z)
    local v, cells = views[self.player], {}
    if self.lineX and v and v.cursor == self and v.ax == x and v.ay == y and v.ex == self.lineX and v.ey == self.lineY then
        for _, a in ipairs(v.list) do
            if a.ok then cells[#cells + 1] = a end
        end
    else
        cells[1] = { x, y, z, self.nSprite, spr = tileOf(self.objectInfo, self.nSprite) }
    end
    self.lineX, self.lineY, views[self.player] = nil, nil, nil
    if not cells[1] then return end
    if planning() then return record(self, cells) end
    handOver(self.character)
    startRow(self, cells)
end

-- 不能拖的配方游標放下時：舊的一排剩下的格子不再接著送（它正在蓋的那格照原版跑完）。規劃開著時記進藍圖、不蓋
local function single(self, x, y, z)
    if planning() then return record(self, { { x, y, z, self.nSprite } }) end
    handOver(self.character)
    local row = rows[self.player]
    if row then endRow(self.player, row) end
    return ISBuildIsoEntity.tryBuild(self, x, y, z)
end

-- 那格有沒有這一面的圖（蓋好了）；圖在離錨點 sx, sy 的那格（tileOf）
local function builtAt(c)
    local sq = getCell():getGridSquare(c[1] + (c.sx or 0), c[2] + (c.sy or 0), c[3])
    local list = sq and sq:getObjects()
    for i = 0, (list and list:size() or 0) - 1 do
        local spr = list:get(i):getSprite()
        if spr and spr:getName() == c.spr then return true end
    end
    return false
end

-- 一排結束（蓋完、停下、被取代）：拿掉；照圖蓋送的（runCells）把結果交給它的 onDone，只叫一次
endRow = function(pn, row, ...)
    local why = ...
    if rows[pn] == row then rows[pn] = nil end
    local f = row.onDone
    if not f then return end
    row.onDone = nil
    local ok, err = pcall(f, { count = row.n, placed = row.placed, stopped = why ~= "back" and row.placed + row.skipped < row.n,
        why = why, skips = row.skips })
    if not ok then print(LOG .. "recipe cells onDone failed: " .. tostring(err)) end
end

-- 停下整排並說原因（why）：short＝沒料、沒工具、技能不夠或太暗（還沒送的格子）；missing＝動作做完、那一格卻沒蓋出來
-- （create 失敗：被車或別的東西擋住、材料被拿走），或照圖蓋送的那格送前驗地形就不行；nil＝被打斷、走不到、被拒、
-- 原版不收這個動作，客戶端分不出來，
-- 照圖塊項目的說法（Queue.tick）。原版不收動作時沒有收尾，這裡替它清掉進行中（同原版收尾，ISBuildingObject.lua:291-295）。
-- 照圖蓋送的不通知，結果交給 onDone（Runner 自己總結）
local function stop(pn, row, ...)
    local why = ...
    endRow(pn, row, why)
    local L = row.cursor.buildPanelLogic
    if not row.doneAt and L:isCraftActionInProgress() then L:stopCraftAction() end
    if row.silent then return end
    local player, n = row.cursor.character, row.n
    local title = (row.placed > 0 or row.interrupted) and getText("IGUI_MBLD_Interrupted") or nil
    if why == "short" then
        Messages.toast(player, getText(Recipes.dark(pn, row.r) and "IGUI_MBLD_Recipe_TooDark" or "IGUI_MBLD_Recipe_Blocked"), title)
    elseif why == "missing" then
        Messages.toast(player, getText("IGUI_MBLD_Recipe_NotBuilt", tostring(row.placed), tostring(n)), title)
    elseif row.placed > 0 or row.interrupted then
        Messages.toast(player, getText("IGUI_MBLD_Stopped", tostring(row.placed), tostring(n)), title)
    else
        Messages.toast(player, Messages.refusal("WALK"))
    end
end

-- 這一格走不過去或沒地方站：記下原因與當時站的格子，不蓋、不扣材料
local function skipCell(row)
    local p, i, code = row.cursor.character, row.i, row.stuck
    row.checked, row.skipped, row.codes[code] = true, row.skipped + 1, (row.codes[code] or 0) + 1
    row.skips[i] = { code = code, x = math.floor(p:getX()), y = math.floor(p:getY()), z = math.floor(p:getZ()), parts = row.parts[i] }
    row.parts[i] = nil
end

-- 樓上手拖地板：跳過之後又有別格蓋好的，倒著接在後面再蓋一次，只補一次（同 Queue 的 again）。有補的回 true
local function again(row)
    if row.silent or row.again or row.r.kind ~= "floor" or row.placed == 0 then return false end
    row.again = true
    local later = false
    for i = row.n, 1, -1 do
        local k = row.skips[i]
        if not k then
            later = true
        elseif later and row.cells[i][3] > 0 then
            row.cells[#row.cells + 1] = row.cells[i]
            row.parts[#row.cells] = k.parts
            local n = row.codes[k.code] - 1
            row.skipped, row.codes[k.code] = row.skipped - 1, n > 0 and n or nil
        end
    end
    return #row.cells > row.n
end

-- 每 tick（follow）：那格動作結束後看蓋好沒，蓋好或跳過、還有下一格就等那格的動作退出佇列、佇列空了、換容器重填材料，
-- 做得了才送
advance = function(pn, row, t)
    local Client, o = MinidoracatBuilder.Client, row.cursor
    local player = o.character
    -- 這個角色的圖塊建造或拆除取代了這一排（它們清了佇列）；別的玩家的不算
    if ownedBy(Client.pending, player) or ownedBy(Client.pendingUnbuild, player) then return endRow(pn, row) end
    if not row.doneAt then
        -- 原版沒收這格的動作，或它離開佇列卻沒收尾：整排停下，不然一直等
        if not (row.action and ISTimedActionQueue.hasAction(row.action)) then return stop(pn, row) end
        return
    end
    if not row.ok and not row.stuck then return stop(pn, row) end -- 被打斷、被拒
    noteInterruption(row)
    -- 兩格之間沒有動作可以打斷，按走開、按取消要自己看（連著跳過好幾格時會空好幾幀）；照圖蓋的 Runner 自己看
    if not row.silent and MinidoracatBuilder.Queue.interrupted(player) then row.interrupted = true end
    if not row.checked and row.stuck then
        skipCell(row)
        -- 照圖蓋連著兩格走過去卻過不去、又斷定不了隔開：剩下的交回去重挑（同 Queue 的 back）
        if row.silent and (row.walked or 0) >= 2 then return endRow(pn, row, "back") end
    elseif not row.checked then
        if not builtAt(row.cells[row.i]) then -- 動作做完卻沒蓋出來（create 失敗）；多人時物件可能還在路上
            if t < row.doneAt then row.doneAt = t end -- 時鐘往回調（家族 pitfalls）
            if isClient() and t - row.doneAt < CONFIRM_MS then return end
            return stop(pn, row, "missing")
        end
        row.checked, row.placed, row.parts[row.i], row.walked = true, row.placed + 1, nil, nil
    end
    if row.i >= #row.cells and not again(row) then
        endRow(pn, row)
        if row.skipped == 0 or row.silent then return end
        if row.n == 1 then return Messages.toast(player, Messages.refusal(row.skips[1].code, { i = 1, n = 1 })) end
        return Messages.toast(player, Messages.skippedCells(row.placed, row.skipped, row.codes), getText("IGUI_MBLD_Title"))
    end
    if ISTimedActionQueue.hasAction(row.action) then return end -- 那格的動作還沒退出佇列（MP 常晚一點）
    if row.interrupted then return stop(pn, row) end
    local L = o.buildPanelLogic
    if ISTimedActionQueue.isPlayerDoingAction(player) then return end
    sync(nil, L, player)
    if blocked(L, player, true) then return stop(pn, row, "short") end
    local sent, why = send(row)
    if not sent then endRow(pn, row, why) end
end

local function drawRows()
    local R = MinidoracatBuilder.RoofShow if R then R.restore(true) end -- 比 RoofShow 早註冊的 OnPostRender
    for _, row in pairs(rows) do MinidoracatBuilder.Cursor.drawParts(row.parts) end
end
Events.OnPostRender.Add(drawRows)

-- 這位玩家拖的一排還沒蓋完的：{ cells, i, placed, parts, … }，沒有回 nil（E2E 讀，同 Cursor.queued）
function Recipes.row(pn)
    return rows[pn]
end

-- 這位玩家拖的那一排會被取消幾格：all＝清佇列的請求（再拖一排、圖塊建造、拆除；正在蓋的那格也停），否則只算還沒送的
-- （不能拖的配方游標放下時，正在蓋的那格照原版跑完）
function Recipes.left(pn, all)
    local row = rows[pn]
    if not row then return 0 end
    return all and row.n - row.placed - row.skipped or #row.cells - row.i
end

-- ===== 規劃與照圖蓋（配方項目也能記進藍圖、照圖蓋）=====
-- 面＝配方游標的 nSprite：1..4＝西、北、東、南（ISBuildingObject.lua:486-516；同 row.cells[i][4]）

-- 這個配方第 d 面第一格有圖的：圖名, 離錨點幾格 dx, dy（PlanCheck 看蓋好沒、PlanGhost 畫虛影）；
-- 沒有這個配方、牆面油漆這類、沒有那一面回 nil
function Recipes.tile(id, d)
    local r = Recipes.get(id)
    if not (r and r.info) then return nil end
    return tileOf(r.info, d)
end

-- 這個配方第 d 面佔幾格：寬, 深（從錨點那格往 +x、+y 數，同 tileOf 的 dx、dy）。PlanGhost 算擺放外框用；
-- 沒有這個配方、沒有那一面回 nil
function Recipes.span(id, d)
    local r = Recipes.get(id)
    local f = r and r.info and FACE_OF[d]
    local face = f and r.info:getFace(f)
    if not face then return nil end
    return face:getWidth(), face:getHeight()
end

-- 這個配方第 d 面每一格：{ { dx, dy, dz, 圖名或 nil（只會擋）, TileInfo }, … }（同 faceParts）。PlanGhost 畫虛影、PlanMode 框選、
-- PlanCheck 看蓋好沒用；沒有這個配方、牆面油漆這類、沒有那一面回 nil
function Recipes.parts(id, d)
    local r = Recipes.get(id)
    if not (r and r.info) then return nil end
    return faceParts(r.info, d)
end

-- 這張圖是這個配方的哪一面（Capture）：回 面, 這張圖離錨點幾格 dx, dy。只認每一面第一格有圖的，多格的其他格回 nil，
-- 一件只擷取一次
function Recipes.faceOf(id, name)
    local r = Recipes.get(id)
    if not (r and r.info and name) then return nil end
    for d = 1, 4 do
        local n, dx, dy = tileOf(r.info, d)
        if n == name then return d, dx, dy end
    end
    return nil
end

-- 有哪些面：{ n, d… }（照 1..4）；沒有這個配方、牆面油漆這類回 nil（PlanMode.turnPiece）
function Recipes.faces(id)
    local r = Recipes.get(id)
    if not (r and r.info) then return nil end
    local out = { n = 0 }
    for d = 1, 4 do
        if r.info:getFace(FACE_OF[d]) then
            out.n = out.n + 1
            out[out.n] = d
        end
    end
    return out
end

-- 原版配方門只查門框與有沒有門（ISBuildIsoEntity.lua:265-311）。這版起形狀 11、12 的全高窗能裝進雙開門框牆（Place.check
-- 窗分支），門再放進去會和窗疊在同一條邊；圖塊門已照 Place.check 門分支擋。本 MOD 開的門配方游標實例另查那條邊有沒有窗：
-- 原版 isValid 每格都叫 self:isValidPerSquare（:476），預覽與拖一排都經過它。只掛在實例上，不改原版類別；原版建造選單開的
-- 游標不歸本 MOD 管，照舊放得進
local NS, EW = GridSquareEdgeFacingDirection.NORTH_SOUTH, GridSquareEdgeFacingDirection.EAST_WEST
local function doorPerSquare(self, square, tileInfo, ...)
    if not ISBuildIsoEntity.isValidPerSquare(self, square, tileInfo, ...) then return false end
    local name = tileInfo:getSpriteName()
    local spr = name and Entry.sprite(name)
    local t = spr and spr:getType()
    if t ~= IsoObjectType.doorN and t ~= IsoObjectType.doorW then return true end
    return square:getWindow(self.north and NS or EW) == nil
end

-- 原版的建造游標物件，同原版建造視窗（ISBuildPanel.lua:310-356）：帶自己的 BuildLogic，動作開始前要拿在手上的工具。
-- 放下後不清游標：原版 tryBuild 照 dragNilAfterPlace 會 setDrag(nil)（ISBuildingObject.lua:212-214）。
-- mbldKind＝這個配方在目錄的種類（預覽提醒、拖一排用）
-- bareCursor 不拿工具，給 Recipes.fits（只問地形，不必翻背包找工具）；isoCursor 再補上工具
local function bareCursor(player, r, L, containers)
    local o = ISBuildIsoEntity:new(player, r.info, 1, containers, L)
    o.dragNilAfterPlace, o.blockAfterPlace, o.mbldR, o.mbldKind = false, false, r.id, r.kind
    if r.kind == "door" then o.isValidPerSquare = doorPerSquare end
    return o
end

-- 裝在窗框上的配方（原版 needWindowFrame，只有窗）要站哪：東牆、南牆的窗框記在屋外那格的西邊、北邊，樓上那格沒有地板。原版
-- 照圖蓋時（沒畫過游標，isWallLike 是 false）只找那格旁邊的空格，隔著窗框的屋裡不算，走不到（issue #38）。二樓以上、窗框另一側
-- 有地板時自己找：窗框兩側那兩格，和它們旁邊沒隔著牆、門、窗的格子。已經站在其中一格就原地裝，不然整份一次交給引擎，挑走得到的
-- 最近一格。隔沒隔著要兩個原版判斷都過：privTrySquareForWalls 斜的四條邊都看，但門框裡裝著關上的全高窗時當成通的；canReachTo
-- 看得到那扇窗，斜的卻漏掉窗框牆。不用 luautils.walkAdjSquares：它原地只看 canReachTo，兩側本身又不能站，直的走不到也不會
-- 改試斜的。一樓、窗框另一側沒有地板的（樓上的北牆、西牆）照原版。
-- 只掛在實例上，手動放與照圖蓋同一份；先清佇列同原版牆類（walkAdjWall），不然「已經站在」是照走過去之前的位置算
local function windowWalk(self, x, y, z)
    local player, cell = self.character, getCell()
    local sq = cell:getGridSquare(x, y, z)
    local across = z > 0 and sq and cell:getGridSquare(self.north and x or x - 1, self.north and y - 1 or y, z) or nil
    if not (across and across:getFloor()) then return ISBuildIsoEntity.walkTo(self, x, y, z) end
    ISTimedActionQueue.clear(player)
    local here, goals = player:getCurrentSquare(), {}
    for _, side in ipairs({ across, sq }) do
        for dy = -1, 1 do
            for dx = -1, 1 do
                local t = cell:getGridSquare(side:getX() + dx, side:getY() + dy, z)
                if t and (t == side or AdjacentFreeTileFinder.privTrySquareForWalls(side, t) and t:canReachTo(side)) then
                    if t == here then return true end
                    if t:canStand() then
                        local n = #goals
                        goals[n + 1], goals[n + 2], goals[n + 3] = t:getX() + 0.5, t:getY() + 0.5, z
                    end
                end
            end
        end
    end
    if not goals[1] then return false end
    ISTimedActionQueue.add(ISPathFindAction:pathToNearest(player, goals))
    return true
end

local function isoCursor(player, r, L, containers)
    local o = bareCursor(player, r, L, containers)
    if o.needWindowFrame then o.walkTo = windowWalk end
    local inv, cr = player:getInventory(), r.recipe
    o.equipBothHandItem = toolOf(cr:getToolBoth(), inv)
    o.firstItem = toolOf(cr:getToolRight(), inv)
    o.secondItem = toolOf(cr:getToolLeft(), inv)
    return o
end

-- 第 d 面錨在 (x, y, z) 時每一格的地形過不過原版 isValidPerSquare（同原版 isValid 的迴圈，ISBuildIsoEntity.lua:466-482；
-- 材料、安全屋、技能、太暗另外看）。PlanCheck 判斷規劃片可不可蓋：第二格被擋住也不行。回 true，或 false, 原因碼。
-- 原版 :215 寫成 not tileInfoSprite:getType() == IsoObjectType.wall（not 先算），有圖的格整段跳過；只擋不畫的格才看
-- 樓梯擋路與 isFree(true)（最低層）／isFreeOrMidair(true)（上層），兩個都把人、殭屍、動物算進去（IsoGridSquare.java:3379-3421）：
-- 只擋不畫的格上有人時回 OCCUPIED（人走開就能蓋），其他 BLOCKED。
-- 預覽不補格子（Check.lua 檔頭）：超出世界上下限的層算不行（原版 ensureSquareExists1 先問 getWorld():isValidSquare，不補，
-- isValid 因沒有格子擋，:136-145,458-462）；格子不存在，或它東邊、南邊那格不存在，略過那一格，交給送出時的原版 isValid
-- 與伺服器（原版 render 先 ensureSquaresExist 補出那格與周圍，:70-71,120-156；壁掛架的 needToBeAgainstWall :353-366、
-- 木板封窗的 OnIsValid buildRecipeCode.lua:21-53 直接拿東邊、南邊那格，不判 nil）。不靠 pcall 接：接住的錯照樣算進
-- Kahlua 的錯誤計數。裝在窗框上的（needWindowFrame）不拿鄰格，一律問；格子不存在就是還沒有窗框，擋。略過的話樓上最外排的窗在
-- 窗框蓋好之前就算「能蓋」，照圖蓋太早送、被擋掉，那一輪不再試（issue #38）。
-- 游標物件每個玩家、配方、面留一個（換面時原版 getFace 會重載整面的圖），連同那一面的格子；換了玩家物件（重生、
-- 換分割畫面的人）整份丟掉
local fitters = {}
function Recipes.fits(player, id, x, y, z, d)
    local r = Recipes.get(id)
    if not (r and r.info) then return false, "BLOCKED" end
    local pn = player:getPlayerNum()
    local mine = fitters[pn]
    if not (mine and mine.player == player) then
        mine = { player = player }
        fitters[pn] = mine
    end
    local byFace = mine[id]
    if not byFace then
        byFace = {}
        mine[id] = byFace
    end
    local f = byFace[d]
    if not (f and f.r == r) then
        local parts = faceParts(r.info, d)
        if not parts then return false, "BLOCKED" end
        f = { r = r, parts = parts, o = bareCursor(player, r, nil, ArrayList.new()) } -- 沒給 BuildLogic：原版 new 自己建一個
        face(f.o, d)
        byFace[d] = f
    end
    local o, cell = f.o, getCell()
    for _, c in ipairs(f.parts) do
        local cx, cy, cz = x + c[1], y + c[2], z + c[3]
        local sq = cell:getGridSquare(cx, cy, cz)
        if sq then
            if (o.needWindowFrame or cell:getGridSquare(cx + 1, cy, cz) and cell:getGridSquare(cx, cy + 1, cz))
                and not o:isValidPerSquare(sq, c[5], c[3] == 0, c[2] > 0, c[1] > 0) then
                return false, (not c[4] and not sq:getMovingObjects():isEmpty()) and "OCCUPIED" or "BLOCKED"
            end
        elseif o.needWindowFrame or not getWorld():isValidSquare(cx, cy, cz) then
            return false, "BLOCKED"
        end
    end
    return true
end

-- 追著這個游標換容器、收尾（follow、onStopCraft）；row＝一格一格送（拖一排、照圖蓋）的才記每格的動作（onStartCraft）
local function track(pn, o, L, player, row)
    L:addEventListener("onStopCraft", onStopCraft, o)
    if row then L:addEventListener("onStartCraft", onStartCraft, o) end
    if #live == 0 then Events.OnTick.Add(follow) end
    live[#live + 1] = { pn = pn, cursor = o, L = L, player = player, sq = player:getCurrentSquare(), at = getTimestampMs() }
end

-- 照圖蓋送幾格（Runner）：不開游標、不跳通知，用拖一排的送法一格一格送原版建造動作。游標物件照 Recipes.build 建但不 setDrag：
-- setDrag 會換掉玩家手上的游標，送格子只要游標的方法與 BuildLogic；player 欄位平常是引擎 setDrag 寫的（IsoCell.java:2572），
-- 這裡自己寫。開始時照拖一排清掉這個角色的動作佇列與請求（圖塊排程、拆除、拖的一排都取消）。
-- cells＝{ { x, y, z, 面 }, … }。回 true，或 nil, "UNKNOWN"（沒有這個配方）｜"COVER"（牆面油漆、壁紙、灰泥）｜"SHORT"（材料、
-- 工具、技能不夠或太暗）。結束時（蓋完、停下、被取代、Recipes.stopCells）叫一次 onDone({ count, placed, stopped＝沒輪完,
-- why＝"short"｜"missing"｜"back"｜nil, skips＝{ [第幾格] = { code, x, y, z } } })：missing 時被擋住的是還沒輪到的第一格；
-- 停下的規則同拖一排（advance）
function Recipes.runCells(player, id, cells, onDone)
    local pn = player:getPlayerNum()
    local r = Recipes.shown(pn).set[id]
    if not r then return nil, "UNKNOWN" end
    if not r.info then return nil, "COVER" end
    if not cells[1] then
        endRow(pn, { n = 0, placed = 0, skipped = 0, onDone = onDone })
        return true
    end
    local L = newLogic(player)
    local containers = containersOf(player) or ArrayList.new()
    L:setContainers(containers)
    L:setRecipe(r.recipe)
    if blocked(L, player, true) then return nil, "SHORT" end
    local o = isoCursor(player, r, L, containers)
    o.player, o.mbldRun, o.mbldRow = pn, true, true
    track(pn, o, L, player, true)
    local list = {}
    for i, c in ipairs(cells) do
        local name, sx, sy = tileOf(r.info, c[4])
        list[i] = { c[1], c[2], c[3], c[4], spr = name, sx = sx, sy = sy }
        if list[i].spr then face(o, c[4]) end -- 補 spriteCache：排隊虛影照它畫（startRow）
    end
    startRow(o, list, { onDone = onDone })
    return true
end

-- 照圖蓋暫停（Runner）：runCells 送的那一排還沒送的不再送、不通知；正在蓋的那格照原版跑完（不算進 placed）。onDone 照樣叫一次。
-- 玩家自己拖的一排不管
function Recipes.stopCells(player)
    local pn = player:getPlayerNum()
    local row = rows[pn]
    if row and row.silent then endRow(pn, row) end
end

-- 開原版的游標，同原版建造視窗（ISBuildPanel.lua:310-356）：帶自己的 BuildLogic，材料、工具、技能或學過不夠時游標擋住
-- （客戶端的游標本身只擋地形；伺服器 create 再驗一次、不夠就不蓋，ISBuildIsoEntity.lua:543-563）；放完游標留著。
-- 不能拖的照原版動作跑完才再放得下；能拖一排的（Recipes.dragMode）再放一次取代還沒蓋的（圖塊項目排著的也取消）。
-- 牆面油漆、壁紙、灰泥開原版的油漆和壁紙游標。回游標，或 nil（沒開）
function Recipes.build(pn, id)
    local player = getSpecificPlayer(pn)
    local r = player and Recipes.shown(pn).set[id]
    if not r then return nil end
    local L = newLogic(player)
    local containers = containersOf(player) or ArrayList.new()
    L:setContainers(containers)
    L:setRecipe(r.recipe)
    local o
    if r.info then
        o = isoCursor(player, r, L, containers)
        local mode = not JoypadState.players[pn + 1] and Recipes.dragMode(r)
        o.blockAfterPlace = not mode
        if mode then
            o.mbldRow = true
            o.mbldMax = math.max(1, math.floor(tonumber(Entry.settings().MaxCellsPerDrag) or 32))
            -- 圍一圈：北、南兩邊用北面（nSprite 2），西、東兩邊用西面（1）；沒有那一面的邊照圖塊項目標 NO_FACE
            o.mbldSides = { n = r.info:getFace(0) and 2 or nil, w = r.info:getFace(1) and 1 or nil }
            o.rotateMouse, o.render, o.tryBuild = rowMouse, rowRender, rowBuild
        else
            o.render, o.tryBuild = singleRender, single
        end
        -- 放下的函式換不掉：別的模組接管了這個游標（Bunker Gate 的大門、塔、牆），放下由它自己動工、記不進藍圖。規劃開著時
        -- 不開；沒開時拿掉 mbldR，拿著它開規劃時 PM.toggle 照牆面油漆收掉
        if o.tryBuild ~= (mode and rowBuild or single) then
            if planning() then
                Messages.toast(player, getText("IGUI_MBLD_Recipe_NoPlanMod"))
                return nil
            end
            o.mbldR = nil
        end
        o.onActionComplete = actionDone -- 拖一排的每格送前另換成 cellDone（send）
        gate(o, L, player)
        track(pn, o, L, player, mode)
    else
        -- 牆面油漆、壁紙、灰泥：放下就直接動手，沒有能記進藍圖的格子，規劃開著時不開
        if planning() then
            Messages.toast(player, getText("IGUI_MBLD_Recipe_NoPlan"))
            return nil
        end
        -- 照原版視窗的建造鈕擋（ISWidgetBuildControl.lua:165-171），不夠就不開，發通知；
        -- 太暗時原版也擋，通知寫太暗
        if blocked(L, player) then
            Messages.toast(player, getText(Recipes.dark(pn, r) and "IGUI_MBLD_Recipe_TooDark" or "IGUI_MBLD_Recipe_Blocked"))
            return nil
        end
        local p = L:getWallCoveringParams()
        if not p then return nil end
        if p.actionType == WallCoveringType.WALLPAPER then
            o = ISPaperCursor:new(player, p.wallpaperType, WallPaper["wall"][p.wallpaperType])
        else
            o = ISPaintCursor:new(player, p.actionType:toString(), p)
        end
        local base = o.tryBuild -- 放下就直接動手（ISBuildingObject.lua:171-174 可蓋才叫）
        o.tryBuild = function(self, x, y, z)
            handOver(self.character)
            return base(self, x, y, z)
        end
    end
    o.mbldRecipe = true
    o.deactivate = deactivate
    -- 換掉本工具的舊游標不算結束：W.build 剛把視窗收起
    local C = MinidoracatBuilder.Cursor
    local old = Recipes.cursor(pn) or (C and C.get and C.get(pn))
    if old then old.replaced = true end
    o.beforeWorldRender = C and C.beforeWorldRender -- 建造時顯示同層屋頂（RoofShow）
    getCell():setDrag(o, pn)
    return o
end

return Recipes
