function report = build_and_verify_all()
%BUILD_AND_VERIFY_ALL Build all 15 Simulink iterator reference models and
%   verify every acceptance test case defined in prompts/ITER-01.md ~ ITER-15.md.

scriptDir = fileparts(mfilename('fullpath'));
exDir     = fileparts(scriptDir);
modelDir  = fullfile(exDir, 'models');
addpath(scriptDir, '-begin');

fprintf('=== Step 1: Building all 15 Simulink models ===\n');
build_group1_for(modelDir);
build_group2_while(modelDir);
build_group3_nested(modelDir);

fprintf('\n=== Step 2: Simulating & verifying all 15 models ===\n');
addpath(modelDir, '-begin');
results = struct();
passed = 0;
failed = 0;

tests = {
    'ITER01_bms_balancing',       @test_iter01;
    'ITER02_radar_cipv_ttc',      @test_iter02;
    'ITER03_4wd_waterfilling',    @test_iter03;
    'ITER04_imu_adaptive_fir',    @test_iter04;
    'ITER05_eco_acc_rollout',     @test_iter05;
    'ITER06_ipmsm_mtpa_newton',   @test_iter06;
    'ITER07_bms_fastcharge_bisect', @test_iter07;
    'ITER08_pacejka_slip_inv',    @test_iter08;
    'ITER09_aeb_stop_distance',   @test_iter09;
    'ITER10_coolant_flow_balance',@test_iter10;
    'ITER11_4wd_slip_inversion',  @test_iter11;
    'ITER12_bms_pack_bottleneck', @test_iter12;
    'ITER13_aeb_multi_trajectory',@test_iter13;
    'ITER14_parallel_cell_sharing',@test_iter14;
    'ITER15_4wd_kkt_allocation',  @test_iter15;
};

for k = 1:size(tests, 1)
    mName = tests{k, 1};
    fn    = tests{k, 2};
    try
        r = fn(modelDir);
        r.pass = true;
        r.error = '';
        passed = passed + 1;
        fprintf('[PASS %2d/15] %-30s | %s\n', k, mName, r.summary);
    catch ME
        r = struct('pass', false, 'error', [ME.identifier ': ' ME.message], 'summary', 'FAILED');
        failed = failed + 1;
        fprintf('[FAIL %2d/15] %-30s | %s\n', k, mName, r.error);
    end
    results.(mName) = r;
    if bdIsLoaded(mName), close_system(mName, 0); end
end

report = struct('passed', passed, 'failed', failed, 'total', size(tests,1), ...
    'matlab_release', version('-release'), 'models', results);
jsonPath = fullfile(exDir, 'reference_results.json');
fid = fopen(jsonPath, 'w');
fwrite(fid, jsonencode(report, 'PrettyPrint', true), 'char');
fclose(fid);
fprintf('\n=== SUMMARY: %d/%d PASSED (failed=%d) -> %s ===\n', passed, size(tests,1), failed, jsonPath);
assert(failed == 0, 'Some Simulink examples failed verification!');
end

%% ---- Generic Dataset Simulation Helper ----
function out = simMultiStep(modelDir, mName, Ts, inputsCell)
% inputsCell: { {u1_step0, u1_step1, ...}, {u2_step0, ...}, ... }
% Each u_k_step is scalar or column vector; builds timeseries Dataset at t = 0, Ts, 2*Ts, ...
slx = fullfile(modelDir, [mName '.slx']);
if ~bdIsLoaded(mName), load_system(slx); end
nIn = numel(inputsCell);
nSteps = numel(inputsCell{1});
t = (0:nSteps-1).' * Ts;
ds = Simulink.SimulationData.Dataset;
for p = 1:nIn
    samples = inputsCell{p};
    s0 = samples{1};
    if isscalar(s0)
        vals = zeros(nSteps, 1, class(s0));
        if islogical(s0), vals = false(nSteps, 1); end
        for s = 1:nSteps, vals(s) = samples{s}; end
        ts = timeseries(vals, t);
    else
        len = numel(s0);
        vals = zeros(nSteps, len, class(s0));
        for s = 1:nSteps, vals(s, :) = reshape(samples{s}, 1, len); end
        ts = timeseries(vals, t);
    end
    ds = ds.addElement(ts, sprintf('in%d', p));
