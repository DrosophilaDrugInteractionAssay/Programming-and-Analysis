# Finalized Analysis Pipeline

MATLAB pipeline that takes raw 32-channel recordings from the two-Mega acquisition
setup and produces per-fly interaction metrics, group comparison plots, and
heatmaps. There are pipelines for previous iterations in the programming folder under
Previous pipeline variations.

The pipeline is a sequence of numbered scripts run one at a time from the MATLAB
editor. It is not a single callable function — each script sets its own paths at the
top, runs to completion, and writes files that the next script reads. Two points
require manual input between steps.

---

## Input

Raw acquisition output, arranged per experiment day:

```
<Day folder>/
  Raw/
    Arduino M/    data_YYYY-MM-DD_HH-MM-SS.csv   (Run_Time_s, m1..m16, Error)
    Arduino S/    data_YYYY-MM-DD_HH-MM-SS.csv   (Run_Time_s, s1..s16, Error)
```

These are written by the 3rd-iteration acquisition scripts — see
`../../C++ Files for Flashing Microcontrollers/3rd Iteration - 32 Channel Dual Mega/`.

Channels are referred to throughout as `M1`–`M16` and `S1`–`S16`, one channel per
fly, up to 32 flies per day.

---

## Run order

| # | Script | Reads | Writes |
|---|---|---|---|
| 1 | `Part1FirstMergeWrunDetection.m` | `Raw/Arduino M`, `Raw/Arduino S` | `PreProcessing_Intermediates/Run{N}_{M,S}.csv`, diagnostic plots + log |
| 2 | `Part2PreProcessingAfterRunSelection.m` | `Run{N}_{M,S}.csv` | `PreprocessedData.csv`, duplicate/time diagnostics |
| 3 | `Part3PreExcludeBaseliningNLabelling.m` | `PreProcessedData.csv` | `Pre-Exclusion Data/{Cleaned,Baseline,Interaction}Data.csv`, `Labelling.csv` template, per-channel plots |
| — | **manual: fill in `Labelling.csv`** | | |
| 4 | `Part4PrettyPlots.m` *or* `Part4bPrettyPlotsWBlipRemoval.m` | `InteractionData.csv`, `Labelling.csv` | `ExtractedData/ExtractedData.csv`, `ExtractedPlots/*.png` |
| 5 | `Part5MetricsGeneration.m` | `ExtractedData.csv`, `Labelling.csv` | `Metrics.csv`, `BoutIndex.csv`, `BoutIndex1Min.csv` |
| 6 | `Part6CompileMetricsTables.m` | `Day*/Metrics.csv` | `MasterMetrics.csv`, `Specific Metrics Tables/Metric{N}_*.csv` |

Steps 1–5 run **per day**. Step 6 runs once per experiment and gathers every `Day*`
subfolder.

After step 6 the pipeline splits into two independent branches:

**Plotting branch** — reads `MasterMetrics.csv` directly:

| Script | Use when | `nD` |
|---|---|---|
| `Part7PlottingwDataPoints.m` | 5-day experiment, individual data points | 5 |
| `Part7PlottingDataPointsW4Days.m` | 4-day experiment, individual data points | 4 |
| `PlottingDataPointsW3Days.m` | 3-day experiment, individual data points | 3 |
| `Part7ExperimentalPlottingwSEM.m` | mean ± SEM instead of individual points | — |

The three data-point scripts are otherwise the same code; they differ only in `nD`
(line 97), the expected number of day columns. A metric whose column count does not
match `nD` is skipped with a warning rather than plotted, so pointing the wrong
variant at an experiment produces an empty output folder and a wall of
`[WARNING] Skipping metric N` messages. Either pick the matching variant or edit
`nD`.

**Normalization branch** — reads `Specific Metrics Tables/`:

| # | Script | Reads | Writes |
|---|---|---|---|
| 8 | `Part8Normalization.m` | `Specific Metrics Tables/` | `Normalized Specific Metrics Tables/` |
| 9 | `Part9GraphPadManipulation.m` | `Normalized Specific Metrics Tables/` | `For GraphPad/` |
| 10 | `Part10HeatMapping.m` | normalized **and** original metrics tables | `Heat Mapping/` |

