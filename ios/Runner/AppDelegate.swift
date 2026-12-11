import AppIntents
import CoreLocation
import EventKit
import EventKitUI
import Flutter
import MapKit
import StoreKit
import UIKit
import UserNotifications
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Ana ekran widget'ı ile paylaşılan alan (ios/ErdekWidget).
  private static let appGroup = "group.com.erdek.sehirrehberi.erdekrehberi"

  /// "Yakınımdakiler" için konum (lib/features/nearby/location_service.dart).
  private let locationProvider = LocationProvider()

  /// Etkinliği takvime ekleme penceresi (lib/features/events).
  fileprivate static let calendar = CalendarPresenter()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // flutter_local_notifications: uygulama açıkken de vakit bildirimleri
    // görünsün diye bildirim merkezinin temsilcisi uygulama olur.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    // firebase_messaging (UIScene yaşam döngüsü): bildirim merkezi temsilcisi
    // didFinishLaunching bitmeden kurulmalı. Eklenti başlığını içe aktarmadan,
    // çalışma anında çağrılır (eklenti yoksa sessizce geçer). Önceki temsilci
    // (yerel vakit bildirimleri) eklenti tarafından korunur ve ona iletilir.
    if let pluginClass = NSClassFromString("FLTFirebaseMessagingPlugin") {
      let target = pluginClass as AnyObject
      let selector = NSSelectorFromString("configureNotificationCenterDelegate")
      if target.responds(to: selector) {
        _ = target.perform(selector)
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // Flutter → widget verisi (lib/features/home_widget_sync/widget_sync.dart)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ErdekWidgetChannel") {
      let channel = FlutterMethodChannel(name: "erdek/widget", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "update", let json = call.arguments as? String else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard let defaults = UserDefaults(suiteName: AppDelegate.appGroup) else {
          result(FlutterError(code: "no_app_group", message: "App Group erişilemedi", details: nil))
          return
        }
        defaults.set(json, forKey: "widget_data")
        WidgetCenter.shared.reloadAllTimelines()
        result(nil)
      }
    }

    // Flutter → iOS yerel özellikleri (lib/core/system/system_bridge.dart):
    // paylaşım penceresi, Apple puanlama penceresi, sürüm numarası.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ErdekSystemChannel") {
      let channel = FlutterMethodChannel(name: "erdek/system", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "share":
          let args = call.arguments as? [String: Any]
          let text = args?["text"] as? String ?? ""
          AppDelegate.presentShareSheet(text: text)
          result(nil)
        case "requestReview":
          if let scene = AppDelegate.activeScene() {
            SKStoreReviewController.requestReview(in: scene)
          }
          result(nil)
        case "appVersion":
          let info = Bundle.main.infoDictionary
          let version = info?["CFBundleShortVersionString"] as? String ?? "?"
          let build = info?["CFBundleVersion"] as? String ?? "?"
          result("\(version) (\(build))")
        case "addToCalendar":
          let args = call.arguments as? [String: Any] ?? [:]
          AppDelegate.calendar.present(args, from: AppDelegate.topViewController, result: result)
        case "setBadge":
          // Uygulama simgesi rozeti = okunmamış duyuru sayısı (lib/app/shell/app_shell.dart).
          let count = (call.arguments as? [String: Any])?["count"] as? Int ?? 0
          UNUserNotificationCenter.current().setBadgeCount(max(0, count)) { _ in }
          result(nil)
        case "deliveredNotifications":
          // Bildirim merkezinde duranlar: uygulama kapalıyken gelip dokunulmayan
          // bildirimler de Duyurular'a alınır (lib/features/push/push_inbox.dart).
          UNUserNotificationCenter.current().getDeliveredNotifications { list in
            let items: [[String: Any]] = list.map { n in
              var data: [String: String] = [:]
              for (k, v) in n.request.content.userInfo {
                if let key = k as? String, let value = v as? String { data[key] = value }
              }
              return [
                "id": data["gcm.message_id"] ?? n.request.identifier,
                "title": n.request.content.title,
                "body": n.request.content.body,
                "date": Int(n.date.timeIntervalSince1970 * 1000),
                "data": data,
              ]
            }
            DispatchQueue.main.async { result(items) }
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    // Flutter → konum (yalnızca istenince; telefonda kalır).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ErdekLocationChannel") {
      let channel = FlutterMethodChannel(name: "erdek/location", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { [weak self] call, result in
        guard call.method == "current", let self else {
          result(FlutterMethodNotImplemented)
          return
        }
        self.locationProvider.request(result)
      }
    }

    // Erdek haritası (Apple Haritalar; lib/features/map/map_screen.dart).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ErdekMapView") {
      registrar.register(ErdekMapFactory(messenger: registrar.messenger()), withId: "erdek/map")
    }
  }

  private static func activeScene() -> UIWindowScene? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
      ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
  }

  /// En üstte görünen ekran (pencere açmak için).
  fileprivate static func topViewController() -> UIViewController? {
    guard let scene = activeScene(),
          let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController
            ?? scene.windows.first?.rootViewController
    else { return nil }
    var top = root
    while let presented = top.presentedViewController { top = presented }
    return top
  }

  private static func presentShareSheet(text: String) {
    guard let scene = activeScene(),
          let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController
            ?? scene.windows.first?.rootViewController
    else { return }
    var top = root
    while let presented = top.presentedViewController { top = presented }
    let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
    // iPad: açılır pencere ekranın ortasından çıksın.
    if let popover = sheet.popoverPresentationController {
      popover.sourceView = top.view
      popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
      popover.permittedArrowDirections = []
    }
    top.present(sheet, animated: true)
  }
}

