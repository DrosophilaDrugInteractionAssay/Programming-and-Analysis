import serial
import time
import csv
import matplotlib.pyplot as plt
import datetime
import os

def create_new_csv():
    """Create a new CSV file every 2 minutes and continue tracking total runtime."""
    timestamp = datetime.datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
    directory = os.path.expanduser("~/Documents/FLIXAdata")
    os.makedirs(directory, exist_ok=True)
    filename = os.path.join(directory, f"data_{timestamp}.csv")

    csvfile = open(filename, 'w', newline='', buffering=4096)
    csvwriter = csv.writer(csvfile)

    # ✅ CSV header (now with "Error" column restored)
    header = ["Run_Time_s"] + [f"A{i}_V" for i in range(8)] + ["Error"]
    csvwriter.writerow(header)

    return csvfile, csvwriter, filename

def main():
    port_name = "/dev/tty.usbmodem101"  # Adjust this to your serial port
    baud_rate = 9600

    ser = serial.Serial(port_name, baud_rate, timeout=1)
    time.sleep(2)  # Allow serial port to stabilize
    ser.flushInput()

    # Initialize first CSV file
    csvfile, csvwriter, filename = create_new_csv()
    script_start_time = time.time()
    file_start_time = script_start_time

    # Setup Matplotlib
    plt.ion()
    fig, ax = plt.subplots()
    t_data = []
    channels_data = [[] for _ in range(8)]

    colors = ["#FF3030", "#FFD700", "#FFA500", "#000000", "#DDDDDD", "#008000", "#0000FF", "#800080"]
    lines = [ax.plot([], [], label=f"A{i}", color=colors[i])[0] for i in range(8)]

    ax.set_xlabel("Run Time (s)")
    ax.set_ylabel("Voltage (V)")
    ax.legend(loc="upper right", fontsize=10)

    WINDOW_SECONDS = 60
    PLOT_UPDATE_INTERVAL = 0.5
    last_plot_time = script_start_time
    BATCH_SIZE = 128

    row_buffer = []

    try:
        while True:
            raw_line = ser.readline()
            try:
                line = raw_line.decode("ascii").strip()
            except UnicodeDecodeError:
                error_flag = 1  # ✅ Corrupted line → Set error flag
                continue  # Skip corrupted lines

            if line:
                values = line.split('\t')  # ✅ Adjusted for **tab-separated** input
                error_flag = 0  # ✅ Assume no error unless proven otherwise

                if len(values) == 8:  # ✅ Ensure exactly 8 values
                    try:
                        voltages = [float(v) for v in values]  # ✅ Convert to float
                    except ValueError:
                        voltages = [0.0] * 8  # ✅ Set to 0 if error occurs
                        error_flag = 1  # ✅ Mark error in this row

                    run_time = round(time.time() - script_start_time, 2)
                    t_data.append(run_time)

                    for i in range(8):
                        channels_data[i].append(voltages[i])

                    row_buffer.append([run_time] + voltages + [error_flag])  # ✅ Include error flag in the buffer

                    if len(row_buffer) >= BATCH_SIZE:
                        csvwriter.writerows(row_buffer)
                        csvfile.flush()
                        row_buffer = []

                    if time.time() - file_start_time >= 120:
                        csvfile.close()
                        csvfile, csvwriter, filename = create_new_csv()
                        file_start_time = time.time()

                    if time.time() - last_plot_time >= PLOT_UPDATE_INTERVAL:
                        for i in range(8):
                            lines[i].set_xdata(t_data)
                            lines[i].set_ydata(channels_data[i])

                        ax.set_xlim(max(0, run_time - WINDOW_SECONDS), run_time)
                        ax.relim()
                        ax.autoscale(axis='y')

                        fig.canvas.draw()
                        fig.canvas.flush_events()
                        last_plot_time = time.time()

    except KeyboardInterrupt:
        print("\n[INFO] Exiting on user request...")
    finally:
        if row_buffer:
            csvwriter.writerows(row_buffer)
            csvfile.flush()
        csvfile.close()
        ser.close()
        print(f"[INFO] Data saved to: {filename}")

if __name__ == "__main__":
    main()
