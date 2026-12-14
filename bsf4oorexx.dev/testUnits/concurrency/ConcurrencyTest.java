import javax.script.*;
import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;

/**
 * ConcurrencyTest: several threads, one RexxScriptEngine each, doing the same
 * thing at the same moment, in N separate JVMs (what goes wrong depends on the
 * first load of BSF.CLS in each process, so every run needs a fresh JVM).
 *
 * Usage (scripts/run-concurrency-test.sh does this, and the CI runs it):
 *   java -Djava.library.path=... -cp .:bsf4ooRexx-v850-...-bin.jar ConcurrencyTest [options]
 * Each child JVM gets the same class path and java.library.path.
 *
 * Options (all -Dname=value, all optional):
 *   runs=50          number of JVMs to start, one after another
 *   threads=8        threads in each JVM, one engine each
 *   rounds=1         rounds in each JVM; each round uses new engines unless reuse=true
 *   reuse=false      keep each thread's engine across rounds
 *   gc=false         System.gc() between rounds
 *   warm=false       first create and use one engine on the main thread, so that
 *                    BSF.CLS is loaded once before the threads start
 *   op=compile       compile: compile(script), then eval() it;  eval: eval(script)
 *   script=FILE      a file with the Rexx code (default: "return 42")
 *   verbose=false    print every failure in full (default: one line per failure)
 *
 * It prints, for every JVM, how many evaluations failed, and at the end a
 * table of the failures by kind. Exit code 0 if nothing failed, 1 otherwise.
 */
public class ConcurrencyTest {

    public static void main(String[] args) throws Exception {
        if (System.getProperty("child") != null) { child(); return; }

        int runs = Integer.getInteger("runs", 50);
        String java = Paths.get(System.getProperty("java.home"), "bin", "java").toString();
        List<String> props = new ArrayList<>();
        for (String name : new String[] {"threads", "rounds", "reuse", "gc", "warm", "op", "script", "verbose"})
            if (System.getProperty(name) != null) props.add("-D" + name + "=" + System.getProperty(name));
        System.out.println("ConcurrencyTest " + String.join(" ", props) + "  runs=" + runs
                           + "  java " + System.getProperty("java.version") + "  " + System.getProperty("os.name"));

        int runsWithFailures = 0, failures = 0, total = 0;
        Map<String,Integer> kinds = new TreeMap<>();
        for (int r = 1; r <= runs; r++) {
            List<String> cmd = new ArrayList<>(List.of(java, "-Dchild=1", "-cp", System.getProperty("java.class.path"),
                                                       "-Djava.library.path=" + System.getProperty("java.library.path")));
            cmd.addAll(props);
            cmd.add("ConcurrencyTest");
            Process p = new ProcessBuilder(cmd).redirectErrorStream(true).start();
            int ok = 0, failed = 0;
            boolean summary = false;
            try (BufferedReader in = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String line;
                while ((line = in.readLine()) != null) {
                    if (line.startsWith("SUMMARY ")) {
                        String[] w = line.split(" ");
                        ok = Integer.parseInt(w[1].substring(3)); failed = Integer.parseInt(w[2].substring(7));
                        summary = true;
                    } else if (line.startsWith("KIND ")) {
                        kinds.merge(line.substring(5), 1, Integer::sum);
                    } else if (Boolean.getBoolean("verbose") || line.startsWith("FAILED")) {
                        System.out.println("  [run " + r + "] " + line);
                    }
                }
            }
            p.waitFor();
            if (!summary) { kinds.merge("the JVM ended without a summary (crash?)", 1, Integer::sum); failed = 1; }
            System.out.println("run " + r + ": ok=" + ok + " failed=" + failed);
            if (failed > 0) runsWithFailures++;
            failures += failed; total += ok + failed;
        }
        System.out.println();
        System.out.println("RESULT runs with failures: " + runsWithFailures + "/" + runs
                           + ", failed evaluations: " + failures + "/" + total);
        kinds.forEach((k, n) -> System.out.println(String.format("%6d  %s", n, k)));
        System.exit(failures == 0 ? 0 : 1);
    }

