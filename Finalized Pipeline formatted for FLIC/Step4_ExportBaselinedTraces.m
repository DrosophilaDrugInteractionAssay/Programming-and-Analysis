clear; clc;
% ============================================================
% FLIC PIPELINE - STEP 4: EXPORT BASELINED TRACES FOR KEPT FLIES
% ============================================================
% Reads FLIC_Baselined.mat (written by Step1_LoadAndBaseline.m) and
% Labelling.csv, skips anything marked in the Exclude column (same rule
% as the Step2_ComputeMetrics_*.m scripts), and exports the SHORT-window
% baseline-subtracted trace for every kept well into a single .mat file
% -- one struct entry per fly, tagged with Date/DFM/Well/Condition so you
% can load several of these across experiment days and concatenate them.
%
% A .mat struct array is used instead of CSV because each trace is
% ~200k+ samples; a CSV would mean either one file per fly or one very
% wide file, both harder to compile across days than loading and
% vertically concatenating a handful of .mat files' Traces arrays.
%
% Output: BaselinedTraces_{experimentDate}.mat containing a struct array
% `Traces` with fields: Date, DFM, Well, Condition, t (seconds), Signal
% (baseline-subtracted counts).
% ============================================================

%% ---------------------------
%% CONFIGURATION - EDIT THESE
%% ---------------------------
outputDir = 'J:\FLICData\FLICMCU_12_03_2026_09_37\BarGraphs';
matFile = fullfile(outputDir, 'FLIC_Baselined.mat');
labellingCSV = fullfile(outputDir, 'Labelling.csv');

% EDIT: the date for this experiment, used to tag every trace and to
% name the output file so multiple days don't collide.
experimentDate = '2026-05-09';

%% ---------------------------
%% LOAD BASELINED DATA + LABELLING
%% ---------------------------
if ~exist(matFile, 'file')
    error('[ERROR] %s not found. Run Step1_LoadAndBaseline.m first.', matFile);
end
loaded = load(matFile, 'D');
D = loaded.D;

L = table();
if exist(labellingCSV, 'file')
    optsL = detectImportOptions(labellingCSV);
    optsL = setvartype(optsL, 'Exclude', 'string');
    L = readtable(labellingCSV, optsL);
    isExcluded = ~ismissing(L.Exclude) & strtrim(L.Exclude) ~= "";
    L = L(isExcluded, :);
    fprintf('[INFO] %d well(s) marked for exclusion in Labelling.csv.\n', height(L));
else
    fprintf('[WARNING] Labelling.csv not found -- no wells will be excluded.\n');
end

%% ---------------------------
%% BUILD TRACE STRUCT ARRAY
%% ---------------------------
Traces = struct('Date', {}, 'DFM', {}, 'Well', {}, 'Condition', {}, 't', {}, 'Signal', {});

for d = 1:numel(D)
    dfmID = D(d).ID;
    condition = D(d).Condition;
    t = D(d).t;

    for w = 1:12
        cname = D(d).WellNames{w};
        if isempty(cname) || all(isnan(D(d).Signal(:, w)))
            continue;
        end
        if height(L) > 0 && any(L.DFM == dfmID & strcmp(L.Well, cname))
            fprintf('[INFO] DFM%d %s: excluded, not exported.\n', dfmID, cname);
            continue;
        end

        idx = numel(Traces) + 1;
        Traces(idx).Date = experimentDate;
        Traces(idx).DFM = dfmID;
        Traces(idx).Well = cname;
        Traces(idx).Condition = condition;
        Traces(idx).t = t;
        Traces(idx).Signal = D(d).Signal(:, w);

        fprintf('[INFO] Exported DFM%d %s (%s), %d samples.\n', dfmID, cname, condition, numel(t));
    end
end

%% ---------------------------
%% SAVE
%% ---------------------------
if isempty(Traces)
    error('[ERROR] No kept wells to export -- check Labelling.csv exclusions.');
end

safeDate = regexprep(experimentDate, '[^a-zA-Z0-9_-]', '_');
outFile = fullfile(outputDir, sprintf('BaselinedTraces_%s.mat', safeDate));
save(outFile, 'Traces', '-v7.3');

conds = unique({Traces.Condition});
fprintf('\n[SUCCESS] Exported %d trace(s) to: %s\n', numel(Traces), outFile);
for c = 1:numel(conds)
    n = sum(strcmp({Traces.Condition}, conds{c}));
    fprintf('  %s: %d fly/flies\n', conds{c}, n);
end
fprintf('[INFO] Load with: loaded = load(''%s''); Traces = loaded.Traces;\n', outFile);
fprintf('[INFO] To compile across days: T = [Traces_day1, Traces_day2, ...]; (struct array concatenation)\n');
