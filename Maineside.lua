--- Developed using LifeBoatAPI - Stormworks Lua plugin for VSCode - https://code.visualstudio.com/download (search "Stormworks Lua with LifeboatAPI" extension)
--- If you have any issues, please report them here: https://github.com/nameouschangey/STORMWORKS_VSCodeExtension/issues - by Nameous Changey


--[====[ HOTKEYS ]====]
-- Press F6 to simulate this file
-- Press F7 to build the project, copy the output from /_build/out/ into the game to use
-- Remember to set your Author name etc. in the settings: CTRL+COMMA


--[====[ EDITABLE SIMULATOR CONFIG - *automatically removed from the F7 build output ]====]
---@section __LB_SIMULATOR_ONLY__
do
    ---@type Simulator -- Set properties and screen sizes here - will run once when the script is loaded
    simulator = simulator
    simulator:setScreen(1, "3x3")
    simulator:setProperty("Use Internal Toggle", false)
    simulator:setProperty("Max Attachments", 8)

    -- Runs every tick just before onTick; allows you to simulate the inputs changing
    ---@param simulator Simulator Use simulator:<function>() to set inputs etc.
    ---@param ticks     number Number of ticks since simulator started
    function onLBSimulatorTick(simulator, ticks)
        -- 接続パターン (1=GEN, 2=ORE, 3=DRL) 最大8台
        local conn = {1, 2, 2, 3}
        for i = 1, 8 do
            simulator:setInputNumber(i, conn[i] or 0)
        end

        -- 油種返信シミュレート (スライダー1: 0=未受信, 1=DSL, 2=JET)
        simulator:setInputNumber(17, math.floor(simulator:getSlider(1) * 2 + 0.5))

        -- UIトグルボタン 1〜5 を HOTAS ホットキー 3〜7 に割り当て
        for i = 1, 5 do
            simulator:setInputBool(i + 2, simulator:getIsToggled(i))
        end

        -- UIトグルボタン 6 を 給油完了信号 (Bool ch31) に割り当て
        simulator:setInputBool(31, simulator:getIsToggled(6))

        -- UIクリックボタン 7 を 切離し対象選択 (HOTAS Bool ch1) に割り当て
        simulator:setInputBool(1, simulator:getIsClicked(7))

        -- UIクリックボタン 8 を 切離し決定 (HOTAS Bool ch2) に割り当て
        simulator:setInputBool(2, simulator:getIsClicked(8))
    end;
end
---@endsection


--[====[ IN-GAME CODE ]====]

-- ============================================================================
-- 統合制御マイコン (メイン機側 / パイロットシートHMD対応)
-- ============================================================================
-- [Composite 入力 (1本に合成)]
--   Bool ch1        : HOTASシート 切離し対象選択 (押すたびに下流へ1つシフト、末尾->先頭ループ)
--   Bool ch2        : HOTASシート 切離し決定 (15tickワンショットパルス)
--   Bool ch3..30    : HOTASシート ホットキー 3..30
--   Bool ch31       : 上り給油完了信号 (GENアタッチメント経由)
--   Bool ch32       : 未使用
--   Number ch1..8   : 上りアタッチメントIDリスト (接続順、0=終端、最大8)
--                     1=GEN, 2=ORE, 3=DRL
--   Number ch17..31 : 上り返信データ領域 (非シフト、GENが割当chへ油種を返信)
--                     油種コード: 0=未受信, 1=ディーゼル(DSL), 2=ジェット燃料(JET)
--   Number ch32     : 未使用
--
-- [Composite 出力 (1本 / アタッチメントへ直列パススルー)]
--   Bool ch1..4     : ORE 排出ポート 1..4 (複数接続時は全機同時制御)
--   Bool ch5        : DRL 採掘ドリル用エンジン制御
--   Bool ch6..30    : 将来拡張用
--   Bool ch31       : ディーゼル(DSL) 給油ポンプ/バルブ制御
--   Bool ch32       : ジェット燃料(JET) 給油ポンプ/バルブ制御
--   Number ch1      : GENへ割り当てた油種返信チャンネル番号 (接続時=17, 未接続=0)
--   Number ch2      : 受信した油種コード (0=未受信/不正, 1=DSL, 2=JET)
--   Number ch3      : 切離し信号 (0=なし, 1..8=対象スロット番号を15tickパルス出力)
--
-- [プロパティ (未設定でもデフォルト値で動作)]
--   Use Internal Toggle (Bool, default: false)
--   Max Attachments (Number, default: 8, range: 1..8)
-- ============================================================================

