% ====================================================
% MASTER METRICS TABLE CREATION & SPECIFIC METRICS TABLES
% ====================================================
% This script:
% 1. Checks for Day* subfolders in experimentFolder:
% - If present, rebuilds and overwrites MasterMetrics.csv
% from Metrics.csv in each Day* folder.
% - If absent, uses existing master table or errors if none exists.
% 2. Generates specific metrics tables from the master table in experimentFolder:
% - One table per metric index (e.g., Metric1_TotalNumberOfInteractions.csv)
% - Saved in Specific Metrics Tables subfolder within experimentFolder
% ====================================================
%% --------------------------- %%
% === SET FOLDER === %
%% --------------------------- %%
% experimentFolder: Where master table is created (if subfolders exist), exists (if no subfolders),
% and where specific metrics tables are saved
experimentFolder = '/Users/calebrowe/Documents/FLIXA Analysis/SD WT Fumin/Exp 1 w Blip Based Exclusion';
% Master table output
outputMaster = fullfile(experimentFolder, 'MasterMetrics.csv');
%% --------------------------- %%
% === CHECK FOR DAY* SUBFOLDERS === %
%% --------------------------- %%
dirInfo = dir(experimentFolder);
isSubfolder = [dirInfo.isdir] & ~ismember({dirInfo.name}, {'.', '..'});
dayFolders = {dirInfo(isSubfolder).name};
dayFolders = dayFolders(startsWith(dayFolders, 'Day', 'IgnoreCase', true));
subfoldersExist = ~isempty(dayFolders);
%% --------------------------- %%
% === BUILD OR USE MASTER TABLE === %
%% --------------------------- %%
if subfoldersExist
    % Sort day folders numerically
    dayNumbers = cellfun(@(x) str2double(regexp(x, '\d+', 'match', 'once')), dayFolders);
    [~, sortIdx] = sort(dayNumbers);
    dayFolders = dayFolders(sortIdx);
    % Build master table
    master = table();
    for k = 1:numel(dayFolders)
        dayFolderName = dayFolders{k};
        dayNum = dayNumbers(k);
        dayPrefix = ['Day' num2str(dayNum)]; % e.g., 'Day3' without space
        dayFolder = fullfile(experimentFolder, dayFolderName);
        % Metrics file
        metricsFile = fullfile(dayFolder, 'Metrics.csv');
        if exist(metricsFile, 'file')
            T = readtable(metricsFile, 'VariableNamingRule', 'preserve');
            % Select Fly_Numbers, Fly_Condition, and metrics (exclude Channel_#, Day)
            vars = T.Properties.VariableNames;
            exclude = {'Channel_#', 'Day'};
            metricColumns = vars(~ismember(vars, exclude));
            T = T(:, metricColumns);
            % Rename metric columns with day prefix
            oldNames = T.Properties.VariableNames;
            newNames = oldNames;
            metricStartIdx = find(ismember(oldNames, '1TotalNumberOfInteractions'));
            if ~isempty(metricStartIdx)
                for i = metricStartIdx:numel(oldNames)
                    newNames{i} = sprintf('%s_%s', dayPrefix, oldNames{i});
                end
            end
            T.Properties.VariableNames = newNames;
            % Outer-join on Fly_Numbers and Fly_Condition
            if isempty(master)
                master = T;
            else
                master = outerjoin(master, T, 'Keys', {'Fly_Numbers', 'Fly_Condition'}, 'MergeKeys', true);
            end
        else
            warning('Skipping %s: missing Metrics.csv', dayFolderName);
        end
    end
    % Sort by Fly_Numbers
    if ~isempty(master)
        [~, sortIdx] = sort(master.('Fly_Numbers'));
        master = master(sortIdx, :);
    end
    % Save (overwrite) master table if any data was collected
    if ~isempty(master)
        writetable(master, outputMaster);
        fprintf('[INFO] Overwrote master metrics to %s\n', outputMaster);
        fprintf('[SUCCESS] Master metrics table generated.\n\t%s\n', outputMaster);
    else
        warning('No metrics data collected from subfolders. Master table not written.');
    end
else
    % Check for existing master table
    if exist(outputMaster, 'file')
        fprintf('[INFO] No Day* subfolders found. Using existing master table:\n\t%s\n', outputMaster);
    else
        error('No Day* subfolders found in %s, and no master table (%s) exists.', ...
            experimentFolder, outputMaster);
    end
end
%% --------------------------- %%
% === SPECIFIC METRICS TABLES === %
%% --------------------------- %%
% Process master table if it exists
if exist(outputMaster, 'file')
    M = readtable(outputMaster, 'VariableNamingRule', 'preserve');
    % Verify expected columns
    if ~ismember('Fly_Numbers', M.Properties.VariableNames) || ~ismember('Fly_Condition', M.Properties.VariableNames)
        warning('Master table %s is missing Fly_Numbers or Fly_Condition columns. Skipping specific tables.', outputMaster);
    else
        % Make an output folder inside experimentFolder
        outDir = fullfile(experimentFolder, 'Specific Metrics Tables');
        if ~exist(outDir, 'dir')
            mkdir(outDir);
        end
        % Parse DayX_Metric columns (skip first two: Fly_Numbers, Fly_Condition)
        vars = M.Properties.VariableNames(3:end);
        info = struct('varName', {}, 'day', {}, 'metricIdx', {}, 'metricName', {});
        for i = 1:numel(vars)
            v = vars{i};
            tk = regexp(v, 'Day(\d+)_(\d+)(.+)', 'tokens', 'once');
            if ~isempty(tk)
                info(end+1).varName = v;
                info(end).day = str2double(tk{1});
                info(end).metricIdx = str2double(tk{2});
                info(end).metricName = tk{3};
            end
        end
        % For each metric index, build & write its table
        allIdx = unique([info.metricIdx]);
        for mi = allIdx
            sel = info([info.metricIdx] == mi);
            [~, ord] = sort([sel.day]);
            sel = sel(ord);
            T = M(:, [{'Fly_Numbers', 'Fly_Condition'}, {sel.varName}]);
            cleanName = sel(1).metricName;
            fname = sprintf('Metric%d_%s.csv', mi, cleanName);
            writetable(T, fullfile(outDir, fname));
        end
        fprintf('→ Wrote %d metric tables into:\n %s\n', numel(allIdx), outDir);
    end
else
    fprintf('[INFO] Skipping specific metrics tables: %s not found\n', outputMaster);
end
fprintf('\nAll done!\n');