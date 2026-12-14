# 3rd Iteration — 32 Channel, Dual Arduino Mega

**Period of use:** September–November 2025 (final configuration)

## Hardware

Two Arduino Mega 2560 boards, **each on its own USB port**, running independently.
32 channels total (A0–A15 on each board). There is no serial link between the two
boards — they are synchronized only by both being logged by the same host script,
which timestamps each sample on arrival.

## Files

| File | Runs on | Purpose |
|---|---|---|
| `1stArdiuno16ADC.ino` | Mega "M" | Reads A0–A15, prints volts with an `M` prefix |
| `2ndArdiuno16ADC.ino` | Mega "S" | Reads A0–A15, prints volts with an `S` prefix |
| `32ADCV3.py` | Computer | **Primary logger.** Threaded — reads both ports at once, writes both CSVs |
| `Mardiuno.py` | Computer | Single-port variant, M board only (see caveat below) |
| `Sardiuno.py` | Computer | Single-port variant, S board only |

## Serial contract

Each sketch converts to volts on the microcontroller and frames the line with a
board-identifying prefix and a `>` terminator:

```
M,0.08,0.08,0.08,...,0.08>\n
S,0.01,0.00,0.02,...,0.00>\n
```

The host strips the prefix and terminator (`line[1:-1].lstrip(',')`), splits on
`,`, and expects exactly 16 fields.

- Baud rate: 9600
- **No `delay()` in either sketch** — both stream continuously as fast as the ADC
  and serial link allow
- The prefix lets the host verify it is reading the board it expects, which matters
  because USB port numbering is not stable across reboots

## Output CSVs

Two files per run, written in parallel to separate folders:

```
Arduino M/data_YYYY-MM-DD_HH-MM-SS.csv   ->  Run_Time_s,m1,m2,...,m16,Error
Arduino S/data_YYYY-MM-DD_HH-MM-SS.csv   ->  Run_Time_s,s1,s2,...,s16,Error
```

The downstream 32-channel pipeline merges the two files on `Run_Time_s` and
expects 34 columns after the merge (time + 32 channels + error flag).

## Caveat on `Mardiuno.py`

`Mardiuno.py` parses with `line[1:-1].split(',')` where the other two scripts use
`line[1:-1].lstrip(',').split(',')`. Because the sketch emits a comma immediately
after the `M` prefix, the un-stripped split yields 17 fields (the first empty)
rather than 16, which fails the length check and writes a row of zeros with the
error flag set. `Sardiuno.py` has the `lstrip` fix; `32ADCV3.py` has it on both
readers.

Use `32ADCV3.py` for acquisition. If you need the single-port M script, add
`.lstrip(',')` to that line first. See `../KNOWN ISSUES.md`.

## Before running

Port names are hardcoded near the top of each script — `/dev/cu.usbmodem1101` for
M and `/dev/cu.usbmodem1401` for S on the original setup. Confirm both in the
Arduino IDE under Tools > Port and update before acquisition, and confirm the
prefix printed by each board matches the port you assigned it.

## Downstream analysis

`FLIXA32ChannelPipe` — Phase 1 hard-checks for 34 columns and renames them to
`Run_Time_s`, `Channel_1`–`Channel_32`, `Error`.
