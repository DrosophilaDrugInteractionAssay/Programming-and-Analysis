clear; clc;
% ============================================================
% FLIC PIPELINE - STEP 1: LOAD, BASELINE, FULL VALIDATION PASS
% ============================================================
% Reads raw FLIC DFM CSVs (DFM{id}_0.csv, DFM{id}_1.csv, ...), computes a
% running-median baseline per well, and saves the per-well raw/baseline/
% signal traces to FLIC_Baselined.mat for Step 2 to consume.
%
% This step is a full, UNFILTERED validation pass over all 48 wells --
% nothing is excluded here. For each well it produces:
%   1) A 3-panel PNG (BaselineQC/DFM{d}_{well}.png):
%        - Raw signal + Baseline overlaid
%        - Raw + Baseline + Baseline-subtracted signal overlaid
%        - Histogram of the baseline-subtracted values during detected
%          interactions (signal(state)), with feedingMin/feedingThreshold
%          marked, so you can see whether the threshold is actually
%          separating a real population from noise for that well.
%   2) The four target metrics (hysteresis-based, same formulas/defaults
%      as Step2_ComputeMetrics_Hysteresis.m), printed to the console and
%      written to Diagnostics.csv.
%
% Use the plots, printed metrics, and Diagnostics.csv together to decide
% what to mark in Labelling.csv's Exclude column. Diagnostics.csv is a
% preview only -- Step 2 recomputes the real Metrics_*.csv after
% exclusions are applied, so the numbers you see here for an excluded
% well never make it into the final analysis.
% ============================================================

%% ---------------------------
%% CONFIGURATION - EDIT THESE
%% ---------------------------
rawDir = 'J:\FLICData\FLICMCU_12_03_2026_09_37';
outputDir = 'J:\FLICData\FLICMCU_12_03_2026_09_37\BarGraphs';

dfmIDs = [1 2 3 4];

% EDIT: assign each DFM's condition label.
dfmConditions = containers.Map({1, 2, 3, 4}, {'CantonSVeh', 'GcgRKOAMPH', 'CantonSAMPH', 'GcgRKOVeh'});

samplesPerSecond = 5;
baselineWindowMinutes = 3;

% Diagnostic metric thresholds -- same defaults as
% Step2_ComputeMetrics_Hysteresis.m. These are for the validation pass
% only; Step 2 has its own copy of these values.
feedingMin = 10;
feedingThreshold = 20;
gapCutoffSec = 5;

qcPlotStartSec = 0;    % restrict QC plots to a time window if the full trace is slow to render
qcPlotEndSec = Inf;    % Inf = plot the whole recording

if ~exist(outputDir, 'dir')
    mkdir(outputDir);
end
qcDir = fullfile(outputDir, 'BaselineQC');
if ~exist(qcDir, 'dir')
    mkdir(qcDir);
end

%% ---------------------------
%% MAIN LOOP OVER DFMS / WELLS
%% ---------------------------
D = struct('ID', {}, 'Condition', {}, 't', {}, 'dt', {}, 'Raw', {}, 'Baseline', {}, 'Signal', {}, 'WellNames', {});
labelRows = {};
diagRows = {};

