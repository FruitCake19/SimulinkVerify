function build_group2_while(outDir)
%BUILD_GROUP2_WHILE Build native Simulink While Iterator Subsystem models ITER-06 ~ ITER-10.
if nargin < 1
    outDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'models');
end
if ~isfolder(outDir), mkdir(outDir); end

build_iter06(outDir);
build_iter07(outDir);
build_iter08(outDir);
build_iter09(outDir);
build_iter10(outDir);
fprintf('Group 2 (ITER-06 ~ ITER-10) built successfully in %s\n', outDir);
end

%% ========================================================================
%  ITER-06: IPMSM MTPA Optimal Current Online Newton-Raphson Solver
%% ========================================================================
function build_iter06(outDir)
U = sl_iter_utils;
m = U.newModel('ITER06_ipmsm_mtpa_newton', 0.001);

inTe = U.addIn(m, 'torque_ref_nm', 1, 'double', 1, 0.001);

cDead = U.addConst(m, 'Deadzone', '0.01', 'double');
absTe = U.addAbs(m, 'AbsTe'); U.conn(m, inTe, 1, absTe, 1);
isAct = U.addRel(m, 'NeedSolve', '>='); U.conn(m, absTe, 1, isAct, 1); U.conn(m, cDead, 1, isAct, 2);

% While Iterator Subsystem (while, MaxIters=20, reset)
[ss, wi] = U.addWhileIterSS(m, 'MTPA_Newton_WhileIter', 'while', 20, 'reset');
sIC = U.addIn(ss, 'IC',     1, 'boolean', 1);
sTe = U.addIn(ss, 'Te_ref', 2, 'double',  1);
U.conn(ss, sIC, 1, wi, 2); % Port 2 = IC

% Params: p=4, psi_f=0.12, dL=-0.0005, 1.5*p = 6.0, 4*dL^2 = 1e-6, psi_f^2 = 0.0144
iq0 = U.addGain(ss, 'InitIq', '1/(1.5*4*0.12)'); U.conn(ss, sTe, 1, iq0, 1);
[curIq, udIq] = U.addIterState(ss, 'Iq', wi, {iq0,1}, '0');

cPsi2  = U.addConst(ss, 'PsiF2', '0.12^2', 'double');
cPsiF  = U.addConst(ss, 'PsiF',  '0.12',   'double');
cHalfP = U.addConst(ss, 'HalfPsiF', '0.06', 'double');
cRTol  = U.addConst(ss, 'ResTol', '0.05', 'double');
cSTol  = U.addConst(ss, 'StepTol', '1e-3', 'double');

iqSq   = U.addProd(ss, 'IqSq', '**'); U.conn(ss, curIq, 1, iqSq, 1); U.conn(ss, curIq, 1, iqSq, 2);
term4  = U.addGain(ss, 'FourDL2', '4*(-0.0005)^2'); U.conn(ss, iqSq, 1, term4, 1);
sArg   = U.addSum(ss, 'S_arg', '++'); U.conn(ss, cPsi2, 1, sArg, 1); U.conn(ss, term4, 1, sArg, 2);
Sblk   = U.addSqrt(ss, 'S_sqrt'); U.conn(ss, sArg, 1, Sblk, 1);

% id = (-psi_f + S) / (2*dL)
numId  = U.addSum(ss, 'NumId', '+-'); U.conn(ss, Sblk, 1, numId, 1); U.conn(ss, cPsiF, 1, numId, 2);
idCur  = U.addGain(ss, 'Inv2dL', '1/(2*(-0.0005))'); U.conn(ss, numId, 1, idCur, 1);

% Te = 6.0 * (psi_f * iq + dL * id * iq)
dL_id  = U.addGain(ss, 'dL_id', '-0.0005'); U.conn(ss, idCur, 1, dL_id, 1);
fluxQ  = U.addSum(ss, 'EffFlux', '++'); U.conn(ss, cPsiF, 1, fluxQ, 1); U.conn(ss, dL_id, 1, fluxQ, 2);
fIq    = U.addProd(ss, 'FluxIq', '**'); U.conn(ss, fluxQ, 1, fIq, 1); U.conn(ss, curIq, 1, fIq, 2);
TeCur  = U.addGain(ss, 'SixP', '6.0'); U.conn(ss, fIq, 1, TeCur, 1);
res    = U.addSum(ss, 'Res', '+-'); U.conn(ss, TeCur, 1, res, 1); U.conn(ss, sTe, 1, res, 2);

% dTe/diq = 6.0 * (0.5*psi_f + (psi_f^2 + 8*dL^2*iq^2) / (2*S))
term8  = U.addGain(ss, 'EightDL2', '8*(-0.0005)^2'); U.conn(ss, iqSq, 1, term8, 1);
numD   = U.addSum(ss, 'NumDeriv', '++'); U.conn(ss, cPsi2, 1, numD, 1); U.conn(ss, term8, 1, numD, 2);
twoS   = U.addGain(ss, 'TwoS', '2.0'); U.conn(ss, Sblk, 1, twoS, 1);
ratioD = U.addProd(ss, 'RatioDeriv', '*/'); U.conn(ss, numD, 1, ratioD, 1); U.conn(ss, twoS, 1, ratioD, 2);
sumD   = U.addSum(ss, 'SumDeriv', '++'); U.conn(ss, cHalfP, 1, sumD, 1); U.conn(ss, ratioD, 1, sumD, 2);
dTe    = U.addGain(ss, 'DerivTe', '6.0'); U.conn(ss, sumD, 1, dTe, 1);

rawStep = U.addProd(ss, 'RawStep', '*/'); U.conn(ss, res, 1, rawStep, 1); U.conn(ss, dTe, 1, rawStep, 2);
clpStep = U.addSat(ss, 'StepClip', -100, 100); U.conn(ss, rawStep, 1, clpStep, 1);
iqRaw   = U.addSum(ss, 'IqRaw', '+-'); U.conn(ss, curIq, 1, iqRaw, 1); U.conn(ss, clpStep, 1, iqRaw, 2);
iqNew   = U.addSat(ss, 'IqClip', -400, 400); U.conn(ss, iqRaw, 1, iqNew, 1);
U.conn(ss, iqNew, 1, udIq, 1);

