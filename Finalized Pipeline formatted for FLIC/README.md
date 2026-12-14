# FLIC Pipeline

MATLAB pipeline for analyzing FLIC (Fly Liquid-food Interaction Counter) feeding-monitor
data: raw per-well signal → baseline subtraction → interaction/bout detection →
per-fly metrics → condition (e.g. VEH vs AMPH) comparison plots and stats.

Each script is self-contained (helper functions like `hysteresisState` and
`calculateBouts` are copy-pasted into every step rather than shared as a library),
so any single step can be copied into an experiment-specific folder and edited without
touching the others. See the `12 Hour Escalation/` subfolder for an example of this —
an experiment-specific, hysteresis-only copy of Steps 1-4 plus a custom Step 5.

Every script has a `CONFIGURATION - EDIT THESE` block near the top. Update those
paths/parameters before running a script against a new experiment.

## Workflow

Run in order. Each step's inputs are files written by earlier steps.

### Step 1 — `Step1_LoadAndBaseline.m`
Reads raw `DFM{id}_*.csv` files, computes a running-median baseline per well
(`baselineWindowMinutes`, default 3 min), and saves per-well raw/baseline/signal
traces to `FLIC_Baselined.mat`. This is a full, unfiltered validation pass over
every well — nothing is excluded here.

Outputs (into `outputDir`):
- `FLIC_Baselined.mat` — consumed by every later step
- `BaselineQC/DFM{d}_{well}.png` — 3-panel QC plot per well
- `Diagnostics.csv` — unfiltered preview of the 4 core hysteresis metrics per well
- `Labelling.csv` — template with an `Exclude` column

**Manual step:** review the QC plots and `Diagnostics.csv`, then put any non-empty
value in `Labelling.csv`'s `Exclude` column for wells you want dropped from every
later step.

### Step 2 — two interchangeable variants
Both read `FLIC_Baselined.mat` + `Labelling.csv`, skip excluded wells, and compute
9 per-fly metrics (`TotalNumberOfInteractions`, `TotalInteractionIntensity`,
`AvgInteractionIntensity`, `AvgBoutIntensity`, `AvgPeakBout`, `AvgTimeToPeakBout`,
`TotalBouts`, `AvgBoutDuration`, `AvgFracInteractingBout`, `MaxInteraction`).

- `Step2_ComputeMetrics_Hysteresis.m` — a sample only counts as "interacting" if it's
  part of a contiguous run that clears `feedingMin` AND that run has at least one
  sample above `feedingThreshold`. Writes `Metrics_Hysteresis.csv` +
  `Graphs/Hysteresis/`.
- `Step2_ComputeMetrics_SingleThreshold.m` — flat cutoff (`signal > threshold`), no
  confirmation step, so isolated single-sample noise spikes count too. Writes
  `Metrics_SingleThreshold.csv` + `Graphs/SingleThreshold/`. Run alongside the
  hysteresis variant to see how much the confirmation step changes the numbers.

### Step 3 — `Step3_SummaryComparisonTable.m`
Reads a `Metrics_*.csv` (edit the script to pick which variant) and builds one
at-a-glance PNG: mean ± SEM per condition for every metric, plus a difference column
colored by % change with the unpaired t-test p-value/stars. Assumes exactly 2
conditions.

### Step 4 — `Step4_ExportBaselinedTraces.m`
Exports the kept (non-excluded) wells' baseline-subtracted traces to
`BaselinedTraces_{experimentDate}.mat` — one `.mat` per experiment day, meant to be
collected across days for Step 5.

### Step 5 — `Step5_CompileTracesAndAnalyze.m`
**Manual step first:** copy/move every `BaselinedTraces_*.mat` file you want pooled
together into one shared folder. Point `inputDir` at that folder. This script merges
them and reruns both hysteresis and single-threshold metrics on the pooled,
multi-day dataset, writing the same `Metrics_*.csv` + `Graphs/{method}/` outputs as
Step 2, but with a `Date` column added.

### Step 6 — `Step6_CompiledSummaryComparisonTable.m`
Same as Step 3, pointed at Step 5's compiled output instead of a single experiment's
Step 2 output.

### Step 7 — `Step7_GraphPadManipulation.m`
Reads a `Metrics_*.csv` from Step 2's own `Processed/` folder (edit the script to
pick which variant, same pattern as Step 3) -- one row per well, one value per
metric for the whole recording, no Day/Hour axis. Reshapes each of the 10 metrics
into GraphPad's standard "Column" layout: one column per condition (first-appearance
order), one row per well within that condition (ordered by DFM then well number),
shorter columns NaN-padded to the tallest. This is the same per-condition grouping
Step 2's own plots and Step 3's t-test already use internally, just exported to CSV.
Writes `{metric}_ForGraphPad.csv` per metric to `For GraphPad/`.

## Notes
- `feedingMin=10`, `feedingThreshold=20`, `gapCutoffSec=5` are the shared defaults
  across steps/variants — kept as separate copies per script, so check all of them
  if you change a threshold.
- Formulas are ported from `Part5MetricsGeneration.m` in an earlier ("two-Mega")
  pipeline; comments in each script note which original metric numbers they match.
