
clear all;
% ====================================================
% PHASE 6 - PRE-EXCLUSION LABELING TEMPLATE CREATION + FULL PLOTTING
% ====================================================
%% === READ ME === %%
% This phase creates a labelling template CSV for manual entry.
% Once the CSV is filled, the next phase will use it for detailed processing.
%% ---------------------------
%% === SET BASE DIRECTORY ===
%% ---------------------------
baseDir = '/Users/calebrowe/Documents/FLIXA Analysis/SD WT Fumin/Exp 1/Day 4'
rough_start = 0; % Start time for rough cut (in seconds); set to 0 for full start
rough_end = 15000; % End time for rough cut (in seconds); set to Inf for full end
preProcDir = fullfile(baseDir, 'PreProcessing_Intermediates');
preExDataDir = fullfile(baseDir, 'Pre-Exclusion Data');
preExPlotsDir = fullfile(baseDir, 'Pre-Exclusion Plots');
if ~exist(preExDataDir, 'dir'), mkdir(preExDataDir); end
if ~exist(preExPlotsDir, 'dir'), mkdir(preExPlotsDir); end
%% ---------------------------
%% === LOAD PREPROCESSED CSV ===
%% ---------------------------
preProcFiles = dir(fullfile(preProcDir, 'PreProcessedData.csv'));
if isempty(preProcFiles)
    error('[ERROR] No PreProcessedData CSV file found in %s.', preProcDir);
