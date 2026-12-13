# hev-socks5-tunnel binds its native methods to this class by name.
-keep class com.salvia.vpn.Tun2Socks { *; }

# Safety net for the day shrinking (R8) is turned on: any class holding
# native methods keeps its name and the native method names, because JNI
# registration looks both up by name. Release builds do not shrink today,
# and scripts/check-android-apk.sh checks the built dex either way.
-keepclasseswithmembernames class * {
    native <methods>;
}
