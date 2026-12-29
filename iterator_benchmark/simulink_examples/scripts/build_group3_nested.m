function build_group3_nested(outDir)
%BUILD_GROUP3_NESTED Build native Simulink Nested For+While Iterator models ITER-11 ~ ITER-15.
if nargin < 1
    outDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'models');
end
if ~isfolder(outDir), mkdir(outDir); end

build_iter11(outDir);
build_iter12(outDir);
build_iter13(outDir);
build_iter14(outDir);
build_iter15(outDir);
fprintf('Group 3 (ITER-11 ~ ITER-15) built successfully in %s\n', outDir);
end

%% ========================================================================
%  ITER-11 [Outer For(4) x Inner While(do-while,15)]: 4WD All-Wheel Slip Inversion
%% ========================================================================
function build_iter11(outDir)
U = sl_iter_utils;
m = U.newModel('ITER11_4wd_slip_inversion', 0.01);

inFx = U.addIn(m, 'fx_des_4w', 1, 'double', 4, 0.01);
inFz = U.addIn(m, 'fz_4w',     2, 'double', 4, 0.01);
inMu = U.addIn(m, 'mu_4w',     3, 'double', 4, 0.01);

[os, fo] = U.addForIterSS(m, 'OuterWheels_ForIter', 'internal', 4, 'reset');
oFx = U.addIn(os, 'Fx4', 1, 'double', 4);
oFz = U.addIn(os, 'Fz4', 2, 'double', 4);
oMu = U.addIn(os, 'Mu4', 3, 'double', 4);

selFx = U.addSel1D(os, 'SelFx', 4); U.conn(os, oFx, 1, selFx, 1); U.conn(os, fo, 1, selFx, 2);
selFz = U.addSel1D(os, 'SelFz', 4); U.conn(os, oFz, 1, selFz, 1); U.conn(os, fo, 1, selFz, 2);
selMu = U.addSel1D(os, 'SelMu', 4); U.conn(os, oMu, 1, selMu, 1); U.conn(os, fo, 1, selMu, 2);

fzCl  = U.addSat(os, 'FzClip', 100, inf); U.conn(os, selFz, 1, fzCl, 1);
muCl  = U.addSat(os, 'MuClip', 0.1, 1.2); U.conn(os, selMu, 1, muCl, 1);
muFz  = U.addProd(os, 'MuFz', '**'); U.conn(os, muCl, 1, muFz, 1); U.conn(os, fzCl, 1, muFz, 2);

fPeak = U.addGain(os, 'PeakScale', 'sin(1.65*atan(10*0.15 - 0.1*(10*0.15 - atan(10*0.15))))');
U.conn(os, muFz, 1, fPeak, 1);
negPk = U.addGain(os, 'NegPeak', '-1'); U.conn(os, fPeak, 1, negPk, 1);
fTgt  = U.addClip(os, 'FxTgt', {selFx,1}, {negPk,1}, {fPeak,1});
sgnF  = U.addSign(os, 'SignF'); U.conn(os, fTgt, 1, sgnF, 1);
absF  = U.addAbs(os,  'AbsF');  U.conn(os, fTgt, 1, absF, 1);

% Inner While Iterator (do-while, MaxIters=15, reset per outer wheel!)
[is, wi] = U.addWhileIterSS(os, 'InnerPacejka_WhileIter', 'do-while', 15, 'reset');
iMuFz = U.addIn(is, 'MuFz', 1, 'double', 1);
iFabs = U.addIn(is, 'Fabs', 2, 'double', 1);

c0d   = U.addConst(is, 'Zero_d', '0', 'double');
cKpk  = U.addConst(is, 'Kpeak',  '0.15', 'double');
cFTol = U.addConst(is, 'F_tol',  '5.0', 'double');
cKTol = U.addConst(is, 'K_tol',  '1e-4', 'double');

[curLo, udLo] = U.addIterState(is, 'Klo', wi, {c0d,1},  '0');
[curHi, udHi] = U.addIterState(is, 'Khi', wi, {cKpk,1}, '0.15');
sumK  = U.addSum(is, 'SumK', '++'); U.conn(is, curLo, 1, sumK, 1); U.conn(is, curHi, 1, sumK, 2);
kMid  = U.addGain(is, 'Half', '0.5'); U.conn(is, sumK, 1, kMid, 1);

bk    = U.addGain(is, 'Bk', '10.0'); U.conn(is, kMid, 1, bk, 1);
atBk  = U.addTrig(is, 'AtanBk', 'atan'); U.conn(is, bk, 1, atBk, 1);
diffE = U.addSum(is, 'BkM', '+-'); U.conn(is, bk, 1, diffE, 1); U.conn(is, atBk, 1, diffE, 2);
eTerm = U.addGain(is, 'Eg', '0.10'); U.conn(is, diffE, 1, eTerm, 1);
inAt  = U.addSum(is, 'InAt', '+-'); U.conn(is, bk, 1, inAt, 1); U.conn(is, eTerm, 1, inAt, 2);
atIn  = U.addTrig(is, 'AtOut', 'atan'); U.conn(is, inAt, 1, atIn, 1);
cAt   = U.addGain(is, 'Cg', '1.65'); U.conn(is, atIn, 1, cAt, 1);
sinC  = U.addTrig(is, 'SinC', 'sin'); U.conn(is, cAt, 1, sinC, 1);
fxMid = U.addProd(is, 'FxMid', '**'); U.conn(is, iMuFz, 1, fxMid, 1); U.conn(is, sinC, 1, fxMid, 2);

isLe  = U.addRel(is, 'Le', '<='); U.conn(is, fxMid, 1, isLe, 1); U.conn(is, iFabs, 1, isLe, 2);
newLo = U.addSwitch(is, 'UpdLo', 'u2 ~= 0'); U.conn(is, kMid, 1, newLo, 1); U.conn(is, isLe, 1, newLo, 2); U.conn(is, curLo, 1, newLo, 3);
newHi = U.addSwitch(is, 'UpdHi', 'u2 ~= 0'); U.conn(is, curHi, 1, newHi, 1); U.conn(is, isLe, 1, newHi, 2); U.conn(is, kMid, 1, newHi, 3);
U.conn(is, newLo, 1, udLo, 1); U.conn(is, newHi, 1, udHi, 1);

fErr  = U.addSum(is, 'Ferr', '+-'); U.conn(is, fxMid, 1, fErr, 1); U.conn(is, iFabs, 1, fErr, 2);
absE  = U.addAbs(is, 'AbsErr'); U.conn(is, fErr, 1, absE, 1);
wid   = U.addSum(is, 'Wid', '+-'); U.conn(is, newHi, 1, wid, 1); U.conn(is, newLo, 1, wid, 2);
gtF   = U.addRel(is, 'GtF', '>'); U.conn(is, absE, 1, gtF, 1); U.conn(is, cFTol, 1, gtF, 2);
gtK   = U.addRel(is, 'GtK', '>'); U.conn(is, wid,  1, gtK, 1); U.conn(is, cKTol, 1, gtK, 2);
cont  = U.addLogic(is, 'Cont', 'AND', 2); U.conn(is, gtF, 1, cont, 1); U.conn(is, gtK, 1, cont, 2);
U.conn(is, cont, 1, wi, 1);
convI = U.addLogic(is, 'ConvW', 'NOT'); U.conn(is, cont, 1, convI, 1);

U.conn(is, kMid,  1, U.addOut(is, 'k_abs', 1), 1);
U.conn(is, fxMid, 1, U.addOut(is, 'f_abs', 2), 1);
U.conn(is, wi,    1, U.addOut(is, 'iters', 3), 1);
U.conn(is, convI, 1, U.addOut(is, 'conv',  4), 1);

U.conn(os, muFz, 1, is, 1); U.conn(os, absF, 1, is, 2);

