import controlP5.*;
import java.io.*;
import java.nio.*;
import java.nio.channels.*;
import java.util.*;

// =====================
// Life Space Mapper v3.1
// Layout: Left = controls/estimates/status, Right = advanced viz
// Generates:
//   succ.bin         (int32 BE, N entries)
//   predOffsets.bin  (int32 BE, N+1 entries)
//   predLists.bin    (int32 BE, N entries; predecessor lists concatenated)
//   meta.json
//
// Then runs analysis (mmap succ.bin):
// - loop length histogram
// - branch distance histogram
// - top basins (component sizes; labels fixed@id or cycleK@id)
// - top funnels (indegree)
//
// Adds:
// - Explorer hookup (press E or click Open Explorer; GO_STATE jump)
// - Hover tooltip over histogram bars shows bin index
//
// Bounds: 2..5 for MVP.
// =====================

final int MIN_W = 2, MAX_W = 5;
final int MIN_H = 2, MAX_H = 5;

ControlP5 cp5;
RunWorker worker;

boolean uiUpdating = false;

final int PAD = 16;
final int W_APP = 1040;
final int H_APP = 620;

int bg = color(16);

// Layout: left + right split
int LEFT_W = 420;
int RIGHT_W;

TreeExplorerWindow explorer;

// Explorer jump UI ids
final String GO_STATE_ID = "GO_STATE";
final String OPEN_EXPLORER_ID = "OPEN_EXPLORER";

void keyPressed() {
  if (key == 'e' || key == 'E') {
    openExplorerAndWire();
  }
}

void setup() {
  size(1040, 620);
  frameRate(60);

  RIGHT_W = width - (PAD*3 + LEFT_W);

  cp5 = new ControlP5(this);
  cp5.setAutoDraw(true);

  buildUI();
  refreshEstimates();
  refreshStatus();
}

void draw() {
  background(bg);

  drawPanels();
  refreshStatus();
  drawAdvancedViz();

  // auto-wire explorer when a run finishes
  if (explorer != null && worker != null && !worker.running && worker.finishedOk && worker.lastError == null && !worker.explorerWired) {
    wireExplorerToWorker();
    worker.explorerWired = true;
  }
}

