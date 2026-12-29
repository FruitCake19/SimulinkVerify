function build_group1_for(outDir)
%BUILD_GROUP1_FOR Build native Simulink For Iterator Subsystem models ITER-01 ~ ITER-05.
if nargin < 1
    outDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'models');
end
if ~isfolder(outDir), mkdir(outDir); end

build_iter01(outDir);
build_iter02(outDir);
build_iter03(outDir);
build_iter04(outDir);
build_iter05(outDir);
fprintf('Group 1 (ITER-01 ~ ITER-05) built successfully in %s\n', outDir);
end

%% ========================================================================
%  ITER-01: EV BMS Multi-Cell Inspection & Passive Balancing
%% ========================================================================
function build_iter01(outDir)
U = sl_iter_utils;
m = U.newModel('ITER01_bms_balancing', 0.1);

inV   = U.addIn(m, 'cell_voltages', 1, 'double', 16, 0.1);
inT   = U.addIn(m, 'cell_temps', 2, 'double', 16, 0.1);
inN   = U.addIn(m, 'active_cell_count', 3, 'int32', 1, 0.1);
inEn  = U.addIn(m, 'bal_enable', 4, 'boolean', 1, 0.1);

% Active flag: N > 0, and clipped N in [0, 16]
c0i   = U.addConst(m, 'Zero_i32', '0', 'int32');
c16i  = U.addConst(m, 'Max16_i32', '16', 'int32');
nClip = U.addClip(m, 'N', {inN,1}, {c0i,1}, {c16i,1});
isAct = U.addRel(m, 'IsActive', '>');
U.conn(m, nClip, 1, isAct, 1); U.conn(m, c0i, 1, isAct, 2);

% --- Pass 1: For Iterator Subsystem (Sum, Max, Min, MaxIdx, MinIdx, OV count) ---
[s1, fi1] = U.addForIterSS(m, 'Pass1_CellStats_ForIter', 'external', [], 'reset');
s1_N  = U.addIn(s1, 'N', 1, 'int32', 1);
s1_V  = U.addIn(s1, 'V', 2, 'double', 16);
U.conn(s1, s1_N, 1, fi1, 1);

selV = U.addSel1D(s1, 'Sel_Vi', 16);
U.conn(s1, s1_V, 1, selV, 1); U.conn(s1, fi1, 1, selV, 2);

c0d = U.addConst(s1, 'Zero_d', '0', 'double');
c0i_1 = U.addConst(s1, 'Zero_i', '0', 'int32');
c1i_1 = U.addConst(s1, 'One_i', '1', 'int32');
cVov  = U.addConst(s1, 'V_ov', '4.20', 'double');

% Sum state
[curSum, udSum] = U.addIterState(s1, 'Sum', fi1, {c0d,1}, '0');
addSum = U.addSum(s1, 'AddSum', '++');
U.conn(s1, curSum, 1, addSum, 1); U.conn(s1, selV, 1, addSum, 2);
U.conn(s1, addSum, 1, udSum, 1);

% Max & MaxIdx state (init to Vi and i on iter 1)
[curMax, udMax] = U.addIterState(s1, 'Vmax', fi1, {selV,1}, '0');
[curMaxI, udMaxI] = U.addIterState(s1, 'MaxIdx', fi1, {fi1,1}, 'int32(0)');
gtMax = U.addRel(s1, 'IsGtMax', '>');
U.conn(s1, selV, 1, gtMax, 1); U.conn(s1, curMax, 1, gtMax, 2);
swMax = U.addSwitch(s1, 'UpdMax', 'u2 ~= 0');
U.conn(s1, selV, 1, swMax, 1); U.conn(s1, gtMax, 1, swMax, 2); U.conn(s1, curMax, 1, swMax, 3);
U.conn(s1, swMax, 1, udMax, 1);
swMaxI = U.addSwitch(s1, 'UpdMaxIdx', 'u2 ~= 0');
U.conn(s1, fi1, 1, swMaxI, 1); U.conn(s1, gtMax, 1, swMaxI, 2); U.conn(s1, curMaxI, 1, swMaxI, 3);
U.conn(s1, swMaxI, 1, udMaxI, 1);

% Min & MinIdx state
[curMin, udMin] = U.addIterState(s1, 'Vmin', fi1, {selV,1}, '0');
[curMinI, udMinI] = U.addIterState(s1, 'MinIdx', fi1, {fi1,1}, 'int32(0)');
ltMin = U.addRel(s1, 'IsLtMin', '<');
U.conn(s1, selV, 1, ltMin, 1); U.conn(s1, curMin, 1, ltMin, 2);
swMin = U.addSwitch(s1, 'UpdMin', 'u2 ~= 0');
U.conn(s1, selV, 1, swMin, 1); U.conn(s1, ltMin, 1, swMin, 2); U.conn(s1, curMin, 1, swMin, 3);
U.conn(s1, swMin, 1, udMin, 1);
swMinI = U.addSwitch(s1, 'UpdMinIdx', 'u2 ~= 0');
U.conn(s1, fi1, 1, swMinI, 1); U.conn(s1, ltMin, 1, swMinI, 2); U.conn(s1, curMinI, 1, swMinI, 3);
U.conn(s1, swMinI, 1, udMinI, 1);