end
simIn = Simulink.SimulationInput(mName);
simIn = simIn.setModelParameter('StopTime', num2str((nSteps-1)*Ts, '%.12g'));
simIn = simIn.setExternalInput(ds);
simOut = sim(simIn);
yout = simOut.get('yout');
out = struct();
for k = 1:yout.numElements
    el = yout.getElement(k);
    nm = char(el.BlockPath.getBlock(1));
    parts = strsplit(nm, '/');
    portName = matlab.lang.makeValidName(parts{end});
    d = el.Values.Data;
    % Normalize to [nSteps x dim]
    if ndims(d) == 3
        d = squeeze(d).';
    elseif size(d, 1) ~= nSteps && size(d, 2) == nSteps
        d = d.';
    end
    out.(portName) = d;
end
end

%% ---- Individual Acceptance Tests ----
function r = test_iter01(modelDir)
v1 = [3.80;3.85;3.82;3.90;3.79;4.21;3.81;3.84; 5.0;5.0;5.0;5.0;5.0;5.0;5.0;5.0];
t1 = 30*ones(16,1);
t2 = t1; t2(6) = 60;
out = simMultiStep(modelDir, 'ITER01_bms_balancing', 0.1, { ...
    {v1, v1, v1}, {t1, t2, t1}, {int32(8), int32(8), int32(0)}, {true, true, true}});
assert(abs(out.pack_voltage(1) - 31.02) < 1e-6);
assert(abs(out.v_min(1) - 3.79) < 1e-6 && out.v_min_idx(1) == 5);
assert(abs(out.v_max(1) - 4.21) < 1e-6 && out.v_max_idx(1) == 6);
assert(out.ov_cell_count(1) == 1);
assert(all(out.bal_cmd(1, 9:16) == 0));
assert(out.bal_cmd(1, 6) == 1 && out.bal_cmd(2, 6) == 0);
assert(out.total_bal_power_w(2) < out.total_bal_power_w(1));
assert(out.pack_voltage(3) == 0 && out.v_max_idx(3) == 0 && out.total_bal_power_w(3) == 0);
r = struct('case1_pack_v', out.pack_voltage(1), 'case1_bal_pwr', out.total_bal_power_w(1), ...
    'case2_bal_pwr', out.total_bal_power_w(2), 'case3_pack_v', out.pack_voltage(3), ...
    'summary', sprintf('packV=%.2fV, balPwr=%.3f->%.3fW, N=0 safe', out.pack_voltage(1), out.total_bal_power_w(1), out.total_bal_power_w(2)));
end

function r = test_iter02(modelDir)
x = zeros(20,1); y = zeros(20,1); v = zeros(20,1); c = zeros(20,1);
x(1:5) = [15; 40; 25; 10; 20];
y(1:5) = [3.2; 0.2; -0.5; 0; 0];
v(1:5) = [-10; -10; -12.5; -20; 5];
c(1:5) = [0.95; 0.90; 0.85; 0.30; 0.95];
out = simMultiStep(modelDir, 'ITER02_radar_cipv_ttc', 0.05, { ...
    {int32(5), int32(0)}, {x, x}, {y, y}, {v, v}, {c, c}});
assert(out.valid_threat_count(1) == 2 && out.cipv_index(1) == 3);
assert(abs(out.min_ttc_s(1) - 2.0) < 1e-6 && abs(out.cipv_range_m(1) - 25.0) < 1e-6);
assert(out.valid_threat_count(2) == 0 && out.cipv_index(2) == 0 && abs(out.min_ttc_s(2) - 99.9) < 1e-6);
r = struct('case1_cipv_idx', out.cipv_index(1), 'case1_min_ttc', out.min_ttc_s(1), ...
    'case2_min_ttc', out.min_ttc_s(2), ...
    'summary', sprintf('CIPV=#%d TTC=%.2fs threats=%d, N=0->99.9s', out.cipv_index(1), out.min_ttc_s(1), out.valid_threat_count(1)));