// ---------- UI ----------
void buildUI() {
  int xL = PAD;
  int yT = PAD;

  cp5.addTextlabel("title")
    .setText("Life Space Mapper (bounded edges, row-major)  |  full-space graph stats")
    .setPosition(xL, yT)
    .setFont(createFont("Arial", 16))
    .setColorValue(color(230));

  int y = yT + 30;

  // Controls
  Group gControls = cp5.addGroup("controls")
    .setPosition(xL, y)
    .setWidth(LEFT_W)
    .setBackgroundHeight(178) // slightly taller for GO_STATE + explorer button
    .setBackgroundColor(color(0, 0))
    .disableCollapse();

  cp5.addTextlabel("lbl_dims")
    .setParent(gControls)
    .setText("Dimensions (MVP 2..5)")
    .setPosition(0, 10)
    .setFont(createFont("Arial", 12))
    .setColorValue(color(200));

  cp5.addNumberbox("W")
    .setParent(gControls)
    .setPosition(0, 34)
    .setSize(90, 26)
    .setRange(MIN_W, MAX_W)
    .setScrollSensitivity(1)
    .setDecimalPrecision(0)
    .setValue(5);

  cp5.addNumberbox("H")
    .setParent(gControls)
    .setPosition(110, 34)
    .setSize(90, 26)
    .setRange(MIN_H, MAX_H)
    .setScrollSensitivity(1)
    .setDecimalPrecision(0)
    .setValue(5);

  cp5.addButton("RUN")
    .setParent(gControls)
    .setPosition(0, 74)
    .setSize(190, 32);

  cp5.addButton("STOP")
    .setParent(gControls)
    .setPosition(210, 74)
    .setSize(150, 32);

  // Explorer jump controls
  cp5.addNumberbox(GO_STATE_ID)
    .setParent(gControls)
    .setPosition(0, 116)
    .setSize(190, 26)
    .setDecimalPrecision(0)
    .setScrollSensitivity(10)
    .setValue(0);

  cp5.addButton(OPEN_EXPLORER_ID)
    .setParent(gControls)
    .setPosition(210, 116)
    .setSize(150, 26)
    .setLabel("Open Explorer");

  cp5.addTextlabel("lbl_hint")
    .setParent(gControls)
    .setText("Output: data/<WxH_suffix>/succ.bin + pred*.bin + meta.json")
    .setPosition(0, 150)
    .setFont(createFont("Arial", 11))
    .setColorValue(color(160));

  y += 188;

  // Estimates
  Group gEst = cp5.addGroup("estimates")
    .setPosition(xL, y)
    .setWidth(LEFT_W)
    .setBackgroundHeight(140)
    .setBackgroundColor(color(0, 0))
    .disableCollapse();

  cp5.addTextlabel("est_title")
    .setParent(gEst)
    .setText("Estimates")
    .setPosition(0, 10)
    .setFont(createFont("Arial", 13))
    .setColorValue(color(220));

  cp5.addTextlabel("est_bits").setParent(gEst).setText("Bits:").setPosition(0, 34).setFont(createFont("Arial", 12)).setColorValue(color(200));
  cp5.addTextlabel("est_states").setParent(gEst).setText("Total states:").setPosition(0, 54).setFont(createFont("Arial", 12)).setColorValue(color(200));
  cp5.addTextlabel("est_size").setParent(gEst).setText("succ.bin size:").setPosition(0, 74).setFont(createFont("Arial", 12)).setColorValue(color(200));
  cp5.addTextlabel("est_note").setParent(gEst).setText("").setPosition(0, 104).setFont(createFont("Arial", 11)).setColorValue(color(150));

  y += 150;

  // Status
  Group gStatus = cp5.addGroup("status")
    .setPosition(xL, y)
    .setWidth(LEFT_W)
    .setBackgroundHeight(height - y - PAD)
    .setBackgroundColor(color(0, 0))
    .disableCollapse();

  cp5.addTextlabel("st_title")
    .setParent(gStatus)
    .setText("Status")
    .setPosition(0, 10)
    .setFont(createFont("Arial", 13))
    .setColorValue(color(220));

  int sy = 34;
  addStatusLine(gStatus, "st_phase",   "Phase:", sy); sy += 18;
  addStatusLine(gStatus, "st_runfolder","Run folder:", sy); sy += 18;
  addStatusLine(gStatus, "st_running", "Running:", sy); sy += 18;
  addStatusLine(gStatus, "st_progress","Progress:", sy); sy += 18;
  addStatusLine(gStatus, "st_elapsed", "Elapsed:", sy); sy += 18;
  addStatusLine(gStatus, "st_speed",   "Speed:", sy); sy += 18;
  addStatusLine(gStatus, "st_eta",     "ETA:", sy); sy += 18;
  addStatusLine(gStatus, "st_terminal","Terminal states (fixed points):", sy); sy += 18;
  addStatusLine(gStatus, "st_cycles",  "Cycles found:", sy); sy += 18;
  addStatusLine(gStatus, "st_error",   "Error:", sy); sy += 18;
  addStatusLine(gStatus, "st_done",    "", sy); sy += 18;

  // Right side title label (visual only)
  int xR = PAD*2 + LEFT_W;
  cp5.addTextlabel("adv_title")
    .setText("Advanced Viz")
    .setPosition(xR, yT + 30)
    .setFont(createFont("Arial", 16))
    .setColorValue(color(230));
}

void addStatusLine(Group parent, String id, String prefix, int y) {
  cp5.addTextlabel(id)
    .setParent(parent)
    .setText(prefix)
    .setPosition(0, y)
    .setFont(createFont("Arial", 12))
    .setColorValue(color(200));
}

void drawPanels() {
  noStroke();
  fill(24);

  // left blocks
  rect(PAD - 6, PAD + 30 - 6, LEFT_W + 12, 178 + 12, 10);
  rect(PAD - 6, PAD + 30 + 188 - 6, LEFT_W + 12, 140 + 12, 10);
  rect(PAD - 6, PAD + 30 + 188 + 150 - 6, LEFT_W + 12, height - (PAD + 30 + 188 + 150) + 6, 10);

  // right block
  int xR = PAD*2 + LEFT_W;
  rect(xR - 6, PAD + 30 - 6, RIGHT_W + 12, height - (PAD + 30) + 6, 10);
}

// ---------- ControlP5 events ----------
void controlEvent(ControlEvent e) {
  if (uiUpdating) return;

  String name = e.getName();
  if (name.equals("W") || name.equals("H")) {
    int w = constrain(round(cp5.get(Numberbox.class, "W").getValue()), MIN_W, MAX_W);
    int h = constrain(round(cp5.get(Numberbox.class, "H").getValue()), MIN_H, MAX_H);

    Numberbox nbW = cp5.get(Numberbox.class, "W");
    Numberbox nbH = cp5.get(Numberbox.class, "H");

    uiUpdating = true;
    if ((int)nbW.getValue() != w) nbW.setValue(w);
    if ((int)nbH.getValue() != h) nbH.setValue(h);
    uiUpdating = false;

    refreshEstimates();
  }
}