% OV count state
[curOv, udOv] = U.addIterState(s1, 'OvCnt', fi1, {c0i_1,1}, 'int32(0)');
isOv = U.addRel(s1, 'IsOv', '>');
U.conn(s1, selV, 1, isOv, 1); U.conn(s1, cVov, 1, isOv, 2);
ovInc = U.addSwitch(s1, 'OvInc', 'u2 ~= 0');
U.conn(s1, c1i_1, 1, ovInc, 1); U.conn(s1, isOv, 1, ovInc, 2); U.conn(s1, c0i_1, 1, ovInc, 3);
addOv = U.addSum(s1, 'AddOv', '++');
U.conn(s1, curOv, 1, addOv, 1); U.conn(s1, ovInc, 1, addOv, 2);
U.conn(s1, addOv, 1, udOv, 1);

U.conn(s1, addSum, 1, U.addOut(s1, 'pack_v', 1), 1);
U.conn(s1, swMax,  1, U.addOut(s1, 'v_max',  2), 1);
U.conn(s1, swMin,  1, U.addOut(s1, 'v_min',  3), 1);
U.conn(s1, swMaxI, 1, U.addOut(s1, 'max_i',  4), 1);
U.conn(s1, swMinI, 1, U.addOut(s1, 'min_i',  5), 1);
U.conn(s1, addOv,  1, U.addOut(s1, 'ov_cnt', 6), 1);

U.conn(m, nClip, 1, s1, 1);
U.conn(m, inV,   1, s1, 2);

% --- Pass 2: For Iterator Subsystem (Balancing Mask & Total Power) ---
[s2, fi2] = U.addForIterSS(m, 'Pass2_Balancing_ForIter', 'external', [], 'reset');
s2_N    = U.addIn(s2, 'N', 1, 'int32', 1);
s2_V    = U.addIn(s2, 'V', 2, 'double', 16);
s2_T    = U.addIn(s2, 'T', 3, 'double', 16);
s2_Vmin = U.addIn(s2, 'Vmin', 4, 'double', 1);
s2_En   = U.addIn(s2, 'En', 5, 'boolean', 1);
U.conn(s2, s2_N, 1, fi2, 1);

selV2 = U.addSel1D(s2, 'Sel_V', 16); U.conn(s2, s2_V, 1, selV2, 1); U.conn(s2, fi2, 1, selV2, 2);
selT2 = U.addSel1D(s2, 'Sel_T', 16); U.conn(s2, s2_T, 1, selT2, 1); U.conn(s2, fi2, 1, selT2, 2);

cDth  = U.addConst(s2, 'dV_th', '0.03', 'double');
cTmax = U.addConst(s2, 'T_max', '55.0', 'double');
cRbal = U.addConst(s2, 'R_bal', '33.0', 'double');
c0d2  = U.addConst(s2, 'Zero_d', '0', 'double');
c1d2  = U.addConst(s2, 'One_d', '1', 'double');
cZ16  = U.addConst(s2, 'Zeros16', 'zeros(16,1)', 'double');

subV  = U.addSum(s2, 'dV', '+-'); U.conn(s2, selV2, 1, subV, 1); U.conn(s2, s2_Vmin, 1, subV, 2);
cDV   = U.addRel(s2, 'Gt_dV', '>'); U.conn(s2, subV, 1, cDV, 1); U.conn(s2, cDth, 1, cDV, 2);
cTm   = U.addRel(s2, 'Lt_T', '<'); U.conn(s2, selT2, 1, cTm, 1); U.conn(s2, cTmax, 1, cTm, 2);
andB  = U.addLogic(s2, 'BalCond', 'AND', 3);
U.conn(s2, s2_En, 1, andB, 1); U.conn(s2, cDV, 1, andB, 2); U.conn(s2, cTm, 1, andB, 3);

cmdSc = U.addSwitch(s2, 'CmdScalar', 'u2 ~= 0');
U.conn(s2, c1d2, 1, cmdSc, 1); U.conn(s2, andB, 1, cmdSc, 2); U.conn(s2, c0d2, 1, cmdSc, 3);

% Mask assignment register
[curMask, udMask] = U.addIterState(s2, 'Mask', fi2, {cZ16,1}, 'zeros(16,1)');
asgnM = U.addAsgn1D(s2, 'AsgnMask');
U.conn(s2, curMask, 1, asgnM, 1); U.conn(s2, cmdSc, 1, asgnM, 2); U.conn(s2, fi2, 1, asgnM, 3);
U.conn(s2, asgnM, 1, udMask, 1);

% Power accumulation
sqV   = U.addProd(s2, 'Vsq', '**'); U.conn(s2, selV2, 1, sqV, 1); U.conn(s2, selV2, 1, sqV, 2);
pCell = U.addProd(s2, 'Pcell', '*/'); U.conn(s2, sqV, 1, pCell, 1); U.conn(s2, cRbal, 1, pCell, 2);
pAct  = U.addSwitch(s2, 'Pact', 'u2 ~= 0');
U.conn(s2, pCell, 1, pAct, 1); U.conn(s2, andB, 1, pAct, 2); U.conn(s2, c0d2, 1, pAct, 3);
[curP, udP] = U.addIterState(s2, 'Power', fi2, {c0d2,1}, '0');
addP  = U.addSum(s2, 'AddP', '++'); U.conn(s2, curP, 1, addP, 1); U.conn(s2, pAct, 1, addP, 2);
U.conn(s2, addP, 1, udP, 1);

U.conn(s2, asgnM, 1, U.addOut(s2, 'bal_cmd', 1), 1);
U.conn(s2, addP,  1, U.addOut(s2, 'bal_pwr', 2), 1);

U.conn(m, nClip, 1, s2, 1);
U.conn(m, inV,   1, s2, 2);
U.conn(m, inT,   1, s2, 3);
U.conn(m, s1,    3, s2, 4);
U.conn(m, inEn,  1, s2, 5);

