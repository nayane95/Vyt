import Foundation


/// The names the server itself requires in hosts, paths and headers. This is the only file that spells them;
/// everything else, code and text alike, refers to them through here.
public enum Service {
    public static let domain = "youtube.com"
    public static let origin = "https://www.\(domain)"
    public static let accountsHost = "accounts.\(domain)"
    /// Google's sign-in, which continues to `origin` once signed in.
    public static let signIn = URL(string: "https://accounts.google.com/ServiceLogin?service=youtube&continue="
        + origin.addingPercentEncoding(withAllowedCharacters: .alphanumerics)! + "%2F")!
    static let apiPath = "/youtubei/v1/"
    static let clientNameHeader = "X-YouTube-Client-Name"
    static let clientVersionHeader = "X-YouTube-Client-Version"
    static let producerAgent = "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"
    /// How the server names itself in the refusal reasons it writes.
    static let selfName = "YouTube"
}