for d = 1:length(dfmIDs)
    dfmID = dfmIDs(d);
    condition = dfmConditions(dfmID);

    filePattern = fullfile(rawDir, sprintf('DFM%d_*.csv', dfmID));
    files = dir(filePattern);
    if isempty(files)
        fprintf('[WARNING] No files found for DFM%d, skipping.\n', dfmID);
        continue;
    end
    fileNames = {files.name};
    fileNames = natsortfiles_local(fileNames);

    fprintf('[INFO] DFM%d: reading %d file(s): %s\n', dfmID, numel(fileNames), strjoin(fileNames, ', '));

    opts = detectImportOptions(fullfile(rawDir, fileNames{1}));
    opts = setvartype(opts, {'Date', 'Time'}, 'string');

    dfmData = table();
    for f = 1:length(fileNames)
        tmp = readtable(fullfile(rawDir, fileNames{f}), opts);
        dfmData = [dfmData; tmp]; %#ok<AGROW>
    end

    % --- elapsed seconds from Date + Time + MSec ---
    dtFull = datetime(strcat(dfmData.Date, " ", dfmData.Time), 'InputFormat', 'MM/dd/yyyy HH:mm:ss');
    wholeSecElapsed = seconds(dtFull - dtFull(1));
    t = wholeSecElapsed + (dfmData.MSec - dfmData.MSec(1)) / 1000;

    if any(diff(t) <= 0)
        fprintf('[WARNING] DFM%d: time series not strictly increasing (%d non-increasing steps).\n', dfmID, sum(diff(t) <= 0));
    end
    dtStep = mean(diff(t));

    window = baselineWindowMinutes * 60 * samplesPerSecond;
    if mod(window, 2) == 0
        window = window + 1;
    end

    n = height(dfmData);

    fprintf('[INFO] DFM%d: baseline window=%d samples (%.1f min)\n', ...
        dfmID, window, window / samplesPerSecond / 60);

    rawMat = nan(n, 12);
    baselineMat = nan(n, 12);
    signalMat = nan(n, 12);
    wellNames = cell(1, 12);

    if isinf(qcPlotEndSec)
        pIdx = t >= qcPlotStartSec;
    else
        pIdx = (t >= qcPlotStartSec) & (t <= qcPlotEndSec);
    end

    for w = 1:12
        cname = sprintf('W%d', w);
        wellNames{w} = cname;
        if ~ismember(cname, dfmData.Properties.VariableNames)
            fprintf('[WARNING] DFM%d %s: column not found, skipping.\n', dfmID, cname);
            continue;
        end
        raw = dfmData.(cname);
        baseline = medfilt1(raw, window, 'truncate');
        signal = raw - baseline;

        rawMat(:, w) = raw;
        baselineMat(:, w) = baseline;
        signalMat(:, w) = signal;

        % --- diagnostic metrics (hysteresis, unfiltered) ---
        state = hysteresisState(signal, feedingMin, feedingThreshold);
        totalInteractions = sum(diff([0; state]) == 1);
        totalInteractionIntensity = sum(signal(state)) * dtStep;
        [~, ~, numBouts, ~, ~, ~, ~, avgTimeToPeakBout, avgPeakBout, ~, ~, ~] = ...
            calculateBouts(t, state, signal, dtStep, gapCutoffSec, cname);

        fprintf('[INFO] DFM%d %s (%s): interactions=%d intensity=%.1f avgPeak=%.1f avgTimeToPeak=%.2fs bouts=%d\n', ...
            dfmID, cname, condition, totalInteractions, totalInteractionIntensity, avgPeakBout, avgTimeToPeakBout, numBouts);

        diagRows = [diagRows; {dfmID, cname, condition, totalInteractions, ...
            totalInteractionIntensity, avgPeakBout, avgTimeToPeakBout, numBouts}]; %#ok<AGROW>

        % --- QC PLOT (3 panels, short baseline only -- Step 2 handles the
        % Short vs. Long comparison). Numeric metrics live in
        % Diagnostics.csv / Step 2's plots, not on this figure.
        fig = figure('Visible', 'off', 'Color', 'w', 'Position', [100, 100, 1800, 1800]);
        titleFS = 34; labelFS = 30; legendFS = 26; tickFS = 28;

        tHours = t(pIdx) / 3600;

        subplot(3, 1, 1);
        plot(tHours, raw(pIdx), 'b-', 'LineWidth', 1.5, 'DisplayName', 'Raw'); hold on;
        plot(tHours, baseline(pIdx), 'r-', 'LineWidth', 3, 'DisplayName', 'Baseline'); hold off;
        title(sprintf('DFM%d %s (%s) - Raw + Baseline', dfmID, cname, condition), 'Interpreter', 'none', 'FontSize', titleFS);
        xlabel('Time (hours)', 'FontSize', labelFS); ylabel('Raw counts', 'FontSize', labelFS);
        legend('Location', 'northwest', 'Box', 'off', 'FontSize', legendFS);
        grid on;
        formatBigAxes(tickFS);

        subplot(3, 1, 2);
        plot(tHours, raw(pIdx), 'Color', [0.7 0.7 0.7], 'DisplayName', 'Raw'); hold on;
        plot(tHours, baseline(pIdx), 'r-', 'LineWidth', 3, 'DisplayName', 'Baseline');
        plot(tHours, signal(pIdx), 'k-', 'LineWidth', 1.5, 'DisplayName', 'Baseline-subtracted'); hold off;
        title('Baseline-subtracted signal', 'Interpreter', 'none', 'FontSize', titleFS);
        xlabel('Time (hours)', 'FontSize', labelFS); ylabel('Counts', 'FontSize', labelFS);
        legend('Location', 'northwest', 'Box', 'off', 'FontSize', legendFS);
        grid on;
        formatBigAxes(tickFS);

        subplot(3, 1, 3);
        interactionValues = signal(state);
        if isempty(interactionValues)
            text(0.5, 0.5, 'No samples above threshold', 'HorizontalAlignment', 'center', 'FontSize', titleFS);
            axis off;
        else
            histogram(interactionValues, 'FaceColor', [0.2 0.4 0.8]); hold on;
            xline(feedingMin, 'g--', 'LineWidth', 2.5, 'DisplayName', 'feedingMin');
            xline(feedingThreshold, 'r--', 'LineWidth', 2.5, 'DisplayName', 'feedingThreshold');
            hold off;
            legend('Location', 'northeast', 'Box', 'off', 'FontSize', legendFS);
            formatBigAxes(tickFS);
        end
        title(sprintf('Interaction intensity distribution (n=%d)', numel(interactionValues)), ...
            'Interpreter', 'none', 'FontSize', titleFS);
        xlabel('Baseline-subtracted value (counts)', 'FontSize', labelFS); ylabel('Sample count', 'FontSize', labelFS);
        grid on;

        outName = sprintf('DFM%d_%s.png', dfmID, cname);
        saveas(fig, fullfile(qcDir, outName));
        close(fig);

        labelRows = [labelRows; {dfmID, cname, condition, ''}]; %#ok<AGROW>
    end

    fprintf('[INFO] DFM%d: baselined and plotted 12 wells.\n', dfmID);

    idx = numel(D) + 1;
    D(idx).ID = dfmID;
    D(idx).Condition = condition;
    D(idx).t = t;
    D(idx).dt = dtStep;
    D(idx).Raw = rawMat;
    D(idx).Baseline = baselineMat;
    D(idx).Signal = signalMat;
    D(idx).WellNames = wellNames;