% Outer zero-cell guards (ensure N==0 outputs exact zeros even after active step)
c0d_m = U.addConst(m, 'Zero_d', '0', 'double');
cZ16m = U.addConst(m, 'Zeros16_m', 'zeros(16,1)', 'double');
outs = {
    'pack_voltage',      1, {s1,1}, {c0d_m,1};
    'v_max',             2, {s1,2}, {c0d_m,1};
    'v_min',             3, {s1,3}, {c0d_m,1};
    'v_max_idx',         4, {s1,4}, {c0i,1};
    'v_min_idx',         5, {s1,5}, {c0i,1};
    'bal_cmd',           6, {s2,1}, {cZ16m,1};
    'total_bal_power_w', 7, {s2,2}, {c0d_m,1};
    'ov_cell_count',     8, {s1,6}, {c0i,1};
};
for k = 1:size(outs,1)
    sw = U.addSwitch(m, ['Guard_' outs{k,1}], 'u2 ~= 0');
    U.connSpec(m, outs{k,3}, sw, 1);
    U.conn(m, isAct, 1, sw, 2);
    U.connSpec(m, outs{k,4}, sw, 3);
    U.conn(m, sw, 1, U.addOut(m, outs{k,1}, outs{k,2}), 1);
end

U.saveAndArrange(m, outDir);
close_system(m, 0);
end

%% ========================================================================
%  ITER-02: Forward Radar Dynamic Target Filter & CIPV Min TTC Solver
%% ========================================================================
function build_iter02(outDir)
U = sl_iter_utils;
m = U.newModel('ITER02_radar_cipv_ttc', 0.05);

inN   = U.addIn(m, 'target_count', 1, 'int32', 1, 0.05);
inX   = U.addIn(m, 'range_x', 2, 'double', 20, 0.05);
inY   = U.addIn(m, 'lat_y', 3, 'double', 20, 0.05);
inV   = U.addIn(m, 'rel_vx', 4, 'double', 20, 0.05);
inC   = U.addIn(m, 'confidence', 5, 'double', 20, 0.05);

c0i   = U.addConst(m, 'Zero_i32', '0', 'int32');
c20i  = U.addConst(m, 'Max20_i32', '20', 'int32');
nClip = U.addClip(m, 'N', {inN,1}, {c0i,1}, {c20i,1});
isAct = U.addRel(m, 'IsActive', '>');
U.conn(m, nClip, 1, isAct, 1); U.conn(m, c0i, 1, isAct, 2);

[ss, fi] = U.addForIterSS(m, 'ScanTargets_ForIter', 'external', [], 'reset');
sN = U.addIn(ss, 'N', 1, 'int32', 1);
sX = U.addIn(ss, 'X', 2, 'double', 20);
sY = U.addIn(ss, 'Y', 3, 'double', 20);
sV = U.addIn(ss, 'V', 4, 'double', 20);
sC = U.addIn(ss, 'C', 5, 'double', 20);
U.conn(ss, sN, 1, fi, 1);

selX = U.addSel1D(ss, 'SelX', 20); U.conn(ss, sX, 1, selX, 1); U.conn(ss, fi, 1, selX, 2);
selY = U.addSel1D(ss, 'SelY', 20); U.conn(ss, sY, 1, selY, 1); U.conn(ss, fi, 1, selY, 2);
selV = U.addSel1D(ss, 'SelV', 20); U.conn(ss, sV, 1, selV, 1); U.conn(ss, fi, 1, selV, 2);
selC = U.addSel1D(ss, 'SelC', 20); U.conn(ss, sC, 1, selC, 1); U.conn(ss, fi, 1, selC, 2);

cXmin = U.addConst(ss, 'Xmin', '0.5', 'double');
cXmax = U.addConst(ss, 'Xmax', '200.0', 'double');
cWh   = U.addConst(ss, 'Whalf', '1.85', 'double');
cCmin = U.addConst(ss, 'Cmin', '0.60', 'double');
cVapp = U.addConst(ss, 'Vapp', '-0.10', 'double');
cTdef = U.addConst(ss, 'TTC_def', '99.9', 'double');
cRdef = U.addConst(ss, 'Rng_def', '200.0', 'double');
cEps  = U.addConst(ss, 'Eps_v', '0.01', 'double');
c0d   = U.addConst(ss, 'Zero_d', '0', 'double');
c1d   = U.addConst(ss, 'One_d', '1', 'double');
c0i_s = U.addConst(ss, 'Zero_i', '0', 'int32');
c1i_s = U.addConst(ss, 'One_i', '1', 'int32');
cZ20  = U.addConst(ss, 'Zeros20', 'zeros(20,1)', 'double');

absY  = U.addAbs(ss, 'AbsY'); U.conn(ss, selY, 1, absY, 1);
okX1  = U.addRel(ss, 'OkXmin', '>='); U.conn(ss, selX, 1, okX1, 1); U.conn(ss, cXmin, 1, okX1, 2);
okX2  = U.addRel(ss, 'OkXmax', '<='); U.conn(ss, selX, 1, okX2, 1); U.conn(ss, cXmax, 1, okX2, 2);
okY   = U.addRel(ss, 'OkLat',  '<='); U.conn(ss, absY, 1, okY,  1); U.conn(ss, cWh,   1, okY,  2);
okC   = U.addRel(ss, 'OkConf', '>='); U.conn(ss, selC, 1, okC,  1); U.conn(ss, cCmin, 1, okC,  2);
okV   = U.addRel(ss, 'OkVel',  '<='); U.conn(ss, selV, 1, okV,  1); U.conn(ss, cVapp, 1, okV,  2);
isThr = U.addLogic(ss, 'IsThreat', 'AND', 5);
U.conn(ss, okX1, 1, isThr, 1); U.conn(ss, okX2, 1, isThr, 2); U.conn(ss, okY, 1, isThr, 3);
U.conn(ss, okC,  1, isThr, 4); U.conn(ss, okV,  1, isThr, 5);

