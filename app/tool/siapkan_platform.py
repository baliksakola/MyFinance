"""Menyesuaikan folder android/ios hasil `flutter create`."""
import pathlib
import sys


def ganti(path, lama, baru):
    text = path.read_text()
    if lama not in text:
        sys.exit(f"{path}: tidak menemukan {lama!r}")
    path.write_text(text.replace(lama, baru))


if sys.argv[1] == "android":
    main = pathlib.Path("android/app/src/main")
    manifest = main / "AndroidManifest.xml"
    ganti(manifest, "<application",
          '<uses-permission android:name="android.permission.USE_BIOMETRIC"/>\n'
          '    <application android:allowBackup="false"')
    # Pengingat terjadwal tetap ada setelah ponsel dinyalakan ulang.
    paket = "com.dexterous.flutterlocalnotifications"
    ganti(manifest, "</application>",
          f'    <receiver android:exported="false" android:name="{paket}.ScheduledNotificationReceiver"/>\n'
          f'        <receiver android:exported="false" android:name="{paket}.ScheduledNotificationBootReceiver">\n'
          '            <intent-filter>\n'
          '                <action android:name="android.intent.action.BOOT_COMPLETED"/>\n'
          '                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>\n'
          '            </intent-filter>\n'
          '        </receiver>\n'
          '    </application>')
    ganti(manifest, '<uses-permission android:name="android.permission.USE_BIOMETRIC"/>',
          '<uses-permission android:name="android.permission.USE_BIOMETRIC"/>\n'
          '    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>')
    # flutter_local_notifications memerlukan desugaring.
    gradle = pathlib.Path("android/app/build.gradle.kts")
    ganti(gradle, "compileOptions {",
          "compileOptions {\n        isCoreLibraryDesugaringEnabled = true")
    gradle.write_text(gradle.read_text() + '\ndependencies {\n'
                      '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n')
    # file_picker mengompilasi Java 11 tetapi Kotlin 1.8; cukup jadi peringatan.
    properties = pathlib.Path("android/gradle.properties")
    properties.write_text(properties.read_text().rstrip("\n")
                          + "\nkotlin.jvm.target.validation.mode=warning\n")
    # Plugin lama (file_picker) harus ikut compileSdk 36. Ditaruh di awal agar
    # terdaftar sebelum proyek plugin dievaluasi.
    root = pathlib.Path("android/build.gradle.kts")
    root.write_text("""subprojects {
    afterEvaluate {
        extensions.findByType(com.android.build.gradle.LibraryExtension::class.java)
            ?.let { it.compileSdk = 36 }
    }
}

""" + root.read_text())
    activity = next(main.glob("kotlin/**/MainActivity.kt"))
    package = activity.read_text().splitlines()[0]
    # FragmentActivity untuk biometrik; FLAG_SECURE menyembunyikan isi layar.
    activity.write_text(f"""{package}

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity() {{
    override fun onCreate(savedInstanceState: Bundle?) {{
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }}
}}
""")
    for styles in main.glob("res/values*/styles.xml"):
        ganti(styles, '<style name="LaunchTheme" parent="@android:style/',
              '<style name="LaunchTheme" parent="Theme.AppCompat.DayNight.NoActionBar" tools:x="@android:style/')
        text = styles.read_text()
        start = text.index(' tools:x="')
        end = text.index('"', start + len(' tools:x="'))
        styles.write_text(text[:start] + text[end + 1:])
else:
    ganti(pathlib.Path("ios/Runner/Info.plist"), "<dict>\n\t<key>",
          "<dict>\n\t<key>NSFaceIDUsageDescription</key>\n"
          "\t<string>Membuka FinTrack dengan Face ID.</string>\n\t<key>")
    # Agar notifikasi juga tampil saat aplikasi sedang dibuka.
    delegate = pathlib.Path("ios/Runner/AppDelegate.swift")
    ganti(delegate, "import UIKit", "import UIKit\nimport UserNotifications")
    ganti(delegate, "return super.application(",
          "UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate\n"
          "    return super.application(")