% Recompute id_new, Te_new, residual_new at iqNew for accurate exit check & output
iqN2   = U.addProd(ss, 'IqNewSq', '**'); U.conn(ss, iqNew, 1, iqN2, 1); U.conn(ss, iqNew, 1, iqN2, 2);
t4N    = U.addGain(ss, 'FourDL2_N', '4*(-0.0005)^2'); U.conn(ss, iqN2, 1, t4N, 1);
sArgN  = U.addSum(ss, 'S_argN', '++'); U.conn(ss, cPsi2, 1, sArgN, 1); U.conn(ss, t4N, 1, sArgN, 2);
SN     = U.addSqrt(ss, 'S_sqrtN'); U.conn(ss, sArgN, 1, SN, 1);
numIdN = U.addSum(ss, 'NumIdN', '+-'); U.conn(ss, SN, 1, numIdN, 1); U.conn(ss, cPsiF, 1, numIdN, 2);
idNew  = U.addGain(ss, 'Inv2dL_N', '1/(2*(-0.0005))'); U.conn(ss, numIdN, 1, idNew, 1);
dLidN  = U.addGain(ss, 'dL_idN', '-0.0005'); U.conn(ss, idNew, 1, dLidN, 1);
flxQN  = U.addSum(ss, 'EffFluxN', '++'); U.conn(ss, cPsiF, 1, flxQN, 1); U.conn(ss, dLidN, 1, flxQN, 2);
fIqN   = U.addProd(ss, 'FluxIqN', '**'); U.conn(ss, flxQN, 1, fIqN, 1); U.conn(ss, iqNew, 1, fIqN, 2);
TeNew  = U.addGain(ss, 'SixPN', '6.0'); U.conn(ss, fIqN, 1, TeNew, 1);
resN   = U.addSum(ss, 'ResN', '+-'); U.conn(ss, TeNew, 1, resN, 1); U.conn(ss, sTe, 1, resN, 2);
absRN  = U.addAbs(ss, 'AbsResN'); U.conn(ss, resN, 1, absRN, 1);

dIq    = U.addSum(ss, 'DeltaIq', '+-'); U.conn(ss, iqNew, 1, dIq, 1); U.conn(ss, curIq, 1, dIq, 2);
absDIq = U.addAbs(ss, 'AbsDeltaIq'); U.conn(ss, dIq, 1, absDIq, 1);

notConvR = U.addRel(ss, 'GtResTol', '>'); U.conn(ss, absRN, 1, notConvR, 1); U.conn(ss, cRTol, 1, notConvR, 2);
notConvS = U.addRel(ss, 'GtStepTol', '>'); U.conn(ss, absDIq, 1, notConvS, 1); U.conn(ss, cSTol, 1, notConvS, 2);
contCond = U.addLogic(ss, 'ContinueCond', 'AND', 2); U.conn(ss, notConvR, 1, contCond, 1); U.conn(ss, notConvS, 1, contCond, 2);
U.conn(ss, contCond, 1, wi, 1); % Port 1 = cond

convFlag = U.addLogic(ss, 'IsConverged', 'NOT'); U.conn(ss, notConvR, 1, convFlag, 1);

U.conn(ss, idNew,    1, U.addOut(ss, 'id',   1), 1);
U.conn(ss, iqNew,    1, U.addOut(ss, 'iq',   2), 1);
U.conn(ss, absRN,    1, U.addOut(ss, 'res',  3), 1);
U.conn(ss, wi,       1, U.addOut(ss, 'iter', 4), 1);
U.conn(ss, convFlag, 1, U.addOut(ss, 'conv', 5), 1);

U.conn(m, isAct, 1, ss, 1); U.conn(m, inTe, 1, ss, 2);

% Current circle limit sqrt(id^2 + iq^2) <= 400
cImax = U.addConst(m, 'Imax', '400.0', 'double');
c1d   = U.addConst(m, 'One_d', '1.0', 'double');
cEps  = U.addConst(m, 'Eps_n', '1e-9', 'double');
id2   = U.addProd(m, 'Id2', '**'); U.conn(m, ss, 1, id2, 1); U.conn(m, ss, 1, id2, 2);
iq2   = U.addProd(m, 'Iq2', '**'); U.conn(m, ss, 2, iq2, 1); U.conn(m, ss, 2, iq2, 2);
iNorm = U.addSqrt(m, 'INorm'); nSum = U.addSum(m, 'NormSum', '++');
U.conn(m, id2, 1, nSum, 1); U.conn(m, iq2, 1, nSum, 2); U.conn(m, nSum, 1, iNorm, 1);
safeN = U.addMinMax(m, 'SafeNorm', 'max', 2); U.conn(m, iNorm, 1, safeN, 1); U.conn(m, cEps, 1, safeN, 2);
ratI  = U.addProd(m, 'ImaxRatio', '*/'); U.conn(m, cImax, 1, ratI, 1); U.conn(m, safeN, 1, ratI, 2);
sclI  = U.addMinMax(m, 'ScaleCircle', 'min', 2); U.conn(m, c1d, 1, sclI, 1); U.conn(m, ratI, 1, sclI, 2);
idLim = U.addProd(m, 'IdLim', '**'); U.conn(m, ss, 1, idLim, 1); U.conn(m, sclI, 1, idLim, 2);
iqLim = U.addProd(m, 'IqLim', '**'); U.conn(m, ss, 2, iqLim, 1); U.conn(m, sclI, 1, iqLim, 2);

