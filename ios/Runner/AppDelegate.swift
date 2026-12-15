import Flutter
import UIKit
import PassKit
#if CLUBBAR_APPLE_PAY_DEV
import MPApplePay
import CoreMethods
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var estadoAPNs = "Aguardando resposta da Apple."
  private var canalDiagnostico: FlutterMethodChannel?
  private var applePayBridge: ClubbarApplePayBridge?
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let resultado = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    // Garante o registro nativo no APNs para que o Firebase Messaging receba
    // o token antes de solicitar o token FCM.
    application.registerForRemoteNotifications()
    return resultado
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ClubbarAPNsDiagnostico") else { return }
    let canal = FlutterMethodChannel(name: "clubbar/apns_diagnostico", binaryMessenger: registrar.messenger())
    canal.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(FlutterError(code: "unavailable", message: "Diagnóstico indisponível", details: nil)); return }
      switch call.method {
      case "registrar":
        self.estadoAPNs = "Aguardando resposta da Apple."
        UIApplication.shared.registerForRemoteNotifications()
        result(nil)
      case "estado": result(self.estadoAPNs)
      default: result(FlutterMethodNotImplemented)
      }
    }
    canalDiagnostico = canal
    if let registrarApplePay = engineBridge.pluginRegistry.registrar(forPlugin: "ClubbarApplePay") {
      applePayBridge = ClubbarApplePayBridge(messenger: registrarApplePay.messenger())
    }
  }

  override func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    estadoAPNs = "O iPhone recebeu o token APNs, mas o Firebase ainda não o disponibilizou."
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  override func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    let detalhe = error as NSError
    estadoAPNs = "Falha APNs: \(detalhe.domain) (código \(detalhe.code)): \(detalhe.localizedDescription)"
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
  }
}

