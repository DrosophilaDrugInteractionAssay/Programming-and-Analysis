# Arduino S script

import serial
import time
import csv
import matplotlib

matplotlib.use('TkAgg')
import matplotlib.pyplot as plt
import datetime
import os


def create_new_csv():
    timestamp = datetime.datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
    directory = os.path.expanduser("~/Documents/FLIXAdata/Arduino S")
    if not os.path.exists(directory):
        os.makedirs(directory)
    filename = os.path.join(directory, f"data_{timestamp}.csv")
    csvfile = open(filename, 'w', newline='', buffering=4096)
    csvwriter = csv.writer(csvfile)
    header = ["Run_Time_s"] + [f"s{i + 1}" for i in range(16)] + ["Error"]
    csvwriter.writerow(header)
    print(f"Created S CSV: {filename}")
    return csvfile, csvwriter, filename


def main():
    port_name = "/dev/cu.usbmodem1401"  # Port for S Arduino
    baud_rate = 9600
    try:
        ser = serial.Serial(port_name, baud_rate, timeout=1)
        print(f"Opened S port: {port_name}")
    except Exception as e:
        print(f"Error opening S port: {e}")
        return
    time.sleep(2)
    ser.flushInput()

    csvfile, csvwriter, filename = create_new_csv()
    script_start_time = time.time()
    file_start_time = script_start_time

    plt.ion()
    fig1, ax1 = plt.subplots()
    fig2, ax2 = plt.subplots()
    t_data = []
    channels_data = [[] for _ in range(16)]
    colors = ["#FF3030", "#FFD700", "#FFA500", "#000000", "#DDDDDD", "#008000", "#0000FF", "#800080",
              "#FF5050", "#FFDD44", "#FF9933", "#333333", "#E0E0E0", "#00AA00", "#0066FF", "#660099"]
    lines1 = [ax1.plot([], [], label=f"s{i + 1}", color=colors[i])[0] for i in range(8)]
    lines2 = [ax2.plot([], [], label=f"s{i + 9}", color=colors[i + 8])[0] for i in range(8)]
    for ax in [ax1, ax2]:
        ax.set_xlabel("Run Time (s)")
        ax.set_ylabel("Voltage (V)")
        ax.legend(loc="upper right", fontsize=10)

    WINDOW_SECONDS = 60
    PLOT_UPDATE_INTERVAL = 0.5
    BATCH_SIZE = 3
    last_plot_time = script_start_time
    row_buffer = []

    try:
        while True:
            raw_line = ser.readline()
            try:
                line = raw_line.decode("ascii").strip()
            except UnicodeDecodeError:
                print("S decode error; skipping line.")
                continue
            if line and line.startswith('S') and line.endswith('>'):
                print(f"Raw line from S: {line}")
                run_time = round(time.time() - script_start_time, 2)
                error_flag = 0
                # Adjusted parsing to handle leading comma after 'S'
                parts = line[1:-1].lstrip(',').split(',')
                if len(parts) == 16:
                    try:
                        float_values = [float(v.strip()) for v in parts]
                        print(f"Processing S data at time {run_time}: {float_values}")
                    except ValueError:
                        float_values = [0.0] * 16
                        error_flag = 1
                        print("S parsing error; using zeros.")
                else:
                    float_values = [0.0] * 16
                    error_flag = 1
                    print(f"S data length incorrect ({len(parts)}); using zeros.")

                t_data.append(run_time)
                for i in range(16):
                    channels_data[i].append(float_values[i])
                row_buffer.append([run_time] + float_values + [error_flag])

                if len(row_buffer) >= BATCH_SIZE:
                    csvwriter.writerows(row_buffer)
                    csvfile.flush()
                    print(f"Saved S batch to: {filename}")
                    row_buffer = []

                if time.time() - file_start_time >= 120:
                    csvfile.close()
                    csvfile, csvwriter, filename = create_new_csv()
                    file_start_time = time.time()

                if time.time() - last_plot_time >= PLOT_UPDATE_INTERVAL:
                    for i in range(8):
                        lines1[i].set_xdata(t_data)
                        lines1[i].set_ydata(channels_data[i])
                    for i in range(8, 16):
                        lines2[i - 8].set_xdata(t_data)
                        lines2[i - 8].set_ydata(channels_data[i])
                    for ax in [ax1, ax2]:
                        ax.set_xlim(max(0, run_time - WINDOW_SECONDS), run_time)
                        ax.relim()
                        ax.autoscale(axis='y')
                    plt.draw()
                    plt.pause(0.001)
                    last_plot_time = time.time()

                    while len(t_data) > 1 and t_data[-1] - t_data[0] > WINDOW_SECONDS:
                        t_data.pop(0)
                        for ch in channels_data:
                            ch.pop(0)

    except KeyboardInterrupt:
        print("Exiting on user request...")
    finally:
        if row_buffer:
            csvwriter.writerows(row_buffer)
            csvfile.flush()
            print(f"Final save to S CSV: {filename}")
        csvfile.close()
        ser.close()


if __name__ == "__main__":
    main()