% Outer zero-torque guards
c0d = U.addConst(m, 'Zero_d', '0', 'double');
c0i = U.addConst(m, 'Zero_i', '0', 'int32');
cTr = U.addConst(m, 'True_b', 'true', 'boolean');
outs = {
    'id_ref_a',           1, {idLim,1}, {c0d,1};
    'iq_ref_a',           2, {iqLim,1}, {c0d,1};
    'torque_residual_nm', 3, {ss,3},    {c0d,1};
    'iter_used',          4, {ss,4},    {c0i,1};
    'converged',          5, {ss,5},    {cTr,1};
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
%  ITER-07: Fast-Charge Nonlinear Voltage Limit Bisection Search
%% ========================================================================
function build_iter07(outDir)
U = sl_iter_utils;
m = U.newModel('ITER07_bms_fastcharge_bisect', 0.05);

inOcv  = U.addIn(m, 'v_ocv_v',       1, 'double', 1, 0.05);
inR0   = U.addIn(m, 'r0_ohm',        2, 'double', 1, 0.05);
inVpol = U.addIn(m, 'v_pol_v',       3, 'double', 1, 0.05);
inVmax = U.addIn(m, 'v_max_limit_v', 4, 'double', 1, 0.05);
inImax = U.addIn(m, 'i_phys_max_a',  5, 'double', 1, 0.05);

% Fast boundary checks: V(0) = OCV + Vpol; V(Imax) = V(0) + Imax*R0 + 8e-5*Imax^1.5
v0     = U.addSum(m, 'V_at_0', '++'); U.conn(m, inOcv, 1, v0, 1); U.conn(m, inVpol, 1, v0, 2);
imCl   = U.addSat(m, 'Imax_Pos', 0, inf); U.conn(m, inImax, 1, imCl, 1);
iR0    = U.addProd(m, 'Imax_R0', '**'); U.conn(m, imCl, 1, iR0, 1); U.conn(m, inR0, 1, iR0, 2);
sqIm   = U.addSqrt(m, 'SqrtImax'); U.conn(m, imCl, 1, sqIm, 1);
i15m   = U.addProd(m, 'Imax15', '**'); U.conn(m, imCl, 1, i15m, 1); U.conn(m, sqIm, 1, i15m, 2);
vNlM   = U.addGain(m, 'Knl_max', '8e-5'); U.conn(m, i15m, 1, vNlM, 1);
vAtMax = U.addSum(m, 'V_at_Imax', '+++'); U.conn(m, v0, 1, vAtMax, 1); U.conn(m, iR0, 1, vAtMax, 2); U.conn(m, vNlM, 1, vAtMax, 3);

ovAt0   = U.addRel(m, 'OverAt0',   '>='); U.conn(m, v0,     1, ovAt0,   1); U.conn(m, inVmax, 1, ovAt0,   2);
okAtMax = U.addRel(m, 'SafeAtMax', '<='); U.conn(m, vAtMax, 1, okAtMax, 1); U.conn(m, inVmax, 1, okAtMax, 2);
notOv0  = U.addLogic(m, 'NotOv0',   'NOT'); U.conn(m, ovAt0,   1, notOv0,  1);
notOkM  = U.addLogic(m, 'NotSafeM', 'NOT'); U.conn(m, okAtMax, 1, notOkM,  1);
needBis = U.addLogic(m, 'NeedBisect', 'AND', 2); U.conn(m, notOv0, 1, needBis, 1); U.conn(m, notOkM, 1, needBis, 2);

% While Iterator Subsystem (while, MaxIters=25, reset)
[ss, wi] = U.addWhileIterSS(m, 'FastCharge_Bisect_WhileIter', 'while', 25, 'reset');
sIC   = U.addIn(ss, 'IC',   1, 'boolean', 1);
sV0   = U.addIn(ss, 'V0',   2, 'double',  1);
sR0   = U.addIn(ss, 'R0',   3, 'double',  1);
sVmax = U.addIn(ss, 'Vmax', 4, 'double',  1);
sImax = U.addIn(ss, 'Imax', 5, 'double',  1);
U.conn(ss, sIC, 1, wi, 2);

c0d   = U.addConst(ss, 'Zero_d', '0', 'double');
cITol = U.addConst(ss, 'I_tol',  '0.1', 'double');
cVTol = U.addConst(ss, 'V_tol',  '0.001', 'double');

[curLo, udLo] = U.addIterState(ss, 'Ilo', wi, {c0d,1},   '0');
[curHi, udHi] = U.addIterState(ss, 'Ihi', wi, {sImax,1}, '250');

sumLH = U.addSum(ss, 'SumLH', '++'); U.conn(ss, curLo, 1, sumLH, 1); U.conn(ss, curHi, 1, sumLH, 2);
iMid  = U.addGain(ss, 'Half', '0.5'); U.conn(ss, sumLH, 1, iMid, 1);

% V_term(iMid)
mR0   = U.addProd(ss, 'MidR0', '**'); U.conn(ss, iMid, 1, mR0, 1); U.conn(ss, sR0, 1, mR0, 2);
sqM   = U.addSqrt(ss, 'SqrtMid'); U.conn(ss, iMid, 1, sqM, 1);
m15   = U.addProd(ss, 'Mid15', '**'); U.conn(ss, iMid, 1, m15, 1); U.conn(ss, sqM, 1, m15, 2);
vNl   = U.addGain(ss, 'Knl', '8e-5'); U.conn(ss, m15, 1, vNl, 1);
vMid  = U.addSum(ss, 'Vmid', '+++'); U.conn(ss, sV0, 1, vMid, 1); U.conn(ss, mR0, 1, vMid, 2); U.conn(ss, vNl, 1, vMid, 3);

isLe  = U.addRel(ss, 'Vmid_LE_Vmax', '<='); U.conn(ss, vMid, 1, isLe, 1); U.conn(ss, sVmax, 1, isLe, 2);
newLo = U.addSwitch(ss, 'UpdLo', 'u2 ~= 0'); U.conn(ss, iMid, 1, newLo, 1); U.conn(ss, isLe, 1, newLo, 2); U.conn(ss, curLo, 1, newLo, 3);
newHi = U.addSwitch(ss, 'UpdHi', 'u2 ~= 0'); U.conn(ss, curHi, 1, newHi, 1); U.conn(ss, isLe, 1, newHi, 2); U.conn(ss, iMid, 1, newHi, 3);
U.conn(ss, newLo, 1, udLo, 1); U.conn(ss, newHi, 1, udHi, 1);

% Compute V(newLo) for conservative output
loR0  = U.addProd(ss, 'LoR0', '**'); U.conn(ss, newLo, 1, loR0, 1); U.conn(ss, sR0, 1, loR0, 2);
sqLo  = U.addSqrt(ss, 'SqrtLo'); U.conn(ss, newLo, 1, sqLo, 1);
lo15  = U.addProd(ss, 'Lo15', '**'); U.conn(ss, newLo, 1, lo15, 1); U.conn(ss, sqLo, 1, lo15, 2);
vNlLo = U.addGain(ss, 'KnlLo', '8e-5'); U.conn(ss, lo15, 1, vNlLo, 1);
vLo   = U.addSum(ss, 'V_at_Lo', '+++'); U.conn(ss, sV0, 1, vLo, 1); U.conn(ss, loR0, 1, vLo, 2); U.conn(ss, vNlLo, 1, vLo, 3);

% Stopping condition: (hi - lo > 0.1) AND (|vLo - Vmax| > 0.001)
width = U.addSum(ss, 'Width', '+-'); U.conn(ss, newHi, 1, width, 1); U.conn(ss, newLo, 1, width, 2);
vErr  = U.addSum(ss, 'Verr',  '+-'); U.conn(ss, vLo,   1, vErr,  1); U.conn(ss, sVmax, 1, vErr,  2);
absVE = U.addAbs(ss, 'AbsVerr'); U.conn(ss, vErr, 1, absVE, 1);

gtI   = U.addRel(ss, 'GtItol', '>'); U.conn(ss, width, 1, gtI, 1); U.conn(ss, cITol, 1, gtI, 2);
gtV   = U.addRel(ss, 'GtVtol', '>'); U.conn(ss, absVE, 1, gtV, 1); U.conn(ss, cVTol, 1, gtV, 2);
cont  = U.addLogic(ss, 'Cont', 'AND', 2); U.conn(ss, gtI, 1, cont, 1); U.conn(ss, gtV, 1, cont, 2);
U.conn(ss, cont, 1, wi, 1);
conv  = U.addLogic(ss, 'Conv', 'NOT'); U.conn(ss, cont, 1, conv, 1);

U.conn(ss, newLo, 1, U.addOut(ss, 'i_lim', 1), 1);
U.conn(ss, vLo,   1, U.addOut(ss, 'v_lim', 2), 1);
U.conn(ss, wi,    1, U.addOut(ss, 'iters', 3), 1);
U.conn(ss, conv,  1, U.addOut(ss, 'conv',  4), 1);

U.conn(m, needBis, 1, ss, 1); U.conn(m, v0, 1, ss, 2); U.conn(m, inR0, 1, ss, 3);
U.conn(m, inVmax,  1, ss, 4); U.conn(m, imCl, 1, ss, 5);

% Outer boundary muxing
c0dm = U.addConst(m, 'Zero_d', '0', 'double');
c0im = U.addConst(m, 'Zero_i', '0', 'int32');
cTrm = U.addConst(m, 'True_b', 'true', 'boolean');

iFast = U.addSwitch(m, 'FastI', 'u2 ~= 0'); U.conn(m, c0dm, 1, iFast, 1); U.conn(m, ovAt0, 1, iFast, 2); U.conn(m, imCl, 1, iFast, 3);
vFast = U.addSwitch(m, 'FastV', 'u2 ~= 0'); U.conn(m, v0,   1, vFast, 1); U.conn(m, ovAt0, 1, vFast, 2); U.conn(m, vAtMax, 1, vFast, 3);

swI   = U.addSwitch(m, 'OutI',    'u2 ~= 0'); U.conn(m, ss, 1, swI, 1);   U.conn(m, needBis, 1, swI, 2);   U.conn(m, iFast, 1, swI, 3);
swV   = U.addSwitch(m, 'OutV',    'u2 ~= 0'); U.conn(m, ss, 2, swV, 1);   U.conn(m, needBis, 1, swV, 2);   U.conn(m, vFast, 1, swV, 3);
swIt  = U.addSwitch(m, 'OutIter', 'u2 ~= 0'); U.conn(m, ss, 3, swIt, 1);  U.conn(m, needBis, 1, swIt, 2);  U.conn(m, c0im,  1, swIt, 3);
swCv  = U.addSwitch(m, 'OutConv', 'u2 ~= 0'); U.conn(m, ss, 4, swCv, 1);  U.conn(m, needBis, 1, swCv, 2);  U.conn(m, cTrm,  1, swCv, 3);

U.conn(m, swI,  1, U.addOut(m, 'i_chg_limit_a', 1), 1);
U.conn(m, swV,  1, U.addOut(m, 'pred_v_term_v', 2), 1);
U.conn(m, swIt, 1, U.addOut(m, 'iter_count',    3), 1);
U.conn(m, swCv, 1, U.addOut(m, 'converged',     4), 1);

U.saveAndArrange(m, outDir);
close_system(m, 0);
end

%% ========================================================================
%  ITER-08: Pacejka Magic Formula Tire Slip Ratio Online Inversion
%% ========================================================================
function build_iter08(outDir)
U = sl_iter_utils;
m = U.newModel('ITER08_pacejka_slip_inv', 0.01);

inFx = U.addIn(m, 'fx_des_n', 1, 'double', 1, 0.01);
inFz = U.addIn(m, 'fz_n',     2, 'double', 1, 0.01);
inMu = U.addIn(m, 'mu',       3, 'double', 1, 0.01);

fzCl = U.addSat(m, 'Fz_Clip', 100, inf); U.conn(m, inFz, 1, fzCl, 1);
muCl = U.addSat(m, 'Mu_Clip', 0.1, 1.2); U.conn(m, inMu, 1, muCl, 1);
muFz = U.addProd(m, 'MuFz', '**'); U.conn(m, muCl, 1, muFz, 1); U.conn(m, fzCl, 1, muFz, 2);

% Peak factor at kappa_peak=0.15: sin(1.65*atan(1.5 - 0.1*(1.5 - atan(1.5))))
fPeak = U.addGain(m, 'PeakScale', 'sin(1.65*atan(10*0.15 - 0.1*(10*0.15 - atan(10*0.15))))');
U.conn(m, muFz, 1, fPeak, 1);
negPk = U.addGain(m, 'NegPeak', '-1'); U.conn(m, fPeak, 1, negPk, 1);
fTgt  = U.addClip(m, 'FxTarget', {inFx,1}, {negPk,1}, {fPeak,1});
sgnF  = U.addSign(m, 'SignFx'); U.conn(m, fTgt, 1, sgnF, 1);
absF  = U.addAbs(m,  'AbsFx');  U.conn(m, fTgt, 1, absF, 1);

% While Iterator Subsystem (do-while, MaxIters=15, reset)
[ss, wi] = U.addWhileIterSS(m, 'Pacejka_Invert_WhileIter', 'do-while', 15, 'reset');
sMuFz = U.addIn(ss, 'MuFz', 1, 'double', 1);
sFabs = U.addIn(ss, 'Fabs', 2, 'double', 1);

c0d    = U.addConst(ss, 'Zero_d', '0', 'double');
cKpk   = U.addConst(ss, 'Kpeak',  '0.15', 'double');
cFTol  = U.addConst(ss, 'F_tol',  '5.0', 'double');
cKTol  = U.addConst(ss, 'K_tol',  '1e-4', 'double');

[curLo, udLo] = U.addIterState(ss, 'Klo', wi, {c0d,1},  '0');
[curHi, udHi] = U.addIterState(ss, 'Khi', wi, {cKpk,1}, '0.15');

% Check exact boundary on iter 1 (if Fabs >= Fpeak-1e-6 -> 0.15, Fabs <= 1e-6 -> 0), else bisect
sumK = U.addSum(ss, 'SumK', '++'); U.conn(ss, curLo, 1, sumK, 1); U.conn(ss, curHi, 1, sumK, 2);
kMid = U.addGain(ss, 'Half', '0.5'); U.conn(ss, sumK, 1, kMid, 1);

% Pacejka forward: Fx(k) = MuFz * sin(1.65 * atan(10*k - 0.1*(10*k - atan(10*k))))
bk    = U.addGain(ss, 'Bk', '10.0'); U.conn(ss, kMid, 1, bk, 1);
atBk  = U.addTrig(ss, 'AtanBk', 'atan'); U.conn(ss, bk, 1, atBk, 1);
diffE = U.addSum(ss, 'BkMinusAtan', '+-'); U.conn(ss, bk, 1, diffE, 1); U.conn(ss, atBk, 1, diffE, 2);
eTerm = U.addGain(ss, 'E_gain', '0.10'); U.conn(ss, diffE, 1, eTerm, 1);
inAt  = U.addSum(ss, 'InnerAtan', '+-'); U.conn(ss, bk, 1, inAt, 1); U.conn(ss, eTerm, 1, inAt, 2);
atIn  = U.addTrig(ss, 'AtanOuter', 'atan'); U.conn(ss, inAt, 1, atIn, 1);
cAt   = U.addGain(ss, 'C_gain', '1.65'); U.conn(ss, atIn, 1, cAt, 1);
sinC  = U.addTrig(ss, 'SinC', 'sin'); U.conn(ss, cAt, 1, sinC, 1);
fxMid = U.addProd(ss, 'FxMid', '**'); U.conn(ss, sMuFz, 1, fxMid, 1); U.conn(ss, sinC, 1, fxMid, 2);

isLe  = U.addRel(ss, 'Fx_LE_Tgt', '<='); U.conn(ss, fxMid, 1, isLe, 1); U.conn(ss, sFabs, 1, isLe, 2);
newLo = U.addSwitch(ss, 'UpdLo', 'u2 ~= 0'); U.conn(ss, kMid, 1, newLo, 1); U.conn(ss, isLe, 1, newLo, 2); U.conn(ss, curLo, 1, newLo, 3);
newHi = U.addSwitch(ss, 'UpdHi', 'u2 ~= 0'); U.conn(ss, curHi, 1, newHi, 1); U.conn(ss, isLe, 1, newHi, 2); U.conn(ss, kMid, 1, newHi, 3);
U.conn(ss, newLo, 1, udLo, 1); U.conn(ss, newHi, 1, udHi, 1);

fErr  = U.addSum(ss, 'Ferr', '+-'); U.conn(ss, fxMid, 1, fErr, 1); U.conn(ss, sFabs, 1, fErr, 2);
absE  = U.addAbs(ss, 'AbsErr'); U.conn(ss, fErr, 1, absE, 1);
wid   = U.addSum(ss, 'Width', '+-'); U.conn(ss, newHi, 1, wid, 1); U.conn(ss, newLo, 1, wid, 2);

gtF   = U.addRel(ss, 'GtFtol', '>'); U.conn(ss, absE, 1, gtF, 1); U.conn(ss, cFTol, 1, gtF, 2);
gtK   = U.addRel(ss, 'GtKtol', '>'); U.conn(ss, wid,  1, gtK, 1); U.conn(ss, cKTol, 1, gtK, 2);
cont  = U.addLogic(ss, 'Cont', 'AND', 2); U.conn(ss, gtF, 1, cont, 1); U.conn(ss, gtK, 1, cont, 2);
U.conn(ss, cont, 1, wi, 1);

U.conn(ss, kMid,  1, U.addOut(ss, 'k_abs', 1), 1);
U.conn(ss, fxMid, 1, U.addOut(ss, 'f_abs', 2), 1);
U.conn(ss, absE,  1, U.addOut(ss, 'f_err', 3), 1);
U.conn(ss, wi,    1, U.addOut(ss, 'iters', 4), 1);

U.conn(m, muFz, 1, ss, 1); U.conn(m, absF, 1, ss, 2);

% Snap exact peak when saturated (|Fx_des| >= F_peak)
cKpkM = U.addConst(m, 'Kpeak_m', '0.15', 'double');
c0dm  = U.addConst(m, 'Zero_d',  '0',    'double');
absIn = U.addAbs(m, 'AbsIn'); U.conn(m, inFx, 1, absIn, 1);
isSat = U.addRel(m, 'IsSat', '>='); U.conn(m, absIn, 1, isSat, 1); U.conn(m, fPeak, 1, isSat, 2);
kAbsF = U.addSwitch(m, 'KabsFinal', 'u2 ~= 0'); U.conn(m, cKpkM, 1, kAbsF, 1); U.conn(m, isSat, 1, kAbsF, 2); U.conn(m, ss, 1, kAbsF, 3);
fAbsF = U.addSwitch(m, 'FabsFinal', 'u2 ~= 0'); U.conn(m, fPeak, 1, fAbsF, 1); U.conn(m, isSat, 1, fAbsF, 2); U.conn(m, ss, 2, fAbsF, 3);
errF  = U.addSwitch(m, 'ErrFinal',  'u2 ~= 0'); U.conn(m, c0dm,  1, errF,  1); U.conn(m, isSat, 1, errF,  2); U.conn(m, ss, 3, errF,  3);

kOut  = U.addProd(m, 'ApplySignK', '**'); U.conn(m, sgnF, 1, kOut, 1); U.conn(m, kAbsF, 1, kOut, 2);
fOut  = U.addProd(m, 'ApplySignF', '**'); U.conn(m, sgnF, 1, fOut, 1); U.conn(m, fAbsF, 1, fOut, 2);

U.conn(m, kOut, 1, U.addOut(m, 'kappa_ref',    1), 1);
U.conn(m, fOut, 1, U.addOut(m, 'fx_achieved_n',2), 1);
U.conn(m, errF, 1, U.addOut(m, 'force_err_n',  3), 1);
U.conn(m, ss,   4, U.addOut(m, 'iter_used',    4), 1);

U.saveAndArrange(m, outDir);
close_system(m, 0);
end

%% ========================================================================
%  ITER-09: AEB Variable-Drag & Brake-Ramp Stopping Distance Predictor
%% ========================================================================
function build_iter09(outDir)
U = sl_iter_utils;
m = U.newModel('ITER09_aeb_stop_distance', 0.02);

inV0  = U.addIn(m, 'v0_mps',          1, 'double', 1, 0.02);
inA   = U.addIn(m, 'a_brake_cmd',     2, 'double', 1, 0.02);
inDly = U.addIn(m, 'brake_delay_s',   3, 'double', 1, 0.02);
inJrk = U.addIn(m, 'brake_jerk_mps3', 4, 'double', 1, 0.02);
inGr  = U.addIn(m, 'road_grade_rad',  5, 'double', 1, 0.02);

cVst  = U.addConst(m, 'Vstop', '0.05', 'double');
isMov = U.addRel(m, 'IsMoving', '>'); U.conn(m, inV0, 1, isMov, 1); U.conn(m, cVst, 1, isMov, 2);

% Precompute constant grade+roll decel = 9.81*(0.012*cos(gr) + sin(gr))
cosG  = U.addTrig(m, 'CosG', 'cos'); U.conn(m, inGr, 1, cosG, 1);
sinG  = U.addTrig(m, 'SinG', 'sin'); U.conn(m, inGr, 1, sinG, 1);
rTerm = U.addGain(m, 'RollK', '0.012'); U.conn(m, cosG, 1, rTerm, 1);
gSum  = U.addSum(m, 'GradeRoll', '++'); U.conn(m, rTerm, 1, gSum, 1); U.conn(m, sinG, 1, gSum, 2);
aGrd  = U.addGain(m, 'Grav', '9.81'); U.conn(m, gSum, 1, aGrd, 1);

% While Iterator Subsystem (while, MaxIters=300, reset)
[ss, wi] = U.addWhileIterSS(m, 'AEB_StepRollout_WhileIter', 'while', 300, 'reset');
sIC  = U.addIn(ss, 'IC',     1, 'boolean', 1);
sV0  = U.addIn(ss, 'v0',     2, 'double',  1);
sA   = U.addIn(ss, 'a_cmd',  3, 'double',  1);
sDly = U.addIn(ss, 'delay',  4, 'double',  1);
sJrk = U.addIn(ss, 'jerk',   5, 'double',  1);
sAgr = U.addIn(ss, 'a_grd',  6, 'double',  1);
U.conn(ss, sIC, 1, wi, 2);

c0d   = U.addConst(ss, 'Zero_d', '0', 'double');
cDt   = U.addConst(ss, 'Dt',     '0.05', 'double');
cHalf = U.addConst(ss, 'HalfDt', '0.025', 'double');
cEps  = U.addConst(ss, 'EpsA',   '1e-3', 'double');
cVstS = U.addConst(ss, 'VstopS', '0.05', 'double');

[curV, udV] = U.addIterState(ss, 'V', wi, {sV0,1}, '0');
[curS, udS] = U.addIterState(ss, 'S', wi, {c0d,1}, '0');
[curT, udT] = U.addIterState(ss, 'T', wi, {c0d,1}, '0');

tMid  = U.addSum(ss, 'Tmid', '++'); U.conn(ss, curT, 1, tMid, 1); U.conn(ss, cHalf, 1, tMid, 2);
tEff  = U.addSum(ss, 'Teff', '+-'); U.conn(ss, tMid, 1, tEff, 1); U.conn(ss, sDly, 1, tEff, 2);
tPos  = U.addMinMax(ss, 'Tpos', 'max', 2); U.conn(ss, tEff, 1, tPos, 1); U.conn(ss, c0d, 1, tPos, 2);
aRamp = U.addProd(ss, 'Aramp', '**'); U.conn(ss, sJrk, 1, aRamp, 1); U.conn(ss, tPos, 1, aRamp, 2);
aAct  = U.addMinMax(ss, 'Aact', 'min', 2); U.conn(ss, aRamp, 1, aAct, 1); U.conn(ss, sA, 1, aAct, 2);

vSq   = U.addProd(ss, 'Vsq', '**'); U.conn(ss, curV, 1, vSq, 1); U.conn(ss, curV, 1, vSq, 2);
aAero = U.addGain(ss, 'AeroOverM', '0.42/1800'); U.conn(ss, vSq, 1, aAero, 1);
aTot  = U.addSum(ss, 'Atot', '+++'); U.conn(ss, aAct, 1, aTot, 1); U.conn(ss, aAero, 1, aTot, 2); U.conn(ss, sAgr, 1, aTot, 3);

dv    = U.addProd(ss, 'dV', '**'); U.conn(ss, aTot, 1, dv, 1); U.conn(ss, cDt, 1, dv, 2);
vRaw  = U.addSum(ss, 'Vraw', '+-'); U.conn(ss, curV, 1, vRaw, 1); U.conn(ss, dv, 1, vRaw, 2);
stopNow = U.addRel(ss, 'StopThisStep', '<='); U.conn(ss, vRaw, 1, stopNow, 1); U.conn(ss, c0d, 1, stopNow, 2);

% Exact final-step truncation
aSafe = U.addMinMax(ss, 'Asafe', 'max', 2); U.conn(ss, aTot, 1, aSafe, 1); U.conn(ss, cEps, 1, aSafe, 2);
dtEff = U.addProd(ss, 'DtEff', '*/'); U.conn(ss, curV, 1, dtEff, 1); U.conn(ss, aSafe, 1, dtEff, 2);
dtUse = U.addSwitch(ss, 'DtUse', 'u2 ~= 0'); U.conn(ss, dtEff, 1, dtUse, 1); U.conn(ss, stopNow, 1, dtUse, 2); U.conn(ss, cDt, 1, dtUse, 3);
vNew  = U.addSwitch(ss, 'Vnew',  'u2 ~= 0'); U.conn(ss, c0d,   1, vNew,  1); U.conn(ss, stopNow, 1, vNew,  2); U.conn(ss, vRaw, 1, vNew, 3);

vSum  = U.addSum(ss, 'Vsum', '++'); U.conn(ss, curV, 1, vSum, 1); U.conn(ss, vNew, 1, vSum, 2);
vAvg  = U.addGain(ss, 'HalfV', '0.5'); U.conn(ss, vSum, 1, vAvg, 1);
dS    = U.addProd(ss, 'dS', '**'); U.conn(ss, vAvg, 1, dS, 1); U.conn(ss, dtUse, 1, dS, 2);

sNew  = U.addSum(ss, 'Snew', '++'); U.conn(ss, curS, 1, sNew, 1); U.conn(ss, dS, 1, sNew, 2);
tNew  = U.addSum(ss, 'Tnew', '++'); U.conn(ss, curT, 1, tNew, 1); U.conn(ss, dtUse, 1, tNew, 2);

U.conn(ss, vNew, 1, udV, 1); U.conn(ss, sNew, 1, udS, 1); U.conn(ss, tNew, 1, udT, 1);

stillM = U.addRel(ss, 'StillMoving', '>'); U.conn(ss, vNew, 1, stillM, 1); U.conn(ss, cVstS, 1, stillM, 2);
U.conn(ss, stillM, 1, wi, 1);
fStop  = U.addLogic(ss, 'FullyStopped', 'NOT'); U.conn(ss, stillM, 1, fStop, 1);

U.conn(ss, sNew,  1, U.addOut(ss, 'stop_s', 1), 1);
U.conn(ss, tNew,  1, U.addOut(ss, 'stop_t', 2), 1);
U.conn(ss, wi,    1, U.addOut(ss, 'steps',  3), 1);
U.conn(ss, fStop, 1, U.addOut(ss, 'done',   4), 1);

U.conn(m, isMov, 1, ss, 1); U.conn(m, inV0, 1, ss, 2); U.conn(m, inA, 1, ss, 3);
U.conn(m, inDly, 1, ss, 4); U.conn(m, inJrk, 1, ss, 5); U.conn(m, aGrd, 1, ss, 6);

c0dm = U.addConst(m, 'Zero_d', '0', 'double');
c0im = U.addConst(m, 'Zero_i', '0', 'int32');
cTrm = U.addConst(m, 'True_b', 'true', 'boolean');
outs = {
    'stop_distance_m', 1, {ss,1}, {c0dm,1};
    'stop_time_s',     2, {ss,2}, {c0dm,1};
    'steps_taken',     3, {ss,3}, {c0im,1};
    'fully_stopped',   4, {ss,4}, {cTrm,1};
};
for k = 1:size(outs,1)
    sw = U.addSwitch(m, ['Guard_' outs{k,1}], 'u2 ~= 0');
    U.connSpec(m, outs{k,3}, sw, 1); U.conn(m, isMov, 1, sw, 2); U.connSpec(m, outs{k,4}, sw, 3);
    U.conn(m, sw, 1, U.addOut(m, outs{k,1}, outs{k,2}), 1);
end

U.saveAndArrange(m, outDir);
close_system(m, 0);
end

%% ========================================================================
%  ITER-10: EV Liquid Cooling Circuit Nonlinear Flow-Pressure Balance
%% ========================================================================
function build_iter10(outDir)
U = sl_iter_utils;
m = U.newModel('ITER10_coolant_flow_balance', 0.1);

inRpm  = U.addIn(m, 'pump_speed_rpm', 1, 'double', 1, 0.1);
inTc   = U.addIn(m, 'coolant_temp_c', 2, 'double', 1, 0.1);
inPhi  = U.addIn(m, 'valve_opening',  3, 'double', 1, 0.1);

cRmin  = U.addConst(m, 'RpmMin', '10.0', 'double');
isOn   = U.addRel(m, 'PumpOn', '>'); U.conn(m, inRpm, 1, isOn, 1); U.conn(m, cRmin, 1, isOn, 2);

% Precompute w_tilde = rpm/3000, nu_rel = exp(-0.025*(Tc-20)), k_val = 2500/phi^2
wTil   = U.addGain(m, 'Wtilde', '1/3000'); U.conn(m, inRpm, 1, wTil, 1);
c20    = U.addConst(m, 'Tref', '20.0', 'double');
dT     = U.addSum(m, 'TcMinus20', '+-'); U.conn(m, inTc, 1, dT, 1); U.conn(m, c20, 1, dT, 2);
argNu  = U.addGain(m, 'NuSlope', '-0.025'); U.conn(m, dT, 1, argNu, 1);
nuRel  = U.addMath(m, 'ExpNu', 'exp'); U.conn(m, argNu, 1, nuRel, 1);
phiCl  = U.addSat(m, 'PhiClip', 0.1, 1.0); U.conn(m, inPhi, 1, phiCl, 1);
phi2   = U.addProd(m, 'PhiSq', '**'); U.conn(m, phiCl, 1, phi2, 1); U.conn(m, phiCl, 1, phi2, 2);
c2500  = U.addConst(m, 'KvalBase', '2500.0', 'double');
kVal   = U.addProd(m, 'Kval', '*/'); U.conn(m, c2500, 1, kVal, 1); U.conn(m, phi2, 1, kVal, 2);

% While Iterator Subsystem (while, MaxIters=30, reset)
[ss, wi] = U.addWhileIterSS(m, 'FlowBalance_Bisect_WhileIter', 'while', 30, 'reset');
sIC   = U.addIn(ss, 'IC',   1, 'boolean', 1);
sW    = U.addIn(ss, 'w',    2, 'double',  1);
sNu   = U.addIn(ss, 'nu',   3, 'double',  1);
sKval = U.addIn(ss, 'kval', 4, 'double',  1);
U.conn(ss, sIC, 1, wi, 2);

c0d   = U.addConst(ss, 'Zero_d', '0', 'double');
c18   = U.addConst(ss, 'Exp18',  '1.8', 'double');
cPTol = U.addConst(ss, 'P_tol',  '50.0', 'double');
cQTol = U.addConst(ss, 'Q_tol',  '1e-4', 'double');

qMax  = U.addGain(ss, 'Qmax', '5.0'); U.conn(ss, sW, 1, qMax, 1);
[curLo, udLo] = U.addIterState(ss, 'Qlo', wi, {c0d,1},  '0');
[curHi, udHi] = U.addIterState(ss, 'Qhi', wi, {qMax,1}, '5.0');

sumQ  = U.addSum(ss, 'SumQ', '++'); U.conn(ss, curLo, 1, sumQ, 1); U.conn(ss, curHi, 1, sumQ, 2);
qMid  = U.addGain(ss, 'Half', '0.5'); U.conn(ss, sumQ, 1, qMid, 1);
qSq   = U.addProd(ss, 'Qsq', '**'); U.conn(ss, qMid, 1, qSq, 1); U.conn(ss, qMid, 1, qSq, 2);

% dP_pump = 80000*w^2 - 4000*w*Q - 3500*Q^2
wSq   = U.addProd(ss, 'Wsq', '**'); U.conn(ss, sW, 1, wSq, 1); U.conn(ss, sW, 1, wSq, 2);
p0    = U.addGain(ss, 'P0', '80000'); U.conn(ss, wSq, 1, p0, 1);
wQ    = U.addProd(ss, 'wQ', '**'); U.conn(ss, sW, 1, wQ, 1); U.conn(ss, qMid, 1, wQ, 2);
p1    = U.addGain(ss, 'P1', '4000'); U.conn(ss, wQ, 1, p1, 1);
p2    = U.addGain(ss, 'P2', '3500'); U.conn(ss, qSq, 1, p2, 1);
dpPmp = U.addSum(ss, 'dP_pump', '+--'); U.conn(ss, p0, 1, dpPmp, 1); U.conn(ss, p1, 1, dpPmp, 2); U.conn(ss, p2, 1, dpPmp, 3);

% dP_sys = 12000*nu*Q + 9000*Q^2 + kVal*Q^1.8
nuQ   = U.addProd(ss, 'NuQ', '**'); U.conn(ss, sNu, 1, nuQ, 1); U.conn(ss, qMid, 1, nuQ, 2);
s1    = U.addGain(ss, 'S1', '12000'); U.conn(ss, nuQ, 1, s1, 1);
s2    = U.addGain(ss, 'S2', '9000');  U.conn(ss, qSq, 1, s2, 1);
q18   = U.addMath(ss, 'Qpow18', 'pow'); U.conn(ss, qMid, 1, q18, 1); U.conn(ss, c18, 1, q18, 2);
s3    = U.addProd(ss, 'S3', '**'); U.conn(ss, sKval, 1, s3, 1); U.conn(ss, q18, 1, s3, 2);
dpSys = U.addSum(ss, 'dP_sys', '+++'); U.conn(ss, s1, 1, dpSys, 1); U.conn(ss, s2, 1, dpSys, 2); U.conn(ss, s3, 1, dpSys, 3);

gVal  = U.addSum(ss, 'G_imb', '+-'); U.conn(ss, dpPmp, 1, gVal, 1); U.conn(ss, dpSys, 1, gVal, 2);
absG  = U.addAbs(ss, 'AbsG'); U.conn(ss, gVal, 1, absG, 1);

% g(Q) strictly decreasing: if g > 0 -> Q_lo = Q_mid else Q_hi = Q_mid
gPos  = U.addRel(ss, 'G_Pos', '>'); U.conn(ss, gVal, 1, gPos, 1); U.conn(ss, c0d, 1, gPos, 2);
newLo = U.addSwitch(ss, 'UpdLo', 'u2 ~= 0'); U.conn(ss, qMid, 1, newLo, 1); U.conn(ss, gPos, 1, newLo, 2); U.conn(ss, curLo, 1, newLo, 3);
newHi = U.addSwitch(ss, 'UpdHi', 'u2 ~= 0'); U.conn(ss, curHi, 1, newHi, 1); U.conn(ss, gPos, 1, newHi, 2); U.conn(ss, qMid, 1, newHi, 3);
U.conn(ss, newLo, 1, udLo, 1); U.conn(ss, newHi, 1, udHi, 1);

wid   = U.addSum(ss, 'Qwid', '+-'); U.conn(ss, newHi, 1, wid, 1); U.conn(ss, newLo, 1, wid, 2);
gtP   = U.addRel(ss, 'GtPtol', '>'); U.conn(ss, absG, 1, gtP, 1); U.conn(ss, cPTol, 1, gtP, 2);
gtQ   = U.addRel(ss, 'GtQtol', '>'); U.conn(ss, wid,  1, gtQ, 1); U.conn(ss, cQTol, 1, gtQ, 2);
cont  = U.addLogic(ss, 'Cont', 'AND', 2); U.conn(ss, gtP, 1, cont, 1); U.conn(ss, gtQ, 1, cont, 2);
U.conn(ss, cont, 1, wi, 1);
conv  = U.addLogic(ss, 'Conv', 'NOT'); U.conn(ss, cont, 1, conv, 1);

U.conn(ss, qMid,  1, U.addOut(ss, 'Q',    1), 1);
U.conn(ss, dpSys, 1, U.addOut(ss, 'dP',   2), 1);
U.conn(ss, absG,  1, U.addOut(ss, 'res',  3), 1);
U.conn(ss, wi,    1, U.addOut(ss, 'iter', 4), 1);
U.conn(ss, conv,  1, U.addOut(ss, 'conv', 5), 1);

U.conn(m, isOn, 1, ss, 1); U.conn(m, wTil, 1, ss, 2); U.conn(m, nuRel, 1, ss, 3); U.conn(m, kVal, 1, ss, 4);

c0dm = U.addConst(m, 'Zero_d', '0', 'double');
c0im = U.addConst(m, 'Zero_i', '0', 'int32');
cTrm = U.addConst(m, 'True_b', 'true', 'boolean');
outs = {
    'flow_rate_lps',   1, {ss,1}, {c0dm,1};
    'pressure_drop_pa',2, {ss,2}, {c0dm,1};
    'residual_pa',     3, {ss,3}, {c0dm,1};
    'iter_used',       4, {ss,4}, {c0im,1};
    'converged',       5, {ss,5}, {cTrm,1};
};
for k = 1:size(outs,1)
    sw = U.addSwitch(m, ['Guard_' outs{k,1}], 'u2 ~= 0');
    U.connSpec(m, outs{k,3}, sw, 1); U.conn(m, isOn, 1, sw, 2); U.connSpec(m, outs{k,4}, sw, 3);
    U.conn(m, sw, 1, U.addOut(m, outs{k,1}, outs{k,2}), 1);
end

U.saveAndArrange(m, outDir);
close_system(m, 0);
end