% Safe TTC = min(x / max(-rel_vx, 0.01), 99.9)
negV  = U.addGain(ss, 'NegV', '-1'); U.conn(ss, selV, 1, negV, 1);
denV  = U.addMinMax(ss, 'SafeDenV', 'max', 2); U.conn(ss, negV, 1, denV, 1); U.conn(ss, cEps, 1, denV, 2);
rawT  = U.addProd(ss, 'RawTTC', '*/'); U.conn(ss, selX, 1, rawT, 1); U.conn(ss, denV, 1, rawT, 2);
ttcCl = U.addMinMax(ss, 'ClampTTC', 'min', 2); U.conn(ss, rawT, 1, ttcCl, 1); U.conn(ss, cTdef, 1, ttcCl, 2);

% States: valid_threat_count, min_ttc, cipv_range, cipv_idx, threat_mask
[curCnt, udCnt]   = U.addIterState(ss, 'Cnt', fi, {c0i_s,1}, 'int32(0)');
[curTTC, udTTC]   = U.addIterState(ss, 'MinTTC', fi, {cTdef,1}, '99.9');
[curRng, udRng]   = U.addIterState(ss, 'CipvRng', fi, {cRdef,1}, '200.0');
[curIdx, udIdx]   = U.addIterState(ss, 'CipvIdx', fi, {c0i_s,1}, 'int32(0)');
[curMask, udMask] = U.addIterState(ss, 'Mask', fi, {cZ20,1}, 'zeros(20,1)');

incCnt = U.addSwitch(ss, 'IncCnt', 'u2 ~= 0');
U.conn(ss, c1i_s, 1, incCnt, 1); U.conn(ss, isThr, 1, incCnt, 2); U.conn(ss, c0i_s, 1, incCnt, 3);
newCnt = U.addSum(ss, 'NewCnt', '++'); U.conn(ss, curCnt, 1, newCnt, 1); U.conn(ss, incCnt, 1, newCnt, 2);
U.conn(ss, newCnt, 1, udCnt, 1);

% Update CIPV if isThr && ttc < curTTC
isBetter = U.addRel(ss, 'LtMinTTC', '<'); U.conn(ss, ttcCl, 1, isBetter, 1); U.conn(ss, curTTC, 1, isBetter, 2);
doUpd    = U.addLogic(ss, 'DoUpdCipv', 'AND', 2); U.conn(ss, isThr, 1, doUpd, 1); U.conn(ss, isBetter, 1, doUpd, 2);

newTTC = U.addSwitch(ss, 'UpdTTC', 'u2 ~= 0'); U.conn(ss, ttcCl, 1, newTTC, 1); U.conn(ss, doUpd, 1, newTTC, 2); U.conn(ss, curTTC, 1, newTTC, 3); U.conn(ss, newTTC, 1, udTTC, 1);
newRng = U.addSwitch(ss, 'UpdRng', 'u2 ~= 0'); U.conn(ss, selX,  1, newRng, 1); U.conn(ss, doUpd, 1, newRng, 2); U.conn(ss, curRng, 1, newRng, 3); U.conn(ss, newRng, 1, udRng, 1);
newIdx = U.addSwitch(ss, 'UpdIdx', 'u2 ~= 0'); U.conn(ss, fi,    1, newIdx, 1); U.conn(ss, doUpd, 1, newIdx, 2); U.conn(ss, curIdx, 1, newIdx, 3); U.conn(ss, newIdx, 1, udIdx, 1);

mVal   = U.addSwitch(ss, 'MaskVal', 'u2 ~= 0'); U.conn(ss, c1d, 1, mVal, 1); U.conn(ss, isThr, 1, mVal, 2); U.conn(ss, c0d, 1, mVal, 3);
asgnM  = U.addAsgn1D(ss, 'AsgnMask'); U.conn(ss, curMask, 1, asgnM, 1); U.conn(ss, mVal, 1, asgnM, 2); U.conn(ss, fi, 1, asgnM, 3);
U.conn(ss, asgnM, 1, udMask, 1);

U.conn(ss, newCnt, 1, U.addOut(ss, 'cnt',  1), 1);
U.conn(ss, newTTC, 1, U.addOut(ss, 'ttc',  2), 1);
U.conn(ss, newRng, 1, U.addOut(ss, 'rng',  3), 1);
U.conn(ss, newIdx, 1, U.addOut(ss, 'idx',  4), 1);
U.conn(ss, asgnM,  1, U.addOut(ss, 'mask', 5), 1);

U.conn(m, nClip, 1, ss, 1); U.conn(m, inX, 1, ss, 2); U.conn(m, inY, 1, ss, 3);
U.conn(m, inV,   1, ss, 4); U.conn(m, inC, 1, ss, 5);

cTdefM = U.addConst(m, 'TTC_def_m', '99.9', 'double');
cRdefM = U.addConst(m, 'Rng_def_m', '200.0', 'double');
cZ20m  = U.addConst(m, 'Zeros20_m', 'zeros(20,1)', 'double');
outs = {
    'valid_threat_count', 1, {ss,1}, {c0i,1};
    'min_ttc_s',          2, {ss,2}, {cTdefM,1};
    'cipv_range_m',       3, {ss,3}, {cRdefM,1};
    'cipv_index',         4, {ss,4}, {c0i,1};
    'threat_mask',        5, {ss,5}, {cZ20m,1};
};
for k = 1:size(outs,1)
    sw = U.addSwitch(m, ['Guard_' outs{k,1}], 'u2 ~= 0');
    U.connSpec(m, outs{k,3}, sw, 1); U.conn(m, isAct, 1, sw, 2); U.connSpec(m, outs{k,4}, sw, 3);
    U.conn(m, sw, 1, U.addOut(m, outs{k,1}, outs{k,2}), 1);
