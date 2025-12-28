import java.io.*;
import java.nio.*;
import java.nio.channels.*;
import java.util.*;

// =====================
// TreeExplorerWindow
// Separate PApplet window to explore state graph.
// Requirements in run folder:
// - succ.bin        (int32 BE, N entries)
// - predOffsets.bin (int32 BE, N+1 entries)
// - predLists.bin   (int32 BE, totalEdges entries)
// =====================

class TreeExplorerWindow extends PApplet {

  // reference to main sketch (for sharing state, if needed)
  PApplet parent;

  // run info
  File runFolder;
  int w = 0, h = 0;
  int bits = 0;
  int N = 0;

  // mmap buffers
  RandomAccessFile rafSucc, rafOff, rafPred;
  FileChannel chSucc, chOff, chPred;
  IntBuffer succBuf, offBuf, predBuf;

  // selection
  int selected = 0;
  int successor = 0;

  // UI lists
  ScrollList predList = new ScrollList();
  ScrollList funnelList = new ScrollList();
  ScrollList basinList = new ScrollList();

  // top lists provided by main
  TopEntry[] topFunnels;
  TopEntry[] topBasins;

  // simple layout
  int PAD = 14;
  int LEFT_W = 360;

  TreeExplorerWindow(PApplet parent) {
    this.parent = parent;
    PApplet.runSketch(new String[] { "TreeExplorerWindow" }, this);
  }

  public void settings() {
    size(980, 620);
  }

  public void setup() {
    surface.setTitle("Tree Explorer");
    textFont(createFont("Arial", 12));
  }

  // Called by main sketch after run is ready
  void setRun(File runFolder, int w, int h, long totalStatesLong) {
    this.runFolder = runFolder;
    this.w = w;
    this.h = h;
    this.bits = w * h;

    if (totalStatesLong > Integer.MAX_VALUE) {
      // MVP capped at 5x5 so fine, but guard
      println("Run too large for MVP viewer.");
      return;
    }
    this.N = (int) totalStatesLong;

    closeMaps();
    openMaps();
    setSelected(0);
  }

  void setTopLists(TopEntry[] funnels, TopEntry[] basins) {
    this.topFunnels = funnels;
    this.topBasins = basins;
    rebuildTopLists();
  }

  void rebuildTopLists() {
    funnelList.clear();
    basinList.clear();

    if (topFunnels != null) {
      for (int i = 0; i < topFunnels.length; i++) {
        if (topFunnels[i] == null) continue;
        funnelList.addItem(topFunnels[i].label, (int)topFunnels[i].value);
      }
    }
    if (topBasins != null) {
      for (int i = 0; i < topBasins.length; i++) {
        if (topBasins[i] == null) continue;
        // store basin size in meta; label has state id embedded like "fixed@123"
        basinList.addItem(topBasins[i].label, (int)min(Integer.MAX_VALUE, topBasins[i].value));
      }
    }
  }

  void openMaps() {
    try {
      if (runFolder == null) return;

      File fSucc = new File(runFolder, "succ.bin");
      File fOff  = new File(runFolder, "predOffsets.bin");
      File fPred = new File(runFolder, "predLists.bin");

      rafSucc = new RandomAccessFile(fSucc, "r");
      rafOff  = new RandomAccessFile(fOff, "r");
      rafPred = new RandomAccessFile(fPred, "r");

      chSucc = rafSucc.getChannel();
      chOff  = rafOff.getChannel();
      chPred = rafPred.getChannel();

      MappedByteBuffer mbSucc = chSucc.map(FileChannel.MapMode.READ_ONLY, 0, (long)N * 4L);
      mbSucc.order(ByteOrder.BIG_ENDIAN);
      succBuf = mbSucc.asIntBuffer();

      MappedByteBuffer mbOff = chOff.map(FileChannel.MapMode.READ_ONLY, 0, (long)(N + 1) * 4L);
      mbOff.order(ByteOrder.BIG_ENDIAN);
      offBuf = mbOff.asIntBuffer();

      long predInts = chPred.size() / 4L;
      MappedByteBuffer mbPred = chPred.map(FileChannel.MapMode.READ_ONLY, 0, predInts * 4L);
      mbPred.order(ByteOrder.BIG_ENDIAN);
      predBuf = mbPred.asIntBuffer();

    } catch (Exception e) {
      e.printStackTrace();
    }
  }

