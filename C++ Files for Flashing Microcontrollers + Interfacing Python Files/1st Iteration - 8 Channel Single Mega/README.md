# 1st Iteration — 8 Channel, Single Arduino Mega

**Period of use:** February 2025

## Hardware

One Arduino Mega 2560, USB to computer. Channels A0–A7.

## Files

| File | Runs on | Purpose |
|---|---|---|
| `FLIXA8ChannelAcquisition.ino` | Arduino Mega | Reads A0–A7, converts to volts, prints tab-separated |
| `DataAcquisitionFor8Channels.py` | Computer | Reads the serial stream, live-plots, writes timestamped CSV |

## Serial contract

The sketch converts ADC counts to volts on the microcontroller and emits one
tab-separated line per sample:

```
0.08	0.08	0.08	0.08	0.08	0.08	0.08	0.08\n
```

`DataAcquisitionFor8Channels.py` splits on `\t`, expects exactly 8 fields, and
takes the values as volts directly (no further conversion).

- Baud rate: 9600
- Sample interval: `delay(50)` in the sketch (~20 Hz)
- Reference voltage: 5.0 V, 10-bit ADC (`REF_VOLTAGE` in the sketch)

## Output CSV

```
Run_Time_s,A0_V,A1_V,...,A7_V,Error
```

Earlier revisions of the Python script wrote the first column as `Time_s` rather
than `Run_Time_s`. The downstream analysis normalizes column names, so both parse
correctly.

## Before running

Set `port_name` in the Python script to match your machine — it is hardcoded
(`/dev/tty.usbmodem101` on the original setup). Check the port in the Arduino IDE
under Tools > Port.

## Downstream analysis

`Analysis Pipeline Codes/Previous Pipeline Variations/` — the 8-channel pipeline
expects 10 columns (time + 8 channels + error flag).