end
preProcFile = fullfile(preProcDir, preProcFiles(1).name);
fprintf('[INFO] Using preprocessed file: %s\n', preProcFiles(1).name);
T = readtable(preProcFile);
headerNames = T.Properties.VariableNames;
disp('[DEBUG] Loaded headers:');
disp(headerNames');
% Drop Error column if present
if ismember('Error', headerNames)
    T = removevars(T, 'Error');
    headerNames = T.Properties.VariableNames;
    fprintf('[INFO] Dropped Error column.\n');
end
% Extract time and voltage data
time = T{:,1}; % First column is time
cleanedData = T{:,2:end}; % Voltage data
voltageLabels = headerNames(2:end); % Channel names
numChannels = size(cleanedData, 2);
fprintf('[INFO] Detected %d channels.\n', numChannels);
% Debug: Check time range and if strictly increasing
fprintf('[DEBUG] Min time: %f, Max time: %f, Total duration: %f s\n', min(time), max(time), max(time) - min(time));
if any(diff(time) <= 0)
    fprintf('[WARNING] Time vector is not strictly increasing! This may cause issues with indexing.\n');
else
    fprintf('[INFO] Time vector is strictly increasing. Good.\n');
end
dt = time(2) - time(1); % Sampling interval
min_time = min(time);
max_time = max(time);
varnames = [{'Run_Time_s'}, voltageLabels];
cleaned_table = array2table([time, cleanedData], 'VariableNames', varnames);
writetable(cleaned_table, fullfile(preExDataDir, 'CleanedData.csv'));
%% ---------------------------
%% === CREATE LABELLING TEMPLATE CSV IF NOT EXISTS ===
%% ---------------------------
labellingFile = fullfile(baseDir, 'Labelling.csv');
if ~exist(labellingFile, 'file')
    Fly_Numbers = (1:32)';
    Channel__ = repmat({''}, 32, 1);
    Fly_Condition = repmat({''}, 32, 1);
    Start_time = repmat({''}, 32, 1);
    labellingData = table(Fly_Numbers, Channel__, Fly_Condition, Start_time);
    labellingData.Properties.VariableNames = {'Fly Numbers', 'Channel #', 'Fly Condition', 'Start time'};
    writetable(labellingData, labellingFile);
    fprintf('[INFO] Created labelling template: %s\n', labellingFile);
else
    fprintf('[INFO] Labelling CSV already exists: %s\n', labellingFile);
end
%% ---------------------------
%% === BASELINE & INTERACTION ===
%% ---------------------------
dataWithTime = [time, cleanedData];
baselineData = baselineRunMed(dataWithTime); % Assumes baselineRunMed is defined elsewhere
interactionData = cleanedData - baselineData;
%% ---------------------------
%% === SAVE RESULTS ===
%% ---------------------------
varnames = [{'Run_Time_s'}, voltageLabels];
baseline_table = array2table([time, baselineData], 'VariableNames', varnames);
writetable(baseline_table, fullfile(preExDataDir, 'BaselineData.csv'));
varnames = [{'Run_Time_s'}, voltageLabels];
interaction_table = array2table([time, interactionData], 'VariableNames', varnames);
writetable(interaction_table, fullfile(preExDataDir, 'InteractionData.csv'));
%% ---------------------------
%% === COMPUTE ROUGH CUT INDICES FOR PLOTTING ===
%% ---------------------------
effective_start = max(rough_start, min_time);
effective_end = min(rough_end, max_time);
if effective_end <= effective_start
    effective_start = min_time;
    effective_end = max_time;
    fprintf('[WARNING] Invalid rough cut range. Using full data for plotting.\n');
end
start_idx = find(time >= effective_start, 1, 'first');
end_idx = find(time <= effective_end, 1, 'last');
if isempty(start_idx) || isempty(end_idx) || end_idx < start_idx
    start_idx = 1;
    end_idx = length(time);
    fprintf('[WARNING] No data in rough cut range. Using full data for plotting.\n');
end
%% ---------------------------
%% === PLOTTING ROUGH CUT DATA (RAW, BASELINE, INTERACTION) ===
%% ---------------------------
fprintf('[INFO] Plotting and saving each channel (rough cut range)...\n');
plot_time = time(start_idx:end_idx) - time(start_idx);
rough_duration = time(end_idx) - time(start_idx);
plot_cleanedData = cleanedData(start_idx:end_idx, :);
plot_baselineData = baselineData(start_idx:end_idx, :);
plot_interactionData = interactionData(start_idx:end_idx, :);
for ch = 1:numChannels
    label = voltageLabels{ch};
    fprintf('Plotting %s (%d of %d)...\n', label, ch, numChannels);
    % Create figure without displaying it.
    fig = figure('Name', label, 'NumberTitle', 'off', 'Visible', 'off', 'Color', 'w', ...
'Position', [100, 100, 1000, 400]);
    plot_cleaned = plot_cleanedData(:, ch);
    plot_baseline = plot_baselineData(:, ch);
    plot_interaction = plot_interactionData(:, ch);
    % Compute overall y-axis limits
    yAll = [plot_cleaned; plot_baseline; plot_interaction];
    yMin = min(yAll);
    yMax = max(yAll);
if yMax <= yMin
        yMax = yMin + 1e-3;
end
    hold on;
    plot(plot_time, plot_cleaned, 'b-', 'DisplayName', 'Raw', 'LineWidth', 1.5);
    plot(plot_time, plot_baseline, 'r-', 'DisplayName', 'Baseline', 'LineWidth', 1.5);
    plot(plot_time, plot_interaction, 'k-', 'DisplayName', 'Interaction', 'LineWidth', 1.5);
    hold off;
    ylim([yMin yMax]);
    title(sprintf('Channel %s', label), 'Interpreter', 'none', 'FontSize', 18, 'FontWeight', 'bold');
    xlabel('Time (s)', 'FontSize', 16);
    ylabel('Voltage (V)', 'FontSize', 16);
    set(gca, 'FontSize', 14, 'LineWidth', 1.2);
    grid on;
    legend('Location', 'northwest', 'Box', 'off', 'FontSize', 14);
    box on;
    xlim([0 rough_duration]);
    pause(0.05);
    safeLabel = regexprep(label, '[^a-zA-Z0-9_]', '_');
    saveas(fig, fullfile(preExPlotsDir, sprintf('%02d_%s.png', ch, safeLabel)));
    close(fig);
end
fprintf('[INFO] Phase 6 complete. Plots use rough cut time range; saved data remains full.\n');