end

U.saveAndArrange(m, outDir);
close_system(m, 0);
end

%% ========================================================================
%  ITER-03: 4WD Multi-Round Water-Filling Torque Redistribution
%% ========================================================================
function build_iter03(outDir)
U = sl_iter_utils;
m = U.newModel('ITER03_4wd_waterfilling', 0.01);

inReq  = U.addIn(m, 'total_torque_req', 1, 'double', 1, 0.01);
inW    = U.addIn(m, 'wheel_weights',    2, 'double', 4, 0.01);
inTmin = U.addIn(m, 'torque_min',       3, 'double', 4, 0.01);
inTmax = U.addIn(m, 'torque_max',       4, 'double', 4, 0.01);
inK    = U.addIn(m, 'redist_rounds',    5, 'int32',  1, 0.01);

c1i   = U.addConst(m, 'MinK', '1', 'int32');
c6i   = U.addConst(m, 'MaxK', '6', 'int32');
kClip = U.addClip(m, 'K', {inK,1}, {c1i,1}, {c6i,1});

[ss, fi] = U.addForIterSS(m, 'WaterFilling_ForIter', 'external', [], 'reset');
sK    = U.addIn(ss, 'K',    1, 'int32',  1);
sReq  = U.addIn(ss, 'Treq', 2, 'double', 1);
sW    = U.addIn(ss, 'W',    3, 'double', 4);
sTmin = U.addIn(ss, 'Tmin', 4, 'double', 4);
sTmax = U.addIn(ss, 'Tmax', 5, 'double', 4);
U.conn(ss, sK, 1, fi, 1);

cZ4   = U.addConst(ss, 'Zeros4', 'zeros(4,1)', 'double');
c0d   = U.addConst(ss, 'Zero_d', '0', 'double');
cTol  = U.addConst(ss, 'SatTol', '1e-6', 'double');
cWeps = U.addConst(ss, 'W_eps',  '1e-9', 'double');

[curT, udT]     = U.addIterState(ss, 'T4',  fi, {cZ4,1},  'zeros(4,1)');
[curRem, udRem] = U.addIterState(ss, 'Rem', fi, {sReq,1}, '0');

% Active flags per wheel
isPos = U.addRel(ss, 'RemPos', '>'); U.conn(ss, curRem, 1, isPos, 1); U.conn(ss, c0d, 1, isPos, 2);
isNeg = U.addRel(ss, 'RemNeg', '<'); U.conn(ss, curRem, 1, isNeg, 1); U.conn(ss, c0d, 1, isNeg, 2);

hiM   = U.addSum(ss, 'HiMargin', '+-'); U.conn(ss, sTmax, 1, hiM, 1); U.conn(ss, cTol, 1, hiM, 2);
canUp = U.addRel(ss, 'CanUp', '<'); U.conn(ss, curT, 1, canUp, 1); U.conn(ss, hiM, 1, canUp, 2);
loM   = U.addSum(ss, 'LoMargin', '++'); U.conn(ss, sTmin, 1, loM, 1); U.conn(ss, cTol, 1, loM, 2);
canDn = U.addRel(ss, 'CanDn', '>'); U.conn(ss, curT, 1, canDn, 1); U.conn(ss, loM, 1, canDn, 2);

actUp = U.addLogic(ss, 'ActUp', 'AND', 2); U.conn(ss, isPos, 1, actUp, 1); U.conn(ss, canUp, 1, actUp, 2);
actDn = U.addLogic(ss, 'ActDn', 'AND', 2); U.conn(ss, isNeg, 1, actDn, 1); U.conn(ss, canDn, 1, actDn, 2);
actB  = U.addLogic(ss, 'ActAny', 'OR', 2); U.conn(ss, actUp, 1, actB, 1); U.conn(ss, actDn, 1, actB, 2);
actD  = U.addDTC(ss, 'ActToDbl', 'double'); U.conn(ss, actB, 1, actD, 1);

aw    = U.addProd(ss, 'ActW', '**'); U.conn(ss, actD, 1, aw, 1); U.conn(ss, sW, 1, aw, 2);
sumW  = U.addSum(ss, 'SumActW', '+'); U.conn(ss, aw, 1, sumW, 1);
hasW  = U.addRel(ss, 'HasActW', '>'); U.conn(ss, sumW, 1, hasW, 1); U.conn(ss, cWeps, 1, hasW, 2);
safeW = U.addMinMax(ss, 'SafeSumW', 'max', 2); U.conn(ss, sumW, 1, safeW, 1); U.conn(ss, cWeps, 1, safeW, 2);

frac  = U.addProd(ss, 'FracW', '*/'); U.conn(ss, aw, 1, frac, 1); U.conn(ss, safeW, 1, frac, 2);
dT    = U.addProd(ss, 'DeltaT', '**'); U.conn(ss, frac, 1, dT, 1); U.conn(ss, curRem, 1, dT, 2);
tTry  = U.addSum(ss, 'TryT', '++'); U.conn(ss, curT, 1, tTry, 1); U.conn(ss, dT, 1, tTry, 2);
tClip = U.addClip(ss, 'ClipT', {tTry,1}, {sTmin,1}, {sTmax,1});
tNew  = U.addSwitch(ss, 'NewT', 'u2 ~= 0'); U.conn(ss, tClip, 1, tNew, 1); U.conn(ss, hasW, 1, tNew, 2); U.conn(ss, curT, 1, tNew, 3);
U.conn(ss, tNew, 1, udT, 1);

