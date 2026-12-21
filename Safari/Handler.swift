import Foundation
import SafariServices
import MozillaAppServices

final class Handler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let msg = item?.userInfo?[SFExtensionMessageKey] as? Object ?? [:]
        Account.queue.async {
            let response = NSExtensionItem()
            let result: Object
            do {
                result = try TabService.perform(msg)
            } catch let e as Problem { result = ["error":e.message] }
              catch { result = ["error":"Firefox request failed. Check connectivity and Mozilla sign-in."] }
            response.userInfo = [SFExtensionMessageKey:result]
            context.completeRequest(returningItems:[response], completionHandler:nil)
        }
    }
}