% Snap exact peak when saturated
cKpkO = U.addConst(os, 'KpkO', '0.15', 'double');
cTrO  = U.addConst(os, 'TrueO', 'true', 'boolean');
cZ4O  = U.addConst(os, 'Zeros4', 'zeros(4,1)', 'double');
c0iO  = U.addConst(os, 'ZeroI', '0', 'int32');

absIn = U.addAbs(os, 'AbsIn'); U.conn(os, selFx, 1, absIn, 1);
isSat = U.addRel(os, 'IsSat', '>='); U.conn(os, absIn, 1, isSat, 1); U.conn(os, fPeak, 1, isSat, 2);
kAbs  = U.addSwitch(os, 'Kabs', 'u2 ~= 0'); U.conn(os, cKpkO, 1, kAbs, 1); U.conn(os, isSat, 1, kAbs, 2); U.conn(os, is, 1, kAbs, 3);
fAbs  = U.addSwitch(os, 'Fabs', 'u2 ~= 0'); U.conn(os, fPeak, 1, fAbs, 1); U.conn(os, isSat, 1, fAbs, 2); U.conn(os, is, 2, fAbs, 3);
cvW   = U.addSwitch(os, 'CvW',  'u2 ~= 0'); U.conn(os, cTrO,  1, cvW,  1); U.conn(os, isSat, 1, cvW,  2); U.conn(os, is, 4, cvW,  3);

kW    = U.addProd(os, 'Kw', '**'); U.conn(os, sgnF, 1, kW, 1); U.conn(os, kAbs, 1, kW, 2);
fW    = U.addProd(os, 'Fw', '**'); U.conn(os, sgnF, 1, fW, 1); U.conn(os, fAbs, 1, fW, 2);

[curK4, udK4] = U.addIterState(os, 'K4',    fo, {cZ4O,1}, 'zeros(4,1)');
[curF4, udF4] = U.addIterState(os, 'F4',    fo, {cZ4O,1}, 'zeros(4,1)');
[curIt, udIt] = U.addIterState(os, 'Iters', fo, {c0iO,1}, 'int32(0)');
[curCv, udCv] = U.addIterState(os, 'AllCv', fo, {cTrO,1}, 'true');

asK   = U.addAsgn1D(os, 'AsgnK4'); U.conn(os, curK4, 1, asK, 1); U.conn(os, kW, 1, asK, 2); U.conn(os, fo, 1, asK, 3); U.conn(os, asK, 1, udK4, 1);
asF   = U.addAsgn1D(os, 'AsgnF4'); U.conn(os, curF4, 1, asF, 1); U.conn(os, fW, 1, asF, 2); U.conn(os, fo, 1, asF, 3); U.conn(os, asF, 1, udF4, 1);
addIt = U.addSum(os, 'AddIters', '++'); U.conn(os, curIt, 1, addIt, 1); U.conn(os, is, 3, addIt, 2); U.conn(os, addIt, 1, udIt, 1);
andCv = U.addLogic(os, 'AndConv', 'AND', 2); U.conn(os, curCv, 1, andCv, 1); U.conn(os, cvW, 1, andCv, 2); U.conn(os, andCv, 1, udCv, 1);

U.conn(os, asK,   1, U.addOut(os, 'k4',    1), 1);
U.conn(os, asF,   1, U.addOut(os, 'f4',    2), 1);
U.conn(os, addIt, 1, U.addOut(os, 'iters', 3), 1);
U.conn(os, andCv, 1, U.addOut(os, 'allcv', 4), 1);

U.conn(m, inFx, 1, os, 1); U.conn(m, inFz, 1, os, 2); U.conn(m, inMu, 1, os, 3);
U.conn(m, os, 1, U.addOut(m, 'kappa_ref_4w',   1), 1);
U.conn(m, os, 2, U.addOut(m, 'fx_achieved_4w', 2), 1);
U.conn(m, os, 3, U.addOut(m, 'total_iters',    3), 1);
U.conn(m, os, 4, U.addOut(m, 'all_converged',  4), 1);

U.saveAndArrange(m, outDir);
close_system(m, 0);
end

%% ========================================================================
%  ITER-12 [Outer For(N_cell) x Inner While(20)]: Pack Bottleneck Fast-Charge Limit
%% ========================================================================
function build_iter12(outDir)
U = sl_iter_utils;
m = U.newModel('ITER12_bms_pack_bottleneck', 0.1);

inN    = U.addIn(m, 'active_cells', 1, 'int32',  1,  0.1);
inOcv  = U.addIn(m, 'cell_ocv',     2, 'double', 12, 0.1);
inR0   = U.addIn(m, 'cell_r0',      3, 'double', 12, 0.1);
inVpol = U.addIn(m, 'cell_vpol',    4, 'double', 12, 0.1);
inImax = U.addIn(m, 'i_phys_max',   5, 'double', 1,  0.1);

c1i  = U.addConst(m, 'MinN', '1',  'int32');
c12i = U.addConst(m, 'MaxN', '12', 'int32');
nCl  = U.addClip(m, 'Ncell', {inN,1}, {c1i,1}, {c12i,1});
imCl = U.addSat(m, 'ImaxPos', 0, inf); U.conn(m, inImax, 1, imCl, 1);

[os, fo] = U.addForIterSS(m, 'OuterCells_ForIter', 'external', [], 'reset');
oN    = U.addIn(os, 'N',    1, 'int32',  1);
oOcv  = U.addIn(os, 'Ocv',  2, 'double', 12);
oR0   = U.addIn(os, 'R0',   3, 'double', 12);
oVpol = U.addIn(os, 'Vpol', 4, 'double', 12);
oImax = U.addIn(os, 'Imax', 5, 'double', 1);
U.conn(os, oN, 1, fo, 1);

selO  = U.addSel1D(os, 'SelOcv',  12); U.conn(os, oOcv,  1, selO, 1); U.conn(os, fo, 1, selO, 2);
selR  = U.addSel1D(os, 'SelR0',   12); U.conn(os, oR0,   1, selR, 1); U.conn(os, fo, 1, selR, 2);
selP  = U.addSel1D(os, 'SelVpol', 12); U.conn(os, oVpol, 1, selP, 1); U.conn(os, fo, 1, selP, 2);

cVmaxO = U.addConst(os, 'Vmax', '4.20', 'double');
c0dO   = U.addConst(os, 'ZeroD', '0', 'double');
c0iO   = U.addConst(os, 'ZeroI', '0', 'int32');
c1iO   = U.addConst(os, 'OneI',  '1', 'int32');
cZ12O  = U.addConst(os, 'Zeros12', 'zeros(12,1)', 'double');

v0     = U.addSum(os, 'V_at_0', '++'); U.conn(os, selO, 1, v0, 1); U.conn(os, selP, 1, v0, 2);
iR0m   = U.addProd(os, 'ImR0', '**'); U.conn(os, oImax, 1, iR0m, 1); U.conn(os, selR, 1, iR0m, 2);
sqIm   = U.addSqrt(os, 'SqIm'); U.conn(os, oImax, 1, sqIm, 1);
i15m   = U.addProd(os, 'Im15', '**'); U.conn(os, oImax, 1, i15m, 1); U.conn(os, sqIm, 1, i15m, 2);
vNlM   = U.addGain(os, 'KnlM', '8e-5'); U.conn(os, i15m, 1, vNlM, 1);
vMaxI  = U.addSum(os, 'V_at_Imax', '+++'); U.conn(os, v0, 1, vMaxI, 1); U.conn(os, iR0m, 1, vMaxI, 2); U.conn(os, vNlM, 1, vMaxI, 3);

