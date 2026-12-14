% Path to the parent directory
parentPath = '/Users/calebrowe/Documents/FLIXA Analysis/SD WT Fumin/Exp 1 w Blip Based Exclusion';

% Path to the directory containing the normalized CSV files
dataPath = fullfile(parentPath, 'Normalized Specific Metrics Tables');

% Path to the directory containing the original CSV files
originalDataPath = fullfile(parentPath, 'Specific Metrics Tables');

% Path to save heatmaps
heatMapPath = fullfile(parentPath, 'Heat Mapping');
if ~exist(heatMapPath, 'dir')
    mkdir(heatMapPath);
end

% Get list of all .csv files in the directory
files = dir(fullfile(dataPath, '*.csv'));

% Number of files (metrics)
num_files = length(files);

% Extract metric numbers for sorting
metric_nums = zeros(num_files, 1);
for i = 1:num_files
    fileName = files(i).name;
    baseName = erase(fileName, '.csv');
    parts = split(baseName, '_');
    if startsWith(parts{1}, 'Metric')
        num_str = extractAfter(parts{1}, 'Metric');
        metric_nums(i) = str2double(num_str);
    end
end

% Sort files by metric number descending (highest to lowest)
[~, sortIdx] = sort(metric_nums, 'descend');
files = files(sortIdx);

% Determine the maximum number of days across all files
max_day = 0;
day_names = {}; % To collect unique day strings

for i = 1:num_files
    fullFileName = fullfile(dataPath, files(i).name);
    t = readtable(fullFileName, 'VariableNamingRule', 'preserve');
    
    % Identify day columns (starting with 'Day')
    var_names = t.Properties.VariableNames;
    day_cols = startsWith(var_names, 'Day');
    day_var_names = var_names(day_cols);
    
    % Extract day numbers from column names like 'Day1_...', 'Day2_...'
    for d = 1:length(day_var_names)
        tokens = regexp(day_var_names{d}, 'Day(\d+)_', 'tokens');
        if ~isempty(tokens)
            day_num = str2double(tokens{1}{1});
            max_day = max(max_day, day_num);
        end
    end
end

% Assume days are from 1 to max_day
num_days = max_day;
unique_days_str = arrayfun(@(x) sprintf('Day %d', x), 1:num_days, 'UniformOutput', false);

% Initialize matrices for each condition (rows: metrics/files, columns: days)
WT_matrix = NaN(num_files, num_days);
Fumin_matrix = NaN(num_files, num_days);
SD_matrix = NaN(num_files, num_days);

% Initialize averages for each condition
WT_avgs = NaN(num_files, 1);
Fumin_avgs = NaN(num_files, 1);
SD_avgs = NaN(num_files, 1);

% Base row names (metric names from file names without .csv)
base_rownames = cell(1, num_files);

