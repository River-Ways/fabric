package com.avenize.app;

import android.os.Build;
import android.os.Bundle;
import android.view.MotionEvent;

import com.getcapacitor.BridgeActivity;

/**
 * Adds Android window-overlay protections around the Capacitor WebView.
 */
public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().getDecorView().setFilterTouchesWhenObscured(true);
    }

    @Override
    public boolean dispatchTouchEvent(MotionEvent event) {
        final int flags = event.getFlags();
        if ((flags & MotionEvent.FLAG_WINDOW_IS_OBSCURED) != 0) {
            return true;
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
                && (flags & MotionEvent.FLAG_WINDOW_IS_PARTIALLY_OBSCURED) != 0) {
            return true;
        }
        return super.dispatchTouchEvent(event);
    }
}