ov0    = U.addRel(os, 'Ov0', '>='); U.conn(os, v0, 1, ov0, 1); U.conn(os, cVmaxO, 1, ov0, 2);
okM    = U.addRel(os, 'OkM', '<='); U.conn(os, vMaxI, 1, okM, 1); U.conn(os, cVmaxO, 1, okM, 2);
nOv0   = U.addLogic(os, 'NOv0', 'NOT'); U.conn(os, ov0, 1, nOv0, 1);
nOkM   = U.addLogic(os, 'NOkM', 'NOT'); U.conn(os, okM, 1, nOkM, 1);
needB  = U.addLogic(os, 'NeedB', 'AND', 2); U.conn(os, nOv0, 1, needB, 1); U.conn(os, nOkM, 1, needB, 2);

% Inner While Iterator (while, MaxIters=20, reset per cell!)
[is, wi] = U.addWhileIterSS(os, 'InnerCellBisect_WhileIter', 'while', 20, 'reset');
iIC   = U.addIn(is, 'IC',   1, 'boolean', 1);
iV0   = U.addIn(is, 'V0',   2, 'double',  1);
iR0   = U.addIn(is, 'R0',   3, 'double',  1);
iImax = U.addIn(is, 'Imax', 4, 'double',  1);
U.conn(is, iIC, 1, wi, 2);

c0di  = U.addConst(is, 'ZeroD', '0', 'double');
cVmi  = U.addConst(is, 'Vmax',  '4.20', 'double');
cITol = U.addConst(is, 'Itol',  '0.1', 'double');
cVTol = U.addConst(is, 'Vtol',  '0.001', 'double');

[curLo, udLo] = U.addIterState(is, 'Ilo', wi, {c0di,1},  '0');
[curHi, udHi] = U.addIterState(is, 'Ihi', wi, {iImax,1}, '200');
sLH   = U.addSum(is, 'SumLH', '++'); U.conn(is, curLo, 1, sLH, 1); U.conn(is, curHi, 1, sLH, 2);
iMid  = U.addGain(is, 'Half', '0.5'); U.conn(is, sLH, 1, iMid, 1);

mR0   = U.addProd(is, 'MidR0', '**'); U.conn(is, iMid, 1, mR0, 1); U.conn(is, iR0, 1, mR0, 2);
sqM   = U.addSqrt(is, 'SqM'); U.conn(is, iMid, 1, sqM, 1);
m15   = U.addProd(is, 'M15', '**'); U.conn(is, iMid, 1, m15, 1); U.conn(is, sqM, 1, m15, 2);
vNl   = U.addGain(is, 'Knl', '8e-5'); U.conn(is, m15, 1, vNl, 1);
vMid  = U.addSum(is, 'Vmid', '+++'); U.conn(is, iV0, 1, vMid, 1); U.conn(is, mR0, 1, vMid, 2); U.conn(is, vNl, 1, vMid, 3);

isLe  = U.addRel(is, 'Le', '<='); U.conn(is, vMid, 1, isLe, 1); U.conn(is, cVmi, 1, isLe, 2);
newLo = U.addSwitch(is, 'UpdLo', 'u2 ~= 0'); U.conn(is, iMid, 1, newLo, 1); U.conn(is, isLe, 1, newLo, 2); U.conn(is, curLo, 1, newLo, 3);
newHi = U.addSwitch(is, 'UpdHi', 'u2 ~= 0'); U.conn(is, curHi, 1, newHi, 1); U.conn(is, isLe, 1, newHi, 2); U.conn(is, iMid, 1, newHi, 3);
U.conn(is, newLo, 1, udLo, 1); U.conn(is, newHi, 1, udHi, 1);

wid   = U.addSum(is, 'Wid', '+-'); U.conn(is, newHi, 1, wid, 1); U.conn(is, newLo, 1, wid, 2);
vErr  = U.addSum(is, 'Verr', '+-'); U.conn(is, vMid, 1, vErr, 1); U.conn(is, cVmi, 1, vErr, 2);
absVE = U.addAbs(is, 'AbsVE'); U.conn(is, vErr, 1, absVE, 1);
gtI   = U.addRel(is, 'GtI', '>'); U.conn(is, wid, 1, gtI, 1); U.conn(is, cITol, 1, gtI, 2);
gtV   = U.addRel(is, 'GtV', '>'); U.conn(is, absVE, 1, gtV, 1); U.conn(is, cVTol, 1, gtV, 2);
cont  = U.addLogic(is, 'Cont', 'AND', 2); U.conn(is, gtI, 1, cont, 1); U.conn(is, gtV, 1, cont, 2);
U.conn(is, cont, 1, wi, 1);

U.conn(is, newLo, 1, U.addOut(is, 'i_lim', 1), 1);
U.conn(is, wi,    1, U.addOut(is, 'iters', 2), 1);

U.conn(os, needB, 1, is, 1); U.conn(os, v0, 1, is, 2); U.conn(os, selR, 1, is, 3); U.conn(os, oImax, 1, is, 4);

% Combine fast boundary vs bisection for cell i
iFast = U.addSwitch(os, 'FastI', 'u2 ~= 0'); U.conn(os, c0dO, 1, iFast, 1); U.conn(os, ov0, 1, iFast, 2); U.conn(os, oImax, 1, iFast, 3);
iCell = U.addSwitch(os, 'CellI', 'u2 ~= 0'); U.conn(os, is, 1, iCell, 1); U.conn(os, needB, 1, iCell, 2); U.conn(os, iFast, 1, iCell, 3);
itC   = U.addSwitch(os, 'CellIt','u2 ~= 0'); U.conn(os, is, 2, itC,   1); U.conn(os, needB, 1, itC,   2); U.conn(os, c0iO,  1, itC,   3);

% Outer bottleneck tracking
[curMin,  udMin]  = U.addIterState(os, 'PackMin', fo, {oImax,1}, '200');
[curBIdx, udBIdx] = U.addIterState(os, 'BIdx',    fo, {c1iO,1},  'int32(1)');
[curArr,  udArr]  = U.addIterState(os, 'CellArr', fo, {cZ12O,1}, 'zeros(12,1)');
[curIt,   udIt]   = U.addIterState(os, 'TotIt',   fo, {c0iO,1},  'int32(0)');

isLt   = U.addRel(os, 'LtPackMin', '<'); U.conn(os, iCell, 1, isLt, 1); U.conn(os, curMin, 1, isLt, 2);
newMin = U.addSwitch(os, 'UpdMin', 'u2 ~= 0'); U.conn(os, iCell, 1, newMin, 1); U.conn(os, isLt, 1, newMin, 2); U.conn(os, curMin, 1, newMin, 3); U.conn(os, newMin, 1, udMin, 1);
newIdx = U.addSwitch(os, 'UpdIdx', 'u2 ~= 0'); U.conn(os, fo,    1, newIdx, 1); U.conn(os, isLt, 1, newIdx, 2); U.conn(os, curBIdx,1, newIdx, 3); U.conn(os, newIdx, 1, udBIdx,1);
asArr  = U.addAsgn1D(os, 'AsgnArr'); U.conn(os, curArr, 1, asArr, 1); U.conn(os, iCell, 1, asArr, 2); U.conn(os, fo, 1, asArr, 3); U.conn(os, asArr, 1, udArr, 1);
addIt  = U.addSum(os, 'AddIt', '++'); U.conn(os, curIt, 1, addIt, 1); U.conn(os, itC, 1, addIt, 2); U.conn(os, addIt, 1, udIt, 1);

U.conn(os, newMin, 1, U.addOut(os, 'pack_lim', 1), 1);
U.conn(os, newIdx, 1, U.addOut(os, 'b_idx',    2), 1);
U.conn(os, asArr,  1, U.addOut(os, 'arr',      3), 1);
U.conn(os, addIt,  1, U.addOut(os, 'iters',    4), 1);

U.conn(m, nCl, 1, os, 1); U.conn(m, inOcv, 1, os, 2); U.conn(m, inR0, 1, os, 3);
U.conn(m, inVpol, 1, os, 4); U.conn(m, imCl, 1, os, 5);

