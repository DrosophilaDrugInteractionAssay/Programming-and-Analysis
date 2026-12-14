clear; clc;
% ============================================================
% FLIC PIPELINE - STEP 6: SUMMARY COMPARISON TABLE (COMPILED DATA)
% ============================================================
% Identical to Step3_SummaryComparisonTable.m, just pointed at the
% compiled multi-day output from Step5_CompileTracesAndAnalyze.m instead
% of a single experiment's Step2 output. Reads a Metrics_*.csv and
% builds one at-a-glance figure covering every metric at once: mean +/-
% SEM for each condition side by side, and a difference column colored
% by percent change (increasingly RED = higher in the second condition,
% increasingly BLUE = lower), annotated with the unpaired t-test p-value
% and significance stars (*** p<0.001, ** p<0.01, * p<0.05, ns
% otherwise).
%
% Assumes exactly two conditions -- a single "difference" column only
% makes sense as one pairwise comparison. Saved into the same
% Graphs/{method}/ folder Step 5 already uses for that metrics file.
% ============================================================

%% ---------------------------
%% CONFIGURATION - EDIT THESE
%% ---------------------------
outputDir = 'J:\FLICData\FLICMCU_12_03_2026_09_37\BarGraphs';

% EDIT: point this at whichever variant you want to summarize.
metricsCSV = fullfile(outputDir, 'Metrics_Hysteresis.csv');
% metricsCSV = fullfile(outputDir, 'Metrics_SingleThreshold.csv');

%% ---------------------------
%% LOAD
%% ---------------------------
if ~exist(metricsCSV, 'file')
    error('[ERROR] Metrics file not found: %s. Run Step5_CompileTracesAndAnalyze.m first.', metricsCSV);
end
M = readtable(metricsCSV, 'VariableNamingRule', 'preserve');
conds = unique(M.Condition, 'stable');
if numel(conds) ~= 4
    error('[ERROR] This summary assumes exactly two conditions; found %d (%s).', numel(conds), strjoin(conds, ', '));
end
condA = conds{1};
condB = conds{2};
fprintf('[INFO] %s (left column) vs %s (right column); difference column = %s minus %s\n', condA, condB, condB, condA);

metricNames = {'TotalNumberOfInteractions', 'TotalInteractionIntensity', 'AvgPeakBout', 'AvgTimeToPeakBout', ...
    'TotalBouts', 'AvgBoutDuration', 'MaxInteraction'};
metricNames = metricNames(ismember(metricNames, M.Properties.VariableNames));
nM = numel(metricNames);

%% ---------------------------
%% COMPUTE PER-METRIC STATS
%% ---------------------------
meanA = nan(nM, 1); semA = nan(nM, 1);
meanB = nan(nM, 1); semB = nan(nM, 1);
pVals = nan(nM, 1);
pctChange = nan(nM, 1);
rowLabels = cell(nM, 1);

for i = 1:nM
    metricName = metricNames{i};
    yA = M.(metricName)(strcmp(M.Condition, condA)); yA = yA(~isnan(yA));
    yB = M.(metricName)(strcmp(M.Condition, condB)); yB = yB(~isnan(yB));
    meanA(i) = mean(yA, 'omitnan');
    semA(i) = std(yA, 'omitnan') / sqrt(max(numel(yA), 1));
    meanB(i) = mean(yB, 'omitnan');
    semB(i) = std(yB, 'omitnan') / sqrt(max(numel(yB), 1));

    if numel(yA) > 1 && numel(yB) > 1
        [~, p] = ttest2(yA, yB);
    else
        p = NaN;
    end
    pVals(i) = p;

    if meanA(i) ~= 0 && ~isnan(meanA(i))
        pctChange(i) = (meanB(i) - meanA(i)) / abs(meanA(i)) * 100;
    end
    rowLabels{i} = regexprep(metricName, '([a-z0-9])([A-Z])', '$1 $2');

    fprintf('[SUMMARY] %s: %s=%.2f+/-%.2f (n=%d), %s=%.2f+/-%.2f (n=%d), change=%.1f%%, p=%.4f\n', ...
        metricName, condA, meanA(i), semA(i), numel(yA), condB, meanB(i), semB(i), numel(yB), pctChange(i), p);
end

%% ---------------------------
%% BUILD GRID FIGURE
%% ---------------------------
colW = [3.2, 2.4, 2.4, 3.0]; % Metric | CondA | CondB | Diff+p
colX = [0, cumsum(colW(1:end-1))];
totalW = sum(colW);
nRows = nM + 1; % + header row

fig = figure('Visible', 'off', 'Color', 'w', 'Position', [100, 100, 2100, 250 + 275 * nRows]);
ax = axes(fig, 'Units', 'normalized', 'Position', [0.02 0.05 0.96 0.90]);
hold(ax, 'on');
axis(ax, [0 totalW 0 nRows]);
set(ax, 'YDir', 'reverse');
axis(ax, 'off');

