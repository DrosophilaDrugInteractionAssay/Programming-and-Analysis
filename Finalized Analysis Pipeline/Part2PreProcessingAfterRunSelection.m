
clear all;
% Specify the run of interest for the analysis
run_num = 1; % Change this to the desired run number (e.g., 1, 2, 3, etc.)

% PART 2 1ST DUP CHECK
% Script to read merged_M_raw.csv and merged_S_raw.csv, identify duplicated rows based on time differences <=0,
% and save them to PreProcessing_Diagnostics/duplicates.csv.
% Non-destructive: Only reads and saves duplicates, no modifications.
% Assumes merged files are in PreProcessing_Intermediates folder.
% Duplicates are saved with standardized column names (Sensor1-16) and an added 'Arduino' column ('M' or 'S').
% Adds 'ChangeInDuplication' column: 1 if data changes in sensors or Error during the duplicate group, 0 if consistent.

% Step 1: Set up paths
parent_dir = '/Users/calebrowe/Documents/FLIXA Analysis/SD WT Fumin/Exp 1/Day 4';
interm_dir = fullfile(parent_dir, 'PreProcessing_Intermediates');
diag_dir = fullfile(parent_dir, 'PreProcessing_Diagnostics');
if ~exist(diag_dir, 'dir')
    mkdir(diag_dir);
end
duplicates_file = fullfile(diag_dir, sprintf('duplicates_Run%d.csv', run_num));

% Initialize duplicates_data table
var_names = [{'Arduino','Run_Time_s'}, arrayfun(@(x) sprintf('Sensor%d',x),1:16,'UniformOutput',false), {'Error','Original_File','ChangeInDuplication'}];
var_types = [{'string'}, repmat({'double'},1,18), {'string','double'}];
duplicates_data = table('Size',[0,21], 'VariableTypes',var_types, 'VariableNames',var_names);

% Input files
files = {sprintf('Run%d_M.csv', run_num), sprintf('Run%d_S.csv', run_num)};
arduino_types = {'M', 'S'};

% Expected number of columns
expected_columns = 19; % Run_Time_s, 16 sensors, Error, Original_File

