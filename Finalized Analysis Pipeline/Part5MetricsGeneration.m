clear all;
% ====================================================
% PHASE 8 - DAILY METRICS GENERATION
% ====================================================
% This script calculates both non-bout-based and bout-based metrics from
% baseline-subtracted interaction data across valid flies and
% exports the results in three files:
%
% 1) "Metrics.csv" – a combined fly-level summary that includes:
% Non-bout metrics:
% #1 TotalNumberOfInteractions: Count of transitions from below to above threshold (0.05).
% #2 TotalInteractionDuration: Total time signal is above threshold.
% #3 AvgInteractionDuration: Average duration of continuous interactions.
% #4 TotalInteractionIntensity: Integral of the signal above threshold.
% #5 AvgInteractionIntensity: Average maximum intensity of each interaction.
% #6 AvgPctUpwardSlopes: Average percentage of positive slopes per interaction.
% #7 AvgTimeToPeak: Average time from interaction start to peak.
% #8 MaxInteraction: Overall maximum signal value.
% #9 TimeToFirstInteraction: Time from start until first threshold crossing.
% #10 TotalTimeNotInteracting: Total time signal is below threshold.
% #11 AvgTimeBetweenInteractions: Average time interval between interaction starts.
%
% Bout-based metrics (computed from grouping events within 5 s of each other):
% #12 TotalBouts: Total number of bouts.
% #13 AvgDurationBetweenBouts: Average gap between bout start times.
% #14 AvgBoutDuration: Average duration (bout end minus bout start).
% #15 AvgPctTimeInteracting: Average percentage of time within a bout that the signal is above threshold.
% #16 AvgPctIncreasing: Average percentage of positive-slope samples within a bout.
% #17 AvgTimeToPeakBout: Average time from bout start to peak signal.
% #18 AvgPeakBout: Average peak signal value within bouts.
% #19 AvgFracInteractingBout: Average fraction of samples above threshold within a bout.
% #20 TotalBoutDuration: Cumulative bout duration.
%
% New metrics:
% #21 NumberOfSmallInteractions: Number of interactions where max voltage is between 0.05 and 0.5.
% #22 NumberOfBigInteractions: Number of interactions where max voltage is above 0.5.
% #23 Blips: Number of interactions that last exactly one row (single-sample crossings above threshold).
% #24 InteractionsFirst30Min: Number of interactions starting in the first 1800 seconds.
% #25 InteractionsLast30Min: Number of interactions starting in the last 1800 seconds (from 1800 to end).
%
% Bout-based metrics with 60s gap (1 minute):
% #26 TotalBouts1Min: Total number of bouts with 60s gap cutoff.
% #27 AvgDurationBetweenBouts1Min: Average gap between bout start times (60s gap).
% #28 AvgBoutDuration1Min: Average duration (bout end minus bout start, 60s gap).
% #29 AvgPctTimeInteracting1Min: Average percentage of time within a bout that the signal is above threshold (60s gap).
% #30 AvgPctIncreasing1Min: Average percentage of positive-slope samples within a bout (60s gap).
% #31 AvgTimeToPeakBout1Min: Average time from bout start to peak signal (60s gap).
% #32 AvgPeakBout1Min: Average peak signal value within bouts (60s gap).
% #33 AvgFracInteractingBout1Min: Average fraction of samples above threshold within a bout (60s gap).
% #34 TotalBoutDuration1Min: Cumulative bout duration (60s gap).
%
% 2) "BoutIndex.csv" – per-bout index information for 5s gap bouts including:
% Fly_Numbers, Channel_, BoutIndex, StartTime, EndTime.
%
% 3) "BoutIndex1Min.csv" – per-bout index information for 60s gap bouts including:
% Fly_Numbers, Channel_, BoutIndex, StartTime, EndTime.
%
% All metrics are computed per fly and then combined into one table.
% Flies with invalid entries or '0' in Fly_Condition are excluded.
% Flies are sorted by Fly Numbers (ascending) in the metrics table.
% The time series is checked to be monotonic.
% ====================================================
%% ---------------------------
%% === SET BASE DIRECTORY ===
%% ---------------------------
baseDir = '/Users/calebrowe/Documents/FLIXA Analysis/SD WT Fumin/Exp 1 w Blip Based Exclusion/Day 4';
dayStr = 'Day 4'; % Specify the day here
extractedDataFile = fullfile(baseDir, 'ExtractedData', 'ExtractedData.csv');
labellingFile = fullfile(baseDir, 'Labelling.csv');
%% ---------------------------
%% === LOAD EXTRACTED DATA ===
%% ---------------------------
if ~exist(extractedDataFile, 'file')
    error('[ERROR] ExtractedData.csv not found at: %s', extractedDataFile);