`Part10HeatMapping.m` reads both the normalized and the original tables, so
`Part8Normalization.m` must run before it.

There is no `Part7` in the numbering of the normalization branch — the plotting
scripts occupy that slot.

---

## Manual intervention points

**1. Run selection, between steps 1 and 2.**
`Part1` splits the day's recording into runs wherever the timestamp decreases
(indicating the acquisition script was restarted) and plots each run. Inspect the
plots, choose the run to analyze, and set `run_num` at the top of `Part2`.

**2. Channel labelling, between steps 3 and 4.**
`Part3` writes a 32-row `Labelling.csv` template in the day folder with columns
`Fly Numbers`, `Channel #`, `Fly Condition`, `Start time`. Fill in:

- `Channel #` — the channel for that fly, e.g. `M1`, `S7`
- `Fly Condition` — the group label, e.g. `WT`, `SD`, `Fumin`
- `Start time` — interaction start time in seconds

Rows left blank or set to `none` are skipped. Rows with `0` in all three fields save
placeholder data but are not plotted, which keeps fly numbering consistent across
days when a channel is unused. `Part5` excludes flies with `0` in `Fly Condition`
from the metrics table.

`Part3` will not overwrite an existing `Labelling.csv`, so re-running it after
filling the template is safe.

---

## What each stage does

**`Part1` — merge and run detection.** Reads every CSV in `Raw/Arduino M` and
`Raw/Arduino S` in filesystem-timestamp order, concatenates them without sorting,
and splits into runs at each point where `times(k) < times(k-1)`. Equal timestamps
are treated as duplicates and do not break a run. Non-destructive.

**`Part2` — preprocessing.** Eight internal stages, run as one script:

1. duplicate detection (time difference ≤ 0), logged with a `ChangeInDuplication`
   flag distinguishing stalled samples from repeated timestamps carrying new values
2. duplicate removal
3. post-removal duplicate verification
4. time series analysis
5. time series cleanup and interpolation onto a regular grid
6. full error report, including gaps > 0.5 s and an overall error rate
7. final merge of M and S into one 33-column table
8. raw vs preprocessed overlay plots saved as interactive `.fig`

**`Part3` — baselining.** Subtracts a running-median baseline
(`baselineRunMed.m`) from each channel and saves the baseline and the
baseline-subtracted interaction signal separately. Also writes the labelling
template and one plot per channel.

**`Part4` / `Part4b` — extraction.** Uses the filled `Labelling.csv` to cut a
1-hour window (`interactionDuration = 3600`) from each fly's trace starting at its
labelled start time, clips negative values to zero, and plots it.

`Part4b` **counts** blips — single samples above threshold with both neighbours
below — and prints the count on each plot. It does not remove them: the extracted
signal it writes is byte-identical to what `Part4` writes for the same input (see
potential bug A). The count appears to be there to inform manual exclusion via
`Labelling.csv`, which matches the `Exp 1 w Blip Based Exclusion` folder naming.
Choose `Part4b` when you want the blip counts annotated on the plots; the
`ExtractedData.csv` is the same either way.

**`Part5` — metrics.** Computes 34 per-fly metrics from the baseline-subtracted
signal against a fixed threshold of **0.05 V**:

- **#1–11** non-bout metrics: interaction counts, durations, intensity, slope
  fractions, time to peak, time to first interaction
- **#12–20** bout metrics, grouping events within **5 s** of each other
- **#21–25** interaction-size metrics (small 0.05–0.5 V, big > 0.5 V), blip counts,
  and first/last 30-minute interaction counts
- **#26–34** the bout metrics recomputed with a **60 s** grouping gap

Also writes per-bout start/end tables at both gap settings.

**`Part6` — aggregation.** Concatenates every `Day*/Metrics.csv` into
`MasterMetrics.csv`, then splits it into one CSV per metric. If no `Day*`
subfolders are found it uses the existing master table rather than rebuilding it.

**`Part8`–`Part10`, `Part7*`** — normalization within condition, GraphPad-shaped
export with conditions ordered `WT`, `SD`, `Fumin`, heatmaps, and group comparison
figures.