sumT  = U.addSum(ss, 'SumNewT', '+'); U.conn(ss, tNew, 1, sumT, 1);
remNew = U.addSum(ss, 'NewRem', '+-'); U.conn(ss, sReq, 1, remNew, 1); U.conn(ss, sumT, 1, remNew, 2);
U.conn(ss, remNew, 1, udRem, 1);

U.conn(ss, tNew,   1, U.addOut(ss, 'T_cmd', 1), 1);
U.conn(ss, remNew, 1, U.addOut(ss, 'rem',   2), 1);

U.conn(m, kClip, 1, ss, 1); U.conn(m, inReq, 1, ss, 2); U.conn(m, inW, 1, ss, 3);
U.conn(m, inTmin, 1, ss, 4); U.conn(m, inTmax, 1, ss, 5);

% Saturated wheel count outside loop
cTolM = U.addConst(m, 'SatTolM', '1e-6', 'double');
hiB   = U.addSum(m, 'HiBound', '+-'); U.conn(m, inTmax, 1, hiB, 1); U.conn(m, cTolM, 1, hiB, 2);
loB   = U.addSum(m, 'LoBound', '++'); U.conn(m, inTmin, 1, loB, 1); U.conn(m, cTolM, 1, loB, 2);
atHi  = U.addRel(m, 'AtHi', '>='); U.conn(m, ss, 1, atHi, 1); U.conn(m, hiB, 1, atHi, 2);
atLo  = U.addRel(m, 'AtLo', '<='); U.conn(m, ss, 1, atLo, 1); U.conn(m, loB, 1, atLo, 2);
atSat = U.addLogic(m, 'AtSat', 'OR', 2); U.conn(m, atHi, 1, atSat, 1); U.conn(m, atLo, 1, atSat, 2);
satI  = U.addDTC(m, 'SatToI32', 'int32'); U.conn(m, atSat, 1, satI, 1);
satCnt = U.addSum(m, 'SumSatCnt', '+'); U.conn(m, satI, 1, satCnt, 1);

U.conn(m, ss,     1, U.addOut(m, 'wheel_torque_cmd',      1), 1);
U.conn(m, ss,     2, U.addOut(m, 'unallocated_residual',  2), 1);
U.conn(m, satCnt, 1, U.addOut(m, 'saturated_wheel_count', 3), 1);

U.saveAndArrange(m, outDir);
close_system(m, 0);
end

%% ========================================================================
%  ITER-04: Adaptive-Order IMU FIR Filter + Rolling Window Std
%% ========================================================================
function build_iter04(outDir)
U = sl_iter_utils;
m = U.newModel('ITER04_imu_adaptive_fir', 0.005);

inRaw = U.addIn(m, 'raw_accel',    1, 'double', 1,  0.005);
inOrd = U.addIn(m, 'filter_order', 2, 'int32',  1,  0.005);
inW   = U.addIn(m, 'tap_weights',  3, 'double', 16, 0.005);

% Cross-time-step 16-sample shift register (15 cascaded Unit Delays + Mux)
mux = [m '/ShiftReg_Mux16'];
add_block('simulink/Signal Routing/Mux', mux, 'Inputs', '16');
U.conn(m, inRaw, 1, mux, 1);
prevBlk = inRaw;
for k = 1:15
    ud = U.addUD(m, sprintf('HistDelay_%02d', k), '0');
    U.conn(m, prevBlk, 1, ud, 1);
    U.conn(m, ud, 1, mux, k + 1);
    prevBlk = ud;
end

c1i   = U.addConst(m, 'MinOrd', '1', 'int32');
c16i  = U.addConst(m, 'MaxOrd', '16', 'int32');
nClip = U.addClip(m, 'Order', {inOrd,1}, {c1i,1}, {c16i,1});

% Single-step For Iterator Subsystem (reset accumulators every time step)
[ss, fi] = U.addForIterSS(m, 'FIR_Convolve_ForIter', 'external', [], 'reset');
sN = U.addIn(ss, 'N', 1, 'int32', 1);
sX = U.addIn(ss, 'X_hist', 2, 'double', 16);
sH = U.addIn(ss, 'H', 3, 'double', 16);
U.conn(ss, sN, 1, fi, 1);

selX = U.addSel1D(ss, 'SelX', 16); U.conn(ss, sX, 1, selX, 1); U.conn(ss, fi, 1, selX, 2);
selH = U.addSel1D(ss, 'SelH', 16); U.conn(ss, sH, 1, selH, 1); U.conn(ss, fi, 1, selH, 2);

c0d = U.addConst(ss, 'Zero_d', '0', 'double');
[curSw,   udSw]   = U.addIterState(ss, 'Sw',   fi, {c0d,1}, '0');
[curSwx,  udSwx]  = U.addIterState(ss, 'Swx',  fi, {c0d,1}, '0');
[curSwx2, udSwx2] = U.addIterState(ss, 'Swx2', fi, {c0d,1}, '0');

hx   = U.addProd(ss, 'H_x', '**');  U.conn(ss, selH, 1, hx, 1);  U.conn(ss, selX, 1, hx, 2);
hx2  = U.addProd(ss, 'H_x2', '**'); U.conn(ss, hx,   1, hx2, 1); U.conn(ss, selX, 1, hx2, 2);