U.conn(m, os, 1, U.addOut(m, 'pack_i_chg_limit',   1), 1);
U.conn(m, os, 2, U.addOut(m, 'bottleneck_cell_idx',2), 1);
U.conn(m, os, 3, U.addOut(m, 'cell_i_limits',      3), 1);
U.conn(m, os, 4, U.addOut(m, 'total_search_iters', 4), 1);

U.saveAndArrange(m, outDir);
close_system(m, 0);
end

%% ========================================================================
%  ITER-13 [Outer For(M) x Inner While(200)]: Multi-Candidate AEB Trajectory Selector
%% ========================================================================
function build_iter13(outDir)
U = sl_iter_utils;
m = U.newModel('ITER13_aeb_multi_trajectory', 0.05);

inV0   = U.addIn(m, 'v0_mps',        1, 'double', 1, 0.05);
inObs  = U.addIn(m, 'dist_to_obs_m', 2, 'double', 1, 0.05);
inGr   = U.addIn(m, 'road_grade_rad',3, 'double', 1, 0.05);
inM    = U.addIn(m, 'cand_count',    4, 'int32',  1, 0.05);
inDec  = U.addIn(m, 'cand_decel',    5, 'double', 8, 0.05);
inDly  = U.addIn(m, 'cand_delay',    6, 'double', 8, 0.05);
inJrk  = U.addIn(m, 'cand_jerk',     7, 'double', 8, 0.05);

c1i  = U.addConst(m, 'MinM', '1', 'int32');
c8i  = U.addConst(m, 'MaxM', '8', 'int32');
mCl  = U.addClip(m, 'M', {inM,1}, {c1i,1}, {c8i,1});

cosG  = U.addTrig(m, 'CosG', 'cos'); U.conn(m, inGr, 1, cosG, 1);
sinG  = U.addTrig(m, 'SinG', 'sin'); U.conn(m, inGr, 1, sinG, 1);
rTerm = U.addGain(m, 'RollK', '0.012'); U.conn(m, cosG, 1, rTerm, 1);
gSum  = U.addSum(m, 'GR', '++'); U.conn(m, rTerm, 1, gSum, 1); U.conn(m, sinG, 1, gSum, 2);
aGrd  = U.addGain(m, 'Grav', '9.81'); U.conn(m, gSum, 1, aGrd, 1);

[os, fo] = U.addForIterSS(m, 'OuterCandidates_ForIter', 'external', [], 'reset');
oM   = U.addIn(os, 'M',     1, 'int32',  1);
oV0  = U.addIn(os, 'v0',    2, 'double', 1);
oObs = U.addIn(os, 'obs',   3, 'double', 1);
oAgr = U.addIn(os, 'a_grd', 4, 'double', 1);
oDec = U.addIn(os, 'decel', 5, 'double', 8);
oDly = U.addIn(os, 'delay', 6, 'double', 8);
oJrk = U.addIn(os, 'jerk',  7, 'double', 8);
U.conn(os, oM, 1, fo, 1);

selA = U.addSel1D(os, 'SelA', 8); U.conn(os, oDec, 1, selA, 1); U.conn(os, fo, 1, selA, 2);
selD = U.addSel1D(os, 'SelD', 8); U.conn(os, oDly, 1, selD, 1); U.conn(os, fo, 1, selD, 2);
selJ = U.addSel1D(os, 'SelJ', 8); U.conn(os, oJrk, 1, selJ, 1); U.conn(os, fo, 1, selJ, 2);

cVstO = U.addConst(os, 'VstopO', '0.05', 'double');
isMov = U.addRel(os, 'IsMov', '>'); U.conn(os, oV0, 1, isMov, 1); U.conn(os, cVstO, 1, isMov, 2);

% Inner While Iterator (while, MaxIters=200, reset per candidate!)
[is, wi] = U.addWhileIterSS(os, 'InnerStopRollout_WhileIter', 'while', 200, 'reset');
iIC  = U.addIn(is, 'IC',    1, 'boolean', 1);
iV0  = U.addIn(is, 'v0',    2, 'double',  1);
iA   = U.addIn(is, 'a_cmd', 3, 'double',  1);
iDly = U.addIn(is, 'delay', 4, 'double',  1);
iJrk = U.addIn(is, 'jerk',  5, 'double',  1);
iAgr = U.addIn(is, 'a_grd', 6, 'double',  1);
U.conn(is, iIC, 1, wi, 2);

c0di  = U.addConst(is, 'ZeroD', '0', 'double');
cDt   = U.addConst(is, 'Dt',    '0.05', 'double');
cHalf = U.addConst(is, 'HalfDt','0.025', 'double');
cEps  = U.addConst(is, 'EpsA',  '1e-3', 'double');
cVsti = U.addConst(is, 'Vstop', '0.05', 'double');

[curV, udV] = U.addIterState(is, 'V', wi, {iV0,1}, '0');
[curS, udS] = U.addIterState(is, 'S', wi, {c0di,1}, '0');
[curT, udT] = U.addIterState(is, 'T', wi, {c0di,1}, '0');

tMid  = U.addSum(is, 'Tmid', '++'); U.conn(is, curT, 1, tMid, 1); U.conn(is, cHalf, 1, tMid, 2);
tEff  = U.addSum(is, 'Teff', '+-'); U.conn(is, tMid, 1, tEff, 1); U.conn(is, iDly, 1, tEff, 2);
tPos  = U.addMinMax(is, 'Tpos', 'max', 2); U.conn(is, tEff, 1, tPos, 1); U.conn(is, c0di, 1, tPos, 2);
aRmp  = U.addProd(is, 'Armp', '**'); U.conn(is, iJrk, 1, aRmp, 1); U.conn(is, tPos, 1, aRmp, 2);
aAct  = U.addMinMax(is, 'Aact', 'min', 2); U.conn(is, aRmp, 1, aAct, 1); U.conn(is, iA, 1, aAct, 2);
vSq   = U.addProd(is, 'Vsq', '**'); U.conn(is, curV, 1, vSq, 1); U.conn(is, curV, 1, vSq, 2);
aAer  = U.addGain(is, 'AeroM', '0.42/1800'); U.conn(is, vSq, 1, aAer, 1);
aTot  = U.addSum(is, 'Atot', '+++'); U.conn(is, aAct, 1, aTot, 1); U.conn(is, aAer, 1, aTot, 2); U.conn(is, iAgr, 1, aTot, 3);
dv    = U.addProd(is, 'dV', '**'); U.conn(is, aTot, 1, dv, 1); U.conn(is, cDt, 1, dv, 2);
vRaw  = U.addSum(is, 'Vraw', '+-'); U.conn(is, curV, 1, vRaw, 1); U.conn(is, dv, 1, vRaw, 2);
stNow = U.addRel(is, 'StNow', '<='); U.conn(is, vRaw, 1, stNow, 1); U.conn(is, c0di, 1, stNow, 2);
aSf   = U.addMinMax(is, 'Asf', 'max', 2); U.conn(is, aTot, 1, aSf, 1); U.conn(is, cEps, 1, aSf, 2);
dtEf  = U.addProd(is, 'DtEf', '*/'); U.conn(is, curV, 1, dtEf, 1); U.conn(is, aSf, 1, dtEf, 2);
dtU   = U.addSwitch(is, 'DtU', 'u2 ~= 0'); U.conn(is, dtEf, 1, dtU, 1); U.conn(is, stNow, 1, dtU, 2); U.conn(is, cDt, 1, dtU, 3);
vNew  = U.addSwitch(is, 'Vnew','u2 ~= 0'); U.conn(is, c0di, 1, vNew, 1); U.conn(is, stNow, 1, vNew, 2); U.conn(is, vRaw, 1, vNew, 3);
vAvg  = U.addGain(is, 'Vavg', '0.5'); vSm = U.addSum(is, 'Vsm', '++');
U.conn(is, curV, 1, vSm, 1); U.conn(is, vNew, 1, vSm, 2); U.conn(is, vSm, 1, vAvg, 1);
dS    = U.addProd(is, 'dS', '**'); U.conn(is, vAvg, 1, dS, 1); U.conn(is, dtU, 1, dS, 2);
sNew  = U.addSum(is, 'Snew', '++'); U.conn(is, curS, 1, sNew, 1); U.conn(is, dS, 1, sNew, 2);
tNew  = U.addSum(is, 'Tnew', '++'); U.conn(is, curT, 1, tNew, 1); U.conn(is, dtU, 1, tNew, 2);
U.conn(is, vNew, 1, udV, 1); U.conn(is, sNew, 1, udS, 1); U.conn(is, tNew, 1, udT, 1);
still = U.addRel(is, 'Still', '>'); U.conn(is, vNew, 1, still, 1); U.conn(is, cVsti, 1, still, 2);
U.conn(is, still, 1, wi, 1);
U.conn(is, sNew, 1, U.addOut(is, 'stop_s', 1), 1);

