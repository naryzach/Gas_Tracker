# R8 rules for release builds. The libraries (Compose, Navigation, Lifecycle, WorkManager, OkHttp, DataStore) ship their own
# consumer rules, so only what this app itself looks up by name needs to be kept here.

# WorkManager stores the worker's class name in its own database and creates the worker from that name later. A name
# that changed between app versions would orphan a scheduled backup, so this one keeps its name.
-keepnames class com.naryzach.gastracker.data.backup.BackupWorker

# Error text shown for failed backups falls back to the exception's class name (for example SSLHandshakeException);
# keep those names readable instead of "a" or "b".
-keepnames class * extends java.lang.Throwable

# Crash reports in Play Console need line numbers; the mapping file in the bundle turns the shortened names back.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