public void RUN() {
  if (worker != null && worker.running) return;

  int w = constrain(round(cp5.get(Numberbox.class, "W").getValue()), MIN_W, MAX_W);
  int h = constrain(round(cp5.get(Numberbox.class, "H").getValue()), MIN_H, MAX_H);

  worker = new RunWorker(w, h);
  worker.start();
}

public void STOP() {
  if (worker != null) worker.requestStop();
}

public void OPEN_EXPLORER() {
  openExplorerAndWire();
}

void openExplorerAndWire() {
  if (explorer == null) explorer = new TreeExplorerWindow(this);
  wireExplorerToWorker();
}

void wireExplorerToWorker() {
  if (explorer == null) return;
  if (worker == null) return;
  if (worker.runFolder == null) return;

  // only wire if files should exist (after pred index built)
  if (worker.succFile == null) return;

  explorer.setRun(worker.runFolder, worker.w, worker.h, worker.totalStates);
  explorer.setTopLists(worker.topFunnels, worker.topBasins);

  int s = (int)cp5.get(Numberbox.class, GO_STATE_ID).getValue();
  explorer.setSelected(s);
}

// ---------- Estimates / Status ----------
void refreshEstimates() {
  int w = constrain(round(cp5.get(Numberbox.class, "W").getValue()), MIN_W, MAX_W);
  int h = constrain(round(cp5.get(Numberbox.class, "H").getValue()), MIN_H, MAX_H);
  int bits = w*h;

  long totalStates = 1L << bits;
  long succBytes = totalStates * 4L;

  cp5.get(Textlabel.class, "est_bits").setText("Bits: " + bits);
  cp5.get(Textlabel.class, "est_states").setText("Total states: 2^" + bits + " = " + fmtLong(totalStates));
  cp5.get(Textlabel.class, "est_size").setText("succ.bin size: " + fmtBytes(succBytes) + " (4 bytes/state)");

  String note = "";
  if (bits == 25) note = "5x5 writes ~128 MiB (+pred index). Analysis needs more RAM (recommend 1 GB).";
  cp5.get(Textlabel.class, "est_note").setText(note);
}

void refreshStatus() {
  boolean running = (worker != null && worker.running);

  // lock dims while running
  cp5.get(Numberbox.class, "W").setLock(running);
  cp5.get(Numberbox.class, "H").setLock(running);

  if (worker == null) {
    cp5.get(Textlabel.class, "st_phase").setText("Phase: idle");
    cp5.get(Textlabel.class, "st_runfolder").setText("Run folder: (none)");
    cp5.get(Textlabel.class, "st_running").setText("Running: false");
    cp5.get(Textlabel.class, "st_progress").setText("Progress: 0 / 0");
    cp5.get(Textlabel.class, "st_elapsed").setText("Elapsed: 0s");
    cp5.get(Textlabel.class, "st_speed").setText("Speed: ...");
    cp5.get(Textlabel.class, "st_eta").setText("ETA: ...");
    cp5.get(Textlabel.class, "st_terminal").setText("Terminal states (fixed points): 0");
    cp5.get(Textlabel.class, "st_cycles").setText("Cycles found: 0");
    cp5.get(Textlabel.class, "st_error").setText("Error:");
    cp5.get(Textlabel.class, "st_done").setText("");
    return;
  }

  cp5.get(Textlabel.class, "st_phase").setText("Phase: " + worker.phaseLabel);
  cp5.get(Textlabel.class, "st_runfolder").setText("Run folder: " + worker.runFolderName);
  cp5.get(Textlabel.class, "st_running").setText("Running: " + worker.running);

  long done = worker.done;
  long total = worker.totalStates;

  double elapsedMs = worker.elapsedMsFrozen();
  double speed = (elapsedMs > 0 && done > 0) ? (done * 1000.0) / elapsedMs : 0.0;
  double pct = (total > 0) ? (100.0 * (done / (double)total)) : 0.0;

  cp5.get(Textlabel.class, "st_progress").setText("Progress: " + fmtLong(done) + " / " + fmtLong(total) + " (" + nf((float)pct, 0, 3) + "%)");
  cp5.get(Textlabel.class, "st_elapsed").setText("Elapsed: " + fmtTime((long)elapsedMs));

  if (speed > 0) {
    cp5.get(Textlabel.class, "st_speed").setText("Speed: " + nf((float)speed, 0, 2) + " states/sec");
    long remaining = (total > done) ? (total - done) : 0L;
    double denom = (speed > 1e-9) ? speed : 1e-9;
    long etaMs = (long)((remaining / denom) * 1000.0);
    cp5.get(Textlabel.class, "st_eta").setText("ETA: " + fmtTime(etaMs));
  } else {
    cp5.get(Textlabel.class, "st_speed").setText("Speed: ...");
    cp5.get(Textlabel.class, "st_eta").setText("ETA: ...");
  }

  cp5.get(Textlabel.class, "st_terminal").setText("Terminal states (fixed points): " + fmtLong(worker.terminalCount));
  cp5.get(Textlabel.class, "st_cycles").setText("Cycles found: " + fmtLong(worker.cyclesFound));

  if (worker.lastError != null) cp5.get(Textlabel.class, "st_error").setText("Error: " + worker.lastError);
  else cp5.get(Textlabel.class, "st_error").setText("Error:");

  if (!worker.running && worker.finishedOk && worker.lastError == null) {
    cp5.get(Textlabel.class, "st_done").setText("Done. succ.bin + pred*.bin + meta.json written.");
    cp5.get(Textlabel.class, "st_done").setColorValue(color(140, 255, 140));
  } else if (!worker.running && worker.stopRequested) {
    cp5.get(Textlabel.class, "st_done").setText("Stopped early.");
    cp5.get(Textlabel.class, "st_done").setColorValue(color(255, 200, 120));
  } else {
    cp5.get(Textlabel.class, "st_done").setText("");
  }
}

