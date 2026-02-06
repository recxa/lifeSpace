// ============================================================================
// ExplorerWindow — State Graph Explorer
// ============================================================================
// Navigate the computed state graph:
// - View current state as grid
// - See successor state
// - Step or auto-play through states
// - Browse predecessor list
// - Jump to top funnels/basins/cycles
// ============================================================================

class ExplorerWindow extends BaseApplet {

  // ─────────────────────────────────────────────────────────────────────────
  // DATA
  // ─────────────────────────────────────────────────────────────────────────
  File runFolder;
  int gridW, gridH;
  long totalStates;

  IntBuffer succBuf;
  IntBuffer offBuf;
  IntBuffer predBuf;

  RandomAccessFile rafSucc, rafOff, rafPred;

  // ─────────────────────────────────────────────────────────────────────────
  // STATE
  // ─────────────────────────────────────────────────────────────────────────
  int selected = 0;
  int successor = 0;
  boolean isPlaying = false;
  long lastStepTime = 0;
  final int PLAY_INTERVAL_MS = 1000;  // 1hz

  // Loop view state
  boolean isInCycle = false;        // is current state part of a cycle?
  boolean loopViewActive = false;   // is loop view mode enabled?
  int[] cycleStates = null;         // states in current cycle (if any)
  int cycleLength = 0;              // length of current cycle

  // ─────────────────────────────────────────────────────────────────────────
  // UI COMPONENTS
  // ─────────────────────────────────────────────────────────────────────────
  GridViz gridViz;
  Button btnStep;
  Button btnPlay;
  ScrollList predList;
  ScrollList loopList;     // shows cycle states when in loop view
  ScrollList funnelList;   // top funnels (most predecessors)
  ScrollList basinList;    // top basins (fixed points by size)
  ScrollList cycleList;    // top cycles (by basin size)
  ScrollList longestList;  // longest cycles (by cycle length)
  ScrollList branchList;   // longest branches (distance to cycle)

  TopEntry[] topFunnels;
  TopEntry[] topBasins;
  TopEntry[] topCycles;
  TopEntry[] topLongest;
  TopEntry[] topBranches;

  boolean wasClicked = false;
  boolean wasRightClicked = false;
  float wheelDelta = 0;

  // ─────────────────────────────────────────────────────────────────────────
  // LAYOUT
  // ─────────────────────────────────────────────────────────────────────────
  final int LEFT_W = 320;
  final int GAP = 12;

  // ─────────────────────────────────────────────────────────────────────────
  // CONSTRUCTOR
  // ─────────────────────────────────────────────────────────────────────────

  ExplorerWindow(ComputeWorker worker) {
    this.runFolder = worker.runFolder;
    this.gridW = worker.engine.w;
    this.gridH = worker.engine.h;
    this.totalStates = worker.engine.totalStates;
    this.topFunnels = worker.topFunnels;
    this.topBasins = worker.topBasins;
    this.topCycles = worker.topCycles;
    this.topLongest = worker.topLongest;
    this.topBranches = worker.topBranches;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BASE APPLET IMPLEMENTATION
  // ─────────────────────────────────────────────────────────────────────────

  String windowTitle() {
    return "Explorer — " + gridW + "x" + gridH;
  }

  int windowWidth() {
    return 980;  // wider for 5 columns
  }

  int windowHeight() {
    return 600;  // use grey bar space
  }

  void onSetup() {
    // Load memory-mapped files
    loadMaps();

    // Initialize components
    gridViz = new GridViz();
    gridViz.setGridSize(gridW, gridH);
    gridViz.setInteractive(true);
    gridViz.onStateChanged = () -> {
      selected = gridViz.getState();
      updateSelection();
    };

    btnStep = new Button("Step ▶");
    btnPlay = new Button("▶▶");
    predList = new ScrollList();
    loopList = new ScrollList();
    funnelList = new ScrollList();
    basinList = new ScrollList();
    cycleList = new ScrollList();
    longestList = new ScrollList();
    branchList = new ScrollList();

    // Populate top lists
    rebuildTopLists();

    // Select initial state
    setSelected(0);
  }

  void drawContent() {
    int ch = contentHeight();
    int mx = mouseX;
    int my = mouseY - Config.CHROME_HEIGHT;
    boolean clicked = wasClicked;
    wasClicked = false;

    // Auto-play logic
    if (isPlaying) {
      long now = System.currentTimeMillis();
      if (now - lastStepTime >= PLAY_INTERVAL_MS) {
        setSelected(successor);
        lastStepTime = now;
      }
    }

    // Handle scroll
    if (wheelDelta != 0) {
      if (loopViewActive && loopList.contains(mx, my)) loopList.scroll(wheelDelta);
      else if (predList.contains(mx, my)) predList.scroll(wheelDelta);
      else if (funnelList.contains(mx, my)) funnelList.scroll(wheelDelta);
      else if (basinList.contains(mx, my)) basinList.scroll(wheelDelta);
      else if (cycleList.contains(mx, my)) cycleList.scroll(wheelDelta);
      else if (longestList.contains(mx, my)) longestList.scroll(wheelDelta);
      else if (branchList.contains(mx, my)) branchList.scroll(wheelDelta);
      wheelDelta = 0;
    }

    // ─────────────────────────────────────────────────────────────────────
    // LEFT PANEL
    // ─────────────────────────────────────────────────────────────────────
    int lx = GAP;
    int ly = GAP;
    int lw = LEFT_W;

    noStroke();
    fill(Config.BG_PANEL);
    rect(lx, ly, lw, ch - GAP * 2, Config.RADIUS);

    int contentX = lx + GAP;
    int contentW = lw - GAP * 2;
    int yy = ly + GAP;

    // State info
    fill(Config.FG);
    textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_M));
    textAlign(LEFT, TOP);
    text("State: " + selected, contentX, yy);

