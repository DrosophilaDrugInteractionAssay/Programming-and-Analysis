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
    if not os.path.exists(directory):
        os.makedirs(directory)
    filename = os.path.join(directory, f"data_{timestamp}.csv")

    csvfile = open(filename, 'w', newline='', buffering=4096)  # Use 4KB buffer
    csvwriter = csv.writer(csvfile)

    # CSV header for 16 channels
    header = ["Run_Time_s"] + [f"A{i}_V" for i in range(16)] + ["Error"]
    csvwriter.writerow(header)

    return csvfile, csvwriter


def main():
    port_name = "/dev/tty.usbmodem11101"  # Adjust this to your serial port
    baud_rate = 9600

    ser = serial.Serial(port_name, baud_rate, timeout=1)
    time.sleep(2)  # Allow time for the serial port to stabilize
    ser.flushInput()  # Flush any initial garbage data

    # Initialize first CSV file
    csvfile, csvwriter = create_new_csv()
    script_start_time = time.time()  # Absolute script start time
    file_start_time = script_start_time  # Track when to create a new file

    # Setup Matplotlib
    plt.ion()

    # Create two figures
    fig1, ax1 = plt.subplots()
    fig2, ax2 = plt.subplots()

    t_data = []
    channels_data = [[] for _ in range(16)]

    # Adjusted color scheme: A4 is now slightly darker, A12 stays light gray
    colors = [
        "#FF3030", "#FFD700", "#FFA500", "#000000", "#DDDDDD", "#008000", "#0000FF", "#800080",
        # A0 - A7 (A4 is slightly darker gray)
        "#FF5050", "#FFDD44", "#FF9933", "#333333", "#E0E0E0", "#00AA00", "#0066FF", "#660099"
        # A8 - A15 (A12 is perfect light gray)
    ]

    # Create lines for two separate plots
    lines1 = [ax1.plot([], [], label=f"A{i}", color=colors[i])[0] for i in range(8)]
    lines2 = [ax2.plot([], [], label=f"A{i}", color=colors[i])[0] for i in range(8, 16)]

    # Configure both plots
    for ax in [ax1, ax2]:
        ax.set_xlabel("Run Time (s)")
        ax.set_ylabel("Voltage (V)")
        ax.legend(loc="upper right", fontsize=10)

    # Constants
    WINDOW_SECONDS = 60  # Show the last 60 seconds
    PLOT_UPDATE_INTERVAL = 0.5  # Update plot every 0.5 sec
    last_plot_time = script_start_time
    BATCH_SIZE = 128  # Optimize write operations (128 rows per batch)

    row_buffer = []  # Buffer for batch writing

    try:
        while True:
            raw_line = ser.readline()
            try:
                line = raw_line.decode("ascii").strip()
            except UnicodeDecodeError:
                continue  # Skip corrupted lines

            if line:
                values = line.split(',')
                error_flag = 0  # Assume no error

                if len(values) == 16:
                    try:
                        raw_values = [float(v) for v in values]  # Convert to float
                        voltages = [round((v / 1023.0) * 5.0, 2) for v in raw_values]  # Convert & round voltage
                    except ValueError:
                        voltages = [0.0] * 16  # Set to 0 if error occurs
                        error_flag = 1  # Mark error

                    run_time = round(time.time() - script_start_time, 2)  # Time since script started
                    t_data.append(run_time)

                    for i in range(16):
                        channels_data[i].append(voltages[i])

                    # Buffer data before writing
                    row_buffer.append([run_time] + voltages + [error_flag])

                    # Write batch if buffer reaches threshold
                    if len(row_buffer) >= BATCH_SIZE:
                        csvwriter.writerows(row_buffer)
                        csvfile.flush()  # Ensure data is written
                        row_buffer = []  # Clear buffer

                    # Check if new file is needed (every 2 minutes)
                    if time.time() - file_start_time >= 120:
                        csvfile.close()
                        csvfile, csvwriter = create_new_csv()
                        file_start_time = time.time()  # Reset only the file timer

                    # Update plots every 0.5 seconds
                    if time.time() - last_plot_time >= PLOT_UPDATE_INTERVAL:
                        for i in range(8):  # Update first plot (A0-A7)
                            lines1[i].set_xdata(t_data)
                            lines1[i].set_ydata(channels_data[i])

                        for i in range(8, 16):  # Update second plot (A8-A15)
                            lines2[i - 8].set_xdata(t_data)
                            lines2[i - 8].set_ydata(channels_data[i])

                        # Keep only last 60 seconds on x-axis for both plots
                        for ax in [ax1, ax2]:
                            ax.set_xlim(max(0, run_time - WINDOW_SECONDS), run_time)
                            ax.relim()
                            ax.autoscale(axis='y')

                        plt.draw()
                        plt.pause(0.001)
                        last_plot_time = time.time()

    except KeyboardInterrupt:
        print("Exiting on user request...")
    finally:
        if row_buffer:
            csvwriter.writerows(row_buffer)  # Write any remaining data
            csvfile.flush()
        csvfile.close()
        ser.close()


if __name__ == "__main__":
    main()
