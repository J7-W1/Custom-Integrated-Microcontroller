# Custom-Integrated-Microcontroller
stormworksで作成した機体に搭載された統合制御マイコンの詳細情報

[SPECIFICATION.md](https://github.com/user-attachments/files/36921200/SPECIFICATION.md)
# 統合制御マイコン（Integrated Control）設計仕様書

## 1. 文書情報

| 項目 | 内容 |
|---|---|
| システム名 | Stormworks アタッチメント統合制御マイコン（Integrated Control） |
| 版数 | 1.6（LiquidMeter による油種自動判別を `AttachmentNode.lua` へ統合） |
| 更新日 | 2026-12-27 |
| 対象プラットフォーム | Stormworks: Build and Rescue（Lua 5.3 / LifeBoatAPI） |
| 主対象ファイル | [MyMicrocontroller.lua](file:///f:/SteamLibrary/steamapps/common/Stormworks/microcontroller/Integrated%20Control/MyMicrocontroller.lua)（メイン機側）<br>[AttachmentNode.lua](file:///f:/SteamLibrary/steamapps/common/Stormworks/microcontroller/Integrated%20Control/AttachmentNode.lua)（アタッチメント側・上り用）<br>[AttachmentDetach.lua](file:///f:/SteamLibrary/steamapps/common/Stormworks/microcontroller/Integrated%20Control/AttachmentDetach.lua)（アタッチメント側・下り切離し中継用） |
| 連携対象ファイル | [test3/MyMicrocontroller.lua](file:///f:/SteamLibrary/steamapps/common/Stormworks/microcontroller/test3/MyMicrocontroller.lua)（飛行用HMD） |
| ビルドサイズ（参考） | メイン機（`mymicrocontroller.lua`）：v1.3実測 3,929 文字 / 上限 4,096 文字（**v1.4/1.5はF7再ビルド要**／`Axis 5` 削除によりv1.3と同等以下）<br>上りノード（`attachmentnode.lua`）：v1.3実測 695 文字 / 上限 4,096 文字（**F7再ビルド要**）<br>下り切離し（`attachmentdetach.lua`）：v1.3実測 623 文字 / 上限 4,096 文字（**v1.5はF7再ビルド要**）<br>飛行HMD（`test3` `mymicrocontroller.lua`）：実測 **1,996 文字** / 上限 4,096 文字 |

### 改訂履歴

| 版数 | 日付 | 変更内容 |
|---|---|---|
| 1.0 | 2026-12-23 | 初版作成（識別・キー自動割当・給油制御・`test3` 非干渉HMD） |
| 1.1 | 2026-12-23 | 油種自動識別・返信ch動的割当機能を追加（下り `N1=17` 割当、上り非シフト `N17` 返信、`DSL ch31` / `JET ch32` 分離）。 |
| 1.2 | 2026-12-24 | 最大接続数を 8 台に変更（`Number ch1..8`）。アタッチメント切離し機能と `AttachmentDetach.lua` を追加。HMDに選択中(`>`)／切離し中(`!`)表示を追加。`screen.setColor` 第4引数の括弧漏れ修正。 |
| 1.3 | 2026-12-24 | 切離し決定入力をHOTAS `Bool ch1` に変更し、通常ホットキー割当を `ch2..30` に限定。`AttachmentNode.lua` で上り `Bool ch1` を遮断。 |
| 1.4 | 2026-12-25 | `Axis 5`（`Number ch32`）を廃止。切離し対象選択を HOTAS `Bool ch1`（下流ループ）、決定を HOTAS `Bool ch2`、通常ホットキー割当を `ch3..30` へシフト。`AttachmentNode.lua` で上り `Bool ch1, 2` を遮断。`AttachmentDetach.lua` の `Bool ch30` を負論理（`true`=接続維持、`false`=接続解除）に統一。 |
| 1.5 | 2026-12-25 | 切離し直後の再接続防止のため、[AttachmentDetach.lua](file:///f:/SteamLibrary/steamapps/common/Stormworks/microcontroller/Integrated%20Control/AttachmentDetach.lua) に **2秒間（`120 tick` / 60 TPS）`Bool ch30 = false`（切断状態）を自己保持するリフレッシュタイマー** を追加。 |
| 1.6 | 2026-12-27 | 別系統だった `GEN` の油種判別を [AttachmentNode.lua](file:///f:/SteamLibrary/steamapps/common/Stormworks/microcontroller/Integrated%20Control/AttachmentNode.lua) へ統合。LiquidMeter の `Number ch2`（DSL量）→ 上りLua入力 `N14`、`ch3`（JET量）→ 上りLua入力 `N15` で受け取り、浮動小数点比較（`N14>N15 and N14>0` → `1` / `N15>N14 and N15>0` → `2` / 同量・空・負値 → `0`）して割当ch（`N16`）へ返信。旧 `Number ch32` 直接油種入力は廃止。 |

---

## 2. 概要・目的・システム構成

### 2.1 目的
メイン機に直列接続される最大8台のアタッチメントの種類と接続順を自動識別し、HOTASシートのホットキー（`Bool ch3..30`）を接続順に合わせて自動割り当てする。`Bool ch1` は切離し対象選択、`Bool ch2` は切離し決定専用とする。あわせて、`GEN` 接続時の油種選択自動化による誤給油防止、任意アタッチメントの遠隔切離し制御（再接続防止の2秒間切断保持付き）、および既存飛行用HMD（`test3`）と干渉しない左側エリアへの状態表示を行う。

### 2.2 主要機能
1. **接続アタッチメント識別**：上りコンポジットの `Number ch1..8` デイジーチェーン・シフト方式で接続順と種別IDを自動取得（最大8台）。
2. **操作キー自動割り当て**：接続順に応じてHOTASホットキー `3`〜`30` を先頭から詰めて各機能へ割り当て。同一種別（`shared = true`）は1組のキーで複数台を同時制御。
3. **油種自動識別・誤給油防止制御**：`GEN` 接続時に母機が返信チャンネル番号（`17`）を割り当てて下り通知し、`GEN` から非シフト領域 `Number ch17` で返信された油種（`DSL` / `JET`）に対応する給油出力のみをONにする（未受信・不正値時は一切給油しない）。
4. **アタッチメント遠隔切離し制御**：HOTASシートの `Bool ch1` で切離し対象を下流へ1つずつループ選択し、`Bool ch2` で決定。対象番号を `15 tick` ワンショットパルスで下り `Number ch3` へ送出し、各アタッチメントの `AttachmentDetach.lua` が減算中継・接続解除（負論理 `Bool ch30 = false` を **2秒間＝`120 tick` 自己保持**）を実行する。
5. **HMD映像表示**：既存飛行用HMDの左側に透過オーバーレイ描画し、解像度に応じてフル縦1列／コンパクト2列を自動切替。選択中／切離し中のスロットも強調表示する。

### 2.3 全体構成図

```mermaid
flowchart LR
    HOTAS["HOTASシート (B1=選択, B2=決定, B3..30=キー)"]
    T3["test3 飛行用HMD Lua"]
    MAIN["メイン機 Lua (MyMicrocontroller)"]
    DSL_P["メイン機 DSL給油系統"]
    JET_P["メイン機 JET給油系統"]
    HMD["HOTASシート HMD"]

    subgraph CHAIN["直列アタッチメント群 (最大8台 / 例: ORE -> GEN -> DRL)"]
        direction LR
        A1["Attachment 1: ORE (ID=2)"]
        A2["Attachment 2: GEN (ID=1)"]
        A3["Attachment 3: DRL (ID=3)"]
    end

    HOTAS -->|"Bool ch1..30"| MAIN
    T3 -->|"Video"| MAIN
    MAIN -->|"Video (透過重畳)"| HMD
    MAIN -->|"Bool ch31 (DSL)"| DSL_P
    MAIN -->|"Bool ch32 (JET)"| JET_P

    MAIN -->|"下り (B1..32, N1=割当ch, N3=切離し)"| A1
    A1 -->|"下り (AttachmentDetach中継)"| A2
    A2 -->|"下り (AttachmentDetach中継)"| A3

    A3 -->|"上り (IDシフト + N17..31直通)"| A2
    A2 -->|"上り (N17=油種 + B31=完了)"| A1
    A1 -->|"上り (N1..8=ID, N17=油種, B31=完了)"| MAIN
```

---

## 3. アタッチメント定義一覧

`MyMicrocontroller.lua` 内の `D`（`DEFS`）テーブルで定義される種別一覧。

| ID | 正式名称 | HMD表示名 | 1文字短縮 | 複数接続時キー共有 (`shared`) | 表示色 (R,G,B) | 搭載機能（ラベル / 短縮 / 出力Bool ch） |
|---:|---|---|---|:---:|---|---|
| `1` | ジェネリック機輸送アタッチメント | `GEN` | `G` | あり (`true`) | `(110, 210, 255)` | 座席キー割り当てなし（油種返信ch割当・油種別給油制御のみ） |
| `2` | 鉱石積載アタッチメント | `ORE` | `O` | あり (`true`) | `(255, 200, 70)` | 排出ポート1（`DMP1` / `D1` / `ch1`）<br>排出ポート2（`DMP2` / `D2` / `ch2`）<br>排出ポート3（`DMP3` / `D3` / `ch3`）<br>排出ポート4（`DMP4` / `D4` / `ch4`） |
| `3` | ドリルアタッチメント | `DRL` | `D` | あり (`true`) | `(255, 130, 80)` | 採掘ドリル用エンジン（`DRL` / `DR` / `ch5`） |
| その他 | 未定義アタッチメント | `U<id>` | `U` | なし (`false`) | `(180, 180, 180)` | なし（識別・接続順表示・切離し対象選択のみ） |

> 備考：現在の3種はすべて `shared = true` のため、同じ種別を複数台直列接続してもキー消費は初出の1回のみで、同一出力チャンネル経由で全機同時動作する。

---

## 4. 信号・チャンネル仕様

### 4.1 メイン機マイコン外枠ノード（外部入出力）

| 方向 | 種別 | 個数 | 用途 |
|---|---|---:|---|
| 入力 | Composite | 1 | HOTASシートからの入力（`Bool ch1`=切離し選択、`Bool ch2`=切離し決定、`Bool ch3..30`=ホットキー） |
| 入力 | Composite | 1 | アタッチメント群からの上り信号（`Number ch1..8` IDリスト＋`Number ch17..31` 返信データ＋`Bool ch31` 給油完了） |
| 入力 | Video | 1 | 飛行用HMD（`test3`）映像入力（別マイコンで合成時） |
| 出力 | Composite | 1 | アタッチメント群への下り信号（`Bool ch1..32` ＋ `Number ch1..3`） |
| 出力 | On/Off (Bool) | 2 | メイン機 給油ポンプ／バルブ制御（Lua出力 `Bool ch31`=**DSL**、`Bool ch32`=**JET** を分岐） |
| 出力 | Video | 1 | HOTASシートHMD映像出力 |

> ※ `Axis 5` の個別Number入力は廃止済み。  
> ※ 上りコンポジットを合成する際、`Bool ch1, ch2` はHOTAS側から取り、上り側の `false` で上書きしないこと。

### 4.2 メイン機 Lua 入力 Composite（`input`）

#### Bool チャンネル（1〜32）

| ch | 信号名 | 送信元 | 内容 |
|---:|---|---|---|
| `1` | **切離し対象選択 (`sb`)** | HOTASシート `Bool ch1` | 立ち上がりで選択対象を下流へ1つシフト（末尾→先頭ループ） |
| `2` | **切離し決定 (`db`)** | HOTASシート `Bool ch2` | 立ち上がりで選択中スロットを切離し決定（15 tick パルス） |
| `3..30` | ホットキー 3〜30 | HOTASシート | 接続順・種別に応じて動的に各機能へ割り当て（最大28機能） |
| `31` | 給油完了信号 (`rD`) | 上りコンポジット (`GEN`経由) | `true`: 給油完了、`false`: 給油未完了 |
| `32` | 未使用 | - | - |

#### Number チャンネル（1〜32）

| ch | 信号名 | 送信元 | 内容 |
|---:|---|---|---|
| `1..8` | アタッチメントIDリスト（シフト領域） | 上りコンポジット | 接続順の種別ID（`ch1`=メイン機に最も近い機体）。走査数は `Max Attachments`（既定 `8`、範囲 `1..8`）。`0` 以下で終端判定 |
| `9..16` | 未使用 | - | 予備 |
| `17` | 油種コード返信（既定割当ch） | 上りコンポジット (`GEN`経由) | 非シフト領域。`0`=未受信、`1`=ディーゼル(`DSL`)、`2`=ジェット燃料(`JET`) |
| `18..31` | 返信データ領域（拡張枠） | 上りコンポジット | 非シフトのまま通過する将来の返信領域 |
| `32` | 未使用 | - | 予備（`Axis 5` 廃止） |

### 4.3 メイン機 Lua 出力 Composite（`output`）

#### Bool チャンネル（1〜32）

| ch | 信号名 | 宛先 | 内容 |
|---:|---|---|---|
| `1` | `ORE` 排出ポート1 (`DMP1`) | 下りコンポジット → `ORE` | 排出指示（トグル） |
| `2` | `ORE` 排出ポート2 (`DMP2`) | 下りコンポジット → `ORE` | 排出指示（トグル） |
| `3` | `ORE` 排出ポート3 (`DMP3`) | 下りコンポジット → `ORE` | 排出指示（トグル） |
| `4` | `ORE` 排出ポート4 (`DMP4`) | 下りコンポジット → `ORE` | 排出指示（トグル） |
| `5` | `DRL` エンジン制御 (`DRL`) | 下りコンポジット → `DRL` | 採掘ドリル用エンジン制御（トグル） |
| `6..29` | 未使用 | - | 将来アタッチメント追加用（常時 `false`） |
| `30` | 未使用（下りローカル予約） | - | 各アタッチメントの `AttachmentDetach.lua` が自機コネクタ接続制御用に出力 |
| `31` | **DSL給油制御** | メイン機DSL給油系統／下り任意 | `hG and not rD and fT == 1` のとき `true` |
| `32` | **JET給油制御** | メイン機JET給油系統／下り任意 | `hG and not rD and fT == 2` のとき `true` |

#### Number チャンネル（1〜32）

| ch | 信号名 | 宛先 | 内容 |
|---:|---|---|---|
| `1` | **油種返信ch割当 (`asg`)** | 下りコンポジット → `GEN` | `GEN` 接続時は **`17`**、未接続時は **`0`** |
| `2` | **受信油種コード (`fT`)** | メイン機計器／任意 | 有効な受信油種コード（`1`=DSL、`2`=JET、未受信／不正時は `0`） |
| `3` | **切離し信号 (`dTg`)** | 下りコンポジット → `AttachmentDetach` | 通常 `0`。決定時に選択スロット番号 **`1..8`** を **15 tick** パルス出力 |
| `4..32` | 未使用 | - | 予備 |

---

### 4.4 アタッチメント側マイコン外枠ノード（共通＋種別別）

| 対象 | 方向 | 種別 | 個数 | 用途 |
|---|---|---|---:|---|
| 全種共通 | 入力 | Composite | 1 | 下流からの上り信号（末尾機で未接続なら0/`false`） |
| 全種共通 | 出力 | Composite | 1 | 上流／メイン機への上り信号（`AttachmentNode.lua` 出力） |
| 全種共通 | 入力 | Composite | 1 | 上流／メイン機からの下り信号（`AttachmentDetach.lua` 入力） |
| 全種共通 | 出力 | Composite | 1 | 下流への下り信号（`AttachmentDetach.lua` 出力） |
| 全種共通 | 出力 | On/Off (Bool) | 1 | **上流側コネクタ接続制御**（`AttachmentDetach.lua` の出力 `Bool ch30` を分岐。**ON=接続待機/維持、OFF=解除［2秒間自己保持］**） |
| `GEN` (`ID=1`) | 入力 | On/Off (Bool) | 1 | 別機体からの給油完了信号（上りLua入力 `Bool ch32` へ合成） |
| `GEN` (`ID=1`) | 入力 | Composite (または Number×2) | 1 (または2) | **LiquidMeter 出力**（`ch2`=DSL量を上りLua入力 **`Number ch14`**、`ch3`=JET量を **`Number ch15`** へ合成） |
| `GEN` (`ID=1`) | 内部配線 | - | - | 下り `Number ch1`（割当ch番号）を `Composite Read` → 上りLua入力 `Number ch16` へ合成 |
| `GEN` (`ID=1`) | 出力 | On/Off (Bool) | 2 | （任意）DSL/JET給油中表示（下り `Bool ch31` / `ch32` を分岐） |
| `ORE` (`ID=2`) | 出力 | On/Off (Bool) | 4 | 排出ポート1〜4（下り `Bool ch1..4` を分岐） |
| `DRL` (`ID=3`) | 出力 | On/Off (Bool) | 1 | ドリルエンジン制御（下り `Bool ch5` を分岐） |

### 4.5 アタッチメント側 上りLua（`AttachmentNode.lua`）

#### 入力（`input`）

| 種別 | ch | 内容 |
|---|---:|---|
| Bool | `1, 2` | 予約入力。切離し選択／決定信号への逆流防止のため上流出力では `false` |
| Bool | `3..30` | 下流からのパススルー |
| Bool | `31` | 下流からの給油完了信号 |
| Bool | `32` | 自アタッチメントの給油完了信号（`GEN` のみ使用） |
| Number | `1..7` | 下流からのIDリスト（シフト領域、最大8台） |
| Number | `8..13` | 未使用 |
| Number | `14` | **（`GEN` のみ）LiquidMeter `ch2`（DSL量）**（`Composite Write ch14` で合成） |
| Number | `15` | **（`GEN` のみ）LiquidMeter `ch3`（JET量）**（`Composite Write ch15` で合成） |
| Number | `16` | （`GEN` のみ）下り `Number ch1` から取得した母機割当の返信ch番号（`17..31`） |
| Number | `17..31` | 下流からの返信データ領域（**非シフト**） |
| Number | `32` | 未使用（旧・油種コード直接入力は廃止） |

#### 出力（`output`）

| 種別 | ch | 内容 |
|---|---:|---|
| Bool | `1, 2` | `false`（切離し選択／決定入力への逆流防止） |
| Bool | `3..30` | 入力 `Bool ch3..30` をパススルー |
| Bool | `31` | `input.getBool(31) or input.getBool(32)`（OR合成リレー） |
| Bool | `32` | 未使用 |
| Number | `1` | プロパティ `Attachment ID` を四捨五入した整数値（自機ID） |
| Number | `2..8` | 入力 `Number ch1..7` を1チャンネル後ろにシフトして出力 |
| Number | `17..31` | 入力 `Number ch17..31` を非シフトでパススルー。<br>※ `myId == 1`（`GEN`）かつ `17 <= replyCh <= 31` のとき、`N14`（DSL量）と `N15`（JET量）を比較し、`N14 > N15 and N14 > 0` なら `1`（DSL）、`N15 > N14 and N15 > 0` なら `2`（JET）を `output.setNumber(replyCh, fuelType)` で返信（同量・空・負値は書込なし） |
| Number | `9..16`, `32` | 未使用 |

### 4.6 アタッチメント側 下りLua（`AttachmentDetach.lua`）

#### 入力（`input`）

| 種別 | ch | 内容 |
|---|---:|---|
| Bool | `1..29`, `31..32` | 上流からのパススルー |
| Bool | `30` | 無視（自機判定で上書きするため誤伝播しない） |
| Number | `1, 2, 4..32` | 上流からのパススルー（`ch1`=割当ch、`ch2`=油種コード） |
| Number | `3` | 切離し信号（`0`=無視、`1`=自機切離し＋**2秒保持開始/リフレッシュ**、`>=2`=値 `-1` を下流へ中継） |

#### 出力（`output`）

| 種別 | ch | 内容 |
|---|---:|---|
| Bool | `1..29`, `31..32` | 入力をそのままパススルー |
| Bool | `30` | **自機上流コネクタ接続制御（負論理＋2秒保持）**：`releaseTimer > 0` の間は **`false`（接続解除維持）**、`releaseTimer == 0` のとき **`true`（接続待機/維持）** |
| Number | `1, 2, 4..32` | 入力をそのままパススルー |
| Number | `3` | 入力が `>= 2` のとき `値 - 1`、それ以外は `0` |

### 4.7 飛行用 HMD（`test3`）参考チャンネル仕様

`test3/MyMicrocontroller.lua` の入力仕様（メイン機LuaのCompositeとは別系統）。

| 種別 | ch | 内容 | 単位 |
|---|---:|---|---|
| Number | `1` | 対気／対地速度 | m/s（プロパティで換算表示） |
| Number | `2` | 高度 | m |
| Number | `3` | 方位（コンパス） | signed turns（東が負） |
| Number | `4` | ピッチ角 | turns |
| Number | `5` | エンジンRPS | RPS |
| Number | `6` | ロール角 | turns |
| Number | `9` | HOTASシート Look X | signed turns |
| Number | `10` | HOTASシート Look Y | signed turns（下が負、上が正） |

---

## 5. プロパティ設定一覧

| 対象スクリプト | プロパティ名 | 型 | デフォルト / 未設定時 | 有効範囲・値 | 説明 |
|---|---|---|---|---|---|
| `MyMicrocontroller.lua` | `Use Internal Toggle` | On/Off (Bool) | `false` | `false` / `true` | `false`: 座席側Toggle設定＋安全ロック<br>`true`: 座席側Push設定＋Lua内部トグル保持 |
| `MyMicrocontroller.lua` | `Max Attachments` | Number | `8` | **`1..8`**（範囲外は `8`） | IDリスト走査スロット数（最大8台） |
| `AttachmentNode.lua` | `Attachment ID` | Number | 必須設定（未設定時は`0`） | `1`=GEN, `2`=ORE, `3`=DRL | 上り `Number ch1` へ送出する自アタッチメントID |
| `test3/MyMicrocontroller.lua` | `Units of Speed` | Text | `Kph` 相当 | `Kph` / `Knot` / `mph` | 速度表示の換算単位（`3.6` / `1.943844` / `2.236936`） |

---

## 6. 機能仕様・制御ロジック

### 6.1 接続識別とID丸め
- 毎tick、`Number ch1` から `ch(maxS)`（最大 `8`）まで順に読み取り、`math.floor(val + 0.5)` で整数化する。
- `id <= 0` を検出した時点で走査を終了する（終端扱い）。
- `id == 1` が1つ以上存在する場合、`hG = true` とする。
- 未定義の正整数IDはキー割り当てを行わず、HMD上に `U<id>` として表示する。

### 6.2 キー自動割り当てルール
- `ord` 配列の先頭（メイン機に近い側）から順に走査し、機能数1以上のアタッチメントにホットキー `3` から連続で割り当てる（`Bool ch1` は切離し選択、`Bool ch2` は切離し決定専用）。
- `shared = true` の種別は2台目以降をスキップし、初出位置の割り当てキーを共有する。
- 割り当てキー番号が `M (30)` を超える場合、割り当てをスキップする（通常ホットキーは最大28個）。

**割り当て例**

| 接続順（`Number ch1, ch2, ...`） | キー割り当て結果 | 下り `Number ch1`（割当ch） |
|---|---|---:|
| なし（`0`） | 割り当てなし | `0` |
| `GEN` (`1`) | 割り当てなし | `17` |
| `GEN -> ORE -> ORE -> DRL` (`1,2,2,3`) | `K3..6`: `DMP1..4` (`outCh 1..4`)<br>`K7`: `DRL` (`outCh 5`) | `17` |
| `DRL -> ORE` (`3,2`) | `K3`: `DRL` (`outCh 5`)<br>`K4..7`: `DMP1..4` (`outCh 1..4`) | `0` |

### 6.3 トグル動作モードと誤動作防止

| 項目 | `Use Internal Toggle = false`（既定） | `Use Internal Toggle = true` |
|---|---|---|
| 推奨HOTAS設定 | Toggle（押すたびに座席側でON/OFF） | Push（押している間だけON） |
| 状態保持場所 | 座席側の入力状態 | Lua内部（`fSt[outCh]`） |
| 切断時の処理 | `fSt[ch]=false`, `lk[ch]=false` | `fSt[ch]=false`（安全リセット） |
| 接続順変更でキー移動した時 | 移動直後に該当キーがONなら **`lk[ch]=true`（`LK`表示）** とし、一度OFFに戻すまで出力を抑止 | 出力ch単位で状態を保持し、勝手にON/OFF反転しない |
| 再割り当て後の解除方法 | キーを1回OFFにする | 不要 |

### 6.4 油種判別（LiquidMeter統合）・油種コード定義・給油制御真理値表

**`GEN` 側油種判別（[AttachmentNode.lua](file:///f:/SteamLibrary/steamapps/common/Stormworks/microcontroller/Integrated%20Control/AttachmentNode.lua)）**
- LiquidMeter の `Number ch2`（DSL量）→ `input N14`、`Number ch3`（JET量）→ `input N15` を生の浮動小数点値で比較（少量残留でも正確に判別するため整数丸めは行わない）。
  - `dsl > jet and dsl > 0` → `1`（DSL）
  - `jet > dsl and jet > 0` → `2`（JET）
  - 同量（空タンク `0 == 0` を含む）または正の値なし → `0`（返信しない＝安全側で給油停止）
- `N14, N15, N16` は上り出力へコピーされないため、`GEN` ローカルで完結する。

| コード | 油種名 | 意味 |
|---:|---|---|
| `0` | 未受信 | 油種情報が届いていない（**給油禁止**） |
| `1` | ディーゼル（Diesel） | `Bool ch31`（DSL）のみ許可 |
| `2` | ジェット燃料（Jet Fuel） | `Bool ch32`（JET）のみ許可 |
| その他 | 不正値 | 異常コード（**給油禁止**） |

| `GEN` 接続 | 給油完了 (`in B31`) | 返信油種 (`in N17`) | `out N1` (割当ch) | `out N2` (油種) | `out B31` (DSL) | `out B32` (JET) | HMDヘッダー | `GEN`行バッジ |
|:---:|:---:|:---:|---:|---:|:---:|:---:|:---:|:---:|
| `false` | 任意 | 任意 | `0` | `0` | `false` | `false` | 非表示 | （行なし） |
| `true` | `false` | `0`（未受信） | `17` | `0` | `false` | `false` | `WAIT`（灰青） | `??` |
| `true` | `false` | `1`（DSL） | `17` | `1` | **`true`** | `false` | `DSL`（橙） | `DS` |
| `true` | `false` | `2`（JET） | `17` | `2` | `false` | **`true`** | `JET`（水色） | `JT` |
| `true` | `false` | その他（不正） | `17` | `0` | `false` | `false` | `ERR`（赤） | `ER` |
| `true` | `true` | `1` or `2` | `17` | `1` or `2` | `false` | `false` | `FULL`（緑） | `OK` |
| `true` | `true` | `0`（未受信） | `17` | `0` | `false` | `false` | `WAIT`（灰青） | `??` |
| `true` | `true` | その他（不正） | `17` | `0` | `false` | `false` | `ERR`（赤） | `ER` |

### 6.5 アタッチメント切離しロジック

- **選択範囲管理**：未接続時は `sI = 0`。接続ありで `sI < 1` なら `1`、`sI > #ord` なら `#ord` へクランプ。
- **対象選択（`input B1` = HOTAS `Bool ch1`）**：
  - 立ち上がり（`sb and not pSB`）ごとに `sI = sI % #ord + 1`。
  - 下流へ1つずつシフトし、末尾（`#ord`）で押すと先頭（`1`）に戻るループ動作。
- **切離し決定（`input B2` = HOTAS `Bool ch2`）**：
  - 待機中（`dT == 0`）に立ち上がり（`db and not pDB`）を検知すると、`dTg = sI`、`dT = 15` をセット。
  - パルス中（`dT > 0`）は毎tick `dT` を減算し、`output N3 = dTg` を送出。`dT == 0` になったら `dTg = 0` に戻す。
  - ボタンを押しっぱなしにしても1回につき1台しか切離さない。
- **アタッチメント側の減算中継・2秒間切断保持（`AttachmentDetach.lua` / 負論理）**：
  - 定数 `RELEASE_TICKS = 120`（Stormworks 60 TPS × 2秒）。
  - `d = math.floor(input.getNumber(3) + 0.5)`
  - `d == 1` → `releaseTimer = 120`（受信中は毎tickリフレッシュ）、`out N3 = 0`
  - `d >= 2` → `out N3 = d - 1`
  - `d <= 0` → `out N3 = 0`
  - `d ~= 1 and releaseTimer > 0` → `releaseTimer = releaseTimer - 1`
  - `output Bool ch30 = (releaseTimer == 0)`（**`releaseTimer > 0` の間は切断状態 `false` を自己保持**し、上流コンポジットが切れて `d=0` になっても即座に再接続しない。2秒経過後に自動で `true` 接続待機へ復帰）

### 6.6 切離し通信シーケンス（例：2番目 `GEN` を切離す場合）

```mermaid
sequenceDiagram
    participant P as "HOTASシート"
    participant M as "メイン機 Lua"
    participant A1 as "1: ORE (AttachmentDetach)"
    participant A2 as "2: GEN (AttachmentDetach)"
    participant A3 as "3: DRL (AttachmentDetach)"

    P->>M: "B1=HOTAS Bool ch1(true) 押下"
    M->>M: "sI: 1 -> 2 (HMD 2> 表示)"
    P->>M: "B2=HOTAS Bool ch2(true) 押下"
    M->>A1: "下り N3=2 (15 tick パルス / HMD 2! 表示)"
    A1->>A1: "d=2 -> B30=true(維持), 次段へ 2-1=1"
    A1->>A2: "下り N3=1"
    A2->>A2: "d=1 -> releaseTimer=120, B30=false(解除), 次段へ 0"
    A2->>A3: "下り N3=0"
    A3->>A3: "d=0 -> B30=true(維持), 次段へ 0"
    Note over A2: "物理切断で N3=0 になっても 120 tick (2秒) 間 B30=false を自己保持"
    A2->>A2: "120 tick 経過後 -> B30=true(接続待機復帰)"
```

---

## 7. HMD 映像表示仕様

### 7.1 映像合成方式
**`test3` Lua Video Output → `Integrated Control` Lua Video Input → HOTASシートHMD** の順に直列接続して透過オーバーレイ描画する。

### 7.2 既存HMD（`test3`）との干渉回避・配置変更記録
- `test3/MyMicrocontroller.lua` の変更点（最低限の2行のみ）：
  - `HDG` ラベルおよび角度数値（変更前：左下 `x = margin`）を、右下 `RPS` の左隣 **`drawTextRight(width - margin - 30, height - 14 / -7, ...)`** へ移動。
  - `SPD`・`ALT`・`RPS`・コンパス・テープ・姿勢指示器は未変更。
- `Integrated Control` の描画開始座標：
  - `mx = math.max(2, math.floor(w * 0.04))`（`test3` と同一マージン）
  - `y = (h >= 64) and 46 or math.max(2, math.floor(h * 0.04))`（`SPD` 下端 `y=44` から 2px 離した位置）

### 7.3 表示モード切替条件
行高 `lh = 6`、フル必要高さ `fullNeed = (1 + #ord + #ks) * 6 + (#ks > 0 and 2 or 0)` として判定する。

| モード | 条件 | 接続順表示 | キー一覧表示 |
|---|---|---|---|
| 未接続 | `#ord == 0` | `ATT:NONE` のみ表示 | 非表示 |
| フル縦1列 | `h - y + lh - 2 >= fullNeed` | 1行1スロット（通常 `2:ORE` / 選択中 **`2>ORE`** / 切離し中 **`2!ORE`**） | 1行1キー（例：` 3:DMP1 ■ON` / ` 4:DMP2 □--` / `LK`） |
| コンパクト2列 | 上記未満 | 横並び1文字短縮（例：`1G 2O 3O 4D`、選択／切離し中は色強調＋下線） | 2列×短縮ラベル＋4×4インジケータ（例：`3:D1■  4:D2□`） |

### 7.4 カラーパレット

| 要素 | RGBA | 意味 |
|---|---|---|
| ヘッダー / タイトル | `(0, 210, 225, 220)` | `ATT:N` / `ATT:NONE` |
| 区切り線 | `(0, 180, 200, 150)` | 接続順とキー一覧の境界 |
| 通常スロット / キー番号 | `(200..220, 220..235, 225..240, 210..220)` | 非選択スロット番号・ホットキー番号 |
| 切離し選択中 (`>` / 下線) | `(255, 115, 80, 255)` | `Bool ch1` で選択中のアタッチメント |
| 切離し実行中 (`!` / 下線) | `(255, 60, 60, 255)` | 15 tick 切離しパルス送出中 |
| `DSL` / `DS` | `(255, 195, 45, 235)` | ディーゼル給油中 |
| `JET` / `JT` | `(90, 220, 255, 235)` | ジェット燃料給油中 |
| `FULL` / `OK` | `(50, 255, 110, 235)` | 給油完了 |
| `WAIT` / `??` | `(160, 185, 195, 235)` | 油種返信待ち（給油停止） |
| `ERR` / `ER` | `(255, 95, 70, 235)` | 不正油種コード（給油停止） |
| インジケータ `ON` | `(50, 255, 110, 235)` | 機能ON（塗りつぶし `drawRectF`） |
| インジケータ `--` | `(95, 125, 130, 175)` | 機能OFF（枠のみ `drawRect`） |
| インジケータ `LK` | `(255, 100, 70, 230)` | 誤動作防止ロック中（枠のみ `drawRect`） |

### 7.5 解像度別 描画領域・非干渉検証結果（`GEN -> ORE -> ORE -> DRL` 時）

| 解像度 (`w × h`) | 適用モード | 左パネル描画範囲 (BBox) | `test3` テキスト干渉数 | `HDG`-`RPS` 干渉数 |
|---|---|---|---:|---:|
| `96 × 96`（3×3相当） | コンパクト2列 | `(3, 46) - (56, 76)` | `0` | `0` |
| `160 × 90` | コンパクト2列 | `(6, 46) - (59, 76)` | `0` | `0` |
| `192 × 108` | コンパクト2列 | `(7, 46) - (60, 76)` | `0` | `0` |
| `288 × 162` | フル縦1列 | `(11, 46) - (64, 106)` | `0` | `0` |

---

## 8. 制約・注意事項・エッジケース

1. **Luaコード文字数上限**：Stormworksの1 Luaブロック上限は4,096文字。変更後は VSCode で `F7` 再ビルドし、`_build/out/release/*.lua` が4,096文字以内であることを確認してからゲーム内へ貼り付ける。
2. **最大接続数**：IDリストは `Number ch1..8`（最大 **8台**）。9台目以降のIDはシフト処理および走査上限により破棄される。
3. **切離し入力とホットキーの分離**：HOTASシート `Bool ch1`（切離し選択）・`Bool ch2`（切離し決定）はホットキー割当から除外する（通常ホットキーは `ch3..30`）。上り `AttachmentNode.lua` も `Bool ch1, ch2` を遮断する。メイン機Logicタブで上りコンポジットを合成する際は `Bool ch1, ch2` をHOTAS側から取り、上り信号で上書きしないこと。
4. **コネクタ極性と2秒保持**：`AttachmentDetach.lua` の `Bool ch30` は **`true` = 接続待機／維持、`false` = 接続解除**。`d == 1` を受信すると、`d == 0` に戻った後も **`120 tick`（2秒）間** `false` を自己保持して即再接続を防ぐ。
5. **接続直後の1tick遅延**：`GEN` 接続直後の1 tick目は割当ch (`N1=17`) が未反映のため `fT=0`（`WAIT`）となり給油を開始しない。2 tick目以降に油種返信を受信してから給油が始まる（安全側動作）。
6. **誤給油防止（フェイルセーフ）**：油種コードが `0`（未受信）または `1`/`2` 以外の不正値の場合は、`rD` の状態にかかわらず `DSL`/`JET` 出力はいずれも `false`。
7. **初回接続時の安全ロック**：`Use Internal Toggle = false` では、接続前・起動前からすでにONになっていたキーに対して初回から `LK`（ロック）がかかる。一度OFFへ戻すと通常動作へ復帰する。
8. **複数 `GEN` 接続時の注意**：現在の設計は `GEN` 1台を前提としており、複数台接続時は `Bool ch31` がOR合成、返信ch `17` は上流側 `GEN` の油種が優先される。
9. **コンパクト2列時の2桁キー**：`colIdx * 28` 間隔のため、キー番号が `10` 以上になる場合は列間隔の調整が必要（現状の3種・全5機能では `3..7` のみのため問題なし）。

---

## 9. 新規アタッチメント追加手順

例として `ID=4`（機能2個、`outCh 6, 7`）を追加する場合：

1. [MyMicrocontroller.lua](file:///f:/SteamLibrary/steamapps/common/Stormworks/microcontroller/Integrated%20Control/MyMicrocontroller.lua) の `D` テーブルへ追記する：
   ```lua
   [4] = {"NEW", true, {120, 255, 160}, {{"FN1", 6, "F1"}, {"FN2", 7, "F2"}}}
   ```
2. 新アタッチメントの上りマイコンに [AttachmentNode.lua](file:///f:/SteamLibrary/steamapps/common/Stormworks/microcontroller/Integrated%20Control/AttachmentNode.lua) を流用し、プロパティ `Attachment ID` に `4` を設定する。
3. 下りコンポジットに [AttachmentDetach.lua](file:///f:/SteamLibrary/steamapps/common/Stormworks/microcontroller/Integrated%20Control/AttachmentDetach.lua) を挟み、`Bool ch30` を上流コネクタ（ON維持/OFF解除）へ、`Bool ch6, ch7` を各機能へ配線する。
4. VSCodeで `F7` ビルドし、出力サイズ（4,096文字以下）を確認してゲーム内Luaブロックを更新する。

---

## 10. 検証実績

Lua 5.3 モック環境（`input`/`output`/`screen` 全引数の厳密型チェック付き）で v1.6 ソース3ファイルを全件パス確認済み。

| No. | テスト項目 | 結果 |
|---:|---|:---:|
| T1 | 未接続時の出力OFF（`B1/B2/B3` 無反応）・`out N1/N2/N3=0`・`ATT:NONE` 表示 | PASS |
| T2 | `GEN` 接続時の `N1=17` 割当、`WAIT`/`DSL`/`JET`/`ERR`/`FULL` の遷移と誤給油防止 | PASS |
| T3 | `GEN -> ORE -> ORE -> DRL`（`K3..7` 割当・`B1/B2` 非干渉・フル／コンパクト描画確認） | PASS |
| T4 | `DRL -> ORE` 並べ替え（`K3=DRL`, `K4..7=ORE`）・非GEN時 `N1=0` | PASS |
| T5 | Seat Toggleモード時の再割り当て誤動作防止ロック（`LK`、`K3` 上）と解除動作 | PASS |
| T6 | Internal Toggleモード時の状態保持・`B1/B2` 非干渉・切断リセット | PASS |
| T7 | 未知ID（`ID=9`）接続時の `U9` 表示と非クラッシュ確認 | PASS |
| T8 | `Main <- ORE <- GEN <- DRL` 上り多段チェーン（動的 `ch17` 割当・LiquidMeter `N14/N15` 比較（JET・微小小数DSL・空・同量・負値）・非`GEN`無視・完了リレー・上り `B1/B2` 遮断） | PASS |
| T9 | 9台入力および `Max Attachments=16` 指定時の **最大8台制限**（上り9段チェーン含む） | PASS |
| T10 | `Bool ch1` ループ選択・`Bool ch2` 15 tick ワンショット・`AttachmentDetach` 負論理3段中継・他ch透過・`stale B30=false` 遮断 | PASS |
| T11 | `AttachmentDetach` 2秒保持タイマー（単発 `d=1` で厳密に120 tick OFF維持・15 tick パルスでリフレッシュ後さらに120 tick維持・`d=2` 減算共存） | PASS |
| HMD | `test3` リリースビルドとの4解像度（`96×96` / `160×90` / `192×108` / `288×162`）非干渉検証 | PASS（干渉 `0`） |