end

function r = test_iter03(modelDir)
w = [1;1;1;1]; tmin = [-500;-500;-500;-500]; tmax = [100;300;500;500];
out = simMultiStep(modelDir, 'ITER03_4wd_waterfilling', 0.01, { ...
    {1000, 2000}, {w, w}, {tmin, tmin}, {tmax, tmax}, {int32(4), int32(4)}});
assert(max(abs(out.wheel_torque_cmd(1,:) - [100 300 300 300])) < 1e-5);
assert(abs(out.unallocated_residual(1)) < 1e-5 && out.saturated_wheel_count(1) == 2);
assert(max(abs(out.wheel_torque_cmd(2,:) - [100 300 500 500])) < 1e-5);
assert(abs(out.unallocated_residual(2) - 600) < 1e-5 && out.saturated_wheel_count(2) == 4);
r = struct('case1_T', out.wheel_torque_cmd(1,:), 'case2_res', out.unallocated_residual(2), ...
    'summary', sprintf('T=[%g,%g,%g,%g] res=%.1f sat=%d', out.wheel_torque_cmd(1,:), out.unallocated_residual(1), out.saturated_wheel_count(1)));
end

function r = test_iter04(modelDir)
% 20 steps: step 1..20 constant raw_accel=2.0 with unnormalized weights summing to 5.0
nS = 20;
rawC = num2cell(2.0 * ones(nS, 1));
ordC = repmat({int32(5)}, nS, 1);
wVec = [1;1;1;1;1; zeros(11,1)];
wC   = repmat({wVec}, nS, 1);
out1 = simMultiStep(modelDir, 'ITER04_imu_adaptive_fir', 0.005, {rawC, ordC, wC});
assert(abs(out1.filtered_accel(end) - 2.0) < 1e-9);
assert(abs(out1.window_std(end)) < 1e-9);
assert(abs(out1.weight_sum(end) - 5.0) < 1e-9);
% Step response order 4: converges at step 4 (index 4)
rawS = num2cell(5.0 * ones(10, 1));
ord4 = repmat({int32(4)}, 10, 1);
w16  = repmat({ones(16,1)}, 10, 1);
out2 = simMultiStep(modelDir, 'ITER04_imu_adaptive_fir', 0.005, {rawS, ord4, w16});
assert(abs(out2.filtered_accel(4) - 5.0) < 1e-9 && abs(out2.filtered_accel(2) - 2.5) < 1e-9);
r = struct('const_mean', out1.filtered_accel(end), 'const_std', out1.window_std(end), ...
    'step_ord4_t2', out2.filtered_accel(2), 'step_ord4_t4', out2.filtered_accel(4), ...
    'summary', sprintf('const=%.2f(std=%.1e), ord4 step@2=%.2f @4=%.2f', out1.filtered_accel(end), out1.window_std(end), out2.filtered_accel(2), out2.filtered_accel(4)));
end

function r = test_iter05(modelDir)
tZero = zeros(15,1); gZero = zeros(15,1);
tReg  = -300*ones(15,1); gDown = -0.05*ones(15,1);
out = simMultiStep(modelDir, 'ITER05_eco_acc_rollout', 0.1, { ...
    {20.0, 20.0}, {50.0, 50.0}, {int32(10), int32(10)}, {tZero, tReg}, {gZero, gDown}});
assert(out.v_final_mps(1) < 20.0 && out.v_final_mps(1) > 18.0);
assert(out.soc_min_pct(1) < 50.0 && out.soc_min_pct(1) > 49.99);
assert(out.soc_pred_traj(2, 10) > 50.0); % downhill regen increases SOC
r = struct('coast_v_final', out.v_final_mps(1), 'coast_soc_min', out.soc_min_pct(1), ...
    'regen_soc_end', out.soc_pred_traj(2, 10), ...
    'summary', sprintf('coast v=%.2fm/s SOC=%.4f%%, regen SOC=%.4f%%', out.v_final_mps(1), out.soc_min_pct(1), out.soc_pred_traj(2,10)));