U.conn(os, isMov, 1, is, 1); U.conn(os, oV0, 1, is, 2); U.conn(os, selA, 1, is, 3);
U.conn(os, selD,  1, is, 4); U.conn(os, selJ, 1, is, 5); U.conn(os, oAgr, 1, is, 6);

c0dO  = U.addConst(os, 'ZeroD', '0', 'double');
cSafe = U.addConst(os, 'Dsafe', '2.0', 'double');
cBig  = U.addConst(os, 'BigVal','1e9', 'double');
cFlO  = U.addConst(os, 'FalseO','false', 'boolean');
c1iO  = U.addConst(os, 'OneI',  '1', 'int32');
cZ8O  = U.addConst(os, 'Zeros8','zeros(8,1)', 'double');

sCand = U.addSwitch(os, 'Scand', 'u2 ~= 0'); U.conn(os, is, 1, sCand, 1); U.conn(os, isMov, 1, sCand, 2); U.conn(os, c0dO, 1, sCand, 3);

% Margin = obs - sCand >= 2.0, Cost J = a^2 + 0.05*j
marg  = U.addSum(os, 'Margin', '+-'); U.conn(os, oObs, 1, marg, 1); U.conn(os, sCand, 1, marg, 2);
isFea = U.addRel(os, 'IsFeas', '>='); U.conn(os, marg, 1, isFea, 1); U.conn(os, cSafe, 1, isFea, 2);
aSq   = U.addProd(os, 'Asq', '**'); U.conn(os, selA, 1, aSq, 1); U.conn(os, selA, 1, aSq, 2);
jCost = U.addGain(os, 'Jcost', '0.05'); U.conn(os, selJ, 1, jCost, 1);
costJ = U.addSum(os, 'CostJ', '++'); U.conn(os, aSq, 1, costJ, 1); U.conn(os, jCost, 1, costJ, 2);

% Track best feasible (min cost) AND best fallback (min stop distance)
[cAnyF, uAnyF] = U.addIterState(os, 'AnyFeas', fo, {cFlO,1},  'false');
[cBestJ,uBestJ]= U.addIterState(os, 'BestJ',   fo, {cBig,1},  '1e9');
[cFIdx, uFIdx] = U.addIterState(os, 'FeasIdx', fo, {c1iO,1},  'int32(1)');
[cFS,   uFS]   = U.addIterState(os, 'FeasS',   fo, {cBig,1},  '1e9');
[cMinS, uMinS] = U.addIterState(os, 'MinS',    fo, {cBig,1},  '1e9');
[cSIdx, uSIdx] = U.addIterState(os, 'MinSIdx', fo, {c1iO,1},  'int32(1)');
[cArr,  uArr]  = U.addIterState(os, 'AllS',    fo, {cZ8O,1},  'zeros(8,1)');

ltJ   = U.addRel(os, 'LtJ', '<'); U.conn(os, costJ, 1, ltJ, 1); U.conn(os, cBestJ, 1, ltJ, 2);
updF  = U.addLogic(os, 'UpdFeas', 'AND', 2); U.conn(os, isFea, 1, updF, 1); U.conn(os, ltJ, 1, updF, 2);
nAnyF = U.addLogic(os, 'OrFeas',  'OR',  2); U.conn(os, cAnyF, 1, nAnyF, 1); U.conn(os, isFea, 1, nAnyF, 2); U.conn(os, nAnyF, 1, uAnyF, 1);
nBJ   = U.addSwitch(os, 'NBJ',  'u2 ~= 0'); U.conn(os, costJ, 1, nBJ,  1); U.conn(os, updF, 1, nBJ,  2); U.conn(os, cBestJ,1, nBJ,  3); U.conn(os, nBJ,  1, uBestJ,1);
nFIdx = U.addSwitch(os, 'NFIdx','u2 ~= 0'); U.conn(os, fo,    1, nFIdx,1); U.conn(os, updF, 1, nFIdx,2); U.conn(os, cFIdx, 1, nFIdx,3); U.conn(os, nFIdx,1, uFIdx, 1);
nFS   = U.addSwitch(os, 'NFS',  'u2 ~= 0'); U.conn(os, sCand, 1, nFS,  1); U.conn(os, updF, 1, nFS,  2); U.conn(os, cFS,   1, nFS,  3); U.conn(os, nFS,  1, uFS,   1);

ltS   = U.addRel(os, 'LtS', '<'); U.conn(os, sCand, 1, ltS, 1); U.conn(os, cMinS, 1, ltS, 2);
nMinS = U.addSwitch(os, 'NMinS','u2 ~= 0'); U.conn(os, sCand, 1, nMinS,1); U.conn(os, ltS,  1, nMinS,2); U.conn(os, cMinS, 1, nMinS,3); U.conn(os, nMinS,1, uMinS, 1);
nSIdx = U.addSwitch(os, 'NSIdx','u2 ~= 0'); U.conn(os, fo,    1, nSIdx,1); U.conn(os, ltS,  1, nSIdx,2); U.conn(os, cSIdx, 1, nSIdx,3); U.conn(os, nSIdx,1, uSIdx, 1);

asArr = U.addAsgn1D(os, 'AsgnS'); U.conn(os, cArr, 1, asArr, 1); U.conn(os, sCand, 1, asArr, 2); U.conn(os, fo, 1, asArr, 3); U.conn(os, asArr, 1, uArr, 1);

bestI = U.addSwitch(os, 'PickIdx', 'u2 ~= 0'); U.conn(os, nFIdx, 1, bestI, 1); U.conn(os, nAnyF, 1, bestI, 2); U.conn(os, nSIdx, 1, bestI, 3);
bestS = U.addSwitch(os, 'PickS',   'u2 ~= 0'); U.conn(os, nFS,   1, bestS, 1); U.conn(os, nAnyF, 1, bestS, 2); U.conn(os, nMinS, 1, bestS, 3);

U.conn(os, bestI, 1, U.addOut(os, 'best_i', 1), 1);
U.conn(os, bestS, 1, U.addOut(os, 'best_s', 2), 1);
U.conn(os, nAnyF, 1, U.addOut(os, 'avoid',  3), 1);
U.conn(os, asArr, 1, U.addOut(os, 'all_s',  4), 1);

U.conn(m, mCl, 1, os, 1); U.conn(m, inV0, 1, os, 2); U.conn(m, inObs, 1, os, 3);
U.conn(m, aGrd, 1, os, 4); U.conn(m, inDec, 1, os, 5); U.conn(m, inDly, 1, os, 6); U.conn(m, inJrk, 1, os, 7);