// MARK: - Konum

/// Tek seferlik konum isteği. İzin yoksa önce iOS izin penceresi.
final class LocationProvider: NSObject, CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  private var pending: [FlutterResult] = []

  override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
  }

  func request(_ result: @escaping FlutterResult) {
    pending.append(result)
    switch manager.authorizationStatus {
    case .notDetermined:
      manager.requestWhenInUseAuthorization()
    case .denied, .restricted:
      finish(error: "denied")
    default:
      manager.requestLocation()
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard !pending.isEmpty else { return }
    switch manager.authorizationStatus {
    case .notDetermined:
      return
    case .denied, .restricted:
      finish(error: "denied")
    default:
      manager.requestLocation()
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let last = locations.last else { return }
    let value: [String: Double] = [
      "lat": last.coordinate.latitude,
      "lng": last.coordinate.longitude,
      "accuracy": last.horizontalAccuracy,
    ]
    let callbacks = pending
    pending.removeAll()
    callbacks.forEach { $0(value) }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    finish(error: "unavailable")
  }

  private func finish(error code: String) {
    let callbacks = pending
    pending.removeAll()
    callbacks.forEach { $0(FlutterError(code: code, message: nil, details: nil)) }
  }
}

// MARK: - Harita (MapKit)

final class ErdekMapFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    ErdekMapView(frame: frame, viewId: viewId, args: args, messenger: messenger)
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

final class ErdekPin: NSObject, MKAnnotation {
  let id: String
  let kind: String
  let coordinate: CLLocationCoordinate2D
  let title: String?
  let subtitle: String?
  /// Panelden eklenen katman ("custom"): renk (#RRGGBB) ve SF Symbol adı.
  let color: String?
  let symbol: String?

  init(id: String, kind: String, coordinate: CLLocationCoordinate2D, title: String?, subtitle: String?,
       color: String? = nil, symbol: String? = nil) {
    self.id = id
    self.kind = kind
    self.coordinate = coordinate
    self.title = title
    self.subtitle = subtitle
    self.color = color
    self.symbol = symbol
  }
}

/// "#RRGGBB" → UIColor (geçersizse nil).
private func colorFromHex(_ hex: String?) -> UIColor? {
  guard var s = hex, s.hasPrefix("#"), s.count == 7 else { return nil }
  s.removeFirst()
  guard let v = UInt32(s, radix: 16) else { return nil }
  return UIColor(
    red: CGFloat((v >> 16) & 0xFF) / 255,
    green: CGFloat((v >> 8) & 0xFF) / 255,
    blue: CGFloat(v & 0xFF) / 255,
    alpha: 1
  )
}

/// Flutter'dan gelen iğneleri gösterir; balondaki (i) düğmesine dokununca
/// "select" ile kimliği Flutter'a bildirir.
final class ErdekMapView: NSObject, FlutterPlatformView, MKMapViewDelegate {
  private let map: MKMapView
  private let channel: FlutterMethodChannel

  init(frame: CGRect, viewId: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
    map = MKMapView(frame: frame)
    channel = FlutterMethodChannel(name: "erdek/map_\(viewId)", binaryMessenger: messenger)
    super.init()
    map.delegate = self
    map.pointOfInterestFilter = .excludingAll
    let params = args as? [String: Any]
    let lat = params?["centerLat"] as? Double ?? 40.3955
    let lng = params?["centerLng"] as? Double ?? 27.7930
    let span = params?["spanDeg"] as? Double ?? 0.12
    map.setRegion(
      MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: lat, longitude: lng),
        span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span)
      ),
      animated: false
    )
    // En fazla uzaklaştırma (yağış/uydu haritası: Marmara çevresi).
    if let maxSpan = params?["maxSpanDeg"] as? Double, maxSpan > 0 {
      map.cameraZoomRange = MKMapView.CameraZoomRange(maxCenterCoordinateDistance: maxSpan * 111_000 * 1.6)
    }
    // Hava katmanı: {z}/{x}/{y} veya {bbox} (WMS, EPSG:3857) şablonlu adres.
    setTileUrl(params?["tileUrl"] as? String, alpha: params?["tileAlpha"] as? Double, maxZ: params?["tileMaxZ"] as? Int)
    let status = CLLocationManager().authorizationStatus
    map.showsUserLocation = status == .authorizedWhenInUse || status == .authorizedAlways
    setPins(params?["pins"] as? [[String: Any]] ?? [])
    // Gezi rotası: çizgi (enlem, boylam çiftleri) + tümünü sığdır.
    if let path = params?["path"] as? [[Double]] {
      let coords = path.compactMap { $0.count == 2 ? CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) : nil }
      if coords.count > 1 { map.addOverlay(MKPolyline(coordinates: coords, count: coords.count)) }
    }
    if params?["fit"] as? Bool == true { fitAll() }
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      if call.method == "setPins" {
        self.setPins(call.arguments as? [[String: Any]] ?? [])
        result(nil)
      } else if call.method == "setTileUrl" {
        if let dict = call.arguments as? [String: Any] {
          self.setTileUrl(dict["url"] as? String, alpha: dict["alpha"] as? Double, maxZ: dict["maxZ"] as? Int)
        } else {
          self.setTileUrl(call.arguments as? String, alpha: nil, maxZ: nil)
        }
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func view() -> UIView { map }

  private var tileOverlay: ErdekTileOverlay?

  /// Hava katmanını değiştirir; nil/boş ise kaldırır.
  private func setTileUrl(_ template: String?, alpha: Double?, maxZ: Int?) {
    if let old = tileOverlay {
      map.removeOverlay(old)
      tileOverlay = nil
    }
    guard let template, !template.isEmpty else { return }
    let overlay = ErdekTileOverlay(template: template)
    overlay.alpha = CGFloat(alpha ?? 0.8)
    overlay.canReplaceMapContent = false
    // Kaynağın en yüksek seviyesi (ör. radar 7); daha yakında MapKit bu kareleri büyütür.
    overlay.maximumZ = maxZ ?? 12
    map.addOverlay(overlay, level: .aboveLabels)
    tileOverlay = overlay
  }

  /// İğneler ve rota çizgisi ekrana sığsın.
  private func fitAll() {
    var rect = MKMapRect.null
    for annotation in map.annotations where annotation is ErdekPin {
      let point = MKMapPoint(annotation.coordinate)
      rect = rect.union(MKMapRect(x: point.x, y: point.y, width: 1, height: 1))
    }
    for overlay in map.overlays where !(overlay is MKTileOverlay) { rect = rect.union(overlay.boundingMapRect) }
    guard !rect.isNull else { return }
    map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 48, left: 48, bottom: 48, right: 48), animated: false)
  }

  func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
    if let tiles = overlay as? MKTileOverlay {
      let renderer = MKTileOverlayRenderer(tileOverlay: tiles)
      renderer.alpha = (tiles as? ErdekTileOverlay)?.alpha ?? 0.8
      return renderer
    }
    guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
    let renderer = MKPolylineRenderer(polyline: line)
    renderer.strokeColor = UIColor(red: 0.15, green: 0.56, blue: 0.77, alpha: 0.9)
    renderer.lineWidth = 4
    return renderer
  }

  private func setPins(_ items: [[String: Any]]) {
    map.removeAnnotations(map.annotations.filter { $0 is ErdekPin })
    let pins: [ErdekPin] = items.compactMap { item in
      guard let id = item["id"] as? String,
            let lat = item["lat"] as? Double,
            let lng = item["lng"] as? Double
      else { return nil }
      return ErdekPin(
        id: id,
        kind: item["kind"] as? String ?? "place",
        coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lng),
        title: item["title"] as? String,
        subtitle: item["subtitle"] as? String,
        color: item["color"] as? String,
        symbol: item["symbol"] as? String
      )
    }
    map.addAnnotations(pins)
  }

  func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
    guard let pin = annotation as? ErdekPin else { return nil }
    let reuse = "erdek-pin"
    let view = (mapView.dequeueReusableAnnotationView(withIdentifier: reuse) as? MKMarkerAnnotationView)
      ?? MKMarkerAnnotationView(annotation: pin, reuseIdentifier: reuse)
    view.annotation = pin
    view.canShowCallout = true
    view.rightCalloutAccessoryView = UIButton(type: .detailDisclosure)
    view.glyphText = nil
    switch pin.kind {
    case "stop":
      // Rota durağı: numaralı yeşil iğne ("stop:3" → 3), balonda düğme yok.
      view.markerTintColor = UIColor(red: 0.13, green: 0.55, blue: 0.35, alpha: 1)
      view.glyphImage = nil
      view.glyphText = pin.id.split(separator: ":").last.map(String.init)
      view.rightCalloutAccessoryView = nil
      view.displayPriority = .required
    case "pharmacy":
      view.markerTintColor = UIColor(red: 0.78, green: 0.11, blue: 0.09, alpha: 1)
      view.glyphImage = UIImage(systemName: "cross.case.fill")
      view.displayPriority = .required
    case "business":
      view.markerTintColor = UIColor(red: 0.93, green: 0.41, blue: 0.11, alpha: 1)
      view.glyphImage = UIImage(systemName: "storefront.fill")
      view.displayPriority = .defaultHigh
    // Hizmet noktaları (taksi, ATM, otopark, WC, şarj, akaryakıt): sıkışınca önce bunlar gizlenir.
    case "taxi", "atm", "parking", "wc", "charging", "fuel":
      let style: [String: (UIColor, String)] = [
        "taxi": (UIColor(red: 0.96, green: 0.70, blue: 0.0, alpha: 1), "car.fill"),
        "atm": (UIColor(red: 0.13, green: 0.55, blue: 0.35, alpha: 1), "banknote.fill"),
        "parking": (UIColor(red: 0.16, green: 0.38, blue: 0.85, alpha: 1), "parkingsign"),
        "wc": (UIColor(red: 0.10, green: 0.60, blue: 0.65, alpha: 1), "toilet.fill"),
        "charging": (UIColor(red: 0.45, green: 0.30, blue: 0.80, alpha: 1), "bolt.car.fill"),
        "fuel": (UIColor(red: 0.80, green: 0.20, blue: 0.25, alpha: 1), "fuelpump.fill"),
      ]
      let (color, symbol) = style[pin.kind]!
      view.markerTintColor = color
      view.glyphImage = UIImage(systemName: symbol) ?? UIImage(systemName: "mappin")
      view.displayPriority = .defaultLow
    // Panelden eklenen katman: renk ve simge iğneyle gelir.
    case "custom":
      view.markerTintColor = colorFromHex(pin.color) ?? UIColor(red: 0.15, green: 0.56, blue: 0.77, alpha: 1)
      view.glyphImage = UIImage(systemName: pin.symbol ?? "mappin") ?? UIImage(systemName: "mappin")
      view.displayPriority = .defaultLow
    default:
      view.markerTintColor = UIColor(red: 0.15, green: 0.56, blue: 0.77, alpha: 1)
      view.glyphImage = UIImage(systemName: "mappin.and.ellipse")
      view.displayPriority = .defaultHigh
    }
    return view
  }

  func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView, calloutAccessoryControlTapped control: UIControl) {
    guard let pin = view.annotation as? ErdekPin else { return }
    channel.invokeMethod("select", arguments: pin.id)
  }
}