nSw   = U.addSum(ss, 'AddSw',   '++'); U.conn(ss, curSw,   1, nSw,   1); U.conn(ss, selH, 1, nSw,   2); U.conn(ss, nSw,   1, udSw,   1);
nSwx  = U.addSum(ss, 'AddSwx',  '++'); U.conn(ss, curSwx,  1, nSwx,  1); U.conn(ss, hx,   1, nSwx,  2); U.conn(ss, nSwx,  1, udSwx,  1);
nSwx2 = U.addSum(ss, 'AddSwx2', '++'); U.conn(ss, curSwx2, 1, nSwx2, 1); U.conn(ss, hx2,  1, nSwx2, 2); U.conn(ss, nSwx2, 1, udSwx2, 1);

U.conn(ss, nSw,   1, U.addOut(ss, 'Sw',   1), 1);
U.conn(ss, nSwx,  1, U.addOut(ss, 'Swx',  2), 1);
U.conn(ss, nSwx2, 1, U.addOut(ss, 'Swx2', 3), 1);

U.conn(m, nClip, 1, ss, 1); U.conn(m, mux, 1, ss, 2); U.conn(m, inW, 1, ss, 3);

% Outer normalization & std
cEps = U.addConst(m, 'DenEps', '1e-9', 'double');
c0dm = U.addConst(m, 'Zero_d', '0', 'double');
den  = U.addMinMax(m, 'SafeDen', 'max', 2); U.conn(m, ss, 1, den, 1); U.conn(m, cEps, 1, den, 2);
ahat = U.addProd(m, 'Mean', '*/'); U.conn(m, ss, 2, ahat, 1); U.conn(m, den, 1, ahat, 2);
ex2  = U.addProd(m, 'Ex2',  '*/'); U.conn(m, ss, 3, ex2,  1); U.conn(m, den, 1, ex2,  2);
a2   = U.addProd(m, 'AhatSq', '**'); U.conn(m, ahat, 1, a2, 1); U.conn(m, ahat, 1, a2, 2);
varR = U.addSum(m, 'VarRaw', '+-'); U.conn(m, ex2, 1, varR, 1); U.conn(m, a2, 1, varR, 2);
varC = U.addMinMax(m, 'VarPos', 'max', 2); U.conn(m, varR, 1, varC, 1); U.conn(m, c0dm, 1, varC, 2);
stdW = U.addSqrt(m, 'WindowStd'); U.conn(m, varC, 1, stdW, 1);

U.conn(m, ahat, 1, U.addOut(m, 'filtered_accel', 1), 1);
U.conn(m, stdW, 1, U.addOut(m, 'window_std',     2), 1);
U.conn(m, ss,   1, U.addOut(m, 'weight_sum',     3), 1);

U.saveAndArrange(m, outDir);
close_system(m, 0);
end

%% ========================================================================
%  ITER-05: Eco-ACC N-Step Forward Speed & SOC Rollout Predictor
%% ========================================================================
function build_iter05(outDir)
U = sl_iter_utils;
m = U.newModel('ITER05_eco_acc_rollout', 0.1);

inV0   = U.addIn(m, 'v_init_mps',        1, 'double', 1,  0.1);
inSoc0 = U.addIn(m, 'soc_init_pct',      2, 'double', 1,  0.1);
inNp   = U.addIn(m, 'horizon_steps',     3, 'int32',  1,  0.1);
inTw   = U.addIn(m, 'planned_torque_nm', 4, 'double', 15, 0.1);
inGr   = U.addIn(m, 'road_grade_rad',    5, 'double', 15, 0.1);

c1i   = U.addConst(m, 'MinNp', '1',  'int32');
c15i  = U.addConst(m, 'MaxNp', '15', 'int32');
npCl  = U.addClip(m, 'Np', {inNp,1}, {c1i,1}, {c15i,1});
v0Cl  = U.addSat(m, 'V0_NonNeg', 0, inf); U.conn(m, inV0, 1, v0Cl, 1);
socCl = U.addSat(m, 'SOC0_Clip', 0, 100); U.conn(m, inSoc0, 1, socCl, 1);

[ss, fi] = U.addForIterSS(m, 'MPC_Rollout_ForIter', 'external', [], 'reset');
sNp   = U.addIn(ss, 'Np',   1, 'int32',  1);
sV0   = U.addIn(ss, 'v0',   2, 'double', 1);
sSoc0 = U.addIn(ss, 'soc0', 3, 'double', 1);
sTw   = U.addIn(ss, 'Tw',   4, 'double', 15);
sGr   = U.addIn(ss, 'Gr',   5, 'double', 15);
U.conn(ss, sNp, 1, fi, 1);

selT = U.addSel1D(ss, 'SelTw', 15); U.conn(ss, sTw, 1, selT, 1); U.conn(ss, fi, 1, selT, 2);
selG = U.addSel1D(ss, 'SelGr', 15); U.conn(ss, sGr, 1, selG, 1); U.conn(ss, fi, 1, selG, 2);

cZ15  = U.addConst(ss, 'Zeros15', 'zeros(15,1)', 'double');
c0d   = U.addConst(ss, 'Zero_d', '0', 'double');
cPaux = U.addConst(ss, 'P_aux', '1200.0', 'double');

[curV,    udV]    = U.addIterState(ss, 'V',      fi, {sV0,1},   '0');
[curSoc,  udSoc]  = U.addIterState(ss, 'SOC',    fi, {sSoc0,1}, '50');
[curSmin, udSmin] = U.addIterState(ss, 'SOCmin', fi, {sSoc0,1}, '100');
[curVtr,  udVtr]  = U.addIterState(ss, 'Vtraj',  fi, {cZ15,1},  'zeros(15,1)');
[curStr,  udStr]  = U.addIterState(ss, 'Straj',  fi, {cZ15,1},  'zeros(15,1)');

