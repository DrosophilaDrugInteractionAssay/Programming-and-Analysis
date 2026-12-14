clear all;
% ====================================================
% PHASE 7 - EXTRACTION AND INTERACTION PLOTTING WITH LABELS
% ====================================================
% Scroll down to define custom condition labels if needed!
%% === READ ME === %%
% This phase loads the labelling CSV and uses it to extract and plot interaction data per fly.
% Assumes Labelling.csv has been filled with Channel # (e.g., 'M1'), Fly Condition (string), and Start time (numeric).
% Skips rows with blank or 'none' in Channel # or Fly Condition.
% For rows with 0 in Channel #, Fly Condition, and Start time, saves placeholder data but skips plotting.
%% ---------------------------
%% === SET BASE DIRECTORY ===
%% ---------------------------
baseDir = '/Users/calebrowe/Documents/FLIXA Analysis/SD WT Fumin/Exp 1 w Blip Based Exclusion/Day 4';
dayStr = 'Day 4'; % Specify the day here
preExDataDir = fullfile(baseDir, 'Pre-Exclusion Data');
extractedDataDir = fullfile(baseDir, 'ExtractedData');
extractedPlotsDir = fullfile(baseDir, 'ExtractedPlots');
if ~exist(extractedDataDir, 'dir'), mkdir(extractedDataDir); end
if ~exist(extractedPlotsDir, 'dir'), mkdir(extractedPlotsDir); end
%% ---------------------------
%% === LOAD INTERACTION DATA ===
%% ---------------------------
interaction_table = readtable(fullfile(preExDataDir, 'InteractionData.csv'));
time = interaction_table{:,1};
interactionData = interaction_table{:,2:end};
voltageLabels = interaction_table.Properties.VariableNames(2:end);
numChannels = length(voltageLabels);
fprintf('[INFO] Loaded interaction data with %d channels.\n', numChannels);
min_time = min(time);
max_time = max(time);
dt = time(2) - time(1); % Sampling interval
%% ---------------------------
%% === LOAD LABELLING CSV ===
%% ---------------------------
labellingFile = fullfile(baseDir, 'Labelling.csv');
if ~exist(labellingFile, 'file')
    error('[ERROR] Labelling CSV not found: %s. Please create and fill it first.', labellingFile);
end
labellingData = readtable(labellingFile, 'VariableNamingRule', 'preserve');
fprintf('[INFO] Loaded labelling from: %s\n', labellingFile);
%% ---------------------------
%% === INITIALIZE FOR COMBINED DATA ===
%% ---------------------------
interactionDuration = 3600;
sub_interactions = cell(1, numChannels); % Cell to hold extracted data per channel
lengths = zeros(1, numChannels);
%% ---------------------------
%% === PROCESS EACH FLY ===
%% ---------------------------
for row = 1:height(labellingData)
    flyNum = labellingData{row, 'Fly Numbers'};
    channelLabel = string(labellingData{row, 'Channel #'});
    flyCondition = string(labellingData{row, 'Fly Condition'});
    start_time_str = string(labellingData{row, 'Start time'});
if channelLabel == "0" && flyCondition == "0" && start_time_str == "0"
        is_placeholder = true;
        channelIdx = flyNum;
        conditionStr = "Excluded";
        channelLabel = "none";
        start_time = 0;
else
        is_placeholder = false;
if channelLabel == "" || channelLabel == "none" || channelLabel == "0" || flyCondition == "" || flyCondition == "0" || start_time_str == "" || start_time_str == "0"
            fprintf('[WARNING] Skipping Fly %d: Invalid channel, condition, or start time.\n', flyNum);
continue;
end
        start_time = str2double(start_time_str);
if isnan(start_time)
            fprintf('[WARNING] Skipping Fly %d: Invalid start time "%s".\n', flyNum, start_time_str);
continue;
end
        conditionStr = flyCondition;
if startsWith(channelLabel, "M")
            channelIdx = str2double(channelLabel.extractAfter(1));
elseif startsWith(channelLabel, "S")
            channelIdx = str2double(channelLabel.extractAfter(1)) + 16;
else
            fprintf('[WARNING] Skipping Fly %d: Invalid channel label "%s".\n', flyNum, channelLabel);
continue;
end
if isnan(channelIdx) || isempty(channelIdx)
            fprintf('[WARNING] Skipping Fly %d: Invalid channel number in label "%s".\n', flyNum, channelLabel);
continue;
end
end
if is_placeholder
    continue;