    // Loop view toggle (only visible when in cycle)
    if (isInCycle) {
      int toggleW = 50;
      int toggleH = 16;
      int toggleX = contentX + contentW - toggleW;
      int toggleY = yy;
      boolean hoverToggle = mx >= toggleX && mx <= toggleX + toggleW &&
                            my >= toggleY && my <= toggleY + toggleH;

      noStroke();
      fill(loopViewActive ? Config.ACCENT : (hoverToggle ? Config.BG_HOVER : Config.BG_WIDGET));
      rect(toggleX, toggleY, toggleW, toggleH, 3);

      fill(loopViewActive ? Config.BG : Config.FG_DIM);
      textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_S - 1));
      textAlign(CENTER, CENTER);
      text("loop", toggleX + toggleW / 2, toggleY + toggleH / 2);

      if (clicked && hoverToggle) {
        loopViewActive = !loopViewActive;
      }
    }

    yy += 18;

    fill(Config.FG_DIM);
    textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_S));
    textAlign(LEFT, TOP);
    text("Successor: " + successor, contentX, yy);
    yy += 24;

    // Grid visualization - scale to fill available space
    int availableGridHeight = 200;  // allocate good space for grid
    gridViz.setBounds(contentX, yy, contentW, availableGridHeight);
    gridViz.setState(selected);
    gridViz.drawViz(this);

    // Handle grid clicks
    if (clicked && gridViz.contains(mx, my)) {
      gridViz.onMousePressed(gridViz.localX(mx), gridViz.localY(my));
    }

    yy += availableGridHeight + GAP;

    // Step and Play buttons side by side
    int btnW = (contentW - GAP) / 2;
    btnStep.setBounds(contentX, yy, btnW, 28);
    btnPlay.setBounds(contentX + btnW + GAP, yy, btnW, 28);
    btnPlay.label = isPlaying ? "❚❚" : "▶▶";

    if (btnStep.draw(this, mx, my, clicked)) {
      setSelected(successor);
    }
    if (btnPlay.draw(this, mx, my, clicked)) {
      isPlaying = !isPlaying;
      lastStepTime = System.currentTimeMillis();
    }
    yy += 40;

    // List label and content (predecessors or cycle states)
    fill(Config.FG_DIM);
    textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_S));
    textAlign(LEFT, TOP);

    int listH = ch - yy - GAP * 2;

    if (loopViewActive && isInCycle) {
      // Show cycle states
      text("Cycle States (" + cycleLength + ")", contentX, yy);
      yy += 16;

      loopList.setBounds(contentX, yy, contentW, listH - 16);
      int loopClick = loopList.draw(this, mx, my, clicked);

      // Right-click to exit loop view and go to that state
      if (wasRightClicked && loopList.contains(mx, my)) {
        String label = loopList.clickedLabel(mx, my);
        if (label != null) {
          int id = parseStateFromLabel(label);
          if (id >= 0) {
            loopViewActive = false;
            setSelected(id);
          }
        }
        wasRightClicked = false;
      }

      // Left-click to just select (stay in loop view)
      if (loopClick >= 0) {
        setSelected(loopClick);
      }
    } else {
      // Show predecessors
      text("Predecessors (" + predList.labels.size() + ")", contentX, yy);
      yy += 16;

      predList.setBounds(contentX, yy, contentW, listH - 16);
      int predClick = predList.draw(this, mx, my, clicked);
      if (predClick >= 0) {
        setSelected(predClick);
      }
    }
    wasRightClicked = false;

    // ─────────────────────────────────────────────────────────────────────
    // RIGHT PANEL — 5 columns
    // ─────────────────────────────────────────────────────────────────────
    int rx = LEFT_W + GAP * 2;
    int ry = GAP;
    int rw = width - rx - GAP;
    int rh = ch - GAP * 2;

    noStroke();
    fill(Config.BG_PANEL);
    rect(rx, ry, rw, rh, Config.RADIUS);

    // 5 columns
    int numCols = 5;
    int colW = (rw - GAP * (numCols + 1)) / numCols;
    int colLabelH = 16;
    int colListY = ry + GAP + colLabelH;
    int colListH = rh - GAP * 2 - colLabelH;

    fill(Config.FG_DIM);
    textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_S));
    textAlign(LEFT, TOP);

    // Column 1: Top Funnels
    int col1X = rx + GAP;
    text("Funnels", col1X, ry + GAP);
    funnelList.setBounds(col1X, colListY, colW, colListH);
    int funnelClick = funnelList.draw(this, mx, my, clicked);
    if (funnelClick >= 0) setSelected(funnelClick);

    // Column 2: Top Basins (fixed points)
    int col2X = col1X + colW + GAP;
    text("Basins", col2X, ry + GAP);
    basinList.setBounds(col2X, colListY, colW, colListH);
    int basinClick = basinList.draw(this, mx, my, clicked);
    if (basinClick >= 0) setSelected(basinClick);

    // Column 3: Top Cycles (by basin size)
    int col3X = col2X + colW + GAP;
    text("Cycles", col3X, ry + GAP);
    cycleList.setBounds(col3X, colListY, colW, colListH);
    int cycleClick = cycleList.draw(this, mx, my, clicked);
    if (cycleClick >= 0) {
      loopViewActive = true;
      setSelected(cycleClick);
    }

    // Column 4: Longest Cycles
    int col4X = col3X + colW + GAP;
    text("Long Cyc", col4X, ry + GAP);
    longestList.setBounds(col4X, colListY, colW, colListH);
    int longestClick = longestList.draw(this, mx, my, clicked);
    if (longestClick >= 0) {
      loopViewActive = true;
      setSelected(longestClick);
    }

    // Column 5: Longest Branches
    int col5X = col4X + colW + GAP;
    text("Branches", col5X, ry + GAP);
    branchList.setBounds(col5X, colListY, colW, colListH);
    int branchClick = branchList.draw(this, mx, my, clicked);
    if (branchClick >= 0) setSelected(branchClick);
  }

  void onMousePressed(int mx, int my) {
    wasClicked = true;
    if (mouseButton == RIGHT) {
      wasRightClicked = true;
    }
  }

  void onMouseWheel(float delta) {
    wheelDelta = delta;
  }

  void onKeyPressed(char key, int keyCode) {
    if (keyCode == RIGHT || key == ' ') {
      setSelected(successor);
    }
    if (key == 'p' || key == 'P') {
      isPlaying = !isPlaying;
      lastStepTime = System.currentTimeMillis();
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DATA LOADING
  // ─────────────────────────────────────────────────────────────────────────

  void loadMaps() {
    try {
      File fSucc = new File(runFolder, "succ.bin");
      File fOff = new File(runFolder, "predOffsets.bin");
      File fPred = new File(runFolder, "predLists.bin");

      rafSucc = new RandomAccessFile(fSucc, "r");
      MappedByteBuffer mbSucc = rafSucc.getChannel()
          .map(FileChannel.MapMode.READ_ONLY, 0, totalStates * 4L);
      mbSucc.order(ByteOrder.BIG_ENDIAN);
      succBuf = mbSucc.asIntBuffer();

      if (fOff.exists() && fPred.exists()) {
        rafOff = new RandomAccessFile(fOff, "r");
        MappedByteBuffer mbOff = rafOff.getChannel()
            .map(FileChannel.MapMode.READ_ONLY, 0, (totalStates + 1) * 4L);
        mbOff.order(ByteOrder.BIG_ENDIAN);
        offBuf = mbOff.asIntBuffer();

        rafPred = new RandomAccessFile(fPred, "r");
        long predSize = rafPred.length();
        MappedByteBuffer mbPred = rafPred.getChannel()
            .map(FileChannel.MapMode.READ_ONLY, 0, predSize);
        mbPred.order(ByteOrder.BIG_ENDIAN);
        predBuf = mbPred.asIntBuffer();
      }
    } catch (Exception e) {
      e.printStackTrace();
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SELECTION
  // ─────────────────────────────────────────────────────────────────────────

  void setSelected(int s) {
    if (succBuf == null) return;
    s = Math.max(0, Math.min(s, (int) totalStates - 1));

    selected = s;
    successor = succBuf.get(selected);
    updateSelection();
  }

  void updateSelection() {
    successor = succBuf.get(selected);
    rebuildPredList();
    detectCycle();
  }

  void rebuildPredList() {
    predList.clear();
    if (offBuf == null || predBuf == null) return;

    int a = offBuf.get(selected);
    int b = offBuf.get(selected + 1);

    for (int i = a; i < b; i++) {
      int p = predBuf.get(i);
      predList.addItem("state " + p, p);
    }
  }

  void detectCycle() {
    // Detect if current state is part of a cycle by following successors
    // until we either return to the start or exceed a reasonable limit
    isInCycle = false;
    cycleStates = null;
    cycleLength = 0;
    loopList.clear();

    if (succBuf == null) return;

    // Follow successors, look for the selected state
    int maxSteps = 1000;  // reasonable limit
    int[] path = new int[maxSteps];
    int v = selected;

    for (int i = 0; i < maxSteps; i++) {
      path[i] = v;
      v = succBuf.get(v);

      if (v == selected) {
        // Found cycle! selected is part of it
        isInCycle = true;
        cycleLength = i + 1;

        // Build cycle array starting from the smallest state ID (representative)
        int minIdx = 0;
        int minVal = path[0];
        for (int j = 1; j <= i; j++) {
          if (path[j] < minVal) {
            minVal = path[j];
            minIdx = j;
          }
        }

        // Reorder to start from representative
        cycleStates = new int[cycleLength];
        for (int j = 0; j < cycleLength; j++) {
          cycleStates[j] = path[(minIdx + j) % cycleLength];
        }

        // Populate loop list
        for (int j = 0; j < cycleLength; j++) {
          int st = cycleStates[j];
          String marker = (st == selected) ? " ◀" : "";
          loopList.addItem("state " + st + marker, st);
        }
        break;
      }
    }

    // If we leave a cycle, turn off loop view
    if (!isInCycle) {
      loopViewActive = false;
    }
  }

  void rebuildTopLists() {
    funnelList.clear();
    basinList.clear();
    cycleList.clear();
    longestList.clear();
    branchList.clear();

    // Compact format: "id: value" (no prefixes)

    // Top Funnels: id: predecessorCount
    if (topFunnels != null) {
      for (TopEntry e : topFunnels) {
        if (e == null) continue;
        int id = parseIdFromLabel(e.label);
        funnelList.addItem(id + ": " + e.value, id);
      }
    }

    // Top Basins (fixed points): id: basinSize
    if (topBasins != null) {
      for (TopEntry e : topBasins) {
        if (e == null) continue;
        int id = parseIdFromLabel(e.label);
        basinList.addItem(id + ": " + e.value, id);
      }
    }

    // Top Cycles (by basin size): id: basinSize
    if (topCycles != null) {
      for (TopEntry e : topCycles) {
        if (e == null) continue;
        int id = parseIdFromLabel(e.label);
        int len = extractCycleLength(e.label);
        cycleList.addItem(id + ": " + e.value + " (L" + len + ")", id);
      }
    }

    // Longest Cycles: id: cycleLength
    if (topLongest != null) {
      for (TopEntry e : topLongest) {
        if (e == null) continue;
        int len = (int) e.value;
        int id = parseIdFromLabel(e.label);
        longestList.addItem(id + ": L" + len, id);
      }
    }

    // Longest Branches: id: branchDepth
    if (topBranches != null) {
      for (TopEntry e : topBranches) {
        if (e == null) continue;
        int id = parseIdFromLabel(e.label);
        branchList.addItem(id + ": " + e.value, id);
      }
    }
  }

  int extractCycleLength(String label) {
    // Extract number from "cycle3@456" -> 3
    if (!label.startsWith("cycle")) return 0;
    try {
      String numPart = label.substring(5).split("@")[0];
      return Integer.parseInt(numPart);
    } catch (Exception e) {
      return 0;
    }
  }

  int parseIdFromLabel(String s) {
    int at = s.indexOf('@');
    if (at < 0) return -1;
    try {
      String numPart = s.substring(at + 1).split("[^0-9]")[0];
      return Integer.parseInt(numPart.trim());
    } catch (Exception e) {
      return -1;
    }
  }

  int parseStateFromLabel(String s) {
    // Parse "state 123" or "state 123 ◀" format
    if (!s.startsWith("state ")) return -1;
    try {
      String numPart = s.substring(6).split("[^0-9]")[0];
      return Integer.parseInt(numPart.trim());
    } catch (Exception e) {
      return -1;
    }
  }
}
