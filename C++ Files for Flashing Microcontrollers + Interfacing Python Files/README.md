# Microcontroller Firmware — Three Design Iterations

Each folder is a self-contained package: the Arduino sketch(es) to flash, the
matching Python script that reads the serial stream and writes the CSV, and a
README documenting the serial contract between them.

**Before re-running any of this code, it may be helpful to be aware of potential bugs to keep an eye out for at the end of this code. 
They should be resolved, but users who are adapting the system should be aware of them so as not to gather large amounts of data before
Becoming aware of them.

| Iteration | Channels | Hardware | Period of use |
|---|---|---|---|
| `1st Iteration - 8 Channel Single Mega` | 8 (A0–A7) | One Mega 2560 | Feb 2025 |
| `2nd Iteration - 16 Channel Single Mega` | 16 (A0–A15) | One Mega 2560 | Apr–May 2025 |
| `3rd Iteration - 32 Channel Dual Mega` | 32 (2 × A0–A15) | Two Mega 2560 in Slave-Master Config with independent USB | Sep–Nov 2025 |

## How the design evolved

The first two iterations are the same basic design at two scales: one Mega
streaming its analog bank over USB while a Python script timestamps and logs.
Going past 16 channels required a second board, and the interesting decision is
how the two boards were joined.

The approach that shipped was the simpler one — **two Megas running independently,
each on its own USB port, with a threaded host script logging both**. Sample
alignment is handled on the host by timestamp rather than on the microcontrollers.

An alternative was built and tested but not carried forward: linking the two Megas
over `Serial1` (pins 18/19), with a master polling a slave via an `R\n` request and
forwarding the combined 32 values to the PC on a single port. Those sketches are
listed under "Related folders" below and are not part of these packages; see
`KNOWN ISSUES.md` for the defects that remain in them.

## Where the divergence shows up in the data

The serial format changed with each iteration, and the recorded CSVs track it:

- **8-channel:** volts converted on the Arduino, tab-separated
- **16-channel:** raw ADC counts, comma-separated, converted to volts in Python
- **32-channel:** volts converted on the Arduino, comma-separated, with an `M` or
  `S` board prefix and a `>` line terminator

This matters when re-running old data: each Python script only parses its own
iteration's format.

## Related folders

- `../Python Files for Interfacing Computer with Microcontroller/` — acquisition
  scripts in one place (the per-iteration copies here are the same files)
- `../Analysis Pipeline Codes/` — downstream processing, MATLAB and Python
- Unused master/slave firmware: `~/Documents/Arduino 2/ImprovedMaster16ADC`,
  `ImprovedSlave32ADC`, `ADC16ChannelMaster`, `ADC16ChannelSlave`, `SlaveSPI`,
  `TestingTwoBuses`

---

## Potential bugs to explore further

Found by reading the source of the sketches and acquisition scripts. These are
distinct from `KNOWN ISSUES.md`, which lists defects whose effect is certain from
the code alone. The items here are real properties of the code, but whether any of
them affected a given recording depends on how the session ran — timing, terminal
speed, session length — which is not assessed here. Ordered roughly by how much a
recording could be affected.

### A. `32ADCV3.py` timestamps samples when they are dequeued, not when they arrive

**Where:** `3rd Iteration - 32 Channel Dual Mega/32ADCV3.py`, lines 39–79 vs 143 and 173

The two reader threads only push values onto a queue. `Run_Time_s` is computed in
the main loop at the moment an item is *pulled off* that queue:

```python
float_values = m_queue.get_nowait()
run_time = round(time.time() - m_script_start_time, 2)
```

Anything that delays the main loop is therefore written into the data as if it were
sampling time. The loop drains at most one M item and one S item per iteration, and
every 0.5 s it redraws four matplotlib figures and calls `plt.pause(0.001)`. The
queues have no size limit and nothing reports their depth, so if the main loop ever
falls behind the two boards, the lag — and the timestamp error — grows without
bound rather than being dropped or flagged.

Contrast `DataAcquisitionFor8Channels.py`, which is single-threaded and stamps
immediately after `ser.readline()` returns. That design has no such gap.

**To check:** log `m_queue.qsize()` alongside each sample for one session. If it is
consistently 0–1 the timestamps are sound; if it climbs, `Run_Time_s` is measuring
loop scheduling rather than acquisition. The fix is to stamp inside the reader
thread and put `(timestamp, values)` on the queue.

### B. `32ADCV3.py` never sets the error flag

**Where:** `32ADCV3.py` lines 145 and 175

`error_flag = 0` is a constant. There is no code path that sets it to 1 — the script
contains zero `error_flag = 1` statements, where `Mardiuno.py`, `Sardiuno.py`, and
both earlier scripts each have one or two.

Lines that fail `startswith('M')`, fail the 16-field check, or raise `ValueError`
are dropped inside the reader thread and never reach the queue. The CSV gets no row,
no flag, and no marker — a dropped sample is visible only as a gap in `Run_Time_s`.

This matters downstream: the `Error` column for every iteration-3 recording is
uniformly 0 and carries no information, and `Part2` of the analysis pipeline
interpolates straight across the resulting gaps without marking them. See item C in
`../Analysis Pipeline Codes/Finalized Analysis Pipeline/README.md`.

**To check:** count rows against elapsed time × nominal rate for a session. A
shortfall is dropped samples that nothing recorded.

### C. Iterations 1 and 2 never trim their plot history, so the sample rate decays over a session