// MARK: - Takvim

/// Etkinliği iOS'un kendi "Etkinlik ekle" penceresiyle takvime ekler; kullanıcı
/// pencerede düzenleyip "Ekle"ye basar. iOS 17+: izin istenmez (pencere
/// uygulamanın dışında çalışır). Daha eski iOS: bir kez takvim izni sorulur.
final class CalendarPresenter: NSObject, EKEventEditViewDelegate {
  private let store = EKEventStore()
  private var pending: FlutterResult?

  func present(_ args: [String: Any], from top: @escaping () -> UIViewController?, result: @escaping FlutterResult) {
    let show: () -> Void = { [weak self] in
      DispatchQueue.main.async {
        guard let self, let controller = top() else {
          result("unavailable")
          return
        }
        let tz = TimeZone(identifier: "Europe/Istanbul") ?? .current
        let event = EKEvent(eventStore: self.store)
        event.title = args["title"] as? String ?? ""
        event.location = args["location"] as? String
        event.notes = args["notes"] as? String
        if let link = args["url"] as? String { event.url = URL(string: link) }
        event.timeZone = tz
        event.isAllDay = args["allDay"] as? Bool ?? false
        let start = CalendarPresenter.date(args["start"], tz) ?? Date()
        event.startDate = start
        event.endDate = CalendarPresenter.date(args["end"], tz) ?? start.addingTimeInterval(2 * 3600)

        let editor = EKEventEditViewController()
        editor.eventStore = self.store
        editor.event = event
        editor.editViewDelegate = self
        self.pending?("canceled")
        self.pending = result
        controller.present(editor, animated: true)
      }
    }
    if #available(iOS 17.0, *) {
      show()
    } else {
      store.requestAccess(to: .event) { granted, _ in
        if granted {
          show()
        } else {
          DispatchQueue.main.async { result("denied") }
        }
      }
    }
  }

  /// [yıl, ay, gün, saat, dakika] → Date (Erdek saati).
  private static func date(_ value: Any?, _ tz: TimeZone) -> Date? {
    guard let parts = value as? [Int], parts.count == 5 else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = tz
    return calendar.date(from: DateComponents(
      year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4]
    ))
  }

  func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
    controller.dismiss(animated: true)
    pending?(action == .saved ? "saved" : "canceled")
    pending = nil
  }
}

