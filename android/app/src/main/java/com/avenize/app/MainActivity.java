package com.avenize.app;

import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        // Reject touches obscured by another window (tapjacking protection).
        // Server-side authorization remains authoritative for all business actions.
        getWindow().getDecorView().setFilterTouchesWhenObscured(true);
    }
}