local M = 30
local D = {
    [1] = {"GEN", true, {110, 210, 255}, {}},
    [2] = {"ORE", true, {255, 200, 70}, {{"DMP1", 1, "D1"}, {"DMP2", 2, "D2"}, {"DMP3", 3, "D3"}, {"DMP4", 4, "D4"}}},
    [3] = {"DRL", true, {255, 130, 80}, {{"DRL", 5, "DR"}}}
}
local F = math.floor
local iB, iN, oB, oN = input.getBool, input.getNumber, output.setBool, output.setNumber
local s, sub = screen, string.sub
local sc, dt, dl, dr, df = s.setColor, s.drawText, s.drawLine, s.drawRect, s.drawRectF
local intT = property.getBool("Use Internal Toggle")
local maxS = F(property.getNumber("Max Attachments") + 0.5)
if maxS < 1 or maxS > 8 then maxS = 8 end

local ord, ks, fSt, pK, lk, pR = {}, {}, {}, {}, {}, {}
local hG, rD, fT = false, false, 0
local sI, pSB, pDB, dT, dTg = 0, false, false, 0, 0

local function gD(id)
    local d = D[id]
    if d then return d[1], d[2], d[3], d[4] end
    return "U" .. id, false, {180, 180, 180}, {}
end

local function fInf()
    if rD and (fT == 1 or fT == 2) then return "FULL", "OK", {50, 255, 110} end
    if fT == 1 then return "DSL", "DS", {255, 195, 45} end
    if fT == 2 then return "JET", "JT", {90, 220, 255} end
    if fT == 0 then return "WAIT", "??", {160, 185, 195} end
    return "ERR", "ER", {255, 95, 70}
end

local function sC(c, a) sc(c[1], c[2], c[3], a or 235) end

local function dBox(x, y, on, l, t)
    if l then sC({255, 100, 70}) dr(x, y, 4, 4)
    elseif on then sC({50, 255, 110}) df(x, y, 4, 4)
    else sC({95, 125, 130}, 175) dr(x, y, 4, 4) end
    if t then dt(x + 6, y, l and "LK" or on and "ON" or "--") end
end

