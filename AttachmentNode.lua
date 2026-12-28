-- ============================================================================
-- アタッチメント側 共通パススルー＆ID送信マイコン (上りコンポジット用)
-- ============================================================================
-- 各アタッチメントに1つずつ配置し、メイン機へ向かう「上りコンポジット」に挟むだけで
-- 接続順のIDリスト (Number ch1..8)、返信データ領域 (Number ch17..31 非シフト)、
-- および給油完了信号 (Bool ch31) を自動リレーします。
--
-- [プロパティ]
--   Attachment ID (Number)
--     1 = ジェネリック機輸送アタッチメント (GEN)
--     2 = 鉱石積載アタッチメント (ORE)
--     3 = ドリルアタッチメント (DRL)
--
-- [Composite 入力]
--   Number ch1..7   : 下流アタッチメントからのIDリスト (未接続時は0、最大8台)
--   Number ch14     : (GENのみ) LiquidMeter ch2 (DSL量) を Composite Write ch14 で合成
--   Number ch15     : (GENのみ) LiquidMeter ch3 (JET量) を Composite Write ch15 で合成
--   Number ch16     : (GENのみ) 母機が下りNumber ch1で割り当てた油種返信ch番号 (17..31)
--   Number ch17..31 : 下流からの返信データ領域 (シフトせずそのままパススルー)
--   Number ch32     : 未使用 (旧・油種コード直接入力は廃止)
--   Bool ch1, 2     : 予約 (メイン機のHOTAS切離し選択/決定入力と混ざらないよう遮断)
--   Bool ch3..30    : 下流からのパススルー
--   Bool ch31       : 下流アタッチメントからの給油完了信号
--   Bool ch32       : (GENのみ) 空輸機からの給油完了信号
--
-- [Composite 出力] -> 上流アタッチメント or メイン機へ
--   Number ch1      : このアタッチメントのID
--   Number ch2..8   : 下流から来たIDリスト (1チャンネルずつ後ろへシフト)
--   Number ch17..31 : 下流の返信データ (非シフト) + GENの油種返信 (割当chへ書込)
--                     ※GENは N14(DSL) と N15(JET) を比較し N14>N15 なら 1(DSL), N15>N14 なら 2(JET)
--   Bool ch1, 2     : false (切離し選択/決定入力への逆流防止)
--   Bool ch3..30    : そのままパススルー
--   Bool ch31       : 下流の給油完了 OR このアタッチメントの給油完了 (ch32)
-- ============================================================================

local myId = math.floor(property.getNumber("Attachment ID") + 0.5)

function onTick()
    -- IDリスト領域: 自分のIDをch1にセットし、下流のch1..7をch2..8へシフト (最大8台)
    output.setNumber(1, myId)
    for i = 1, 7 do
        output.setNumber(i + 1, input.getNumber(i))
    end

    -- 返信データ領域 (ch17..31): シフトせずそのままパススルー
    for i = 17, 31 do
        output.setNumber(i, input.getNumber(i))
    end

    -- GEN (ID=1): LiquidMeterのDSL(N14)/JET(N15)を比較し、割当ch(N16, 17..31)で油種を返信
    if myId == 1 then
        local replyCh = math.floor(input.getNumber(16) + 0.5)
        local dsl = input.getNumber(14)
        local jet = input.getNumber(15)
        local fuelType = 0
        if dsl > jet and dsl > 0 then
            fuelType = 1
        elseif jet > dsl and jet > 0 then
            fuelType = 2
        end
        if replyCh >= 17 and replyCh <= 31 and fuelType > 0 then
            output.setNumber(replyCh, fuelType)
        end
    end

    -- Bool ch1, 2 は切離し専用入力のため遮断し、ch3..30 をパススルー
    output.setBool(1, false)
    output.setBool(2, false)
    for i = 3, 30 do
        output.setBool(i, input.getBool(i))
    end

    -- 給油完了信号 (ch31) を下流とローカル入力 (ch32) でOR合成して上流へ送る
    output.setBool(31, input.getBool(31) or input.getBool(32))
end
