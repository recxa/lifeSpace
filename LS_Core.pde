// ============================================================================
// Core — Central Coordinator
// ============================================================================
// The brain of lifeSpace. Manages:
// - Window lifecycle (spawn, track, close)
// - Shared state between windows
// - Global input routing
//
// Other modules talk to Core, not to each other directly.
// ============================================================================

import java.util.concurrent.CopyOnWriteArrayList;
import java.io.*;
import java.nio.*;
import java.nio.channels.*;
import java.util.*;

static class Core {

  // ─────────────────────────────────────────────────────────────────────────
  // REFERENCES
  // ─────────────────────────────────────────────────────────────────────────
  static PApplet app;                                    // main sketch reference
  static CopyOnWriteArrayList<BaseApplet> windows;       // all open windows

  // ─────────────────────────────────────────────────────────────────────────
  // SHARED STATE
  // ─────────────────────────────────────────────────────────────────────────
  static LifeEngine engine;                              // current engine instance
  static ComputeWorker worker;                           // current compute job

  // ─────────────────────────────────────────────────────────────────────────
  // LIFECYCLE
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Initialize the Core. Called once from setup().
   * @param sketch  Reference to the main PApplet
   */
  static void boot(PApplet sketch) {
    app = sketch;

    // Configure main sketch (hidden - we use custom windows)
    app.size(1, 1);  // minimal size
    app.surface.setVisible(false);

    // Initialize collections
    windows = new CopyOnWriteArrayList<BaseApplet>();

    // Create default engine (bounded edges, 5x5)
    engine = new LifeEngine(5, 5, LifeEngine.MODE_BOUNDED);

    // Launch the main dashboard
    spawnWindow(new LaunchWindow());

    println("[Core] lifeSpace booted.");
  }

  /**
   * Called every frame from draw().
   */
  static void update() {
    // Main sketch stays minimal - windows handle their own draw
    // We just keep the sketch alive
  }

  /**
   * Route key events.
   */
  static void onKey(char key, int keyCode) {
    // Global shortcuts
    if (key == 'q' || key == 'Q') {
      shutdown();
      return;
    }
  }

  /** Placeholder for mouse events routed from main sketch */
  static void onMousePressed() {}
  static void onMouseReleased() {}
  static void onMouseWheel(float delta) {}

  /**
   * Clean shutdown.
   */
  static void shutdown() {
    println("[Core] Shutting down...");

    // Stop any running computation
    if (worker != null) {
      worker.requestStop();
    }

    // Close all windows
    for (BaseApplet w : windows) {
      w.requestClose();
    }

    // Exit
    app.exit();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // WINDOW MANAGEMENT
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Spawn a new window and register it.
   */
  static void spawnWindow(BaseApplet window) {
    windows.add(window);
    String[] args = { window.getClass().getSimpleName() };
    PApplet.runSketch(args, window);
    println("[Core] Spawned window: " + window.getClass().getSimpleName());
  }

  /**
   * Called by a window when it closes. Unregisters it.
   */
  static void onWindowClosed(BaseApplet window) {
    windows.remove(window);
    println("[Core] Closed window: " + window.getClass().getSimpleName());

    // If no windows left, shutdown
    if (windows.isEmpty()) {
      shutdown();
    }
  }

  /**
   * Get count of open windows.
   */
  static int windowCount() {
    return windows.size();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ENGINE ACCESS
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Get the current LifeEngine instance.
   */
  static LifeEngine getEngine() {
    return engine;
  }

  /**
   * Set a new engine (e.g., when changing grid size or mode).
   */
  static void setEngine(LifeEngine e) {
    engine = e;
    println("[Core] Engine updated: " + e.w + "x" + e.h + " mode=" + e.mode);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // COMPUTE JOB ACCESS
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Start a new computation. Returns false if one is already running.
   */
  static boolean startCompute(int w, int h, int mode) {
    if (worker != null && worker.isRunning()) {
      println("[Core] Compute already in progress.");
      return false;
    }

    engine = new LifeEngine(w, h, mode);
    worker = new ComputeWorker(engine, app.dataPath(""));
    worker.start();
    return true;
  }

  /**
   * Stop current computation.
   */
  static void stopCompute() {
    if (worker != null) {
      worker.requestStop();
    }
  }

  /**
   * Get current worker (may be null).
   */
  static ComputeWorker getWorker() {
    return worker;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DATA PATH UTILITY
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Get path to the data folder.
   */
  static String dataPath() {
    return app.dataPath("");
  }

  /**
   * Get path to a file in the data folder.
   */
  static String dataPath(String filename) {
    return app.dataPath(filename);
  }
}
