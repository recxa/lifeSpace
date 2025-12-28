// ============================================================================
// ExplorerWindow — State Graph Explorer
// ============================================================================
// Navigate the computed state graph:
// - View current state as grid
// - See successor state
// - Browse predecessor list
// - Jump to top funnels/basins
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

  // ─────────────────────────────────────────────────────────────────────────
  // UI COMPONENTS
  // ─────────────────────────────────────────────────────────────────────────
  GridViz gridViz;
  Button btnSuccessor;
  ScrollList predList;
  ScrollList funnelList;
  ScrollList basinList;

  TopEntry[] topFunnels;
  TopEntry[] topBasins;

  boolean wasClicked = false;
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
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BASE APPLET IMPLEMENTATION
  // ─────────────────────────────────────────────────────────────────────────

  String windowTitle() {
    return "Explorer — " + gridW + "x" + gridH;
  }

  int windowWidth() {
    return 800;
  }

  int windowHeight() {
    return 550;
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

    btnSuccessor = new Button("Step →");
    predList = new ScrollList();
    funnelList = new ScrollList();
    basinList = new ScrollList();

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

    // Handle scroll
    if (wheelDelta != 0) {
      if (predList.contains(mx, my)) predList.scroll(wheelDelta);
      else if (funnelList.contains(mx, my)) funnelList.scroll(wheelDelta);
      else if (basinList.contains(mx, my)) basinList.scroll(wheelDelta);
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

    int yy = ly + GAP;

    // State info
    fill(Config.FG);
    textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_M));
    textAlign(LEFT, TOP);
    text("State: " + selected, lx + GAP, yy);
    yy += 18;

    fill(Config.FG_DIM);
    textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_S));
    text("Successor: " + successor, lx + GAP, yy);
    yy += 24;

    // Grid visualization
    int gridSize = Math.min(lw - GAP * 2, 180);
    gridViz.setBounds(lx + GAP, yy, lw - GAP * 2, gridSize);
    gridViz.setState(selected);
    gridViz.drawViz(this);

    // Handle grid clicks
    if (clicked && gridViz.contains(mx, my)) {
      gridViz.onMousePressed(gridViz.localX(mx), gridViz.localY(my));
    }

    yy += gridSize + GAP;

    // Successor button
    btnSuccessor.setBounds(lx + GAP, yy, lw - GAP * 2, 28);
    if (btnSuccessor.draw(this, mx, my, clicked)) {
      setSelected(successor);
    }
    yy += 40;

    // Predecessor list
    fill(Config.FG_DIM);
    textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_S));
    text("Predecessors (" + predList.labels.size() + ")", lx + GAP, yy);
    yy += 16;

    int predH = ch - yy - GAP * 2;
    predList.setBounds(lx + GAP, yy, lw - GAP * 2, predH);
    int predClick = predList.draw(this, mx, my, clicked);
    if (predClick >= 0) {
      setSelected(predClick);
    }

    // ─────────────────────────────────────────────────────────────────────
    // RIGHT PANEL
    // ─────────────────────────────────────────────────────────────────────
    int rx = LEFT_W + GAP * 2;
    int ry = GAP;
    int rw = width - rx - GAP;
    int rh = ch - GAP * 2;

    noStroke();
    fill(Config.BG_PANEL);
    rect(rx, ry, rw, rh, Config.RADIUS);

    int halfH = (rh - GAP * 3) / 2;

    // Top Funnels
    fill(Config.FG_DIM);
    textFont(createFont(Config.FONT_NAME, Config.FONT_SIZE_S));
    text("Top Funnels (click to navigate)", rx + GAP, ry + GAP);

    funnelList.setBounds(rx + GAP, ry + GAP + 16, rw - GAP * 2, halfH - 16);
    int funnelClick = funnelList.draw(this, mx, my, clicked);
    if (funnelClick >= 0) {
      setSelected(funnelClick);
    }

    // Top Basins
    int basinY = ry + GAP + halfH + GAP;
    text("Top Basins (click to navigate)", rx + GAP, basinY);

    basinList.setBounds(rx + GAP, basinY + 16, rw - GAP * 2, halfH - 16);
    String basinLabel = basinList.clickedLabel(mx, my);
    if (clicked && basinLabel != null) {
      int id = parseIdFromLabel(basinLabel);
      if (id >= 0) setSelected(id);
    }
    basinList.draw(this, mx, my, false);  // draw without click handling (we handled above)
  }

  void onMousePressed(int mx, int my) {
    wasClicked = true;
  }

  void onMouseWheel(float delta) {
    wheelDelta = delta;
  }

  void onKeyPressed(char key, int keyCode) {
    // Arrow keys to navigate
    if (keyCode == RIGHT || key == ' ') {
      setSelected(successor);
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

  void rebuildTopLists() {
    funnelList.clear();
    basinList.clear();

    if (topFunnels != null) {
      for (TopEntry e : topFunnels) {
        if (e == null) continue;
        int id = parseIdFromLabel(e.label);
        funnelList.addItem(e.label + " (" + e.value + ")", id);
      }
    }

    if (topBasins != null) {
      for (TopEntry e : topBasins) {
        if (e == null) continue;
        basinList.addItem(e.label + " (" + e.value + ")", 0);  // value is basin size, not ID
      }
    }
  }

  int parseIdFromLabel(String s) {
    int at = s.indexOf('@');
    if (at < 0) return -1;
    try {
      // Handle "state@123" or "fixed@123" or "cycle3@456"
      String numPart = s.substring(at + 1).split("[^0-9]")[0];
      return Integer.parseInt(numPart.trim());
    } catch (Exception e) {
      return -1;
    }
  }
}
