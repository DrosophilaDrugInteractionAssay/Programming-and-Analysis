void setup() {
    Serial.begin(9600);
}

void loop() {
    for (int i = 0; i < 16; i++) {  // Loop through A0 to A15
        int rawValue = analogRead(i);  // Read from A0 to A15 dynamically
        
        // Cap the value at 999
        if (rawValue > 999) {
            rawValue = 999;
        }

        Serial.print(rawValue);  // Send modified value

        if (i < 15) {  // Avoid trailing comma after last value
            Serial.print(",");
        }
    }
    Serial.println();  // New line for Python parsing
    delay(100);
}

