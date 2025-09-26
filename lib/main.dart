import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:open_file/open_file.dart';
import 'package:device_info_plus/device_info_plus.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: SplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Timer(const Duration(seconds: 2), () {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const WebViewScreen()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Image(
          image: AssetImage('assets/icon/png.png'),
          width: 150,
        ),
      ),
    );
  }
}

class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _requestStoragePermission();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('BlobChannel', onMessageReceived: (message) {
        _saveBase64File(message.message);
      })
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final url = request.url.toLowerCase();
            debugPrint("Navigating to: $url");

            if (url.endsWith(".pdf") || url.contains("download")) {
              _openInWebView(url);
              return NavigationDecision.prevent;
            }

            if (url.startsWith("blob:")) {
              _convertBlobToBase64(url);
              return NavigationDecision.prevent;
            }

            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse("https://aruna-gold.vercel.app/"));
  }

  Future<void> _requestStoragePermission() async {
    if (!Platform.isAndroid) return;

    final info = await DeviceInfoPlugin().androidInfo;
    final sdkInt = info.version.sdkInt;

    if (sdkInt >= 33) {
      final result = await Permission.mediaLibrary.request();
      if (!result.isGranted) _showPermissionDeniedMessage();
    } else {
      final result = await Permission.storage.request();
      if (!result.isGranted) _showPermissionDeniedMessage();
    }
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Storage permission denied.")),
    );
  }

  void _openInWebView(String url) async {
    await _controller.runJavaScript('window.open("$url", "_blank");');
  }

  void _convertBlobToBase64(String blobUrl) async {
    await _controller.runJavaScript('''
      (async () => {
        try {
          const response = await fetch("$blobUrl");
          const blob = await response.blob();
          const reader = new FileReader();
          reader.onloadend = () => {
            BlobChannel.postMessage(reader.result);
          };
          reader.readAsDataURL(blob);
        } catch (e) {
          alert("Error reading blob: " + e);
        }
      })();
    ''');
  }

  Future<void> _saveBase64File(String dataUrl) async {
    try {
      final base64Str = dataUrl.split(',').last;
      final bytes = base64Decode(base64Str);

      final directory = await getApplicationDocumentsDirectory();
      final filePath =
          '${directory.path}/downloaded_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = File(filePath);
      await file.writeAsBytes(bytes);
      await OpenFile.open(file.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Download failed: $e")),
        );
      }
    }
  }

  Future<bool> _handleBackPressed() async {
    if (await _controller.canGoBack()) {
      _controller.goBack();
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _handleBackPressed,
      child: Scaffold(
        body: SafeArea(
          child: WebViewWidget(controller: _controller),
        ),
      ),
    );
  }
}
