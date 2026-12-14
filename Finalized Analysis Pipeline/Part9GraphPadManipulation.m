% Define input and output directories
input_dir = '/Users/calebrowe/Documents/FLIXA Analysis/SD WT Fumin/Exp 1 w Blip Based Exclusion/Normalized Specific Metrics Tables';
output_dir = fullfile(fileparts(input_dir), 'For GraphPad');

% Create output directory if it doesn't exist
if ~exist(output_dir, 'dir')
    mkdir(output_dir);
end

% Get list of files in input directory (assuming CSV files; adjust extension if needed)
files = dir(fullfile(input_dir, '*.csv'));

% Define the order of conditions
cond_order = {'WT', 'SD', 'Fumin'};

% Process each file
for i = 1:length(files)
    % Read the file
    filename = fullfile(input_dir, files(i).name);
    T = readtable(filename);
    
    % After: T = readtable(filename);
disp(['Processing: ' files(i).name]);
disp('Column names:');
disp(T.Properties.VariableNames);
disp('First few rows:');
disp(T(1:min(3,height(T)),:));
    % Assume columns: 1 - Fly_Numbers (numeric), 2 - Fly_condition (string), 3:end - Day metrics
    % Get day column names
    day_cols = T.Properties.VariableNames(3:end);
    num_days = length(day_cols);
    
    if num_days < 3 || num_days > 4
        warning(['Unexpected number of day columns in file: ' files(i).name '. Skipping.']);
        continue;
    end
    
    % Create new table with 'Day' column
    newT = table();
    newT.Day = day_cols';  % Transpose to column vector
    
    % Process each condition in specified order
    for c = 1:length(cond_order)
        cond = cond_order{c};
        idx = strcmp(T.Fly_Condition, cond);
        
        if ~any(idx)
            continue;  % Skip if no flies in this condition
        end
        
        subT = T(idx, :);
        
        % Sort by Fly_Numbers ascending
        [~, sort_idx] = sort(subT.Fly_Numbers);
        subT = subT(sort_idx, :);
        
        % Add columns for each fly
        for f = 1:height(subT)
            fly_num = subT.Fly_Numbers(f);
            col_name = sprintf('%s_Fly%d', cond, fly_num);
            newT.(col_name) = subT{f, 3:end}';  % Transpose row to column, preserves NaNs
        end
    end
    
    % Write the reorganized table to output directory
    out_filename = fullfile(output_dir, files(i).name);
    writetable(newT, out_filename);
end

disp('Reorganization for GraphPad complete. Output files saved in:');
disp(output_dir);