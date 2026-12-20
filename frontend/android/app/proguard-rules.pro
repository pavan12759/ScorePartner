# Flutter and app classes used by the Android embedding and the floating bubble service.
-keep class com.scorepatner.** { *; }
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Flutter deferred components reference optional Play Core classes.
-dontwarn com.google.android.play.core.**