end

%% ---------------------------
%% SAVE BASELINED DATA FOR STEP 2
%% ---------------------------
% Saved inside THIS experiment's own outputDir, not next to the scripts.
% A script-relative location was tried earlier but that makes the file
% shared across every experiment you point these scripts at -- switching
% outputDir to a different experiment without re-running Step 1 would
% silently reuse the previous experiment's baselined data. Keeping it in
% outputDir ties it to the specific dataset it belongs to.
matFile = fullfile(outputDir, 'FLIC_Baselined.mat');
save(matFile, 'D', '-v7.3');
fprintf('[SUCCESS] Baselined data for %d DFM(s) saved to: %s\n', numel(D), matFile);

%% ---------------------------
%% WRITE DIAGNOSTICS (UNFILTERED PREVIEW)
%% ---------------------------
diagNames = {'DFM', 'Well', 'Condition', 'TotalNumberOfInteractions', ...
    'TotalInteractionIntensity', 'AvgPeakBout', 'AvgTimeToPeakBout', 'TotalBouts'};
diagTable = cell2table(diagRows, 'VariableNames', diagNames);
diagCSV = fullfile(outputDir, 'Diagnostics.csv');
writetable(diagTable, diagCSV);
fprintf('[INFO] Unfiltered diagnostic metrics for all wells saved to: %s\n', diagCSV);
fprintf('[INFO] This is a preview -- Step 2 recomputes the real metrics after exclusions.\n');

%% ---------------------------
%% WRITE LABELLING TEMPLATE
%% ---------------------------
labellingFile = fullfile(outputDir, 'Labelling.csv');
if ~exist(labellingFile, 'file')
    labelNames = {'DFM', 'Well', 'Condition', 'Exclude'};
    labelTable = cell2table(labelRows, 'VariableNames', labelNames);
    writetable(labelTable, labellingFile);
    fprintf('[INFO] Labelling template written to: %s\n', labellingFile);
    fprintf('[INFO] Review plots in %s and Diagnostics.csv, then put any non-empty value in the Exclude column for wells to drop.\n', qcDir);
else
    fprintf('[INFO] Labelling.csv already exists, not overwritten: %s\n', labellingFile);
end

%% ---------------------------
%% LOCAL FUNCTIONS
%% ---------------------------
function formatBigAxes(tickFS)
% Cuts axis tick labels down to a handful of values and enlarges them,
% since default MATLAB tick density reads as clutter once titles/labels
% are blown up. Also disables MATLAB's automatic power-of-10 exponent
% offset (e.g. showing "1.6667" with a tiny separate "x10^4" label) --
% on a saved PNG that offset text is easy to miss entirely, which reads
% as a wrong/confusing axis rather than a scaled one.
    ax = gca;
    ax.FontSize = tickFS;
    ax.LineWidth = 1.5;
    ax.XAxis.Exponent = 0;
    ax.YAxis.Exponent = 0;
    xl = xlim(ax);
    ax.XTick = round(linspace(xl(1), xl(2), 4), 1);
    yl = ylim(ax);
    ax.YTick = round(linspace(yl(1), yl(2), 3), 1);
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

function sorted = natsortfiles_local(names)
% Sorts DFM{id}_{n}.csv by the trailing numeric index rather than
% lexicographically (so _2 sorts before _10).
    nums = zeros(size(names));
    for i = 1:length(names)
        tok = regexp(names{i}, '_(\d+)\.csv$', 'tokens', 'once');
        if isempty(tok)
            nums(i) = 0;
        else
            nums(i) = str2double(tok{1});
        end
    end
    [~, idx] = sort(nums);
    sorted = names(idx);
end
