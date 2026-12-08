
import Flutter
import UIKit

class ScreenCaptureStreamHandler: NSObject, FlutterStreamHandler {

    private var eventSink: FlutterEventSink?
    private var captureObserver: NSObjectProtocol?

    func onListen(
        withArguments arguments: Any?,
        eventSink events: @escaping FlutterEventSink
    ) -> FlutterError? {

        eventSink = events

        // Send current screen capture status.
        sendCaptureStatus()

        // Listen for screen recording / mirroring changes.
        captureObserver = NotificationCenter.default.addObserver(
            forName: UIScreen.capturedDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.sendCaptureStatus()
        }

        return nil
    }

    func onCancel(
        withArguments arguments: Any?
    ) -> FlutterError? {

        if let observer = captureObserver {
            NotificationCenter.default.removeObserver(observer)
            captureObserver = nil
        }

        eventSink = nil

        return nil
    }

    private func sendCaptureStatus() {

        let isCaptured = UIScreen.main.isCaptured

        eventSink?([
            "type": "screenCapture",
            "level": isCaptured ? "warning" : "info",
            "title": isCaptured
                ? "Screen capture detected"
                : "Screen capture stopped",
            "message": isCaptured
                ? "Screen recording or mirroring is active."
                : "Screen recording or mirroring is inactive.",
            "detected": isCaptured,
            "source": "ios_native"
        ])
    }
}

@main
@objc class AppDelegate: FlutterAppDelegate,
    FlutterImplicitEngineDelegate {

    private let captureHandler = ScreenCaptureStreamHandler()

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions:
            [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {

        return super.application(
            application,
            didFinishLaunchingWithOptions: launchOptions
        )
    }

    func didInitializeImplicitFlutterEngine(
        _ engineBridge: FlutterImplicitEngineBridge
    ) {

        GeneratedPluginRegistrant.register(
            with: engineBridge.pluginRegistry
        )

        let eventChannel = FlutterEventChannel(
            name: "device_security/events",
            binaryMessenger: engineBridge.applicationRegistrar.messenger()
        )

        eventChannel.setStreamHandler(captureHandler)
    }
}
