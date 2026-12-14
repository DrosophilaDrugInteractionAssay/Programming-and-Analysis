# Programming-and-Analysis
DDIA Programming and Analysis
Code to record from the Drosophila Drug Interaction Assay (DDIA) and analyze the results. New to the project? Begin at StartHere.

Choose a branch
The code is on three branches, not on main:

To record from the device: C++-Codes-for-Arduino has the Arduino sketches and their matching Python recording scripts.
To analyze recordings: Finalized-DDIA-Analysis has the MATLAB pipeline.
To get only the single-board Python scripts: Python-Codes-For-Interfacing-Computer-and-Arduino has copies of the 8- and 16-channel scripts, plus two simple viewers.
Download ZIP only downloads the branch you are viewing. Download each branch separately.

Record
You need: an Arduino Mega 2560, the Arduino IDE, and Python 3 with pyserial and matplotlib.

pip install pyserial matplotlib
Choose the folder that matches your setup. Each has its own README.

8 channels, one board: 1st Iteration - 8 Channel Single Mega

Upload FLIXA8ChannelAcquisition.ino
Run DataAcquisitionFor8Channels.py
16 channels, one board: 2nd Iteration - 16 Channel Single Mega

Upload ReadA0toA8forPython.ino
Run DataAcquisitionfor16Channels.py
32 channels, two boards: 3rd Iteration - 32 Channel Dual Mega

Upload 1stArdiuno16ADC.ino to one board and 2ndArdiuno16ADC.ino to the other
Run 32ADCV3.py
Start a recording
Upload the sketch to the board.
In the Python script, set the serial port to the one shown in the Arduino IDE under Tools > Port.
Run the script. It plots the channels live and saves a new CSV file every 2 minutes in Documents/FLIXAdata.
Press Ctrl+C to stop.
Always use a sketch with the Python script from the same folder. The data format differs between versions.

Analyze
You need: MATLAB with the Signal Processing Toolbox, and the Statistics and Machine Learning Toolbox for the t-tests.

Finalized Analysis Pipeline is written for 32-channel recordings from two boards. It does not read 8- or 16-channel recordings as they are.

Run the scripts in order:

Once per day of recording
Part1FirstMergeWrunDetection.m joins the CSV files and finds each recording run. Then choose the run to analyze.
Part2PreProcessingAfterRunSelection.m corrects repeated timestamps and fills gaps.
Part3PreExcludeBaseliningNLabelling.m subtracts the baseline and creates Labelling.csv. Then enter each fly's channel, group and start time in that file.
Part4PrettyPlots.m extracts and plots 1 hour per fly.
Part5MetricsGeneration.m calculates the metrics for each fly.
Once per experiment
Part6CompileMetricsTables.m combines all days into one table.
Part 7 plots group comparisons. Use the script for your number of days:
5 days: Part7PlottingwDataPoints.m
4 days: Part7PlottingDataPointsW4Days.m
3 days: PlottingDataPointsW3Days.m
Part8Normalization.m divides each value by the day 1 mean of its group.
Part9GraphPadManipulation.m formats the tables for GraphPad.
Part10HeatMapping.m draws heat maps.
Before you run it
Change the folder path at the top of every script. The paths point to the original computer.
In Parts 4 and 5, change dayStr whenever you change the folder. Otherwise data are labeled with the wrong day.
In Part 9, change cond_order to your group names. Groups that are not listed are left out.
Part 8 only accepts experiments with 3 or 4 days. It skips files with any other number of days.
On Linux, rename PreprocessedData.csv to PreProcessedData.csv after Part 2. Part 3 looks for the second spelling.
The README inside the folder covers every script, setting and known issue.

FLIC data
Finalized Pipeline formatted for FLIC, on the same branch, applies a similar analysis to recordings from the Fly Liquid-food Interaction Counter (FLIC). Its settings differ from the DDIA pipeline, so read its README first.

About the name
Some files and folders use FLIXA, an earlier name for this device.