end

function r = test_iter06(modelDir)
out = simMultiStep(modelDir, 'ITER06_ipmsm_mtpa_newton', 0.001, {{0.0, 150.0, -120.0}});
assert(out.iter_used(1) == 0 && out.id_ref_a(1) == 0 && out.iq_ref_a(1) == 0 && out.converged(1));
assert(out.converged(2) && out.torque_residual_nm(2) < 0.05 && out.id_ref_a(2) < 0);
assert(hypot(out.id_ref_a(2), out.iq_ref_a(2)) < 208.3);
assert(out.converged(3) && out.torque_residual_nm(3) < 0.05 && out.iq_ref_a(3) < 0 && out.id_ref_a(3) < 0);
r = struct('te150_id', out.id_ref_a(2), 'te150_iq', out.iq_ref_a(2), 'te150_res', out.torque_residual_nm(2), 'te150_iter', out.iter_used(2), ...
    'summary', sprintf('Te=0->0it, Te=150->(id=%.1f,iq=%.1f)A res=%.4fNm (%dit)', out.id_ref_a(2), out.iq_ref_a(2), out.torque_residual_nm(2), out.iter_used(2)));
end

function r = test_iter07(modelDir)
out = simMultiStep(modelDir, 'ITER07_bms_fastcharge_bisect', 0.05, { ...
    {3.70, 4.05, 4.21}, {0.002, 0.003, 0.003}, {0.02, 0.01, 0.01}, {4.20, 4.20, 4.20}, {100.0, 250.0, 250.0}});
assert(out.iter_count(1) == 0 && abs(out.i_chg_limit_a(1) - 100.0) < 1e-6);
assert(out.converged(2) && out.pred_v_term_v(2) <= 4.20 + 1e-9 && abs(out.i_chg_limit_a(2) - 39.94) < 0.2);
assert(out.iter_count(3) == 0 && out.i_chg_limit_a(3) == 0);
r = struct('case1_I', out.i_chg_limit_a(1), 'case2_I', out.i_chg_limit_a(2), 'case2_V', out.pred_v_term_v(2), 'case2_it', out.iter_count(2), ...
    'summary', sprintf('safe->100A(0it), bisect->%.2fA V=%.4fV(%dit), ov->0A(0it)', out.i_chg_limit_a(2), out.pred_v_term_v(2), out.iter_count(2)));
end

function r = test_iter08(modelDir)
out = simMultiStep(modelDir, 'ITER08_pacejka_slip_inv', 0.01, { ...
    {2000.0, -5000.0}, {4000.0, 4000.0}, {0.85, 0.85}});
assert(out.force_err_n(1) < 5.0 && out.kappa_ref(1) > 0 && out.kappa_ref(1) < 0.15);
assert(abs(out.kappa_ref(2) + 0.15) < 1e-9 && out.force_err_n(2) < 1e-6);
r = struct('case1_k', out.kappa_ref(1), 'case1_err', out.force_err_n(1), 'case2_k', out.kappa_ref(2), ...
    'summary', sprintf('Fx=2000->k=%.4f(err=%.2fN,%dit), sat->k=%.2f', out.kappa_ref(1), out.force_err_n(1), out.iter_used(1), out.kappa_ref(2)));
end

function r = test_iter09(modelDir)
out = simMultiStep(modelDir, 'ITER09_aeb_stop_distance', 0.02, { ...
    {0.0, 20.0}, {8.0, 8.0}, {0.2, 0.2}, {20.0, 20.0}, {0.0, 0.0}});