// Only the Release-dev configuration enables the Apple Pay bridge.
private final class ClubbarApplePayBridge: NSObject, PKPaymentAuthorizationControllerDelegate {
  private let developmentMerchant = "merchant.br.com.clubbar.desenvolvimento"
  private let channel: FlutterMethodChannel
  private var controller: PKPaymentAuthorizationController?
  private var startResult: FlutterResult?
  private var authorization: ((PKPaymentAuthorizationResult) -> Void)?
  private var session: String?
  private var timeout: DispatchWorkItem?
  #if CLUBBAR_APPLE_PAY_DEV
  private let applePay = MPApplePay()
  private var initializedKey: String?
  #endif

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "clubbar/apple_pay", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(FlutterError(code: "unavailable", message: nil, details: nil)); return }
      self.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isAvailable":
      #if CLUBBAR_APPLE_PAY_DEV
      result(MPApplePay.canMakePayments())
      #else
      result(false)
      #endif
    case "start":
      #if CLUBBAR_APPLE_PAY_DEV
      guard controller == nil else { result(FlutterError(code: "busy", message: nil, details: nil)); return }
      guard let args = call.arguments as? [String: Any],
            let key = args["publicKey"] as? String, !key.isEmpty,
            let merchant = args["merchantId"] as? String, merchant == developmentMerchant,
            let label = args["label"] as? String, !label.isEmpty,
            let amountText = args["amount"] as? String,
            amountText.range(of: "^[0-9]+(\\.[0-9]{1,2})?$", options: .regularExpression) != nil else {
        result(FlutterError(code: "invalid_arguments", message: "Expected publicKey, merchantId, label and decimal amount string.", details: nil)); return
      }
      let amount = NSDecimalNumber(string: amountText, locale: Locale(identifier: "en_US_POSIX"))
      guard amount.compare(.zero) == .orderedDescending, MPApplePay.canMakePayments() else {
        result(FlutterError(code: "unavailable", message: "Apple Pay unavailable or invalid amount.", details: nil)); return
      }
      if let existing = initializedKey, existing != key {
        result(FlutterError(code: "key_changed", message: "SDK already initialized with another key.", details: nil)); return
      }
      if initializedKey == nil {
        MercadoPagoSDK.shared.initialize(.init(publicKey: key, country: .BRA))
        initializedKey = key
      }
      let request = MPApplePay.paymentRequest(withMerchantIdentifier: merchant, currency: "BRL")
      request.paymentSummaryItems = [PKPaymentSummaryItem(label: label, amount: amount, type: .final)]
      let paymentController = PKPaymentAuthorizationController(paymentRequest: request)
      paymentController.delegate = self
      controller = paymentController
      session = UUID().uuidString
      startResult = result
      paymentController.present { [weak self] presented in
        guard !presented, let self = self, self.controller === paymentController else { return }
        self.finishStart(code: "presentation_failed")
        self.controller = nil
        self.session = nil
      }
      #else
      result(FlutterError(code: "unavailable", message: "Apple Pay development SDK is not linked or this is a release build.", details: nil))
      #endif
    case "complete":
      guard let args = call.arguments as? [String: Any], let id = args["sessionId"] as? String,
            id == session, let success = args["success"] as? Bool, let completion = authorization else {
        result(FlutterError(code: "invalid_session", message: nil, details: nil)); return
      }
      authorization = nil
      timeout?.cancel()
      timeout = nil
      completion(PKPaymentAuthorizationResult(status: success ? .success : .failure, errors: nil))
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func finishStart(code: String) {
    let callback = startResult
    startResult = nil
    callback?(FlutterError(code: code, message: nil, details: nil))
  }

  func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didAuthorizePayment payment: PKPayment, handler completion: @escaping (PKPaymentAuthorizationResult) -> Void) {
    #if CLUBBAR_APPLE_PAY_DEV
    guard self.controller === controller, authorization == nil, startResult != nil, let id = session else {
      completion(PKPaymentAuthorizationResult(status: .failure, errors: nil)); return
    }
    authorization = completion
    let deadline = DispatchWorkItem { [weak self] in
      guard let self = self, self.session == id, let pending = self.authorization else { return }
      self.authorization = nil
      self.finishStart(code: "timeout")
      pending(PKPaymentAuthorizationResult(status: .failure, errors: nil))
    }
    timeout = deadline
    DispatchQueue.main.asyncAfter(deadline: .now() + 25, execute: deadline)
    Task { @MainActor in
      var failureCode = "tokenization_failed"
      do {
        let response = try await applePay.createToken(payment.token)
        failureCode = "payment_method_lookup_failed"
        let methods = try await CoreMethods().paymentMethods(bin: response.bin)
        guard self.session == id, self.authorization != nil else { return }
        let ids = Set(methods.map { $0.id }.filter { !$0.isEmpty })
        guard !ids.isEmpty else {
          self.authorization = nil
          self.timeout?.cancel()
          self.finishStart(code: "payment_method_unavailable")
          completion(PKPaymentAuthorizationResult(status: .failure, errors: nil))
          return
        }
        let callback = self.startResult
        self.startResult = nil
        let candidates = methods.filter { !$0.id.isEmpty }.map { ["id": $0.id, "paymentTypeId": $0.paymentTypeId] }
        let methodId: Any = ids.count == 1 ? (ids.first! as Any) : NSNull()
        callback?(["sessionId": id, "token": response.id,
                   "paymentMethodId": methodId,
                   "paymentMethods": candidates] as [String: Any])
      } catch {
        guard self.session == id, let pending = self.authorization else { return }
        self.authorization = nil
        self.timeout?.cancel()
        self.finishStart(code: failureCode)
        pending(PKPaymentAuthorizationResult(status: .failure, errors: nil))
      }
    }
    #else
    completion(PKPaymentAuthorizationResult(status: .failure, errors: nil))
    #endif
  }

  func paymentAuthorizationControllerDidFinish(_ controller: PKPaymentAuthorizationController) {
    guard self.controller === controller else { return }
    timeout?.cancel()
    timeout = nil
    let pending = authorization
    authorization = nil
    pending?(PKPaymentAuthorizationResult(status: .failure, errors: nil))
    finishStart(code: "cancelled")
    session = nil
    self.controller = nil
    controller.dismiss()
  }
}
