clear; clc;
% ============================================================
% FLIC PIPELINE - STEP 2 (HYSTERESIS VARIANT): METRICS
% ============================================================
% Reads FLIC_Baselined.mat (written by Step1_LoadAndBaseline.m) and
% Labelling.csv. Fill in the Exclude column (any non-empty value) for
% wells you rejected after reviewing the QC plots in BaselineQC/, then
% run this script. Applies a TWO-LEVEL HYSTERESIS threshold to detect
% interactions and computes four per-fly metrics for every well NOT
% excluded:
%
%   TotalNumberOfInteractions - count of upward threshold crossings
%   TotalInteractionIntensity - sum(signal(state))*dt, area under curve
%   AvgInteractionIntensity   - mean area under curve, one AUC per individual
%                               interaction (i.e. per up/down threshold
%                               crossing, before bouts are merged)
%   AvgBoutIntensity          - mean area under curve, one AUC per bout
%                               (interactions within gapCutoffSec merged first)
%   AvgFracInteractingBout    - metric #19 from Part5MetricsGeneration.m: mean,
%                               across bouts, of the fraction of samples within
%                               a bout that are above threshold
%   AvgPeakBout               - mean of each bout's own peak signal value
%   AvgTimeToPeakBout         - mean of each bout's own time-to-peak
%   AvgBoutDuration           - mean bout duration (bout end minus start)
%   MaxInteraction            - overall maximum signal value for the well
%
% A sample only enters `state` if it belongs to a contiguous run that
% clears feedingMin AND that run contains at least one sample above
% feedingThreshold. Compare against
% Step2_ComputeMetrics_SingleThreshold.m, which uses a flat cutoff
% instead. Formulas are taken directly from Part5MetricsGeneration.m
% (metrics #1, #4, #8, #14, #17, #18) in the two-Mega pipeline.
%
% Writes Metrics_Hysteresis.csv and a condition comparison PNG per
% metric (grey points + red mean, unpaired t-test with significance
% stars) to Graphs/Hysteresis/.
% ============================================================

%% ---------------------------
%% CONFIGURATION - EDIT THESE
%% ---------------------------
outputDir = 'J:\FLICData\FLICMCU_12_03_2026_09_37\BarGraphs';
% FLIC_Baselined.mat lives inside THIS experiment's outputDir (written
% there by Step1_LoadAndBaseline.m) -- NOT next to the scripts. A
% script-relative location was tried before but that shares one file
% across every experiment these scripts are pointed at, so switching
% outputDir without re-running Step 1 silently reuses stale data.
matFile = fullfile(outputDir, 'FLIC_Baselined.mat');
labellingCSV = fullfile(outputDir, 'Labelling.csv');

feedingMin = 10;       % low bar: candidate interaction
feedingThreshold = 20; % high bar: must be exceeded somewhere in the run to confirm
gapCutoffSec = 5;      % bouts merge if the gap between them is less than this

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
%% MAIN LOOP OVER DFMS / WELLS
%% ---------------------------
metricNames = {'DFM', 'Well', 'Condition', 'TotalNumberOfInteractions', ...
    'TotalInteractionIntensity', 'AvgInteractionIntensity', 'AvgBoutIntensity', ...
    'AvgPeakBout', 'AvgTimeToPeakBout', 'TotalBouts', ...
    'AvgBoutDuration', 'AvgFracInteractingBout', 'MaxInteraction'};
