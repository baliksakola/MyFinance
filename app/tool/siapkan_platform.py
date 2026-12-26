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
