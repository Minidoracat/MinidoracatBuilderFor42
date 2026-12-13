-- ShowRoof 以同名圖塊取代原版定義。要在讀取地圖前補回屬性，否則格子的斜屋頂快取、尋路和屋頂修補仍然看不到它們。
MinidoracatBuilder = MinidoracatBuilder or {}
local B = MinidoracatBuilder
local T, F = IsoObjectType, IsoFlagType

-- 原版 45 度：圖集、起點、RoofGroup、逐格型別（scripts/verify_local.py 對照 newtiledefinitions.tiles）。
-- T/t：擋雨／不擋雨的 WestRoofT；e：WestRoofT 屋簷；f/g：地板／只帶群組的配件；.：不動。
local rows = {
    { "roofs_01", 0, "1", "TTTTTTeeTTTTTTtt....eeffTTTTTTee" },
    { "roofs_01", 32, "2", "TTTTTTeeTTTTTTtt....eeffTTTTTTee" },
    { "roofs_01", 64, "1", "tttttttt" },
    { "roofs_01", 72, "2", "tttttttt" },
    { "roofs_01", 80, "1", "TTTTTTTTTTgggg" },
    { "roofs_01", 96, nil, "TTTTTTTTtt....ttTTTTTTTTTTTTTTTTTTTTTTTT" },
    { "roofs_02", 0, "3", "TTTTTTeeTTTTTTtttt..eeffTTTTTTee" },
    { "roofs_02", 32, "4", "TTTTTTeeTTTTTTtt..ggeeffTTTTTT" },
    { "roofs_02", 64, "3", "tttttttt" },
    { "roofs_02", 78, "4", "tt" },
    { "roofs_02", 80, "3", "TTTTTTTTTTgggg..TTTTTTTTTTTTTTTT" },
    { "roofs_02", 112, nil, "TTTTTTTTTTTTTTTT" },
    { "roofs_03", 0, "5", "TTTTTTeeTTTTTTtttt..eeffTTTTTTee" },
    { "roofs_03", 32, "6", "TTTTTTeeTTTTTTtttt..eeffTTTTTTee" },
    { "roofs_03", 70, "5", "ttTTTTTTTT..........gggg" },
    { "roofs_03", 102, "6", "ttTTTTTTTT..........gggg" },
    { "roofs_04", 0, "7", "TTTTTTeeTTTTTTtttt..eeffTTTTTTee" },
    { "roofs_04", 32, "8", "TTTTTTeeTTTTTTttggggeeffTTTTTTee" },
    { "roofs_04", 64, nil, "tt" },
    { "roofs_04", 70, "7", "ttTTTTTTTT..........gggg" },
    { "roofs_04", 102, "8", "ttTTTTTTTT" },
    { "roofs_05", 0, "9", "TTTTTTeeTTTTTTtt....eeffTTTTTTee" },
    { "roofs_05", 32, "10", "TTTTTTeeTTTTTTtt....eeffTTTTTTee" },
    { "roofs_05", 64, "9", "tttttttt" },
    { "roofs_05", 72, "10", "tttttttt" },
    { "roofs_05", 80, "9", "TTTTTTTTTTgggg" },
    { "roofs_05", 94, nil, "tt" },
    { "roofs_05", 96, "9", "TTTTTTTTTTTTTTTT" },
    { "roofs_05", 112, "10", "TTTTTTTTTTgggg" },
    { "roofs_05", 126, nil, "tt" },
    { "roofs_05", 128, "10", "TTTTTTTTTTTTTTTT" },
    { "roofs_05", 144, nil, "TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT" },
}

local function restore(manager)
    local previous = B.showRoofTiles
    B.showRoofTiles = nil
    if not getActivatedMods():contains("ShowRoof") then return end
    local named, server = manager:getNamedMap(), isServer()
    local fixed, skipped = 0, 0
    local function tile(name, group, kind)
        local spr = named:containsKey(name) and named:get(name)
        local p = spr and spr:getProperties()
        if p and spr:getType() == T.MAX and not p:has("RoofGroup") and not p:has(F.isEave)
                and p:has("SnowTile") and p:has(F.solidfloor) == (kind == "f")
                and p:has(F.ForceAmbient) == (kind ~= "f") and p:has(F.BlockRain) == (kind == "T" or kind == "g") then
            if group then p:set("RoofGroup", group) end
            if kind == "e" then p:set(F.isEave) end
            fixed = fixed + 1
            if kind == "f" or kind == "g" then return end
            spr:setTileType(T.WestRoofT)
        elseif not (spr and previous and previous[spr] and spr:getType() == T.WestRoofT) then
            -- 同一份定義再次觸發只保留原來的顯示名單，不接管別的 MOD 的斜屋頂。
            skipped = skipped + 1
            return
        end
        if not server then
            B.showRoofTiles = B.showRoofTiles or {}
            B.showRoofTiles[spr] = true
        end
    end
    for _, row in ipairs(rows) do
        for i = 1, #row[4] do
            local kind = row[4]:sub(i, i)
            if kind ~= "." then tile(row[1] .. "_" .. (row[2] + i - 1), row[3], kind) end
        end
    end
    -- 30 度十套都是 15 列，每列前六格，沒有 RoofGroup 或屋簷。
    for n = 1, 10 do
        local prefix = (n < 10 and "roofs_30_0" or "roofs_30_") .. n .. "_"
        for start = 0, 112, 8 do
            for i = start, start + 5 do tile(prefix .. i, nil, "T") end
        end
    end
    print("[MinidoracatBuilderFor42] ShowRoof: fixed " .. fixed .. ", skipped " .. skipped)
end
Events.OnLoadedTileDefinitions.Add(restore)