// MARK: - Siri ve Kısayollar

// "Hey Siri, Erdek Rehberi nöbetçi eczane" gibi; uygulamayı açmadan cevap verir.
// Veri, widget'larla aynı App Group kaydından okunur (lib/features/home_widget_sync).
// Kısayollar uygulamasında ve Spotlight'ta da görünür.

private struct SiriSnapshot: Decodable {
  struct Prayer: Decodable { let name: String; let at: String }
  struct Duty: Decodable { let from: String; let to: String; let names: [String] }
  struct Trip: Decodable { let mode: String; let route: String; let at: String }

  let prayers: [Prayer]
  let duties: [Duty]
  let departures: [Trip]?

  static func load() -> SiriSnapshot? {
    guard let json = UserDefaults(suiteName: "group.com.erdek.sehirrehberi.erdekrehberi")?.string(forKey: "widget_data"),
          let data = json.data(using: .utf8)
    else { return nil }
    return try? JSONDecoder().decode(SiriSnapshot.self, from: data)
  }

  static func date(_ iso: String) -> Date? {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    return f.date(from: iso)
  }

  static func time(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "tr_TR")
    f.timeZone = TimeZone(identifier: "Europe/Istanbul")
    f.dateFormat = "HH:mm"
    return f.string(from: date)
  }

  static let noData = "Henüz bilgi yok. Erdek Rehberi uygulamasını bir kez açın, sonra tekrar sorun."
}

