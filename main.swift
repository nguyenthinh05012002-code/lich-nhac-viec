import UIKit
import WebKit
import UserNotifications

let home = URL(string:"https://dash-mobile-sync.dash-sol-4a9c07.workers.dev/dash/")!
final class Dash: UIViewController, UIApplicationDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandlerWithReply, UNUserNotificationCenterDelegate {
    var window: UIWindow?
    var web: WKWebView!
    let center = UNUserNotificationCenter.current()
    var pendingTap: String?
    var ready = false
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        center.delegate = self
        window = UIWindow(frame: UIScreen.main.bounds)
        window?.rootViewController = self
        window?.makeKeyAndVisible()
        return true
    }
    override func loadView() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "dashLocal")
        web = WKWebView(frame:.zero, configuration:config)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.scrollView.contentInsetAdjustmentBehavior = .never
        view = web
        web.load(URLRequest(url:home))
    }
    func trusted(_ u: URL?) -> Bool {
        u?.scheme == "https" && u?.host == home.host && u?.port == nil && u?.path == home.path
    }
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy)->Void) {
        if a.targetFrame?.isMainFrame == false || (a.targetFrame != nil && trusted(a.request.url)) {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
            if let url = a.request.url, url.scheme == "https", a.navigationType == .linkActivated || a.targetFrame == nil {
                UIApplication.shared.open(url)
            }
        }
    }
    func webView(_ w: WKWebView, didStartProvisionalNavigation nav: WKNavigation!) { ready = false }
    func webView(_ w: WKWebView, didFailProvisionalNavigation nav: WKNavigation!, withError error: Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        let box = UIAlertController(title:"Dash", message:"Cần kết nối mạng để tải Dash. Lịch đã đặt trên iPhone vẫn được giữ.", preferredStyle:.alert)
        box.addAction(UIAlertAction(title:"Thử lại", style:.default){ _ in w.load(URLRequest(url:home)) })
        present(box, animated:true)
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { w.reload() }
    func dialog(_ text:String, cancel:Bool, _ done:@escaping (Bool)->Void) {
        let box = UIAlertController(title:"Dash",message:text,preferredStyle:.alert)
        if cancel { box.addAction(UIAlertAction(title:"Hủy", style:.cancel){ _ in done(false) }) }
        box.addAction(UIAlertAction(title:"OK", style:.default){ _ in done(true) })
        present(box, animated:true)
    }
    func webView(_ w:WKWebView,runJavaScriptConfirmPanelWithMessage msg:String,initiatedByFrame frame:WKFrameInfo,completionHandler:@escaping(Bool)->Void) { dialog(msg,cancel:true,completionHandler) }
    func webView(_ w:WKWebView,runJavaScriptAlertPanelWithMessage msg:String,initiatedByFrame frame:WKFrameInfo,completionHandler:@escaping()->Void) { dialog(msg,cancel:false){_ in completionHandler()} }
    func userNotificationCenter(_ c:UNUserNotificationCenter,willPresent n:UNNotification,withCompletionHandler done:@escaping(UNNotificationPresentationOptions)->Void) { done([.banner,.list,.sound]) }
    func userNotificationCenter(_ c:UNUserNotificationCenter,didReceive r:UNNotificationResponse,withCompletionHandler done:@escaping()->Void) {
        let id = r.notification.request.content.userInfo["target"] as? String ?? "daily"
        DispatchQueue.main.async {
            self.pendingTap = id
            self.sendTap()
            done()
        }
    }
    func sendTap(){
        guard ready, trusted(web.url), let target = pendingTap else {return}
        pendingTap = nil
        web.callAsyncJavaScript("window.openReminder(target)", arguments:["target":target], in:nil, in:.page, completionHandler:nil)
    }
    func request(_ row:[String:Any]) -> UNNotificationRequest? {
        guard let id = row["id"] as? String, let title = row["title"] as? String, let body = row["body"] as? String else {return nil}
        let content = UNMutableNotificationContent()
        content.title = String(title.prefix(120))
        content.body = String(body.prefix(300))
        content.sound = .default
        content.userInfo = ["target":row["target"] as? String ?? "daily"]
        let trigger: UNNotificationTrigger
        if let minutes = row["daily"] as? Int, (0..<1440).contains(minutes) {
            var date = DateComponents()
            date.timeZone = TimeZone(identifier:"Asia/Ho_Chi_Minh")
            date.hour = minutes/60
            date.minute = minutes%60
            trigger = UNCalendarNotificationTrigger(dateMatching:date,repeats:true)
        } else if let at = row["at"] as? Double {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval:max(1,at/1000-Date().timeIntervalSince1970),repeats:false)
        } else { return nil }
        return UNNotificationRequest(identifier:id,content:content,trigger:trigger)
    }
    func userContentController(_ controller: WKUserContentController, didReceive m: WKScriptMessage, replyHandler reply: @escaping (Any?, String?) -> Void) {
        guard m.frameInfo.isMainFrame, trusted(m.frameInfo.request.url), trusted(web.url),
              let q = m.body as? [String:Any], let op = q["op"] as? String else {reply(nil,"origin");return}
        Task { @MainActor in
            do {
                switch op {
                case "ready": ready = true; sendTap()
                case "export":
                    guard let text = q["text"] as? String else {reply(nil,"data");return}
                    let file = FileManager.default.temporaryDirectory.appendingPathComponent("Dash.json")
                    try text.write(to:file,atomically:true,encoding:.utf8)
                    let share = UIActivityViewController(activityItems:[file],applicationActivities:nil)
                    share.popoverPresentationController?.sourceView = view
                    share.completionWithItemsHandler = {_,_,_,_ in try? FileManager.default.removeItem(at:file)}
                    present(share,animated:true)
                case "allow":
                    let ok = try await center.requestAuthorization(options:[.alert,.badge,.sound])
                    reply(ok,nil);return
                case "status":
                    let settings = await center.notificationSettings()
                    reply(settings.authorizationStatus == .authorized,nil);return
                case "settings":
                    if let url = URL(string:UIApplication.openNotificationSettingsURLString) {_ = await UIApplication.shared.open(url)}
                case "test":
                    let content = UNMutableNotificationContent()
                    content.title = "Dash"
                    content.body = "Thông báo trên iPhone đã hoạt động."
                    content.sound = .default
                    try await center.add(UNNotificationRequest(identifier:"test",content:content,trigger:UNTimeIntervalNotificationTrigger(timeInterval:10,repeats:false)))
                case "plan":
                    guard let rows = q["rows"] as? [[String:Any]], rows.count <= 62 else {reply(nil,"limit");return}
                    let requests = rows.compactMap { self.request($0) }
                    guard requests.count == rows.count else {reply(nil,"format");return}
                    let ids = Set(requests.map{$0.identifier})
                    let old = await center.pendingNotificationRequests()
                    let expired = old.map{$0.identifier}.filter{ $0 != "test" && !ids.contains($0) }
                    if !expired.isEmpty { center.removePendingNotificationRequests(withIdentifiers:expired) }
                    for item in requests { try await center.add(item) }
                default: reply(nil,"unknown");return
                }
                reply(true,nil)
            } catch {reply(nil,error.localizedDescription)}
        }
    }
}
UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(Dash.self))

