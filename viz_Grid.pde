// ============================================================================
// GridViz — 2D Grid State Visualization
// ============================================================================
// Renders a Game of Life state as a grid of cells.
// Can be embedded in windows or displayed standalone.
// ============================================================================

static class GridViz extends BaseViz {

  // ─────────────────────────────────────────────────────────────────────────
  // STATE
  // ─────────────────────────────────────────────────────────────────────────
  int gridW = 5;           // grid width
  int gridH = 5;           // grid height
  int state = 0;           // current state (bitboard)
  int cellSize = 20;       // computed cell size

  // ─────────────────────────────────────────────────────────────────────────
  // CONFIGURATION
  // ─────────────────────────────────────────────────────────────────────────
  boolean showGrid = true;
  boolean interactive = false;  // allow clicking cells

  // ─────────────────────────────────────────────────────────────────────────
  // CALLBACKS
  // ─────────────────────────────────────────────────────────────────────────
  Runnable onStateChanged = null;

  // ─────────────────────────────────────────────────────────────────────────
  // BASE VIZ IMPLEMENTATION
  // ─────────────────────────────────────────────────────────────────────────

  String vizName() {
    return "Grid View";
  }

  int preferredWidth() {
    return 200;
  }

  int preferredHeight() {
    return 200;
  }

  void onResize() {
    computeCellSize();
  }

  void drawViz(PApplet p) {
    // Center the grid in bounds
    int totalW = cellSize * gridW;
    int totalH = cellSize * gridH;
    int offsetX = x + (w - totalW) / 2;
    int offsetY = y + (h - totalH) / 2;

    // Draw cells
    for (int row = 0; row < gridH; row++) {
      for (int col = 0; col < gridW; col++) {
        int idx = row * gridW + col;
        boolean alive = ((state >> idx) & 1) == 1;

        int cx = offsetX + col * cellSize;
        int cy = offsetY + row * cellSize;

        // Cell fill
        p.fill(alive ? Config.CELL_ALIVE : Config.CELL_DEAD);

        // Grid lines
        if (showGrid) {
          p.stroke(Config.CELL_GRID);
        } else {
          p.noStroke();
        }

        p.rect(cx, cy, cellSize, cellSize);
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // PUBLIC API
  // ─────────────────────────────────────────────────────────────────────────

  void setBounds(int x, int y, int w, int h) {
    super.setBounds(x, y, w, h);
    computeCellSize();
  }

  void setGridSize(int w, int h) {
    this.gridW = w;
    this.gridH = h;
    computeCellSize();
  }

  void setState(int state) {
    this.state = state;
  }

  int getState() {
    return state;
  }

  void setInteractive(boolean interactive) {
    this.interactive = interactive;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // INTERACTION
  // ─────────────────────────────────────────────────────────────────────────

  void onMousePressed(int mx, int my) {
    if (!interactive) return;

    int[] cell = cellAt(mx + x, my + y);  // convert back to screen coords
    if (cell != null) {
      toggleCell(cell[0], cell[1]);
      if (onStateChanged != null) onStateChanged.run();
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // INTERNAL
  // ─────────────────────────────────────────────────────────────────────────

  void computeCellSize() {
    if (gridW <= 0 || gridH <= 0) return;
    int maxCellW = (w - Config.PAD * 2) / gridW;
    int maxCellH = (h - Config.PAD * 2) / gridH;
    cellSize = Math.max(4, Math.min(maxCellW, maxCellH));
  }

  /** Get cell [row, col] at screen position, or null if outside grid */
  int[] cellAt(int screenX, int screenY) {
    int totalW = cellSize * gridW;
    int totalH = cellSize * gridH;
    int offsetX = x + (w - totalW) / 2;
    int offsetY = y + (h - totalH) / 2;

    int col = (screenX - offsetX) / cellSize;
    int row = (screenY - offsetY) / cellSize;

    if (col >= 0 && col < gridW && row >= 0 && row < gridH) {
      return new int[] { row, col };
    }
    return null;
  }

  void toggleCell(int row, int col) {
    int idx = row * gridW + col;
    state ^= (1 << idx);
  }
}
