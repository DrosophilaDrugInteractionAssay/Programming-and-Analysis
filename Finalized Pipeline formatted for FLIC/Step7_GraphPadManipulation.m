clear; clc;
% ============================================================
% FLIC PIPELINE - STEP 7: REORGANIZE METRICS FOR GRAPHPAD
% ============================================================
% Reads a Metrics_*.csv written by Step2_ComputeMetrics_Hysteresis.m /
% Step2_ComputeMetrics_SingleThreshold.m out of that experiment's own
% Processed/ folder -- one row per well, one value per metric for the
% whole recording (DFM, Well, Condition + the 10 metric columns). There
% is no repeated-measure axis here (no Day/Hour), so unlike
% Step6_HourlyGraphPadManipulation.m (12 Hour Escalation, pivots on Hour)
% and Part9GraphPadManipulation.m (4th Pipeline Iteration, pivots on
% Day), this reshapes long (one row per well) into GraphPad's standard
% "Column" layout instead: one column per condition, one row per well
% within that condition -- the same shape Step2's own plotMetrics/
% Step3's t-test already group data into internally, just exported to
% CSV instead of only used for the plot/stats.
%
% Columns are ordered by condition (first-appearance order in the data),
% and within each condition, rows are ordered by DFM ascending then well
% number ascending (sorted numerically off the trailing digits of names
% like "W1".."W12", not as a string, so "W10" doesn't sort before "W2").
% Conditions have different well counts, so shorter columns are
% NaN-padded to the tallest column's height.
%
% Writes one CSV per metric to outputDir/For GraphPad/, e.g.
% TotalNumberOfInteractions_ForGraphPad.csv.
% ============================================================

%% ---------------------------
%% CONFIGURATION - EDIT THESE
%% ---------------------------
outputDir = 'J:\FLICData\FLICMCU_12_03_2026_09_37\BarGraphs';

% EDIT: point this at whichever variant you want to reorganize.
metricsCSV = fullfile(outputDir, 'Metrics_Hysteresis.csv');
% metricsCSV = fullfile(outputDir, 'Metrics_SingleThreshold.csv');

graphPadDir = fullfile(outputDir, 'For GraphPad');

metricNames = {'TotalNumberOfInteractions', 'TotalInteractionIntensity', ...
    'AvgInteractionIntensity', 'AvgBoutIntensity', 'AvgPeakBout', ...
    'AvgTimeToPeakBout', 'TotalBouts', 'AvgBoutDuration', ...
    'AvgFracInteractingBout', 'MaxInteraction'};

%% ---------------------------
%% LOAD METRICS
%% ---------------------------
if ~exist(metricsCSV, 'file')
    error('[ERROR] %s not found. Run Step2_ComputeMetrics_Hysteresis.m (or _SingleThreshold.m) first.', metricsCSV);
end
T = readtable(metricsCSV, 'VariableNamingRule', 'preserve');

if ~exist(graphPadDir, 'dir')
    mkdir(graphPadDir);
end

%% ---------------------------
%% ORDER ROWS WITHIN EACH CONDITION (DFM, THEN WELL NUMBER)
%% ---------------------------
T.WellNum = cellfun(@(w) str2double(regexp(w, '\d+', 'match', 'once')), T.Well);
[~, sortIdx] = sortrows(T(:, {'DFM', 'WellNum'}));
T = T(sortIdx, :);

cond_order = unique(T.Condition, 'stable');
maxN = max(arrayfun(@(c) sum(strcmp(T.Condition, cond_order{c})), 1:numel(cond_order)));

%% ---------------------------
%% RESHAPE EACH METRIC TO WIDE (ONE COLUMN PER CONDITION) AND WRITE
%% ---------------------------
for m = 1:length(metricNames)
    metricName = metricNames{m};
    if ~ismember(metricName, T.Properties.VariableNames)
        % Same guard Step2's own plotMetrics() uses -- some Metrics_*.csv
        % files were written by an older version of Step2 that didn't
        % compute every metric in this list.
        fprintf('[WARNING] %s not found in %s -- skipping (rerun Step2 to regenerate with every metric).\n', ...
            metricName, metricsCSV);
        continue;
    end

    newT = table();
    for c = 1:numel(cond_order)
        cond = cond_order{c};
        idx = strcmp(T.Condition, cond);
        vals = T.(metricName)(idx);

        colValues = nan(maxN, 1);
        colValues(1:numel(vals)) = vals;
        newT.(cond) = colValues;
    end

    outName = sprintf('%s_ForGraphPad.csv', metricName);
    outFile = fullfile(graphPadDir, outName);
    writetable(newT, outFile);
    fprintf('[INFO] Wrote %s (%d rows x %d conditions).\n', outName, maxN, numel(cond_order));
end

fprintf('\n[SUCCESS] Reorganized %d metric(s) for GraphPad. Output files saved in:\n%s\n', ...
    length(metricNames), graphPadDir);
