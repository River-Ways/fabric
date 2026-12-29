package com.avenize.app;

import android.os.Build;
import android.view.MotionEvent;

import com.getcapacitor.BridgeActivity;

/**
 * Defense in depth against tapjacking. Reject touch events when another
 * window fully or partially obscures the app.
 */
public class MainActivity extends BridgeActivity {
    @Override
    public boolean dispatchTouchEvent(MotionEvent event) {
        int obscuredFlags = MotionEvent.FLAG_WINDOW_IS_OBSCURED;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            obscuredFlags |= MotionEvent.FLAG_WINDOW_IS_PARTIALLY_OBSCURED;
        }
        if ((event.getFlags() & obscuredFlags) != 0) {
            return false;
        }
        return super.dispatchTouchEvent(event);
    }
}
