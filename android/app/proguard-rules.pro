# Keep Flutter and plugin entry-points
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Keep sqflite classes
-keep class com.tekartik.sqflite.** { *; }
-keepclassmembers class com.tekartik.sqflite.** { *; }

# Keep home_widget provider, receivers, workers, and WorkManager references
-keep class es.antonborri.home_widget.** { *; }
-keepclassmembers class es.antonborri.home_widget.** { *; }
-keep class com.autobunk.seventyfive.AutoBunkWidgetProvider { *; }
-keepclassmembers class com.autobunk.seventyfive.AutoBunkWidgetProvider { *; }
-keep class * extends android.appwidget.AppWidgetProvider { *; }
-keep class * extends androidx.work.CoroutineWorker { *; }

# Keep flutter_local_notifications receivers & Gson models
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keepclassmembers class com.dexterous.flutterlocalnotifications.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.** { *; }
