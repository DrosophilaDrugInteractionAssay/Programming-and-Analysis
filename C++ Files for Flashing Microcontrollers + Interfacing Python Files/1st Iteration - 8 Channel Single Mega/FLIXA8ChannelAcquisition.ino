// Define the reference voltage (adjust based on your Arduino board, e.g., 5.0V or 3.3V)
#define REF_VOLTAGE 5.0

void setup() {
  // Initialize Serial communication for Serial Plotter
  Serial.begin(9600); // More stable baud rate
}

void loop() {
  // Read analog values from A0 to A7
  float voltages[8];

  for (int i = 0; i < 8; i++) {
    int sensorValue = analogRead(i); // Reads from A0 to A7
    voltages[i] = (sensorValue / 1023.0) * REF_VOLTAGE; // Convert to voltage
  }

  // Print values in a tab-separated format for Serial Plotter
  for (int i = 0; i < 8; i++) {
    Serial.print(voltages[i]);
    if (i < 7) Serial.print("\t"); // Tab-separate values except the last one
  }
  Serial.println(); // New line for the next data set

  // Delay for smooth plotting
  delay(50);
}