% Forces: F_drv = Tw/0.34, F_aero = 0.5*1.225*0.68*v^2 = 0.4165*v^2
% F_roll = 1850*9.81*0.011*cos(g) = 199.6335*cos(g)
% F_grade = 1850*9.81*sin(g) = 18148.5*sin(g)
fDrv  = U.addGain(ss, 'InvRw', '1/0.34'); U.conn(ss, selT, 1, fDrv, 1);
vSq   = U.addProd(ss, 'Vsq', '**'); U.conn(ss, curV, 1, vSq, 1); U.conn(ss, curV, 1, vSq, 2);
fAero = U.addGain(ss, 'AeroK', '0.5*1.225*0.68'); U.conn(ss, vSq, 1, fAero, 1);
cosG  = U.addTrig(ss, 'CosG', 'cos'); U.conn(ss, selG, 1, cosG, 1);
fRoll = U.addGain(ss, 'RollK', '1850*9.81*0.011'); U.conn(ss, cosG, 1, fRoll, 1);
sinG  = U.addTrig(ss, 'SinG', 'sin'); U.conn(ss, selG, 1, sinG, 1);
fGrd  = U.addGain(ss, 'GradeK', '1850*9.81'); U.conn(ss, sinG, 1, fGrd, 1);

fNet  = U.addSum(ss, 'Fnet', '+---');
U.conn(ss, fDrv, 1, fNet, 1); U.conn(ss, fAero, 1, fNet, 2);
U.conn(ss, fRoll, 1, fNet, 3); U.conn(ss, fGrd, 1, fNet, 4);

dv    = U.addGain(ss, 'DtOverM', '0.5/1850'); U.conn(ss, fNet, 1, dv, 1);
vRaw  = U.addSum(ss, 'Vraw', '++'); U.conn(ss, curV, 1, vRaw, 1); U.conn(ss, dv, 1, vRaw, 2);
vNew  = U.addSat(ss, 'Vnonneg', 0, inf); U.conn(ss, vRaw, 1, vNew, 1);
U.conn(ss, vNew, 1, udV, 1);

% Battery power & SOC update
pMech = U.addProd(ss, 'Pmech', '**'); U.conn(ss, fDrv, 1, pMech, 1); U.conn(ss, curV, 1, pMech, 2);
isMot = U.addRel(ss, 'IsMotoring', '>='); U.conn(ss, pMech, 1, isMot, 1); U.conn(ss, c0d, 1, isMot, 2);
pMot  = U.addGain(ss, 'InvEtaDrv', '1/0.88'); U.conn(ss, pMech, 1, pMot, 1);
pReg  = U.addGain(ss, 'EtaReg',    '0.78');   U.conn(ss, pMech, 1, pReg, 1);
pElec = U.addSwitch(ss, 'Pelec', 'u2 ~= 0'); U.conn(ss, pMot, 1, pElec, 1); U.conn(ss, isMot, 1, pElec, 2); U.conn(ss, pReg, 1, pElec, 3);
pBatt = U.addSum(ss, 'Pbatt', '++'); U.conn(ss, pElec, 1, pBatt, 1); U.conn(ss, cPaux, 1, pBatt, 2);
dSoc  = U.addGain(ss, 'SocScale', '0.5*100/2.16e8'); U.conn(ss, pBatt, 1, dSoc, 1);
socR  = U.addSum(ss, 'SocRaw', '+-'); U.conn(ss, curSoc, 1, socR, 1); U.conn(ss, dSoc, 1, socR, 2);
socN  = U.addSat(ss, 'SocClip', 0, 100); U.conn(ss, socR, 1, socN, 1);
U.conn(ss, socN, 1, udSoc, 1);

sMinN = U.addMinMax(ss, 'UpdSocMin', 'min', 2); U.conn(ss, curSmin, 1, sMinN, 1); U.conn(ss, socN, 1, sMinN, 2);
U.conn(ss, sMinN, 1, udSmin, 1);

asgnV = U.addAsgn1D(ss, 'AsgnV'); U.conn(ss, curVtr, 1, asgnV, 1); U.conn(ss, vNew, 1, asgnV, 2); U.conn(ss, fi, 1, asgnV, 3); U.conn(ss, asgnV, 1, udVtr, 1);
asgnS = U.addAsgn1D(ss, 'AsgnS'); U.conn(ss, curStr, 1, asgnS, 1); U.conn(ss, socN, 1, asgnS, 2); U.conn(ss, fi, 1, asgnS, 3); U.conn(ss, asgnS, 1, udStr, 1);

U.conn(ss, asgnV, 1, U.addOut(ss, 'v_pred',   1), 1);
U.conn(ss, asgnS, 1, U.addOut(ss, 'soc_pred', 2), 1);
U.conn(ss, vNew,  1, U.addOut(ss, 'v_final',  3), 1);
U.conn(ss, sMinN, 1, U.addOut(ss, 'soc_min',  4), 1);

U.conn(m, npCl, 1, ss, 1); U.conn(m, v0Cl, 1, ss, 2); U.conn(m, socCl, 1, ss, 3);
U.conn(m, inTw, 1, ss, 4); U.conn(m, inGr, 1, ss, 5);

U.conn(m, ss, 1, U.addOut(m, 'v_pred_traj',   1), 1);
U.conn(m, ss, 2, U.addOut(m, 'soc_pred_traj', 2), 1);
U.conn(m, ss, 3, U.addOut(m, 'v_final_mps',   3), 1);
U.conn(m, ss, 4, U.addOut(m, 'soc_min_pct',   4), 1);

U.saveAndArrange(m, outDir);
close_system(m, 0);
end