U.conn(m, os, 1, U.addOut(m, 'best_cand_idx',       1), 1);
U.conn(m, os, 2, U.addOut(m, 'best_stop_dist_m',    2), 1);
U.conn(m, os, 3, U.addOut(m, 'collision_avoidable', 3), 1);
U.conn(m, os, 4, U.addOut(m, 'all_stop_dists',      4), 1);

U.saveAndArrange(m, outDir);
close_system(m, 0);
end

%% ========================================================================
%  ITER-14 [Outer While(25) x Inner For(Np)]: Parallel Cell Equal-Voltage Sharing
%% ========================================================================
function build_iter14(outDir)
U = sl_iter_utils;
m = U.newModel('ITER14_parallel_cell_sharing', 0.1);

inNp   = U.addIn(m, 'branch_count',   1, 'int32',  1, 0.1);
inIpk  = U.addIn(m, 'i_pack_total_a', 2, 'double', 1, 0.1);
inOcv  = U.addIn(m, 'branch_ocv_v',   3, 'double', 8, 0.1);
inR    = U.addIn(m, 'branch_r_ohm',   4, 'double', 8, 0.1);
inKnl  = U.addIn(m, 'branch_knl',     5, 'double', 8, 0.1);

c2i = U.addConst(m, 'MinNp', '2', 'int32');
c8i = U.addConst(m, 'MaxNp', '8', 'int32');
npC = U.addClip(m, 'Np', {inNp,1}, {c2i,1}, {c8i,1});

% Outer While Iterator (do-while, MaxIters=25, reset) bisecting V_bus in [2.0, 5.0]
[os, wi] = U.addWhileIterSS(m, 'OuterBusVoltage_WhileIter', 'do-while', 25, 'reset');
oNp  = U.addIn(os, 'Np',   1, 'int32',  1);
oIpk = U.addIn(os, 'Ipk',  2, 'double', 1);
oOcv = U.addIn(os, 'Ocv',  3, 'double', 8);
oR   = U.addIn(os, 'R',    4, 'double', 8);
oKnl = U.addIn(os, 'Knl',  5, 'double', 8);

cVlo  = U.addConst(os, 'Vlo0', '2.0', 'double');
cVhi  = U.addConst(os, 'Vhi0', '5.0', 'double');
c0dO  = U.addConst(os, 'ZeroD','0',   'double');
cITol = U.addConst(os, 'Itol', '0.05','double');
cVTol = U.addConst(os, 'Vtol', '1e-4','double');

[curLo, udLo] = U.addIterState(os, 'Vlo', wi, {cVlo,1}, '2.0');
[curHi, udHi] = U.addIterState(os, 'Vhi', wi, {cVhi,1}, '5.0');
sV    = U.addSum(os, 'SumV', '++'); U.conn(os, curLo, 1, sV, 1); U.conn(os, curHi, 1, sV, 2);
vMid  = U.addGain(os, 'Vmid', '0.5'); U.conn(os, sV, 1, vMid, 1);

% Inner For Iterator (external Np, reset every outer bisection step!)
[is, fi] = U.addForIterSS(os, 'InnerBranches_ForIter', 'external', [], 'reset');
iNp  = U.addIn(is, 'Np',   1, 'int32',  1);
iVb  = U.addIn(is, 'Vbus', 2, 'double', 1);
iOcv = U.addIn(is, 'Ocv',  3, 'double', 8);
iR   = U.addIn(is, 'R',    4, 'double', 8);
iKnl = U.addIn(is, 'Knl',  5, 'double', 8);
U.conn(is, iNp, 1, fi, 1);

selO = U.addSel1D(is, 'SelO', 8); U.conn(is, iOcv, 1, selO, 1); U.conn(is, fi, 1, selO, 2);
selR = U.addSel1D(is, 'SelR', 8); U.conn(is, iR,   1, selR, 1); U.conn(is, fi, 1, selR, 2);
selK = U.addSel1D(is, 'SelK', 8); U.conn(is, iKnl, 1, selK, 1); U.conn(is, fi, 1, selK, 2);

c0di = U.addConst(is, 'ZeroD',  '0',     'double');
cKe  = U.addConst(is, 'KnlEps', '1e-12', 'double');
cRe  = U.addConst(is, 'Reps',   '1e-9',  'double');
cZ8i = U.addConst(is, 'Zeros8', 'zeros(8,1)', 'double');

dV   = U.addSum(is, 'dV', '+-'); U.conn(is, selO, 1, dV, 1); U.conn(is, iVb, 1, dV, 2);
sgnV = U.addSign(is, 'SgnDV'); U.conn(is, dV, 1, sgnV, 1);
absV = U.addAbs(is,  'AbsDV'); U.conn(is, dV, 1, absV, 1);

% Linear fallback: dV / max(R, 1e-9)
rSf  = U.addMinMax(is, 'Rsafe', 'max', 2); U.conn(is, selR, 1, rSf, 1); U.conn(is, cRe, 1, rSf, 2);
iLin = U.addProd(is, 'Ilin', '*/'); U.conn(is, dV, 1, iLin, 1); U.conn(is, rSf, 1, iLin, 2);

% Nonlinear formula: sign(dV) * (-R + sqrt(R^2 + 4*k*|dV|)) / (2*max(k,1e-12))
rSq  = U.addProd(is, 'Rsq', '**'); U.conn(is, rSf, 1, rSq, 1); U.conn(is, rSf, 1, rSq, 2);
kSf  = U.addMinMax(is, 'Ksafe', 'max', 2); U.conn(is, selK, 1, kSf, 1); U.conn(is, cKe, 1, kSf, 2);
kV   = U.addProd(is, 'KdV', '**'); U.conn(is, kSf, 1, kV, 1); U.conn(is, absV, 1, kV, 2);
kV4  = U.addGain(is, 'FourKdV', '4.0'); U.conn(is, kV, 1, kV4, 1);
disc = U.addSum(is, 'Disc', '++'); U.conn(is, rSq, 1, disc, 1); U.conn(is, kV4, 1, disc, 2);
sqD  = U.addSqrt(is, 'SqrtDisc'); U.conn(is, disc, 1, sqD, 1);
numI = U.addSum(is, 'NumI', '+-'); U.conn(is, sqD, 1, numI, 1); U.conn(is, rSf, 1, numI, 2);
denI = U.addGain(is, 'TwoK', '2.0'); U.conn(is, kSf, 1, denI, 1);
magI = U.addProd(is, 'MagI', '*/'); U.conn(is, numI, 1, magI, 1); U.conn(is, denI, 1, magI, 2);
iNl  = U.addProd(is, 'Inl',  '**'); U.conn(is, sgnV, 1, iNl, 1); U.conn(is, magI, 1, iNl, 2);

useNl = U.addRel(is, 'UseNl', '>='); U.conn(is, selK, 1, useNl, 1); U.conn(is, cKe, 1, useNl, 2);
iBr   = U.addSwitch(is, 'Ibranch', 'u2 ~= 0'); U.conn(is, iNl, 1, iBr, 1); U.conn(is, useNl, 1, iBr, 2); U.conn(is, iLin, 1, iBr, 3);
absI  = U.addAbs(is, 'AbsIbr'); U.conn(is, iBr, 1, absI, 1);

[cSumI, uSumI] = U.addIterState(is, 'SumI', fi, {c0di,1}, '0');
[cMaxI, uMaxI] = U.addIterState(is, 'MaxI', fi, {c0di,1}, '0');
[cIArr, uIArr] = U.addIterState(is, 'IArr', fi, {cZ8i,1}, 'zeros(8,1)');

