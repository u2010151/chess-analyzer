package com.chessanalyzer.chess_analyzer

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Android 12+ shows its own launch screen and, once Flutter has drawn,
        // plays a fade-out over the app that hides the start of the Flutter
        // launch animation. Flutter's first frame looks exactly like the
        // system launch screen (lib/ui/startup_splash.dart), so remove it at
        // once instead.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { view -> view.remove() }
        }
    }
}