assert(out.steps_taken(1) == 0 && out.stop_distance_m(1) == 0 && out.fully_stopped(1));
assert(out.fully_stopped(2) && out.stop_distance_m(2) > 30.0 && out.stop_distance_m(2) < 34.0);
r = struct('v20_dist', out.stop_distance_m(2), 'v20_time', out.stop_time_s(2), 'v20_steps', out.steps_taken(2), ...
    'summary', sprintf('v=0->0steps, v=20->s=%.2fm t=%.2fs (%dsteps)', out.stop_distance_m(2), out.stop_time_s(2), out.steps_taken(2)));
end

function r = test_iter10(modelDir)
out = simMultiStep(modelDir, 'ITER10_coolant_flow_balance', 0.1, { ...
    {0.0, 3000.0, 3000.0, 3000.0}, {20.0, 20.0, -10.0, 20.0}, {1.0, 1.0, 1.0, 0.3}});
assert(out.iter_used(1) == 0 && out.flow_rate_lps(1) == 0);
assert(out.converged(2) && out.residual_pa(2) < 50.0 && out.flow_rate_lps(2) > 1.5 && out.flow_rate_lps(2) < 2.1);
assert(out.converged(3) && out.flow_rate_lps(3) < out.flow_rate_lps(2));
assert(out.converged(4) && out.flow_rate_lps(4) < out.flow_rate_lps(2) && out.pressure_drop_pa(4) > out.pressure_drop_pa(2));
r = struct('nom_Q', out.flow_rate_lps(2), 'cold_Q', out.flow_rate_lps(3), 'valve03_Q', out.flow_rate_lps(4), 'nom_res', out.residual_pa(2), ...
    'summary', sprintf('nom Q=%.3fL/s(res=%.1fPa), cold=%.3f, valve0.3=%.3f', out.flow_rate_lps(2), out.residual_pa(2), out.flow_rate_lps(3), out.flow_rate_lps(4)));
end

function r = test_iter11(modelDir)
fx = [-2500;-2500;-2500;-2500]; fz = [5000;5000;3000;3000]; mu = [0.30;0.85;0.30;0.85];
out = simMultiStep(modelDir, 'ITER11_4wd_slip_inversion', 0.01, {{fx}, {fz}, {mu}});
assert(out.all_converged(1));
assert(abs(out.kappa_ref_4w(1,1) + 0.15) < 1e-9 && abs(out.kappa_ref_4w(1,3) + 0.15) < 1e-9);
assert(out.kappa_ref_4w(1,2) < 0 && out.kappa_ref_4w(1,2) > -0.15);
assert(abs(out.fx_achieved_4w(1,2) + 2500) < 5.0);
r = struct('kappa4', out.kappa_ref_4w(1,:), 'fx4', out.fx_achieved_4w(1,:), 'total_iters', out.total_iters(1), ...
    'summary', sprintf('k=[%.3f,%.3f,%.3f,%.3f] iters=%d', out.kappa_ref_4w(1,:), out.total_iters(1)));
end

function r = test_iter12(modelDir)
ocv  = [3.95;3.95;3.95;4.06;3.95;3.95; 4.5;4.5;4.5;4.5;4.5;4.5];
r0   = [0.0025;0.0025;0.0025;0.005;0.0025;0.0025; 0.1;0.1;0.1;0.1;0.1;0.1];
vpol = [0.01;0.01;0.01;0.02;0.01;0.01; 0.5;0.5;0.5;0.5;0.5;0.5];
out = simMultiStep(modelDir, 'ITER12_bms_pack_bottleneck', 0.1, {{int32(6)}, {ocv}, {r0}, {vpol}, {200.0}});
assert(out.bottleneck_cell_idx(1) == 4);
assert(out.pack_i_chg_limit(1) > 21.0 && out.pack_i_chg_limit(1) < 25.0);
assert(all(out.cell_i_limits(1, 7:12) == 0));
r = struct('bottleneck', out.bottleneck_cell_idx(1), 'pack_lim', out.pack_i_chg_limit(1), 'iters', out.total_search_iters(1), ...
    'summary', sprintf('bottleneck=cell#%d, Ilim=%.2fA (%d iters)', out.bottleneck_cell_idx(1), out.pack_i_chg_limit(1), out.total_search_iters(1)));
