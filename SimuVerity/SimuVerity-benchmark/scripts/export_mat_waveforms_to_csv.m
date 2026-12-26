function export_mat_waveforms_to_csv(bundleDir, outCsvDir, evidenceJsonPath)
%EXPORT_MAT_WAVEFORMS_TO_CSV Export all .mat waveforms in a SimuVerity evidence bundle to portable CSVs.
%   Handles MATLAB timeseries, structs with time/values or Time/Data or t/y,
%   struct arrays (e.g., runs(k).outputs.<sig>), and per-scenario .mat files.
%   Writes <outCsvDir>/<prefix>.csv with header: time,ch1,ch2,...
%   and <outCsvDir>/mat_csv_index.json.

if ~exist(outCsvDir, 'dir'), mkdir(outCsvDir); end

% Try to read scenario names from evidence.json (useful when runs(k).scenario is string/char)
runNames = {};
if nargin >= 3 && ~isempty(evidenceJsonPath) && isfile(evidenceJsonPath)
    try
        ev = jsondecode(fileread(evidenceJsonPath));
        if isfield(ev, 'runs') && isstruct(ev.runs)
            for k = 1:numel(ev.runs)
                if isfield(ev.runs(k), 'scenario')
                    runNames{k} = char(string(ev.runs(k).scenario));
                end
            end
        elseif isfield(ev, 'runs') && iscell(ev.runs)
            for k = 1:numel(ev.runs)
                r = ev.runs{k};
                if isstruct(r) && isfield(r, 'scenario')
                    runNames{k} = char(string(r.scenario));
                end
            end
        end
    catch
    end
end

matFiles = dir(fullfile(bundleDir, '**', '*.mat'));
records = struct('csv_file', {}, 'source_mat', {}, 'scenario', {}, 'signal', {}, 'rows', {}, 'channels', {}, 't_start', {}, 't_end', {});

for fIdx = 1:numel(matFiles)
    matPath = fullfile(matFiles(fIdx).folder, matFiles(fIdx).name);
    relMat = erase(matPath, [char(bundleDir) filesep]);
    % Derive scenario hint from parent folder or filename
    [parentDir, baseName, ~] = fileparts(relMat);
    scHint = '';
    if ~isempty(parentDir)
        parts = strsplit(parentDir, filesep);
        candHint = regexprep(parts{end}, '^scenario_', '');
        if ~any(strcmp(candHint, {'data', 'scenarios', 'scenario_data', 'outputs', 'waveforms'}))
            scHint = candHint;
        end
    end
    if startsWith(baseName, 'signals_')
        scHint = erase(baseName, 'signals_');
    elseif startsWith(baseName, 'scenario_')
        scHint = erase(baseName, 'scenario_');
    elseif ~strcmp(baseName, 'waveforms') && ~strcmp(baseName, 'raw_evidence') && isempty(scHint)
        scHint = baseName;
    end
    try
        S = load(matPath);
    catch
        continue;
    end
    records = walkNode(S, scHint, '', relMat, outCsvDir, runNames, records, 0);
end

% Write JSON index
idxPath = fullfile(outCsvDir, 'mat_csv_index.json');
fid = fopen(idxPath, 'w');
if fid > 0
    fwrite(fid, jsonencode(records, 'PrettyPrint', true), 'char');
    fclose(fid);
end
fprintf('Exported %d CSV waveforms from %d MAT files to %s\n', numel(records), numel(matFiles), outCsvDir);
end

function records = walkNode(node, scHint, sigHint, relMat, outCsvDir, runNames, records, depth)
if depth > 6, return; end

% Case 1: MATLAB timeseries
if isa(node, 'timeseries')
    t = double(node.Time(:));
    d = double(node.Data);
    records = writeWaveformCsv(t, d, scHint, sigHint, relMat, outCsvDir, records);
    return;
end

% Case 2: Struct array (e.g., runs(1..N) or scenarios(1..N))
if isstruct(node) && numel(node) > 1
    for k = 1:numel(node)
        el = node(k);
        sc = scHint;
        if isfield(el, 'scenario') && ~isempty(el.scenario)
            sc = char(string(el.scenario));
        elseif isfield(el, 'id') && ~isempty(el.id)
            sc = char(string(el.id));
        elseif strcmp(sigHint, 'runs') && k <= numel(runNames) && ~isempty(runNames{k})
            sc = runNames{k};
        else
            sc = sprintf('%s_%d', ternary(isempty(scHint), 'run', scHint), k);
        end
        records = walkNode(el, sc, '', relMat, outCsvDir, runNames, records, depth + 1);
    end
    return;