  void closeMaps() {
    try {
      if (chSucc != null) chSucc.close();
      if (chOff != null) chOff.close();
      if (chPred != null) chPred.close();
      if (rafSucc != null) rafSucc.close();
      if (rafOff != null) rafOff.close();
      if (rafPred != null) rafPred.close();
    } catch (Exception e) {}
    chSucc = chOff = chPred = null;
    rafSucc = rafOff = rafPred = null;
    succBuf = offBuf = predBuf = null;
  }

  public void exit() {
    closeMaps();
    super.exit();
  }

  void setSelected(int s) {
    if (succBuf == null || offBuf == null || predBuf == null) return;
    if (s < 0) s = 0;
    if (s >= N) s = N - 1;

    selected = s;
    successor = succBuf.get(selected);

    rebuildPredList();
  }

  void rebuildPredList() {
    predList.clear();
    if (offBuf == null || predBuf == null) return;

    int a = offBuf.get(selected);
    int b = offBuf.get(selected + 1);
    int count = b - a;

    for (int i = 0; i < count; i++) {
      int p = predBuf.get(a + i);
      predList.addItem("state@" + p, p);
    }
  }

  public void draw() {
    background(14);

    drawLeftPane();
    drawRightPane();
  }

  void drawLeftPane() {
    int x = PAD, y = PAD;
    int wPane = LEFT_W;
    int hPane = height - PAD*2;

    noStroke();
    fill(24);
    rect(x, y, wPane, hPane, 12);

    fill(230);
    textSize(14);
    text("Selected state", x + 12, y + 22);

    textSize(12);
    fill(180);
    text("state@" + selected + "   succ -> " + successor, x + 12, y + 42);

    // successor button
    int bx = x + 12;
    int by = y + 54;
    int bw = wPane - 24;
    int bh = 26;

    stroke(80);
    fill(32);
    rect(bx, by, bw, bh, 8);
    noStroke();
    fill(210);
    text("Go to successor: state@" + successor, bx + 10, by + 18);

    // grid render
    int gy = by + bh + 14;
    drawGrid(x + 12, gy, wPane - 24, 220);

    // predecessor list label
    int ly = gy + 230;
    fill(220);
    textSize(13);
    text("Predecessors (click to select)", x + 12, ly);

    // list
    predList.setBounds(x + 12, ly + 10, wPane - 24, hPane - (ly - y) - 22);
    predList.draw(this);
  }

  void drawRightPane() {
    int x = PAD*2 + LEFT_W;
    int y = PAD;
    int wPane = width - x - PAD;
    int hPane = height - PAD*2;

    noStroke();
    fill(24);
    rect(x, y, wPane, hPane, 12);

    fill(230);
    textSize(14);
    text("Entry lists (click to select)", x + 12, y + 22);

    int half = (hPane - 44 - 12) / 2;

    fill(200);
    textSize(12);
    text("Top funnels (by immediate indegree)", x + 12, y + 44);
    funnelList.setBounds(x + 12, y + 54, wPane - 24, half - 24);
    funnelList.draw(this);

    text("Top basins (by component size)", x + 12, y + 54 + half);
    basinList.setBounds(x + 12, y + 64 + half, wPane - 24, half - 24);
    basinList.draw(this);
  }

