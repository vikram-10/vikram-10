import CryptoKit
import Foundation

enum SigV4 {
    struct Credentials {
        let accessKey: String
        let secretKey: String
        let sessionToken: String?
        let region: String
        let service: String
    }

    static func sign(request: inout URLRequest, body: Data, credentials: Credentials) {
        let now = Date()
        let dateFormatter = ISO8601DateFormatter()
        dateFormatter.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withTimeZone]
        // AWS needs compact date and datetime
        let datetimeString = now.awsDatetime
        let dateString = now.awsDate

        request.setValue(datetimeString, forHTTPHeaderField: "x-amz-date")
        request.setValue(credentials.region, forHTTPHeaderField: "x-amz-region")
        if let token = credentials.sessionToken {
            request.setValue(token, forHTTPHeaderField: "x-amz-security-token")
        }
        let contentType = request.value(forHTTPHeaderField: "Content-Type") ?? "application/json"
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")

        let url = request.url!
        let method = request.httpMethod ?? "POST"

        // Canonical headers (sorted)
        var headerNames = ["content-type", "host", "x-amz-date"]
        if credentials.sessionToken != nil { headerNames.append("x-amz-security-token") }
        headerNames.sort()

        var canonicalHeaders = ""
        for h in headerNames {
            let val: String
            switch h {
            case "host": val = url.host ?? ""
            case "content-type": val = contentType
            case "x-amz-date": val = datetimeString
            case "x-amz-security-token": val = credentials.sessionToken ?? ""
            default: val = request.value(forHTTPHeaderField: h) ?? ""
            }
            canonicalHeaders += "\(h):\(val)\n"
        }
        let signedHeaders = headerNames.joined(separator: ";")

        let bodyHash = hex(SHA256.hash(data: body))
        let queryString = url.query ?? ""
        let canonicalPath = url.path.isEmpty ? "/" : url.path

        let canonicalRequest = [method, canonicalPath, queryString, canonicalHeaders, signedHeaders, bodyHash]
            .joined(separator: "\n")

        let credentialScope = "\(dateString)/\(credentials.region)/\(credentials.service)/aws4_request"
        let canonicalHash = hex(SHA256.hash(data: Data(canonicalRequest.utf8)))
        let stringToSign = "AWS4-HMAC-SHA256\n\(datetimeString)\n\(credentialScope)\n\(canonicalHash)"

        let signingKey = signingKey(secretKey: credentials.secretKey, date: dateString,
                                    region: credentials.region, service: credentials.service)
        let signature = hex(HMAC<SHA256>.authenticationCode(for: Data(stringToSign.utf8), using: signingKey))

        let authHeader = "AWS4-HMAC-SHA256 Credential=\(credentials.accessKey)/\(credentialScope), SignedHeaders=\(signedHeaders), Signature=\(signature)"
        request.setValue(authHeader, forHTTPHeaderField: "Authorization")
    }

    private static func signingKey(secretKey: String, date: String, region: String, service: String) -> SymmetricKey {
        let kSecret = Data(("AWS4" + secretKey).utf8)
        let kDate = HMAC<SHA256>.authenticationCode(for: Data(date.utf8), using: SymmetricKey(data: kSecret))
        let kRegion = HMAC<SHA256>.authenticationCode(for: Data(region.utf8), using: SymmetricKey(data: Data(kDate)))
        let kService = HMAC<SHA256>.authenticationCode(for: Data(service.utf8), using: SymmetricKey(data: Data(kRegion)))
        let kSigning = HMAC<SHA256>.authenticationCode(for: Data("aws4_request".utf8), using: SymmetricKey(data: Data(kService)))
        return SymmetricKey(data: Data(kSigning))
    }

    private static func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}

private extension Date {
    var awsDate: String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        f.timeZone = TimeZone(identifier: "UTC")
        return f.string(from: self)
    }
    var awsDatetime: String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        f.timeZone = TimeZone(identifier: "UTC")
        return f.string(from: self)
    }
}

