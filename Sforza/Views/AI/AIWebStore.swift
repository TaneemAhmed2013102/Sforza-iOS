//
//  AIWebStore.swift
//  Sforza
//
//  The user's own AI websites inside the app: one web view each for Claude, ChatGPT and Gemini, kept for the whole
//  session so switching between them keeps each conversation. Logins persist like in Safari. A small script in each
//  page watches the chat for code blocks marked "sforza" and hands them to the app to save.
//

import OSLog
import SwiftUI
import UIKit
import WebKit

enum AISite: String, CaseIterable, Identifiable {
    case claude, chatgpt, gemini

    var id: String { rawValue }

    var name: String {
        switch self {
        case .claude: "Claude"
        case .chatgpt: "ChatGPT"
        case .gemini: "Gemini"
        }
    }

    var home: URL {
        switch self {
        case .claude: URL(string: "https://claude.ai/new")!
        case .chatgpt: URL(string: "https://chatgpt.com/")!
        case .gemini: URL(string: "https://gemini.google.com/app")!
        }
    }
}

@Observable
final class AIWebStore: NSObject {
    /// A note shown at the top of the page: what was saved, or what to do.
    var toast: String?
    /// Called with each "sforza" block the AI writes; returns what was saved.
    @ObservationIgnored var onBlock: ((String) -> String?)?