% Step 2: Process each file
for i = 1:length(files)
    file_path = fullfile(interm_dir, files{i});
    arduino = arduino_types{i};
    
    % Check if file exists
    if ~exist(file_path, 'file')
        disp(['Error: Missing file ' files{i} '. Skipping.']);
        continue;
    end
    
    % Load data with comma delimiter
    opts = detectImportOptions(file_path, 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
    data = readtable(file_path, opts);
    
    disp(['Loaded ' files{i} ' (' num2str(height(data)) ' rows).']);
    
    % Stop if column mismatch
    if width(data) ~= expected_columns
        disp(['Column Mismatch in ' files{i} ': ' num2str(width(data)) ' columns (expected 19). Skipping.']);
        continue;
    end
    
    % Get sensor columns based on arduino type
    if strcmp(arduino, 'M')
        sensor_columns = arrayfun(@(x) sprintf('M%d', x), 1:16, 'UniformOutput', false);
    else
        sensor_columns = arrayfun(@(x) sprintf('S%d', x), 1:16, 'UniformOutput', false);
    end
    
    % Convert Run_Time_s to numeric if not already
    if ~isnumeric(data.Run_Time_s)
        times = str2double(data.Run_Time_s);
    else
        times = data.Run_Time_s;
    end
    
    % Handle non-numeric times
    nan_idx = isnan(times);
    if any(nan_idx)
        disp(['Non-Numeric Time Error: ' num2str(sum(nan_idx)) ' instances in ' files{i} '. Removing for analysis.']);
    end
    
    % Use only valid times
    valid_data = data(~nan_idx, :);
    valid_times = times(~nan_idx);
    
    % Sort by Run_Time_s
    [valid_times, sort_idx] = sort(valid_times);
    valid_data = valid_data(sort_idx, :);
    
    % Compute time differences
    diffs = diff(valid_times);
    
    % Process duplicates (groups where consecutive diff <=0)
    row = 1;
    while row < height(valid_data)
        if diffs(row) <= 0 % Start of duplicate group
            % Find group end
            group_start = row;
            num_consec = 0;
            current = row;
            while current <= length(diffs) && diffs(current) <= 0
                num_consec = num_consec + 1;
                current = current + 1;
            end
            rows_in_group = group_start : (group_start + num_consec);
            group_size = length(rows_in_group);
            
            if group_size > 1
                % Prepare group table for saving
                group_table = valid_data(rows_in_group, :);
                % Rename sensor columns to Sensor1-16
                group_table = renamevars(group_table, sensor_columns, arrayfun(@(x) sprintf('Sensor%d', x), 1:16, 'UniformOutput', false));
                % Add Arduino column at the front
                arduino_col = table(repmat({arduino}, group_size, 1), 'VariableNames', {'Arduino'});
                group_table = [arduino_col, group_table];
                % Compute if data changes in sensors or Error
                sensor_data = group_table{:, 3:18}; % Sensor1 to Sensor16
                error_data = group_table{:, 19}; % Error
                data_change = any(any(diff(sensor_data, 1, 1) ~= 0)) || any(diff(error_data) ~= 0);
                % Add ChangeInDuplication column
                group_table.ChangeInDuplication = repmat(double(data_change), group_size, 1);
                % Append to duplicates_data
                duplicates_data = [duplicates_data; group_table];
            end
            
            row = group_start + num_consec;
        else
            row = row + 1;
        end
    end
end

% Save duplicates
writetable(duplicates_data, duplicates_file);
disp(['Saved duplicates to ' duplicates_file '.']);

disp('Duplicate analysis completed.');
% PART 3 DUPLICATION ACTION
% Script to read merged_M_raw.csv and merged_S_raw.csv, identify and clean duplicated rows based on time differences ==0 after sorting,
% log duplicate groups before and after cleaning to PreProcessing_Diagnostics/DupLogBefore.csv and DupLogAfter.csv.
% Saves cleaned data (with duplicates fixed, no new rows) to PreProcessing_Intermediates/M_DupCleaned.csv and S_DupCleaned.csv.
% Non-destructive: Only reads inputs and saves new files/logs.
% Computes avg_rate for spreading times.
% For each duplicate group (size G >1):
% - Always spreads times linearly: start_time + (0:G-1)*avg_rate.
% - If no data change: Interpolates sensor and Error values linearly from first to last in group (constant if same).
% - If data change: Preserves original sensor and Error values.
% Keeps original column names (M1-M16 or S1-S16, Run_Time_s, Error, Original_File).
% Logs include Arduino and ChangeInDuplication (original value).

% Step 1: Set up paths
interm_dir = fullfile(parent_dir, 'PreProcessing_Intermediates');
diag_dir = fullfile(parent_dir, 'PreProcessing_Diagnostics');
if ~exist(diag_dir, 'dir')
    mkdir(diag_dir);
end
dup_log_before = fullfile(diag_dir, sprintf('DupLogBefore_Run%d.csv', run_num));
dup_log_after = fullfile(diag_dir, sprintf('DupLogAfter_Run%d.csv', run_num));
cleaned_files = {fullfile(interm_dir, sprintf('Run%d_M_DupCleaned.csv', run_num)), fullfile(interm_dir, sprintf('Run%d_S_DupCleaned.csv', run_num))};

% Initialize log tables with standardized names
var_names = [{'Arduino','Run_Time_s'}, arrayfun(@(x) sprintf('Sensor%d',x),1:16,'UniformOutput',false), {'Error','Original_File','ChangeInDuplication'}];
var_types = [{'string'}, repmat({'double'},1,17), {'double','string','double'}]; % Adjust types: Run_Time_s double, Sensors double, Error double, Original_File string, Change double
before_data = table('Size',[0,21], 'VariableTypes',var_types, 'VariableNames',var_names);
after_data = table('Size',[0,21], 'VariableTypes',var_types, 'VariableNames',var_names);

% Input files
files = {sprintf('Run%d_M.csv', run_num), sprintf('Run%d_S.csv', run_num)};
arduino_types = {'M', 'S'};

% Expected number of columns
expected_columns = 19; % Run_Time_s, 16 sensors, Error, Original_File

% Step 2: Process each file
for i = 1:length(files)
    file_path = fullfile(interm_dir, files{i});
    arduino = arduino_types{i};
    
    % Check if file exists
    if ~exist(file_path, 'file')
        disp(['Error: Missing file ' files{i} '. Skipping.']);
        continue;
    end
    
    % Load data with comma delimiter
    opts = detectImportOptions(file_path, 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
    data = readtable(file_path, opts);
    
    disp(['Loaded ' files{i} ' (' num2str(height(data)) ' rows).']);
    
    % Skip if column mismatch
    if width(data) ~= expected_columns
        disp(['Column Mismatch in ' files{i} ': ' num2str(width(data)) ' columns (expected 19). Skipping.']);
        continue;
    end
    
    % Get sensor columns
    if strcmp(arduino, 'M')
        sensor_columns = arrayfun(@(x) sprintf('M%d', x), 1:16, 'UniformOutput', false);
    else
        sensor_columns = arrayfun(@(x) sprintf('S%d', x), 1:16, 'UniformOutput', false);
    end
    
    % Convert Run_Time_s to numeric if not already
    if ~isnumeric(data.Run_Time_s)
        times = str2double(data.Run_Time_s);
    else
        times = data.Run_Time_s;
    end
    
    % Handle non-numeric times
    nan_idx = isnan(times);
    if any(nan_idx)
        disp(['Non-Numeric Time Error: ' num2str(sum(nan_idx)) ' instances in ' files{i} '. Removing for analysis.']);
    end
    
    % Use only valid times and data
    valid_data = data(~nan_idx, :);
    valid_times = times(~nan_idx);
    
    % Sort by Run_Time_s
    [valid_times, sort_idx] = sort(valid_times);
    valid_data = valid_data(sort_idx, :);
    
    % Compute time differences
    diffs = diff(valid_times);
    
    % Calculate average sampling rate (median of positive diffs <=2s)
    valid_diffs = diffs(diffs > 0 & diffs <= 2);
    if ~isempty(valid_diffs)
        avg_rate = median(valid_diffs);
    else
        avg_rate = 0.1; % Fallback
        disp([arduino ' Warning: No valid time differences for rate calculation. Using fallback 0.1s.']);
    end
    disp([arduino ' Average Sampling Rate: ' num2str(avg_rate) ' s.']);
    
    % Process duplicates (groups where diff ==0, since sorted)
    row = 1;
    while row < height(valid_data)
        if diffs(row) == 0 % Start of duplicate group (==0 after sort)
            % Find group end
            group_start = row;
            num_consec = 0;
            current = row;
            while current <= length(diffs) && diffs(current) == 0
                num_consec = num_consec + 1;
                current = current + 1;
            end
            rows_in_group = group_start : (group_start + num_consec);
            group_size = length(rows_in_group);
            
            if group_size > 1
                % Log before: copy original group
                group_before = valid_data(rows_in_group, :);
                % Rename sensors for log
                group_before = renamevars(group_before, sensor_columns, arrayfun(@(x) sprintf('Sensor%d',x),1:16,'UniformOutput',false));
                % Compute if data changes
                sensor_data = group_before{:, 3:18}; % After rename, columns 3-18 are Sensors
                error_data = group_before{:, 'Error'};
                data_change = any(any(diff(sensor_data, 1, 1) ~= 0)) || any(diff(error_data) ~= 0);
                % Add columns to log
                arduino_col = table(repmat({arduino}, group_size, 1), 'VariableNames', {'Arduino'});
                group_before = [arduino_col, group_before];
                group_before.ChangeInDuplication = repmat(double(data_change), group_size, 1);
                before_data = [before_data; group_before];
                
                % Clean the group in valid_data (original names)
                start_time = valid_times(group_start);
                new_times = start_time + (0 : (group_size - 1))' * avg_rate;
                valid_data.Run_Time_s(rows_in_group) = new_times;
                
                if ~data_change
                    % Interpolate data linearly from first to last
                    for s = 1:16
                        col = sensor_columns{s};
                        first_val = valid_data.(col)(group_start);
                        last_val = valid_data.(col)(group_start + group_size - 1);
                        interp_vals = linspace(first_val, last_val, group_size)';
                        valid_data.(col)(rows_in_group) = interp_vals;
                    end
                    % Interpolate Error
                    first_err = valid_data.Error(group_start);
                    last_err = valid_data.Error(group_start + group_size - 1);
                    interp_err = linspace(first_err, last_err, group_size)';
                    valid_data.Error(rows_in_group) = interp_err;
                end
                % If change, preserve data (already done, no change to values)
                
                % Log after: copy adjusted group
                group_after = valid_data(rows_in_group, :);
                % Rename for log
                group_after = renamevars(group_after, sensor_columns, arrayfun(@(x) sprintf('Sensor%d',x),1:16,'UniformOutput',false));
                arduino_col = table(repmat({arduino}, group_size, 1), 'VariableNames', {'Arduino'});
                group_after = [arduino_col, group_after];
                group_after.ChangeInDuplication = repmat(double(data_change), group_size, 1);
                after_data = [after_data; group_after];
            end
            
            row = group_start + num_consec;
        else
            row = row + 1;
        end
    end
    
    % Save cleaned data
    writetable(valid_data, cleaned_files{i});
    disp(['Saved cleaned data to ' cleaned_files{i} '.']);
end

% Save logs
writetable(before_data, dup_log_before);
writetable(after_data, dup_log_after);
disp(['Saved duplicate logs to ' dup_log_before ' and ' dup_log_after '.']);

disp('Duplicate cleaning completed.');
% PART 4 DUPLICATION CHECK
% Script to compare PreProcessing_Diagnostics/duplicates.csv with PreProcessing_Diagnostics/DupLogBefore.csv
% to verify if all duplicate groups were captured in the cleaning process.
% Loads both CSVs, sorts them by Arduino and Run_Time_s, compares contents,
% and displays summary: if identical, number of rows/groups, any differences.
% Non-destructive: Only reads and compares, no modifications.
% Assumes both have the same structure: Arduino, Run_Time_s, Sensor1-16, Error, Original_File, ChangeInDuplication.

% Step 1: Set up paths

diag_dir = fullfile(parent_dir, 'PreProcessing_Diagnostics');

% Files to compare
orig_dup_file = fullfile(diag_dir, sprintf('duplicates_Run%d.csv', run_num));
before_dup_file = fullfile(diag_dir, sprintf('DupLogBefore_Run%d.csv', run_num));

% Check if files exist
if ~exist(orig_dup_file, 'file')
    error('Missing file: %s', orig_dup_file);
end
if ~exist(before_dup_file, 'file')
    error('Missing file: %s', before_dup_file);
end

% Load data with comma delimiter
opts = detectImportOptions(orig_dup_file, 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
orig_data = readtable(orig_dup_file, opts);
disp(['Loaded ' orig_dup_file ' (' num2str(height(orig_data)) ' rows).']);

opts = detectImportOptions(before_dup_file, 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
before_data = readtable(before_dup_file, opts);
disp(['Loaded ' before_dup_file ' (' num2str(height(before_data)) ' rows).']);

% Sort both by Arduino and Run_Time_s for comparison
orig_data = sortrows(orig_data, {'Arduino', 'Run_Time_s'});
before_data = sortrows(before_data, {'Arduino', 'Run_Time_s'});

% Compare if tables are identical
if isequal(orig_data, before_data)
    disp('The duplicate logs are identical: All duplicates were captured.');
else
    disp('The duplicate logs differ.');
    % Check row counts
    if height(orig_data) ~= height(before_data)
        disp(['Row count mismatch: originals has ' num2str(height(orig_data)) ', before has ' num2str(height(before_data)) '.']);
    else
        % Find differing rows
        diff_mask = ~isequaln(orig_data, before_data); % Handles NaNs
        num_diffs = sum(diff_mask);
        disp(['Number of differing rows: ' num2str(num_diffs)]);
        if num_diffs > 0
            disp('Sample differing rows from originals:');
            disp(orig_data(diff_mask(1:min(5, num_diffs)), :));
            disp('Corresponding from before:');
            disp(before_data(diff_mask(1:min(5, num_diffs)), :));
        end
    end
    % Compare number of groups (consecutive same Run_Time_s per Arduino)
    [~, ~, orig_groups] = unique(orig_data(:, {'Arduino', 'Run_Time_s'}), 'rows');
    num_orig_groups = max(orig_groups);
    [~, ~, before_groups] = unique(before_data(:, {'Arduino', 'Run_Time_s'}), 'rows');
    num_before_groups = max(before_groups);
    disp(['Number of duplicate groups: originals has ' num2str(num_orig_groups) ', before has ' num2str(num_before_groups) '.']);
end

disp('Comparison completed.');
% PART 5 TIME SERIES ANALYSIS
% Script to read M_DupCleaned.csv and S_DupCleaned.csv, compute average sampling rate,
% generate ideal time series, and save ideal and actual time series for M and S to
% PreProcessing_Diagnostics/TimeSeriesWork.csv.
% Non-destructive: Only reads and saves time series, no modifications.
% Step 1: Set up paths
interm_dir = fullfile(parent_dir, 'PreProcessing_Intermediates');
diag_dir = fullfile(parent_dir, 'PreProcessing_Diagnostics');
if ~exist(diag_dir, 'dir')
    mkdir(diag_dir);
end
timeseries_file = fullfile(diag_dir, sprintf('TimeSeriesWork_Run%d.csv', run_num));
% Input files
files = {sprintf('Run%d_M_DupCleaned.csv', run_num), sprintf('Run%d_S_DupCleaned.csv', run_num)};
arduino_types = {'M', 'S'};
% Expected number of columns
expected_columns = 19; % Run_Time_s, 16 sensors, Error, Original_File
% Initialize data structures
ideal_M = [];
actual_M = [];
ideal_S = [];
actual_S = [];
% Step 2: Process each file
for i = 1:length(files)
    file_path = fullfile(interm_dir, files{i});
    arduino = arduino_types{i};
% Check if file exists
if ~exist(file_path, 'file')
        disp(['Error: Missing file ' files{i} '. Skipping.']);
continue;
end
% Load data with comma delimiter
    opts = detectImportOptions(file_path, 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
    data = readtable(file_path, opts);
    disp(['Loaded ' files{i} ' (' num2str(height(data)) ' rows).']);
% Skip if column mismatch
if width(data) ~= expected_columns
        disp(['Column Mismatch in ' files{i} ': ' num2str(width(data)) ' columns (expected 19). Skipping.']);
continue;
end
% Convert Run_Time_s to numeric if not already
if ~isnumeric(data.Run_Time_s)
        times = str2double(data.Run_Time_s);
else
        times = data.Run_Time_s;
end
% Handle non-numeric times
    nan_idx = isnan(times);
if any(nan_idx)
        disp(['Non-Numeric Time Error: ' num2str(sum(nan_idx)) ' instances in ' files{i} '. Removing for analysis.']);
end
% Use only valid times
    valid_times = times(~nan_idx);
% Sort valid times
    valid_times = sort(valid_times);
% Compute time differences
    diffs = diff(valid_times);
% Calculate average sampling rate (median of positive diffs <= 2s, as before)
    valid_diffs = diffs(diffs > 0 & diffs <= 2);
if ~isempty(valid_diffs)
        avg_rate = median(valid_diffs);
else
        avg_rate = 0.1; % Fallback
        disp([arduino ' Warning: No valid time differences for rate calculation. Using fallback 0.1s.']);
end
    disp([arduino ' Average Sampling Rate: ' num2str(avg_rate) ' s.']);
% Find min and max time
    min_time = min(valid_times);
    max_time = max(valid_times);
% Generate ideal time series
    ideal_times = min_time : avg_rate : max_time;
if ideal_times(end) < max_time
        ideal_times = [ideal_times, ideal_times(end) + avg_rate];
end
% Assign to corresponding variables
if strcmp(arduino, 'M')
        ideal_M = ideal_times';
        actual_M = valid_times;
else
        ideal_S = ideal_times';
        actual_S = valid_times;
end
end
% Step 3: Create table with padded columns
max_rows = max([length(ideal_M), length(actual_M), length(ideal_S), length(actual_S)]);
TimeSeriesTable = table( ...
    [ideal_M; nan(max_rows - length(ideal_M), 1)], ...
    [actual_M; nan(max_rows - length(actual_M), 1)], ...
    [ideal_S; nan(max_rows - length(ideal_S), 1)], ...
    [actual_S; nan(max_rows - length(actual_S), 1)], ...
'VariableNames', {'Ideal_M', 'Actual_M', 'Ideal_S', 'Actual_S'});
% Save to CSV
writetable(TimeSeriesTable, timeseries_file);
disp(['Saved time series to ' timeseries_file '.']);
disp('Time series analysis completed.');
% PART 6 TIME SERIES CLEAN UP
% Script to read M_DupCleaned.csv and S_DupCleaned.csv, clean duplicates, compute average sampling rate,
% generate ideal time series, interpolate data onto the ideal time series, save ideal and actual time series
% to PreProcessing_Diagnostics/TimeSeriesWork.csv, and save the corrected (interpolated) data to
% PreProcessing_Intermediates/M_Time_Corrected.csv and PreProcessing_Intermediates/S_Time_Corrected.csv.
% Non-destructive: Only reads inputs and saves new files.
% Handles duplicates: Keeps first row if no data change; averages sensors if change.
% Uses interp1 for linear interpolation on sensors and Error (assuming numeric); drops Original_File in output.
% Keeps original column names for sensors (M1-M16 or S1-S16).
% Step 1: Set up paths

interm_dir = fullfile(parent_dir, 'PreProcessing_Intermediates');
diag_dir = fullfile(parent_dir, 'PreProcessing_Diagnostics');
if ~exist(diag_dir, 'dir')
    mkdir(diag_dir);
end
if ~exist(interm_dir, 'dir')
    mkdir(interm_dir);
end
timeseries_file = fullfile(diag_dir, sprintf('TimeSeriesWork_Run%d.csv', run_num));
corrected_files = {fullfile(interm_dir, sprintf('Run%d_M_Time_Corrected.csv', run_num)), fullfile(interm_dir, sprintf('Run%d_S_Time_Corrected.csv', run_num))};
% Input files
files = {sprintf('Run%d_M_DupCleaned.csv', run_num), sprintf('Run%d_S_DupCleaned.csv', run_num)};
arduino_types = {'M', 'S'};
% Expected number of columns
expected_columns = 19; % Run_Time_s, 16 sensors, Error, Original_File
% Initialize data structures for TimeSeriesWork
ideal_M = [];
actual_M = [];
ideal_S = [];
actual_S = [];
% Step 2: Process each file
for i = 1:length(files)
    file_path = fullfile(interm_dir, files{i});
    arduino = arduino_types{i};
% Check if file exists
if ~exist(file_path, 'file')
        disp(['Error: Missing file ' files{i} '. Skipping.']);
continue;
end
% Load data with comma delimiter
    opts = detectImportOptions(file_path, 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
    data = readtable(file_path, opts);
    disp(['Loaded ' files{i} ' (' num2str(height(data)) ' rows).']);
% Skip if column mismatch
if width(data) ~= expected_columns
        disp(['Column Mismatch in ' files{i} ': ' num2str(width(data)) ' columns (expected 19). Skipping.']);
continue;
end
% Get sensor columns
if strcmp(arduino, 'M')
        sensor_columns = arrayfun(@(x) sprintf('M%d', x), 1:16, 'UniformOutput', false);
else
        sensor_columns = arrayfun(@(x) sprintf('S%d', x), 1:16, 'UniformOutput', false);
end
% Convert Run_Time_s to numeric if not already
if ~isnumeric(data.Run_Time_s)
        times = str2double(data.Run_Time_s);
else
        times = data.Run_Time_s;
end
% Handle non-numeric times
    nan_idx = isnan(times);
if any(nan_idx)
        disp(['Non-Numeric Time Error: ' num2str(sum(nan_idx)) ' instances in ' files{i} '. Removing for analysis.']);
end
% Use only valid times and data
    valid_data = data(~nan_idx, :);
    valid_times = times(~nan_idx);
% Sort valid times and data
    [valid_times, sort_idx] = sort(valid_times);
    valid_data = valid_data(sort_idx, :);
% Compute time differences
    diffs = diff(valid_times);
% Clean duplicates (groups where diff <=0)
    keep_idx = true(length(valid_times), 1);
    row = 1;
while row < length(valid_times)
if diffs(row) <= 0 % Start of duplicate group
            group_start = row;
            group_end = row;
while group_end < length(diffs) && diffs(group_end) <= 0
                group_end = group_end + 1;
end
            rows_in_group = group_start:(group_end + 1);
            group_size = length(rows_in_group);
if group_size > 1
% Check if data changes
                sensor_data = valid_data{rows_in_group, sensor_columns};
                error_data = valid_data{rows_in_group, 'Error'};
                data_change = any(diff(sensor_data, 1, 1) ~= 0, 'all') || any(diff(error_data) ~= 0);
if data_change
% Average sensors and Error if change
                    avg_sensors = mean(sensor_data, 1);
                    avg_error = mean(error_data, 1);
                    valid_data{group_start, sensor_columns} = avg_sensors;
                    valid_data{group_start, 'Error'} = avg_error;
% Keep first Original_File and time
end
% Mark duplicates for removal
                keep_idx(rows_in_group(2:end)) = false;
end
            row = group_end + 1;
else
            row = row + 1;
end
end
% Apply keep_idx
    cleaned_times = valid_times(keep_idx);
    cleaned_data = valid_data(keep_idx, :);
% Compute time differences on cleaned
    diffs_clean = diff(cleaned_times);
% Calculate average sampling rate
    valid_diffs = diffs_clean(diffs_clean > 0 & diffs_clean <= 2);
if ~isempty(valid_diffs)
        avg_rate = median(valid_diffs);
else
        avg_rate = 0.1; % Fallback
        disp([arduino ' Warning: No valid time differences for rate calculation. Using fallback 0.1s.']);
end
    disp([arduino ' Average Sampling Rate: ' num2str(avg_rate) ' s.']);
% Find min and max time
    min_time = min(cleaned_times);
    max_time = max(cleaned_times);
% Generate ideal time series
    ideal_times = min_time : avg_rate : max_time;
if ideal_times(end) < max_time
        ideal_times = [ideal_times, ideal_times(end) + avg_rate];
end
% Assign to variables for TimeSeriesWork
if strcmp(arduino, 'M')
        ideal_M = ideal_times';
        actual_M = cleaned_times;
else
        ideal_S = ideal_times';
        actual_S = cleaned_times;
end
% Interpolate data onto ideal_times using interp1
    interpolated_data = table();
    interpolated_data.Run_Time_s = ideal_times';
% Interpolate each sensor column, keeping original names
for s = 1:16
        sensor_col = sensor_columns{s};
        interpolated_data.(sensor_col) = interp1(cleaned_times, cleaned_data.(sensor_col), ideal_times', 'linear', 'extrap');
end
% Interpolate Error (assuming numeric)
    interpolated_data.Error = interp1(cleaned_times, cleaned_data.Error, ideal_times', 'linear', 'extrap');
% Drop Original_File column entirely
% Save corrected file
    writetable(interpolated_data, corrected_files{i});
    disp(['Saved corrected data to ' corrected_files{i} '.']);
end
% Step 3: Create table with padded columns for TimeSeriesWork
max_rows = max([length(ideal_M), length(actual_M), length(ideal_S), length(actual_S)]);
TimeSeriesTable = table( ...
    [ideal_M; nan(max_rows - length(ideal_M), 1)], ...
    [actual_M; nan(max_rows - length(actual_M), 1)], ...
    [ideal_S; nan(max_rows - length(ideal_S), 1)], ...
    [actual_S; nan(max_rows - length(actual_S), 1)], ...
'VariableNames', {'Ideal_M', 'Actual_M', 'Ideal_S', 'Actual_S'});
% Save to CSV
writetable(TimeSeriesTable, timeseries_file);
disp(['Saved time series to ' timeseries_file '.']);
disp('Time series analysis and correction completed.');
% PART 7 FULL ERROR REPORT
% Script to read duplicates.csv and TimeSeriesWork.csv from PreProcessing_Diagnostics,
% analyze for duplicates (from duplicates.csv) and gaps >0.5s (from actual times in TimeSeriesWork.csv),
% and print counts and locations to the command window.
% Also loads M_Time_Corrected.csv and S_Time_Corrected.csv to count total rows,
% computes error rate percentage as (extra_duplicates + missing_from_gaps) / total_final_rows * 100.
% Non-destructive: Only reads and analyzes, no modifications.
% Duplicates: Counts total duplicate rows and groups, estimates duration as (group_size-1)*avg_rate per Arduino.
% Prints total rows/groups, and lists only long duplicates (>0.5s duration) with locations.
% Gaps: In Actual_M and Actual_S (remove NaNs), diffs >0.5s, count, locations (start time of gap).
% Computes avg_rate from actual_times per Arduino for duration estimates.
% Step 1: Set up paths

diag_dir = fullfile(parent_dir, 'PreProcessing_Diagnostics');
interm_dir = fullfile(parent_dir, 'PreProcessing_Intermediates');
duplicates_file = fullfile(diag_dir, sprintf('duplicates_Run%d.csv', run_num));
timeseries_file = fullfile(diag_dir, sprintf('TimeSeriesWork_Run%d.csv', run_num));
corrected_files = {fullfile(interm_dir, sprintf('Run%d_M_Time_Corrected.csv', run_num)), fullfile(interm_dir, sprintf('Run%d_S_Time_Corrected.csv', run_num))};
% Check if files exist
if ~exist(duplicates_file, 'file')
    disp(['Error: Missing file ' duplicates_file '.']);
return;
end
if ~exist(timeseries_file, 'file')
    disp(['Error: Missing file ' timeseries_file '.']);
return;
end
for c = 1:2
if ~exist(corrected_files{c}, 'file')
        disp(['Error: Missing file ' corrected_files{c} '.']);
return;
end
end
% Step 2: Load TimeSeriesWork.csv and compute avg_rate per Arduino
opts = detectImportOptions(timeseries_file, 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
timeseries_data = readtable(timeseries_file, opts);
disp(['Loaded ' timeseries_file ' (' num2str(height(timeseries_data)) ' rows).']);
arduino_types = {'M', 'S'};
actual_cols = {'Actual_M', 'Actual_S'};
ideal_cols = {'Ideal_M', 'Ideal_S'};
avg_rates = zeros(1,2);
missing_gaps = zeros(1,2);
for a = 1:2
    actual_times = timeseries_data.(actual_cols{a});
    actual_times = actual_times(~isnan(actual_times)); % Remove padding NaNs
    ideal_times = timeseries_data.(ideal_cols{a});
    ideal_times = ideal_times(~isnan(ideal_times));
    missing_gaps(a) = length(ideal_times) - length(actual_times);
if length(actual_times) < 2
        avg_rates(a) = 0.1; % Fallback
        disp([arduino_types{a} ' has insufficient times for rate calculation. Using fallback 0.1s.']);
continue;
end
    diffs = diff(actual_times);
    valid_diffs = diffs(diffs > 0 & diffs <= 2);
if ~isempty(valid_diffs)
        avg_rates(a) = median(valid_diffs);
else
        avg_rates(a) = 0.1; % Fallback
        disp([arduino_types{a} ' Warning: No valid time differences for rate calculation. Using fallback 0.1s.']);
end
end
% Step 3: Load duplicates.csv
opts = detectImportOptions(duplicates_file, 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
duplicates_data = readtable(duplicates_file, opts);
disp(['Loaded ' duplicates_file ' (' num2str(height(duplicates_data)) ' rows).']);
% Analyze duplicates: group by Arduino and Run_Time_s (duplicates have same time)
duplicates_data = sortrows(duplicates_data, {'Arduino', 'Run_Time_s'});
[~, ~, group_idx] = unique(duplicates_data(:, {'Arduino', 'Run_Time_s'}), 'rows');
num_dup_groups = max(group_idx);
num_dup_rows = height(duplicates_data);
extra_duplicates = num_dup_rows - num_dup_groups; % Extra rows beyond one per group
disp(['Number of duplicate rows: ' num2str(num_dup_rows)]);
disp(['Number of duplicate groups: ' num2str(num_dup_groups)]);
% Find long duplicates >0.5s
long_groups = [];
for g = 1:num_dup_groups
    group_rows = find(group_idx == g);
    group_size = length(group_rows);
    arduino_g = duplicates_data.Arduino{group_rows(1)};
    time_g = duplicates_data.Run_Time_s(group_rows(1));
    a_idx = strcmp(arduino_g, arduino_types);
    duration = (group_size - 1) * avg_rates(a_idx);
if duration > 0.5
        long_groups = [long_groups; struct('arduino', arduino_g, 'start_time', time_g, 'duration', duration, 'size', group_size)];
end
end
num_long = length(long_groups);
if num_long == 0
    disp('No instances of duplicates lasting over 0.5 seconds.');
else
    disp(['Duplicates lasting over 0.5 seconds (' num2str(num_long) ' groups):']);
for lg = 1:num_long
        disp([long_groups(lg).arduino ' at time ' num2str(long_groups(lg).start_time) ' s (duration: ' num2str(long_groups(lg).duration) ' s, size: ' num2str(long_groups(lg).size) ')']);
end
end
% Step 4: Analyze gaps >0.5s in Actual_M and Actual_S
for a = 1:2
    arduino = arduino_types{a};
    actual_times = timeseries_data.(actual_cols{a});
    actual_times = actual_times(~isnan(actual_times)); % Remove padding NaNs
if isempty(actual_times)
        disp([arduino ' has no actual times. Skipping.']);
continue;
end
    diffs = diff(actual_times);
    gap_idx = find(diffs > 0.5);
    num_gaps = length(gap_idx);
    disp([arduino ' Number of gaps >0.5s: ' num2str(num_gaps)]);
if num_gaps > 0
        disp([arduino ' Gap locations (start time of gap):']);
for g = 1:num_gaps
            start_time = actual_times(gap_idx(g));
            gap_size = diffs(gap_idx(g));
            disp(['Gap at ' num2str(start_time) ' s (duration: ' num2str(gap_size) ' s)']);
end
else
        disp([arduino ' No gaps >0.5s found.']);
end
end
% Step 5: Load cleaned time series CSVs and count rows
total_final_rows = 0;
for c = 1:2
    opts = detectImportOptions(corrected_files{c}, 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
    corrected_data = readtable(corrected_files{c}, opts);
    rows_c = height(corrected_data);
    disp([arduino_types{c} ' cleaned time series rows: ' num2str(rows_c)]);
    total_final_rows = total_final_rows + rows_c;
end
disp(['Total rows in cleaned time series CSVs: ' num2str(total_final_rows)]);
% Step 6: Compute error rate percentage
total_error_rows = extra_duplicates + sum(missing_gaps);
error_percentage = (total_error_rows / total_final_rows) * 100;
disp(['Total rows cleaned (duplicates + gaps): ' num2str(total_error_rows)]);
disp(['Error rate percentage: ' num2str(error_percentage) ' %']);
disp('Analysis completed.');
% PART 8 FINAL MERGE
% Script to read M_Time_Corrected.csv and S_Time_Corrected.csv, truncate to same row count if mismatch (keep first min rows),
% combine into one table with Run_Time_s (from M, assume same), M1-M16, S1-S16, new Error (0 if raw match for both, 1 if corrected),
% save to PreProcessing_Intermediates/PreprocessedData.csv.
% Prints end times for M and S after truncation.
% Non-destructive: Only reads and saves new file.
% Loads raw merged_*_raw.csv to compare for indicator.
% Assumes Run_Time_s align (uses tol 1e-6 for matching raw).
% Step 1: Set up paths
interm_dir = fullfile(parent_dir, 'PreProcessing_Intermediates');
% Input files
raw_files = {sprintf('Run%d_M.csv', run_num), sprintf('Run%d_S.csv', run_num)};
corrected_files = {sprintf('Run%d_M_Time_Corrected.csv', run_num), sprintf('Run%d_S_Time_Corrected.csv', run_num)};
output_file = fullfile(interm_dir, sprintf('PreprocessedData.csv'));
% Step 2: Load corrected M and S
opts = detectImportOptions(fullfile(interm_dir, corrected_files{1}), 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
corrected_M = readtable(fullfile(interm_dir, corrected_files{1}), opts);
disp(['Loaded ' corrected_files{1} ' (' num2str(height(corrected_M)) ' rows).']);
opts = detectImportOptions(fullfile(interm_dir, corrected_files{2}), 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
corrected_S = readtable(fullfile(interm_dir, corrected_files{2}), opts);
disp(['Loaded ' corrected_files{2} ' (' num2str(height(corrected_S)) ' rows).']);
% Truncate to same length if mismatch in old version. in new version 
% it will
% Truncate longer time series to match shorter if mismatch
% Truncate longer time series to match shorter if mismatch
% Further check for time mismatches and truncate prefix if needed
height_M = height(corrected_M);
height_S = height(corrected_S);
min_height = min(height_M, height_S);
if height_M ~= height_S
  if height_M > height_S
    rows_dropped = height_M - height_S;
    disp(sprintf('FLAG: TRUNCATED M BY %d ROWS TO MATCH S LENGTH', rows_dropped));
    corrected_M = corrected_M(1:min_height, :);
  else
    rows_dropped = height_S - height_M;
    disp(sprintf('FLAG: TRUNCATED S BY %d ROWS TO MATCH M LENGTH', rows_dropped));
    corrected_S = corrected_S(1:min_height, :);
  end
end
% Further check for time mismatches and truncate prefix if needed
diffs = abs(corrected_M.Run_Time_s - corrected_S.Run_Time_s);
mismatch_idx = find(diffs > 1e-6, 1);
if ~isempty(mismatch_idx)
  if mismatch_idx == 1
    disp('FLAG: TIME MISMATCH AT ROW 1, USING M TIMES AS MASTER');
    corrected_S.Run_Time_s = corrected_M.Run_Time_s;
  else
    rows_dropped_time = min_height - (mismatch_idx - 1);
    disp(sprintf('FLAG: TIME MISMATCH DETECTED AT ROW %d, TRUNCATED BOTH BY %d ROWS TO MATCH TIMES', mismatch_idx, rows_dropped_time));
    min_height = mismatch_idx - 1;
    corrected_M = corrected_M(1:min_height, :);
    corrected_S = corrected_S(1:min_height, :);
  end
end
% Note end times after all truncations
end_time_M = corrected_M.Run_Time_s(end);
end_time_S = corrected_S.Run_Time_s(end);
disp(['M ends at time: ' num2str(end_time_M) ' s']);
disp(['S ends at time: ' num2str(end_time_S) ' s']);
% Step 3: Load raw M and S
opts = detectImportOptions(fullfile(interm_dir, raw_files{1}), 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
raw_M = readtable(fullfile(interm_dir, raw_files{1}), opts);
disp(['Loaded raw ' raw_files{1} ' (' num2str(height(raw_M)) ' rows).']);
opts = detectImportOptions(fullfile(interm_dir, raw_files{2}), 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
raw_S = readtable(fullfile(interm_dir, raw_files{2}), opts);
disp(['Loaded raw ' raw_files{2} ' (' num2str(height(raw_S)) ' rows).']);
% Sort raw by time
raw_M = sortrows(raw_M, 'Run_Time_s');
raw_S = sortrows(raw_S, 'Run_Time_s');
% Get sensor columns
m_sensor_columns = arrayfun(@(x) sprintf('M%d', x), 1:16, 'UniformOutput', false);
s_sensor_columns = arrayfun(@(x) sprintf('S%d', x), 1:16, 'UniformOutput', false);
% Step 4: Create preprocessed table
preprocessed_data = table();
preprocessed_data.Run_Time_s = corrected_M.Run_Time_s;
% Add M sensors
for s = 1:16
    col = m_sensor_columns{s};
    preprocessed_data.(col) = corrected_M.(col);
end
% Add S sensors
for s = 1:16
    col = s_sensor_columns{s};
    preprocessed_data.(col) = corrected_S.(col);
end
% Compute new Error column
new_error = ones(min_height, 1); % Default 1 (corrected)
for r = 1:min_height
    time = preprocessed_data.Run_Time_s(r);
% Find match in raw_M
    m_match_idx = find(abs(raw_M.Run_Time_s - time) < 1e-6, 1);
    m_match = false;
if ~isempty(m_match_idx)
        m_sensors_match = all(preprocessed_data{r, m_sensor_columns} == raw_M{m_match_idx, m_sensor_columns});
        m_error_match = corrected_M.Error(r) == raw_M.Error(m_match_idx);
        m_match = m_sensors_match && m_error_match;
end
% Find match in raw_S
    s_match_idx = find(abs(raw_S.Run_Time_s - time) < 1e-6, 1);
    s_match = false;
if ~isempty(s_match_idx)
        s_sensors_match = all(preprocessed_data{r, s_sensor_columns} == raw_S{s_match_idx, s_sensor_columns});
        s_error_match = corrected_S.Error(r) == raw_S.Error(s_match_idx);
        s_match = s_sensors_match && s_error_match;
end
% 0 only if both match
if m_match && s_match
        new_error(r) = 0;
end
end
% Add Error
preprocessed_data.Error = new_error;
% Save preprocessed CSV
writetable(preprocessed_data, output_file);
disp(['Saved preprocessed data to ' output_file '.']);
disp('Preprocessing completed.');
% PART 9 DATA VISUALIZATION
% Script to read PreprocessedData.csv, merged_M_raw.csv, and merged_S_raw.csv,
% plot 32 channels (M1-M16, S1-S16) 4 channels at a time across 8 figures,
% each with raw (neon versions of colors) and preprocessed (standard versions of colors) data, plus Error trace (light grey).
% Traces are thicker (LineWidth 2).
% Saves each figure as an interactive .fig file in PreProcessing_Diagnostics.
% Non-destructive: Only reads and plots, no modifications.
% Assumes PreprocessedData.csv has Run_Time_s, M1-M16, S1-S16, Error.
% Assumes raw files have Run_Time_s, M1/S1-M16/S16, Error, Original_File.
% Each figure has 9 traces: 4 raw channels (neon colors 1-4), 4 preprocessed channels (standard colors 1-4), Error (light grey).
% Step 1: Set up paths

interm_dir = fullfile(parent_dir, 'PreProcessing_Intermediates');
diag_dir = fullfile(parent_dir, 'PreProcessing_Diagnostics');
if ~exist(diag_dir, 'dir')
    mkdir(diag_dir);
end
% Input files
preprocessed_file = fullfile(interm_dir, sprintf('PreprocessedData.csv'));
raw_files = {sprintf('Run%d_M.csv', run_num), sprintf('Run%d_S.csv', run_num)};
arduino_types = {'M', 'S'};
% Output figure files
fig_files = {
    fullfile(diag_dir, sprintf('Plot_M1_M4_Run%d.fig', run_num)),
    fullfile(diag_dir, sprintf('Plot_M5_M8_Run%d.fig', run_num)),
    fullfile(diag_dir, sprintf('Plot_M9_M12_Run%d.fig', run_num)),
    fullfile(diag_dir, sprintf('Plot_M13_M16_Run%d.fig', run_num)),
    fullfile(diag_dir, sprintf('Plot_S1_S4_Run%d.fig', run_num)),
    fullfile(diag_dir, sprintf('Plot_S5_S8_Run%d.fig', run_num)),
    fullfile(diag_dir, sprintf('Plot_S9_S12_Run%d.fig', run_num)),
    fullfile(diag_dir, sprintf('Plot_S13_S16_Run%d.fig', run_num))
};
% Expected columns
preprocessed_columns = 34; % Run_Time_s, M1-M16, S1-S16, Error
raw_columns = 19; % Run_Time_s, 16 sensors, Error, Original_File
% Step 2: Load preprocessed data
opts = detectImportOptions(preprocessed_file, 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
preprocessed_data = readtable(preprocessed_file, opts);
disp(['Loaded ' preprocessed_file ' (' num2str(height(preprocessed_data)) ' rows).']);
if width(preprocessed_data) ~= preprocessed_columns
    error('Column mismatch in PreprocessedData.csv: Expected %d, got %d.', preprocessed_columns, width(preprocessed_data));
end
% Step 3: Load raw data
raw_data = cell(1, 2);
for i = 1:2
    raw_path = fullfile(interm_dir, raw_files{i});
    if ~exist(raw_path, 'file')
        error('Missing file: %s', raw_path);
    end
    opts = detectImportOptions(raw_path, 'Delimiter', ',', 'NumHeaderLines', 0, 'VariableNamingRule', 'preserve');
    raw_data{i} = readtable(raw_path, opts);
    disp(['Loaded raw ' raw_files{i} ' (' num2str(height(raw_data{i})) ' rows).']);
    if width(raw_data{i}) ~= raw_columns
        error('Column mismatch in %s: Expected %d, got %d.', raw_files{i}, raw_columns, width(raw_data{i}));
    end
end
% Get sensor columns
m_sensor_columns = arrayfun(@(x) sprintf('M%d', x), 1:16, 'UniformOutput', false);
s_sensor_columns = arrayfun(@(x) sprintf('S%d', x), 1:16, 'UniformOutput', false);
% Step 4: Plot 4 channels per figure
figure_groups = {1:4, 5:8, 9:12, 13:16, 1:4, 5:8, 9:12, 13:16}; % M1-4, M5-8, etc.
sensor_groups = {m_sensor_columns(1:4), m_sensor_columns(5:8), m_sensor_columns(9:12), m_sensor_columns(13:16), ...
                 s_sensor_columns(1:4), s_sensor_columns(5:8), s_sensor_columns(9:12), s_sensor_columns(13:16)};
raw_data_idx = [1,1,1,1,2,2,2,2]; % M or S
titles = {'M1-M4', 'M5-M8', 'M9-M12', 'M13-M16', 'S1-S4', 'S5-S8', 'S9-S12', 'S13-S16'};
% Define 4 base colors for preprocessed (standard)
base_colors = [
    [0.6350 0.0780 0.1840]; % Red (standard)
    [0 0.4470 0.7410]; % Blue (standard)
    [0.4660 0.6740 0.1880]; % Green (standard)
    [0.9290 0.6940 0.1250]; % Yellow (standard)
];
% Neon versions for raw (bright, saturated)
neon_colors = [
    [1, 0.2, 0.2]; % Neon Red
    [0.2, 0.8, 1]; % Neon Blue
    [0.4, 1, 0.4]; % Neon Green
    [1, 1, 0]; % Neon Yellow
];
% Error color: light grey [0.7 0.7 0.7]
for f = 1:8
    figure('Name', titles{f}, 'NumberTitle', 'off');
    hold on;
    channels = sensor_groups{f};
    raw_idx = raw_data_idx(f);
    % Plot raw data (neon colors)
    raw_times = raw_data{raw_idx}.Run_Time_s;
    for c = 1:length(channels)
        plot(raw_times, raw_data{raw_idx}.(channels{c}), '-', 'Color', neon_colors(c, :), 'LineWidth', 2, 'DisplayName', ['Raw ' channels{c}]);
    end
    % Plot preprocessed data (base colors)
    prep_times = preprocessed_data.Run_Time_s;
    for c = 1:length(channels)
        plot(prep_times, preprocessed_data.(channels{c}), '-', 'Color', base_colors(c, :), 'LineWidth', 2, 'DisplayName', ['Preprocessed ' channels{c}]);
    end
    % Plot Error trace (light grey)
    plot(prep_times, preprocessed_data.Error, '-', 'Color', [0.7 0.7 0.7], 'LineWidth', 1, 'DisplayName', 'Error'); % Made thinner
    % Customize plot
    title(['Channels ' titles{f}]);
    xlabel('Time (s)');
    ylabel('Value');
    legend('show', 'Location', 'bestoutside');
    grid on;
    hold off;
    % Save as interactive .fig file
    savefig(gcf, fig_files{f});
    disp(['Saved interactive plot to ' fig_files{f} '.']);
end
disp('Plotting and saving completed.');