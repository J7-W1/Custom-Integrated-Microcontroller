-- ============================================================================
-- アタッチメント側 切離し信号中継＆実行マイコン (下りコンポジット用)
-- ============================================================================
-- 各アタッチメントの下りコンポジット (メイン機 -> アタッチメント -> 下流) に挟みます。
--
-- [Composite 入力] (上流 / メイン機から)
--   Number ch3      : 切離し信号 (0=なし, 1=自機切離し, 2以上=値を-1して下流へ)
--   Number ch1,2,4..32 : そのままパススルー (ch1=油種返信ch割当, ch2=油種コード)
--   Bool ch1..29, 31..32 : そのままパススルー (下り出力のch1..4=ORE, ch5=DRL, ch31/32=DSL/JET)
--                          ※メイン機入力側のHOTAS Bool ch1/2 (切離し選択/決定) とは別信号
--
-- [Composite 出力] (下流アタッチメント + 自機分岐)
--   Number ch3      : 入力が2以上なら (入力値 - 1)、それ以外は 0
--   Bool ch30       : 自機の上流側コネクタ接続制御 (負論理: ON=接続維持/待機, OFF=接続解除)
--                     ※d==1 を受信すると 2秒間 (120 tick / 60 TPS) OFF を自己保持
--                     ※Logicタブで Composite Read (On/Off) ch30 を上流コネクタへ配線
--   その他のch      : そのままパススルー
-- ============================================================================

local RELEASE_TICKS = 120 -- 2秒 (Stormworks 60 TPS)
local releaseTimer = 0

function onTick()
    -- Bool ch1..29, 31..32 をパススルー (ch30 は自機コネクタ制御専用)
    for i = 1, 29 do
        output.setBool(i, input.getBool(i))
    end
    output.setBool(31, input.getBool(31))
    output.setBool(32, input.getBool(32))

    -- Number ch1, 2, 4..32 をパススルー
    for i = 1, 32 do
        if i ~= 3 then
            output.setNumber(i, input.getNumber(i))
        end
    end

    -- Number ch3: 切離し信号の判定と減算中継
    -- (Connector仕様: true=接続待機/維持, false=接続解除。切離し時は2秒間OFFを自己保持)
    local d = math.floor(input.getNumber(3) + 0.5)
    local nextVal = 0
    if d == 1 then
        releaseTimer = RELEASE_TICKS
    elseif d >= 2 then
        nextVal = d - 1
    end

    if d ~= 1 and releaseTimer > 0 then
        releaseTimer = releaseTimer - 1
    end

    output.setBool(30, releaseTimer == 0)
    output.setNumber(3, nextVal)
end

