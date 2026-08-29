# 릴리스 빌드에서 코드 축소(R8)를 쓸 때 지워지면 안 되는 것들.
#
# 이 파일이 없거나 규칙이 빠지면 debug에서는 잘 되던 앱이
# release에서만 광고가 안 나오거나 알림이 안 뜨는 식으로 조용히 깨진다.

# ── Google Mobile Ads ──────────────────────────────────────────
# 광고 SDK는 리플렉션으로 클래스를 찾는 부분이 있어 난독화 대상에서 뺀다.
-keep class com.google.android.gms.ads.** { *; }
-keep class com.google.android.gms.internal.ads.** { *; }
-dontwarn com.google.android.gms.ads.**

# UMP (동의 수집) — EEA 동의창이 뜨지 않으면 광고 수익이 0이 된다.
-keep class com.google.android.ump.** { *; }

# ── flutter_local_notifications ────────────────────────────────
# 예약 알림은 직렬화된 정보를 Gson으로 되살리므로 제네릭 시그니처가 필요하다.
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}
-dontwarn com.google.gson.**

# ── androidx.work / Room ───────────────────────────────────────
# play-services-ads가 androidx.work 2.7.0 → room-runtime 2.2.5를 끌어온다.
# Room 2.2.5에는 consumer proguard 규칙이 없어서 R8이 Room이 만들어낸
# WorkDatabase_Impl의 기본 생성자를 지운다. 그러면 앱이 첫 화면을 그리기도 전에
# WorkManagerInitializer에서 죽는다 — debug에서는 재현되지 않는다.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-dontwarn androidx.room.**
-dontwarn androidx.work.**

# ── Flutter 엔진 ───────────────────────────────────────────────
-keep class io.flutter.** { *; }
-dontwarn io.flutter.embedding.**

# 크래시 로그에서 줄 번호를 읽을 수 있게 남긴다
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
