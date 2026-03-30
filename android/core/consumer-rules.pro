# Consumer rules for core module
# These rules are applied to consuming modules

# Keep Room entities
-keep class app.munin.android.core.storage.entity.** { *; }

# Keep serialization classes
-keepclassmembers class app.munin.android.core.** {
    *** Companion;
}
-keepclasseswithmembers class app.munin.android.core.** {
    kotlinx.serialization.KSerializer serializer(...);
}
