import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var pdfRendererChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "ethio_digital_library/pdf_renderer",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    pdfRendererChannel = channel
    channel.setMethodCallHandler { call, result in
      guard call.method == "preparePdf" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let arguments = call.arguments as? [String: Any],
        let path = arguments["path"] as? String, !path.isEmpty,
        let originalFileName = arguments["originalFileName"] as? String,
        !originalFileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else {
        result(FlutterError(
          code: "missing_args", message: "Book path and filename are required.", details: nil
        ))
        return
      }

      // Keep file I/O and key derivation off Flutter's UI thread.
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let readerPath = try PdfFilePreparer.prepare(
            sourcePath: path, originalFileName: originalFileName
          )
          DispatchQueue.main.async { result(readerPath) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(
              code: "prepare_error", message: error.localizedDescription, details: nil
            ))
          }
        }
      }
    }
  }
}