Note on `Part8`: every day column is divided by the **condition-level mean of day 1**
— not by each fly's own day-1 value. All flies in a condition share one divisor, so
day 1 normalizes to 1 on average across the group rather than to exactly 1 per fly.
If that group mean is 0, or is NaN because every day-1 value is missing, the whole
condition is written as NaN.

---

## GIF compilation (optional)

Four scripts assemble each fly's `ExtractedPlots` PNGs across days into a per-fly
animated GIF, grouped by `Fly#_Condition`. They are alternatives, not a sequence:

| Script | Difference |
|---|---|
| `Part4aFinalizedFGIFCompilation.m` | current version; 5 s frame delay, crops to axes |
| `GIFsWCropping.m` | 5 s delay, cropping variant |
| `NewGIFs.m` | 5 s delay, full figure |
| `GIFwMissingDayPlaceholder.m` | 1 s delay; inserts a placeholder for missing days |
| `Part7GIFtimeseriesCompilation.m` | 1 s delay, full figure |

All hardcode `days = {'Day 1' ... 'Day 5'}`; edit that list for shorter experiments.

---

## Helper function

`baselineRunMed.m` — running-median baseline via `medfilt1`. Window is
`1 + 2*min(floor((n-1)/2), ceil(0.1*n))`, capped at 24001 samples. Called only by
`Part3`. It must be on the MATLAB path or in the working directory; it is a function
file, not a script, and is not run directly.

---

## Before you run: paths are hardcoded

**Every script sets its own absolute path at the top, and in this archive they do
not all point at the same experiment.** These are working copies saved mid-analysis,
so each was last pointed wherever it was last used. Update all of them before
running against a new dataset.

| Script | Variable | Value in this archive |
|---|---|---|
| `Part1FirstMergeWrunDetection.m` | `parent_dir` | `SD WT Fumin/Exp 1/Day 4` |
| `Part2PreProcessingAfterRunSelection.m` | `parent_dir`, `run_num` | `SD WT Fumin/Exp 1/Day 4`, run 1 |
| `Part3PreExcludeBaseliningNLabelling.m` | `baseDir` | `SD WT Fumin/Exp 1/Day 4` |
| `Part4PrettyPlots.m` | `baseDir`, `dayStr` | `Exp 1 w Blip Based Exclusion/Day 4` |
| `Part4bPrettyPlotsWBlipRemoval.m` | `baseDir`, `dayStr` | `SD WT Fumin/Exp 1/Day 3` |
| `Part5MetricsGeneration.m` | `baseDir`, `dayStr` | `Exp 1 w Blip Based Exclusion/Day 4` |
| `Part6CompileMetricsTables.m` | `experimentFolder` | `Exp 1 w Blip Based Exclusion` |
| `Part7ExperimentalPlottingwSEM.m` | `experimentFolder` | `Exp 1 w Blip Based Exclusion` |
| `Part7PlottingDataPointsW4Days.m` | `experimentFolder` | `Exp 1 w Blip Based Exclusion` |
| `Part7PlottingwDataPoints.m` | `experimentFolder` | `Microbiome/Escalation 3` |
| `PlottingDataPointsW3Days.m` | `experimentFolder` | `Microbiome/Escalation 4` |
| `Part8Normalization.m` | `input_dir` | `Exp 1 w Blip Based Exclusion` |
| `Part9GraphPadManipulation.m` | `input_dir` | `Exp 1 w Blip Based Exclusion` |
| `Part10HeatMapping.m` | `parentPath` | `Exp 1 w Blip Based Exclusion` |
| `Part4aFinalizedFGIFCompilation.m` | `parentDir` | `Microbiome/Escalation 3` |
| `Part7GIFtimeseriesCompilation.m`, `GIFsWCropping.m`, `GIFwMissingDayPlaceholder.m`, `NewGIFs.m` | `parentDir` | `Microbiome/Escalation 2` |

All paths are rooted at `/Users/calebrowe/Documents/FLIXA Analysis/`.

`dayStr` in `Part4`, `Part4b`, and `Part5` is a separate variable from `baseDir` and
labels the output rows. **Changing `baseDir` without also changing `dayStr` will tag
a day's metrics with the wrong day** and silently corrupt the master table
assembled by `Part6`.

---

## Known issues

These are properties of the code as written, verified by reading the source.

