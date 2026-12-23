package dev.study.seeder;

import android.app.Activity;
import android.app.Service;
import android.content.*;
import android.net.Uri;
import android.os.*;
import android.provider.Telephony;
import android.telephony.SubscriptionInfo;
import android.telephony.SubscriptionManager;
import java.io.*;
import java.time.OffsetDateTime;
import java.util.*;
import org.json.*;

/** Test tooling: fills the emulator's SMS store from files/messages.json. Driven by seed.sh. */
public class Main extends Activity {
    public static class Sms extends BroadcastReceiver { public void onReceive(Context c, Intent i) {} }
    public static class Mms extends BroadcastReceiver { public void onReceive(Context c, Intent i) {} }
    public static class Respond extends Service { public IBinder onBind(Intent i) { return null; } }

    private static final Uri SMS = Uri.parse("content://sms");
    private static final String[] PREFIXES = {"VM", "AD", "VK", "JD", "BP", "TM", "AX", "BZ", "CP", "DM", "JM", "VD", "TX", "QP"};

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        final int count = getIntent().getIntExtra("count", 0);
        final boolean clear = getIntent().getBooleanExtra("clear", false);
        new Thread(() -> {
            String result;
            try { result = run(count, clear); } catch (Throwable t) { result = "ERROR " + t; }
            try (FileOutputStream out = openFileOutput("result.txt", 0)) { out.write((result + "\n").getBytes("UTF-8")); }
            catch (IOException e) { throw new RuntimeException(e); }
            finish();
        }).start();
    }

    private String run(int count, boolean clear) throws Exception {
        if (!Build.HARDWARE.equals("ranchu") && !Build.HARDWARE.equals("goldfish"))
            return "ERROR not an emulator: " + Build.HARDWARE;
        if (!getPackageName().equals(Telephony.Sms.getDefaultSmsPackage(this)))
            return "ERROR not the default SMS app";
        ContentResolver cr = getContentResolver();
        long start = SystemClock.elapsedRealtime();
        int deleted = clear ? cr.delete(SMS, null, null) : 0;
        File file = new File(getFilesDir(), "messages.json");
        if (!file.exists()) return "OK deleted=" + deleted + " inserted=0";

        byte[] raw = new byte[(int) file.length()];
        try (DataInputStream in = new DataInputStream(new FileInputStream(file))) { in.readFully(raw); }
        JSONArray corpus = new JSONArray(new String(raw, "UTF-8"));
        int n = corpus.length();
        long[] times = new long[n];
        long min = Long.MAX_VALUE, max = Long.MIN_VALUE;
        Set<String> senders = new HashSet<>();
        for (int i = 0; i < n; i++) {
            JSONObject m = corpus.getJSONObject(i);
            times[i] = OffsetDateTime.parse(m.getString("time")).toInstant().toEpochMilli();
            min = Math.min(min, times[i]);
            max = Math.max(max, times[i]);
            senders.add(m.getString("sender"));
        }
        int total = count > 0 ? count : n;
        int cycles = (total + n - 1) / n;
        int variants = Math.max(1, 400 / senders.size());   // aim for a few hundred threads
        // Older copies move back by one corpus span each, squeezed to keep everything within ~3 years.
        long step = Math.min(max - min + 3600_000L, 3L * 365 * 86400_000L / cycles);

        // Newer Android silently drops rows whose sub_id is not a real subscription (emulators have one SIM).
        Set<Integer> subs = new LinkedHashSet<>();
        List<SubscriptionInfo> active = getSystemService(SubscriptionManager.class).getActiveSubscriptionInfoList();
        if (active != null) for (SubscriptionInfo s : active) subs.add(s.getSubscriptionId());
        int fallbackSub = subs.isEmpty() ? -1 : subs.iterator().next();   // -1: "no subscription"
        int before = rows(cr), remapped = 0;

        Map<String, Long> threads = new HashMap<>();
        List<ContentValues> batch = new ArrayList<>();
        for (int i = 0; i < total; i++) {
            JSONObject m = corpus.getJSONObject(i % n);
            int cycle = i / n;
            String address = variant(m.getString("sender"), cycle % variants);
            Long thread = threads.get(address);
            if (thread == null) threads.put(address, thread = Telephony.Threads.getOrCreateThreadId(this, address));
            boolean sent = "sent".equals(m.getString("box"));
            int read = sent || m.optBoolean("read", true) ? 1 : 0;
            ContentValues v = new ContentValues();
            v.put("thread_id", thread);
            v.put("address", address);
            v.put("body", m.getString("body"));
            v.put("date", times[i % n] - cycle * step);
            v.put("type", sent ? 2 : 1);
            v.put("read", read);
            v.put("seen", read);
            int sub = m.optInt("sim", 1);
            if (!subs.contains(sub)) { sub = fallbackSub; remapped++; }
            v.put("sub_id", sub);
            batch.add(v);
            if (batch.size() == 200 || i == total - 1) {
                cr.bulkInsert(SMS, batch.toArray(new ContentValues[0]));
                batch.clear();
            }
        }
        // Count what is really there: bulkInsert's return value includes rows the provider refused.
        int inserted = rows(cr) - before;
        return (inserted == total ? "OK" : "ERROR expected=" + total) + " deleted=" + deleted
                + " inserted=" + inserted + " sim_remapped=" + remapped + " threads=" + threads.size()
                + " ms=" + (SystemClock.elapsedRealtime() - start);
    }

    private static int rows(ContentResolver cr) {
        try (android.database.Cursor c = cr.query(SMS, new String[] {"_id"}, null, null, null)) { return c.getCount(); }
    }

    /** Copy k of a sender: other operator prefix for headers (VM-HDFCBK-S), other last digits for numbers. */
    private static String variant(String s, int k) {
        if (k == 0) return s;
        if (s.matches("[A-Z]{2}-.+")) {
            int at = Arrays.asList(PREFIXES).indexOf(s.substring(0, 2));
            String p = PREFIXES[(Math.max(at, 0) + k) % PREFIXES.length];
            return k < PREFIXES.length ? p + s.substring(2) : p + s.substring(2) + k / PREFIXES.length;
        }
        if (s.matches("\\+?\\d{7,}")) {
            int cut = s.length() - 4;
            return s.substring(0, cut) + String.format(Locale.ROOT, "%04d", (Integer.parseInt(s.substring(cut)) + k * 7) % 10000);
        }
        return s + k;
    }
}
