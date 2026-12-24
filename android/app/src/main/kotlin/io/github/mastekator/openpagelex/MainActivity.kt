package io.github.mastekator.openpagelex

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    // Back on a tab minimizes the app; the default finishes the activity on Android 11 and older.
    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)
}
