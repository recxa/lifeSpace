// ============================================================================
// lifeSpace — Entry Point
// ============================================================================
// This file does ONE thing: boot the Core.
// All logic lives elsewhere. Keep this file tiny.
// ============================================================================

void setup() {
  Core.boot(this);
}

void draw() {
  Core.update();
}

void keyPressed() {
  Core.onKey(key, keyCode);
}

void mousePressed() {
  Core.onMousePressed();
}

void mouseReleased() {
  Core.onMouseReleased();
}

void mouseWheel(processing.event.MouseEvent event) {
  Core.onMouseWheel(event.getCount());
}
