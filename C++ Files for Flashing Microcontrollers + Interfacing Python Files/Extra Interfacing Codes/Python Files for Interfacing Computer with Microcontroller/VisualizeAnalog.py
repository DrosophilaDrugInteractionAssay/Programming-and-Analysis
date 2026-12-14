import serial
import matplotlib.pyplot as plt
import matplotlib.animation as animation
from collections import deque

# Set up serial communication (adjust the port and baud rate as needed)
SERIAL_PORT = '/dev/cu.usbmodem1101'  # Change to the correct port (e.g., '/dev/ttyUSB0' on Linux or '/dev/cu.usbmodem...' on Mac)
BAUD_RATE = 9600

# Set up real-time data storage for plotting
BUFFER_SIZE = 100  # Number of points to display in the plot
channels = 8

# Create buffers for each channel
data_buffers = [deque([0] * BUFFER_SIZE, maxlen=BUFFER_SIZE) for _ in range(channels)]

# Initialize serial connection
try:
    ser = serial.Serial(SERIAL_PORT, BAUD_RATE)
    print(f"Connected to {SERIAL_PORT} at {BAUD_RATE} baud.")
except serial.SerialException as e:
    print(f"Error: {e}")
    exit()

# Set up the plot
fig, ax = plt.subplots()
lines = [ax.plot([], [])[0] for _ in range(channels)]
ax.set_xlim(0, BUFFER_SIZE)
ax.set_ylim(0, 1023)  # Analog reads range from 0 to 1023
ax.set_title("Arduino Mega Analog Reads")
ax.set_xlabel("Time (samples)")
ax.set_ylabel("Analog Value")

# Update function for animation
def update(frame):
    global data_buffers

    # Read a line of data from the serial port
    try:
        line = ser.readline().decode('utf-8').strip()
        values = list(map(int, line.split(",")))

        if len(values) == channels:
            for i in range(channels):
                data_buffers[i].append(values[i])

        # Update plot lines
        for i, line in enumerate(lines):
            line.set_data(range(BUFFER_SIZE), data_buffers[i])

    except (ValueError, serial.SerialException):
        print("Error reading data from serial port.")

    return lines

# Configure animation
ani = animation.FuncAnimation(fig, update, interval=50, blit=True)

# Start plotting
plt.legend([f"A{i}" for i in range(channels)], loc="upper right")
plt.show()

# Close serial connection on exit
ser.close()

