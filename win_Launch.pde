// ============================================================================
// LaunchWindow — Main Dashboard
// ============================================================================
// The primary interface. Shows:
// - Grid size selection
// - Run controls (compute/stop)
// - Progress monitoring
// - Quick stats during/after runs
// - Launch buttons for other windows (Explorer, Visualizers)
// ============================================================================

class LaunchWindow extends BaseApplet {

  // ─────────────────────────────────────────────────────────────────────────
  // UI COMPONENTS
  // ─────────────────────────────────────────────────────────────────────────
  NumberInput inputW, inputH;
  Button btnRun, btnStop;
  Button btnExplorer;
  Histogram histLoop, histBranch;
  TopList listBasins, listFunnels;

  // ─────────────────────────────────────────────────────────────────────────
  // STATE
  // ─────────────────────────────────────────────────────────────────────────
  boolean wasClicked = false;

  // ─────────────────────────────────────────────────────────────────────────
  // LAYOUT CONSTANTS
  // ─────────────────────────────────────────────────────────────────────────
  final int LEFT_W = 280;
  final int GAP = 12;

  // ─────────────────────────────────────────────────────────────────────────
  // BASE APPLET IMPLEMENTATION
  // ─────────────────────────────────────────────────────────────────────────

  String windowTitle() {
    return "lifeSpace";
  }

  int windowWidth() {
    return 900;
  }

  int windowHeight() {
    return 600;
  }

  void onSetup() {
    // Grid size inputs
    inputW = new NumberInput("W", 5, Config.MIN_GRID, Config.MAX_GRID);
    inputH = new NumberInput("H", 5, Config.MIN_GRID, Config.MAX_GRID);

    // Buttons
    btnRun = new Button("RUN");
    btnStop = new Button("STOP");
    btnExplorer = new Button("Open Explorer");

    // Histograms
    histLoop = new Histogram("Cycle Lengths", "length", 64);
    histBranch = new Histogram("Branch Depths", "depth", 128);

    // Top lists
    listBasins = new TopList("Top Basins");
    listFunnels = new TopList("Top Funnels");
  }

