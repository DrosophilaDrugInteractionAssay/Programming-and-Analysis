
% New shorter pipeline: Merge raw CSV files for Arduino M and S, detect runs based on time resets (times(k) < times(k-1)),
% separate into per-run CSVs (Run1_M.csv, Run1_S.csv, etc. in PreProcessing_Intermediates),
% create a new plot for each run in a figure with 2 subplots (M channels on top, S channels on bottom),
% print run start/end dates and duration for each run to command window based on raw file timestamps in file system.
% Non-destructive: Only reads, merges, splits, and plots.
% No sorting of merged data; assumes appended in chronological order from file timestamps.
% Breaks only on time decreases (ignores ==0 for duplicates).

% Step 1: Set up paths
parent_dir = '/Users/calebrowe/Documents/FLIXA Analysis/SD WT Fumin/Exp 1/Day 4';
raw_dir = fullfile(parent_dir, 'Raw');
diag_dir = fullfile(parent_dir, 'PreProcessing_Diagnostics');
interm_dir = fullfile(parent_dir, 'PreProcessing_Intermediates');
% Create output folders if they don't exist
if ~exist(diag_dir, 'dir')
    mkdir(diag_dir);
end
if ~exist(interm_dir, 'dir')
    mkdir(interm_dir);
end
% Set up log file
log_file = fullfile(diag_dir, 'alpha_log.txt');
fid = fopen(log_file, 'w');
if fid == -1
    error('Could not open log file: %s', log_file);
end
fprintf(fid, 'Part Alpha started at %s\n', datestr(now));
% Define subfolders
folders = {'Arduino M', 'Arduino S'};
arduino_types = {'M', 'S'};

% Step 2: Loop over M and S for merging
merged_data = cell(1,2);
sorted_timestamps_list = cell(1,2);
sorted_files_list = cell(1,2);
for i = 1:length(folders)
    folder_name = folders{i};
    full_folder = fullfile(raw_dir, folder_name);
    % Check if folder exists
    if ~exist(full_folder, 'dir')
        fprintf(fid, 'Warning: Folder %s not found. Skipping.\n', folder_name);
        continue;
    end
    % List all CSV files
    files = dir(fullfile(full_folder, '*.csv'));
    if isempty(files)
        fprintf(fid, 'Warning: No CSV files in %s. Skipping.\n', folder_name);
        continue;
    end
    % Extract timestamps from filenames for sorting
    timestamps = NaT(length(files), 1); % Use datetime array
    valid_files = true(length(files), 1);
    for j = 1:length(files)
        file_name = files(j).name;
        % Assume format: data_YYYY-MM-DD_HH-mm-ss.csv
        date_str = extractBetween(file_name, 6, 24); % Positions 6 to 24 for date
        if isempty(date_str)
            fprintf(fid, 'Invalid filename format: %s. Skipping file.\n', file_name);
            valid_files(j) = false;
            continue;
        end
        try
            timestamps(j) = datetime(date_str, 'InputFormat', 'yyyy-MM-dd_HH-mm-ss');
        catch e
            fprintf(fid, 'Failed to parse date in %s: %s. Skipping file.\n', file_name, e.message);
            valid_files(j) = false;
        end
    end
    % Sort files by timestamp
    [~, sort_idx] = sort(timestamps(valid_files));
    sorted_files = files(valid_files);
    sorted_files = sorted_files(sort_idx);
    sorted_timestamps = timestamps(valid_files);
    sorted_timestamps = sorted_timestamps(sort_idx);
    sorted_timestamps_list{i} = sorted_timestamps;
    sorted_files_list{i} = sorted_files;
    % Initialize merged data as table
    merged = table();
    % Define column names based on folder
    if strcmp(folder_name, 'Arduino M')
        sensor_cols = arrayfun(@(x) sprintf('M%d', x), 1:16, 'UniformOutput', false);
    else
        sensor_cols = arrayfun(@(x) sprintf('S%d', x), 1:16, 'UniformOutput', false);
    end
    col_names_base = [{'Run_Time_s'}, sensor_cols, {'Error'}];
    col_names = [col_names_base, {'Original_File'}]; % Add tracking column
    % Read and append each file (in sorted order, no sorting times)
    for j = 1:length(sorted_files)
        file_name = sorted_files(j).name;
        full_path = fullfile(full_folder, file_name);
        try
            data = readmatrix(full_path);
            if size(data, 2) ~= 18
                fprintf(fid, 'Warning: File %s has %d columns (expected 18). Skipping.\n', file_name, size(data, 2));
                continue;
            end
        catch e
            fprintf(fid, 'Error reading %s: %s. Skipping.\n', file_name, e.message);
            continue;
        end
        data_table = array2table(data, 'VariableNames', col_names_base);
        data_table.Original_File = repmat({file_name}, height(data_table), 1);
        merged = [merged; data_table];
        fprintf(fid, 'Appended %s (%d rows).\n', file_name, height(data_table));
    end
    merged_data{i} = merged;
    fprintf(fid, 'Merged %s (%d rows total).\n', folder_name, height(merged));
