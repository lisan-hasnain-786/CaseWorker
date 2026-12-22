import AppKit
import WebKit

/// Reads the questions out of a saved web page. WebKit works out the page's
/// structure, with the page's own scripts off and nothing loaded from the internet.
@MainActor
enum HTMLForm {
    static func questions(in url: URL) async throws -> [Question] {
        guard let data = try? Data(contentsOf: url), let html = decode(data) else { throw FormError.cannotOpen }
        return try await questions(html: html)
    }

    private static func decode(_ data: Data) -> String? {
        if let text = String(data: data, encoding: .utf8) { return text }
        var text: NSString?
        NSString.stringEncoding(for: data, encodingOptions: nil, convertedString: &text, usedLossyConversion: nil)
        return text as String?
    }

    static func questions(html: String) async throws -> [Question] {
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = .nonPersistent()
        settings.defaultWebpagePreferences.allowsContentJavaScript = false
        // Without this rule list the page could fetch pictures and trackers, so no list, no page.
        guard let block = try await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "NoNetwork",
            encodedContentRuleList: #"[{"trigger":{"url-filter":"^[a-z]+://"},"action":{"type":"block"}}]"#)
        else { throw FormError.cannotOpen }
        settings.userContentController.add(block)

        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1024, height: 768), configuration: settings)
        let loader = PageLoader()
        view.navigationDelegate = loader
        try await loader.load(html, in: view)
        let result = try await view.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .defaultClient)
        guard let json = result as? String else { throw FormError.cannotOpen }
        let found = try JSONDecoder().decode([Found].self, from: Data(json.utf8))
        guard !found.isEmpty else { throw FormError.noWebFields }
        return found.map(\.question)
    }

    private struct Found: Decodable {
        struct Choice: Decodable { let value: String; let label: String }
        let id: String, type: String, label: String, guess: Bool, limit: Int, options: [Choice]

        var question: Question {
            let kind: Question.Kind
            switch type {
            case "check": kind = .check
            case "choice": kind = .choice(options.map { Question.Option(value: $0.value, label: $0.label) })
            default: kind = .text(multiline: type == "lines", maxLength: max(limit, 0))
            }
            return Question(id: id, kind: kind, label: label, isGuess: guess, page: 1)
        }
    }

    /// Names follow HTML-AAM 1.0 (Working Draft), section 4.1: aria-labelledby, aria-label,
    /// the label element, then title and placeholder. Anything else is a guess.
    private static let script = #"""
    const clean = s => (s || '').replace(/\s+/g, ' ').trim();
    const text = node => {
        if (!node) return '';
        const copy = node.cloneNode(true);
        copy.querySelectorAll('input, select, textarea, button, script, style').forEach(n => n.remove());
        return clean(copy.textContent);
    };
    const referenced = el => clean((el.getAttribute('aria-labelledby') || '').split(/\s+/)
        .map(id => id && text(document.getElementById(id))).filter(Boolean).join(' '));
    const given = el => referenced(el) || clean(el.getAttribute('aria-label'))
        || clean(Array.from(el.labels || []).map(text).join(' '))
        || clean(el.title) || clean(el.placeholder);
    const nearby = el => {
        for (let node = el, steps = 0; node && node !== document.body && steps < 4; node = node.parentElement, steps++) {
            for (let before = node.previousSibling; before; before = before.previousSibling) {
                if (before.nodeType === 1 && before.querySelector('input, select, textarea')) break;
                const found = before.nodeType === 3 ? clean(before.textContent) : before.nodeType === 1 ? text(before) : '';
                if (found.length > 1) return found;
            }
        }
        return '';
    };
    const group = el => {
        const names = [];
        for (let box = el.parentElement; box; box = box.parentElement) {
            let name = '';
            if (box.tagName === 'FIELDSET') name = referenced(box) || text(Array.from(box.children).find(c => c.tagName === 'LEGEND'));
            else if (/^(group|radiogroup)$/.test(box.getAttribute('role') || '')) name = referenced(box) || clean(box.getAttribute('aria-label'));
            if (name) names.unshift(name);
        }
        return names.join(': ');
    };
    const skipped = ['hidden', 'submit', 'button', 'reset', 'image', 'file', 'password'];
    const hints = { date: 'year-month-day, like 2026-12-31', time: 'like 14:30', month: 'year-month, like 2026-12' };
    const fields = Array.from(document.querySelectorAll('input, select, textarea')).filter(el =>
        !el.disabled && !el.readOnly && !skipped.includes(el.type)
        && (!el.checkVisibility || el.checkVisibility({ checkVisibilityCSS: true })));
    const done = new Set(), out = [];
    fields.forEach((el, index) => {
        if (done.has(el)) return;
        const around = group(el);
        let name = given(el), guess = false, type = 'text', options = [];
        if (el.type === 'radio') {
            const set = el.name ? fields.filter(o => o.type === 'radio' && o.name === el.name && o.form === el.form) : [el];
            set.forEach(o => done.add(o));
            type = 'choice';
            options = set.map((o, i) => ({ value: String(i), label: given(o) || clean(o.value) || 'Option ' + (i + 1) }));
            name = around;
            if (!name) { name = nearby(el) || clean(el.name); guess = true; }
        } else {
            if (el.type === 'checkbox') type = 'check';
            else if (el.tagName === 'SELECT') {
                type = 'choice';
                options = Array.from(el.options).map((o, i) => ({ value: String(i), label: clean(o.label), empty: o.value === '' }))
                    .filter(o => o.label && !o.empty);
            } else if (el.tagName === 'TEXTAREA') type = 'lines';
            if (!name) { name = nearby(el) || clean(el.name) || clean(el.id); guess = true; }
            if (around && around !== name) name = around + ': ' + name;
            if (hints[el.type]) name += ' (' + hints[el.type] + ')';
        }
        out.push({ id: 'field ' + index, type, label: (name || 'Unlabeled question').slice(0, 300), guess,
                   limit: el.maxLength > 0 ? el.maxLength : 0, options });
    });
    return JSON.stringify(out);
    """#
}

/// Lets the one page load and refuses to go anywhere else.
@MainActor
private final class PageLoader: NSObject, WKNavigationDelegate {
    private var waiting: CheckedContinuation<Void, Error>?
    private var started = false

    func load(_ html: String, in view: WKWebView) async throws {
        try await withCheckedThrowingContinuation { continuation in
            waiting = continuation
            view.loadHTMLString(html, baseURL: nil)
        }
    }

    private func finish(_ result: Result<Void, Error>) {
        waiting?.resume(with: result)
        waiting = nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        decisionHandler(started ? .cancel : .allow)
        started = true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(.success(())) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(.failure(error)) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(.failure(error))
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { finish(.failure(FormError.cannotOpen)) }
}
