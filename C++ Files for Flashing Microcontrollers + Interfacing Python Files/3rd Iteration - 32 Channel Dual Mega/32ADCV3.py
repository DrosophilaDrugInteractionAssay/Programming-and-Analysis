import serial
import time
import csv
import matplotlib.pyplot as plt
import datetime
import os
import threading
import queue

def create_new_csv_m():
    timestamp = datetime.datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
    directory = os.path.expanduser("~/Documents/FLIXAdata/Arduino M")
    if not os.path.exists(directory):
        os.makedirs(directory)
    filename = os.path.join(directory, f"data_{timestamp}.csv")
    csvfile = open(filename, 'w', newline='', buffering=4096)
    csvwriter = csv.writer(csvfile)
    header = ["Run_Time_s"] + [f"m{i+1}" for i in range(16)] + ["Error"]
    csvwriter.writerow(header)
    return csvfile, csvwriter, filename

def create_new_csv_s():
    timestamp = datetime.datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
    directory = os.path.expanduser("~/Documents/FLIXAdata/Arduino S")
    if not os.path.exists(directory):
        os.makedirs(directory)
    filename = os.path.join(directory, f"data_{timestamp}.csv")
    csvfile = open(filename, 'w', newline='', buffering=4096)
    csvwriter = csv.writer(csvfile)
    header = ["Run_Time_s"] + [f"s{i+1}" for i in range(16)] + ["Error"]
    csvwriter.writerow(header)
    return csvfile, csvwriter, filename

# Queues for data
m_queue = queue.Queue()
s_queue = queue.Queue()

# Reading functions
def read_m():
    ser = serial.Serial("/dev/cu.usbmodem1101", 9600, timeout=1)
    while True:
        raw_line = ser.readline()
        try:
            line = raw_line.decode("ascii").strip()
            if line:
                print(f"Raw line from M: {line}")
                if line.startswith('M') and line.endswith('>'):
                    parts = line[1:-1].lstrip(',').split(',')
                    parts = [p.strip() for p in parts]  # Strip whitespace from each part
                    if len(parts) == 16 and all(p for p in parts):  # Ensure no empty strings
                        try:
                            float_values = [float(p) for p in parts]
                            m_queue.put(float_values)
                            print(f"Put M data into queue: {float_values}")
                        except ValueError:
                            print("M parsing error in values.")
        except UnicodeDecodeError:
            continue

def read_s():
    ser = serial.Serial("/dev/cu.usbmodem1401", 9600, timeout=1)
    while True:
        raw_line = ser.readline()
        try:
            line = raw_line.decode("ascii").strip()
            if line:
                print(f"Raw line from S: {line}")
                if line.startswith('S') and line.endswith('>'):
                    parts = line[1:-1].lstrip(',').split(',')
                    parts = [p.strip() for p in parts]  # Strip whitespace from each part
                    if len(parts) == 16 and all(p for p in parts):  # Ensure no empty strings
                        try:
                            float_values = [float(p) for p in parts]
                            s_queue.put(float_values)
                            print(f"Put S data into queue: {float_values}")
                        except ValueError:
                            print("S parsing error in values.")
        except UnicodeDecodeError:
            continue

# Start reading threads
threading.Thread(target=read_m, daemon=True).start()
threading.Thread(target=read_s, daemon=True).start()

# CSV setup for M
m_csvfile, m_csvwriter, m_filename = create_new_csv_m()
print("Initial M CSV:", m_filename)
m_script_start_time = time.time()
m_file_start_time = m_script_start_time
m_row_buffer = []

# CSV setup for S
s_csvfile, s_csvwriter, s_filename = create_new_csv_s()
print("Initial S CSV:", s_filename)
s_script_start_time = time.time()
s_file_start_time = s_script_start_time
s_row_buffer = []