end
% Close log
fprintf(fid, 'Part Alpha completed at %s\n', datestr(now));
fclose(fid);

% Step 3: Split into runs and save per run CSVs, print start/end/duration per run
run_data_M = {};
run_data_S = {};
for i = 1:2
    arduino = arduino_types{i};
    merged = merged_data{i};
    sorted_timestamps = sorted_timestamps_list{i};
    sorted_files = sorted_files_list{i};
    if isempty(merged)
        disp(['No data for ' arduino '. Skipping.']);
        continue;
    end
    times = merged.Run_Time_s;
    % Find resets where times(k) < times(k-1) (decrease)
    reset_idx = find(times(2:end) < times(1:end-1));
    break_starts = [1; reset_idx + 1];
    break_ends = [reset_idx; height(merged)];
    num_runs = length(break_starts);
    disp([arduino ' number of runs: ' num2str(num_runs)]);
    for r = 1:num_runs
        start_row = break_starts(r);
        end_row = break_ends(r);
        run_data = merged(start_row:end_row, :);
        % Find first and last file in run for dates
        first_file_name = run_data.Original_File{1};
        last_file_name = run_data.Original_File{end};
        first_file_idx = find(strcmp(first_file_name, {sorted_files.name}), 1);
        last_file_idx = find(strcmp(last_file_name, {sorted_files.name}), 1);
        start_date = sorted_timestamps(first_file_idx);
        end_date = sorted_timestamps(last_file_idx);
        duration = end_date - start_date;
        disp([arduino ' Run ' num2str(r) ' starts at: ' datestr(start_date, 'yyyy-mm-dd HH:MM:SS')]);
        disp([arduino ' Run ' num2str(r) ' ends at: ' datestr(end_date, 'yyyy-mm-dd HH:MM:SS')]);
        disp([arduino ' Run ' num2str(r) ' duration: ' char(duration)]);
        run_file = fullfile(interm_dir, sprintf('Run%d_%s.csv', r, arduino));
        writetable(run_data, run_file);
        disp(['Saved ' run_file ' (' num2str(height(run_data)) ' rows).']);
        if i == 1
            run_data_M{r} = run_data;
        else
            run_data_S{r} = run_data;
        end
    end
end

% Step 4: Create a new plot for each run
num_runs = max(length(run_data_M), length(run_data_S)); % Assume same, but max for safety
m_sensor_columns = arrayfun(@(x) sprintf('M%d', x), 1:16, 'UniformOutput', false);
s_sensor_columns = arrayfun(@(x) sprintf('S%d', x), 1:16, 'UniformOutput', false);
for r = 1:num_runs
    figure('Name', sprintf('Run %d - All 32 Channels Raw', r), 'NumberTitle', 'off');
    
    % Subplot for M
    subplot(2,1,1);
    hold on;
    if r <= length(run_data_M) && ~isempty(run_data_M{r})
        m_run = run_data_M{r};
        m_times = m_run.Run_Time_s;
        colors = lines(16);
        for c = 1:16
            col = m_sensor_columns{c};
            plot(m_times, m_run.(col), '-', 'Color', colors(c, :), 'LineWidth', 1.5, 'DisplayName', col);
        end
    end
    title(sprintf('M Channels - Run %d Raw', r));
    xlabel('Time (s)');
    ylabel('Value');
    legend('show', 'Location', 'bestoutside');
    grid on;
    hold off;
    
    % Subplot for S
    subplot(2,1,2);
    hold on;
    if r <= length(run_data_S) && ~isempty(run_data_S{r})
        s_run = run_data_S{r};
        s_times = s_run.Run_Time_s;
        colors = lines(16);
        for c = 1:16
            col = s_sensor_columns{c};
            plot(s_times, s_run.(col), '-', 'Color', colors(c, :), 'LineWidth', 1.5, 'DisplayName', col);
        end
    end
    title(sprintf('S Channels - Run %d Raw', r));
    xlabel('Time (s)');
    ylabel('Value');
    legend('show', 'Location', 'bestoutside');
    grid on;
    hold off;
    
    % Save as interactive .fig file
    fig_file = fullfile(diag_dir, sprintf('Plot_Run%d_All_32.fig', r));
    savefig(gcf, fig_file);
    disp(['Saved interactive plot to ' fig_file '.']);
end
disp('Pipeline completed.');