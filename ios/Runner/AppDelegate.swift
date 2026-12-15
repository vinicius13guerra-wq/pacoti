import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var authCallbackScheme = "com.example.pacoti"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if url.scheme == authCallbackScheme {
      // Handle OAuth callback
      return true
    }
    return super.application(app, open: url, options: options)
  }
}
