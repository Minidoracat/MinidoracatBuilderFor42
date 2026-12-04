[h1]Minidoracat Build Anything for B42 42.22.2-1.9.0[/h1]
[i]2026-12-04[/i]

[b]English summary[/b]
[list]
[*] New "On surface": furniture, containers and solid objects can sit raised on a table or counter, also in blueprints. Blueprints holding such pieces need this version to load.
[*] Remove area can also take down things Build Anything didn't build: tick "Vanilla disassemble" or "Sledgehammer" and the character works through them the vanilla way. The server's sledgehammer rules apply.
[*] "Overlap" is now "Same tile". Window opacity is a slider (30–100%), a "Roof display" button opens the three roof options, a small FAQ sits under "Getting started", and grass can be dragged as a patch.
[*] Fixed: inside a house you built, roof eaves that stick out past the walls now hide with the roof instead of floating, and the upper-floor roof setting also works when the game hides a neighbouring roof.
[*] Fixed: dragging a row or placing multi-tile furniture over upper-floor tiles with no floor now shows those tiles as blocked in the cursor instead of failing after the click.
[*] "Does this count as indoors?" now opens its panel at the right edge, and when "Build from blueprint" stops because you carry too much, the notification says so first.
[/list]

[h3]✨ 新增[/h3]
[list]
[*] [b]放到檯面上[/b]：家具、容器和實心物件可以墊高放在桌子或櫃台上，例如櫃台上的小冰箱、桌上的箱子。在詳情下方「同格放置」旁按「放到檯面上」打開，兩顆一次只能開一顆
[list]
[*] 一個檯面放一件；底下的桌子或櫃台被拆、搬走或砸掉時，上面的會落到地上
[*] 規劃藍圖時也能用；照圖蓋時會等底下的桌子或櫃台先蓋好才放上去
[*] 含這種片的藍圖檔與分享碼，舊版的自由建造讀不了，對方要先更新；沒有這種片的藍圖照舊，舊版也讀得了
[*] 放置中切換的按鍵預設沒有綁，可以在按鍵設定綁「建造游標：切換放到檯面上」
[/list]
[*] [b]拆除一區也能拆不是自由建造蓋的東西[/b]：確認面板下面多一區，勾「用原版拆解」或「用大鎚砸」，角色會一件一件照原版做，照原版的時間、工具和退料，大鎚不退料
[list]
[*] 兩個都預設不勾；缺工具時面板寫缺什麼
[*] 伺服器不准用大鎚、或只准在自己的安全屋用時，那幾件跳過並寫出原因
[*] 同一次框到牆和牆上的窗時先砸窗，再框一次接著拆牆
[*] 右鍵任何格子都能選「自由建造 > 拆除一區...」，不用先點到自己蓋的東西
[/list]
[*] [b]「屋頂顯示」按鈕[/b]：自由建造視窗和屋頂助手上方都有，打開小視窗就能改三個屋頂顯示選項，不用回選項頁；和選項頁是同一份設定
[*] [b]「常見問題」小視窗[/b]：還沒選項目時，「怎麼開始」下面的「常見問題」列四題短答，按「開啟完整指南」用 Steam 打開指南
[*] [b]按鈕提示寫出快捷鍵[/b]：吸管、同格放置、放到檯面上、拆掉剛蓋的、屋頂顯示，以及規劃工具列有快捷鍵的按鈕，提示寫目前綁的鍵；沒綁的寫可以去按鍵設定指定
[*] [b]草和野花可以拖一片[/b]：和地板一樣按住拖，整片鋪滿
[/list]

[h3]🔄 變更[/h3]
[list]
[*] [b]「疊放」改名「同格放置」[/b]：提示寫明東西照圖原本畫的高度出現、不會墊高；要墊高改用新的「放到檯面上」。按鍵設定的名稱跟著改，原本綁的鍵照舊
[*] [b]視窗不透明度改成滑桿[/b]：30% 到 100%，每格 5%，原本選的 75%、50% 照舊；自由建造視窗上方也有同一個滑桿，改哪邊都一樣
[*] [b]屋頂助手的山牆加上說明[/b]：寫出山牆補哪裡、哪些形狀不用
[*] [b]「這裡算室內嗎？」的結果框改開在畫面右邊[/b]：原本開在正中間，會蓋住要檢查的房子和地上標的缺口，補牆時也容易點到框上
[*] [b]照圖蓋因為背不動停下時，通知第一句直接寫「背不動，先放下一些東西」[/b]：原本通知先寫缺料、還差多少，材料箱拿不動那句排在最後，看起來像材料不夠；現在背不動停下時不再列缺料，放下東西再按一次，真的缺的料會照常列出
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]自己蓋的房子，屋頂比牆多伸出去時，站在屋裡看得到伸出去的屋簷[/b]（#20）：遊戲只把牆外一格算成這棟房子，再往外接著的屋頂、屋簷飾條、封簷板沒跟著屋頂一起藏，懸在半空。現在站在屋裡時，從牆外那一圈往外接著的屋頂（最多再伸出 4 格，高低差一層也算接著）整格一起藏，走出屋外、上到那一層或換到別棟就照常顯示
[list]
[*] 封簷板和其他 MOD 圖塊包的屋頂也一起藏；跟屋簷沒接著、中間空了一格以上的屋頂或平台照常顯示
[*] 「樓上的屋頂」選半透明時，藏起來的這些都畫成虛影；選「真的屋頂」時，接在換上的屋頂邊上的屋簷照常顯示，接在樓板或平台邊上的照樣藏，不會懸空
[*] 兩棟自己蓋的房子靠得很近時，夾在中間、接著這棟屋頂的屋簷會藏；正對隔壁房間、接著隔壁屋頂的照常顯示，夾在三棟之間也一樣
[*] 蓋好最後一面牆後，遊戲一認出這棟房子就藏，不用先走一步
[*] 分割畫面只剩一位玩家時照常作用；兩位以上同時在畫面上時不作用。原版地圖的房子不受影響
[/list]
[*] [b]「樓上的屋頂」在窗邊探頭看隔壁，或站在屋外、旁邊的房子擋住你身邊的地面時沒作用[/b]：遊戲因此收起的那棟屋頂原本照原版整片消失，現在也照你選的半透明或真的屋頂畫出來
[*] [b]一次拖一排，或放佔好幾格的家具時，伸到上一層還沒有地面的那幾格，游標顯示可以蓋，按下去才說放不下[/b]：掛件、牆上裝飾、窗簾、家具這類要地板的東西，現在游標直接把那幾格標成放不下；照藍圖蓋時，這些東西會等那一格的地板蓋好再蓋，停下來時的總結也照地板沒蓋的原因（例如缺料）把它們算進去
[/list]