// ---------- Advanced Viz Rendering ----------
void drawAdvancedViz() {
  int xR = PAD*2 + LEFT_W;
  int yR = PAD + 60; // under adv title
  int wR = RIGHT_W;
  int hR = height - yR - PAD;

  // split into 2x2 charts
  int gap = 12;
  int boxW = (wR - gap*3) / 2;
  int boxH = (hR - gap*3) / 2;

  int x1 = xR + gap;
  int y1 = yR + gap;
  int x2 = x1 + boxW + gap;
  int y2 = y1 + boxH + gap;

  StatsSnapshot s = (worker != null) ? worker.snapshot() : null;

  chartBox(x1, y1, boxW, boxH, "Loop length histogram", s == null ? null : s.loopHist, 64, "cycle length");
  chartBox(x2, y1, boxW, boxH, "Branch length histogram (distance to cycle)", s == null ? null : s.branchHist, 128, "distance");

  topListBox(x1, y2, boxW, boxH, "Largest basins (top 10)", s == null ? null : s.topBasins);
  topListBox(x2, y2, boxW, boxH, "Biggest funnels (top 10 indegree)", s == null ? null : s.topFunnels);
}

void chartBox(int x, int y, int w, int h, String title, long[] hist, int maxBinsShown, String binName) {
  stroke(70);
  fill(18);
  rect(x, y, w, h, 10);
  noStroke();
  fill(200);
  textFont(createFont("Arial", 12));
  text(title, x + 10, y + 18);

  if (hist == null) {
    fill(120);
    textFont(createFont("Arial", 11));
    text("waiting for analysis…", x + 10, y + 40);
    return;
  }

  long maxV = 1;
  int bins = min(hist.length, maxBinsShown);
  for (int i = 1; i < bins; i++) {
    if (hist[i] > maxV) maxV = hist[i];
  }

  int plotX = x + 10;
  int plotY = y + 30;
  int plotW = w - 20;
  int plotH = h - 46;

  stroke(90);
  noFill();
  rect(plotX, plotY, plotW, plotH);

  int hoveredBin = -1;
  float barW = max(1, plotW / (float)(bins-1));

  noStroke();
  for (int i = 1; i < bins; i++) {
    float bx0 = plotX + (i-1) * (plotW / (float)(bins-1));
    float v = hist[i] / (float)maxV;
    float bh = v * plotH;
    float rx = bx0;
    float ry = plotY + plotH - bh;

    // hover detection (within chart area + x-range of bar)
    if (mouseX >= rx && mouseX <= rx + barW && mouseY >= plotY && mouseY <= plotY + plotH) {
      hoveredBin = i;
      fill(255, 255, 255, 30);
      rect(rx, plotY, barW, plotH);
    }

    fill(140, 180, 255, 180);
    rect(rx, ry, barW, bh);
  }

  // tooltip
  if (hoveredBin != -1) {
    String tip = binName + ": " + hoveredBin;
    textFont(createFont("Arial", 11));
    int tw = (int)textWidth(tip) + 14;
    int th = 20;

    int tx = constrain(mouseX + 12, x + 8, x + w - tw - 8);
    int ty = constrain(mouseY - th - 8, y + 26, y + h - th - 8);

    stroke(80);
    fill(20);
    rect(tx, ty, tw, th, 6);
    noStroke();
    fill(230);
    text(tip, tx + 7, ty + 14);
  }

  fill(140);
  textFont(createFont("Arial", 10));
  text("bins: 1.." + (bins-1) + (hist.length > bins ? " (+overflow bucket)" : ""), x + 10, y + h - 10);
}

