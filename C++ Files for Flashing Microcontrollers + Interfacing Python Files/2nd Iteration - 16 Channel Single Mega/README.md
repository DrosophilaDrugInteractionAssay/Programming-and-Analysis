# 2nd Iteration — 16 Channel, Single Arduino Mega

**Period of use:** April–May 2025

## Hardware

One Arduino Mega 2560, USB to computer. Channels A0–A15 — the full analog bank of
a single Mega.

## Files

| File | Runs on | Purpose |
|---|---|---|
| `ReadA0toA8forPython.ino` | Arduino Mega | **Primary sketch.** Reads A0–A15, prints raw ADC counts, comma-separated |
| `DataAcquisitionfor16Channels.py` | Computer | Reads the stream, converts counts to volts, live-plots, writes CSV |
| `16ChannelAcquisition.ino` | Arduino Mega | Alternate sketch — same channels but converts to volts on-board and prints tab-separated |

## Serial contract

`ReadA0toA8forPython.ino` sends **raw 10-bit ADC counts**, comma-separated, one
line per sample:

```
82,81,82,80,0,0,0,1,0,0,0,0,0,0,0,0\n
```

`DataAcquisitionfor16Channels.py` splits on `,`, expects exactly 16 fields, and
performs the voltage conversion in Python (`v / 1023.0 * 5.0`, rounded to 2 dp).

- Baud rate: 9600
- Sample interval: `delay(100)` in the sketch (~10 Hz)
- Counts are capped at 999 in the sketch to keep the line width fixed

### Note on the alternate sketch

`16ChannelAcquisition.ino` is the direct 16-channel extension of the 1st-iteration
code — it converts to volts on the Arduino and prints **tab**-separated. It is
included for completeness, but it does **not** pair with the Python script in this
folder: that parser splits on commas and would apply the voltage conversion a
second time. `16ChannelAcquisition.ino` was used for live viewing in the Arduino
Serial Plotter, not for logged acquisition.

## Output CSV

```
Run_Time_s,A0_V,A1_V,...,A15_V,Error
```

## Before running

Set `port_name` in the Python script to match your machine — it is hardcoded
(`/dev/tty.usbmodem1401` on the original setup).

## Downstream analysis

`FLIXA16ChannelPipe` — expects 18 columns (time + 16 channels + error flag).