struct PharmacyOnDutyIntent: AppIntent {
  static var title: LocalizedStringResource = "Nöbetçi eczane"
  static var description = IntentDescription("Erdek'te bugünün nöbetçi eczanesini söyler.")
  static var openAppWhenRun: Bool = false

  func perform() async throws -> some IntentResult & ProvidesDialog {
    guard let snap = SiriSnapshot.load() else { return .result(dialog: IntentDialog(stringLiteral: SiriSnapshot.noData)) }
    let now = Date()
    let duty = snap.duties.first { d in
      guard let from = SiriSnapshot.date(d.from), let to = SiriSnapshot.date(d.to) else { return false }
      return from <= now && now < to
    }
    guard let names = duty?.names, !names.isEmpty else {
      return .result(dialog: "Bugünün nöbetçi eczanesi bilgisi yok. Uygulamadan kontrol edin.")
    }
    let text = names.count == 1
      ? "Bugün nöbetçi eczane: \(names[0])."
      : "Bugün nöbetçi eczaneler: \(names.joined(separator: ", "))."
    return .result(dialog: IntentDialog(stringLiteral: text))
  }
}

struct NextFerryIntent: AppIntent {
  static var title: LocalizedStringResource = "Sıradaki feribot"
  static var description = IntentDescription("Erdek'ten kalkan sıradaki feribotu söyler (yoksa otobüs).")
  static var openAppWhenRun: Bool = false

