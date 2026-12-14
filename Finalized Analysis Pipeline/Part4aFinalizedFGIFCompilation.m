% Parent directory
parentDir = '/Users/calebrowe/Documents/FLIXA Analysis/Microbiome/Escalation 3';
% Days in order
days = {'Day 1', 'Day 2', 'Day 3', 'Day 4', 'Day 5'};
% Output directory for GIFs
outputDir = fullfile(parentDir, 'GIFs');
if ~exist(outputDir, 'dir')
    mkdir(outputDir);
end
% Use a containers.Map to group files by Fly#_Condition
flyData = containers.Map('KeyType', 'char', 'ValueType', 'any');
% Scan all days and collect files
for i = 1:length(days)
    day = days{i};
    dayDir = fullfile(parentDir, day, 'ExtractedPlots');
    fprintf('Checking directory: %s\n', dayDir);
if exist(dayDir, 'dir')
        fprintf('Directory exists for %s.\n', day);
% Assuming plots are .png; change to *.jpg or other if needed
        plotFiles = dir(fullfile(dayDir, '*.png'));
        fprintf('Found %d files in %s.\n', length(plotFiles), dayDir);
for j = 1:length(plotFiles)
            filePath = fullfile(plotFiles(j).folder, plotFiles(j).name);
            baseName = plotFiles(j).name;
            fprintf('Processing file: %s\n', baseName);
% Parse filename: e.g., Fly1_VEH_Day_1.png
            parts = split(baseName, '_');
if length(parts) < 4
                fprintf('Skipping: Invalid parts count (%d) for %s\n', length(parts), baseName);
continue; % Skip malformed names
end
            flyNum = parts{1}; % e.g., Fly1
            condition = parts{2}; % e.g., VEH
            dayStr = parts{3}; % e.g., Day
if ~strcmp(dayStr, 'Day')
                fprintf('Skipping: Expected "Day" but got "%s" for %s\n', dayStr, baseName);
continue;
end
            dayNumStr = erase(parts{4}, '.png'); % e.g., 1 (remove extension if present)
            dayNum = str2double(dayNumStr);
if isnan(dayNum)
                fprintf('Skipping: Invalid day number "%s" for %s\n', dayNumStr, baseName);
continue;
end
            flyCondition = [flyNum '_' condition]; % e.g., Fly1_VEH
            fprintf('Parsed: FlyCondition=%s, DayNum=%d, File=%s\n', flyCondition, dayNum, filePath);
% Add to map: store as Nx2 cell array with {dayNum, filePath}
if isKey(flyData, flyCondition)
                current = flyData(flyCondition);
                current(end+1, :) = {dayNum, filePath};
                flyData(flyCondition) = current;
else
                flyData(flyCondition) = {dayNum, filePath};
end
end
else
        fprintf('Directory does not exist for %s.\n', day);
end
end
% For each unique Fly#_Condition, create GIF if there are files
flyKeys = keys(flyData);
fprintf('Total unique Fly_Conditions found: %d\n', length(flyKeys));
for k = 1:length(flyKeys)
    flyCondition = flyKeys{k};
    dayFiles = flyData(flyCondition);
if isempty(dayFiles)
        fprintf('No files for %s, skipping.\n', flyCondition);
continue;
end
% Sort by dayNum and remove duplicates (keep first occurrence for each day)
    [~, uniqueIdx] = unique(cell2mat(dayFiles(:,1)), 'stable');
    dayFiles = dayFiles(uniqueIdx, :);
    fprintf('Processing %s with %d unique days.\n', flyCondition, size(dayFiles, 1));
% Get image size from the first available plot
    firstFilePath = dayFiles{1, 2};
try
        sampleImg = imread(firstFilePath);
        [plotHeight, plotWidth, c] = size(sampleImg);
if c ~= 3
            fprintf('Warning: Image not RGB for %s, may cause issues.\n', flyCondition);
end
catch ME
        fprintf('Error reading sample image %s: %s. Skipping %s.\n', firstFilePath, ME.message, flyCondition);
continue;
end
% Calculate cropping amounts
total_units = 11.5;
new_units = 9.65;
remove_units = total_units - new_units;
left_remove_units = 1;
right_remove_units = remove_units - left_remove_units;
pixels_per_unit = plotWidth / total_units;
crop_left = round(left_remove_units * pixels_per_unit);
crop_right = round(right_remove_units * pixels_per_unit);
new_width = plotWidth - crop_left - crop_right;
if new_width <= 0
    fprintf('Error: Cropping amounts exceed width for %s. Skipping.\n', flyCondition);
    continue;
