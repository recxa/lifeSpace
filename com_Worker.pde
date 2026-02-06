// ============================================================================
// ComputeWorker — Background Computation Thread
// ============================================================================
// Handles heavy lifting in a separate thread:
// - Generates successor map (succ.bin)
// - Builds predecessor index (predOffsets.bin, predLists.bin)
// - Runs graph analysis
//
// Exposes volatile progress fields for UI to read.
// ============================================================================

static class ComputeWorker extends Thread {

  // ─────────────────────────────────────────────────────────────────────────
  // CONFIGURATION
  // ─────────────────────────────────────────────────────────────────────────
  final LifeEngine engine;
  final String dataBasePath;

  // ─────────────────────────────────────────────────────────────────────────
  // STATE (volatile for thread-safe UI reads)
  // ─────────────────────────────────────────────────────────────────────────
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

  // ─────────────────────────────────────────────────────────────────────────
  // OUTPUT FILES
  // ─────────────────────────────────────────────────────────────────────────
  String runFolderName = "(pending)";
  File runFolder;
  File succFile;
  File predOffsetsFile;
  File predListsFile;
  File metaFile;

  // ─────────────────────────────────────────────────────────────────────────
  // ANALYSIS RESULTS
  // ─────────────────────────────────────────────────────────────────────────
  int[] indegree;
  long[] loopHist;
  long[] branchHist;
  TopEntry[] topBasins;    // fixed points only, by basin size
  TopEntry[] topCycles;    // cycles only, by basin size
  TopEntry[] topLongest;   // cycles only, by cycle length
  TopEntry[] topBranches;  // states by branch depth (distance to cycle)
  TopEntry[] topFunnels;

  // ─────────────────────────────────────────────────────────────────────────
  // CONSTRUCTOR
  // ─────────────────────────────────────────────────────────────────────────

