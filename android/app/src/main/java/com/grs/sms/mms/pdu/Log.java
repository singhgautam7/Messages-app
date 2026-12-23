package com.grs.sms.mms.pdu;

/** Hides android.util.Log in this package. AOSP's parser logs parts of messages, and we never do. */
final class Log {
    private Log() {}

    static void v(String tag, String text) {}

    static void v(String tag, String text, Throwable e) {}

    static void e(String tag, String text) {}

    static void e(String tag, String text, Throwable e) {}
}