end

% Case 3: Scalar struct
if isstruct(node) && isscalar(node)
    % Check if it is a time-series-like struct directly
    [isTs, t, d] = extractStructTs(node);
    if isTs
        records = writeWaveformCsv(t, d, scHint, sigHint, relMat, outCsvDir, records);
        return;
    end
    % Check for scenario name inside scalar struct
    if isfield(node, 'scenario') && ~isempty(node.scenario) && (ischar(node.scenario) || isstring(node.scenario))
        scHint = char(string(node.scenario));
    elseif isfield(node, 'id') && ~isempty(node.id) && (ischar(node.id) || isstring(node.id))
        scHint = char(string(node.id));
    end
    fns = fieldnames(node);
    % Skip metadata-only fields
    skipSet = {'spec','inputs','solver','output_adapters','output_contract','error','failure_attribution','metrics','offline_metrics','static_audit','scenario','id','stage','def','requested_inputs','valid'};
    % Check if this scalar struct carries a shared time vector alongside multiple sibling numeric signal arrays
    % (e.g., XAUTO-02 runs(k).{t,body,axle,wheel,actuation}, XAUTO-04 scenarioArtifacts(k).{time_s,VehicleState,...}, XAUTO-12 runs(k).{t,agent_state,agent_control})
    tFields = {'time', 'Time', 't', 'time_s', 'time_ms', 'tout'};
    sharedTimeField = '';
    sharedTime = [];
    for i = 1:numel(tFields)
        if isfield(node, tFields{i}) && isnumeric(node.(tFields{i})) && numel(node.(tFields{i})) >= 2 && isvector(node.(tFields{i}))
            sharedTimeField = tFields{i};
            sharedTime = double(node.(tFields{i})(:));
            break;
        end
    end
    % Also handle structs with per-signal paired *_time_s / *_time vectors (e.g., XAUTO-07)
    pairedUsed = {};
    for i = 1:numel(fns)
        tfn = fns{i};
        if ~(endsWith(tfn, '_time_s') || endsWith(tfn, '_time')), continue; end
        tval = node.(tfn);
        if ~(isnumeric(tval) && numel(tval) >= 2 && isvector(tval)), continue; end
        tvec = double(tval(:));
        nT = numel(tvec);
        prefix = regexprep(tfn, '_time(_s)?$', '');
        if isempty(prefix), continue; end
        for j = 1:numel(fns)
            vfn = fns{j};
            if strcmp(vfn, tfn) || any(strcmp(vfn, skipSet)) || endsWith(vfn, '_time_s') || endsWith(vfn, '_time'), continue; end
            if ~startsWith(vfn, prefix), continue; end
            vval = node.(vfn);
            if ~(isnumeric(vval) || islogical(vval)) || isempty(vval), continue; end
            sz = size(vval);
            if (ismatrix(vval) && (sz(1) == nT || sz(2) == nT)) || (ndims(vval) == 3 && (sz(1) == nT || sz(3) == nT))
                nextSig = vfn;
                if ~isempty(sigHint) && ~strcmp(sigHint, 'runs')
                    nextSig = [sigHint '_' vfn];
                end
                records = writeWaveformCsv(tvec, double(vval), scHint, nextSig, relMat, outCsvDir, records);
                pairedUsed{end+1} = vfn; %#ok<AGROW>
                pairedUsed{end+1} = tfn; %#ok<AGROW>
            end
        end
    end
    for i = 1:numel(fns)
        fn = fns{i};
        if any(strcmp(fn, skipSet)) || strcmp(fn, sharedTimeField) || any(strcmp(fn, pairedUsed)), continue; end
        val = node.(fn);
        if isnumeric(val) || islogical(val)
            if ~isempty(sharedTime) && ~isempty(val)
                sz = size(val);
                nT = numel(sharedTime);
                if (ismatrix(val) && (sz(1) == nT || sz(2) == nT)) || (ndims(val) == 3 && (sz(1) == nT || sz(3) == nT))
                    nextSig = fn;
                    if ~isempty(sigHint) && ~strcmp(sigHint, 'runs')
                        nextSig = [sigHint '_' fn];
                    end
                    records = writeWaveformCsv(sharedTime, double(val), scHint, nextSig, relMat, outCsvDir, records);
                end
            end
            continue;
        end
        if ischar(val) || isstring(val)
            continue;
        end
        nextSig = fn;
        if any(strcmp(fn, {'outputs','signals','waveforms','logs','data','scenarios','runs','scenarioArtifacts','artifacts'}))
            nextSig = ternary(strcmp(fn,'runs'), 'runs', sigHint);
        elseif ~isempty(sigHint) && ~strcmp(sigHint, 'runs')
            nextSig = [sigHint '_' fn];
        end
        records = walkNode(val, scHint, nextSig, relMat, outCsvDir, runNames, records, depth + 1);
    end
    return;