end
extractedData = readtable(extractedDataFile);
t = extractedData.Run_Time_s;
% Check if time series is monotonic
if any(diff(t) <= 0)
    error('[ERROR] Time series is not strictly increasing.');
end
dt = mean(diff(t)); % Average dt (should be uniform)
signalData = table2array(extractedData(:, 2:end)); % All channel columns
channelNames = extractedData.Properties.VariableNames(2:end); % M1 to S16
fprintf('[INFO] Loaded extracted data with time and %d channels.\n', size(signalData, 2));
%% ---------------------------
%% === LOAD LABELLING CSV FOR METADATA ===
%% ---------------------------
if ~exist(labellingFile, 'file')
    error('[ERROR] Labelling.csv not found at: %s', labellingFile);
end
metaData = readtable(labellingFile, 'VariableNamingRule', 'preserve');
% Filter out invalid rows (0 or empty in key columns, drop if Fly Condition is '0' or empty)
validIndices = ~ismissing(metaData.('Channel #')) & ~ismissing(metaData.('Fly Condition')) & ~ismissing(metaData.('Start time')) & ...
    ~strcmp(metaData.('Channel #'), '0') & ~strcmp(metaData.('Fly Condition'), '0') & ~strcmp(metaData.('Start time'), '0') & ...
    ~strcmp(metaData.('Channel #'), '') & ~strcmp(metaData.('Fly Condition'), '') & ~strcmp(metaData.('Start time'), '');
metaData = metaData(validIndices, :);
numValidFlies = height(metaData);
if numValidFlies == 0
    error('[ERROR] No valid flies found in Labelling.csv.');
