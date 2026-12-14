function baselines = baselineRunMed(data)
% baselineRunMed computes a running median baseline for multichannel data.
%
% Input:
%   data: NxM matrix, where column 1 is time, and columns 2:M are voltage traces
% Output:
%   baselines: Nx(M-1) matrix of baseline signals (running medians)

    n = size(data, 1);           % Number of time points
    numTraces = size(data, 2) - 1;  % Number of voltage channels

    % Compute Turlach-style window size (odd number)
    k = 1 + 2 * min(floor((n - 1)/2), ceil(0.1 * n));
    m = min(k, 24001);  % Cap window size to prevent excessive smoothing

    baselines = zeros(n, numTraces);  % Preallocate output

    for i = 1:numTraces
        trace = data(:, i + 1);  % Skip the time column
        % Apply MATLAB's built-in median filter
        baselines(:, i) = medfilt1(trace, m, 'truncate');
    end
end