  ComputeWorker(LifeEngine engine, String dataBasePath) {
    this.engine = engine;
    this.dataBasePath = dataBasePath;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // PUBLIC API
  // ─────────────────────────────────────────────────────────────────────────

  void requestStop() {
    stopRequested = true;
  }

  boolean isRunning() {
    return running;
  }

  long elapsedMs() {
    if (startMs == 0) return 0;
    if (endMs >= 0) return endMs - startMs;
    return System.currentTimeMillis() - startMs;
  }

  /**
   * Get a snapshot of current stats for UI display.
   */
  StatsSnapshot snapshot() {
    return new StatsSnapshot(loopHist, branchHist, topBasins, topCycles, topFunnels);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // THREAD ENTRY
  // ─────────────────────────────────────────────────────────────────────────

  public void run() {
    running = true;
    finishedOk = false;
    stopRequested = false;
    lastError = null;

    done = 0;
    terminalCount = 0;
    cyclesFound = 0;

    phaseLabel = "init";
    startMs = System.currentTimeMillis();
    endMs = -1;

    try {
      // Create run folder
      runFolder = createRunFolder();
      runFolderName = runFolder.getName();

      succFile = new File(runFolder, "succ.bin");
      predOffsetsFile = new File(runFolder, "predOffsets.bin");
      predListsFile = new File(runFolder, "predLists.bin");
      metaFile = new File(runFolder, "meta.json");

      // Allocate indegree array
      indegree = new int[(int) engine.totalStates];

      // Phase 1: Generate successor map
      phaseLabel = "generating succ.bin";
      writeSuccessors();

      // Phase 2: Build predecessor index
      if (!stopRequested) {
        phaseLabel = "building predecessor index";
        buildPredecessorIndex();
      }

      // Phase 3: Graph analysis
      if (!stopRequested) {
        phaseLabel = "analyzing graph";
        GraphAnalyzer.analyze(this);
      }

      // Write metadata
      writeMeta();

      finishedOk = !stopRequested;
      phaseLabel = stopRequested ? "stopped" : "done";

    } catch (Throwable t) {
      lastError = t.getClass().getSimpleName() + ": " + t.getMessage();
      t.printStackTrace();
      phaseLabel = "error";
    } finally {
      endMs = System.currentTimeMillis();
      running = false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // PHASE 1: SUCCESSOR MAP
  // ─────────────────────────────────────────────────────────────────────────

  void writeSuccessors() throws IOException {
    FileOutputStream fos = new FileOutputStream(succFile);
    FileChannel ch = fos.getChannel();

    final int BUF_BYTES = 1 << 20;  // 1 MiB
    ByteBuffer buf = ByteBuffer.allocateDirect(BUF_BYTES);
    buf.order(ByteOrder.BIG_ENDIAN);

    long state = 0;
    long total = engine.totalStates;

    while (state < total) {
      if (stopRequested) break;

      buf.clear();
      int count = (int) Math.min(BUF_BYTES / 4, total - state);

      for (int i = 0; i < count; i++) {
        int s = (int) (state + i);
        int next = engine.nextState(s);
        buf.putInt(next);

        indegree[next]++;
        if (next == s) terminalCount++;
      }

      buf.flip();
      while (buf.hasRemaining()) ch.write(buf);

      state += count;
      done = state;
    }

    ch.close();
    fos.close();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // PHASE 2: PREDECESSOR INDEX
  // ─────────────────────────────────────────────────────────────────────────

  void buildPredecessorIndex() throws IOException {
    int N = (int) engine.totalStates;

    // Build offsets from indegree
    int[] offsets = new int[N + 1];
    long sum = 0;
    for (int i = 0; i < N; i++) {
      offsets[i] = (int) sum;
      sum += indegree[i];
      if ((i & 0xFFFFF) == 0) done = i;
      if (stopRequested) return;
    }
    offsets[N] = (int) sum;

    // Write offsets
    writeIntArrayBE(predOffsetsFile, offsets);

    // Build predecessor lists
    int[] cursor = Arrays.copyOf(offsets, offsets.length);

    RandomAccessFile rafSucc = new RandomAccessFile(succFile, "r");
    MappedByteBuffer mbSucc = rafSucc.getChannel()
        .map(FileChannel.MapMode.READ_ONLY, 0, (long) N * 4L);
    mbSucc.order(ByteOrder.BIG_ENDIAN);
    IntBuffer succBuf = mbSucc.asIntBuffer();

    RandomAccessFile rafPred = new RandomAccessFile(predListsFile, "rw");
    rafPred.setLength((long) N * 4L);
    MappedByteBuffer mbPred = rafPred.getChannel()
        .map(FileChannel.MapMode.READ_WRITE, 0, (long) N * 4L);
    mbPred.order(ByteOrder.BIG_ENDIAN);
    IntBuffer predBuf = mbPred.asIntBuffer();

    for (int p = 0; p < N; p++) {
      if (stopRequested) break;
      int t = succBuf.get(p);
      predBuf.put(cursor[t]++, p);
      if ((p & 0xFFFFF) == 0) done = p;
    }

    rafPred.getChannel().force(true);
    rafSucc.close();
    rafPred.close();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // UTILITIES
  // ─────────────────────────────────────────────────────────────────────────

  File createRunFolder() throws IOException {
    File dataDir = new File(dataBasePath);
    if (!dataDir.exists()) dataDir.mkdirs();

    String base = engine.w + "x" + engine.h + "_";
    String suffix = nextSuffix(dataDir, base);
    File folder = new File(dataDir, base + suffix);

    if (!folder.mkdirs()) {
      throw new IOException("Failed to create folder: " + folder.getAbsolutePath());
    }
    return folder;
  }

  String nextSuffix(File dir, String base) {
    HashSet<String> used = new HashSet<String>();
    File[] list = dir.listFiles();
    if (list != null) {
      for (File f : list) {
        if (f.isDirectory() && f.getName().startsWith(base)) {
          used.add(f.getName().substring(base.length()));
        }
      }
    }

    // Try single letters a-z, then two letters aa-zz
    for (int len = 1; len <= 2; len++) {
      int total = (int) Math.pow(26, len);
      for (int i = 0; i < total; i++) {
        String s = alphaSuffix(i, len);
        if (!used.contains(s)) return s;
      }
    }

    // Fallback to timestamp
    return "t" + System.currentTimeMillis();
  }

  String alphaSuffix(int idx, int len) {
    char[] out = new char[len];
    for (int p = len - 1; p >= 0; p--) {
      out[p] = (char) ('a' + (idx % 26));
      idx /= 26;
    }
    return new String(out);
  }

  void writeIntArrayBE(File f, int[] arr) throws IOException {
    FileOutputStream fos = new FileOutputStream(f);
    FileChannel ch = fos.getChannel();
    ByteBuffer buf = ByteBuffer.allocateDirect(1 << 20);
    buf.order(ByteOrder.BIG_ENDIAN);

    int i = 0;
    while (i < arr.length) {
      buf.clear();
      int n = Math.min(buf.capacity() / 4, arr.length - i);
      for (int k = 0; k < n; k++) buf.putInt(arr[i++]);
      buf.flip();
      while (buf.hasRemaining()) ch.write(buf);
    }

    ch.close();
    fos.close();
  }

  void writeMeta() throws IOException {
    long elapsed = elapsedMs();
    StringBuilder sb = new StringBuilder();
    sb.append("{\n");
    sb.append("  \"w\": ").append(engine.w).append(",\n");
    sb.append("  \"h\": ").append(engine.h).append(",\n");
    sb.append("  \"bits\": ").append(engine.bits).append(",\n");
    sb.append("  \"mode\": \"").append(engine.mode == LifeEngine.MODE_BOUNDED ? "bounded" : "toroidal").append("\",\n");
    sb.append("  \"totalStates\": ").append(engine.totalStates).append(",\n");
    sb.append("  \"format\": \"int32-big-endian\",\n");
    sb.append("  \"terminalCount\": ").append(terminalCount).append(",\n");
    sb.append("  \"cyclesFound\": ").append(cyclesFound).append(",\n");
    sb.append("  \"completedStates\": ").append(done).append(",\n");
    sb.append("  \"stoppedEarly\": ").append(stopRequested).append(",\n");
    sb.append("  \"elapsedMs\": ").append(elapsed).append("\n");
    sb.append("}\n");

    PrintWriter pw = new PrintWriter(metaFile);
    pw.print(sb.toString());
    pw.close();
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// HELPER CLASSES
// ─────────────────────────────────────────────────────────────────────────────

/**
 * Snapshot of analysis stats for thread-safe UI display.
 */
static class StatsSnapshot {
  long[] loopHist;
  long[] branchHist;
  TopEntry[] topBasins;
  TopEntry[] topCycles;
  TopEntry[] topFunnels;

  StatsSnapshot(long[] loop, long[] branch, TopEntry[] basins, TopEntry[] cycles, TopEntry[] funnels) {
    this.loopHist = loop;
    this.branchHist = branch;
    this.topBasins = basins;
    this.topCycles = cycles;
    this.topFunnels = funnels;
  }
}

/**
 * Entry in a top-N list (label + value).
 */
static class TopEntry {
  String label;
  long value;

  TopEntry(String label, long value) {
    this.label = label;
    this.value = value;
  }
}

/**
 * Simple growable int list with lastIndexOf.
 */
static class IntList {
  int[] data;
  int size;

  IntList(int capacity) {
    data = new int[capacity];
    size = 0;
  }

  void add(int v) {
    if (size >= data.length) {
      data = Arrays.copyOf(data, data.length * 2);
    }
    data[size++] = v;
  }

  int size() { return size; }
  int get(int i) { return data[i]; }

  int lastIndexOf(int v) {
    for (int i = size - 1; i >= 0; i--) {
      if (data[i] == v) return i;
    }
    return -1;
  }
}