nSumI = U.addSum(is, 'AddI', '++'); U.conn(is, cSumI, 1, nSumI, 1); U.conn(is, iBr, 1, nSumI, 2); U.conn(is, nSumI, 1, uSumI, 1);
nMaxI = U.addMinMax(is, 'UpdMaxI', 'max', 2); U.conn(is, cMaxI, 1, nMaxI, 1); U.conn(is, absI, 1, nMaxI, 2); U.conn(is, nMaxI, 1, uMaxI, 1);
asI   = U.addAsgn1D(is, 'AsgnI'); U.conn(is, cIArr, 1, asI, 1); U.conn(is, iBr, 1, asI, 2); U.conn(is, fi, 1, asI, 3); U.conn(is, asI, 1, uIArr, 1);

U.conn(is, nSumI, 1, U.addOut(is, 'sum_i', 1), 1);
U.conn(is, asI,   1, U.addOut(is, 'i_arr', 2), 1);
U.conn(is, nMaxI, 1, U.addOut(is, 'max_i', 3), 1);

U.conn(os, oNp, 1, is, 1); U.conn(os, vMid, 1, is, 2); U.conn(os, oOcv, 1, is, 3);
U.conn(os, oR,  1, is, 4); U.conn(os, oKnl, 1, is, 5);

% S(Vbus) is strictly decreasing: if S(Vmid) > I_pack -> need higher Vbus -> Vlo = Vmid
diffI = U.addSum(os, 'KclDiff', '+-'); U.conn(os, is, 1, diffI, 1); U.conn(os, oIpk, 1, diffI, 2);
absR  = U.addAbs(os, 'KclRes'); U.conn(os, diffI, 1, absR, 1);
sGtP  = U.addRel(os, 'S_gt_Ipk', '>'); U.conn(os, diffI, 1, sGtP, 1); U.conn(os, c0dO, 1, sGtP, 2);

newLo = U.addSwitch(os, 'UpdLo', 'u2 ~= 0'); U.conn(os, vMid, 1, newLo, 1); U.conn(os, sGtP, 1, newLo, 2); U.conn(os, curLo, 1, newLo, 3);
newHi = U.addSwitch(os, 'UpdHi', 'u2 ~= 0'); U.conn(os, curHi, 1, newHi, 1); U.conn(os, sGtP, 1, newHi, 2); U.conn(os, vMid, 1, newHi, 3);
U.conn(os, newLo, 1, udLo, 1); U.conn(os, newHi, 1, udHi, 1);

wid   = U.addSum(os, 'Vwid', '+-'); U.conn(os, newHi, 1, wid, 1); U.conn(os, newLo, 1, wid, 2);
gtI   = U.addRel(os, 'GtItol', '>'); U.conn(os, absR, 1, gtI, 1); U.conn(os, cITol, 1, gtI, 2);
gtV   = U.addRel(os, 'GtVtol', '>'); U.conn(os, wid,  1, gtV, 1); U.conn(os, cVTol, 1, gtV, 2);
cont  = U.addLogic(os, 'Cont', 'AND', 2); U.conn(os, gtI, 1, cont, 1); U.conn(os, gtV, 1, cont, 2);
U.conn(os, cont, 1, wi, 1);

U.conn(os, vMid, 1, U.addOut(os, 'v_bus',  1), 1);
U.conn(os, is,   2, U.addOut(os, 'i_arr',  2), 1);
U.conn(os, is,   3, U.addOut(os, 'max_i',  3), 1);
U.conn(os, absR, 1, U.addOut(os, 'kcl_r',  4), 1);
U.conn(os, wi,   1, U.addOut(os, 'iters',  5), 1);

U.conn(m, npC, 1, os, 1); U.conn(m, inIpk, 1, os, 2); U.conn(m, inOcv, 1, os, 3);
U.conn(m, inR, 1, os, 4); U.conn(m, inKnl, 1, os, 5);

U.conn(m, os, 1, U.addOut(m, 'v_bus_v',            1), 1);
U.conn(m, os, 2, U.addOut(m, 'branch_currents_a',  2), 1);
U.conn(m, os, 3, U.addOut(m, 'max_abs_branch_i_a', 3), 1);
U.conn(m, os, 4, U.addOut(m, 'kcl_residual_a',     4), 1);
U.conn(m, os, 5, U.addOut(m, 'outer_iters',        5), 1);

U.saveAndArrange(m, outDir);
close_system(m, 0);
end

%% ========================================================================
%  ITER-15 [Outer While(25) x Inner For(4)]: 4WD KKT Optimal Torque Allocation
%% ========================================================================
function build_iter15(outDir)
U = sl_iter_utils;
m = U.newModel('ITER15_4wd_kkt_allocation', 0.01);

inTot = U.addIn(m, 'total_torque_req', 1, 'double', 1, 0.01);
inAlp = U.addIn(m, 'alpha_quad',       2, 'double', 4, 0.01);
inBet = U.addIn(m, 'beta_lin',         3, 'double', 4, 0.01);
inMin = U.addIn(m, 't_min',            4, 'double', 4, 0.01);
inMax = U.addIn(m, 't_max',            5, 'double', 4, 0.01);

% Pre-clamp total torque to feasible [sum(t_min), sum(t_max)] and compute lambda bounds
sMin  = U.addSum(m, 'SumTmin', '+'); U.conn(m, inMin, 1, sMin, 1);
sMax  = U.addSum(m, 'SumTmax', '+'); U.conn(m, inMax, 1, sMax, 1);
tFeas = U.addClip(m, 'Tfeas', {inTot,1}, {sMin,1}, {sMax,1});

cPad  = U.addConst(m, 'LamPad', '1.0', 'double');
aMin  = U.addProd(m, 'aTmin', '**'); U.conn(m, inAlp, 1, aMin, 1); U.conn(m, inMin, 1, aMin, 2);
lVec0 = U.addSum(m, 'LamLoV', '++'); U.conn(m, aMin, 1, lVec0, 1); U.conn(m, inBet, 1, lVec0, 2);
lMin0 = U.addMinMax(m, 'MinLam', 'min', 1); U.conn(m, lVec0, 1, lMin0, 1);
lamLo = U.addSum(m, 'LamLo0', '+-'); U.conn(m, lMin0, 1, lamLo, 1); U.conn(m, cPad, 1, lamLo, 2);

aMax  = U.addProd(m, 'aTmax', '**'); U.conn(m, inAlp, 1, aMax, 1); U.conn(m, inMax, 1, aMax, 2);
lVec1 = U.addSum(m, 'LamHiV', '++'); U.conn(m, aMax, 1, lVec1, 1); U.conn(m, inBet, 1, lVec1, 2);
lMax0 = U.addMinMax(m, 'MaxLam', 'max', 1); U.conn(m, lVec1, 1, lMax0, 1);
lamHi = U.addSum(m, 'LamHi0', '++'); U.conn(m, lMax0, 1, lamHi, 1); U.conn(m, cPad, 1, lamHi, 2);

% Outer While Iterator (do-while, MaxIters=25, reset) bisecting lambda
[os, wi] = U.addWhileIterSS(m, 'OuterLagrange_WhileIter', 'do-while', 25, 'reset');
oTfe = U.addIn(os, 'Tfeas', 1, 'double', 1);
oLo0 = U.addIn(os, 'LamLo', 2, 'double', 1);
oHi0 = U.addIn(os, 'LamHi', 3, 'double', 1);
oAlp = U.addIn(os, 'Alpha', 4, 'double', 4);
oBet = U.addIn(os, 'Beta',  5, 'double', 4);
oMin = U.addIn(os, 'Tmin',  6, 'double', 4);
oMax = U.addIn(os, 'Tmax',  7, 'double', 4);

c0dO  = U.addConst(os, 'ZeroD', '0',    'double');
cTTol = U.addConst(os, 'T_tol', '0.1',  'double');
cLTol = U.addConst(os, 'L_tol', '1e-4', 'double');

