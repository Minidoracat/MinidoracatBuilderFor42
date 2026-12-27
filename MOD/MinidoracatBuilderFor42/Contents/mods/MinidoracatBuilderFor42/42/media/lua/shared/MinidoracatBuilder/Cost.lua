-- 成本（設計稿「材料」，已定）：有原版拆解材質的照拆解產出推算，取每一輪都中的上限，所以不低於拆掉或拿起來
-- 再拆換到的；沒有的照種類給基本價（比照原版同類建造配方），再依 MaterialType 換材料。兩端共用：客戶端顯示，伺服器扣料。
-- 一格的成本＝{ items = { [fullType] = 數量 }, tools = { ItemTag 欄位名, ... }, perkOf = { [fullType] = 技能名或 false },
-- chanceOf = { [fullType] = 原版拆解定義的 baseChance（照機率退料的材料才有） }, fee = { [fullType] = 拆了不退的數量 }, back,
-- scrap（true＝照原版拆解產出收；false＝照種類基本價）, uses = { [耗材鍵] = 次數 }（硬核「原版材料」，見 USES；天然地面的袋子，見 GROUND） }；
-- 多格每格各算一次。
require "MinidoracatBuilder/Rules"
require "MinidoracatBuilder/Sets"

MinidoracatBuilder = MinidoracatBuilder or {}
local Cost = MinidoracatBuilder.Cost or {}
MinidoracatBuilder.Cost = Cost