resultRows = {};
conditionValues = containers.Map('KeyType', 'char', 'ValueType', 'any');
conditionOrder = {}; % containers.Map.keys() sorts alphabetically -- track
                      % first-seen order explicitly so plot colors are
                      % assigned consistently (matches plotMetrics' order)

for d = 1:numel(D)
    dfmID = D(d).ID;
    condition = D(d).Condition;
    t = D(d).t;
    dtStep = D(d).dt;

    for w = 1:12
        cname = D(d).WellNames{w};
        if isempty(cname) || all(isnan(D(d).Signal(:, w)))
            continue;
        end
        if height(L) > 0 && any(L.DFM == dfmID & strcmp(L.Well, cname))
            fprintf('[INFO] DFM%d %s: excluded, skipping.\n', dfmID, cname);
            continue;
        end

        signal = D(d).Signal(:, w);
        state = hysteresisState(signal, feedingMin, feedingThreshold);

        totalInteractions = sum(diff([0; state]) == 1);
        totalInteractionIntensity = sum(signal(state)) * dtStep;
        maxInteraction = max(signal);

        [~, ~, numBouts, ~, avgBoutDuration, ~, ~, avgTimeToPeakBout, avgPeakBout, avgFracInteractingBout, ~, ~, ...
            avgInteractionIntensity, avgBoutIntensity] = ...
            calculateBouts(t, state, signal, dtStep, gapCutoffSec, cname);

        fprintf('[INFO] DFM%d %s (%s): interactions=%d intensity=%.1f avgIntxnIntensity=%.1f avgBoutIntensity=%.1f avgPeak=%.1f avgTimeToPeak=%.2fs bouts=%d avgBoutDur=%.2fs avgFracInteractingBout=%.1f%% maxInteraction=%.1f\n', ...
            dfmID, cname, condition, totalInteractions, totalInteractionIntensity, avgInteractionIntensity, avgBoutIntensity, avgPeakBout, avgTimeToPeakBout, numBouts, avgBoutDuration, avgFracInteractingBout, maxInteraction);

        resultRows = [resultRows; {dfmID, cname, condition, totalInteractions, ...
            totalInteractionIntensity, avgInteractionIntensity, avgBoutIntensity, ...
            avgPeakBout, avgTimeToPeakBout, numBouts, ...
            avgBoutDuration, avgFracInteractingBout, maxInteraction}]; %#ok<AGROW>

        if ~isKey(conditionValues, condition)
            conditionValues(condition) = [];
            conditionOrder{end + 1} = condition; %#ok<AGROW>
        end
        conditionValues(condition) = [conditionValues(condition); signal(state)];
    end
end

metricsTable = cell2table(resultRows, 'VariableNames', metricNames);
metricsCSV = fullfile(outputDir, 'Metrics_Hysteresis.csv');
writetable(metricsTable, metricsCSV);
fprintf('[SUCCESS] Metrics for %d well(s) saved to: %s\n', height(metricsTable), metricsCSV);

graphDir = fullfile(outputDir, 'Graphs', 'Hysteresis');
plotMetrics(metricsTable, graphDir, 'Hysteresis');
plotInteractionHistogram(conditionValues, conditionOrder, graphDir, 'Hysteresis');
plotInteractionCountHistogram(conditionValues, conditionOrder, graphDir, 'Hysteresis');

%% ---------------------------
%% LOCAL FUNCTIONS
%% ---------------------------
function plotMetrics(M, graphDir, titlePrefix)
% Grey jittered points + red diamond mean per condition, one PNG per
% metric. Every pairwise unpaired t-test is drawn as a bracket with its
% p-value and significance stars directly on the plot (*** p<0.001,
% ** p<0.01, * p<0.05, ns otherwise) and printed to the console.
    if ~exist(graphDir, 'dir')
        mkdir(graphDir);
    end
    metricNames = {'TotalNumberOfInteractions', 'TotalInteractionIntensity', ...
        'AvgInteractionIntensity', 'AvgBoutIntensity', 'AvgPeakBout', 'AvgTimeToPeakBout', ...
        'TotalBouts', 'AvgBoutDuration', 'AvgFracInteractingBout', 'MaxInteraction'};
    yLabels = {'Count', 'Intensity (counts x sec)', 'Intensity (counts x sec)', ...
        'Intensity (counts x sec)', 'Peak signal (counts)', 'Seconds', ...
        'Count', 'Seconds', 'Percent (%)', 'Peak signal (counts)'};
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
% Pools every baseline-subtracted sample where state==true (same
% population as the per-well histogram in Step1_LoadAndBaseline.m)
% across all included wells within each condition, and overlays one
% histogram per condition with mean (solid) and +/-SEM (dashed) marked.
%
% Note: SEM here treats every sample as an independent observation, but
% samples within the same bout are correlated (not independent draws),
% so it understates the true uncertainty. Treat it as a quick visual
% comparison, not a rigorous per-condition error estimate -- a bout- or
% fly-level statistic would be more defensible for actual inference.
    if ~exist(graphDir, 'dir')
        mkdir(graphDir);
    end
    % conditionOrder (first-seen order), NOT keys(conditionValues) --
    % containers.Map.keys() sorts alphabetically, which silently
    % reassigns colors/ordering (e.g. "AMPH" before "VEH") and doesn't
    % match the order conditions appear anywhere else in the pipeline.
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
        % Mean/SEM markers excluded from the legend (HandleVisibility off)
        % so they don't get mismatched to the wrong label; colors already
        % tie them back to their histogram, and text labels the mean line.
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

function plotInteractionCountHistogram(conditionValues, conditionOrder, graphDir, titlePrefix)
% Same pooled population as plotInteractionHistogram (every
% baseline-subtracted sample where state==true, across all included
% wells within each condition), but bars show raw sample COUNTS instead
% of within-condition probability. Unlike the probability version, bar
% heights here are directly comparable to "how many interaction-samples
% happened", but are NOT normalized for different n or recording length
% between conditions -- a condition with more wells/longer recordings
% will have taller bars even if per-fly behavior is identical.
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
        hh = histogram(vals, 'Normalization', 'count', 'FaceColor', colors(ic, :), ...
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
    end
    hold off;
    legend(histHandles, legendEntries, 'Location', 'northeast', 'Box', 'off', 'FontSize', 14);
    xlabel('Baseline-subtracted value during interaction (counts)', 'FontSize', 16);
    ylabel('Number of samples', 'FontSize', 16);
    title(sprintf('%s: interaction frequency by condition (solid = mean, dashed = +/-SEM)', titlePrefix), ...
        'Interpreter', 'none', 'FontSize', 16);
    set(gca, 'FontSize', 14);
    grid on;

    outName = 'interaction_frequency_histogram_by_condition.png';
    saveas(h, fullfile(graphDir, outName), 'png');
    close(h);
    fprintf('[INFO] Saved condition comparison frequency histogram to: %s\n', fullfile(graphDir, outName));
end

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

function [boutStarts, boutEnds, numBouts, avgDurationBetweenBouts, avgBoutDuration, avgPctTimeInteracting, avgPctIncreasing, avgTimeToPeakBout, avgPeakBout, avgFracInteractingBout, totalBoutDuration, boutIndexRows, avgInteractionIntensity, avgBoutIntensity] = calculateBouts(t, state, signal, dt, gapCutoff, channel)
% Extended from Part5MetricsGeneration.m in the two-Mega pipeline: the
% original 12 outputs are verbatim, avgInteractionIntensity and
% avgBoutIntensity were added on top and have no equivalent there.
% Threshold/signal-agnostic: only consumes t, state, signal.
    upEdges = find(diff([0; state]) == 1);
    downEdges = find(diff([state; 0]) == -1);

    % Per-interaction AUC (one value per raw up/down crossing, i.e. BEFORE
    % bouts merge nearby interactions together).
    interactionIntensities = zeros(length(upEdges), 1);
    for k = 1:length(upEdges)
        idx = upEdges(k):downEdges(k);
        interactionIntensities(k) = sum(signal(idx)) * dt;
    end
    if ~isempty(interactionIntensities)
        avgInteractionIntensity = mean(interactionIntensities);
    else
        avgInteractionIntensity = NaN;
    end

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
    boutIntensities = zeros(numBouts, 1);
    boutIndexRows = {};
    for b = 1:numBouts
        currBoutDuration = boutEnds(b) - boutStarts(b);
        boutDurations(b) = currBoutDuration;
        inBout = (t >= boutStarts(b)) & (t <= boutEnds(b));
        boutState = state(inBout);
        timeInteractingBout = sum(boutState) * dt;
        boutIntensities(b) = sum(signal(inBout & state)) * dt;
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
        avgBoutIntensity = mean(boutIntensities);
    else
        avgBoutDuration = NaN;
        avgPctTimeInteracting = NaN;
        avgPctIncreasing = NaN;
        avgTimeToPeakBout = NaN;
        avgPeakBout = NaN;
        avgFracInteractingBout = NaN;
        avgBoutIntensity = NaN;
    end
    totalBoutDuration = sum(boutDurations);
end
