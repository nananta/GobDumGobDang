import Foundation

@MainActor
protocol TableTransport: AnyObject {
    var onMessage: ((TableMessage) -> Void)? { get set }
    func send(_ message: TableMessage)
    func close()
}
