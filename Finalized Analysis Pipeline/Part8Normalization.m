% Define input and output directories
input_dir = '/Users/calebrowe/Documents/FLIXA Analysis/SD WT Fumin/Exp 1 w Blip Based Exclusion/Specific Metrics Tables';
output_dir = fullfile(fileparts(input_dir), 'Normalized Specific Metrics Tables');

% Create output directory if it doesn't exist
if ~exist(output_dir, 'dir')
    mkdir(output_dir);
end

% Get list of files in input directory (assuming CSV files; adjust extension if needed)
files = dir(fullfile(input_dir, '*.csv'));

% Process each file
for i = 1:length(files)
    % Read the file
    filename = fullfile(input_dir, files(i).name);
    T = readtable(filename);
    
    % Assume columns: 1 - Fly_Numbers, 2 - Fly_condition, 3:end - Day metrics
    % Determine number of days
    num_cols = size(T, 2);
    if num_cols < 5 || num_cols > 6
        warning(['Unexpected number of columns in file: ' files(i).name '. Skipping.']);
        continue;
    end
    
    % Get unique conditions (assuming Fly_condition is a string or cellstr)
    conditions = unique(T.Fly_Condition);
    
    % Normalize for each condition
    for c = 1:length(conditions)
        cond = conditions{c};
        idx = strcmp(T.Fly_Condition, cond);  % Use == if categorical
        
        % Compute average of Day 1, omitting NaNs
        day1_vals = T{idx, 3};
        avg_day1 = mean(day1_vals, 'omitnan');
        
        % If avg_day1 is NaN (all NaNs in Day1) or 0, normalization would be problematic,
        % but per instructions, pretend NaNs don't exist - division by NaN yields NaN
        if isnan(avg_day1) || avg_day1 == 0
            % Leave as is or set to NaN; here division will handle as NaN
            avg_day1 = NaN;  % Explicitly set to ensure NaN output
        end
        
        % Normalize all day columns (3 to end)
        for col = 3:num_cols
            T{idx, col} = T{idx, col} / avg_day1;
        end
    end
    
    % Write the normalized table to output directory
    out_filename = fullfile(output_dir, files(i).name);
    writetable(T, out_filename);
end

disp('Normalization complete. Output files saved in:');
disp(output_dir);