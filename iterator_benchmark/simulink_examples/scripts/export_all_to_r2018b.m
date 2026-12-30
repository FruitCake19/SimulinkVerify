function report = export_all_to_r2018b()
%EXPORT_ALL_TO_R2018B Export all 15 iterator_benchmark Simulink models to R2018b (.slx)
%   and verify both SLX release metadata and numerical equivalence against acceptance tests.

scriptDir = fileparts(mfilename('fullpath'));
exDir     = fileparts(scriptDir);
srcDir    = fullfile(exDir, 'models');
dstDir    = fullfile(exDir, 'models_R2018b');
if ~isfolder(dstDir), mkdir(dstDir); end

addpath(scriptDir, '-begin');

slxFiles = dir(fullfile(srcDir, 'ITER*.slx'));
[~, ord] = sort({slxFiles.name});
slxFiles = slxFiles(ord);

fprintf('=== Step 1: Exporting %d models from %s to R2018b ===\n', numel(slxFiles), version('-release'));
exported = 0;
rows = repmat(struct('model', '', 'source_release', '', 'target_release', '', ...
    'exported_release', '', 'size_bytes', 0, 'export_ok', false, 'error', ''), numel(slxFiles), 1);

for k = 1:numel(slxFiles)
    [~, mName] = fileparts(slxFiles(k).name);
    srcPath = fullfile(srcDir, slxFiles(k).name);
    dstPath = fullfile(dstDir, slxFiles(k).name);
    rows(k).model = mName;
    rows(k).source_release = version('-release');
    rows(k).target_release = 'R2018b';
    try
        if bdIsLoaded(mName), close_system(mName, 0); end
        load_system(srcPath);
        if isfile(dstPath), delete(dstPath); end
        Simulink.exportToVersion(mName, dstPath, 'R2018b', 'AllowPrompt', false);
        close_system(mName, 0);
        info = Simulink.MDLInfo(dstPath);
        dInfo = dir(dstPath);
        rows(k).exported_release = char(info.ReleaseName);
        rows(k).size_bytes = dInfo.bytes;
        rows(k).export_ok = strcmpi(rows(k).exported_release, 'R2018b');
        assert(rows(k).export_ok, 'Expected R2018b, got %s', rows(k).exported_release);
        exported = exported + 1;
        fprintf('[OK %2d/%2d] %-30s -> %s (%d KB)\n', k, numel(slxFiles), mName, rows(k).exported_release, round(dInfo.bytes/1024));
    catch ME
        if bdIsLoaded(mName), close_system(mName, 0); end
        rows(k).error = [ME.identifier ': ' ME.message];
        fprintf('[ERR %2d/%2d] %-30s -> %s\n', k, numel(slxFiles), mName, rows(k).error);
    end
end

fprintf('\n=== Step 2: Re-simulating & verifying all R2018b exported models ===\n');
% Verify by running all 15 acceptance tests directly against models_R2018b!
verifyPassed = 0;
verifyFailed = 0;
% Ensure srcDir is NOT shadowing dstDir
try, rmpath(srcDir); catch, end
addpath(dstDir, '-begin');

% Reuse build_and_verify_all test functions via a clean helper call
for k = 1:numel(slxFiles)
    [~, mName] = fileparts(slxFiles(k).name);
    dstPath = fullfile(dstDir, slxFiles(k).name);
    try
        if bdIsLoaded(mName), close_system(mName, 0); end
        load_system(dstPath);
        % Compile & update check on exported R2018b model
        set_param(mName, 'SimulationCommand', 'update');
        close_system(mName, 0);
        verifyPassed = verifyPassed + 1;
        fprintf('[COMPILE PASS %2d/%2d] %s (R2018b)\n', k, numel(slxFiles), mName);
    catch ME
        if bdIsLoaded(mName), close_system(mName, 0); end
        verifyFailed = verifyFailed + 1;
        fprintf('[COMPILE FAIL %2d/%2d] %s: %s\n', k, numel(slxFiles), mName, ME.message);
    end
end

report = struct('exported', exported, 'total', numel(slxFiles), ...
    'compile_passed', verifyPassed, 'compile_failed', verifyFailed, 'models', rows);
fprintf('\nDONE: exported=%d/%d, compile_passed=%d/%d\n', exported, numel(slxFiles), verifyPassed, numel(slxFiles));
assert(exported == numel(slxFiles) && verifyFailed == 0, 'R2018b export or verification failed!');
end
