#include <Arduino.h>

const int BTN1 = 10;
const int BTN2 = 8;
const int BTN3 = 7;
const int BTN4 = 9;

unsigned long tDown[4] = {0,0,0,0};
bool prev[4] = {false,false,false,false};
bool longEmitted[4] = {false,false,false,false};

const unsigned long LONG_MS = 600;   // long-press threshold
const unsigned long DEBOUNCE_MS = 30; // release debounce for short

void emit(const char* s) { Serial.println(s); }

void handleBtn(int idx, int pin, const char* shortMsg, const char* longMsg) {
  bool down = (digitalRead(pin) == LOW);
  unsigned long now = millis();

  // First press: capture start time and reset one-shot flag
  if (down && !prev[idx]) {
    tDown[idx] = now;
    prev[idx] = true;
    longEmitted[idx] = false;
  }

  // While held: fire LONG once immediately when threshold is crossed
  if (down && prev[idx] && !longEmitted[idx]) {
    unsigned long dur = now - tDown[idx];
    if (dur >= LONG_MS) {
      emit(longMsg);
      longEmitted[idx] = true; // one-shot while held
    }
  }

  // On release: emit SHORT only if LONG wasn't already emitted
  if (!down && prev[idx]) {
    unsigned long dur = now - tDown[idx];
    if (dur >= DEBOUNCE_MS && !longEmitted[idx]) {
      emit(shortMsg);
    }
    prev[idx] = false;
  }
}

void setup() {
  Serial.begin(115200);
  pinMode(BTN1, INPUT_PULLUP);
  pinMode(BTN2, INPUT_PULLUP);
  pinMode(BTN3, INPUT_PULLUP);
  pinMode(BTN4, INPUT_PULLUP);
}

void loop() {
  handleBtn(0, BTN1, "BTN1_SHORT", "BTN1_LONG");
  handleBtn(1, BTN2, "BTN2_SHORT", "BTN2_LONG");
  handleBtn(2, BTN3, "BTN3_SHORT", "BTN3_LONG");
  handleBtn(3, BTN4, "BTN4_SHORT", "BTN4_LONG");
}