**1. Filename case mismatch between `Part2` and `Part3`.**
`Part2` writes `PreprocessedData.csv` (lowercase `p` in "processed"); `Part3` looks
for `PreProcessedData.csv` (capital `P`). This works on a case-insensitive
filesystem such as default macOS APFS, and fails on a case-sensitive one — Linux, or
a case-sensitive Mac volume — with `[ERROR] No PreProcessedData CSV file found`.
Rename the file or change one of the two scripts before running elsewhere.

**2. `Part2` forces the M and S time vectors to match.**
In the final merge, if M and S have different row counts the longer is truncated to
the shorter, and if their timestamps differ at the first row the S time vector is
overwritten with M's. This is necessary because the two boards free-run
independently with no shared clock, but it means the merged timestamp is M's clock
and any true offset between the boards is absorbed rather than measured. See item 5
in `../../C++ Files for Flashing Microcontrollers/KNOWN ISSUES.md`.

**3. Filenames and internal headers disagree on numbering.**
`Part3` is headed `PHASE 6`, `Part4` and `Part4b` are both headed `PHASE 7`, and
`Part5` is headed `PHASE 8`. The header comments are left over from an earlier
numbering. **Follow the filenames**, which match the run order in this document.

**4. `Part4` and `Part4b` share a header comment.**
Both are headed `PHASE 7 - EXTRACTION AND INTERACTION PLOTTING WITH LABELS`; the
header does not mention blip removal. Distinguish them by filename.

**5. The interaction threshold is hardcoded.**
`0.05` V in `Part5MetricsGeneration.m`, as are the 5 s and 60 s bout gaps and the
0.5 V small/big interaction split. Changing any of them invalidates comparison with
previously generated metrics tables.

**6. Condition order is hardcoded in `Part9`.**
`cond_order = {'WT', 'SD', 'Fumin'}`. Experiments with different group names need
this edited or the GraphPad export will drop conditions.

---

## Related folders

- `../Previous Pipeline Variations/` — earlier pipeline iterations, R code, Python
  preprocessing, and the validation pipeline
- `../../C++ Files for Flashing Microcontrollers/` — acquisition firmware, three
  design iterations, and `KNOWN ISSUES.md`
- `../../Python Files for Interfacing Computer with Microcontroller/` — acquisition
  scripts

---

## Potential bugs to explore further

Found by reading the source. Each is a real property of the code, but whether it has
affected any published result depends on the data that actually went through the
pipeline, which is not assessed here. Ordered roughly by how much a result could
move if the item turns out to matter.

### A. `Part4b` counts blips but never removes them

**Where:** `Part4bPrettyPlotsWBlipRemoval.m` lines 117–141

`sub_interaction` is assigned at line 117, has negatives clipped at line 119, and is
then only *read* — by the blip counter (125–140), by `sub_interactions{channelIdx}`
(141), and by the plot (147). No statement modifies it after line 119.

A diff against `Part4PrettyPlots.m` shows the only functional differences are the
blip-counting block and the `text(...)` annotation that prints the count. The
`ExtractedData.csv` written by the two scripts is identical for identical input, so
every metric computed downstream is identical too.

**To check:** run both on the same day folder and compare the two
`ExtractedData.csv` files. If they match, the filename and any methods text
describing `Part4b` as removing blips need correcting, and blip-based exclusion is
happening manually via `Labelling.csv` rather than in code.

### B. `Part1` pairs M and S runs by index, not by time

**Where:** `Part1FirstMergeWrunDetection.m` lines 117–157, and `run_num` in `Part2`

Runs are detected independently for M and S, then written as `Run{N}_M.csv` and
`Run{N}_S.csv`. `Part2` later merges `Run{N}_M` with `Run{N}_S` on the assumption
that they cover the same period.

Nothing enforces that. The two boards are logged by separate reader threads, so if
one board produced an extra timestamp reset — a dropped USB connection, a restart
that only one board saw — the run counts diverge and `Run2_M` becomes a different
time window from `Run2_S`. Line 160 (`num_runs = max(...)`) anticipates unequal
counts for plotting, but no check compares them, and `Part2` does not verify the two
files overlap in wall-clock time.

**To check:** compare the run counts printed by `Part1` for M and S, and the start /
end times printed per run. They should match pairwise. Worth adding an assertion.