local PLANK, NAILS = "Base.Plank", "Base.Nails"
-- 木頭（預設）。出處：media/scripts/generated/entities/walls/*.txt、furniture/entity_wood_windowglass.txt
local WOOD = {
    floor = { [PLANK] = 1, [NAILS] = 1 },                                   -- WoodFloorLvl1
    wall = { [PLANK] = 4, [NAILS] = 6 },                                    -- WoodenWallFrame＋WoodenWallLvl1
    post = { [PLANK] = 1, [NAILS] = 1 },                                    -- WoodenPole（使用者 2026-12-02 選：柱子不擋格邊，不照牆）
    windowFrame = { [PLANK] = 4, [NAILS] = 6 },                             -- WoodenWallFrame＋WoodenWindowFrameLvl1
    doorFrame = { [PLANK] = 4, [NAILS] = 4 },                               -- WoodDoorFrameLvl1
    fence = { [PLANK] = 2, [NAILS] = 2 },                                   -- WoodFenceLvl1
    door = { [PLANK] = 4, [NAILS] = 4, ["Base.Hinge"] = 2, ["Base.Doorknob"] = 1 }, -- WoodenDoorLvl1
    window = { ["Base.GlassPanel"] = 4, [PLANK] = 2, [NAILS] = 4 },         -- Wooden_Windows
    solid = { [PLANK] = 2, [NAILS] = 2 },
    stairs = { [PLANK] = 13, [NAILS] = 8 },                                 -- Wood_Stairs（整組，stairs/entity_carpentry_stairs.txt）
    roof = { [PLANK] = 1, [NAILS] = 2 },                                    -- 原版沒有屋頂配方：比照木地板，斜面多一根釘子
    ramp = { [PLANK] = 1, [NAILS] = 1 },                                    -- 坡道每片：原版沒有配方，照木地板（維持現價）
}
-- 照木頭收的家具、容器（沒有拆解材質，MaterialType 不是金屬；磚石沒有家具配方也照木頭）照原版搬運重量
-- （PickUpWeight／10 公斤，沒寫當 5 公斤，ISMoveableSpriteProps.lua:148-149）分三級（使用者 2026-10-27 選）：
-- ≤2 公斤 1＋1、≤5 公斤 2＋2、其餘 4＋4。杯子、書這類小東西不跟衣櫃同價。金屬家具、容器照 METAL 不分級（使用者 2026-10-27 確認）。
local BY_WEIGHT = { { [PLANK] = 1, [NAILS] = 1 }, { [PLANK] = 2, [NAILS] = 2 }, { [PLANK] = 4, [NAILS] = 4 } }
local function weightTier(p)
    local kg = (tonumber(p:get("PickUpWeight")) or 50) / 10
    if kg <= 2 then return 1 end
    if kg <= 5 then return 2 end
    return 3
end
local SMALL = { [PLANK] = 1, [NAILS] = 1 } -- 掛牆物、窗上物件、地面覆蓋、牆面疊圖、附著物、疊圖
local EAVE = { [PLANK] = 1, [NAILS] = 1 }  -- 屋簷：isEave 是旗標（IsoFlagType.java:109），字串鍵查不到
-- 燈：原版沒有建造配方。沒有拆解材質的收電子零件與電線各 1、要螺絲起子、給電工經驗
local LIGHT_BASE = { ["Base.ElectronicsScrap"] = 1, ["Base.ElectricWire"] = 1 }
-- 帶 lightR 的燈都裝著燈泡（IsoLightSwitch 的燈泡欄位預設 Base.LightBulb，IsoLightSwitch.java:53）：每片另收 1 個，不給經驗。
-- 能搬的原版拿得下來（canBeModified，:76-79）；不能搬的拿不下、也不會燒掉（:683），拆除時燈泡還在才退（Dismantle.lightRefund）
local BULB = "Base.LightBulb"
Cost.BULB = BULB
-- 不能搬的金屬路燈（整個 tileset：原版 lighting_outdoor_01、UMCTP 的 lighting_outdoor_tk_01）另收鐵管 2，不給經驗（不是電工的
-- 材料）。原版沒有路燈配方，數量比照鐵管柵欄門（收 3–5 根，entities/walls/entity_metal_polefencegate*.txt）
local STREET_LIGHT = { lighting_outdoor_01 = true, lighting_outdoor_tk_01 = true }
local PIPE = "Base.MetalPipe"
-- 窗簾：床單 1 張，長窗簾（CurtainSound=Long）2 張；不要工具、不給經驗。任何 IsoCurtain 都能用原版「移除窗簾」
-- 拿回 1 張床單（IsoCurtain.removeSheet；ISWorldObjectContextMenu.lua:2234-2271），所以倍率低於 1 也照 1 收
local CURTAIN, LONG_CURTAIN = { ["Base.Sheet"] = 1 }, { ["Base.Sheet"] = 2 }
-- 布料（使用者 2026-12-02 選；原版拆布料沒有產出，Fabric 的拆解定義是空的）：不要工具、不給經驗、不要技能。
--   地毯（MoveType=FloorRug，Material 是 Fabric 或沒寫；垃圾堆也是 FloorRug，材質是鋁罐、塑膠袋、紙，不算）、不能搬的地毯地板、
--   MaterialType=Fabric 的小東西（布幕、簾頭）：床單 1。布做的家具（第一個 Material 是 Fabric）照搬運重量（同 BY_WEIGHT）：
--   床單 1、床單 2、更重的還有骨架：木板 2＋釘子 2＋床單 2，照木頭要鐵鎚、木板釘子給木工。帳篷牆不改（不讓布變成便宜的擋屍牆）
local SHEET = "Base.Sheet"
local RUG = { [SHEET] = 1 }
local CLOTH = { { [SHEET] = 1 }, { [SHEET] = 2 }, { [PLANK] = 2, [NAILS] = 2, [SHEET] = 2 } }
-- 磚石：BrickWall／BrickFloor 等。原版另收的黏土漿、混凝土是照次數用的桶子，硬核「原版材料」打開時才收（Cost.USES）
local MASONRY = {
    floor = { ["Base.ClayTile"] = 4 },
    wall = { ["Base.ClayBrick"] = 4 }, windowFrame = { ["Base.ClayBrick"] = 4 }, doorFrame = { ["Base.ClayBrick"] = 4 },
    fence = { ["Base.ClayBrick"] = 2 }, solid = { ["Base.ClayBrick"] = 2 }, post = { ["Base.ClayBrick"] = 2 }, -- 柱子照柵欄
}
-- 金屬：MetalWallFrame＋MetalWallLvl1 等。焊條、噴槍燃料照次數用，硬核「原版材料」打開時才收（Cost.USES）
local METAL = {
    floor = { ["Base.SmallSheetMetal"] = 1 },
    wall = { ["Base.MetalBar"] = 3, ["Base.SmallSheetMetal"] = 3 },
    post = { ["Base.MetalBar"] = 2 }, -- 柱子照柵欄（使用者 2026-12-02 選）
    windowFrame = { ["Base.MetalBar"] = 3, ["Base.SmallSheetMetal"] = 3 },
    doorFrame = { ["Base.MetalBar"] = 4 }, fence = { ["Base.MetalBar"] = 2 },
    door = { ["Base.SmallSheetMetal"] = 3, ["Base.Hinge"] = 2, ["Base.Doorknob"] = 1 },
    furniture = { ["Base.SmallSheetMetal"] = 2 }, container = { ["Base.SmallSheetMetal"] = 2 },
    solid = { ["Base.SmallSheetMetal"] = 2 },
    stairs = { ["Base.MetalBar"] = 4, ["Base.SmallSheetMetal"] = 6 },     -- Metal_Stairs（stairs/entity_welding_stairs.txt）
}
-- 圓木：原版 LogWall（entities/walls/entity_logwall.txt）圓木 4＋布條或繩子 4（幾種任選一，扣料只認單一物品，不收）、
-- 不用工具、不要技能。工具照原版拆圓木（Material=Log）的鐵鎚：拆除工具和蓋的時候一樣
local LOG = { wall = { ["Base.Log"] = 4 } }
-- 土、草、碎石、沙、黏土地板（DirtFloor／GravelFloor／SandFloor，不用工具）。碎石、泥土（草地）、沙照原版配方扣袋子 1 次
-- （entities/walls/entity_floor_gravel.txt:32 等：item 1 不是整件，一袋 4 次，UseDelta 0.25），用過的袋子也收；原版鏟一格
-- 只回 1 次（ISShovelGround.lua:107-108,120）。黏土地鏟一格回一整袋（:107），收一整袋、拆了不退（Cost.of 記在 fee）
local GROUND = { Dirt = "Base.Dirtbag", Grass = "Base.Dirtbag", Gravel = "Base.Gravelbag", Sand = "Base.Sandbag",
    Clay = "Base.Claybag" }
-- 天然地面自動照次數扣的袋子（Cost.of 記在 uses）
Cost.BAGS = {}
for mt, ft in pairs(GROUND) do
    if mt ~= "Clay" then Cost.BAGS[ft] = true end
end
-- 地板的材質多半只寫在腳步聲（FootstepMaterial），沒有 MaterialType；黏土地只有 FloorMaterial=Clay。
-- FIXED_FOOT 只看不能搬的（能撿起的地磚照 TILE_FEE，技能與耗材照舊）：磁磚照磚石地板、水泥照岩石、地毯照布
local FOOT = { Dirt = "Dirt", Grass = "Grass", Gravel = "Gravel", Sand = "Sand", Metal = "Metal" }
local FIXED_FOOT = { Ceramic = "Ceramic", Concrete = "Concrete", Carpet = "Fabric" }
local TOOLS = { wood = { "HAMMER" }, masonry = { "MASONS_TROWEL" }, metal = { "BLOW_TORCH", "WELDING_MASK" }, ground = {},
    electric = { "SCREWDRIVER" }, cloth = {}, log = { "HAMMER" } }
local MASONRY_TYPES = { Brick = true, Stone = true, Cinderblock = true, Concrete = true, Ceramic = true }
-- 照拆解價收的：工具照原版拆第一個 Material 要的主工具（原版 hasScrapTool 只看 self.material，
-- ISMoveableSpriteProps.lua:3986-4015；定義 ISMoveableDefinitions.lua:388-541）。噴槍另要焊接面罩（原版第二組工具）；
-- 拆木頭第二組的鋸子、拆門第二組的螺絲起子照使用者 2026-10-27 的選擇不加。沒有定義、主工具不在這張表
-- （MOD 自訂的工具）時照 MaterialType 那套；定義的主工具是空的（沙包、窗簾）原版不用工具，這裡也不用。
local SCRAP_TOOL = { ["Base.Hammer"] = { "HAMMER" }, ["Base.Screwdriver"] = { "SCREWDRIVER" },
    ["Base.BlowTorch"] = { "BLOW_TORCH", "WELDING_MASK" } }
local function scrapTools(def)
    local list = def and def.tools
    if not list then return nil end
    if #list == 0 then return {} end
    for _, ft in ipairs(list) do -- 原版把工具展開成同標籤的所有物品（parseItemTypes，ISMoveableDefinitions.lua:31-44）
        if SCRAP_TOOL[ft] then return SCRAP_TOOL[ft] end
    end
    return nil
end
-- 電器（任一 Material 的拆解技能是電工）另收 1 個電子零件，拆了不退；多格的每一格各收（使用者 2026-10-27 選並確認）。
local ESCRAP = "Base.ElectronicsScrap"
-- 經驗（使用者 2026-10-27 決定：不要求技能，照材質給；技能選 B）：每付一件材料 5 點，給「拆掉時決定這件退不退」的
-- 技能。有拆解材質的，原版每個 Material 照自己拆解定義的技能擲退料機率（ISMoveableSpriteProps.lua:3318-3324、
-- getChanceByDef :3834-3838），所以每種材料給產出它的那個 Material 的技能（例：Electric 電工、Brick 砌磚、
-- 金屬類焊接，其餘木工）。不照 MaterialType：退料機率看的是產出它的 Material 的技能。
-- 同一種材料兩個 Material 的技能不同時不給。
-- 原版拆解給被動技能的（PASSIVE：力量、體能、Perks.MAX）不給，照基本價收的石塊、床單（FREE）也不給（使用者 2026-12-02 選）。
-- 沒有拆解材質的照工具那套材質；土、碎石、沙地板照原版不給（entity_floor_dirt／gravel／sand 沒有 xpAward）。
-- 5 點和原版一級木地板一樣（WoodFloorLvl1：1 木板＋1 釘子給 Woodwork 10，
-- scripts/generated/entities/walls/entity_wood_floorlvl1.txt）。照付的件數算：倍率改了經驗跟著改，沒付材料
-- （建造作弊；倍率 0 時不照拆解價收的）就沒有。拆掉可能把付的料全拿回的不給（back）。
-- 照機率退料的再乘上「拆掉時這件退不回來的機率」（使用者 2026-10-27 選）：原版退料率＝10＋技能等級×10
-- ＋baseChance（getChanceByDef，ISMoveableSpriteProps.lua:3834-3849）。等級看蓋的人蓋的當下（Cost.xp 的 player）。
-- 本工具拆除的（Cost.refund 的 "builder"）每項退 1..v 件、不看技能，經驗照平均拿不回的 (v − 1) / 2 件給（uniform，
-- 使用者 2026-10-28 選；付 1 件的一定全退，不給）。電器費那幾件拆了不退，不打折。
local PERK = { wood = "Woodwork", masonry = "Masonry", metal = "MetalWelding", electric = "Electricity", log = "Woodwork" }
local XP_PER_ITEM = 5
local PASSIVE = { MAX = true, Strength = true, Fitness = true }
local FREE = { ["Base.Stone2"] = true, [SHEET] = true }

-- 硬核「需要技能」（沙盒 RequireSkill，使用者 2026-11-01 選兩個開關）：照原版 42.21 同類配方的技能等級
-- （scripts/generated/entities/walls、stairs；Wooden_Windows 木工 5、Wood_Stairs 木工 6、Metal_Stairs 焊接 5、
-- BrickFenceLvl2 石工 5）。屋頂沒有配方，照木牆；圓木牆照原版 LogWall 不要求。種類照「實際照哪一套收」：沒有對應配方、
-- 改照木頭收的照木頭。
local SKILL = {
    wood = { floor = 1, wall = 2, post = 2, windowFrame = 2, doorFrame = 2, fence = 3, door = 3, window = 5, stairs = 6,
        roof = 2, ramp = 1 },
    masonry = { wall = 2, post = 2, windowFrame = 2, doorFrame = 2, fence = 5 },
    metal = { wall = 3, post = 3, windowFrame = 3, doorFrame = 3, door = 3, fence = 3, stairs = 5 },
}
-- 家具、容器、實心物件原版沒有對應配方：照搬運重量三級（同 BY_WEIGHT）要 1、3、5 級，金屬的一律焊接 3（原版家具
-- 配方木工 1–7）；能搬的植物照原版拆解收料的同上。其他種類（掛牆物、疊圖、窗簾、燈、地面覆蓋、草）不要求；
-- 水井、手壓水泵、其他能搬的植物照 fixedPrice
local WEIGHED = { furniture = true, container = true, solid = true, plant = true }
local SKILL_BY_WEIGHT = { 1, 3, 5 }
-- 硬核「原版材料」（沙盒 RecipeMaterials）：原版配方裡照次數用的耗材，扣次數、不寫進退料表（拆了不退）、不給經驗。
-- 鍵：tag:base:concrete＝帶 base:concrete 標籤的桶子（黏土漿、混凝土，鐵桶木桶都算，一桶 4 次）；
-- 噴槍 10 次、焊條 20 次（scripts/generated/items/drainable.txt 的 UseDelta）。
Cost.CONCRETE, Cost.TORCH, Cost.RODS = "tag:base:concrete", "Base.BlowTorch", "Base.WeldingRods"
local CONCRETE, TORCH, RODS = Cost.CONCRETE, Cost.TORCH, Cost.RODS
local USES = {
    masonry = { wall = { [CONCRETE] = 2 }, post = { [CONCRETE] = 1 }, windowFrame = { [CONCRETE] = 2 },
        doorFrame = { [CONCRETE] = 2 }, fence = { [CONCRETE] = 1 }, floor = { [CONCRETE] = 1 } },
    metal = { -- 牆＝MetalWallFrame（噴槍 1、焊條 2）＋MetalWallLvl1（噴槍 4、焊條 4）；柱子照柵欄
        wall = { [TORCH] = 5, [RODS] = 6 }, post = { [TORCH] = 2, [RODS] = 2 }, windowFrame = { [TORCH] = 5, [RODS] = 2 },
        doorFrame = { [TORCH] = 4, [RODS] = 4 }, door = { [TORCH] = 4, [RODS] = 4 }, fence = { [TORCH] = 2, [RODS] = 2 },
        floor = { [TORCH] = 1, [RODS] = 1 }, stairs = { [TORCH] = 4, [RODS] = 4 } },
}
-- 固定價（使用者 2026-11-13 選新種類）：items 照倍率乘、uses 是硬核耗材（同 USES）、perk 是經驗與硬核技能（level）的技能，
-- noXp 的材料不給經驗。
-- 水井（camping_01_16）：原版沒有配方。井壁算四段，每段照原版石櫃 Stone_Cabinet（entities/furniture/entity_stone_cabinet.txt：
--   石塊 10、扁石 2、黏土漿或混凝土 1 次、石工）：石塊 40、扁石 8、硬核耗材黏土漿或混凝土 4 次；另收打水用的繩子 1、水桶 1
--   （Base.Bucket：原版戰利品表與黏土漿、混凝土桶用完後換回的都是它，drainable.txt 的 ReplaceOnDeplete）。工具：鏟子挖井
--   ＋抹刀砌井壁。技能照石工 4（介於石牆 2 與石柵欄 5 之間）。石塊、扁石不給經驗（使用者裁定），其餘照本工具拆除的規則給。
-- 手壓水泵（camping_01_64..67）：件數是本工具自己定的設計值（原版沒有這個配方）：鐵管 6 當井管、小鐵片 4 當泵身、螺絲 6；
--   工具照本工具的金屬類（TOOLS.metal：噴槍＋面罩）；硬核耗材與技能照原版金屬樓梯（噴槍 4 次、焊條 4 次、金工 5，
--   stairs/entity_welding_stairs.txt:40-48）。
-- 鏟子照標籤 base:diggrave（ItemTag.java:108 DIG_GRAVE：原版只有 Shovel、Shovel2、SpadeForged、SpadeWood、EntrenchingTool
--   帶；base:digplow 另含園藝叉、鋤頭、抹刀、十字鎬，只給種植物用）。水井、水泵都是本工具拆除（builder）。
-- 水面（kind water，使用者 2026-11-13 選 cost=shovel）：只要鏟子，不收料、不給經驗、不要技能，倍率不影響；填平也只要鏟子、不退料。
-- 草與野花（Rules.isGrass）、牆上的藤蔓（掛牆物帶 canBeRemoved、拆不出東西，原版只有 f_wallvines）：草屑 3、不要工具、不給經驗。原版「移除草」
--   一格給 2–3 個（ISRemoveGrass.lua:52 ZombRand(2,4)）；移除牆藤不給東西（ISRemoveBush.lua:126-140），比照草。
--   本工具拆除退 1..3；倍率低於 1 也照 1 收（floor）
local WELL_PRICE = { items = { ["Base.Stone2"] = 40, ["Base.FlatStone"] = 8, ["Base.Rope"] = 1, ["Base.Bucket"] = 1 },
    tools = { "DIG_GRAVE", TOOLS.masonry[1] }, perk = PERK.masonry, level = 4, uses = { [CONCRETE] = 4 },
    noXp = { ["Base.Stone2"] = true, ["Base.FlatStone"] = true } }
local PUMP_PRICE = { items = { [PIPE] = 6, ["Base.SmallSheetMetal"] = 4, ["Base.Screws"] = 6 }, tools = TOOLS.metal,
    perk = PERK.metal, level = SKILL.metal.stairs, uses = USES.metal.stairs }
local WATER_PRICE = { items = {}, tools = { "DIG_GRAVE" } }
-- 挖地下室（kind dig，使用者 2026-11-25）：每格只要鏟子、不給經驗、不要技能；入口的木樓梯另照樓梯收（Cost.forCells）
local DIG_PRICE = { items = {}, tools = { "DIG_GRAVE" } }
local GRASS_PRICE = { items = { ["Base.GrassTuft"] = 3 }, tools = {}, floor = true }
-- 能搬的觀賞植物（使用者 2026-12-02 選，issue #16）：照原版移除植物拿到的收枝葉，照搬運重量三級（同 BY_WEIGHT）：
--   草屑 3（同草）、樹枝 1＋嫩枝 1（原版移除樹叢一叢：嫩枝必給、樹枝一半機率，ISRemoveBush.lua:144-152）、樹枝 2＋嫩枝 2。
--   種在地上的（MoveType=Vegitation）要挖土工具：原版撿起、放下植物認的鏟子類（ISMoveableDefinitions.lua:9 Shovel＝
--   base:digplow）；硬核技能照原版放下的檢查（圖塊 PickUpLevel 比工具定義的技能，ISMoveableSpriteProps.lua:485-494；
--   Shovel 工具定義是 Farming，ISMoveableDefinitions.lua:315），沒寫或 0 不要求。盆栽不要工具、不要技能，
--   第二、三級另收泥土袋 1（盆裡的土）。都不給經驗。原版拆解有產出的植物照拆解價（不然付枝葉、拆出別的料）
local TWIG, BRANCH, DIRT = "Base.Twigs", "Base.TreeBranch2", "Base.Dirtbag"
local PLANT_PRICE = {
    rooted = {
        { items = { ["Base.GrassTuft"] = 3 }, tools = { "DIG_PLOW" }, rooted = true },
        { items = { [BRANCH] = 1, [TWIG] = 1 }, tools = { "DIG_PLOW" }, rooted = true },
        { items = { [BRANCH] = 2, [TWIG] = 2 }, tools = { "DIG_PLOW" }, rooted = true },
    },
    pot = {
        { items = { ["Base.GrassTuft"] = 3 }, tools = {} },
        { items = { [BRANCH] = 1, [TWIG] = 1, [DIRT] = 1 }, tools = {} },
        { items = { [BRANCH] = 2, [TWIG] = 2, [DIRT] = 1 }, tools = {} },
    },
}
-- 樹（issue #21）：照圖塊 tree 屬性（1..8）給固定價，逐品不低於原版砍倒最大產出（IsoTree.dropWood，IsoTree.java:769-836）
-- 且每個尺寸至少一品多 1，倍率低於 1 照 1 收（floor = true）。要挖土工具 DIG_PLOW，不給經驗、不要技能。認不出尺寸照最貴（8）算
local TREE_SMALL = { items = { [BRANCH] = 3, [TWIG] = 1, ["Base.Splinters"] = 1 }, tools = { "DIG_PLOW" }, floor = true }
local TREE_PRICE = {
    [1] = TREE_SMALL,
    [2] = TREE_SMALL,
    [3] = { items = { ["Base.Log"] = 2, ["Base.Sapling"] = 1, [BRANCH] = 2, [TWIG] = 2, ["Base.Splinters"] = 1 }, tools = { "DIG_PLOW" }, floor = true },
    [4] = { items = { ["Base.Log"] = 3, [BRANCH] = 3, [TWIG] = 3, ["Base.Splinters"] = 1 }, tools = { "DIG_PLOW" }, floor = true },
    [5] = { items = { ["Base.Log"] = 4, [BRANCH] = 4, [TWIG] = 4, ["Base.Splinters"] = 1 }, tools = { "DIG_PLOW" }, floor = true },
    [6] = { items = { ["Base.Log"] = 5, ["Base.LargeBranch"] = 1, ["Base.Sapling"] = 1, [BRANCH] = 5, [TWIG] = 5, ["Base.Splinters"] = 1 }, tools = { "DIG_PLOW" }, floor = true },
    [7] = { items = { ["Base.Log"] = 6, ["Base.LargeBranch"] = 2, ["Base.Sapling"] = 2, [BRANCH] = 6, [TWIG] = 6, ["Base.Splinters"] = 1 }, tools = { "DIG_PLOW" }, floor = true },
    [8] = { items = { ["Base.Log"] = 8, ["Base.LargeBranch"] = 4, ["Base.Sapling"] = 4, [BRANCH] = 8, [TWIG] = 8, ["Base.Splinters"] = 1 }, tools = { "DIG_PLOW" }, floor = true },
}
-- 粗圓木柵欄（crafted_04_114、_117、_118；issue #7）：屬性寫木頭＋螺絲（Material=Wood、Material2=Screws），照拆解價會收
--   木板、螺絲。照原版同款 LogFence（entities/fences_low/entity_logfence.txt：圓木 2＋綁料 2、BuildWallNoTool、沒有
--   SkillRequired）收圓木 2；綁料同圓木牆（LOG）不收。同一套的轉角柱 crafted_04_119 照原版 LogFence 的柱子收圓木 1
--   （entity_logfence.txt:30；使用者 2026-12-02 選柱子價時一起改，技能照木柱）。柵欄不要工具、不要技能，經驗照本工具拆除的規則給木工
-- 金屬框的窗（fixtures_windows_metal_*，分類是窗的；issue #7）：屬性只寫 MaterialType=Glass，照木窗會收木板、釘子。原版
--   沒有配方：玻璃板 4（同木窗）＋鐵條 2、工具、技能、硬核耗材照金屬柵欄（METAL.fence）。不用窗框的窗不走這裡，照樣收窗框＋窗
--   （圖塊包在這一族加整面玻璃時才碰得到；審查 1205）
local LOG_FENCE = { crafted_04_114 = true, crafted_04_117 = true, crafted_04_118 = true }
local LOG_FENCE_PRICE = { items = { ["Base.Log"] = 2 }, tools = {}, perk = PERK.log }
local LOG_POST_PRICE = { items = { ["Base.Log"] = 1 }, tools = {}, perk = PERK.log, level = SKILL.wood.post }
local METAL_WINDOW_PRICE = { items = { ["Base.GlassPanel"] = 4, ["Base.MetalBar"] = 2 }, tools = TOOLS.metal,
    perk = PERK.metal, level = SKILL.metal.fence, uses = USES.metal.fence }
-- 浴室玻璃隔板（卡 #661）：屬性寫 Material=Glass、MaterialType=Plastic，照疊圖的木價會收木板、釘子。一片玻璃加金屬框，
-- 照玻璃欄杆（GLASS.fence）的料與工具；疊圖不要技能、不收硬核耗材
local SHOWER_PANE = { fixtures_bathroom_01_34 = true, fixtures_bathroom_01_35 = true }
local SHOWER_PANE_PRICE = { items = { ["Base.GlassPanel"] = 1, ["Base.MetalBar"] = 1 }, tools = TOOLS.metal, perk = PERK.metal }
-- 紅色橫管（issue #40）：屬性沒寫材質，照疊圖的木價會收木板、釘子。照同組小號水管的拆解價收，工具也一樣
local RED_PIPE = { industry_02_20 = true, industry_02_21 = true }
local RED_PIPE_PRICE = { items = { [PIPE] = 1 }, tools = TOOLS.metal, perk = PERK.metal }
local scrapInto -- 定義在下面（拆解價）
local function fixedPrice(kind, spr)
    if kind == "well" then -- 有限水的圖照原版那張（Rules.wellBase）
        local name = spr:getName()
        return (MinidoracatBuilder.Rules.wellBase(name) or name) == "camping_01_16" and WELL_PRICE or PUMP_PRICE
    end
    if kind == "water" then return WATER_PRICE end
    if kind == "dig" then return DIG_PRICE end
    if kind == "tree" then return TREE_PRICE[MinidoracatBuilder.Rules.treeSize(spr:getName(), spr:getProperties()) or 8] end
    local name = spr:getName()
    if LOG_FENCE[name] then return LOG_FENCE_PRICE end
    if name == "crafted_04_119" then return LOG_POST_PRICE end
    if SHOWER_PANE[name] then return SHOWER_PANE_PRICE end
    if RED_PIPE[name] then return RED_PIPE_PRICE end
    if kind == "window" and name and name:sub(1, 23) == "fixtures_windows_metal_"
        and not MinidoracatBuilder.Rules.framedWindow(spr) then
        return METAL_WINDOW_PRICE
    end
    local p = spr:getProperties()
    if MinidoracatBuilder.Rules.isGrass(kind, p)
        or (kind == "wallObject" and p:has(IsoFlagType.canBeRemoved) and not scrapInto(kind, p, {}, {})) then
        return GRASS_PRICE
    end
    if kind == "plant" and not scrapInto(kind, p, {}, {}) then
        return PLANT_PRICE[p:get("MoveType") == "Vegitation" and "rooted" or "pot"][weightTier(p)]
    end
    return nil
end
-- 石頭（MaterialType=Stone；使用者 2026-12-02 選，兩種模式都收）：石牆照原版 StoneWall 收石磚，不收紅磚；石雕、石座與岩石地板
-- 收石塊 4（ROCK），不能搬的水泥地板也是。柱子照磚石柱（MASONRY.post）
local ROCK = { ["Base.Stone2"] = 4 }
local STONE = { wall = { ["Base.StoneBlock"] = 6 }, windowFrame = { ["Base.StoneBlock"] = 5 },
    doorFrame = { ["Base.StoneBlock"] = 4 }, solid = ROCK, floor = ROCK }
-- 玻璃（MaterialType=Glass，原版沒有配方）：只換木價裡沒有玻璃的種類。窗（Wooden_Windows）本來就收玻璃板 4，所以玻璃的窗、
-- 牆型窗照木窗框＋木窗；柱子照木柱（商場玻璃柱 location_shop_mall_01_27）。as＝工具、技能、耗材照哪一族：
--   roof／floor：玻璃屋頂（透光）與它的平面片，木屋頂把木板換成玻璃板，釘子、鐵鎚照舊；屋簷照屋簷價換
--   fence：商場玻璃欄杆，玻璃板 1＋鐵條 1，照金屬欄杆
--   wall：店面、手扶梯的玻璃牆，原版金屬牆框 MetalWallFrame（鐵條 3、噴槍 1、焊條 2，walls/entity_metal_wallframe.txt）
--     裝玻璃板 4（同一扇木窗）
local GLASS_PANEL = "Base.GlassPanel"
local GLASS = {
    roof = { items = { [GLASS_PANEL] = 1, [NAILS] = 2 }, as = "wood" },
    floor = { items = { [GLASS_PANEL] = 1, [NAILS] = 1 }, as = "wood" },
    fence = { items = { [GLASS_PANEL] = 1, ["Base.MetalBar"] = 1 }, as = "metal" },
    wall = { items = { [GLASS_PANEL] = 4, ["Base.MetalBar"] = 3 }, as = "metal", uses = { [TORCH] = 1, [RODS] = 2 } },
}
local GLASS_EAVE = { [GLASS_PANEL] = 1, [NAILS] = 1 }
-- 補 MaterialType（Workshop 2026-11-05 Thiefman256）：原版 tiledef 大多沒寫 MaterialType，下面這些的屬性裡也沒有能分辨
-- 玻璃、圓木、金屬的欄位，伺服器又沒有貼圖，只能照圖名列。key＝圖名或整個 tileset；family 開頭先查，優先於圖塊屬性與
-- 同一套繼承。拆除工具照 Cost.of 跟著換（Dismantle.tools）
local MATERIAL = { roofs_30_04 = "Glass" } -- 整套玻璃屋頂
local function setMaterial(mt, tileset, list)
    for _, r in ipairs(list) do
        local a, b = r, r
        if type(r) == "table" then a, b = r[1], r[2] end
        for i = a, b do MATERIAL[tileset .. "_" .. i] = mt end
    end
end
setMaterial("Glass", "roofs_02", { { 32, 47 }, { 50, 61 }, 78, 79 }) -- RoofGroup=4，含帶 transparentFloor 的平面片 54、55
setMaterial("Glass", "roofs_shallow_01", { { 96, 119 } })
setMaterial("Metal", "lighting_outdoor_01", { 4, 16, 17, 52, 55 }) -- 沒有燈頭的光桿
setMaterial("Glass", "location_shop_mall_01", { 26, { 58, 61 }, 88, 89, 92, 104, 107, 108 }) -- 玻璃欄杆
setMaterial("Brick", "location_shop_mall_01", { { 28, 31 }, 56, 57 }) -- 磚花台、磚矮牆
-- 白牆門框：這張表不是一列 8 格的排法，同一套繼承（Sets.wallMaterial）會算到鐵柵牆 18 的 Metal_Light；照同一張表的牆 0–2
setMaterial("Cinderblock", "location_shop_mall_01", { 16, 17 })
setMaterial("Log", "walls_logs", { { 16, 33 }, { 56, 73 } }) -- 圓木屋、立木屋的山牆（窗框、門框照拆解價，不動）
setMaterial("Metal", "fixtures_railings_01", { 16, 17, 19, 20, 22, 23, 38 }) -- 鐵欄杆（39 是柱子，照木柱）
-- 工地管欄杆（issue #7）：沒有 Material、MaterialType，照金屬柵欄
setMaterial("Metal", "construction_01", { { 32, 39 }, { 44, 47 } })
local EMPTY = {}
-- 能撿起的地磚、地毯（地板、能搬、MoveType=FloorTile；使用者 2026-11-12 選 tiles=mat）：原版撿起時那一格留下木底板
-- （ISMoveableSpriteProps.lua:1465-1477），所以分兩部分收：木底板（木地板價，照一般地板寫進退料，倍率低於 1 也照 1 收）
-- ＋照第一個 Material 的材質料（記在 fee：不寫進退料，經驗照件數全給，倍率照乘）。布面 Fabric 床單 1；磚 Brick
-- 黏土瓦 4（同磚石地板）、另要抹刀；木頭、沒寫 Material 與其他材質再一份木板釘子。不照拆解價收；技能、硬核耗材照舊看 family
local TILE_FEE = { Fabric = { ["Base.Sheet"] = 1 }, Brick = MASONRY.floor }
local TILE_OTHER = { [PLANK] = 1, [NAILS] = 1 }
local TILE_TOOLS = { Brick = { "HAMMER", "MASONS_TROWEL" } }
local TILE_PERK = { Brick = "Masonry" }
local function floorTile(kind, p)
    return kind == "floor" and p:has("IsMoveAble") and p:get("MoveType") == "FloorTile"
end

function Cost.isFloorTile(kind, spr)
    local p = spr and spr:getProperties()
    return p ~= nil and floorTile(kind, p)
end

local function recipeOn()
    local s = SandboxVars and SandboxVars.MinidoracatBuilder
    return s ~= nil and s.RecipeMaterials == true
end

-- 這種物品的腳本，沒有就 nil。FindItem 對認不得的模組會退回 Base 的同名物品（ScriptManager.java:1399-1427），全名要對得上
function Cost.itemOf(ft)
    local item = getScriptManager():FindItem(ft)
    return item and item:getFullName() == ft and item or nil
end

-- Cost.drain[fullType]＝一件全新的有幾次，不能分次用的（和耗材的標籤鍵）是 false。算法同 DrainableComboItem.getMaxUses（:66-68；
-- 腳本給的是單精度，除出來可能差一點點，先補回）。查過的記住：物品腳本開場載完就不變
Cost.drain = setmetatable({}, { __index = function(t, ft)
    local item = not ft:find(":", 1, true) and Cost.itemOf(ft) or nil
    local n = item and item:isItemType(ItemType.DRAINABLE) and math.floor(1 / item:getUseDelta() + 1e-5) or false
    rawset(t, ft, n)
    return n
end })
-- 管理員能不能把這種材料寫成照次數收（Items 的「-use」，卡 #661；Policy.validate 與管理面板同一份）：Cost.per[fullType]＝
-- 一件全新的次數，不能的是 false。不收：一件 1 次（和整件一樣）、超過 100 次、拿在手上會自己少的、用完還留著的工具（噴槍、
-- 打火機），以及混凝土桶（硬核照標籤收，兩種桶子混著算）、另有一種物品就叫「它-use」的（寫出來分不清，Policy.read 照那一種讀）
Cost.per = setmetatable({}, { __index = function(t, ft)
    local n = Cost.drain[ft]
    local item = n and Cost.itemOf(ft)
    if n and (n < 2 or n > 100 or item:isUseWhileEquipped() or item:isKeepOnDeplete() or item:hasTag(ItemTag.CONCRETE)
        or Cost.itemOf(ft .. "-use")) then n = false end
    rawset(t, ft, n)
    return n
end })

-- 照圖蓋去不去材料箱拿這種耗材：硬核「原版材料」自動收的那幾種不拿（手上要有），其他（天然地面的袋子、管理員寫成照次數
-- 收的）都拿
local AUTO_USE = { [CONCRETE] = true, [TORCH] = true, [RODS] = true }
function Cost.boxable(key) return not (AUTO_USE[key] and recipeOn()) end

-- 記這種材料的經驗給哪個技能（false＝不給）；已經記了別的技能時改成不給
local function mark(perkOf, ft, pid)
    local cur = perkOf[ft]
    if cur == nil then
        perkOf[ft] = pid
    elseif cur ~= pid then
        perkOf[ft] = false
    end
end

-- 拆解用的主材料 Material 決定的材質：名稱帶 Metal 或原版拆解定義給焊接的（Plumbing、Fridge）歸金屬，Brick／Stone 照名。
-- 先登記的定義才算（ISMoveableDefinitions.lua:129）；Material2／3 是螺絲這類次要材料，不看
local function mainMaterial(p)
    local main = p:get("Material")
    if not main then return nil end
    if main == "Brick" or main == "Stone" then return main end
    if main:find("Metal", 1, true) then return "Metal" end -- SmallMetalPlates 不是 Metal 開頭
    local defs = ISMoveableDefinitions and ISMoveableDefinitions:getInstance()
    local def = defs and defs.getScrapDefinition(main)
    if def and def.perk and tostring(def.perk) == "MetalWelding" then return "Metal" end
    return nil
end

-- MaterialType（撞擊與腳步聲用的材質，iso/enums/MaterialType.java）→ wood／masonry／metal／ground／log；
-- 回 族, MaterialType, byMain（照主材料定的）。先查補表 MATERIAL；再看主材料（mainMaterial）：硬核技能與耗材照實際收的料
-- （指南「照實際收哪一類材料」；issue #7 損壞鐵絲網原本照木頭要木工），所以蓋過 MaterialType 與同一套繼承。
-- 都沒有時看 MaterialType；同一套的柱子、窗框、門框沒有 MaterialType 時照同一套牆的（Sets.wallMaterial；使用者
-- 2026-11-01 選兩種模式都照：原版 46 套磚牆、金屬牆的 174 件原本照木頭收）。地板再看腳步聲（FOOT）、黏土地。
-- 玻璃照 GLASS 那一種的 as，GLASS 沒有的種類照木頭
local INHERIT = { post = true, windowFrame = true, doorFrame = true }
local function family(kind, spr)
    local name = spr:getName()
    local tileset = name and name:match("^(.*)_%d+$")
    local p = spr:getProperties()
    local mt = name and MATERIAL[name] or tileset and MATERIAL[tileset]
    local byMain = false
    if not mt then
        mt = mainMaterial(p)
        byMain = mt ~= nil
    end
    if not mt then mt = p:get("MaterialType") end
    if not mt and INHERIT[kind] then mt = MinidoracatBuilder.Sets.wallMaterial(name) end
    if not mt and kind == "floor" then
        local foot = p:get("FootstepMaterial") or ""
        mt = p:get("FloorMaterial") == "Clay" and "Clay" or FOOT[foot] or not p:has("IsMoveAble") and FIXED_FOOT[foot] or nil
    end
    if not mt then return "wood", nil, false end
    if mt == "Glass" and GLASS[kind] then return GLASS[kind].as, mt, false end
    if mt == "Log" and LOG[kind] then return "log", mt, false end
    if mt:sub(1, 5) == "Metal" then return "metal", mt, byMain end
    if MASONRY_TYPES[mt] then return "masonry", mt, byMain end
    if kind == "floor" and GROUND[mt] then return "ground", mt, false end
    return "wood", mt, false
end
-- 牆類耐久的原版階表（Place 的 durability 用；和成本同一套族別）：scripts/generated/entities/walls（42.22.2 與 42.23 RC4 相同），
-- 每階 { 需求等級, health, skillBaseHealth }。窗框、柱子照同族的牆（原版磚、金屬、石窗框是 300×等級＋400，比牆硬；木柱
-- 只有 50）；表裡沒有的族照木頭
local TIERS = {
    wall = {
        wood = { { 2, 450, 20 }, { 4, 550, 20 }, { 6, 650, 20 } }, -- WoodenWallLvl1-3
        masonry = { { 2, 500, 70 }, { 5, 800, 70 } }, -- BrickWallLvl1-2（磚、空心磚、混凝土、陶瓷）
        Stone = { { 2, 0, 400 } }, -- StoneWall
        metal = { { 3, 700, 20 }, { 5, 800, 20 } }, -- MetalWallLvl1-2
        log = { { 0, 500, 50 } }, -- LogWall（不要技能，經驗給木工）
    },
    fence = {
        wood = { { 3, 250, 20 }, { 5, 350, 20 }, { 7, 450, 20 } }, -- WoodFenceLvl1-3
        masonry = { { 5, 400, 50 } }, -- BrickFenceLvl2（石頭的也照它）
        metal = { { 3, 250, 20 }, { 5, 450, 20 } }, -- MetalFenceLvl1-2
        tall = { { 3, 400, 50 } }, -- MetalBigWireFence（金屬高柵欄，TallHoppable）
    },
}
TIERS.windowFrame, TIERS.post = TIERS.wall, TIERS.wall
-- 回 階表, 算等級的技能 ID（材質族的，不看「需要技能」開關）；不是牆類、玻璃（原版沒有同材質）回 nil
function Cost.tiersOf(kind, spr)
    local tiers = TIERS[kind]
    if not tiers then return nil end
    local fam, mt = family(kind, spr)
    if mt == "Glass" then return nil end
    local p = spr:getProperties()
    local row = mt == "Stone" and tiers.Stone
        or fam == "metal" and (p:has(IsoFlagType.TallHoppableN) or p:has(IsoFlagType.TallHoppableW)) and tiers.tall
        or tiers[fam]
    if row then return row, PERK[fam] end
    return tiers.wood, PERK.wood
end

-- 照種類的基本價：回 base, 實際照哪一族收（這個材質沒有對應的配方時照木頭，例：磚造家具）
local function basePrice(kind, p, fam, mt)
    if kind == "light" then return LIGHT_BASE, "electric" end
    if kind == "curtain" then return p:get("CurtainSound") == "Long" and LONG_CURTAIN or CURTAIN, "cloth" end
    local wide = kind == "furniture" or kind == "container"
    if mt == "Fabric" and not wide and (kind == "floor" or not WOOD[kind]) then return RUG, "cloth" end
    local glass = mt == "Glass" and GLASS[kind]
    if glass then return kind == "roof" and p:has(IsoFlagType.isEave) and GLASS_EAVE or glass.items, fam end
    local base
    if fam == "ground" then
        base = { [GROUND[mt]] = 1 }
    elseif fam == "metal" then
        base = METAL[kind]
    elseif fam == "masonry" then
        base = (mt == "Stone" and STONE[kind]) or (mt == "Concrete" and kind == "floor" and ROCK) or MASONRY[kind]
    elseif fam == "log" then
        base = LOG[kind]
    end
    if base then return base, fam end
    local mat = p:get("Material")
    if p:get("MoveType") == "FloorRug" and (mat == nil or mat == "Fabric") then return RUG, "cloth" end -- 家具或地面覆蓋
    if wide then
        local tier = weightTier(p)
        if mat == "Fabric" then return CLOTH[tier], tier == 3 and "wood" or "cloth" end
        return BY_WEIGHT[tier], "wood"
    end
    if kind == "roof" and p:has(IsoFlagType.isEave) then return EAVE, "wood" end
    return WOOD[kind] or SMALL, "wood"
end

-- 硬核「需要技能」：回 技能 ID, 等級；不要求的種類回 nil。照基本價那一族（拆解價的也照它；布料照拆解價收的照木頭，
-- 收的是拆解產出不是床單）；主材料定的（family 的 byMain：金屬、磚石做的）照主材料，不因為那一族沒有這種類的基本價改回木頭。
-- 那一族也沒有這種類的等級、又不照重量算的（金屬的窗、磚造的門）照基本價那一族（木頭）同類的等級，不變成不要求；
-- 收的料照舊。牆型窗取窗框、窗兩者較高
function Cost.skillOf(kind, spr)
    local fx = fixedPrice(kind, spr)
    if fx and fx.rooted then
        local lv = tonumber(spr:getProperties():get("PickUpLevel")) or 0
        if lv > 0 then return "Farming", lv end
        return nil
    end
    if fx then return fx.level and fx.perk, fx.level end
    local p = spr:getProperties()
    local fam0, mt, byMain = family(kind, spr)
    local _, fam = basePrice(kind, p, fam0, mt)
    if fam == "cloth" then -- 能撿起的地磚不照布料收（Cost.of 的 tile），技能照舊看木頭
        if kind == "curtain" or not (floorTile(kind, p) or scrapInto(kind, p, {}, {})) then return nil end
        fam = "wood"
    end
    if byMain and (SKILL[fam0][kind] or WEIGHED[kind]) then fam = fam0 end
    local lv = SKILL[fam] and SKILL[fam][kind]
    if lv and kind == "window" and MinidoracatBuilder.Rules.framedWindow(spr) then
        lv = math.max(lv, SKILL[fam].windowFrame or 0)
    end
    if lv then return PERK[fam], lv end
    if not WEIGHED[kind] then return nil end
    if fam == "metal" then return PERK.metal, 3 end
    return PERK[fam], SKILL_BY_WEIGHT[weightTier(p)]
end

-- 原版拆解產出的上限（ISMoveableSpriteProps:getScrapItemsList、addScrapItemToList，shared/Moveables）：
-- 每個 Material 取 returnItemsStatic（有的話）否則 returnItems；每項 maxAmount 輪，可拆（CanScrap）時 Small 減半
-- （至少 1）、Large 加倍；沙包固定 3。原版每輪有機率，這裡取每輪都中，所以不低於拆掉換到的。
-- 每種材料的技能記進 perkOf、baseChance 記進 chanceOf（同一種材料多個定義取大的：退得多、給得少）。
-- 回 any（有產出）, back（拆掉可能把付的料全拿回：一定會退的產出，沙包固定 3 個（:3368-3378），每輪機率 ≥ 100 的
-- （窗簾）技能夠就每輪都中）, 第一個 Material 的定義, elec（有電工的拆解定義）。
-- 本工具拆除的種類（不能搬、不照材質拆）照退料表退 1..v 件，不看這裡的 back（Cost.of 的 builder）。
local NOT_BUILDER = { door = true, window = true, curtain = true }
function scrapInto(kind, p, out, perkOf, ...)
    local chanceOf = ...
    local defs = ISMoveableDefinitions and ISMoveableDefinitions:getInstance()
    if not defs then return false, false end
    local size = p:has("CanScrap") and (p:get("ScrapSize") or "Medium") or nil
    local any, back, first, elec = false, false, nil, false
    for i, key in ipairs({ "Material", "Material2", "Material3" }) do
        local mat = p:get(key)
        local def = mat and mat ~= "Undefined" and defs.getScrapDefinition(mat)
        if def then
            if i == 1 then first = def end
            -- Perk 的 toString 是技能 ID（PerkFactory.java:320-322；原版 ISPerkLog.lua:14 同寫法）
            local pid = def.perk and tostring(def.perk) or false
            if PASSIVE[pid] then pid = false end
            if pid == "Electricity" then elec = true end
            local base = def.baseChance or 0
            local list = def.returnItemsStatic
            if not list or #list < 1 then list = def.returnItems end
            for _, r in ipairs(list or {}) do
                local n = r.maxAmount or 0
                if size == "Small" then
                    n = n / 2 >= 1 and n / 2 or 1
                elseif size == "Large" then
                    n = n * 2
                end
                n = math.floor(n) -- 原版 for i = 1, 1.5 只跑一輪
                if r.returnItem == "Base.Sandbag" then n = 3 end
                if n > 0 then
                    out[r.returnItem] = (out[r.returnItem] or 0) + n
                    mark(perkOf, r.returnItem, pid)
                    if chanceOf and (chanceOf[r.returnItem] or -1000) < base then chanceOf[r.returnItem] = base end
                    any = true
                    if r.returnItem == "Base.Sandbag" or (r.chancePerRoll or 0) >= 100 then back = true end
                end
            end
        end
    end
    return any, back, first, elec
end

local function copyInto(src, out)
    for k, v in pairs(src) do out[k] = v end
end

-- 硬核耗材表（玻璃牆照 GLASS 自己的）
local function usesOf(fam, kind, mt)
    local glass = mt == "Glass" and GLASS[kind]
    return glass and glass.uses or USES[fam] and USES[fam][kind] or EMPTY
end

-- 門（車庫門以外）被打壞時每片各掉門把 1、鉸鏈 0–2，三個材質都沒寫的另掉木板 1–2（IsoDoor.destroy，IsoDoor.java:1199-1234；
-- 雙開門壞一片整側兩片一起壞，destroyDoubleDoor :3010-3030）。乘完倍率後每片至少收這麼多（倍率低於 1 也是），打壞拿到的不比付的多
local DOOR_DROPS = { ["Base.Hinge"] = 2, ["Base.Doorknob"] = 1 }
local DOOR_DROPS_BARE = { ["Base.Hinge"] = 2, ["Base.Doorknob"] = 1, [PLANK] = 2 }
-- 拆解價只收到五金的（使用者 2026-12-02 選）：拆解產出只有門把、鉸鏈、螺絲時另收主料，記在 fee（拆了不退，經驗照件數給），
-- 拆掉拿回的照舊是拆解產出。門（車庫門照舊）：玻璃門（任一 Material 是 Glass、MaterialType 是 Glass 開頭、滑動玻璃門）
-- 玻璃板 4，其他照木門木板 4＋釘子 4，雙開門每片半扇；家具、容器照搬運重量（BY_WEIGHT）；能爬的鐵梯（ladderN／W／E／S）
-- 鐵條 2。拆不出電料（電子零件、電線）的發光招牌（帶 lightR）另收電線 1＋電子零件 1，給電工
-- 門另認木板、釘子（issue #26）：原版木門多半是 Material2=Wood，拆得出木板 1，以前因此不補、整扇門只收 1 塊木板。
-- 產出只有五金、木板、釘子的門補到上面那份的量（第三個回傳 fill）：拆得出的照退，補的差額拆了不退
local HARDWARE = { ["Base.Doorknob"] = true, ["Base.Hinge"] = true, ["Base.Screws"] = true }
local DOOR_WOOD = { [PLANK] = true, [NAILS] = true }
local GLASS_DOOR, WOOD_DOOR = { [GLASS_PANEL] = 4 }, { [PLANK] = 4, [NAILS] = 4 }
local HALF_DOOR = { [GLASS_DOOR] = { [GLASS_PANEL] = 2 }, [WOOD_DOOR] = { [PLANK] = 2, [NAILS] = 2 } }
local WIRE = "Base.ElectricWire"
local LADDER, SIGN = { ["Base.MetalBar"] = 2 }, { [ESCRAP] = 1, [WIRE] = 1 }
local function glassDoor(p)
    if (p:get("MaterialType") or ""):sub(1, 5) == "Glass" or p:get("DoorSound") == "SlidingGlassDoor" then return true end
    return p:get("Material") == "Glass" or p:get("Material2") == "Glass" or p:get("Material3") == "Glass"
end
local function topUp(kind, p, items, elec)
    if kind == "light" then
        if not (elec or items[ESCRAP] or items[WIRE]) and p:has("lightR") then return SIGN, "Electricity" end
        return nil
    end
    local door = kind == "door"
    for ft in pairs(items) do
        if not (HARDWARE[ft] or door and DOOR_WOOD[ft]) then return nil end
    end
    if door then
        if p:has("GarageDoor") then return nil end
        local t = glassDoor(p) and GLASS_DOOR or WOOD_DOOR
        return p:has("DoubleDoor") and HALF_DOOR[t] or t, PERK.wood, true
    end
    if kind == "furniture" or kind == "container" then return BY_WEIGHT[weightTier(p)], PERK.wood end
    if p:has("ladderN") or p:has("ladderW") or p:has("ladderE") or p:has("ladderS") then return LADDER, PERK.metal end
    return nil
end

-- 一格的成本。multiplier＝沙盒 CostMultiplier（0＝免材料，工具照樣要）。數量、耗材次數都無條件進位。
function Cost.of(kind, spr, multiplier)
    local fx = fixedPrice(kind, spr)
    if fx then
        local m = multiplier or 1
        if fx.floor and m < 1 then m = 1 end
        local out, perkOf, uses, tools = {}, {}, {}, {}
        for ft, n in pairs(fx.items) do
            local v = math.ceil(n * m - 1e-9)
            if v > 0 then
                out[ft] = v
                perkOf[ft] = not (fx.noXp and fx.noXp[ft]) and fx.perk or false
            end
        end
        if recipeOn() then
            for key, n in pairs(fx.uses or EMPTY) do
                local v = math.ceil(n * (multiplier or 1) - 1e-9)
                if v > 0 then uses[key] = v end
            end
        end
        for i, t in ipairs(fx.tools) do tools[i] = t end
        return { items = out, tools = tools, perkOf = perkOf, chanceOf = {}, fee = {}, back = false, scrap = false,
            uniform = Cost.refund(kind, spr) == "builder", uses = uses }
    end
    local p = spr:getProperties()
    local fam, mt = family(kind, spr)
    local items, perkOf, chanceOf = {}, {}, {}
    local m = multiplier or 1
    local scrapped, back, first, elec = scrapInto(kind, p, items, perkOf, chanceOf)
    -- 本工具拆除的（Cost.refund 的 "builder"）照退料表退 1..v 件、經驗照 uniform 給（Cost.xp）
    local builder = Cost.refund(kind, spr) == "builder"
    if builder then back = false end
    local tile = floorTile(kind, p)
    if kind == "stairs" or tile then
        -- 樓梯整組照原版配方收（Cost.forCells 收在頂片那一格）；能撿起的地磚照 TILE_FEE
        items, perkOf, chanceOf, scrapped, elec = {}, {}, {}, false, false
    end
    local toolSet, framed, extra, extraPerk, fill, bag
    if tile then
        if m < 1 then m = 1 end -- 木底板拆得回來，最低照 1 收
        back = false
        copyInto(WOOD.floor, items)
        -- 經驗：木底板撿起再拆可能整份退回，一律不給——記成一定全退（Cost.xp 照 chanceOf 打折，退料率夾到 100%）；
        -- 材質料（fee）照件數全給。木地磚的材質料也是木板釘子，同一種物品只有 fee 那幾件給
        for ft in pairs(items) do
            perkOf[ft] = PERK.wood
            chanceOf[ft] = 100
        end
        local mat = p:get("Material")
        extra, toolSet, extraPerk = TILE_FEE[mat] or TILE_OTHER, TILE_TOOLS[mat] or TOOLS.wood, TILE_PERK[mat] or PERK.wood
    elseif scrapped then
        -- 有拆解材質的圖塊：能搬或 CanScrap 的，原版拆解照圖塊材質重查（ISMoveableSpriteProps.lua:3690-3720,3318-3330）；
        -- 不能搬、沒有 CanScrap 的（builder）照退料表退 1..v 件。兩種都不會退得比這裡收的多。
        -- 倍率低於 1 時拆掉拿到的會比付的多，所以這類最低照拆解上限收。
        if m < 1 then m = 1 end
        toolSet = scrapTools(first)
        extra, extraPerk, fill = topUp(kind, p, items, elec)
    else
        local base
        base, fam = basePrice(kind, p, fam, mt)
        -- 窗簾、天然地面倍率低於 1 也照 1 收：黏土地鏟一次就是一滿袋（ISShovelGround.lua:104-110），碎石、泥土、沙鏟一次 1 次，
        -- 收的不少於拿得回的
        if (kind == "curtain" or fam == "ground") and m < 1 then m = 1 end
        if fam == "ground" and Cost.BAGS[GROUND[mt]] then
            bag = GROUND[mt] -- 照次數扣，記在下面的 uses
        else
            copyInto(base, items)
        end
        -- 雙開門一組四片＝兩扇門（原版 entity_wood_doubledoor.txt：木板 8、釘子 8、鉸鏈 4、門把 2）：每片收半扇、進位
        -- （五金另照下面的 DOOR_DROPS 補）
        if kind == "door" and p:has("DoubleDoor") then
            for ft, n in pairs(items) do items[ft] = n / 2 end
        end
        -- 牆型窗（窗本身就是一整面牆，Rules.framedWindow）：同一族的窗框＋窗
        framed = kind == "window" and MinidoracatBuilder.Rules.framedWindow(spr)
        if framed then
            for ft, n in pairs((basePrice("windowFrame", p, fam, mt))) do items[ft] = (items[ft] or 0) + n end
        end
        for ft in pairs(items) do perkOf[ft] = not FREE[ft] and PERK[fam] or false end
        if kind == "light" and not p:has("IsMoveAble") and STREET_LIGHT[(spr:getName() or ""):match("^(.*)_%d+$") or ""] then
            items[PIPE] = 2
            perkOf[PIPE] = false
        end
    end
    -- 電器費：照倍率算進 items，另記在 fee，Place 不寫進 buildMaterials（拆了不退）。elec 只在照拆解價收時成立，
    -- 那時 m 已夾到 1 以上，所以倍率 0 也收 1 個；使用者 2026-12-13 裁定保留，不改成照倍率（沙盒說明有寫）
    if elec then
        items[ESCRAP] = (items[ESCRAP] or 0) + 1
        mark(perkOf, ESCRAP, "Electricity")
    end
    local out = {}
    for ft, n in pairs(items) do
        local v = math.ceil(n * m - 1e-9)
        if v > 0 then out[ft] = v end
    end
    if kind == "light" and p:has("lightR") then -- 燈泡：倍率低於 1 也照 1 收（能搬的拿得下來，不能搬的拆了退）
        out[BULB] = (out[BULB] or 0) + math.max(1, math.ceil(m - 1e-9))
        perkOf[BULB] = false
    end
    if kind == "door" and not p:has("GarageDoor") then
        local bare = (p:get("Material") or "") == "" and (p:get("Material2") or "") == "" and (p:get("Material3") or "") == ""
        for ft, n in pairs(bare and DOOR_DROPS_BARE or DOOR_DROPS) do
            out[ft] = math.max(out[ft] or 0, n)
            if perkOf[ft] == nil then perkOf[ft] = false end
        end
    end
    local fee = {}
    if fam == "ground" and not scrapped and not tile then copyInto(out, fee) end -- 黏土地整袋收、拆了不退
    if elec then
        local f = (out[ESCRAP] or 0) - math.ceil((items[ESCRAP] - 1) * m - 1e-9)
        if f > 0 then fee[ESCRAP] = f end
    end
    for ft, n in pairs(extra or EMPTY) do -- 地磚的材質料、補的主料（topUp）：照原本的倍率、拆了不退
        local v = math.ceil(n * (multiplier or 1) - 1e-9)
        if fill then v = v - (out[ft] or 0) end -- 門補到那份的量：拆得出的已在 out（倍率低於 1 照 1 收）
        if v > 0 then
            out[ft] = (out[ft] or 0) + v
            fee[ft] = v
            mark(perkOf, ft, extraPerk)
        end
    end
    -- 耗材不退料，照原本的倍率（上面「最低照 1 收」只為了退料不多於付的）
    local uses = {}
    if recipeOn() then
        local raw = {}
        copyInto(usesOf(fam, kind, mt), raw)
        if kind == "door" and p:has("DoubleDoor") then -- 同上：每片半扇
            for key, n in pairs(raw) do raw[key] = n / 2 end
        end
        if framed then
            for key, n in pairs(usesOf(fam, "windowFrame", mt)) do raw[key] = (raw[key] or 0) + n end
        end
        for key, n in pairs(raw) do
            local v = math.ceil(n * (multiplier or 1) - 1e-9)
            if v > 0 then uses[key] = v end
        end
    end
    if bag then uses[bag] = math.ceil(m - 1e-9) end -- 天然地面的袋子：不看原版材料開關，倍率低於 1 照 1 次
    local tools = {}
    for i, t in ipairs(toolSet or TOOLS[fam]) do tools[i] = t end
    if back then perkOf = {} end
    return { items = out, tools = tools, perkOf = perkOf, chanceOf = chanceOf, fee = fee, back = back, scrap = scrapped,
        uniform = builder, uses = uses }
end

-- 把多格的成本加總（扣料與顯示用）；tools 取聯集，strict（Cost.forItem：要耐久滿的種類）取聯集
function Cost.sum(list)
    local items, tools, seen, uses, strict = {}, {}, {}, {}, {}
    for _, c in ipairs(list) do
        for ft, n in pairs(c.items) do items[ft] = (items[ft] or 0) + n end
        for key, n in pairs(c.uses or EMPTY) do uses[key] = (uses[key] or 0) + n end
        for ft in pairs(c.strict or EMPTY) do strict[ft] = true end
        for _, t in ipairs(c.tools) do
            if not seen[t] then
                seen[t] = true
                tools[#tools + 1] = t
            end
        end
    end
    return { items = items, tools = tools, uses = uses, strict = strict }
end

-- 一個項目各格的成本（sprites＝各格 sprite，依 Entry.cells 的順序）。原版拆多格物件時每一片都照被點的那片材質給
-- （ISMoveableSpriteProps.lua:3481-3495），各片材質不一定相同（原版有 4 組，例：病床椅），所以多格的每一格都收
-- 各格的最大值，拆哪一片都不會比付的多。拆了不退的（fee）：每片都是本工具拆除的（uniform）照各片最大值——本工具拆一組時
-- 每片照自己的退料表退（Server.dismantle；雙開門、車庫門整組記一筆帳本），電器費、補的主料都擋得住；其他照被點那片的
-- 材質退，fee＝最大值減掉各片最多能退的（影響經驗與被打壞時掉的量），一片補的主料不會吃掉另一片能退的份。
-- 同理，有一片是 back，點那片拆就整組都可能全拿回，整組不給經驗；
-- 同一種材料在各片的技能不同時，退料機率看點的那片，這種材料也不給。
-- 每片都是本工具拆除的（uniform）才照 1..v 給。
-- 樓梯例外：整組照配方收一次，放在第一格（頂片）；其他格（中片、底片、平台）不收，三片的 buildMaterials 都寫整組
-- （Place.build），拆哪一片都照那片的 buildMaterials 退一次、整組移除。能蓋的樓梯三片都不能搬、沒有 CanScrap
-- （Rules.classify、Rules.stairsSet），所以三片的拆除方式都和頂片一樣。
-- 坡道同理：整組放在第一格（頭片），其他片與平台不收，退料記在伺服器帳本整組一筆（Place.build）。同一組各片只差斜面高度，
-- 所以照頭片的單價 × 片數算一次（倍率乘在整組上再進位，不會每片各進位一次）
-- 挖地下室：每格只要鏟子；入口（第一格是樓梯頂片）的樓梯三格照上面的樓梯收一組，工具再加鏟子
function Cost.forCells(kind, sprites, multiplier)
    if kind == "dig" then
        local each = {}
        for i, spr in ipairs(sprites) do each[i] = Cost.of(kind, spr, multiplier) end
        if sprites[1] and MinidoracatBuilder.Rules.typeCode(sprites[1]:getType()) == "stairs" then
            local st = Cost.forCells("stairs", { sprites[1], sprites[2], sprites[3] }, multiplier)
            local tools = st[1].tools -- 樓梯三格共用這一份（Cost.of 複製的）
            tools[#tools + 1] = DIG_PRICE.tools[1]
            each[1], each[2], each[3] = st[1], st[2], st[3]
        end
        return each
    end
    local each = {}
    local n = 0
    if kind == "ramp" then
        for _, spr in ipairs(sprites) do
            if spr:getProperties():has("SlopedSurfaceDirection") then n = n + 1 end
        end
    end
    if kind == "stairs" or n > 0 then
        local c = Cost.of(kind, sprites[1], n > 0 and (multiplier or 1) * n or multiplier)
        each[1] = c
        for i = 2, #sprites do
            each[i] = { items = {}, tools = c.tools, perkOf = c.perkOf, chanceOf = {}, fee = {}, back = c.back,
                uniform = c.uniform, uses = {} }
        end
        return each
    end
    for i, spr in ipairs(sprites) do each[i] = Cost.of(kind, spr, multiplier) end
    if #each < 2 then return each end
    local top, keep, most, perkOf, chanceOf, back, uniform = {}, {}, {}, {}, {}, false, true
    for _, c in ipairs(each) do
        back = back or c.back
        uniform = uniform and c.uniform
        for ft, n in pairs(c.items) do
            if n > (top[ft] or 0) then top[ft] = n end
            local f = c.fee[ft] or 0
            if f > (most[ft] or 0) then most[ft] = f end
            if n - f > (keep[ft] or 0) then keep[ft] = n - f end
            mark(perkOf, ft, c.perkOf[ft] or false)
        end
        for ft, b in pairs(c.chanceOf) do
            if (chanceOf[ft] or -1000) < b then chanceOf[ft] = b end
        end
    end
    local fee = {}
    for ft, n in pairs(top) do
        local f = uniform and (most[ft] or 0) or n - (keep[ft] or 0)
        if f > 0 then fee[ft] = f end
    end
    if back then perkOf = {} end
    local tools = Cost.sum(each).tools
    for i = 1, #each do
        local items = {}
        for ft, n in pairs(top) do items[ft] = n end
        each[i] = { items = items, tools = tools, perkOf = perkOf, chanceOf = chanceOf, fee = fee, back = back,
            uniform = uniform, uses = each[i].uses } -- 耗材不退，每格照自己的收
    end
    return each
end

-- 管理員逐項覆寫材料（Policy；ov＝Policy.validate 過的那一筆：items、byUse、cells＝目錄那一張的格數、perk）。只換材料：
-- 工具、耗材、拆除方式、退料機率照自動算的（Cost.forCells）。寫成照次數收的（byUse）加進第一格的耗材，和自動算的耗材相加：
-- 同樣不退、不給經驗。覆寫的數量照倍率乘、進位；每種至少收「倍率 0 也照收」
-- 的那一份（拆解產出、窗簾、木底板…，Policy.floorOf），拆掉拿得回的不會比付的多。整項總價放第一格、其他格不收
-- （同樓梯：本工具拆整組照各片退料表加總；原版拆解只退被點那片的退料表、只拆那片，ISMoveableSpriteProps.lua:4320-4341）。
-- 車庫門寬度可變：數量照實際格數 ÷ 目錄格數放大。自動價記成拆了不退的那幾種（電器費、地磚材質料、補的主料）照舊整筆不退；
-- 門例外，扣掉自動價各片拆得回的那份加總（門補到木門的量時，拆得出的木板照退；issue #26）。其他種類照舊：地磚的木底板、
-- 多格電器的退法不同，要改另外算
-- 經驗：自動價有技能的材料照它，其他照覆寫的技能、再沒有照這一項的技能（Cost.skillOf）；有一片原版拆得全回時照舊不給
function Cost.forItem(kind, sprites, multiplier, ov)
    local each = Cost.forCells(kind, sprites, multiplier)
    if not (ov and ov.items) or #each == 0 then return each end
    local k, m = math.max(1, #sprites / math.max(1, ov.cells or 1)), multiplier or 1
    local items, fee, perkOf, chanceOf, feeKeys, back, uniform = {}, {}, {}, {}, {}, false, true
    local keep = {} -- 門：自動價各片拆得回的（items − fee）加總
    for _, c in ipairs(each) do
        back = back or c.back
        uniform = uniform and c.uniform
        for ft, f in pairs(c.fee) do
            feeKeys[ft] = true
            keep[ft] = (keep[ft] or 0) + (c.items[ft] or 0) - f
        end
        for ft, p in pairs(c.perkOf) do
            if p == false or perkOf[ft] == nil then perkOf[ft] = p end -- false：各片技能不同，這種不給（同 forCells）
        end
        for ft, b in pairs(c.chanceOf) do
            if (chanceOf[ft] or -1000) < b then chanceOf[ft] = b end
        end
    end
    local uses = {}
    for key, n in pairs(each[1].uses or EMPTY) do uses[key] = n end
    for ft, n in pairs(ov.items) do
        local v = math.ceil(n * k * m - 1e-9)
        if v > 0 then
            if ov.byUse and ov.byUse[ft] then uses[ft] = (uses[ft] or 0) + v else items[ft] = v end
        end
    end
    for ft, n in pairs(MinidoracatBuilder.Policy.floorOf(kind, sprites)) do
        if n > (items[ft] or 0) then items[ft] = n end
    end
    if back then
        perkOf = {}
    else
        local own = ov.perk or Cost.skillOf(kind, sprites[1])
        for ft in pairs(items) do
            if perkOf[ft] == nil then perkOf[ft] = own or false end
        end
    end
    for ft in pairs(feeKeys) do
        local v = (items[ft] or 0) - (kind == "door" and keep[ft] or 0)
        if v > 0 then fee[ft] = v end
    end
    -- 這一項自動價不收的種類（工具、零件…）只收耐久滿的（Materials 的 strict）：拆掉退全新的，收磨損的就能換新。
    -- 自動價也收的（木板、鐵條…）照自動價，磨損的照收。散釘不標：沒有耐久可磨（生成不打折、沒有工具頭與鋒利度），
    -- 全新就是整件；標了鍵變 full:，照圖蓋找不到拆盒的那條路（Runner 只認一般鍵）
    local auto, strict = Cost.sum((multiplier or 1) == 1 and each or Cost.forCells(kind, sprites, 1)).items, {}
    for ft in pairs(items) do
        if not auto[ft] and ft ~= NAILS then strict[ft] = true end
    end
    local tools = Cost.sum(each).tools
    for i, c in ipairs(each) do
        each[i] = { items = i == 1 and items or {}, tools = tools, perkOf = perkOf, chanceOf = chanceOf,
            fee = i == 1 and fee or {}, back = back, scrap = c.scrap, uniform = uniform, uses = i == 1 and uses or c.uses,
            strict = i == 1 and strict or nil }
    end
    return each
end

-- 拆掉時一件退得回來的機率（%）：原版 getChanceByDef（ISMoveableSpriteProps.lua:3834-3849）。不知道誰蓋的當全退
local function returnChance(player, pid, base)
    if not player or (ISMoveableDefinitions and ISMoveableDefinitions.cheat) or player:isMovablesCheat() then return 100 end
    local c = 10 + player:getPerkLevel(Perks.FromString(pid)) * 10 + base
    if c < 0 then return 0 end
    if c > 100 then return 100 end
    return c
end

-- 這次付的材料換成經驗：{ [技能名] = 點數 }（costs＝各格成本，player＝蓋的人）。照機率退料的材料乘上
-- （100 − 退料率）%，點數可能有小數；全退的（技能夠高）那種材料不給。本工具拆除的（uniform）每項退 1..r 件
-- （r＝付的扣掉電器費），平均拿不回 (r − 1) / 2 件。電器費（fee）拆了不退，照件數全給。
function Cost.xp(costs, player)
    local out = {}
    for _, c in ipairs(costs) do
        for ft, n in pairs(c.items) do
            local pid = c.perkOf[ft]
            if pid and n > 0 then
                local pts = n * XP_PER_ITEM
                local base = c.chanceOf and c.chanceOf[ft]
                local f = c.fee and c.fee[ft] or 0
                if c.uniform then
                    local r = n - f
                    pts = (f + (r > 1 and (r - 1) / 2 or 0)) * XP_PER_ITEM
                elseif base then
                    pts = ((n - f) * (100 - returnChance(player, pid, base)) / 100 + f) * XP_PER_ITEM
                end
                if pts > 0 then out[pid] = (out[pid] or 0) + pts end
            end
        end
    end
    return out
end

-- 蓋好之後拆掉退什麼（介面的「拆除方式」）。原版拆解怎麼分流（ISMoveableSpriteProps.fromObject，:33-47）：
--   "pickup"：能搬（IsMoveAble），拿起來帶走。格組有空位的例外（Rules.gridHoles）：原版拿不起來、也拆解不了，歸 "builder"。
--   "scrap"：CanScrap 且 Material 有定義（:104-123）、有拆解產出：照圖塊材質重查產出（getScrapItemsList，:3304-3348）。
--   "builder"：其他不能搬的 IsoThumpable 與燈：本工具拆除（Server.dismantle），每項退 1..v（v＝退料表）。第一個
--     Material 有拆解定義的，原版搬動工具也能拆（ISThumpableSpriteProps，:4320-4340），同樣 1..v；一樓以下的地板不給它拆
--     （Place.thumpable 的 isDismantable）。掛上去的地面覆蓋與牆上疊圖（Rules.onFloor、Rules.onWall）不是物件，原版拆解點
--     不到，帶 CanScrap 的也歸本工具拆（牆上疊圖那條邊沒有牆、建成獨立物件時也一樣，拆除方式只看圖）。水面（water）一律
--     本工具填平（Place.fill：換回原本的地面），別的 MOD 的水面地板帶 CanScrap 也一樣。
--   "sheet"：不能搬的窗簾。任何 IsoCurtain 都能用原版「移除窗簾」拿回 1 張床單（IsoCurtain.removeSheet）。
--   "none"：其他門、窗（不是 IsoThumpable，Place.build 用 IsoDoor／IsoWindow）只能砸，不退料。車庫門、雙開門例外（"builder"）：
--     整組一起拆，退料記在伺服器帳本（Place.build、Dismantle.plan）。原版拆解只拆一片，拆了那組的帳本跟著清（Place.onAboutToBeRemoved）。
--   "chop"：真的樹，用原版斧頭砍，本工具不拆、不退料。
-- 只看這一片的 sprite 屬性與拆解定義，不碰世界。
function Cost.refund(kind, spr)
    if kind == "water" or kind == "ramp" then return "builder" end -- 坡道整組拆、退料記在帳本（Place.build）
    if kind == "dig" then return "none" end -- 挖掉的地不能填回；入口的樓梯蓋好後照樓梯拆
    if kind == "tree" then return "chop" end
    local p = spr:getProperties()
    local R = MinidoracatBuilder.Rules
    if kind == "door" and R.grouped(p) then return "builder" end
    if p:has("IsMoveAble") and not R.gridHoles(spr) then return "pickup" end
    if kind == "curtain" then return "sheet" end
    if R.onFloor(kind, spr) or R.onWall(kind, spr) then return "builder" end
    local mat = p:get("Material")
    if p:has("CanScrap") and mat and mat ~= "Undefined" and not R.gridHoles(spr) and scrapInto(kind, p, {}, {}) then
        return "scrap"
    end
    if NOT_BUILDER[kind] then return "none" end
    return "builder"
end

return Cost
