// ============================================================================
// lifeSpace — Entry Point
// ============================================================================
// This file boots Core and provides window factory methods.
// (Processing inner classes need the outer sketch instance to instantiate)
// ============================================================================

void setup() {
  Core.boot(this);
  Core.spawnWindow(createLaunchWindow());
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

// ─────────────────────────────────────────────────────────────────────────────
// WINDOW FACTORIES (needed because inner classes require outer instance)
// ─────────────────────────────────────────────────────────────────────────────

LaunchWindow createLaunchWindow() {
  return new LaunchWindow();
}

ExplorerWindow createExplorerWindow(ComputeWorker worker) {
  return new ExplorerWindow(worker);
}

VizWindow createVizWindow(BaseViz viz) {
  return new VizWindow(viz);
}
