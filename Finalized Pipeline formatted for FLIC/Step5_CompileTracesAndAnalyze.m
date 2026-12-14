clear; clc;
% ============================================================
% FLIC PIPELINE - STEP 5: COMPILE EXPORTED TRACES + ANALYZE
% ============================================================
% Finds every BaselinedTraces_*.mat in inputDir (written by
% Step4_ExportBaselinedTraces.m -- one file per experiment day),
% concatenates their Traces struct arrays into one merged dataset, then
% runs the combined metrics pipeline -- both HYSTERESIS and SINGLE
% THRESHOLD methods -- on that merged data. Works the same whether
% inputDir has one day's trace file or several; with several, each
% condition's sample pools flies across every day found.
%
% Six metrics per fly (formulas from Part5MetricsGeneration.m #1, #4,
% #8, #14, #17, #18 in the two-Mega pipeline):
%   TotalNumberOfInteractions, TotalInteractionIntensity, AvgPeakBout,
%   AvgTimeToPeakBout, TotalBouts, AvgBoutDuration, MaxInteraction
%
% Everything -- input trace files and all outputs -- lives in inputDir:
%   Metrics_Hysteresis.csv + Graphs/Hysteresis/
%   Metrics_SingleThreshold.csv + Graphs/SingleThreshold/
% Metrics tables include a Date column (from each trace's source file)
% alongside DFM/Well/Condition, so you can still trace any row back to
% the day it came from even when multiple days are pooled together.
%
% WORKFLOW / MANUAL STEP BEFORE RUNNING THIS:
%   Step 4 exports one BaselinedTraces_{date}.mat per experiment, into
%   that experiment's own Processed/ folder. Before running this script,
%   manually collect (copy or move) every BaselinedTraces_*.mat file you
%   want compiled together into one shared folder, and point inputDir at
%   that folder. This script does not go looking across experiment
%   folders on its own -- it only reads what's sitting in inputDir.
% ============================================================

%% ---------------------------
%% CONFIGURATION - EDIT THESE
%% ---------------------------
inputDir = 'J:\FLICData\FLICMCU_12_03_2026_09_37\BarGraphs';
outputDir = inputDir; % everything for this part lives in one folder

feedingMin = 10;       % hysteresis low bar: candidate interaction
feedingThreshold = 20; % hysteresis high bar: must be exceeded somewhere in the run to confirm
threshold = 20;        % single-threshold flat cutoff (same value as the hysteresis high bar)
gapCutoffSec = 5;       % bouts merge if the gap between them is less than this

%% ---------------------------
%% FIND + MERGE TRACE FILES
%% ---------------------------
traceFiles = dir(fullfile(inputDir, 'BaselinedTraces_*.mat'));
if isempty(traceFiles)
    error('[ERROR] No BaselinedTraces_*.mat files found in %s.', inputDir);
end

AllTraces = struct('Date', {}, 'DFM', {}, 'Well', {}, 'Condition', {}, 't', {}, 'Signal', {});
for f = 1:numel(traceFiles)
    fPath = fullfile(traceFiles(f).folder, traceFiles(f).name);
    loaded = load(fPath, 'Traces');
    fprintf('[INFO] Loaded %d trace(s) from %s\n', numel(loaded.Traces), traceFiles(f).name);
    AllTraces = [AllTraces, loaded.Traces]; %#ok<AGROW>
end
fprintf('[INFO] Merged %d trace(s) from %d file(s).\n', numel(AllTraces), numel(traceFiles));

datesFound = unique({AllTraces.Date});
condsFound = unique({AllTraces.Condition});
fprintf('[INFO] Dates: %s\n', strjoin(datesFound, ', '));
fprintf('[INFO] Conditions: %s\n', strjoin(condsFound, ', '));

%% ---------------------------
%% SINGLE PASS OVER MERGED TRACES: BOTH METHODS
%% ---------------------------
metricNames = {'Date', 'DFM', 'Well', 'Condition', 'TotalNumberOfInteractions', ...
    'TotalInteractionIntensity', 'AvgPeakBout', 'AvgTimeToPeakBout', 'TotalBouts', ...
    'AvgBoutDuration', 'MaxInteraction'};

resultRowsHyst = {};
resultRowsFlat = {};
conditionValuesHyst = containers.Map('KeyType', 'char', 'ValueType', 'any');
conditionValuesFlat = containers.Map('KeyType', 'char', 'ValueType', 'any');
conditionOrder = {}; % containers.Map.keys() sorts alphabetically -- track
                      % first-seen order explicitly so plot colors are
                      % assigned consistently across both methods

for k = 1:numel(AllTraces)
    dateStr = AllTraces(k).Date;
    dfmID = AllTraces(k).DFM;
    cname = AllTraces(k).Well;
    condition = AllTraces(k).Condition;
    t = AllTraces(k).t;
    signal = AllTraces(k).Signal;
    dtStep = mean(diff(t));
    maxInteraction = max(signal);

    if ~isKey(conditionValuesHyst, condition)
        conditionValuesHyst(condition) = [];
        conditionValuesFlat(condition) = [];
        conditionOrder{end + 1} = condition; %#ok<AGROW>
    end

    % --- Hysteresis ---
    stateHyst = hysteresisState(signal, feedingMin, feedingThreshold);
    totalInteractionsHyst = sum(diff([0; stateHyst]) == 1);
    totalInteractionIntensityHyst = sum(signal(stateHyst)) * dtStep;
    [~, ~, numBoutsHyst, ~, avgBoutDurationHyst, ~, ~, avgTimeToPeakBoutHyst, avgPeakBoutHyst, ~, ~, ~] = ...
        calculateBouts(t, stateHyst, signal, dtStep, gapCutoffSec, cname);
    resultRowsHyst = [resultRowsHyst; {dateStr, dfmID, cname, condition, totalInteractionsHyst, ...
        totalInteractionIntensityHyst, avgPeakBoutHyst, avgTimeToPeakBoutHyst, numBoutsHyst, ...
        avgBoutDurationHyst, maxInteraction}]; %#ok<AGROW>
    conditionValuesHyst(condition) = [conditionValuesHyst(condition); signal(stateHyst)];

    % --- Single threshold ---
    stateFlat = signal > threshold;
    totalInteractionsFlat = sum(diff([0; stateFlat]) == 1);
    totalInteractionIntensityFlat = sum(signal(stateFlat)) * dtStep;
    [~, ~, numBoutsFlat, ~, avgBoutDurationFlat, ~, ~, avgTimeToPeakBoutFlat, avgPeakBoutFlat, ~, ~, ~] = ...
        calculateBouts(t, stateFlat, signal, dtStep, gapCutoffSec, cname);
    resultRowsFlat = [resultRowsFlat; {dateStr, dfmID, cname, condition, totalInteractionsFlat, ...
        totalInteractionIntensityFlat, avgPeakBoutFlat, avgTimeToPeakBoutFlat, numBoutsFlat, ...
        avgBoutDurationFlat, maxInteraction}]; %#ok<AGROW>
    conditionValuesFlat(condition) = [conditionValuesFlat(condition); signal(stateFlat)];

    fprintf('[INFO] %s DFM%d %s (%s): HYST interactions=%d intensity=%.1f bouts=%d | FLAT interactions=%d intensity=%.1f bouts=%d\n', ...
        dateStr, dfmID, cname, condition, totalInteractionsHyst, totalInteractionIntensityHyst, numBoutsHyst, ...
        totalInteractionsFlat, totalInteractionIntensityFlat, numBoutsFlat);
end

%% ---------------------------
%% WRITE HYSTERESIS OUTPUT
%% ---------------------------
metricsTableHyst = cell2table(resultRowsHyst, 'VariableNames', metricNames);
metricsCSVHyst = fullfile(outputDir, 'Metrics_Hysteresis.csv');
writetable(metricsTableHyst, metricsCSVHyst);
fprintf('[SUCCESS] Hysteresis metrics for %d fly/flies saved to: %s\n', height(metricsTableHyst), metricsCSVHyst);

graphDirHyst = fullfile(outputDir, 'Graphs', 'Hysteresis');
plotMetrics(metricsTableHyst, graphDirHyst, 'Hysteresis (compiled)');
plotInteractionHistogram(conditionValuesHyst, conditionOrder, graphDirHyst, 'Hysteresis (compiled)');

%% ---------------------------
%% WRITE SINGLE THRESHOLD OUTPUT
%% ---------------------------
metricsTableFlat = cell2table(resultRowsFlat, 'VariableNames', metricNames);
metricsCSVFlat = fullfile(outputDir, 'Metrics_SingleThreshold.csv');
writetable(metricsTableFlat, metricsCSVFlat);
fprintf('[SUCCESS] SingleThreshold metrics for %d fly/flies saved to: %s\n', height(metricsTableFlat), metricsCSVFlat);

graphDirFlat = fullfile(outputDir, 'Graphs', 'SingleThreshold');
plotMetrics(metricsTableFlat, graphDirFlat, 'SingleThreshold (compiled)');
plotInteractionHistogram(conditionValuesFlat, conditionOrder, graphDirFlat, 'SingleThreshold (compiled)');

%% ---------------------------
%% LOCAL FUNCTIONS
%% ---------------------------
function state = hysteresisState(signal, lowThresh, highThresh)
% Two-level hysteresis: a contiguous run above lowThresh only counts as
% "interacting" if at least one sample within it also exceeds highThresh.
    candidate = signal > lowThresh;
    state = false(size(signal));
    if ~any(candidate)
        return;
    end
    edges = diff([0; candidate; 0]);
    runStarts = find(edges == 1);
    runEnds = find(edges == -1) - 1;
    for r = 1:length(runStarts)
        idx = runStarts(r):runEnds(r);
        if any(signal(idx) > highThresh)
            state(idx) = true;
        end
    end
end

function [boutStarts, boutEnds, numBouts, avgDurationBetweenBouts, avgBoutDuration, avgPctTimeInteracting, avgPctIncreasing, avgTimeToPeakBout, avgPeakBout, avgFracInteractingBout, totalBoutDuration, boutIndexRows] = calculateBouts(t, state, signal, dt, gapCutoff, channel)
% Verbatim from Part5MetricsGeneration.m in the two-Mega pipeline.
% Threshold/signal-agnostic: only consumes t, state, signal.
    upEdges = find(diff([0; state]) == 1);
    downEdges = find(diff([state; 0]) == -1);
    boutStarts = [];
    boutEnds = [];
    if ~isempty(upEdges)
        currBoutStart = t(upEdges(1));
        currBoutEnd = t(downEdges(1));
        for j = 2:length(upEdges)
            if t(upEdges(j)) - currBoutEnd <= gapCutoff
                currBoutEnd = t(downEdges(j));
            else
                boutStarts = [boutStarts; currBoutStart];
                boutEnds = [boutEnds; currBoutEnd];
                currBoutStart = t(upEdges(j));
                currBoutEnd = t(downEdges(j));
            end
        end
        boutStarts = [boutStarts; currBoutStart];
        boutEnds = [boutEnds; currBoutEnd];
    end
    numBouts = length(boutStarts);
    boutDurations = zeros(numBouts, 1);
    pctTimeInteractingBout = zeros(numBouts, 1);
    pctIncreasingBout = zeros(numBouts, 1);
    timeToPeakBout = zeros(numBouts, 1);
    peakValues = zeros(numBouts, 1);
    fracInteractingBout = zeros(numBouts, 1);
    boutIndexRows = {};
    for b = 1:numBouts
        currBoutDuration = boutEnds(b) - boutStarts(b);
        boutDurations(b) = currBoutDuration;
        inBout = (t >= boutStarts(b)) & (t <= boutEnds(b));
        boutState = state(inBout);
        timeInteractingBout = sum(boutState) * dt;
        if currBoutDuration == 0
            pctTimeInteractingBout(b) = 100;
        else
            pctTimeInteractingBout(b) = (timeInteractingBout / currBoutDuration) * 100;
        end
        boutSignal = signal(inBout);
        if length(boutSignal) > 1
            dBout = diff(boutSignal);
            pctIncreasingBout(b) = (sum(dBout > 0) / length(dBout)) * 100;
        else
            pctIncreasingBout(b) = NaN;
        end
        segT = t(inBout);
        [maxVal, maxIdx] = max(boutSignal);
        timeToPeakBout(b) = segT(maxIdx) - segT(1);
        peakValues(b) = maxVal;
        fracInteractingBout(b) = (sum(boutState) / length(boutState)) * 100;
        boutIndexRows = [boutIndexRows; {channel, b, boutStarts(b), boutEnds(b)}];
    end
    if numBouts > 1
        gapBetweenBouts = diff(boutStarts);
        avgDurationBetweenBouts = mean(gapBetweenBouts);
    else
        avgDurationBetweenBouts = NaN;
    end
    if ~isempty(boutDurations)
        avgBoutDuration = mean(boutDurations);
        avgPctTimeInteracting = mean(pctTimeInteractingBout);
        avgPctIncreasing = mean(pctIncreasingBout, 'omitnan');
        avgTimeToPeakBout = mean(timeToPeakBout);
        avgPeakBout = mean(peakValues);
        avgFracInteractingBout = mean(fracInteractingBout);
    else
        avgBoutDuration = NaN;
        avgPctTimeInteracting = NaN;
        avgPctIncreasing = NaN;
        avgTimeToPeakBout = NaN;
        avgPeakBout = NaN;
        avgFracInteractingBout = NaN;
    end
    totalBoutDuration = sum(boutDurations);
end

function plotMetrics(M, graphDir, titlePrefix)
% Grey jittered points + red diamond mean per condition, one PNG per
% metric. Every pairwise unpaired t-test is drawn as a bracket with its
% p-value and significance stars directly on the plot (*** p<0.001,
% ** p<0.01, * p<0.05, ns otherwise) and printed to the console.
    if ~exist(graphDir, 'dir')
        mkdir(graphDir);
    end
    metricNames = {'TotalNumberOfInteractions', 'TotalInteractionIntensity', 'AvgPeakBout', 'AvgTimeToPeakBout', ...
        'TotalBouts', 'AvgBoutDuration', 'MaxInteraction'};
    yLabels = {'Count', 'Intensity (counts x sec)', 'Peak signal (counts)', 'Seconds', ...
        'Count', 'Seconds', 'Peak signal (counts)'};
    conds = unique(M.Condition, 'stable');
    nC = numel(conds);

    for m = 1:numel(metricNames)
        metricName = metricNames{m};
        if ~ismember(metricName, M.Properties.VariableNames)
            continue;
        end

        h = figure('Visible', 'off', 'Color', 'w', 'Name', metricName, 'NumberTitle', 'off');
        hold on;
        groupMeans = nan(nC, 1);
        groupSEMs = nan(nC, 1);
        groupN = zeros(nC, 1);

        for ic = 1:nC
            idx = strcmp(M.Condition, conds{ic});
            y = M.(metricName)(idx);
            y = y(~isnan(y));
            groupN(ic) = numel(y);
            groupMeans(ic) = mean(y, 'omitnan');
            groupSEMs(ic) = std(y, 'omitnan') / sqrt(max(groupN(ic), 1));

            x = ic + 0.08 * randn(numel(y), 1);
            scatter(x, y, 60, 'filled', 'MarkerFaceColor', [0.7 0.7 0.7]);
            plot(ic, groupMeans(ic), 'kd', 'MarkerSize', 12, 'MarkerFaceColor', 'r');
            errorbar(ic, groupMeans(ic), groupSEMs(ic), 'k', 'LineWidth', 1.5, 'CapSize', 12, 'LineStyle', 'none');
        end

        set(gca, 'XLim', [0.5, nC + 0.5], 'XTick', 1:nC, 'XTickLabel', conds, 'FontSize', 16);
        xlabel('Condition', 'FontSize', 18);
        ylabel(yLabels{m}, 'Interpreter', 'none', 'FontSize', 18);
        displayName = regexprep(metricName, '([a-z0-9])([A-Z])', '$1 $2');
        title(sprintf('%s: %s', titlePrefix, displayName), 'Interpreter', 'none', 'FontSize', 18);

        % --- pairwise unpaired t-tests: bracket + p-value + stars on plot ---
        fprintf('\n[METRIC] %s (%s)\n', metricName, titlePrefix);
        for ic = 1:nC
            fprintf('  %s: n=%d, mean=%.3f, SEM=%.3f\n', conds{ic}, groupN(ic), groupMeans(ic), groupSEMs(ic));
        end
        yl = ylim();
        dataTop = yl(2);
        step = max((yl(2) - yl(1)) * 0.10, eps);
        pairCount = 0;
        for ic = 1:nC
            for jc = (ic + 1):nC
                yi = M.(metricName)(strcmp(M.Condition, conds{ic}));
                yj = M.(metricName)(strcmp(M.Condition, conds{jc}));
                yi = yi(~isnan(yi));
                yj = yj(~isnan(yj));
                if numel(yi) > 1 && numel(yj) > 1
                    [~, p] = ttest2(yi, yj);
                    sigStr = significanceStars(p);
                    isSig = p < 0.05;
                    fprintf('  %s vs %s: unpaired t-test p=%.4f (%s, %s)\n', conds{ic}, conds{jc}, p, sigStr, ...
                        ternaryStr(isSig, 'SIGNIFICANT', 'not significant'));

                    pairCount = pairCount + 1;
                    bracketY = dataTop + step * pairCount;
                    plot([ic, ic, jc, jc], [bracketY - step * 0.2, bracketY, bracketY, bracketY - step * 0.2], ...
                        'k-', 'LineWidth', 1.5);
                    text(mean([ic, jc]), bracketY + step * 0.08, sprintf('p=%.4f %s', p, sigStr), ...
                        'HorizontalAlignment', 'center', 'FontSize', 14, 'FontWeight', 'bold', 'Interpreter', 'none');
                end
            end
        end
        if pairCount > 0
            ylim([yl(1), dataTop + step * (pairCount + 1)]);
        end
        hold off;

        snakeName = lower(regexprep(metricName, '([a-z0-9])([A-Z])', '$1_$2'));
        outName = [sprintf('%02d', m) '_' snakeName '.png'];
        saveas(h, fullfile(graphDir, outName), 'png');
        close(h);
    end
    fprintf('[INFO] Saved %d metric plots to: %s\n', numel(metricNames), graphDir);
end

function s = significanceStars(p)
    if p < 0.001
        s = '***';
    elseif p < 0.01
        s = '**';
    elseif p < 0.05
        s = '*';
    else
        s = 'ns';
    end
end

function s = ternaryStr(cond, a, b)
    if cond
        s = a;
    else
        s = b;
    end
end

function plotInteractionHistogram(conditionValues, conditionOrder, graphDir, titlePrefix)
% Pools every baseline-subtracted sample where state==true across all
% flies within each condition (across every merged day), and overlays
% one histogram per condition with mean (solid) and +/-SEM (dashed).
%
% Note: SEM here treats every sample as an independent observation, but
% samples within the same bout are correlated (not independent draws),
% so it understates the true uncertainty. Treat it as a quick visual
% comparison, not a rigorous per-condition error estimate.
    if ~exist(graphDir, 'dir')
        mkdir(graphDir);
    end
    conds = conditionOrder;
    nC = numel(conds);
    colors = lines(max(nC, 2));

    h = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 1200 800]);
    hold on;
    histHandles = gobjects(0);
    legendEntries = {};
    for ic = 1:nC
        vals = conditionValues(conds{ic});
        vals = vals(~isnan(vals));
        if isempty(vals)
            continue;
        end
        hh = histogram(vals, 'Normalization', 'probability', 'FaceColor', colors(ic, :), ...
            'FaceAlpha', 0.45, 'EdgeColor', 'none');
        histHandles(end + 1) = hh; %#ok<AGROW>
        legendEntries{end + 1} = sprintf('%s (n=%d samples)', conds{ic}, numel(vals)); %#ok<AGROW>

        m = mean(vals);
        sem = std(vals) / sqrt(numel(vals));
        xline(m, '-', 'Color', colors(ic, :), 'LineWidth', 3, 'HandleVisibility', 'off');
        xline(m - sem, '--', 'Color', colors(ic, :), 'LineWidth', 1.5, 'HandleVisibility', 'off');
        xline(m + sem, '--', 'Color', colors(ic, :), 'LineWidth', 1.5, 'HandleVisibility', 'off');
        yl = ylim();
        text(m, yl(2) * (0.95 - 0.06 * (ic - 1)), sprintf(' %s mean', conds{ic}), ...
            'Color', colors(ic, :), 'FontSize', 14, 'FontWeight', 'bold', 'Interpreter', 'none');

        fprintf('[HISTOGRAM] %s: n=%d, mean=%.2f, SEM=%.2f\n', conds{ic}, numel(vals), m, sem);
    end
    hold off;
    legend(histHandles, legendEntries, 'Location', 'northeast', 'Box', 'off', 'FontSize', 14);
    xlabel('Baseline-subtracted value during interaction (counts)', 'FontSize', 16);
    ylabel('Probability', 'FontSize', 16);
    title(sprintf('%s: interaction intensity by condition (solid = mean, dashed = +/-SEM)', titlePrefix), ...
        'Interpreter', 'none', 'FontSize', 16);
    set(gca, 'FontSize', 14);
    grid on;

    outName = 'interaction_intensity_histogram_by_condition.png';
    saveas(h, fullfile(graphDir, outName), 'png');
    close(h);
    fprintf('[INFO] Saved condition comparison histogram to: %s\n', fullfile(graphDir, outName));
end