end
if channelIdx < 1 || channelIdx > numChannels
        fprintf('[WARNING] Skipping Fly %d: Channel index %d out of range.\n', flyNum, channelIdx);
continue;
end
% Find start and end indices
    effective_start = max(start_time, min_time);
    start_idx = find(time >= effective_start, 1, 'first');
    if isempty(start_idx)
        fprintf('[WARNING] Skipping Fly %d: No data after start time %.2f.\n', flyNum, start_time);
        continue;
    end
    end_time = effective_start + interactionDuration;
    end_idx = find(time <= end_time, 1, 'last');
    if isempty(end_idx) || end_idx < start_idx
        fprintf('[WARNING] Insufficient data for Fly %d: Using available up to end.\n', flyNum);
        end_idx = length(time);
    end
    actual_duration = time(end_idx) - time(start_idx);
    if actual_duration < interactionDuration - 2*dt
        titleSuffix = ' (Insufficient Data)';
        fprintf('[WARNING] Insufficient data for Fly %d: Only %.0f s available.\n', flyNum, actual_duration);
    else
        titleSuffix = '';
    end
    % Extract sub-data and reset time
    sub_time = time(start_idx:end_idx) - time(start_idx);
    sub_interaction = interactionData(start_idx:end_idx, channelIdx);
    % Set negatives to 0
    sub_interaction(sub_interaction < 0) = 0;
    sub_interactions{channelIdx} = sub_interaction;
    lengths(channelIdx) = length(sub_interaction);
    % Plot if not placeholder
    if ~is_placeholder
        fig = figure('Name', sprintf('Fly %d %s', flyNum, conditionStr), 'NumberTitle', 'off', 'Visible', 'off', ...
            'Color', 'w', 'Position', [100, 100, 1000, 400]);
        plot(sub_time, sub_interaction, 'b-', 'DisplayName', 'Interaction', 'LineWidth', 1.5);
        ylim([0 4]);
        xlim([0 interactionDuration]);
        xticks(0:300:3600);
        set(gca, 'XMinorTick', 'on', 'FontSize', 14, 'LineWidth', 1.2);
        xr = get(gca, 'XRuler');
        xr.MinorTickValues = 0:75:3600;
        title(sprintf('Fly %d %s %s%s', flyNum, conditionStr, dayStr, titleSuffix), ...
            'Interpreter', 'none', 'FontSize', 18, 'FontWeight', 'bold');
        xlabel('Time (s)', 'FontSize', 16);
        ylabel('Voltage (V)', 'FontSize', 16);
        grid on;
        legend('Location', 'northwest', 'Box', 'off', 'FontSize', 14);
        box on;
        pause(0.05);
        safePlotLabel = sprintf('Fly%d_%s_%s', flyNum, regexprep(conditionStr, '[^a-zA-Z0-9_]', '_'), regexprep(dayStr, '[^a-zA-Z0-9_]', '_'));
        saveas(fig, fullfile(extractedPlotsDir, sprintf('%s.png', safePlotLabel)));
        close(fig);
    end
end
%% ---------------------------
%% === ASSEMBLE COMBINED DATA ===
%% ---------------------------
valid_lengths = lengths(lengths > 0);
if ~isempty(valid_lengths) && (max(valid_lengths) - min(valid_lengths) > 30)
    error('[ERROR] Extracted data lengths differ by more than 30 rows: max=%d, min=%d', max(valid_lengths), min(valid_lengths));
end
max_len = max(lengths);
if max_len == 0
    error('[ERROR] No data extracted for any channel.');
end
extracted_data = nan(max_len, numChannels);
for ch = 1:numChannels
    if lengths(ch) > 0
        extracted_data(1:lengths(ch), ch) = sub_interactions{ch};
    end
end
% Replace NaNs with 0s for saving
extracted_data(isnan(extracted_data)) = 0;
% Common time
sub_time = (0:(max_len-1))' * dt;
% Hardcode variable names
varnames = {'Run_Time_s'};
for ch=1:16
    varnames = [varnames, sprintf('M%d', ch)];
end
for ch=1:16
    varnames = [varnames, sprintf('S%d', ch)];
end
% Create table
extracted_table = array2table([sub_time, extracted_data], 'VariableNames', varnames);
% Save combined CSV
extracted_csv = fullfile(extractedDataDir, 'ExtractedData.csv');
writetable(extracted_table, extracted_csv);
fprintf('[INFO] Combined extracted data saved to: %s\n', extracted_csv);
fprintf('[INFO] Phase 7 complete. Extracted data and plots saved.\n');