**Where:** `DataAcquisitionFor8Channels.py` lines 78–81 and 95–106;
`DataAcquisitionfor16Channels.py` (same structure)

`t_data` and `channels_data` are appended to on every sample and never trimmed.
Every 0.5 s the plot update calls `lines[i].set_xdata(t_data)` over the *entire*
history accumulated so far.

Both scripts are single-threaded: the redraw happens in the same loop that reads
the serial port. As the session runs, each redraw takes longer, and the loop spends
progressively more time plotting and less time reading. At 20 Hz, an hour-long run
ends up redrawing roughly 72,000 points per channel twice a second.

`32ADCV3.py`, `Mardiuno.py`, and `Sardiuno.py` all fix this with a 60-second sliding
window (`WINDOW_SECONDS`, with `pop(0)` trims). The two earlier scripts have no
equivalent.

**To check:** compare the mean sample interval in the first minute of an
iteration-1 or -2 recording against the last minute. If the interval grows, the
effect is real and duration-based metrics computed from those sessions are not
uniformly sampled.

### D. File rotation closes a file while rows are still buffered

**Where:** all five acquisition scripts — e.g. `DataAcquisitionFor8Channels.py`
lines 85–93

Rows accumulate in `row_buffer` and are written only when the buffer reaches
`BATCH_SIZE`. Rotation then runs as a separate check:

```python
if len(row_buffer) >= BATCH_SIZE:  ...  # flush
if time.time() - file_start_time >= 120:
    csvfile.close()                     # buffer not flushed, not cleared
```

Any rows still in the buffer are neither written to the old file nor discarded —
they are carried over and written into the *next* file. With `BATCH_SIZE = 128` in
iterations 1 and 2 that is up to ~6 seconds of data landing in a file whose name
says it started later. Iteration 3 uses `BATCH_SIZE = 3`, so the exposure is small
but non-zero.

Timestamps stay monotonic across the boundary, so this does not create a false run
break in `Part1`. It does mean file-name timestamps are not reliable boundaries —
relevant because `Part1` reports run start, end, and duration from filesystem
timestamps rather than from the data.

**Fix:** flush the buffer before `csvfile.close()`, as the `finally` block already
does on exit.

### E. Malformed lines are dropped with no counter anywhere

**Where:** all five scripts

Every script guards on field count with no `else` branch, so a short or long line
disappears. `DataAcquisitionFor8Channels.py` additionally sets `error_flag = 1` on a
`UnicodeDecodeError` (line 63) and then immediately `continue`s (line 64) — the
assignment is dead and the row is skipped regardless.

Nothing counts drops or prints a summary at exit, so a session with a bad cable and
a clean session look identical at the console.

### F. The output directory is flat and shared across sessions

**Where:** `32ADCV3.py` lines 12 and 24; equivalent in the other scripts

Output goes to `~/Documents/FLIXAdata/Arduino M` and `~/Documents/FLIXAdata/Arduino S`
— not to a per-day folder. Files accumulate there across every session until moved
by hand.

`Part1` of the analysis pipeline merges *every* CSV in the `Raw/Arduino M` folder it
is pointed at. If a previous session's files are still present when the next one is
copied in, they are merged too. Because `Part1` splits runs on timestamp decreases,
the extra session usually shows up as additional runs rather than as corrupted data
— but only if the operator notices the run count is higher than expected.

**To check:** the run count printed by `Part1` should match the number of
acquisition sessions actually performed that day.

### G. The M and S time origins are captured separately

**Where:** `32ADCV3.py` lines 88 and 95

`m_script_start_time` and `s_script_start_time` are set by two separate statements
with a CSV file creation between them, so `Run_Time_s = 0` is a slightly different
instant for each board. The offset is small, but it is a systematic bias on top of
the dequeue jitter in item A, and it compounds the fact that the two boards have no
shared clock at all (`KNOWN ISSUES.md` item 5).

`Part2` of the pipeline resolves the mismatch by overwriting the S time vector with
M's, so the offset is absorbed silently rather than measured.

**Fix:** capture one `script_start_time` and use it for both boards.

### H. Per-sample `print()` sits in the acquisition hot path

**Where:** `32ADCV3.py` lines 46, 54, 67, 75, 144, 174

Every received line is printed twice — once in the reader thread, once in the main
loop — plus a message on every batch write. At roughly 22 lines per second across
both boards this is continuous terminal I/O, which is slow, blocking, and shares the
GIL with the reader threads. It directly worsens item A.

Slow or scrolled-back terminals make this worse in ways that will not reproduce on
a different machine.

### I. Serial ports are never closed in `32ADCV3.py`

The reader threads are daemons with `while True` loops and no `ser.close()`; the
`finally` block closes only the CSV files. The OS reclaims the ports at exit, so
this is cosmetic in normal use, but it can leave a port busy if the interpreter is
kept alive after a `KeyboardInterrupt` — for example when run from an IDE console.

`DataAcquisitionFor8Channels.py` does call `ser.close()` (line 115). It also uses
`ser.flushInput()` (line 30), which has been the deprecated spelling of
`reset_input_buffer()` since pyserial 3.0.

### J. A serial read timeout splits one sample across two reads

**Where:** all scripts — `serial.Serial(..., timeout=1)`

`readline()` returns whatever it has after one second, so a line still in transit is
returned in two pieces. Neither piece passes the framing check, so both are dropped.
Self-correcting and rare at these line rates, but it is a second silent-drop path
alongside item E.