  func perform() async throws -> some IntentResult & ProvidesDialog {
    guard let snap = SiriSnapshot.load() else { return .result(dialog: IntentDialog(stringLiteral: SiriSnapshot.noData)) }
    let now = Date()
    let upcoming = (snap.departures ?? [])
      .compactMap { t in SiriSnapshot.date(t.at).map { (t, $0) } }
      .filter { $0.1 > now }
      .sorted { $0.1 < $1.1 }
    if case let (trip, at)? = upcoming.first(where: { $0.0.mode == "ferry" }) {
      return .result(dialog: IntentDialog(stringLiteral: "Sıradaki feribot saat \(SiriSnapshot.time(at)), \(trip.route)."))
    }
    if case let (trip, at)? = upcoming.first {
      return .result(dialog: IntentDialog(stringLiteral: "Yakında feribot yok. Sıradaki otobüs saat \(SiriSnapshot.time(at)), \(trip.route)."))
    }
    return .result(dialog: "Yakın zamanda sefer görünmüyor. Uygulamadan sefer saatlerine bakın.")
  }
}

struct NextPrayerIntent: AppIntent {
  static var title: LocalizedStringResource = "Sıradaki namaz vakti"
  static var description = IntentDescription("Erdek için sıradaki namaz vaktini söyler.")
  static var openAppWhenRun: Bool = false

  func perform() async throws -> some IntentResult & ProvidesDialog {
    guard let snap = SiriSnapshot.load() else { return .result(dialog: IntentDialog(stringLiteral: SiriSnapshot.noData)) }
    let now = Date()
    let next = snap.prayers
      .compactMap { p in SiriSnapshot.date(p.at).map { (p.name, $0) } }
      .filter { $0.1 > now }
      .min { $0.1 < $1.1 }
    guard case let (name, at)? = next else { return .result(dialog: IntentDialog(stringLiteral: SiriSnapshot.noData)) }
    return .result(dialog: IntentDialog(stringLiteral: "Sıradaki vakit \(name), saat \(SiriSnapshot.time(at))."))
  }
}

struct ErdekShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: PharmacyOnDutyIntent(),
      phrases: [
        "\(.applicationName) nöbetçi eczane",
        "\(.applicationName) nöbetçi eczane hangisi",
        "\(.applicationName) ile nöbetçi eczaneyi söyle",
      ]
    )
    AppShortcut(
      intent: NextFerryIntent(),
      phrases: [
        "\(.applicationName) sıradaki feribot",
        "\(.applicationName) feribot ne zaman",
      ]
    )
    AppShortcut(
      intent: NextPrayerIntent(),
      phrases: [
        "\(.applicationName) sıradaki vakit",
        "\(.applicationName) namaz vakti",
      ]
    )
  }
}

/// Kare adresini şablondan üretir: {z}/{x}/{y} (XYZ) ve {bbox} (WMS GetMap,
/// EPSG:3857 metre: minx,miny,maxx,maxy). EUMETSAT EUMETView WMS için gerekli.
final class ErdekTileOverlay: MKTileOverlay {
  let template: String
  var alpha: CGFloat = 0.8

  init(template: String) {
    self.template = template
    super.init(urlTemplate: nil)
  }

  override func url(forTilePath path: MKTileOverlayPath) -> URL {
    let world = 20037508.342789244
    let size = 2 * world / pow(2.0, Double(path.z))
    let minX = -world + Double(path.x) * size
    let maxY = world - Double(path.y) * size
    let bbox = String(format: "%.2f,%.2f,%.2f,%.2f", minX, maxY - size, minX + size, maxY)
    let text = template
      .replacingOccurrences(of: "{bbox}", with: bbox)
      .replacingOccurrences(of: "{z}", with: String(path.z))
      .replacingOccurrences(of: "{x}", with: String(path.x))
      .replacingOccurrences(of: "{y}", with: String(path.y))
    return URL(string: text) ?? URL(fileURLWithPath: "/dev/null")
  }
}