end
% Sort by Fly Numbers
[~, sortIdx] = sort(metaData.('Fly Numbers'));
metaData = metaData(sortIdx, :);
fprintf('[INFO] Loaded and sorted metadata for %d valid flies.\n', numValidFlies);
%% ---------------------------
%% === CONFIGURATION VARIABLES ===
%% ---------------------------
threshold = 0.05; % Voltage threshold for detecting interactions
smallMax = 0.5; % Threshold for small/big interactions
first30Min = 1800; % First 30 minutes in seconds
gapCutoff5s = 5; % 5s gap for standard bouts
gapCutoff1min = 60; % 60s gap for 1min bouts
% Define metric names for the fly-level summary
metricNames = {'Fly_Numbers', 'Channel_#', 'Fly_Condition', 'Day', ...
'1TotalNumberOfInteractions', '2TotalInteractionDuration', '3AvgInteractionDuration', ...
'4TotalInteractionIntensity', '5AvgInteractionIntensity', '6AvgPctUpwardSlopes', ...
'7AvgTimeToPeak', '8MaxInteraction', '9TimeToFirstInteraction', '10TotalTimeNotInteracting', ...
'11AvgTimeBetweenInteractions', '12TotalBouts', '13AvgDurationBetweenBouts', '14AvgBoutDuration', ...
'15AvgPctTimeInteracting', '16AvgPctIncreasing', '17AvgTimeToPeakBout', '18AvgPeakBout', ...
'19AvgFracInteractingBout', '20TotalBoutDuration', '21NumberOfSmallInteractions', ...
'22NumberOfBigInteractions', '23Blips', '24InteractionsFirst30Min', '25InteractionsLast30Min', ...
'26TotalBouts1Min', '27AvgDurationBetweenBouts1Min', '28AvgBoutDuration1Min', ...
'29AvgPctTimeInteracting1Min', '30AvgPctIncreasing1Min', '31AvgTimeToPeakBout1Min', ...
'32AvgPeakBout1Min', '33AvgFracInteractingBout1Min', '34TotalBoutDuration1Min'};
% Prepare cell arrays for combined metrics and bout index information
combinedMetrics = cell(numValidFlies, numel(metricNames));
boutIndexRows5s = {}; % For 5s gaps
boutIndexRows1min = {}; % For 60s gaps
%% ---------------------------
%% === MAIN PROCESS LOOP ===
%% ---------------------------
for i = 1:numValidFlies
    flyNumbers = metaData.('Fly Numbers')(i);
    channel_ = metaData.('Channel #'){i};
    flyCondition = metaData.('Fly Condition'){i};
    % Find channel index in extractedData
    channelIdx = find(strcmp(channelNames, channel_));
    if isempty(channelIdx)
        fprintf('[WARNING] Skipping Fly %d: Channel %s not found in ExtractedData.csv.\n', flyNumbers, channel_);
        continue;
    end
    signal = signalData(:, channelIdx);
    %% Non-Bout Metrics Calculations
    state = signal > threshold;
    totalInteractions = sum(diff([0; state]) == 1);
    totalInteractionDuration = sum(state) * dt;
    interactionStarts = find(diff([0; state]) == 1);
    interactionEnds = find(diff([state; 0]) == -1);
    if isempty(interactionStarts)
        avgInteractionDuration = NaN;
        numberOfSmallInteractions = 0;
        numberOfBigInteractions = 0;
        blips = 0;
        interactionsFirst30Min = 0;
        interactionsLast30Min = 0;
    else
        durations = t(interactionEnds) - t(interactionStarts) + dt;
        avgInteractionDuration = mean(durations);
        maxInts = zeros(length(interactionStarts), 1);
        for j = 1:length(interactionStarts)
            segment = signal(interactionStarts(j):interactionEnds(j));
            maxInts(j) = max(segment);
        end
        numberOfSmallInteractions = sum(maxInts > threshold & maxInts <= smallMax);
        numberOfBigInteractions = sum(maxInts > smallMax);
        blips = sum(durations <= dt);
        startTimes = t(interactionStarts);
        interactionsFirst30Min = sum(startTimes <= first30Min);
        interactionsLast30Min = sum(startTimes > (t(end) - first30Min));
    end
    totalInteractionIntensity = sum(signal(state)) * dt;
    if isempty(interactionStarts)
        avgInteractionIntensity = NaN;
    else
        avgInteractionIntensity = mean(maxInts);
    end
    if isempty(interactionStarts)
        avgPctUpwardSlopes = NaN;
    else
        pctUpward = zeros(length(interactionStarts), 1);
        for j = 1:length(interactionStarts)
            segment = signal(interactionStarts(j):interactionEnds(j));
            dSegment = diff(segment);
            if isempty(dSegment)
                pctUpward(j) = NaN;
            else
                pctUpward(j) = (sum(dSegment > 0) / length(dSegment)) * 100;
            end
        end
        avgPctUpwardSlopes = mean(pctUpward, 'omitnan');
    end
    if isempty(interactionStarts)
        avgTimeToPeak = NaN;
    else
        timeToPeak = zeros(length(interactionStarts), 1);
        for j = 1:length(interactionStarts)
            segment = signal(interactionStarts(j):interactionEnds(j));
            [~, maxIdx] = max(segment);
            timeToPeak(j) = t(interactionStarts(j) + maxIdx - 1) - t(interactionStarts(j));
        end
        avgTimeToPeak = mean(timeToPeak);
    end
    maxInteraction = max(signal);
    if any(state)
        timeToFirstInteraction = t(find(state, 1, 'first'));
    else
        timeToFirstInteraction = NaN;
    end
    totalTimeNotInteracting = sum(~state) * dt;
    if length(interactionStarts) < 2
        avgTimeBetweenInteractions = NaN;
    else
        intervals = diff(t(interactionStarts));
        avgTimeBetweenInteractions = mean(intervals);
    end
    %% Bout-Based Metrics Calculations (5s gap)
    [boutStarts5s, boutEnds5s, numBouts5s, avgDurationBetweenBouts5s, avgBoutDuration5s, avgPctTimeInteracting5s, avgPctIncreasing5s, avgTimeToPeakBout5s, avgPeakBout5s, avgFracInteractingBout5s, totalBoutDuration5s, boutIndexRows5sTemp] = calculateBouts(t, state, signal, dt, gapCutoff5s, channel_);
    boutIndexRows5s = [boutIndexRows5s; boutIndexRows5sTemp];
    %% Bout-Based Metrics Calculations (60s gap)
    [boutStarts1min, boutEnds1min, numBouts1min, avgDurationBetweenBouts1min, avgBoutDuration1min, avgPctTimeInteracting1min, avgPctIncreasing1min, avgTimeToPeakBout1min, avgPeakBout1min, avgFracInteractingBout1min, totalBoutDuration1min, boutIndexRows1minTemp] = calculateBouts(t, state, signal, dt, gapCutoff1min, channel_);
    boutIndexRows1min = [boutIndexRows1min; boutIndexRows1minTemp];
    %% Combine Metrics for This Fly
    combinedMetrics{i, 1} = flyNumbers;
    combinedMetrics{i, 2} = channel_;
    combinedMetrics{i, 3} = flyCondition;
    combinedMetrics{i, 4} = dayStr;
    combinedMetrics{i, 5} = totalInteractions;
    combinedMetrics{i, 6} = totalInteractionDuration;
    combinedMetrics{i, 7} = avgInteractionDuration;
    combinedMetrics{i, 8} = totalInteractionIntensity;
    combinedMetrics{i, 9} = avgInteractionIntensity;
    combinedMetrics{i, 10} = avgPctUpwardSlopes;
    combinedMetrics{i, 11} = avgTimeToPeak;
    combinedMetrics{i, 12} = maxInteraction;
    combinedMetrics{i, 13} = timeToFirstInteraction;
    combinedMetrics{i, 14} = totalTimeNotInteracting;
    combinedMetrics{i, 15} = avgTimeBetweenInteractions;
    combinedMetrics{i, 16} = numBouts5s;
    combinedMetrics{i, 17} = avgDurationBetweenBouts5s;
    combinedMetrics{i, 18} = avgBoutDuration5s;
    combinedMetrics{i, 19} = avgPctTimeInteracting5s;
    combinedMetrics{i, 20} = avgPctIncreasing5s;
    combinedMetrics{i, 21} = avgTimeToPeakBout5s;
    combinedMetrics{i, 22} = avgPeakBout5s;
    combinedMetrics{i, 23} = avgFracInteractingBout5s;
    combinedMetrics{i, 24} = totalBoutDuration5s;
    combinedMetrics{i, 25} = numberOfSmallInteractions;
    combinedMetrics{i, 26} = numberOfBigInteractions;
    combinedMetrics{i, 27} = blips;
    combinedMetrics{i, 28} = interactionsFirst30Min;
    combinedMetrics{i, 29} = interactionsLast30Min;
    combinedMetrics{i, 30} = numBouts1min;
    combinedMetrics{i, 31} = avgDurationBetweenBouts1min;
    combinedMetrics{i, 32} = avgBoutDuration1min;
    combinedMetrics{i, 33} = avgPctTimeInteracting1min;
    combinedMetrics{i, 34} = avgPctIncreasing1min;
    combinedMetrics{i, 35} = avgTimeToPeakBout1min;
    combinedMetrics{i, 36} = avgPeakBout1min;
    combinedMetrics{i, 37} = avgFracInteractingBout1min;
    combinedMetrics{i, 38} = totalBoutDuration1min;