void topListBox(int x, int y, int w, int h, String title, TopEntry[] entries) {
  stroke(70);
  fill(18);
  rect(x, y, w, h, 10);
  noStroke();
  fill(200);
  textFont(createFont("Arial", 12));
  text(title, x + 10, y + 18);

  if (entries == null) {
    fill(120);
    textFont(createFont("Arial", 11));
    text("waiting for analysis…", x + 10, y + 40);
    return;
  }

  int yy = y + 40;
  textFont(createFont("Arial", 11));
  fill(190);

  for (int i = 0; i < entries.length; i++) {
    if (entries[i] == null) continue;
    String line = (i+1) + ". " + entries[i].label + "  |  " + fmtLong(entries[i].value);
    text(line, x + 10, yy);
    yy += 16;
    if (yy > y + h - 12) break;
  }
}

// ---------- Worker + analysis ----------
class RunWorker extends Thread {
  final int w, h, bits;
  final long boardMask;
  final long totalStates;

  final long notLeftMask, notRightMask;

  volatile boolean running = false;
  volatile boolean stopRequested = false;
  volatile boolean finishedOk = false;

  volatile long done = 0;
  volatile long terminalCount = 0;
  volatile long cyclesFound = 0;

  volatile String lastError = null;
  volatile String phaseLabel = "idle";

  long startMs = 0;
  long endMs = -1;

  String runFolderName = "(pending)";
  File runFolder;
  File succFile;
  File predOffsetsFile;
  File predListsFile;
  File metaFile;

  // analysis data
  int[] indegree;
  long[] loopHist;
  long[] branchHist;
  TopEntry[] topBasins;
  TopEntry[] topFunnels;

  // used by main draw() to avoid re-wiring explorer multiple times
  volatile boolean explorerWired = false;

  RunWorker(int w, int h) {
    this.w = w;
    this.h = h;
    this.bits = w*h;
    this.boardMask = (1L << bits) - 1L;
    this.totalStates = (1L << bits);

    long leftColMask = 0L, rightColMask = 0L;
    for (int row = 0; row < h; row++) {
      leftColMask  |= (1L << (row*w));
      rightColMask |= (1L << (row*w + (w-1)));
    }
    notLeftMask  = (~leftColMask) & boardMask;
    notRightMask = (~rightColMask) & boardMask;
  }

  void requestStop() { stopRequested = true; }

  long elapsedMsFrozen() {
    if (startMs == 0) return 0;
    if (endMs >= 0) return endMs - startMs;
    return millis() - startMs;
  }

  public void run() {
    running = true;
    finishedOk = false;
    stopRequested = false;
    lastError = null;
    explorerWired = false;

    done = 0;
    terminalCount = 0;
    cyclesFound = 0;

    phaseLabel = "init";
    startMs = millis();
    endMs = -1;

    try {
      runFolder = createRunFolder(w, h);
      runFolderName = runFolder.getName();

      succFile = new File(runFolder, "succ.bin");
      predOffsetsFile = new File(runFolder, "predOffsets.bin");
      predListsFile   = new File(runFolder, "predLists.bin");
      metaFile = new File(runFolder, "meta.json");

      indegree = new int[(int)totalStates];

      phaseLabel = "generate succ.bin";
      writeSuccessorsBinaryAndIndegree(succFile);

      if (!stopRequested) {
        phaseLabel = "build predecessor index";
        buildPredIndexFromSuccAndIndegree(succFile, predOffsetsFile, predListsFile);
      }

      if (!stopRequested) {
        phaseLabel = "analyze graph";
        analyzeGraphWithMMap(succFile);
      }

      writeMeta(metaFile);

      finishedOk = !stopRequested;
      phaseLabel = stopRequested ? "stopped" : "done";

    } catch (Throwable t) {
      lastError = t.getClass().getSimpleName() + ": " + t.getMessage();
      t.printStackTrace();
      phaseLabel = "error";
    } finally {
      endMs = millis();
      running = false;
    }
  }

  File createRunFolder(int w, int h) throws IOException {
    File dataDir = new File(dataPath(""));
    if (!dataDir.exists()) dataDir.mkdirs();
    String base = w + "x" + h + "_";
    String suffix = nextSuffix(dataDir, base);
    File folder = new File(dataDir, base + suffix);
    if (!folder.mkdirs()) throw new IOException("Failed to create folder: " + folder.getAbsolutePath());
    return folder;
  }

  String nextSuffix(File dataDir, String base) {
    HashSet<String> used = new HashSet<String>();
    File[] list = dataDir.listFiles();
    if (list != null) for (File f : list) if (f.isDirectory()) {
      String name = f.getName();
      if (name.startsWith(base)) used.add(name.substring(base.length()));
    }
    for (int len = 1; len <= 2; len++) {
      int total = (int)pow(26, len);
      for (int i = 0; i < total; i++) {
        String s = alphaSuffix(i, len);
        if (!used.contains(s)) return s;
      }
    }
    return "t" + year() + nf(month(), 2) + nf(day(), 2) + "_" + nf(hour(), 2) + nf(minute(), 2) + nf(second(), 2);
  }

