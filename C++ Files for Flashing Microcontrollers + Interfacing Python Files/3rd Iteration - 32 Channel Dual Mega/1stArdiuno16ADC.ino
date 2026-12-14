// Arduino Mega code for the first Arduino (M prefix)
// Reads A0 to A15, converts to volts, sends as: M,value1,value2,...,value16>

void setup() {
  Serial.begin(9600);
}

void loop() {
  Serial.print("M");
  for (int i = 0; i < 16; i++) {
    int reading = analogRead(A0 + i);
    float voltage = (reading * 5.0) / 1023.0;
    Serial.print(",");
    Serial.print(voltage, 2);  // Print with 2 decimal places
  }
  Serial.println(">");  // End with > and newline for easier parsing
  // No delay, stream continuously
}
