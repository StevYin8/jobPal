import Foundation

@main
struct MailMIMETests {
    static func main() {
        precondition(MailMIME.decodeHeader("=?UTF-8?B?6Z2i6K+V6YKA6K+3?=") == "面试邀请")
        precondition(MailMIME.decodeHeader("=?UTF-8?Q?Hello_=57orld?=") == "Hello World")
        let message = "Subject: first\r\n second\r\nContent-Type: multipart/alternative; boundary=abc\r\n\r\n--abc\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n6Z2i6K+V6YKA6K+3\r\n--abc\r\nContent-Type: text/html\r\n\r\n<b>duplicate</b>\r\n--abc--\r\n"
        let parsed = MailMIME.body(Data(message.utf8))
        precondition(parsed.headers["subject"] == "first second")
        precondition(parsed.text.trimmingCharacters(in: .whitespacesAndNewlines) == "面试邀请")
        let qp = MailMIME.body(Data("Content-Type: text/plain\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\n=E9=9D=A2=E8=AF=95=\r\n invitation".utf8))
        precondition(qp.text == "面试 invitation")
        let attachment = MailMIME.body(Data("Content-Type: text/plain\r\nContent-Disposition: attachment\r\n\r\nprivate attachment".utf8))
        precondition(attachment.text.isEmpty)
        let html = "<html><head><style>img{max-width:100%}p{margin:0}</style></head><body><p>欢迎&nbsp;&#x9762;&#35797;</p><table><tr><td>可用额度</td><td>100</td></tr></table><script>hidden()</script></body></html>"
        let readable = MailMIME.readableHTML(html)
        precondition(readable.contains("欢迎 面试"))
        precondition(readable.contains("可用额度  100"))
        precondition(!readable.contains("max-width") && !readable.contains("hidden()"))
        precondition(!readable.contains("<") && !readable.contains("&nbsp;"))
        precondition(MailMIME.normalizedText(" \n\n\n第一段\n\n\n\n第二段\n ") == "第一段\n\n第二段")
        let alternative = "Content-Type: multipart/alternative; boundary=fallback\r\n\r\n--fallback\r\nContent-Type: text/plain\r\n\r\n   \r\n--fallback\r\nContent-Type: text/html; charset=utf-8\r\n\r\n<p>Visible HTML</p>\r\n--fallback--\r\n"
        precondition(MailMIME.body(Data(alternative.utf8)).text == "Visible HTML")
        let rich = "Content-Type: multipart/related; boundary=rich\r\n\r\n--rich\r\nContent-Type: text/html; charset=utf-8\r\n\r\n<table><tr><td>Bank</td></tr></table><img src=\"cid:logo\"><img src=\"https://example.com/photo.png\">\r\n--rich\r\nContent-Type: image/png\r\nContent-ID: <logo>\r\nContent-Transfer-Encoding: base64\r\n\r\naGVsbG8=\r\n--rich--\r\n"
        let richHTML = MailMIME.htmlBody(Data(rich.utf8))!
        precondition(richHTML.contains("<table>"))
        precondition(richHTML.contains("data:image/png;base64,aGVsbG8="))
        precondition(richHTML.contains("https://example.com/photo.png"))
        precondition(!richHTML.contains("cid:logo"))
        let document = MailMIME.renderableDocument(richHTML)
        precondition(document.contains("Content-Security-Policy") && document.contains("form-action 'none'"))
        precondition(document.contains("width=device-width"))
        precondition(MailMIME.htmlBody(Data("Content-Type: text/plain\r\n\r\nplain text".utf8)) == nil)
        print("PASS: MIME text and HTML, inline CID images, remote image preservation, viewport and resource policy")
    }
}