[curLo, udLo] = U.addIterState(os, 'Llo', wi, {oLo0,1}, '-100');
[curHi, udHi] = U.addIterState(os, 'Lhi', wi, {oHi0,1}, '100');
sL    = U.addSum(os, 'SumL', '++'); U.conn(os, curLo, 1, sL, 1); U.conn(os, curHi, 1, sL, 2);
lMid  = U.addGain(os, 'Lmid', '0.5'); U.conn(os, sL, 1, lMid, 1);

% Inner For Iterator (internal 4 wheels, reset per outer lambda trial!)
[is, fi] = U.addForIterSS(os, 'InnerWheelProj_ForIter', 'internal', 4, 'reset');
iLam = U.addIn(is, 'Lam',   1, 'double', 1);
iAlp = U.addIn(is, 'Alpha', 2, 'double', 4);
iBet = U.addIn(is, 'Beta',  3, 'double', 4);
iMin = U.addIn(is, 'Tmin',  4, 'double', 4);
iMax = U.addIn(is, 'Tmax',  5, 'double', 4);

selA = U.addSel1D(is, 'SelA', 4); U.conn(is, iAlp, 1, selA, 1); U.conn(is, fi, 1, selA, 2);
selB = U.addSel1D(is, 'SelB', 4); U.conn(is, iBet, 1, selB, 1); U.conn(is, fi, 1, selB, 2);
selL = U.addSel1D(is, 'SelL', 4); U.conn(is, iMin, 1, selL, 1); U.conn(is, fi, 1, selL, 2);
selU = U.addSel1D(is, 'SelU', 4); U.conn(is, iMax, 1, selU, 1); U.conn(is, fi, 1, selU, 2);

c0di = U.addConst(is, 'ZeroD',  '0', 'double');
cAe  = U.addConst(is, 'AlpEps', '1e-9', 'double');
cZ4i = U.addConst(is, 'Zeros4', 'zeros(4,1)', 'double');

aSf  = U.addMinMax(is, 'Asafe', 'max', 2); U.conn(is, selA, 1, aSf, 1); U.conn(is, cAe, 1, aSf, 2);
numT = U.addSum(is, 'LamMinusB', '+-'); U.conn(is, iLam, 1, numT, 1); U.conn(is, selB, 1, numT, 2);
rawT = U.addProd(is, 'RawT', '*/'); U.conn(is, numT, 1, rawT, 1); U.conn(is, aSf, 1, rawT, 2);
tW   = U.addClip(is, 'Tw', {rawT,1}, {selL,1}, {selU,1});

% Wheel loss = 0.5*alpha*T^2 + beta*T
t2   = U.addProd(is, 'Tsq', '**'); U.conn(is, tW, 1, t2, 1); U.conn(is, tW, 1, t2, 2);
at2  = U.addProd(is, 'aT2', '**'); U.conn(is, selA, 1, at2, 1); U.conn(is, t2, 1, at2, 2);
qLos = U.addGain(is, 'Half', '0.5'); U.conn(is, at2, 1, qLos, 1);
lLos = U.addProd(is, 'bT',  '**'); U.conn(is, selB, 1, lLos, 1); U.conn(is, tW, 1, lLos, 2);
wLos = U.addSum(is, 'Wloss', '++'); U.conn(is, qLos, 1, wLos, 1); U.conn(is, lLos, 1, wLos, 2);

[cSumT, uSumT] = U.addIterState(is, 'SumT', fi, {c0di,1}, '0');
[cSumL, uSumL] = U.addIterState(is, 'SumL', fi, {c0di,1}, '0');
[cTArr, uTArr] = U.addIterState(is, 'TArr', fi, {cZ4i,1}, 'zeros(4,1)');

nSumT = U.addSum(is, 'AddT', '++'); U.conn(is, cSumT, 1, nSumT, 1); U.conn(is, tW,   1, nSumT, 2); U.conn(is, nSumT, 1, uSumT, 1);
nSumL = U.addSum(is, 'AddL', '++'); U.conn(is, cSumL, 1, nSumL, 1); U.conn(is, wLos, 1, nSumL, 2); U.conn(is, nSumL, 1, uSumL, 1);
asT   = U.addAsgn1D(is, 'AsgnT'); U.conn(is, cTArr, 1, asT, 1); U.conn(is, tW, 1, asT, 2); U.conn(is, fi, 1, asT, 3); U.conn(is, asT, 1, uTArr, 1);

U.conn(is, nSumT, 1, U.addOut(is, 'sum_t', 1), 1);
U.conn(is, asT,   1, U.addOut(is, 't_arr', 2), 1);
U.conn(is, nSumL, 1, U.addOut(is, 'loss',  3), 1);

U.conn(os, lMid, 1, is, 1); U.conn(os, oAlp, 1, is, 2); U.conn(os, oBet, 1, is, 3);
U.conn(os, oMin, 1, is, 4); U.conn(os, oMax, 1, is, 5);

% S(lambda) is monotonically non-decreasing: if S(lMid) < Tfeas -> Llo = lMid else Lhi = lMid
diffT = U.addSum(os, 'DiffT', '+-'); U.conn(os, is, 1, diffT, 1); U.conn(os, oTfe, 1, diffT, 2);
absE  = U.addAbs(os, 'AbsE'); U.conn(os, diffT, 1, absE, 1);
isLt  = U.addRel(os, 'S_lt_T', '<'); U.conn(os, diffT, 1, isLt, 1); U.conn(os, c0dO, 1, isLt, 2);

newLo = U.addSwitch(os, 'UpdLo', 'u2 ~= 0'); U.conn(os, lMid, 1, newLo, 1); U.conn(os, isLt, 1, newLo, 2); U.conn(os, curLo, 1, newLo, 3);
newHi = U.addSwitch(os, 'UpdHi', 'u2 ~= 0'); U.conn(os, curHi, 1, newHi, 1); U.conn(os, isLt, 1, newHi, 2); U.conn(os, lMid, 1, newHi, 3);
U.conn(os, newLo, 1, udLo, 1); U.conn(os, newHi, 1, udHi, 1);

wid   = U.addSum(os, 'Lwid', '+-'); U.conn(os, newHi, 1, wid, 1); U.conn(os, newLo, 1, wid, 2);
gtT   = U.addRel(os, 'GtTtol', '>'); U.conn(os, absE, 1, gtT, 1); U.conn(os, cTTol, 1, gtT, 2);
gtL   = U.addRel(os, 'GtLtol', '>'); U.conn(os, wid,  1, gtL, 1); U.conn(os, cLTol, 1, gtL, 2);
cont  = U.addLogic(os, 'Cont', 'AND', 2); U.conn(os, gtT, 1, cont, 1); U.conn(os, gtL, 1, cont, 2);
U.conn(os, cont, 1, wi, 1);

U.conn(os, is,   2, U.addOut(os, 't_opt', 1), 1);
U.conn(os, is,   3, U.addOut(os, 'loss',  2), 1);
U.conn(os, lMid, 1, U.addOut(os, 'lam',   3), 1);
U.conn(os, absE, 1, U.addOut(os, 'err',   4), 1);
U.conn(os, wi,   1, U.addOut(os, 'iters', 5), 1);

U.conn(m, tFeas, 1, os, 1); U.conn(m, lamLo, 1, os, 2); U.conn(m, lamHi, 1, os, 3);
U.conn(m, inAlp, 1, os, 4); U.conn(m, inBet, 1, os, 5); U.conn(m, inMin, 1, os, 6); U.conn(m, inMax, 1, os, 7);

U.conn(m, os, 1, U.addOut(m, 'opt_torques', 1), 1);
U.conn(m, os, 2, U.addOut(m, 'total_loss',  2), 1);
U.conn(m, os, 3, U.addOut(m, 'lambda_star', 3), 1);
U.conn(m, os, 4, U.addOut(m, 'torque_err',  4), 1);
U.conn(m, os, 5, U.addOut(m, 'outer_iters', 5), 1);

U.saveAndArrange(m, outDir);
close_system(m, 0);
end