  void drawGrid(int x, int y, int wBox, int hBox) {
    // choose cell size
    int cols = w;
    int rows = h;
    if (cols <= 0 || rows <= 0) return;

    int cell = min(wBox / cols, hBox / rows);
    int gw = cell * cols;
    int gh = cell * rows;

    int ox = x + (wBox - gw) / 2;
    int oy = y + (hBox - gh) / 2;

    // decode bitboard: row-major bit i = r*w + c
    long state = (long)selected; // note: selected is the state id (bitboard)
    stroke(60);
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        int i = r * cols + c;
        boolean alive = ((state >>> i) & 1L) != 0L;
        if (alive) fill(220);
        else fill(18);
        rect(ox + c*cell, oy + r*cell, cell, cell);
      }
    }
  }

  // -------- input handling --------
  public void mouseWheel(processing.event.MouseEvent event) {
    float e = event.getCount();
    // scroll whichever list is under mouse
    if (predList.contains(mouseX, mouseY)) predList.scroll(e);
    else if (funnelList.contains(mouseX, mouseY)) funnelList.scroll(e);
    else if (basinList.contains(mouseX, mouseY)) basinList.scroll(e);
  }

  public void mousePressed() {
    // successor button
    int x = PAD + 12;
    int y = PAD + 54;
    int bw = LEFT_W - 24;
    int bh = 26;
    if (mouseX >= x && mouseX <= x + bw && mouseY >= y && mouseY <= y + bh) {
      setSelected(successor);
      return;
    }

    // list clicks
    Integer v = predList.click(mouseX, mouseY);
    if (v != null) { setSelected(v); return; }

    v = funnelList.click(mouseX, mouseY);
    if (v != null) { setSelected(v); return; }

    // basin labels include id embedded. parse it.
    String basinLabel = basinList.clickLabel(mouseX, mouseY);
    if (basinLabel != null) {
      int id = parseIdFromLabel(basinLabel);
      if (id >= 0) setSelected(id);
      return;
    }
  }

  int parseIdFromLabel(String s) {
    // expected "fixed@123" or "cycle3@456"
    int at = s.indexOf('@');
    if (at < 0) return -1;
    try {
      return Integer.parseInt(s.substring(at + 1).trim());
    } catch (Exception e) {
      return -1;
    }
  }
}


// =====================
// ScrollList
// Simple scrollable list widget.
// Stores (label, value). Click returns value.
// =====================
class ScrollList {
  int x, y, w, h;

  ArrayList<String> labels = new ArrayList<String>();
  ArrayList<Integer> values = new ArrayList<Integer>();

  float scroll = 0;
  int rowH = 18;
  int pad = 6;

  void setBounds(int x, int y, int w, int h) {
    this.x = x; this.y = y; this.w = w; this.h = h;
  }

  void clear() {
    labels.clear();
    values.clear();
    scroll = 0;
  }

  void addItem(String label, int value) {
    labels.add(label);
    values.add(value);
  }

  boolean contains(int mx, int my) {
    return mx >= x && mx <= x + w && my >= y && my <= y + h;
  }

  void scroll(float wheelDelta) {
    float maxScroll = max(0, labels.size() * rowH - h + pad*2);
    scroll += wheelDelta * rowH * 2.2;
    scroll = constrain(scroll, 0, maxScroll);
  }

  void draw(PApplet p) {
    p.stroke(70);
    p.fill(18);
    p.rect(x, y, w, h, 10);

    //p.pushClip();
    // Processing doesn't have pushClip; emulate with clip
    p.clip(x, y, w, h);

    int startRow = max(0, (int)(scroll / rowH));
    int endRow = min(labels.size(), startRow + (h / rowH) + 3);

    int yy = y + pad - (int)(scroll % rowH);

    p.textSize(12);
    for (int i = startRow; i < endRow; i++) {
      int ry = yy + (i - startRow) * rowH;
      if (ry + rowH < y || ry > y + h) continue;

      boolean hover = (p.mouseX >= x && p.mouseX <= x + w && p.mouseY >= ry && p.mouseY <= ry + rowH);

      if (hover) {
        p.noStroke();
        p.fill(34);
        p.rect(x + 2, ry, w - 4, rowH, 6);
      }

      p.fill(200);
      p.text(labels.get(i), x + 10, ry + 13);
    }

    p.noClip();
  }

  // Click returns value, or null if no click
  Integer click(int mx, int my) {
    if (!contains(mx, my)) return null;

    int localY = my - y - pad + (int)scroll;
    int idx = localY / rowH;
    if (idx < 0 || idx >= labels.size()) return null;
    return values.get(idx);
  }

  // Sometimes you want label instead of value (for basin parsing)
  String clickLabel(int mx, int my) {
    if (!contains(mx, my)) return null;

    int localY = my - y - pad + (int)scroll;
    int idx = localY / rowH;
    if (idx < 0 || idx >= labels.size()) return null;
    return labels.get(idx);
  }
}