end

% Case 4: Cell array of structs / timeseries
if iscell(node)
    for k = 1:numel(node)
        el = node{k};
        if isstruct(el) || isa(el, 'timeseries')
            sc = scHint;
            if strcmp(sigHint, 'runs') && k <= numel(runNames) && ~isempty(runNames{k})
                sc = runNames{k};
            end
            records = walkNode(el, sc, sigHint, relMat, outCsvDir, runNames, records, depth + 1);
        end
    end
end
end

function [ok, t, d] = extractStructTs(s)
ok = false; t = []; d = [];
tFields = {'time', 'Time', 't', 'time_s', 'time_ms', 'tout'};
dFields = {'values', 'Values', 'data', 'Data', 'y', 'signal'};
tf = ''; df = '';
for i = 1:numel(tFields)
    if isfield(s, tFields{i}) && isnumeric(s.(tFields{i})) && numel(s.(tFields{i})) >= 2
        tf = tFields{i}; break;
    end
end
for i = 1:numel(dFields)
    if isfield(s, dFields{i}) && (isnumeric(s.(dFields{i})) || islogical(s.(dFields{i}))) && ~isempty(s.(dFields{i}))
        df = dFields{i}; break;
    end
end
if ~isempty(tf) && ~isempty(df)
    t = double(s.(tf)(:));
    d = double(s.(df));
    ok = true;
end
end

function records = writeWaveformCsv(t, d, scHint, sigHint, relMat, outCsvDir, records)
if numel(t) < 2 || isempty(d), return; end
nT = numel(t);
% Normalize d to [nT x nCh]
sz = size(d);
if ndims(d) == 3
    if sz(3) == nT
        d = reshape(d, [], nT).';
    elseif sz(1) == nT
        d = reshape(d, nT, []);
    else
        return;
    end
elseif ismatrix(d)
    if sz(1) == nT
        % already nT x nCh
    elseif sz(2) == nT
        d = d.';
    else
        return;
    end
else
    return;
end
nCh = size(d, 2);
if size(d, 1) ~= nT || nCh < 1, return; end

% Cap extremely dense waveforms (> 25000 points) via uniform stride preserving endpoints
if nT > 25000
    idx = unique([round(linspace(1, nT, 20000)), nT]);
    t = t(idx);
    d = d(idx, :);
    nT = numel(t);
end

scClean = regexprep(ternary(isempty(scHint), 'default', scHint), '[^a-zA-Z0-9_-]', '_');
sigClean = regexprep(ternary(isempty(sigHint), 'signal', sigHint), '[^a-zA-Z0-9_-]', '_');
csvName = sprintf('%s__%s.csv', scClean, sigClean);
csvPath = fullfile(outCsvDir, csvName);

% Build header: time,ch1,ch2,...
hdr = cell(1, nCh + 1);
hdr{1} = 'time';
for c = 1:nCh, hdr{c+1} = sprintf('ch%d', c); end

fid = fopen(csvPath, 'w');
if fid < 0, return; end
fprintf(fid, '%s\n', strjoin(hdr, ','));
M = [t, d];
fmt = ['%.8g', repmat(',%.8g', 1, nCh), '\n'];
fprintf(fid, fmt, M.');
fclose(fid);

rec = struct( ...
    'csv_file', csvName, ...
    'source_mat', relMat, ...
    'scenario', scClean, ...
    'signal', sigClean, ...
    'rows', nT, ...
    'channels', nCh, ...
    't_start', t(1), ...
    't_end', t(end));
records(end+1) = rec;
end

function out = ternary(cond, a, b)
if cond, out = a; else, out = b; end
end