    @ObservationIgnored private var views: [AISite: WKWebView] = [:]
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    func webView(for site: AISite) -> WKWebView {
        if let view = views[site] { return view }
        let configuration = WKWebViewConfiguration()
        // Persistent, so the user stays signed in to their AI accounts.
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        let controller = WKUserContentController()
        controller.addUserScript(WKUserScript(source: Self.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        controller.add(WeakHandler(self), name: "sforza")
        configuration.userContentController = controller
        let view = WKWebView(frame: .zero, configuration: configuration)
        // The sites' sign-in pages expect a regular browser.
        view.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        view.allowsBackForwardNavigationGestures = true
        view.uiDelegate = self
        view.isInspectable = true
        view.load(URLRequest(url: site.home))
        views[site] = view
        return view
    }

    /// Puts text into the site's chat box, waiting for the page if needed; falls back to the clipboard.
    func insert(_ text: String, into site: AISite) {
        let view = webView(for: site)
        guard let data = try? JSONEncoder().encode(text), let literal = String(data: data, encoding: .utf8) else { return }
        Task {
            for attempt in 0..<8 {
                let result: Any?
                do {
                    result = try await view.evaluateJavaScript("window.sforzaInsert ? window.sforzaInsert(\(literal)) : false")
                } catch {
                    result = nil
                    syncLog.error("AI insert attempt \(attempt): \(error.localizedDescription)")
                }
                let inserted = (result as? String) == "ok"
                syncLog.info("AI insert attempt \(attempt) on \(site.rawValue): \(String(describing: result))")
                if inserted == true {
                    // Belt and braces: the page gave up the cursor; the web view gives up the keyboard too.
                    view.endEditing(true)
                    show("Your request is in the chat. Check it and send.")
                    return
                }
                try? await Task.sleep(for: .milliseconds(1200))
            }
            UIPasteboard.general.string = text
            show("Sign in first: no chat box yet. Your request is copied; paste it into the chat.")
        }
    }

    /// Erases what is written in the site's chat box and not sent yet.
    func clear(_ site: AISite) {
        let view = webView(for: site)
        Task {
            let result = try? await view.evaluateJavaScript("window.sforzaClear ? window.sforzaClear() : 'nobox'")
            view.endEditing(true)
            switch result as? String {
            case "ok": show("Cleared the chat box.")
            case "empty": show("The chat box is already empty.")
            case "nobox": show("No chat box on this page.")
            default: show("Couldn't clear the chat box. Select the text and delete it.")
            }
        }
    }

    /// Saves "sforza" blocks found in copied text (when the page can't be read, or for older chats).
    func savePasted(_ text: String) {
        let blocks = Self.blocks(in: text)
        let saved = blocks.compactMap { onBlock?($0) }
        show(saved.isEmpty ? "No new Sforza block in the copied text." : saved.joined(separator: "\n"))
    }

    func show(_ message: String) {
        withAnimation(.snappy) { toast = message }
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { toast = nil }
        }
    }

    fileprivate func received(_ json: String) {
        if let message = onBlock?(json) {
            show(message)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    /// The JSON objects with a "sforza" key in a text.
    static func blocks(in text: String) -> [String] {
        var out: [String] = []
        var depth = 0
        var start: String.Index?
        var inString = false
        var escaped = false
        for index in text.indices {
            let character = text[index]
            if inString {
                if escaped { escaped = false } else if character == "\\" { escaped = true } else if character == "\"" { inString = false }
                continue
            }
            switch character {
            case "\"": inString = depth > 0
            case "{":
                if depth == 0 { start = index }
                depth += 1
            case "}":
                guard depth > 0 else { continue }
                depth -= 1
                if depth == 0, let begin = start {
                    let candidate = String(text[begin...index])
                    if candidate.contains("\"sforza\"") { out.append(candidate) }
                }
            default: break
            }
        }
        return out
    }

    /// Watches the chat for finished "sforza" blocks, and types requests into the chat box.
    private static let script = """
    (function () {
      if (window.__sforza) { return; }
      window.__sforza = true;
      var seen = {};
      function scan() {
        var nodes = document.querySelectorAll('pre, code');
        for (var i = 0; i < nodes.length; i++) {
          var text = nodes[i].innerText || nodes[i].textContent || '';
          if (text.indexOf('"sforza"') < 0) { continue; }
          var start = text.indexOf('{'), end = text.lastIndexOf('}');
          if (start < 0 || end <= start) { continue; }
          var body = text.slice(start, end + 1);
          if (seen[body]) { continue; }
          try {
            var object = JSON.parse(body);
            if (object && object.sforza) {
              seen[body] = true;
              window.webkit.messageHandlers.sforza.postMessage(body);
            }
          } catch (e) { /* still being written */ }
        }
      }
      var timer = null;
      new MutationObserver(function () {
        clearTimeout(timer);
        timer = setTimeout(scan, 700);
      }).observe(document.documentElement, { subtree: true, childList: true, characterData: true });
      setInterval(scan, 3000);

      function visible(el) {
        if (!el) { return false; }
        var r = el.getBoundingClientRect();
        var s = window.getComputedStyle(el);
        return r.width > 40 && r.height > 10 && s.visibility !== 'hidden' && s.display !== 'none';
      }
      // The chat box of each site, then any visible editable text box; never a hidden one.
      function chatBox() {
        var selectors = ['#prompt-textarea', '#mobile-composer-prompt', 'div.ProseMirror[contenteditable="true"]',
                         'rich-textarea .ql-editor', 'div[contenteditable="true"][role="textbox"]', 'textarea'];
        for (var i = 0; i < selectors.length; i++) {
          var found = document.querySelectorAll(selectors[i]);
          for (var j = 0; j < found.length; j++) {
            // Sign-in fields are plain inputs, never matched here; a hidden or tiny box is skipped.
            if (visible(found[j])) { return found[j]; }
          }
        }
        return null;
      }

      window.sforzaInsert = function (text) {
        var box = chatBox();
        if (!box) {
          var all = document.querySelectorAll('#prompt-textarea, [contenteditable="true"], textarea');
          var seen = [];
          for (var k = 0; k < all.length && k < 6; k++) {
            var r = all[k].getBoundingClientRect();
            seen.push(all[k].tagName + '#' + (all[k].id || '') + ' ' + Math.round(r.width) + 'x' + Math.round(r.height));
          }
          return 'nobox: ' + seen.join(', ');
        }
        box.focus();
        var done = false;
        if (box.tagName === 'TEXTAREA') {
          var setter = Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value').set;
          setter.call(box, text);
          box.dispatchEvent(new Event('input', { bubbles: true }));
          done = true;
        } else {
          box.focus();
          // Select what is already in the box (a draft, say), so the request replaces it.
          var range = document.createRange();
          range.selectNodeContents(box);
          var selection = window.getSelection();
          selection.removeAllRanges();
          selection.addRange(range);
          // The editors of these sites take a paste the way a person's paste would come.
          try {
            var data = new DataTransfer();
            data.setData('text/plain', text);
            box.dispatchEvent(new ClipboardEvent('paste', { clipboardData: data, bubbles: true, cancelable: true }));
            done = (box.innerText || '').indexOf(text.slice(0, 40)) >= 0;
          } catch (e) { done = false; }
          if (!done) {
            selection.removeAllRanges();
            selection.addRange(range);
            document.execCommand('insertText', false, text);
            done = (box.innerText || '').indexOf(text.slice(0, 40)) >= 0;
          }
        }
        // Leave the box without the cursor, so the keyboard only opens when the user taps the chat.
        box.blur();
        if (document.activeElement && document.activeElement.blur) { document.activeElement.blur(); }
        return done ? 'ok' : ('notaken: ' + box.tagName + '#' + (box.id || '') + ' has ' + (box.innerText || box.value || '').slice(0, 30));
      };

      // Empties the chat box: the request or draft not sent yet.
      window.sforzaClear = function () {
        var box = chatBox();
        if (!box) { return 'nobox'; }
        var text = function () { return (box.tagName === 'TEXTAREA' ? box.value : box.innerText || '').trim(); };
        if (!text()) { return 'empty'; }
        if (box.tagName === 'TEXTAREA') {
          var setter = Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value').set;
          setter.call(box, '');
          box.dispatchEvent(new Event('input', { bubbles: true }));
        } else {
          box.focus();
          var range = document.createRange();
          range.selectNodeContents(box);
          var selection = window.getSelection();
          selection.removeAllRanges();
          selection.addRange(range);
          // Deleted the way a person would, so the site's editor notices.
          document.execCommand('delete', false);
          if (text()) {
            box.dispatchEvent(new InputEvent('beforeinput', { inputType: 'deleteContentBackward', bubbles: true, cancelable: true }));
          }
          if (text()) {
            box.innerHTML = '<p><br></p>';
            box.dispatchEvent(new Event('input', { bubbles: true }));
          }
        }
        box.blur();
        if (document.activeElement && document.activeElement.blur) { document.activeElement.blur(); }
        return text() ? 'kept' : 'ok';
      };
    })();
    """
}

extension AIWebStore: WKUIDelegate {
    /// Sign-in and links that open a new window load in the same view.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }
}

/// Holds the store weakly, so the web views don't keep it alive.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var store: AIWebStore?

    init(_ store: AIWebStore) {
        self.store = store
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let json = message.body as? String else { return }
        store?.received(json)
    }
}

/// Shows one of the store's web views.
struct AIWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {
        guard webView.superview !== container else { return }
        container.subviews.forEach { $0.removeFromSuperview() }
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            webView.topAnchor.constraint(equalTo: container.topAnchor),
            webView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
    }
}