### C. Dropouts are filled with straight lines and are then indistinguishable from signal

**Where:** `Part2PreProcessingAfterRunSelection.m` lines 599–620

The data are resampled onto a uniform grid with
`interp1(..., 'linear', 'extrap')`. Gaps larger than 0.5 s are counted and reported
in the error report, but they are interpolated across all the same, and the
interpolated samples carry no marker into `PreprocessedData.csv`.

A dropout spanning a change in signal level becomes a smooth ramp. `Part5` counts an
interaction on any upward crossing of 0.05 V, so a ramp that crosses the threshold
registers as a real interaction; conversely a dropout during a genuine interaction
can flatten it out of existence.

**To check:** cross-reference the gap list in the error report against interaction
start times in `BoutIndex.csv`. If interactions cluster at gap boundaries, the
interpolation is generating them. Consider carrying an "interpolated" mask through
to `Part5` and excluding those samples from threshold crossings.

### D. `Part6` can silently duplicate a fly if its condition label varies between days

**Where:** `Part6CompileMetricsTables.m` line 67

```matlab
master = outerjoin(master, T, 'Keys', {'Fly_Numbers', 'Fly_Condition'}, 'MergeKeys', true);
```

The join key includes `Fly_Condition`, which is typed by hand into `Labelling.csv`
separately for every day. `WT` on day 1 and `wt` — or `WT ` with a trailing space —
on day 2 are different keys, so the fly does not join. It becomes **two rows**: one
with day 1 values and NaNs for day 2, one with the reverse.

Downstream this inflates n, and because `Part8` normalizes against the condition
mean of day 1, a spurious extra row shifts that mean for everyone in the condition.

**To check:** `height(MasterMetrics.csv)` should equal the number of distinct flies,
not more. Also check for NaN-heavy row pairs sharing a `Fly_Numbers` value, and run
`unique` over `Fly_Condition` across all `Day*/Metrics.csv` to confirm the labels are
spelled identically everywhere.

### E. `Part8` and `Part9` silently skip 5-day experiments

**Where:** `Part8Normalization.m` line 22, `Part9GraphPadManipulation.m` line 33

Both guard on column count and accept only 3 or 4 day columns:

```matlab
if num_cols < 5 || num_cols > 6      % Part8: 2 ID columns + 3 or 4 day columns
if num_days < 3 || num_days > 4      % Part9
```

`Part7PlottingwDataPoints.m` sets `nD = 5`, so 5-day experiments exist in this
project. Running `Part8` on one warns per file and writes nothing, leaving an empty
`Normalized Specific Metrics Tables` folder — and `Part10` then reads that empty
folder rather than failing loudly.

**To check:** if the normalization branch has ever been run on a 5-day experiment,
its outputs are missing rather than wrong. Widen both guards.

### F. The extracted time base is synthesized from a single sample interval

**Where:** `Part4PrettyPlots.m` / `Part4bPrettyPlotsWBlipRemoval.m` line 32 and 189

```matlab
dt = time(2) - time(1);              % one interval, from the first two rows
sub_time = (0:(max_len-1))' * dt;    % used to build the entire time axis
```

Every timestamp in `ExtractedData.csv` is reconstructed from that one interval, and
`Part5` derives all durations, rates, and intensities from it. If the first two rows
are atypical, the whole time axis is scaled by a constant factor and every
duration-based metric scales with it.

`Part2` resamples onto a uniform grid at the *median* interval, so the two should
agree — but the first interval of a resampled series is not guaranteed to equal the
median, and nothing checks. `Part5` separately computes `dt = mean(diff(t))`, which
would mask any disagreement rather than surface it.

**To check:** compare `time(2)-time(1)` against `median(diff(time))` on a
`CleanedData.csv`. They should be equal to within floating-point noise. Using the
median in `Part4` would remove the fragility.

### G. Short channels are zero-padded, and zeros read as "not interacting"

**Where:** `Part4*` lines 172–187

Channels are padded to the longest extraction with NaN, then
`extracted_data(isnan(extracted_data)) = 0`. A length spread over 30 rows raises an
error, so up to 30 rows of padding pass silently — and any channel not listed in
`Labelling.csv` is written as a full column of zeros.

