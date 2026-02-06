// ============================================================================
// GraphAnalyzer — Graph Analysis Algorithms
// ============================================================================
// Analyzes the successor graph to find:
// - Cycle lengths (loop histogram)
// - Branch depths (distance to nearest cycle)
// - Top basins (largest attracting components)
// - Top funnels (states with highest indegree)
//
// All methods are static. Called by ComputeWorker.
// ============================================================================

static class GraphAnalyzer {

  // ─────────────────────────────────────────────────────────────────────────
  // MAIN ENTRY POINT
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Run full graph analysis on the worker's computed data.
   * Updates worker's analysis result fields.
   */
  static void analyze(ComputeWorker worker) throws IOException {
    LifeEngine engine = worker.engine;
    int N = (int) engine.totalStates;

    // Initialize histograms
    worker.loopHist = new long[Config.LOOP_HIST_MAX + 1];
    worker.branchHist = new long[Config.BRANCH_HIST_MAX + 1];
    worker.topBasins = new TopEntry[Config.TOP_LIST_SIZE];
    worker.topCycles = new TopEntry[Config.TOP_LIST_SIZE];
    worker.topLongest = new TopEntry[Config.TOP_LIST_SIZE];
    worker.topBranches = new TopEntry[Config.TOP_LIST_SIZE];
    worker.topFunnels = new TopEntry[Config.TOP_LIST_SIZE];

    // Compute top funnels from indegree
    worker.phaseLabel = "analyzing: top funnels";
    computeTopFunnels(worker);

    if (worker.stopRequested) return;

    // Traverse graph for cycles and branches
    worker.phaseLabel = "analyzing: cycles + branches";
    traverseGraph(worker);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TOP FUNNELS
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Find states with highest indegree (most predecessors).
   */
  static void computeTopFunnels(ComputeWorker worker) {
    int[] indegree = worker.indegree;

    for (int i = 0; i < indegree.length; i++) {
      if (worker.stopRequested) break;

      int d = indegree[i];
      if (d > 0) {
        topInsert(worker.topFunnels, new TopEntry("state@" + i, d));
      }

      if ((i & 0xFFFFFF) == 0) worker.done = i;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // GRAPH TRAVERSAL
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Traverse the functional graph to find cycles and compute branch depths.
   */
  static void traverseGraph(ComputeWorker worker) throws IOException {
    LifeEngine engine = worker.engine;
    int N = (int) engine.totalStates;

    // Memory-map successor file
    RandomAccessFile raf = new RandomAccessFile(worker.succFile, "r");
    MappedByteBuffer mbb = raf.getChannel()
        .map(FileChannel.MapMode.READ_ONLY, 0, (long) N * 4L);
    mbb.order(ByteOrder.BIG_ENDIAN);
    IntBuffer succBuf = mbb.asIntBuffer();

    // Visitation state: 0=unvisited, 1=visiting, 2=done
    byte[] visited = new byte[N];
    int[] dist = new int[N];

    // Basin tracking: maps each state to its basin representative
    int[] basinId = new int[N];
    java.util.Arrays.fill(basinId, -1);

    // Track basin info: representative -> (cycleLength, count)
    java.util.HashMap<Integer, int[]> basinInfo = new java.util.HashMap<>();

    int LOOP_MAX = Config.LOOP_HIST_MAX;
    int BRANCH_MAX = Config.BRANCH_HIST_MAX;

    // Process each state
    for (int start = 0; start < N; start++) {
      if (worker.stopRequested) break;
      if (visited[start] != 0) continue;

      // Build path from this state
      IntList path = new IntList(256);
      int v = start;

      while (true) {
        if (worker.stopRequested) break;

        byte c = visited[v];

        if (c == 0) {
          // Unvisited: mark visiting and continue
          visited[v] = 1;
          path.add(v);
          v = succBuf.get(v);
          continue;
        }

        if (c == 1) {
          // Found cycle! v is in current path
          int cycleStart = path.lastIndexOf(v);
          if (cycleStart < 0) cycleStart = 0;

          int cycleLen = path.size() - cycleStart;
          worker.cyclesFound++;

          // Histogram cycle length
          int bin = Math.min(cycleLen, LOOP_MAX);
          worker.loopHist[bin]++;

          // Find cycle representative (smallest node in cycle)
          int rep = path.get(cycleStart);
          for (int i = cycleStart + 1; i < path.size(); i++) {
            rep = Math.min(rep, path.get(i));
          }

          // Register this basin
          basinInfo.put(rep, new int[] { cycleLen, 0 });

          // Mark cycle nodes (dist = 0)
          for (int i = cycleStart; i < path.size(); i++) {
            int node = path.get(i);
            dist[node] = 0;
            visited[node] = 2;
            basinId[node] = rep;
            worker.branchHist[0]++;
          }

          // Propagate distances backward and assign basin
          for (int i = cycleStart - 1; i >= 0; i--) {
            int node = path.get(i);
            int next = succBuf.get(node);
            int d = dist[next] + 1;
            dist[node] = d;
            visited[node] = 2;
            basinId[node] = rep;

            int b = Math.min(d, BRANCH_MAX);
            worker.branchHist[b]++;
          }

          break;
        }

        if (c == 2) {
          // Hit already-processed node: get its basin
          int rep = basinId[v];

          // Propagate distances and assign basin
          for (int i = path.size() - 1; i >= 0; i--) {
            int node = path.get(i);
            int next = succBuf.get(node);
            int d = dist[next] + 1;
            dist[node] = d;
            visited[node] = 2;
            basinId[node] = rep;

            int b = Math.min(d, BRANCH_MAX);
            worker.branchHist[b]++;
          }
          break;
        }
      }

      // Update progress periodically
      if ((start & 0xFFFF) == 0) worker.done = start;
    }

    // Count basin sizes
    worker.phaseLabel = "analyzing: counting basins";
    long[] basinCounts = new long[N];
    for (int i = 0; i < N; i++) {
      if (worker.stopRequested) break;
      int rep = basinId[i];
      if (rep >= 0) {
        basinCounts[rep]++;
      }
    }

    // Find longest branches (states with highest distance to cycle)
    worker.phaseLabel = "analyzing: longest branches";
    for (int i = 0; i < N; i++) {
      if (worker.stopRequested) break;
      int d = dist[i];
      if (d > 0) {  // skip cycle nodes (dist=0)
        topInsert(worker.topBranches, new TopEntry("state@" + i, d));
      }
    }

    // Build top basins and top cycles lists with correct sizes
    for (java.util.Map.Entry<Integer, int[]> entry : basinInfo.entrySet()) {
      if (worker.stopRequested) break;
      int rep = entry.getKey();
      int cycleLen = entry.getValue()[0];
      long size = basinCounts[rep];

      if (cycleLen == 1) {
        // Fixed point -> topBasins
        String label = "fixed@" + rep;
        topInsert(worker.topBasins, new TopEntry(label, size));
      } else {
        // Cycle -> topCycles (sorted by basin size)
        String label = "cycle" + cycleLen + "@" + rep;
        topInsert(worker.topCycles, new TopEntry(label, size));
        // Also -> topLongest (sorted by cycle length)
        topInsert(worker.topLongest, new TopEntry(label, cycleLen));
      }
    }

    raf.close();
    worker.done = engine.totalStates;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // UTILITIES
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Insert entry into top-N list, maintaining descending order.
   */
  static void topInsert(TopEntry[] arr, TopEntry e) {
    int n = arr.length;
    int pos = -1;

    for (int i = 0; i < n; i++) {
      if (arr[i] == null || e.value > arr[i].value) {
        pos = i;
        break;
      }
    }

    if (pos < 0) return;

    // Shift elements down
    for (int j = n - 1; j > pos; j--) {
      arr[j] = arr[j - 1];
    }
    arr[pos] = e;
  }
}