function onTick()
    -- 1. 接続識別 (最大8台)
    ord, hG = {}, false
    for i = 1, maxS do
        local id = F(iN(i) + 0.5)
        if id <= 0 then break end
        ord[#ord + 1] = id
        if id == 1 then hG = true end
    end

    -- 2. 切離し対象選択 (HOTAS Bool ch1 ループ) と決定 (HOTAS Bool ch2)
    local n = #ord
    sI = n == 0 and 0 or sI < 1 and 1 or sI > n and n or sI
    local sb = iB(1)
    if n > 0 and sb and not pSB then sI = sI % n + 1 end
    pSB = sb

    local db = iB(2)
    if dT > 0 then
        dT = dT - 1
        if dT == 0 then dTg = 0 end
    elseif db and not pDB and sI > 0 then
        dTg, dT = sI, 15
    end
    pDB = db

    -- 3. ホットキー自動割当 (ch3..30)
    ks = {}
    local used, nk, act, cK = {}, 3, {}, {}
    for i = 1, n do
        local id = ord[i]
        local _, sh, col, fns = gD(id)
        if #fns > 0 and not (sh and used[id]) then
            used[id] = true
            for f = 1, #fns do
                if nk <= M then
                    local fn = fns[f]
                    local ch = fn[2]
                    ks[#ks + 1] = {k = nk, l = fn[1], s = fn[3] or sub(fn[1], 1, 2), ch = ch, c = col, on = false, lk = false}
                    act[ch], cK[ch], nk = true, nk, nk + 1
                end
            end
        end
    end
    for ch = 1, M do
        if not act[ch] then fSt[ch], lk[ch] = false, false end
    end

    -- 4. HOTAS入力処理・出力生成
    local raw, out = {}, {}
    raw[1], raw[2], out[1], out[2] = false, false, false, false
    for k = 3, M do raw[k], out[k] = iB(k), false end
    for i = 1, #ks do
        local it = ks[i]
        local k, ch, r = it.k, it.ch, raw[it.k]
        if intT then
            if r and not pR[k] then fSt[ch] = not fSt[ch] end
            it.on = fSt[ch] == true
        else
            if pK[ch] ~= k and r then lk[ch] = true end
            if lk[ch] and not r then lk[ch] = false end
            it.lk, it.on = lk[ch] == true, r and not lk[ch]
            fSt[ch] = it.on
        end
        out[ch] = it.on
    end

    -- 5. GEN油種返信ch割当・給油制御・切離し信号出力
    local asg = hG and 17 or 0
    fT = hG and F(iN(asg) + 0.5) or 0
    rD = iB(31)
    local cf = hG and not rD
    for ch = 1, M do oB(ch, out[ch]) end
    oB(31, cf and fT == 1)
    oB(32, cf and fT == 2)
    oN(1, asg)
    oN(2, (fT == 1 or fT == 2) and fT or 0)
    oN(3, dT > 0 and dTg or 0)
    pK, pR = cK, raw
end

function onDraw()
    local w, h = s.getWidth(), s.getHeight()
    local mx = math.max(2, F(w * 0.04))
    local y = h >= 64 and 46 or math.max(2, F(h * 0.04))
    local lh = 6

    sc(0, 210, 225, 220)
    if #ord == 0 then dt(mx, y, "ATT:NONE") return end
    dt(mx, y, "ATT:" .. #ord)
    local fTxt, fBg, fc = fInf()
    if hG then sC(fc) dt(mx + 34, y, fTxt) end
    y = y + lh

    if h - y + lh - 2 >= (1 + #ord + #ks) * lh + (#ks > 0 and 2 or 0) then
        for i = 1, #ord do
            local id = ord[i]
            local nm, _, col = gD(id)
            local det, sel = dT > 0 and i == dTg, i == sI
            sC(det and {255, 60, 60} or sel and {255, 115, 80} or {200, 220, 225}, (det or sel) and 255 or 210)
            dt(mx, y, i .. (det and "!" or sel and ">" or ":"))
            sC(col)
            dt(mx + 10, y, nm)
            if id == 1 then sC(fc) dt(mx + 13 + #nm * 5, y, fBg) end
            y = y + lh
        end
        if #ks > 0 then
            sc(0, 180, 200, 150) dl(mx, y, mx + 52, y) y = y + 2
            for i = 1, #ks do
                local it = ks[i]
                sc(220, 235, 240, 220)
                dt(mx, y, (it.k < 10 and " " or "") .. it.k .. ":")
                sC(it.c, it.on and 255 or 190)
                dt(mx + 16, y, sub(it.l, 1, 4))
                dBox(mx + 38, y, it.on, it.lk, true)
                y = y + lh
            end
        end
    else
        local cx, mW = mx, math.min(F(w * 0.56), 62)
        for i = 1, #ord do
            local nm, _, col = gD(ord[i])
            local sg = i .. sub(nm, 1, 1)
            local sw = #sg * 5 + 3
            if cx > mx and cx + sw > mx + mW then
                cx, y = mx, y + lh
                if y + 5 > h then break end
            end
            local det = dT > 0 and i == dTg
            sC(det and {255, 60, 60} or i == sI and {255, 115, 80} or col, (det or i == sI) and 255 or 235)
            dt(cx, y, sg)
            if i == sI or det then dl(cx, y + 5, cx + #sg * 5 - 1, y + 5) end
            cx = cx + sw
        end
        y = y + lh
        if #ks > 0 and y + 6 <= h then
            sc(0, 180, 200, 150) dl(mx, y, mx + 52, y) y = y + 2
            for i = 1, #ks do
                local ry = y + F((i - 1) / 2) * lh
                if ry + 5 > h then break end
                local kx = mx + ((i - 1) % 2) * 28
                local it = ks[i]
                local kt = it.k .. ":"
                sc(220, 235, 240, 220) dt(kx, ry, kt)
                local lx = kx + #kt * 5
                sC(it.c, it.on and 255 or 185) dt(lx, ry, it.s)
                dBox(lx + #it.s * 5 + 1, ry, it.on, it.lk)
            end
        end
    end
end