`Part5` reads those zeros as genuine below-threshold samples, so padding adds to
`TotalTimeNotInteracting` and dilutes every average computed over the record.

**To check:** the effect is bounded at 30 rows (~3 s at 10 Hz) for labelled flies,
so it is probably negligible there. Confirm that `Part5` never processes an unlabelled
all-zero column — it should not, since it iterates over valid `Labelling.csv` rows,
but a stale `Labelling.csv` naming a channel with no extracted data would produce a
fly whose metrics are computed entirely from padding.

### H. `Part4` and `Part5` define "blip" differently

**Where:** `Part4b` lines 125–139 vs `Part5MetricsGeneration.m` line 167

| | `Part4b` (plot annotation) | `Part5` (metric #23) |
|---|---|---|
| Test | isolated sample with both neighbours below | `durations <= dt` |
| Comparison | `>= 0.05` | `> 0.05` (via `state = signal > threshold`) |

The two counts will usually agree but need not: `Part5` also counts the first and
last sample of the record differently, and a sample sitting exactly at 0.05 V counts
for `Part4b` and not for `Part5`.

**To check:** if blip counts from the plots were ever used to decide exclusions, they
are not the same numbers as metric #23 in the tables. Pick one definition.

### I. `Part9` and `Part10` silently drop unlisted conditions

**Where:** `Part9GraphPadManipulation.m` line 14, `Part10HeatMapping.m` lines 66–68

`Part9` iterates over `cond_order = {'WT','SD','Fumin'}` and `Part10` allocates
`WT_matrix`, `SD_matrix`, `Fumin_matrix`. A condition outside that list is not
skipped with a warning — it simply never appears in the output. The `Microbiome`
experiments that other scripts in this folder point at do not obviously use these
three labels.

**To check:** compare the conditions in `MasterMetrics.csv` against the hardcoded
lists before trusting a GraphPad export or heatmap.

### J. The interpolated `Error` column is no longer a flag

**Where:** `Part2PreProcessingAfterRunSelection.m` line 620

`Error` is a 0/1 flag, but it is passed through `interp1(..., 'linear', 'extrap')`
along with the sensor columns, producing fractional values between samples and
values outside `[0,1]` at the edges.

`Part3` drops the column before any metric is computed, so this does not reach the
results — but the `Error` trace plotted in the `Part2` diagnostics is misleading, and
anyone reading `PreprocessedData.csv` directly would misinterpret it. Rounding or
nearest-neighbour interpolation would preserve the flag semantics.

### K. `Part1` drops files whose names do not match the expected pattern, and says so only in a log

**Where:** `Part1FirstMergeWrunDetection.m` lines 57–68

The timestamp is pulled positionally with `extractBetween(file_name, 6, 24)`, which
assumes exactly `data_YYYY-MM-DD_HH-MM-SS.csv`. Any other prefix yields an
unparseable string, and the file is skipped. Files with a column count other than 18
are skipped too (lines 94–97).

Both messages go to `PreProcessing_Diagnostics/alpha_log.txt` via `fprintf(fid, ...)`,
not to the command window, so a run that silently ignored half its input looks
identical to a clean one at the console.

**To check:** after `Part1`, compare the "Appended" line count in `alpha_log.txt`
against the number of CSVs actually in `Raw/Arduino M` and `Raw/Arduino S`.

### L. `avg_rate` falls back to 0.1 s without warning

**Where:** `Part2PreProcessingAfterRunSelection.m` lines 227–229, 439–441, 589–591

If there are too few valid time differences, the sampling interval defaults to
`0.1` s. That matches the acquisition rate closely enough in normal operation, but
it is assumed rather than measured, and every duration downstream inherits it. The
fallback prints nothing to distinguish itself from a measured rate.

### M. Documentation and code disagree on metric #25

**Where:** `Part5MetricsGeneration.m` line 25 (comment) vs line 170 (code)

The comment describes `InteractionsLast30Min` as counting interactions "from 1800 to
end"; the code counts `startTimes > (t(end) - first30Min)`, i.e. the final 1800
seconds. For the standard 3600 s extraction window these are the same set. They
diverge for any other window length, and `interactionDuration` in `Part4` is a plain
constant that could be changed without anyone noticing this coupling.
