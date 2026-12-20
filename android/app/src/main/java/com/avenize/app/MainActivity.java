package com.avenize.app;

import android.os.Build;
import android.os.Bundle;
import android.view.MotionEvent;

import com.getcapacitor.BridgeActivity;

/**
 * Native security boundary for the embedded Avenize WebView.
 *
 * Reject touch events delivered while another window obscures the app. The
 * explicit flag check also covers partially obscured touches on Android 10+,
 * which are not consistently rejected by the view-level compatibility flag.
 */
public class MainActivity extends BridgeActivity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().getDecorView().setFilterTouchesWhenObscured(true);
    }

    @Override
    public boolean dispatchTouchEvent(MotionEvent event) {
        int obscuredFlags = MotionEvent.FLAG_WINDOW_IS_OBSCURED;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            obscuredFlags |= MotionEvent.FLAG_WINDOW_IS_PARTIALLY_OBSCURED;
        }

        if ((event.getFlags() & obscuredFlags) != 0) {
            return true;
        }

        return super.dispatchTouchEvent(event);
    }
}
