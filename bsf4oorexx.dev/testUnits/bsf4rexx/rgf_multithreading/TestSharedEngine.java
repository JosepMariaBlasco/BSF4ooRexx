package rgf_multithreading;

import org.apache.bsf.*;    // BSF support
import java.util.Enumeration;
import java.util.Vector;

/** Two threads use one Rexx engine at the same time: while RexxEngine.apply()
 *  prepares the arguments of a first program, another thread runs a second
 *  program with the same engine.  The first call must still run its own program.
 *  The second thread is started from the arguments themselves (elements()), so
 *  the two calls always overlap in the same place.
 *  Used by 91_test_shared_RexxEngine.testGroup. */
public class TestSharedEngine
{
    /** Runs "first" and, while its arguments are being prepared, "second" on
     *  another thread, both with apply() (or the second with eval()).
     *  @return what the two calls returned, e.g. "first second" */
    public static String overlap(final BSFManager bm, final boolean secondWithEval) throws Exception
    {
        final BSFEngine rexx = bm.loadScriptingEngine("rexx");
        final Object[] second = new Object[1];

        Vector<Object> args = new Vector<Object>()
        {
            public Enumeration<Object> elements()
            {
                Thread t = new Thread()
                {
                    public void run()
                    {
                        try
                        {
                            second[0] = secondWithEval
                                ? rexx.eval ("second", 0, 0, "return 'second'")
                                : rexx.apply("second", 0, 0, "return 'second'", null, null);
                        }
                        catch (Throwable th) { second[0] = th; }
                    }
                };
                t.start();
                try { t.join(); } catch (InterruptedException e) { second[0] = e; }
                return super.elements();
            }
        };
        args.add("an argument");
        Object first = rexx.apply("first", 0, 0, "return 'first'", null, args);
        return first + " " + second[0];
    }

    /** call() runs again the last program that was supplied to the engine: this
     *  must keep working.
     *  @return what apply() and then call() returned, e.g. "7 7" */
    public static String applyThenCall(BSFManager bm) throws Exception
    {
        BSFEngine rexx = bm.loadScriptingEngine("rexx");
        Object applied = rexx.apply("again", 0, 0, "return 3+4", null, null);
        return applied + " " + rexx.call(null, null, new Object[0]);
    }
}