end
fprintf('Original dimensions: %d x %d px (height x width)\n', plotHeight, plotWidth);
fprintf('Cropping: left=%d px, right=%d px, new width=%d px\n', crop_left, crop_right, new_width);
fprintf('New dimensions: %d x %d px (height x width)\n', plotHeight, new_width);
% Assume DPI for GIF in PowerPoint on Mac is 72
DPI = 72;
desired_width_inches = 6.5;
desired_height_inches = 3.5;
final_width = round(desired_width_inches * DPI);
final_height = round(desired_height_inches * DPI);
fprintf('Resizing to final dimensions for desired insert size: %d x %d px (height x width)\n', final_height, final_width);
% Load images and create GIF, inserting placeholders for missing days 1-5
    first = true;
    gifPath = fullfile(outputDir, [flyCondition '.gif']);
for day = 1:5
% Find if day exists
        idx = find(cell2mat(dayFiles(:,1)) == day);
if ~isempty(idx)
            filePath = dayFiles{idx, 2};
            fprintf('Adding real frame for Day %d from: %s\n', day, filePath);
try
                img = imread(filePath);
% Resize if not matching the sample size
if size(img,1) ~= plotHeight || size(img,2) ~= plotWidth
                    img = imresize(img, [plotHeight plotWidth]);
                    fprintf('Resized image for Day %d to %dx%d.\n', day, plotHeight, plotWidth);
end
fprintf('Before cropping Day %d: %d x %d px (height x width)\n', day, size(img,1), size(img,2));
% Crop the image
                img = img(:, crop_left + 1 : crop_left + new_width, :);
fprintf('After cropping Day %d: %d x %d px (height x width)\n', day, size(img,1), size(img,2));
% Resize to final dimensions
                img = imresize(img, [final_height final_width]);
fprintf('After resizing Day %d: %d x %d px (height x width)\n', day, size(img,1), size(img,2));
catch ME
                fprintf('Error reading %s: %s. Using placeholder instead.\n', filePath, ME.message);
                idx = []; % Treat as missing
end
end
if isempty(idx)
% Create placeholder image with final dimensions
            fprintf('Creating placeholder for missing Day %d.\n', day);
            f = figure('Visible', 'off', 'Units', 'pixels', 'Position', [0 0 final_width final_height]);
            ax = axes('Parent', f, 'Units', 'normalized', 'Position', [0 0 1 1], 'Visible', 'off');
            image(ax, ones(final_height, final_width, 3) * 255); % White background
            set(ax, 'YDir', 'normal', 'XLim', [0.5 final_width+0.5], 'YLim', [0.5 final_height+0.5]);
            text(final_width/2, final_height/2, sprintf('Missing Day %d', day), ...
'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
'FontSize', 30, 'Color', 'k', 'Units', 'data');
            frame = getframe(ax);
            img = frame.cdata;
            close(f);
% Resize if necessary (e.g., due to DPI scaling)
if size(img,1) ~= final_height || size(img,2) ~= final_width
                img = imresize(img, [final_height final_width]);
                fprintf('Resized placeholder for Day %d to %dx%d.\n', day, final_height, final_width);
end
fprintf('Placeholder for Day %d: %d x %d px (height x width)\n', day, size(img,1), size(img,2));
end
% Convert to indexed and write to GIF
try
            [imgIndexed, cmap] = rgb2ind(img, 256);
if first
% Write first frame
                imwrite(imgIndexed, cmap, gifPath, 'gif', 'LoopCount', Inf, 'DelayTime', 5); % 5 second delay
                first = false;
                fprintf('Wrote first frame to %s\n', gifPath);
else
% Append subsequent frames
                imwrite(imgIndexed, cmap, gifPath, 'gif', 'WriteMode', 'append', 'DelayTime', 5);
                fprintf('Appended frame to %s\n', gifPath);
end
catch ME
            fprintf('Error writing frame for Day %d: %s\n', day, ME.message);
continue;
end
end
if ~first
        fprintf('Created GIF: %s\n', gifPath);
else
        fprintf('No valid frames for %s, GIF not created.\n', flyCondition);
end
end
fprintf('Script completed.\n');