capPct = max([abs(pctChange(~isnan(pctChange))); 20]); % never saturate below +/-20%
capPct = min(capPct, 100); % never require more than +/-100% for full color

headerFS = 50; bodyFS = 45; diffFS = 43; % 2.5x the original 20/18/17

% --- header row ---
headerLabels = {'Metric', condA, condB, 'Difference (unpaired t-test)'};
for c = 1:4
    rectangle(ax, 'Position', [colX(c), 0, colW(c), 1], 'FaceColor', [0.15 0.15 0.15], 'EdgeColor', 'w', 'LineWidth', 1.5);
    text(ax, colX(c) + colW(c)/2, 0.5, headerLabels{c}, 'Color', 'w', 'FontSize', headerFS, ...
        'FontWeight', 'bold', 'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', 'Interpreter', 'none');
end

% --- data rows ---
for i = 1:nM
    r = i; % row i occupies y in [r, r+1]

    % Metric name
    rectangle(ax, 'Position', [colX(1), r, colW(1), 1], 'FaceColor', [0.96 0.96 0.96], 'EdgeColor', [0.6 0.6 0.6]);
    text(ax, colX(1) + 0.1, r + 0.5, rowLabels{i}, 'FontSize', bodyFS, 'FontWeight', 'bold', ...
        'HorizontalAlignment', 'left', 'VerticalAlignment', 'middle', 'Interpreter', 'none');

    % Condition A
    rectangle(ax, 'Position', [colX(2), r, colW(2), 1], 'FaceColor', 'w', 'EdgeColor', [0.6 0.6 0.6]);
    text(ax, colX(2) + colW(2)/2, r + 0.5, sprintf('%.2f +/- %.2f', meanA(i), semA(i)), ...
        'FontSize', bodyFS, 'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');

    % Condition B
    rectangle(ax, 'Position', [colX(3), r, colW(3), 1], 'FaceColor', 'w', 'EdgeColor', [0.6 0.6 0.6]);
    text(ax, colX(3) + colW(3)/2, r + 0.5, sprintf('%.2f +/- %.2f', meanB(i), semB(i)), ...
        'FontSize', bodyFS, 'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');

    % Difference (diverging color + p-value/stars)
    cellColor = divergingColor(pctChange(i), capPct);
    rectangle(ax, 'Position', [colX(4), r, colW(4), 1], 'FaceColor', cellColor, 'EdgeColor', [0.3 0.3 0.3], 'LineWidth', 1);
    if max(abs(cellColor - 1)) > 0.55 % dark enough cell -> use white text
        txtColor = 'w';
    else
        txtColor = 'k';
    end
    sigStr = significanceStars(pVals(i));
    if isnan(pctChange(i))
        diffLine = 'n/a';
    else
        diffLine = sprintf('%+.1f%%', pctChange(i));
    end
    text(ax, colX(4) + colW(4)/2, r + 0.34, diffLine, 'Color', txtColor, 'FontSize', diffFS, ...
        'FontWeight', 'bold', 'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');
    text(ax, colX(4) + colW(4)/2, r + 0.72, sprintf('p=%.4f %s', pVals(i), sigStr), 'Color', txtColor, ...
        'FontSize', diffFS - 10, 'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', 'Interpreter', 'none');
end

title(ax, sprintf('%s vs %s -- all metrics (red = higher in %s, blue = lower in %s)', condA, condB, condB, condB), ...
    'FontSize', headerFS, 'Interpreter', 'none', 'FontWeight', 'bold');

[~, csvBaseName] = fileparts(metricsCSV);
methodName = erase(csvBaseName, 'Metrics_');
graphDir = fullfile(outputDir, 'Graphs', methodName);
if ~exist(graphDir, 'dir')
    mkdir(graphDir);
end
outPath = fullfile(graphDir, 'summary_comparison_table.png');
saveas(fig, outPath, 'png');
close(fig);
fprintf('[SUCCESS] Summary comparison table saved to: %s\n', outPath);

%% ---------------------------
%% LOCAL FUNCTIONS
%% ---------------------------
function c = divergingColor(pct, cap)
% White at 0%, saturating to red as pct -> +cap, blue as pct -> -cap.
    if isnan(pct)
        c = [0.85 0.85 0.85];
        return;
    end
    t = max(-1, min(1, pct / cap));
    white = [1 1 1];
    red = [0.80 0.08 0.08];
    blue = [0.10 0.20 0.80];
    if t >= 0
        c = white + t * (red - white);
    else
        c = white + (-t) * (blue - white);
    end
end

function s = significanceStars(p)
    if isnan(p)
        s = '';
    elseif p < 0.001
        s = '***';
    elseif p < 0.01
        s = '**';
    elseif p < 0.05
        s = '*';
    else
        s = 'ns';
    end
end
