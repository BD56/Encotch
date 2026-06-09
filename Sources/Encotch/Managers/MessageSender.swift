import Foundation

/// Envoie une réponse iMessage via AppleScript (Messages). Nécessite l'autorisation
/// « Automation » d'Encotch sur Messages (demandée au 1er envoi ; clé Info.plist
/// `NSAppleEventsUsageDescription` présente).
enum MessageSender {
    /// Envoie `text` à `handle` (numéro ou e-mail). Renvoie nil si OK, sinon le message d'erreur.
    static func send(_ text: String, to handle: String) -> String? {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\")
             .replacingOccurrences(of: "\"", with: "\\\"")
        }
        // On tente d'abord iMessage, puis, si le correspondant n'y est pas, le SMS
        // (Renvoi de SMS doit être activé sur l'iPhone pour que ça marche).
        let script = """
        tell application "Messages"
            set theText to "\(esc(text))"
            set theHandle to "\(esc(handle))"
            try
                set svc to 1st service whose service type = iMessage
                send theText to buddy theHandle of svc
            on error
                set smsSvc to 1st service whose service type = SMS
                send theText to buddy theHandle of smsSvc
            end try
        end tell
        """
        guard let apple = NSAppleScript(source: script) else { return "script invalide" }
        var err: NSDictionary?
        apple.executeAndReturnError(&err)
        if let err {
            return (err["NSAppleScriptErrorMessage"] as? String) ?? "erreur AppleScript"
        }
        return nil
    }
}
