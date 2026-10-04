package com.mintchoco.neowana

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // 카카오톡 링크로 앱이 처음 켜졌을 때의 주소. 카카오 SDK는 Dart가 준비되기 전에
    // 이 주소를 넘겨 버리므로, 첫 실행 링크는 여기서 한 번만 꺼내 준다.
    private var initialLink: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initialLink = intent?.data
            ?.takeIf { it.scheme?.startsWith("kakao") == true && it.host == "kakaolink" }
            ?.toString()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "neowana/kakao_link")
            .setMethodCallHandler { call, result ->
                if (call.method == "initialLink") {
                    result.success(initialLink)
                    initialLink = null
                } else {
                    result.notImplemented()
                }
            }
    }
}