    // ---------------------------------------------------------------- child JVM
    static void child() throws Exception {
        int n = Integer.getInteger("threads", 8);
        int rounds = Integer.getInteger("rounds", 1);
        boolean reuse = Boolean.getBoolean("reuse"), gc = Boolean.getBoolean("gc"),
                warm = Boolean.getBoolean("warm"), verbose = Boolean.getBoolean("verbose");
        String op = System.getProperty("op", "compile");
        String file = System.getProperty("script");
        String script = file == null ? "return 42" : new String(Files.readAllBytes(Paths.get(file)), "UTF-8");

        ScriptEngineManager m = new ScriptEngineManager();
        if (warm) ((Compilable) m.getEngineByName("rexx")).compile("return 0").eval();

        ScriptEngine[] engines = new ScriptEngine[n];
        ExecutorService pool = Executors.newFixedThreadPool(n, r -> { Thread t = new Thread(r); t.setDaemon(true); return t; });
        int ok = 0, failed = 0;
        for (int round = 1; round <= rounds; round++) {
            CyclicBarrier go = new CyclicBarrier(n);
            List<Future<String>> results = new ArrayList<>();
            for (int i = 0; i < n; i++) {
                final int id = i, rnd = round;
                results.add(pool.submit(() -> {
                    try {
                        if (engines[id] == null || !reuse) engines[id] = m.getEngineByName("rexx");
                        go.await();                               // all at the same moment
                        ScriptEngine e = engines[id];
                        if (op.equals("eval")) e.eval(script);
                        else ((Compilable) e).compile(script).eval();
                        return null;
                    } catch (Throwable t) {
                        String full = full(t);
                        System.out.println("KIND " + kind(full));
                        return "FAILED round " + rnd + " thread " + id + ": "
                               + (verbose ? "\n" + full : firstErrorLine(full));
                    }
                }));
            }
            for (Future<String> f : results) {
                String s = f.get();
                if (s == null) ok++; else { failed++; System.out.println(s); }
            }
            if (gc) System.gc();
        }
        System.out.println("SUMMARY ok=" + ok + " failed=" + failed);
        System.out.flush();
        Runtime.getRuntime().halt(0);   // do not wait for the Rexx instances to end
    }

    /** What kind of failure: decided by what the Java side received. */
    static String kind(String full) {
        if (full.contains("ClassCastException") && full.contains("RexxProxy"))
            return "ClassCastException: a RexxProxy where an Object[] was expected";
        if (full.matches("(?s).*bean: .*type: <org.rexxla.bsf.engines.rexx.RexxProxy>.*"))
            return "a BSF object reached Java as a RexxProxy (its class is not the .BSF the native code found)";
        if (full.matches("(?s).*bean: .*type: <java.lang.String>.*") || full.contains("came back as java.lang.String")
            || full.matches("(?s).*attempting to load class '[A-Za-z0-9_.$]+@[0-9a-f]+'.*"))
            return "a bean name no longer in the registry, used as a String";
        if (full.contains("ConcurrentModificationException"))
            return "java.util.ConcurrentModificationException";
        String l = firstErrorLine(full);
        return "other: " + l.replaceAll("@[0-9a-f]+", "@...");
    }

    static String firstErrorLine(String full) {
        for (String l : full.split("\n")) {
            String s = l.trim();
            if (s.matches("Error \\d+\\.\\d+:.*") && !s.contains("BSF4ooRexx850")) return s;
        }
        for (String l : full.split("\n")) if (l.trim().startsWith("Error ")) return l.trim();
        return full.split("\n")[0];
    }

    static String full(Throwable t) {
        StringBuilder sb = new StringBuilder();
        for (; t != null; t = t.getCause()) {
            sb.append(t.getClass().getName()).append(": ").append(t.getMessage()).append('\n');
            StackTraceElement[] st = t.getStackTrace();
            for (int i = 0; i < Math.min(6, st.length); i++) sb.append("    at ").append(st[i]).append('\n');
        }
        return sb.toString();
    }
}