  String alphaSuffix(int idx, int len) {
    char[] out = new char[len];
    for (int p = len - 1; p >= 0; p--) {
      out[p] = (char)('a' + (idx % 26));
      idx /= 26;
    }
    return new String(out);
  }

  void writeSuccessorsBinaryAndIndegree(File file) throws IOException {
    FileOutputStream fos = null;
    FileChannel ch = null;
    try {
      fos = new FileOutputStream(file);
      ch = fos.getChannel();

      final int BUF_BYTES = 1 << 20;
      ByteBuffer buf = ByteBuffer.allocateDirect(BUF_BYTES);
      buf.order(ByteOrder.BIG_ENDIAN);

      long state = 0;
      while (state < totalStates) {
        if (stopRequested) break;

        buf.clear();
        int intsToWrite = min(BUF_BYTES / 4, (int)min((long)(BUF_BYTES / 4), totalStates - state));
        for (int i = 0; i < intsToWrite; i++) {
          int s = (int)(state + i);
          int nxt = nextState(s);
          buf.putInt(nxt);

          indegree[nxt]++;

          if (nxt == s) terminalCount++;
        }
        buf.flip();
        while (buf.hasRemaining()) ch.write(buf);

        state += intsToWrite;
        done = state;
      }
    } finally {
      if (ch != null) ch.close();
      if (fos != null) fos.close();
    }
  }

  void buildPredIndexFromSuccAndIndegree(File succFile, File predOffsetsFile, File predListsFile) throws IOException {
    int N = (int)totalStates;

    int[] offsets = new int[N + 1];

    long sum = 0;
    for (int i = 0; i < N; i++) {
      offsets[i] = (int)sum;
      sum += (long)indegree[i];
      if (sum > Integer.MAX_VALUE) throw new IOException("predLists too large for int indexing (MVP expects <=5x5).");
      if ((i & 0xFFFFF) == 0) done = i;
      if (stopRequested) return;
    }
    offsets[N] = (int)sum;

    // In a functional graph, total edges == N
    if (offsets[N] != N) {
      throw new IOException("edge count mismatch: predEdges=" + offsets[N] + " vs N=" + N);
    }

    writeIntArrayBE(predOffsetsFile, offsets);

    int[] cursor = Arrays.copyOf(offsets, offsets.length);

    RandomAccessFile rafSucc = new RandomAccessFile(succFile, "r");
    FileChannel chSucc = rafSucc.getChannel();
    MappedByteBuffer mbSucc = chSucc.map(FileChannel.MapMode.READ_ONLY, 0, (long)N * 4L);
    mbSucc.order(ByteOrder.BIG_ENDIAN);
    IntBuffer succBuf = mbSucc.asIntBuffer();

    RandomAccessFile rafPred = new RandomAccessFile(predListsFile, "rw");
    rafPred.setLength((long)N * 4L);
    FileChannel chPred = rafPred.getChannel();
    MappedByteBuffer mbPred = chPred.map(FileChannel.MapMode.READ_WRITE, 0, (long)N * 4L);
    mbPred.order(ByteOrder.BIG_ENDIAN);
    IntBuffer predBuf = mbPred.asIntBuffer();

    for (int p = 0; p < N; p++) {
      if (stopRequested) break;
      int t = succBuf.get(p);
      int idx = cursor[t]++;
      predBuf.put(idx, p);
      if ((p & 0xFFFFF) == 0) done = p;
    }

    chPred.force(true);

    chSucc.close();
    rafSucc.close();
    chPred.close();
    rafPred.close();
  }

  void writeIntArrayBE(File f, int[] arr) throws IOException {
    FileOutputStream fos = new FileOutputStream(f);
    FileChannel ch = fos.getChannel();
    ByteBuffer buf = ByteBuffer.allocateDirect(1 << 20);
    buf.order(ByteOrder.BIG_ENDIAN);

    int i = 0;
    while (i < arr.length) {
      buf.clear();
      int n = min(buf.capacity() / 4, arr.length - i);
      for (int k = 0; k < n; k++) buf.putInt(arr[i++]);
      buf.flip();
      while (buf.hasRemaining()) ch.write(buf);
    }
    ch.close();
    fos.close();
  }

  int succAt(IntBuffer ib, int idx) { return ib.get(idx); }

