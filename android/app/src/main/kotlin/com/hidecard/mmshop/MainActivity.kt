package com.hidecard.mmshop

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Own classic SPP printer transport (see SppPrinterChannel).
        SppPrinterChannel.register(flutterEngine, applicationContext)
    }
}