end

function r = test_iter13(modelDir)
dec = [3.0;5.0;7.0;9.0; 0;0;0;0];
dly = [0.2;0.2;0.15;0.1; 0;0;0;0];
jrk = [10;15;25;40; 0;0;0;0];
out = simMultiStep(modelDir, 'ITER13_aeb_multi_trajectory', 0.05, { ...
    {20.0, 20.0}, {45.0, 22.0}, {0.0, 0.0}, {int32(4), int32(4)}, {dec, dec}, {dly, dly}, {jrk, jrk}});
assert(out.collision_avoidable(1) && out.best_cand_idx(1) == 3);
assert(~out.collision_avoidable(2) && out.best_cand_idx(2) == 4);
r = struct('c1_idx', out.best_cand_idx(1), 'c1_dist', out.best_stop_dist_m(1), ...
    'c2_idx', out.best_cand_idx(2), 'c2_dist', out.best_stop_dist_m(2), ...
    'summary', sprintf('obs45m->cand#%d(%.1fm), obs22m->fallback#%d(%.1fm)', out.best_cand_idx(1), out.best_stop_dist_m(1), out.best_cand_idx(2), out.best_stop_dist_m(2)));
end

function r = test_iter14(modelDir)
ocv1 = [3.80;3.80;3.80;3.80; 0;0;0;0];
ocv2 = [3.85;3.80;3.80;3.80; 0;0;0;0];
rr   = [0.005;0.005;0.005;0.005; 0.01;0.01;0.01;0.01];
knl  = [2e-5;2e-5;2e-5;2e-5; 0;0;0;0];
out = simMultiStep(modelDir, 'ITER14_parallel_cell_sharing', 0.1, { ...
    {int32(4), int32(4)}, {120.0, 0.0}, {ocv1, ocv2}, {rr, rr}, {knl, knl}});
assert(out.kcl_residual_a(1) < 0.05 && max(abs(out.branch_currents_a(1,1:4) - 30.0)) < 0.05);
assert(out.kcl_residual_a(2) < 0.05 && out.branch_currents_a(2,1) > 0 && all(out.branch_currents_a(2,2:4) < 0));
r = struct('c1_vbus', out.v_bus_v(1), 'c1_i', out.branch_currents_a(1,1:4), ...
    'c2_vbus', out.v_bus_v(2), 'c2_i', out.branch_currents_a(2,1:4), ...
    'summary', sprintf('120A->30Ax4(V=%.4f), rest-circ I1=+%.2fA (res=%.4fA)', out.v_bus_v(1), out.branch_currents_a(2,1), out.kcl_residual_a(2)));
end

function r = test_iter15(modelDir)
alp = [0.02;0.02;0.01;0.01]; bet = [0;0;0;0]; tmin = [-300;-300;-300;-300];
tmax1 = [300;300;300;300]; tmax2 = [300;300;100;100];
out = simMultiStep(modelDir, 'ITER15_4wd_kkt_allocation', 0.01, { ...
    {400.0, 400.0}, {alp, alp}, {bet, bet}, {tmin, tmin}, {tmax1, tmax2}});
assert(out.torque_err(1) < 0.1 && max(abs(out.opt_torques(1,:) - [200/3, 200/3, 400/3, 400/3])) < 0.2);
assert(out.torque_err(2) < 0.1 && max(abs(out.opt_torques(2,:) - [100, 100, 100, 100])) < 0.2);
r = struct('c1_T', out.opt_torques(1,:), 'c1_lam', out.lambda_star(1), ...
    'c2_T', out.opt_torques(2,:), 'c2_loss', out.total_loss(2), ...
    'summary', sprintf('unsat=[%.1f,%.1f,%.1f,%.1f] lam=%.3f, sat=[%.1f,%.1f,%.1f,%.1f]', out.opt_torques(1,:), out.lambda_star(1), out.opt_torques(2,:)));
end