  void drawContent() {
    int ch = contentHeight();
    int mx = mouseX;
    int my = mouseY - Config.CHROME_HEIGHT;
    boolean clicked = wasClicked;
    wasClicked = false;

    // ─────────────────────────────────────────────────────────────────────
    // LEFT PANEL
    // ─────────────────────────────────────────────────────────────────────
    int lx = GAP;
    int ly = GAP;
    int lw = LEFT_W;

    // Panel background
    noStroke();
    fill(Config.BG_PANEL);
    rect(lx, ly, lw, ch - GAP * 2, Config.RADIUS);

    // Section: Grid Size
    int yy = ly + GAP;
    drawSectionHeader("Grid Size", lx + GAP, yy);
    yy += 24;

    inputW.setBounds(lx + GAP, yy, (lw - GAP * 3) / 2, 28);
    inputH.setBounds(lx + GAP + (lw - GAP * 3) / 2 + GAP, yy, (lw - GAP * 3) / 2, 28);

    boolean wChanged = inputW.draw(this, mx, my, clicked);
    boolean hChanged = inputH.draw(this, mx, my, clicked);

    if (wChanged || hChanged) {
      Core.setEngine(new LifeEngine(inputW.getValue(), inputH.getValue(), LifeEngine.MODE_BOUNDED));
    }

    yy += 40;

    // Estimates
    LifeEngine engine = Core.getEngine();
    fill(Config.FG_MUTED);
    textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_S));
    textAlign(LEFT, TOP);
    text("Bits: " + engine.bits, lx + GAP, yy);
    text("States: " + formatLong(engine.totalStates), lx + GAP, yy + 14);
    text("Size: " + formatBytes(engine.totalStates * 4), lx + GAP, yy + 28);
    yy += 52;

    // Section: Controls
    drawSectionHeader("Controls", lx + GAP, yy);
    yy += 24;

    ComputeWorker worker = Core.getWorker();
    boolean running = worker != null && worker.isRunning();

    btnRun.enabled = !running;
    btnStop.enabled = running;

    btnRun.setBounds(lx + GAP, yy, (lw - GAP * 3) / 2, 32);
    btnStop.setBounds(lx + GAP + (lw - GAP * 3) / 2 + GAP, yy, (lw - GAP * 3) / 2, 32);

    if (btnRun.draw(this, mx, my, clicked)) {
      Core.startCompute(inputW.getValue(), inputH.getValue(), LifeEngine.MODE_BOUNDED);
    }
    if (btnStop.draw(this, mx, my, clicked)) {
      Core.stopCompute();
    }

    yy += 44;

    // Section: Status
    drawSectionHeader("Status", lx + GAP, yy);
    yy += 24;

    fill(Config.FG_DIM);
    textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_S));

    if (worker == null) {
      text("Idle", lx + GAP, yy);
    } else {
      text("Phase: " + worker.phaseLabel, lx + GAP, yy);
      yy += 14;

      // Progress bar
      float pct = worker.done / (float) Math.max(1, engine.totalStates);
      int barW = lw - GAP * 2;
      int barH = 8;

      stroke(Config.STROKE);
      fill(Config.BG_WIDGET);
      rect(lx + GAP, yy, barW, barH, 2);
      noStroke();
      fill(Config.ACCENT);
      rect(lx + GAP, yy, barW * pct, barH, 2);
      yy += 16;

      text(String.format("%.1f%%", pct * 100), lx + GAP, yy);
      text("Elapsed: " + formatTime(worker.elapsedMs()), lx + GAP + 60, yy);
      yy += 14;

      text("Fixed points: " + formatLong(worker.terminalCount), lx + GAP, yy);
      yy += 14;
      text("Cycles: " + formatLong(worker.cyclesFound), lx + GAP, yy);
      yy += 14;

      if (worker.lastError != null) {
        fill(Config.ACCENT_ERR);
        text("Error: " + worker.lastError, lx + GAP, yy);
        yy += 14;
      }

      if (!worker.isRunning() && worker.finishedOk) {
        fill(Config.ACCENT_OK);
        text("Complete!", lx + GAP, yy);
      }
    }

    yy += 30;

    // Section: Windows
    drawSectionHeader("Windows", lx + GAP, yy);
    yy += 24;

    btnExplorer.setBounds(lx + GAP, yy, lw - GAP * 2, 28);
    if (btnExplorer.draw(this, mx, my, clicked)) {
      if (worker != null && worker.runFolder != null) {
        // Use factory method (inner classes need outer instance)
        Core.spawnWindow(((lifeSpace)Core.app).createExplorerWindow(worker));
      }
    }

    // ─────────────────────────────────────────────────────────────────────
    // RIGHT PANEL — Charts
    // ─────────────────────────────────────────────────────────────────────
    int rx = LEFT_W + GAP * 2;
    int ry = GAP;
    int rw = width - rx - GAP;
    int rh = ch - GAP * 2;

    // Panel background
    noStroke();
    fill(Config.BG_PANEL);
    rect(rx, ry, rw, rh, Config.RADIUS);

    // 2x2 grid of charts
    int chartW = (rw - GAP * 3) / 2;
    int chartH = (rh - GAP * 3) / 2;

    StatsSnapshot stats = (worker != null) ? worker.snapshot() : null;

    // Top row: histograms
    histLoop.setBounds(rx + GAP, ry + GAP, chartW, chartH);
    histLoop.setData(stats != null ? stats.loopHist : null);
    histLoop.draw(this, mx, my);

    histBranch.setBounds(rx + GAP * 2 + chartW, ry + GAP, chartW, chartH);
    histBranch.setData(stats != null ? stats.branchHist : null);
    histBranch.draw(this, mx, my);

    // Bottom row: top lists
    listBasins.setBounds(rx + GAP, ry + GAP * 2 + chartH, chartW, chartH);
    listBasins.setEntries(stats != null ? stats.topBasins : null);
    listBasins.draw(this);

    listFunnels.setBounds(rx + GAP * 2 + chartW, ry + GAP * 2 + chartH, chartW, chartH);
    listFunnels.setEntries(stats != null ? stats.topFunnels : null);
    listFunnels.draw(this);
  }

  void onMousePressed(int mx, int my) {
    wasClicked = true;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  void drawSectionHeader(String title, int x, int y) {
    fill(Config.FG);
    textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_M));
    textAlign(LEFT, TOP);
    text(title, x, y);
  }

  String formatLong(long n) {
    if (n < 1000) return String.valueOf(n);
    String s = Long.toString(n);
    StringBuilder out = new StringBuilder();
    int len = s.length();
    for (int i = 0; i < len; i++) {
      out.append(s.charAt(i));
      int rem = len - i - 1;
      if (rem > 0 && rem % 3 == 0) out.append(",");
    }
    return out.toString();
  }

  String formatBytes(long bytes) {
    double x = bytes;
    String[] units = { "B", "KB", "MB", "GB" };
    int u = 0;
    while (x >= 1024 && u < units.length - 1) {
      x /= 1024;
      u++;
    }
    return String.format("%.1f %s", x, units[u]);
  }

  String formatTime(long ms) {
    long s = ms / 1000;
    long m = s / 60;
    s %= 60;
    if (m > 0) return m + "m " + s + "s";
    return s + "s";
  }
}