# Plot setup
plt.ion()
colors = [ "#FF3030", "#FFD700", "#FFA500", "#000000", "#DDDDDD", "#008000", "#0000FF", "#800080", "#FF5050", "#FFDD44", "#FF9933", "#333333", "#E0E0E0", "#00AA00", "#0066FF", "#660099" ]
# M plots
m_fig1, m_ax1 = plt.subplots()
m_ax1.set_title('M1 to M8')
m_ax1.set_xlabel("Run Time (s)")
m_ax1.set_ylabel("Voltage (V)")
m_lines1 = [m_ax1.plot([], [], label=f"m{i+1}", color=colors[i])[0] for i in range(8)]
m_ax1.legend(loc="upper right", fontsize=10)
m_fig2, m_ax2 = plt.subplots()
m_ax2.set_title('M9 to M16')
m_ax2.set_xlabel("Run Time (s)")
m_ax2.set_ylabel("Voltage (V)")
m_lines2 = [m_ax2.plot([], [], label=f"m{i+9}", color=colors[i+8])[0] for i in range(8)]
m_ax2.legend(loc="upper right", fontsize=10)
# S plots
s_fig1, s_ax1 = plt.subplots()
s_ax1.set_title('S1 to S8')
s_ax1.set_xlabel("Run Time (s)")
s_ax1.set_ylabel("Voltage (V)")
s_lines1 = [s_ax1.plot([], [], label=f"s{i+1}", color=colors[i])[0] for i in range(8)]
s_ax1.legend(loc="upper right", fontsize=10)
s_fig2, s_ax2 = plt.subplots()
s_ax2.set_title('S9 to S16')
s_ax2.set_xlabel("Run Time (s)")
s_ax2.set_ylabel("Voltage (V)")
s_lines2 = [s_ax2.plot([], [], label=f"s{i+9}", color=colors[i+8])[0] for i in range(8)]
s_ax2.legend(loc="upper right", fontsize=10)
# Data storage
m_t_data = []
m_channels_data = [[] for _ in range(16)]
s_t_data = []
s_channels_data = [[] for _ in range(16)]
WINDOW_SECONDS = 60
PLOT_UPDATE_INTERVAL = 0.5
BATCH_SIZE = 3
last_plot_time = time.time()
try:
    while True:
        updated = False
        # Process M data
        try:
            float_values = m_queue.get_nowait()
            run_time = round(time.time() - m_script_start_time, 2)
            print(f"Processing M data at time {run_time}: {float_values}")
            error_flag = 0
            m_t_data.append(run_time)
            for i in range(16):
                m_channels_data[i].append(float_values[i])
            m_row_buffer.append([run_time] + float_values + [error_flag])
            # Trim window
            while len(m_t_data) > 1 and m_t_data[-1] - m_t_data[0] > WINDOW_SECONDS:
                m_t_data.pop(0)
                for ch in m_channels_data:
                    ch.pop(0)
            # Save batch
            if len(m_row_buffer) >= BATCH_SIZE:
                m_csvwriter.writerows(m_row_buffer)
                m_csvfile.flush()
                m_row_buffer = []
                print("Saved M batch to:", m_filename)
            # File rotation
            if time.time() - m_file_start_time >= 120:
                m_csvfile.close()
                m_csvfile, m_csvwriter, m_filename = create_new_csv_m()
                m_file_start_time = time.time()
                print("New M CSV:", m_filename)
            updated = True
        except queue.Empty:
            pass
        # Process S data
        try:
            float_values = s_queue.get_nowait()
            run_time = round(time.time() - s_script_start_time, 2)
            print(f"Processing S data at time {run_time}: {float_values}")
            error_flag = 0
            s_t_data.append(run_time)
            for i in range(16):
                s_channels_data[i].append(float_values[i])
            s_row_buffer.append([run_time] + float_values + [error_flag])
            # Trim window
            while len(s_t_data) > 1 and s_t_data[-1] - s_t_data[0] > WINDOW_SECONDS:
                s_t_data.pop(0)
                for ch in s_channels_data:
                    ch.pop(0)
            # Save batch
            if len(s_row_buffer) >= BATCH_SIZE:
                s_csvwriter.writerows(s_row_buffer)
                s_csvfile.flush()
                s_row_buffer = []
                print("Saved S batch to:", s_filename)
            # File rotation
            if time.time() - s_file_start_time >= 120:
                s_csvfile.close()
                s_csvfile, s_csvwriter, s_filename = create_new_csv_s()
                s_file_start_time = time.time()
                print("New S CSV:", s_filename)
            updated = True
        except queue.Empty:
            pass
        # Update plots if interval passed
        if time.time() - last_plot_time >= PLOT_UPDATE_INTERVAL:
            # M plots
            if m_t_data:
                m_run_time = m_t_data[-1]
                for i in range(8):
                    m_lines1[i].set_xdata(m_t_data)
                    m_lines1[i].set_ydata(m_channels_data[i])
                m_ax1.set_xlim(max(0, m_run_time - WINDOW_SECONDS), m_run_time)
                m_ax1.relim()
                m_ax1.autoscale(axis='y')
                for i in range(8):
                    m_lines2[i].set_xdata(m_t_data)
                    m_lines2[i].set_ydata(m_channels_data[i+8])
                m_ax2.set_xlim(max(0, m_run_time - WINDOW_SECONDS), m_run_time)
                m_ax2.relim()
                m_ax2.autoscale(axis='y')
            # S plots
            if s_t_data:
                s_run_time = s_t_data[-1]
                for i in range(8):
                    s_lines1[i].set_xdata(s_t_data)
                    s_lines1[i].set_ydata(s_channels_data[i])
                s_ax1.set_xlim(max(0, s_run_time - WINDOW_SECONDS), s_run_time)
                s_ax1.relim()
                s_ax1.autoscale(axis='y')
                for i in range(8):
                    s_lines2[i].set_xdata(s_t_data)
                    s_lines2[i].set_ydata(s_channels_data[i+8])
                s_ax2.set_xlim(max(0, s_run_time - WINDOW_SECONDS), s_run_time)
                s_ax2.relim()
                s_ax2.autoscale(axis='y')
            plt.draw()
            plt.pause(0.001)
            last_plot_time = time.time()
        if not updated:
            time.sleep(0.01)
except KeyboardInterrupt:
    print("Exiting on user request...")
finally:
    if m_row_buffer:
        m_csvwriter.writerows(m_row_buffer)
        m_csvfile.flush()
    m_csvfile.close()
    if s_row_buffer:
        s_csvwriter.writerows(s_row_buffer)
        s_csvfile.flush()
    s_csvfile.close()