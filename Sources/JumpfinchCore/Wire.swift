import Foundation

/// The helper ↔ agent connection: a Unix socket carrying fixed 12-byte records.
/// Helper → agent: one `HIDInput` per record, starting with `holding`. Agent → helper: heartbeat records (all zero).
public enum Wire {
    static func socketPath(for agentIdentifier: String) -> String {
        "/var/run/\(agentIdentifier)-keyboardd.sock"
    }

    public static let recordSize = 12
    /// The agent sends a heartbeat this often; the helper lets go of the keyboard after `timeout` without one.
    public static let heartbeatInterval: TimeInterval = 0.25
    public static let timeout: TimeInterval = 1.5

    public static func encode(_ input: HIDInput) -> Data {
        let fields = (input.page.littleEndian, input.usage.littleEndian, UInt32(bitPattern: input.value).littleEndian)
        return withUnsafeBytes(of: fields) { Data($0) }
    }

    public static let heartbeat = Data(count: recordSize)

    /// Sent first, once the helper holds the built-in keyboard. Usage page 0 is undefined in HID,
    /// so no keyboard sends it.
    public static let holding = HIDInput(page: 0, usage: 0, value: 1)

    /// Splits complete records off the front of `buffer`.
    public static func decode(_ buffer: inout Data) -> [HIDInput] {
        let complete = buffer.count - buffer.count % recordSize
        var inputs: [HIDInput] = []
        inputs.reserveCapacity(complete / recordSize)
        buffer.withUnsafeBytes { bytes in
            for offset in stride(from: 0, to: complete, by: recordSize) {
                func field(_ delta: Int) -> UInt32 {
                    UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset + delta, as: UInt32.self))
                }
                inputs.append(HIDInput(page: field(0), usage: field(4), value: Int32(bitPattern: field(8))))
            }
        }
        buffer.removeFirst(complete)
        return inputs
    }
}