end
%% ---------------------------
%% === EXPORT METRICS RESULTS ===
%% ---------------------------
finalMetricsTable = cell2table(combinedMetrics, 'VariableNames', metricNames);
metricsCSV = fullfile(baseDir, 'Metrics.csv');
writetable(finalMetricsTable, metricsCSV);
fprintf('[INFO] Combined fly-level metrics saved to: %s\n', metricsCSV);
boutIndexNames = {'Channel', 'BoutIndex', 'StartTime', 'EndTime'};
if isempty(boutIndexRows5s)
    boutIndexTable5s = cell2table(cell(0,4), 'VariableNames', boutIndexNames);
else
    boutIndexTable5s = cell2table(boutIndexRows5s, 'VariableNames', boutIndexNames);
end
boutIndexCSV5s = fullfile(baseDir, 'BoutIndex.csv');
writetable(boutIndexTable5s, boutIndexCSV5s);
fprintf('[INFO] Bout index (5s) information saved to: %s\n', boutIndexCSV5s);
if isempty(boutIndexRows1min)
    boutIndexTable1min = cell2table(cell(0,4), 'VariableNames', boutIndexNames);
else
    boutIndexTable1min = cell2table(boutIndexRows1min, 'VariableNames', boutIndexNames);
end
boutIndexCSV1min = fullfile(baseDir, 'BoutIndex1Min.csv');
writetable(boutIndexTable1min, boutIndexCSV1min);
fprintf('[INFO] Bout index (1min) information saved to: %s\n', boutIndexCSV1min);
fprintf('[SUCCESS] Phase 8 complete. Metrics and bout index data exported.\n');
%% ---------------------------
%% === FUNCTION FOR BOUT CALCULATIONS ===
%% ---------------------------
function [boutStarts, boutEnds, numBouts, avgDurationBetweenBouts, avgBoutDuration, avgPctTimeInteracting, avgPctIncreasing, avgTimeToPeakBout, avgPeakBout, avgFracInteractingBout, totalBoutDuration, boutIndexRows] = calculateBouts(t, state, signal, dt, gapCutoff, channel)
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