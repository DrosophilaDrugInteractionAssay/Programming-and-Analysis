import serial
import matplotlib.pyplot as plt
import matplotlib.animation as animation
from collections import deque

# Serial port configuration
SERIAL_PORT = '/dev/cu.usbmodem1101'  # Change to your specific port
BAUD_RATE = 9600

# Plot settings
BUFFER_SIZE = 100  # Number of points to display
channels = 3  # Number of analog channels (A3, A4, A5)
data_buffers = [deque([0] * BUFFER_SIZE, maxlen=BUFFER_SIZE) for _ in range(channels)]

# Initialize serial connection
try:
    ser = serial.Serial(SERIAL_PORT, BAUD_RATE, timeout=1)
    print(f"Connected to {SERIAL_PORT} at {BAUD_RATE} baud.")
except serial.SerialException as e:
    print(f"Error: {e}")
    exit()

# Set up the plot
fig, ax = plt.subplots()
lines = [ax.plot([], [])[0] for _ in range(channels)]
ax.set_xlim(0, BUFFER_SIZE)
ax.set_ylim(0, 5.0)  # Voltage range: 0 to 5V
ax.set_title("Arduino Mega Analog Reads (Scaled to Voltage)")
ax.set_xlabel("Time (samples)")
ax.set_ylabel("Voltage (V)")

# Update function for animation
def update(frame):
    global data_buffers

    try:
        # Read a line of data from the serial port
        line = ser.readline().decode('utf-8').strip()
        print(f"Raw data: {line}")  # Debugging: print raw serial data

        # Extract values from the line
        if line.startswith("A3:"):
            # Parse the analog values
            values = [int(v.split(":")[1]) for v in line.split(",")]

            if len(values) == channels:
                # Scale the values to voltage (5V = 1023)
                voltages = [v * (5.0 / 1023.0) for v in values]

                # Append new data to buffers
                for i in range(channels):
                    data_buffers[i].append(voltages[i])

                # Update plot lines
                for i, line in enumerate(lines):
                    line.set_data(range(BUFFER_SIZE), data_buffers[i])

    except (ValueError, serial.SerialException) as e:
        print(f"Error reading data: {e}")

    return lines

# Configure animation
ani = animation.FuncAnimation(fig, update, interval=50, blit=True)

# Start plotting
plt.legend([f"A{i+3}" for i in range(channels)], loc="upper right")
plt.show()

# Close serial connection on exit
ser.close()