% Process each file
for i = 1:num_files
    fileName = files(i).name;
    baseName = erase(fileName, '.csv');
    % Parse the baseName to format as '##: Title'
    parts = split(baseName, '_');
    if startsWith(parts{1}, 'Metric')
        num_str = extractAfter(parts{1}, 'Metric');
        title = strjoin(parts(2:end), ' ');
        base_rownames{i} = [num_str ': ' title];
    else
        base_rownames{i} = baseName; % Fallback if not matching
    end
    fullFileName = fullfile(dataPath, fileName);
    
    t = readtable(fullFileName, 'VariableNamingRule', 'preserve');
    
    % Extract conditions and data
    conditions = t.Fly_Condition;
    var_names = t.Properties.VariableNames;
    day_cols = startsWith(var_names, 'Day');
    day_var_names = var_names(day_cols);
    data = table2array(t(:, day_cols)); % Numeric matrix: rows flies, cols days
    
    % Map day_var_names to day indices
    day_indices = zeros(1, length(day_var_names));
    for d = 1:length(day_var_names)
        tokens = regexp(day_var_names{d}, 'Day(\d+)_', 'tokens');
        if ~isempty(tokens)
            day_indices(d) = str2double(tokens{1}{1});
        end
    end
    
    % Unique conditions
    unique_conds = unique(conditions);
    
    % Read original file to compute Day 1 avg
    fullOriginalFileName = fullfile(originalDataPath, fileName);
    t_orig = readtable(fullOriginalFileName, 'VariableNamingRule', 'preserve');
    
    % Compute Day 1 avg for each condition
    for c = 1:length(unique_conds)
        cond = unique_conds{c};
        idx = strcmp(t_orig.Fly_Condition, cond);
        day1_vals = t_orig{idx, 3}; % Assuming column 3 is Day1
        avg_day1 = mean(day1_vals, 'omitnan');
        if isnan(avg_day1) || avg_day1 == 0
            avg_day1 = NaN;
        end
        
        switch cond
            case 'WT'
                WT_avgs(i) = avg_day1;
            case 'Fumin'
                Fumin_avgs(i) = avg_day1;
            case 'SD'
                SD_avgs(i) = avg_day1;
        end
    end
    
    % Compute means for each condition and day from normalized data
    for c = 1:length(unique_conds)
        cond = unique_conds{c};
        flies_this_cond = strcmp(conditions, cond);
        
        for d = 1:length(day_var_names)
            day_idx = day_indices(d);
            if day_idx == 0
                continue; % Skip if no day number found
            end
            values = data(flies_this_cond, d);
            values = values(~isnan(values)); % Exclude NaNs
            if ~isempty(values)
                mean_val = mean(values);
                switch cond
                    case 'WT'
                        WT_matrix(i, day_idx) = mean_val;
                    case 'Fumin'
                        Fumin_matrix(i, day_idx) = mean_val;
                    case 'SD'
                        SD_matrix(i, day_idx) = mean_val;
                end
            end
        end
    end
end

% Create custom row names for each condition
WT_rownames = cell(1, num_files);
Fumin_rownames = cell(1, num_files);
SD_rownames = cell(1, num_files);
for i = 1:num_files
    WT_rownames{i} = [base_rownames{i} ' (Day 1 Avg: ' num2str(WT_avgs(i)) ')'];
    Fumin_rownames{i} = [base_rownames{i} ' (Day 1 Avg: ' num2str(Fumin_avgs(i)) ')'];
    SD_rownames{i} = [base_rownames{i} ' (Day 1 Avg: ' num2str(SD_avgs(i)) ')'];
end

% Create WT heatmap
figure(1);
h1 = heatmap(unique_days_str, WT_rownames, WT_matrix);
h1.Title = 'WT Heatmap';
h1.Colormap = jet; % Dark blue for low, red for high
h1.MissingDataColor = [0.8 0.8 0.8]; % Gray for missing data
h1.FontSize = 14; % Larger font size for labels

% Save WT heatmap as .fig
savefig(figure(1), fullfile(heatMapPath, 'WT_Heatmap.fig'));

% Create Fumin heatmap
figure(2);
h2 = heatmap(unique_days_str, Fumin_rownames, Fumin_matrix);
h2.Title = 'Fumin Heatmap';
h2.Colormap = jet; % Dark blue for low, red for high
h2.MissingDataColor = [0.8 0.8 0.8]; % Gray for missing data
h2.FontSize = 14; % Larger font size for labels

% Save Fumin heatmap as .fig
savefig(figure(2), fullfile(heatMapPath, 'Fumin_Heatmap.fig'));

% Create SD heatmap
figure(3);
h3 = heatmap(unique_days_str, SD_rownames, SD_matrix);
h3.Title = 'SD Heatmap';
h3.Colormap = jet; % Dark blue for low, red for high
h3.MissingDataColor = [0.8 0.8 0.8]; % Gray for missing data
h3.FontSize = 14; % Larger font size for labels

% Save SD heatmap as .fig
savefig(figure(3), fullfile(heatMapPath, 'SD_Heatmap.fig'));