  void analyzeGraphWithMMap(File succFile) throws IOException {
    int LOOP_MAX = 256;
    int BRANCH_MAX = 512;

    loopHist = new long[LOOP_MAX+1];
    branchHist = new long[BRANCH_MAX+1];

    topFunnels = new TopEntry[10];
    topBasins = new TopEntry[10];

    byte[] visitColor = new byte[(int)totalStates];
    int[] dist = new int[(int)totalStates];

    RandomAccessFile raf = new RandomAccessFile(succFile, "r");
    FileChannel fc = raf.getChannel();
    MappedByteBuffer mbb = fc.map(FileChannel.MapMode.READ_ONLY, 0, totalStates * 4L);
    mbb.order(ByteOrder.BIG_ENDIAN);
    IntBuffer ib = mbb.asIntBuffer();

    phaseLabel = "analyze: top funnels";
    computeTopFunnels();

    phaseLabel = "analyze: cycles + branches + basins";

    for (int start = 0; start < (int)totalStates; start++) {
      if (stopRequested) break;
      if (visitColor[start] != 0) continue;

      IntList path = new IntList(256);

      int v = start;
      while (true) {
        if (stopRequested) break;

        byte c = visitColor[v];
        if (c == 0) {
          visitColor[v] = 1;
          path.add(v);
          v = succAt(ib, v);
          continue;
        }

        if (c == 1) {
          int idxInPath = path.lastIndexOf(v);
          if (idxInPath < 0) idxInPath = 0;

          int cycleLen = path.size() - idxInPath;

          cyclesFound++;

          int cycBin = (cycleLen >= LOOP_MAX) ? LOOP_MAX : cycleLen;
          loopHist[cycBin]++;

          long componentSize = path.size();

          for (int i = idxInPath; i < path.size(); i++) {
            int node = path.get(i);
            dist[node] = 0;
            visitColor[node] = 2;
          }

          for (int i = idxInPath - 1; i >= 0; i--) {
            int node = path.get(i);
            int nxt = succAt(ib, node);
            int d = dist[nxt] + 1;
            dist[node] = d;
            visitColor[node] = 2;

            int b = (d >= BRANCH_MAX) ? BRANCH_MAX : d;
            branchHist[b]++;
          }

          for (int i = idxInPath; i < path.size(); i++) branchHist[0]++;

          int rep = path.get(idxInPath);
          for (int i = idxInPath+1; i < path.size(); i++) rep = min(rep, path.get(i));

          String label = (cycleLen == 1) ? ("fixed@" + rep) : ("cycle" + cycleLen + "@"+rep);
          topInsert(topBasins, new TopEntry(label, componentSize));

          break;
        }

        if (c == 2) {
          for (int i = path.size() - 1; i >= 0; i--) {
            int node = path.get(i);
            int nxt = succAt(ib, node);
            int d = dist[nxt] + 1;
            dist[node] = d;
            visitColor[node] = 2;

            int b = (d >= BRANCH_MAX) ? BRANCH_MAX : d;
            branchHist[b]++;
          }
          break;
        }
      }

      if ((start & 0xFFFF) == 0) done = start;
    }

    fc.close();
    raf.close();

    done = totalStates;
  }

  void computeTopFunnels() {
    for (int i = 0; i < indegree.length; i++) {
      int d = indegree[i];
      if (d <= 0) continue;
      topInsert(topFunnels, new TopEntry("state@" + i, d));
      if (stopRequested) break;
      if ((i & 0xFFFFFF) == 0) done = i;
    }
  }

  void writeMeta(File file) throws IOException {
    long elapsed = elapsedMsFrozen();
    StringBuilder sb = new StringBuilder();
    sb.append("{\n");
    sb.append("  \"w\": ").append(w).append(",\n");
    sb.append("  \"h\": ").append(h).append(",\n");
    sb.append("  \"bits\": ").append(bits).append(",\n");
    sb.append("  \"bounded\": true,\n");
    sb.append("  \"totalStates\": ").append(totalStates).append(",\n");
    sb.append("  \"succFormat\": \"int32-big-endian\",\n");
    sb.append("  \"succBytes\": ").append(totalStates * 4L).append(",\n");
    sb.append("  \"predOffsetsFormat\": \"int32-big-endian\",\n");
    sb.append("  \"predListsFormat\": \"int32-big-endian\",\n");
    sb.append("  \"terminalCount\": ").append(terminalCount).append(",\n");
    sb.append("  \"cyclesFound\": ").append(cyclesFound).append(",\n");
    sb.append("  \"completedStates\": ").append(done).append(",\n");
    sb.append("  \"stoppedEarly\": ").append(stopRequested).append(",\n");
    sb.append("  \"elapsedMs\": ").append(elapsed).append("\n");
    sb.append("}\n");
    saveStrings(file.getAbsolutePath(), new String[] { sb.toString() });
  }

  // Fast Life step (bit-parallel)
  int nextState(int state) {
    long x = ((long)state) & boardMask;

    long n  = (x << w) & boardMask;
    long s  = (x >> w);

    long wB = ((x & notRightMask) << 1) & boardMask;
    long eB = ((x & notLeftMask)  >> 1);

    long nw = ((x & notRightMask) << (w + 1)) & boardMask;
    long ne = ((x & notLeftMask)  << (w - 1)) & boardMask;
    long sw = ((x & notRightMask) >> (w - 1));
    long se = ((x & notLeftMask)  >> (w + 1));

    long s0 = n  ^ s;   long c0 = n  & s;
    long s1 = eB ^ wB;  long c1 = eB & wB;
    long s2 = ne ^ nw;  long c2 = ne & nw;
    long s3 = se ^ sw;  long c3 = se & sw;

    long[] t = add2bit(s0, c0, s1, c1);
    long[] u = add2bit(s2, c2, s3, c3);
    long[] v = add3bit(t[0], t[1], t[2], u[0], u[1], u[2]);

    long v0 = v[0], v1 = v[1], v2 = v[2], v3 = v[3];

    long nv0 = (~v0) & boardMask;
    long nv2 = (~v2) & boardMask;
    long nv3 = (~v3) & boardMask;

    long eq2 = nv0 & v1 & nv2 & nv3;
    long eq3 = v0  & v1 & nv2 & nv3;

    long next = (eq3 | (x & eq2)) & boardMask;
    return (int)next;
  }

  long[] add2bit(long a0, long a1, long b0, long b1) {
    long bit0 = a0 ^ b0;
    long c0   = a0 & b0;
    long bit1 = a1 ^ b1 ^ c0;
    long bit2 = maj(a1, b1, c0);
    return new long[] { bit0, bit1, bit2 };
  }

  long[] add3bit(long a0, long a1, long a2, long b0, long b1, long b2) {
    long bit0 = a0 ^ b0;
    long carry = a0 & b0;

    long bit1 = a1 ^ b1 ^ carry;
    carry = maj(a1, b1, carry);

    long bit2 = a2 ^ b2 ^ carry;
    carry = maj(a2, b2, carry);

    long bit3 = carry;
    return new long[] { bit0, bit1, bit2, bit3 };
  }

  long maj(long x, long y, long z) {
    return (x & y) | (x & z) | (y & z);
  }

  StatsSnapshot snapshot() {
    return new StatsSnapshot(loopHist, branchHist, topBasins, topFunnels);
  }
}

// ---------- small helpers for stats ----------
class StatsSnapshot {
  long[] loopHist;
  long[] branchHist;
  TopEntry[] topBasins;
  TopEntry[] topFunnels;
  StatsSnapshot(long[] a, long[] b, TopEntry[] c, TopEntry[] d) {
    loopHist = a; branchHist = b; topBasins = c; topFunnels = d;
  }
}

class TopEntry {
  String label;
  long value;
  TopEntry(String label, long value) { this.label = label; this.value = value; }
}

// keep array sorted desc
void topInsert(TopEntry[] arr, TopEntry e) {
  int n = arr.length;
  int pos = -1;
  for (int i = 0; i < n; i++) {
    if (arr[i] == null || e.value > arr[i].value) { pos = i; break; }
  }
  if (pos < 0) return;
  for (int j = n - 1; j > pos; j--) arr[j] = arr[j - 1];
  arr[pos] = e;
}

// Simple int list with lastIndexOf
class IntList {
  int[] a;
  int sz;
  IntList(int cap) { a = new int[cap]; sz = 0; }
  void add(int v) {
    if (sz >= a.length) a = Arrays.copyOf(a, a.length * 2);
    a[sz++] = v;
  }
  int size() { return sz; }
  int get(int i) { return a[i]; }
  int lastIndexOf(int v) {
    for (int i = sz - 1; i >= 0; i--) if (a[i] == v) return i;
    return -1;
  }
}

// ---------- formatting ----------
String fmtLong(long n) {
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

String fmtBytes(long b) {
  double x = (double)b;
  String[] units = { "B", "KiB", "MiB", "GiB" };
  int u = 0;
  while (x >= 1024.0 && u < units.length - 1) { x /= 1024.0; u++; }
  return nf((float)x, 0, 2) + " " + units[u];
}

String fmtTime(long ms) {
  if (ms < 0) ms = 0;
  long s = ms / 1000;
  long m = s / 60; s %= 60;
  long h = m / 60; m %= 60;
  int si = (int)s;
  int mi = (int)m;
  if (h > 0) return h + "h " + nf(mi, 2) + "m " + nf(si, 2) + "s";
  if (m > 0) return mi + "m " + nf(si, 2) + "s";
  return si + "s";
}
